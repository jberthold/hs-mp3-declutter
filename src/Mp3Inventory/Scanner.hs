{-# LANGUAGE OverloadedStrings #-}
module Mp3Inventory.Scanner
  ( scanDirectory
  , readMusicFile
  , supportedExtensions
  ) where

import Control.Exception (try, SomeException)
import qualified Data.ByteString as BS
import Data.Char (toLower)
import System.Directory
  ( listDirectory, doesDirectoryExist, doesFileExist
  , getFileSize, getModificationTime
  )
import System.FilePath ((</>), takeExtension)

import Mp3Inventory.Types
import Mp3Inventory.ID3v1
import Mp3Inventory.ID3v2

-- | File extensions we support scanning
supportedExtensions :: [String]
supportedExtensions = [".mp3"]

-- | Check if a file has a supported extension
isSupportedFile :: FilePath -> Bool
isSupportedFile fp = map toLower (takeExtension fp) `elem` supportedExtensions

-- | Recursively scan a directory for music files
scanDirectory :: FilePath -> IO ScanResult
scanDirectory rootDir = do
  (files, errors) <- go rootDir
  pure ScanResult
    { srFiles   = files
    , srErrors  = errors
    , srTotal   = length files + length errors
    , srScanned = length files
    }
  where
    go dir = do
      entries <- try (listDirectory dir) :: IO (Either SomeException [FilePath])
      case entries of
        Left err -> pure ([], [(dir, show err)])
        Right names -> do
          results <- mapM (processEntry dir) names
          let (allFiles, allErrors) = foldl combine ([], []) results
          pure (allFiles, allErrors)

    combine (fs, es) (fs', es') = (fs ++ fs', es ++ es')

    processEntry dir name = do
      let path = dir </> name
      isDir <- doesDirectoryExist path
      if isDir
        then go path
        else if isSupportedFile path
          then do
            isFile <- doesFileExist path
            if isFile
              then do
                result <- try (readMusicFile path) :: IO (Either SomeException MusicFile)
                case result of
                  Left err   -> pure ([], [(path, show err)])
                  Right mf   -> pure ([mf], [])
              else pure ([], [])
          else pure ([], [])

-- | Read a single music file, parsing its ID3 tags
readMusicFile :: FilePath -> IO MusicFile
readMusicFile path = do
  size <- getFileSize path
  modTime <- getModificationTime path

  -- Read ID3v2 from the beginning (up to 1MB should be more than enough)
  let headerReadSize = min (fromIntegral size) (1024 * 1024)
  headerBytes <- BS.readFile path >>= \full -> pure (BS.take headerReadSize full)
  let v2tag = parseID3v2 headerBytes

  -- Read ID3v1 from the last 128 bytes
  v1tag <- if size >= fromIntegral id3v1TagSize
    then do
      full <- BS.readFile path
      let tail128 = BS.drop (BS.length full - id3v1TagSize) full
      pure (parseID3v1 tail128)
    else pure Nothing

  pure MusicFile
    { mfPath     = path
    , mfSize     = size
    , mfModified = modTime
    , mfTags     = ID3Tag { tagV1 = v1tag, tagV2 = v2tag }
    }
