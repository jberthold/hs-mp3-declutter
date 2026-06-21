{-# LANGUAGE OverloadedStrings #-}
{-# LANGUAGE DataKinds #-}
{-# LANGUAGE GADTs #-}
{-# LANGUAGE KindSignatures #-}
{-# LANGUAGE StandaloneDeriving #-}
module Mp3Inventory.Types
  ( MusicFile(..)
  , AudioTag(..)
  , TagSource(..)
  , AudioFormat(..)
  , FormatTags(..)
  , SomeTags(..)
  , ScanResult(..)
  , mfFormat
  , emptyTag
  ) where

import Data.Kind (Type)
import Data.Text (Text)
import Data.Time.Clock (UTCTime)

-- | Identifies the origin/format of the tag data.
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

-- | GADT indexed by AudioFormat, encoding the tag structure per format.
-- MP3 files can have both ID3v2 and ID3v1 tags; OGG and WMA have one tag each.
data FormatTags :: AudioFormat -> Type where
  MP3Tags :: !(Maybe AudioTag) -> !(Maybe AudioTag) -> FormatTags 'FormatMP3
  OggTag  :: !(Maybe AudioTag) -> FormatTags 'FormatOGG
  WmaTag  :: !(Maybe AudioTag) -> FormatTags 'FormatWMA

deriving instance Show (FormatTags fmt)
deriving instance Eq (FormatTags fmt)

-- | Existential wrapper to store FormatTags of any format.
data SomeTags where
  MkTags :: FormatTags fmt -> SomeTags

instance Show SomeTags where
  show (MkTags t) = show t

instance Eq SomeTags where
  MkTags (MP3Tags a1 b1) == MkTags (MP3Tags a2 b2) = a1 == a2 && b1 == b2
  MkTags (OggTag a)      == MkTags (OggTag b)       = a == b
  MkTags (WmaTag a)      == MkTags (WmaTag b)       = a == b
  _                      == _                        = False

data MusicFile = MusicFile
  { mfPath     :: !FilePath
  , mfSize     :: !Integer
  , mfModified :: !UTCTime
  , mfTags     :: !SomeTags
  } deriving (Show, Eq)

-- | Derive the audio format from the tags constructor.
mfFormat :: MusicFile -> AudioFormat
mfFormat mf = case mfTags mf of
  MkTags (MP3Tags _ _) -> FormatMP3
  MkTags (OggTag _)    -> FormatOGG
  MkTags (WmaTag _)    -> FormatWMA

data ScanResult = ScanResult
  { srFiles    :: ![MusicFile]
  , srErrors   :: ![(FilePath, String)]
  , srTotal    :: !Int
  , srScanned  :: !Int
  } deriving (Show)

emptyTag :: TagSource -> AudioTag
emptyTag src = AudioTag src Nothing Nothing Nothing Nothing Nothing Nothing Nothing
