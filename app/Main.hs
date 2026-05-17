{-# LANGUAGE OverloadedStrings #-}
module Main where

import Options.Applicative
import Data.Maybe (fromMaybe)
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
  let v2 = tagV2 (mfTags mf)
      v1 = tagV1 (mfTags mf)
      -- Prefer ID3v2 data, fall back to v1
      title  = maybe (maybe "" v1Title v1) id (v2 >>= v2Title)
      artist = maybe (maybe "" v1Artist v1) id (v2 >>= v2Artist)
      album  = maybe (maybe "" v1Album v1) id (v2 >>= v2Album)
      year   = maybe (maybe "" v1Year v1) id (v2 >>= v2Year)

  TIO.putStrLn $ "  Artist: " <> artist
  TIO.putStrLn $ "  Title:  " <> title
  TIO.putStrLn $ "  Album:  " <> album
  TIO.putStrLn $ "  Year:   " <> year

  if verbose
    then do
      let track = maybe Nothing v2Track (tagV2 (mfTags mf))
          genre = maybe Nothing v2Genre (tagV2 (mfTags mf))
      TIO.putStrLn $ "  Track:  " <> fromMaybe "-" track
      TIO.putStrLn $ "  Genre:  " <> fromMaybe "-" genre
      putStrLn $ "  Size:   " ++ show (mfSize mf) ++ " bytes"
      putStrLn $ "  ID3v1:  " ++ if tagV1 (mfTags mf) /= Nothing then "yes" else "no"
      putStrLn $ "  ID3v2:  " ++ case v2 of
        Nothing -> "no"
        Just t  -> show (v2Version t)
    else pure ()
  putStrLn ""
