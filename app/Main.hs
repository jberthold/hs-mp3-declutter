{-# LANGUAGE OverloadedStrings #-}
{-# LANGUAGE GADTs #-}
module Main where

import Options.Applicative
import Data.Maybe (fromMaybe)
import qualified Data.Text as T
import qualified Data.Text.IO as TIO
import System.IO (hSetEncoding, stdout, stderr, utf8)

import Mp3Inventory.Types
import Mp3Inventory.Scanner

data Command
  = Scan FilePath Bool

commandParser :: Parser Command
commandParser = subparser
  ( command "scan" (info scanOpts (progDesc "Scan a directory for music files"))
  )
  where
    scanOpts = Scan
      <$> argument str (metavar "DIRECTORY" <> help "Directory to scan")
      <*> switch (long "verbose" <> short 'v' <> help "Show detailed tag information")

opts :: ParserInfo Command
opts = info (commandParser <**> helper)
  ( fullDesc
  <> progDesc "MP3 file inventory and duplicate detection tool"
  <> header "mp3-inventory - catalog your music files"
  )

main :: IO ()
main = do
  hSetEncoding stdout utf8
  hSetEncoding stderr utf8
  cmd <- execParser opts
  case cmd of
    Scan dir verbose -> runScan dir verbose

runScan :: FilePath -> Bool -> IO ()
runScan dir verbose = do
  putStrLn $ "Scanning: " ++ dir
  result <- scanDirectory dir
  putStrLn $ "Found " ++ show (srScanned result) ++ " music files"

  if not (null (srErrors result))
    then do
      putStrLn $ "Errors: " ++ show (length (srErrors result))
      mapM_ (\(p, e) -> putStrLn $ "  ERROR: " ++ p ++ ": " ++ e) (srErrors result)
    else pure ()

  putStrLn ""
  mapM_ (printMusicFile verbose) (srFiles result)

printMusicFile :: Bool -> MusicFile -> IO ()
printMusicFile verbose mf = do
  putStrLn $ mfPath mf
  let (title, artist, album, year, track, genre, formatInfo) = extractFields mf

  TIO.putStrLn $ "  Artist: " <> artist
  TIO.putStrLn $ "  Title:  " <> title
  TIO.putStrLn $ "  Album:  " <> album
  TIO.putStrLn $ "  Year:   " <> year

  if verbose
    then do
      TIO.putStrLn $ "  Track:  " <> track
      TIO.putStrLn $ "  Genre:  " <> genre
      putStrLn $ "  Size:   " ++ show (mfSize mf) ++ " bytes"
      putStrLn $ "  Format: " ++ formatInfo
    else pure ()
  putStrLn ""

-- | Extract common fields from any audio format
extractFields :: MusicFile -> (T.Text, T.Text, T.Text, T.Text, T.Text, T.Text, String)
extractFields mf = case mfTags mf of
  MkTags (MP3Tags v2 v1) ->
    let pick f = fromMaybe "" $ (f =<< v2) <|> (f =<< v1)
        pickM f = fromMaybe "-" $ (f =<< v2) <|> (f =<< v1)
        fmtInfo = "MP3"
                ++ maybe "" (\t -> " [" ++ show (tagSource t) ++ "]") v2
                ++ maybe "" (\t -> " [" ++ show (tagSource t) ++ "]") v1
    in ( pick tagTitle
       , pick tagArtist
       , pick tagAlbum
       , pick tagYear
       , pickM tagTrack
       , pickM tagGenre
       , fmtInfo
       )
  MkTags (OggTag mt) ->
    let pick f = fromMaybe "" (f =<< mt)
        pickM f = fromMaybe "-" (f =<< mt)
    in ( pick tagTitle, pick tagArtist, pick tagAlbum, pick tagYear
       , pickM tagTrack, pickM tagGenre
       , "OGG Vorbis" ++ maybe "" (const " [Vorbis Comment]") mt
       )
  MkTags (WmaTag mt) ->
    let pick f = fromMaybe "" (f =<< mt)
        pickM f = fromMaybe "-" (f =<< mt)
    in ( pick tagTitle, pick tagArtist, pick tagAlbum, pick tagYear
       , pickM tagTrack, pickM tagGenre
       , "WMA" ++ maybe "" (const " [ASF]") mt
       )
