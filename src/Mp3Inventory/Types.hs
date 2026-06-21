{-# LANGUAGE OverloadedStrings #-}
module Mp3Inventory.Types
  ( MusicFile(..)
  , AudioTag(..)
  , TagSource(..)
  , AudioFormat(..)
  , ScanResult(..)
  , emptyTag
  ) where

import Data.Text (Text)
import Data.Time.Clock (UTCTime)

-- | Identifies the origin/format of the tag data.
-- Extends the old ID3v2Version enum to cover all tag types.
data TagSource
  = TagID3v1
  | TagID3v2_2
  | TagID3v2_3
  | TagID3v2_4
  | TagVorbisComment
  | TagAsf
  deriving (Show, Eq, Ord)

-- | Uniform tag type for all audio formats.
-- All fields are optional; the source identifies which tag format was parsed.
data AudioTag = AudioTag
  { tagSource  :: !TagSource
  , tagTitle   :: !(Maybe Text)
  , tagArtist  :: !(Maybe Text)
  , tagAlbum   :: !(Maybe Text)
  , tagYear    :: !(Maybe Text)
  , tagTrack   :: !(Maybe Text)
  , tagGenre   :: !(Maybe Text)
  , tagComment :: !(Maybe Text)
  } deriving (Show, Eq)

data AudioFormat = FormatMP3 | FormatOGG | FormatWMA
  deriving (Show, Eq, Ord)

data MusicFile = MusicFile
  { mfPath     :: !FilePath
  , mfSize     :: !Integer
  , mfModified :: !UTCTime
  , mfFormat   :: !AudioFormat
  , mfTags     :: ![AudioTag]
  } deriving (Show, Eq)

data ScanResult = ScanResult
  { srFiles    :: ![MusicFile]
  , srErrors   :: ![(FilePath, String)]
  , srTotal    :: !Int
  , srScanned  :: !Int
  } deriving (Show)

emptyTag :: TagSource -> AudioTag
emptyTag src = AudioTag src Nothing Nothing Nothing Nothing Nothing Nothing Nothing
