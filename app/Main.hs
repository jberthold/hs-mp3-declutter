{-# LANGUAGE OverloadedStrings #-}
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
  MP3Tags v1 v2 ->
    let get2 f = v2 >>= f
        get1 f = v1 >>= (Just . f)
        pick f2 f1 = fromMaybe (fromMaybe "" (get1 f1)) (get2 f2)
        pickM f2 = fromMaybe "-" (get2 f2)
        fmtInfo = "MP3"
                ++ (case v1 of Nothing -> ""; Just _ -> " [ID3v1]")
                ++ (case v2 of Nothing -> ""
                               Just t  -> " [" ++ show (v2Version t) ++ "]")
    in ( pick v2Title v1Title
       , pick v2Artist v1Artist
       , pick v2Album v1Album
       , pick v2Year v1Year
       , pickM v2Track
       , pickM v2Genre
       , fmtInfo
       )
  OggTags mvc ->
    let get f = fromMaybe "" (mvc >>= f)
        getM f = fromMaybe "-" (mvc >>= f)
    in ( get vcTitle, get vcArtist, get vcAlbum, get vcYear
       , getM vcTrack, getM vcGenre
       , "OGG Vorbis" ++ if mvc /= Nothing then " [Vorbis Comment]" else ""
       )
  WmaTags masf ->
    let get f = fromMaybe "" (masf >>= f)
        getM f = fromMaybe "-" (masf >>= f)
    in ( get asfTitle, get asfArtist, get asfAlbum, get asfYear
       , getM asfTrack, getM asfGenre
       , "WMA" ++ if masf /= Nothing then " [ASF]" else ""
       )
