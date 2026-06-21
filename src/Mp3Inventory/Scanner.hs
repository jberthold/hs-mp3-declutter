{-# LANGUAGE OverloadedStrings #-}
module Mp3Inventory.Scanner
  ( scanDirectory
  , readMusicFile
  , supportedExtensions
  , formatForExtension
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
import Mp3Inventory.OggVorbis
import Mp3Inventory.WmaAsf

-- | File extensions we support scanning
supportedExtensions :: [String]
supportedExtensions = [".mp3", ".ogg", ".wma"]

-- | Determine the audio format from file extension
formatForExtension :: FilePath -> Maybe AudioFormat
formatForExtension fp = case map toLower (takeExtension fp) of
  ".mp3" -> Just FormatMP3
  ".ogg" -> Just FormatOGG
  ".wma" -> Just FormatWMA
  _      -> Nothing

-- | Check if a file has a supported extension
isSupportedFile :: FilePath -> Bool
isSupportedFile fp = formatForExtension fp /= Nothing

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

-- | Read a single music file, parsing its tags based on format
readMusicFile :: FilePath -> IO MusicFile
readMusicFile path = do
  size <- getFileSize path
  modTime <- getModificationTime path
  fileData <- BS.readFile path

  let fmt = case formatForExtension path of
              Just f  -> f
              Nothing -> FormatMP3  -- shouldn't happen if isSupportedFile is used

  tags <- case fmt of
    FormatMP3 -> readMP3Tags fileData size
    FormatOGG -> pure $ maybe [] (:[]) (parseOggVorbis fileData)
    FormatWMA -> pure $ maybe [] (:[]) (parseWmaAsf fileData)

  pure MusicFile
    { mfPath     = path
    , mfSize     = size
    , mfModified = modTime
    , mfFormat   = fmt
    , mfTags     = tags
    }

-- | Read ID3v1 and ID3v2 tags from MP3 file data
readMP3Tags :: BS.ByteString -> Integer -> IO [AudioTag]
readMP3Tags fileData size = do
  let headerReadSize = min (fromIntegral size) (1024 * 1024)
      headerBytes = BS.take headerReadSize fileData
      v2tag = parseID3v2 headerBytes
      v1tag = if size >= fromIntegral id3v1TagSize
              then parseID3v1 (BS.drop (BS.length fileData - id3v1TagSize) fileData)
              else Nothing
  pure $ maybe [] (:[]) v2tag ++ maybe [] (:[]) v1tag
