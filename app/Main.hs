{-# LANGUAGE OverloadedStrings #-}
module Main where

import Options.Applicative
import qualified Data.Text.IO as TIO
import System.IO (hSetEncoding, stdout, stderr, utf8)

import Mp3Inventory.Types
import Mp3Inventory.Scanner
import Mp3Inventory.Display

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
printMusicFile verbose mf =
  TIO.putStr $ if verbose
    then formatMusicFileVerbose mf
    else formatMusicFile mf
