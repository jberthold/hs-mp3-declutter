{-# LANGUAGE OverloadedStrings #-}
module Mp3Inventory.Types
  ( MusicFile(..)
  , ID3Tag(..)
  , ID3v1Tag(..)
  , ID3v2Tag(..)
  , ID3v2Version(..)
  , ScanResult(..)
  , emptyID3v1Tag
  , emptyID3v2Tag
  ) where

import Data.Text (Text)
import Data.Time.Clock (UTCTime)

data ID3v2Version = ID3v2_2 | ID3v2_3 | ID3v2_4
  deriving (Show, Eq, Ord)

data ID3v1Tag = ID3v1Tag
  { v1Title   :: !Text
  , v1Artist  :: !Text
  , v1Album   :: !Text
  , v1Year    :: !Text
  , v1Comment :: !Text
  , v1Track   :: !(Maybe Int)
  , v1Genre   :: !(Maybe Int)
  } deriving (Show, Eq)

data ID3v2Tag = ID3v2Tag
  { v2Version :: !ID3v2Version
  , v2Title   :: !(Maybe Text)
  , v2Artist  :: !(Maybe Text)
  , v2Album   :: !(Maybe Text)
  , v2Year    :: !(Maybe Text)
  , v2Track   :: !(Maybe Text)
  , v2Genre   :: !(Maybe Text)
  , v2Comment :: !(Maybe Text)
  } deriving (Show, Eq)

data ID3Tag = ID3Tag
  { tagV1 :: !(Maybe ID3v1Tag)
  , tagV2 :: !(Maybe ID3v2Tag)
  } deriving (Show, Eq)

data MusicFile = MusicFile
  { mfPath     :: !FilePath
  , mfSize     :: !Integer
  , mfModified :: !UTCTime
  , mfTags     :: !ID3Tag
  } deriving (Show, Eq)

data ScanResult = ScanResult
  { srFiles    :: ![MusicFile]
  , srErrors   :: ![(FilePath, String)]
  , srTotal    :: !Int
  , srScanned  :: !Int
  } deriving (Show)

emptyID3v1Tag :: ID3v1Tag
emptyID3v1Tag = ID3v1Tag "" "" "" "" "" Nothing Nothing

emptyID3v2Tag :: ID3v2Tag
emptyID3v2Tag = ID3v2Tag ID3v2_3 Nothing Nothing Nothing Nothing Nothing Nothing Nothing
