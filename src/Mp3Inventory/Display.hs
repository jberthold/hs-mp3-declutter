{-# LANGUAGE OverloadedStrings #-}
{-# LANGUAGE GADTs #-}
module Mp3Inventory.Display
  ( formatMusicFile
  , formatMusicFileVerbose
  , formatAudioTag
  , formatFormatInfo
  ) where

import Control.Applicative ((<|>))
import Data.Maybe (fromMaybe)
import qualified Data.Text as T

import Mp3Inventory.Types

-- | Format a MusicFile as a multi-line Text summary (non-verbose).
formatMusicFile :: MusicFile -> T.Text
formatMusicFile mf = T.unlines
  [ T.pack (mfPath mf)
  , "  Artist: " <> pickField tagArtist mf
  , "  Title:  " <> pickField tagTitle mf
  , "  Album:  " <> pickField tagAlbum mf
  , "  Year:   " <> pickField tagYear mf
  ]

-- | Format a MusicFile as a multi-line Text summary (verbose, includes all fields).
formatMusicFileVerbose :: MusicFile -> T.Text
formatMusicFileVerbose mf = T.unlines
  [ T.pack (mfPath mf)
  , "  Artist: " <> pickField tagArtist mf
  , "  Title:  " <> pickField tagTitle mf
  , "  Album:  " <> pickField tagAlbum mf
  , "  Year:   " <> pickField tagYear mf
  , "  Track:  " <> pickOptional tagTrack mf
  , "  Genre:  " <> pickOptional tagGenre mf
  , "  Size:   " <> T.pack (show (mfSize mf)) <> " bytes"
  , "  Format: " <> T.pack (formatFormatInfo mf)
  ]

-- | Format a single AudioTag as multi-line Text.
formatAudioTag :: AudioTag -> T.Text
formatAudioTag tag = T.unlines
  [ "  Source: " <> T.pack (show (tagSource tag))
  , "  Title:  " <> fromMaybe "" (tagTitle tag)
  , "  Artist: " <> fromMaybe "" (tagArtist tag)
  , "  Album:  " <> fromMaybe "" (tagAlbum tag)
  , "  Year:   " <> fromMaybe "" (tagYear tag)
  , "  Track:  " <> fromMaybe "-" (tagTrack tag)
  , "  Genre:  " <> fromMaybe "-" (tagGenre tag)
  ]

-- | Produce a format description string for a MusicFile.
formatFormatInfo :: MusicFile -> String
formatFormatInfo mf = case mfTags mf of
  MkTags (MP3Tags v2 v1) ->
    "MP3"
    ++ maybe "" (\t -> " [" ++ show (tagSource t) ++ "]") v2
    ++ maybe "" (\t -> " [" ++ show (tagSource t) ++ "]") v1
  MkTags (OggTag mt) ->
    "OGG Vorbis" ++ maybe "" (const " [Vorbis Comment]") mt
  MkTags (WmaTag mt) ->
    "WMA" ++ maybe "" (const " [ASF]") mt

-- | Pick a field value, preferring ID3v2 over ID3v1 for MP3 files.
-- Returns empty text if no value is available.
pickField :: (AudioTag -> Maybe T.Text) -> MusicFile -> T.Text
pickField f mf = fromMaybe "" (pickMaybe f mf)

-- | Pick an optional field value, showing "-" when absent.
pickOptional :: (AudioTag -> Maybe T.Text) -> MusicFile -> T.Text
pickOptional f mf = fromMaybe "-" (pickMaybe f mf)

-- | Internal: extract first available value for a field across tags.
pickMaybe :: (AudioTag -> Maybe T.Text) -> MusicFile -> Maybe T.Text
pickMaybe f mf = case mfTags mf of
  MkTags (MP3Tags v2 v1) -> (f =<< v2) <|> (f =<< v1)
  MkTags (OggTag mt)     -> f =<< mt
  MkTags (WmaTag mt)     -> f =<< mt
