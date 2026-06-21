{-# LANGUAGE OverloadedStrings #-}
{-# LANGUAGE GADTs #-}
module Mp3Inventory.DisplaySpec (spec) where

import Test.Hspec
import qualified Data.Text as T
import Data.Time.Clock (UTCTime(..))
import Data.Time.Calendar (fromGregorian)

import Mp3Inventory.Types
import Mp3Inventory.Display

-- Helper to build a test MusicFile
mkMp3File :: Maybe AudioTag -> Maybe AudioTag -> MusicFile
mkMp3File v2 v1 = MusicFile
  { mfPath     = "/music/test.mp3"
  , mfSize     = 5000000
  , mfModified = UTCTime (fromGregorian 2024 1 15) 0
  , mfTags     = MkTags (MP3Tags v2 v1)
  }

mkOggFile :: Maybe AudioTag -> MusicFile
mkOggFile mt = MusicFile
  { mfPath     = "/music/test.ogg"
  , mfSize     = 3000000
  , mfModified = UTCTime (fromGregorian 2024 3 10) 0
  , mfTags     = MkTags (OggTag mt)
  }

sampleV2Tag :: AudioTag
sampleV2Tag = AudioTag
  { tagSource  = TagID3v2_3
  , tagTitle   = Just "My Song"
  , tagArtist  = Just "The Artist"
  , tagAlbum   = Just "The Album"
  , tagYear    = Just "2023"
  , tagTrack   = Just "5"
  , tagGenre   = Just "Jazz"
  , tagComment = Nothing
  }

sampleV1Tag :: AudioTag
sampleV1Tag = AudioTag
  { tagSource  = TagID3v1
  , tagTitle   = Just "My Song v1"
  , tagArtist  = Just "Artist v1"
  , tagAlbum   = Just "Album v1"
  , tagYear    = Just "2020"
  , tagTrack   = Just "3"
  , tagGenre   = Just "8"
  , tagComment = Nothing
  }

spec :: Spec
spec = describe "Display" $ do

  describe "formatMusicFile" $ do

    it "includes file path" $ do
      let mf = mkMp3File (Just sampleV2Tag) Nothing
          output = formatMusicFile mf
      output `shouldSatisfy` T.isInfixOf "/music/test.mp3"

    it "includes artist and title" $ do
      let mf = mkMp3File (Just sampleV2Tag) Nothing
          output = formatMusicFile mf
      output `shouldSatisfy` T.isInfixOf "The Artist"
      output `shouldSatisfy` T.isInfixOf "My Song"

    it "does not include track or genre in non-verbose mode" $ do
      let mf = mkMp3File (Just sampleV2Tag) Nothing
          output = formatMusicFile mf
      output `shouldSatisfy` (not . T.isInfixOf "Track:")
      output `shouldSatisfy` (not . T.isInfixOf "Genre:")

  describe "formatMusicFileVerbose" $ do

    it "includes track and genre" $ do
      let mf = mkMp3File (Just sampleV2Tag) Nothing
          output = formatMusicFileVerbose mf
      output `shouldSatisfy` T.isInfixOf "5"
      output `shouldSatisfy` T.isInfixOf "Jazz"

    it "includes file size" $ do
      let mf = mkMp3File (Just sampleV2Tag) Nothing
          output = formatMusicFileVerbose mf
      output `shouldSatisfy` T.isInfixOf "5000000 bytes"

    it "includes format info" $ do
      let mf = mkMp3File (Just sampleV2Tag) Nothing
          output = formatMusicFileVerbose mf
      output `shouldSatisfy` T.isInfixOf "MP3"
      output `shouldSatisfy` T.isInfixOf "TagID3v2_3"

  describe "field preference" $ do

    it "prefers ID3v2 over ID3v1" $ do
      let mf = mkMp3File (Just sampleV2Tag) (Just sampleV1Tag)
          output = formatMusicFile mf
      output `shouldSatisfy` T.isInfixOf "The Artist"
      output `shouldSatisfy` (not . T.isInfixOf "Artist v1")

    it "falls back to ID3v1 when ID3v2 field is missing" $ do
      let v2NoArtist = sampleV2Tag { tagArtist = Nothing }
          mf = mkMp3File (Just v2NoArtist) (Just sampleV1Tag)
          output = formatMusicFile mf
      output `shouldSatisfy` T.isInfixOf "Artist v1"

  describe "formatAudioTag" $ do

    it "formats a tag with all fields" $ do
      let output = formatAudioTag sampleV2Tag
      output `shouldSatisfy` T.isInfixOf "TagID3v2_3"
      output `shouldSatisfy` T.isInfixOf "My Song"
      output `shouldSatisfy` T.isInfixOf "The Artist"
      output `shouldSatisfy` T.isInfixOf "The Album"

    it "shows dash for missing optional fields" $ do
      let tag = (emptyTag TagVorbisComment) { tagTitle = Just "Untitled" }
          output = formatAudioTag tag
      output `shouldSatisfy` T.isInfixOf "-"
      output `shouldSatisfy` T.isInfixOf "Untitled"

  describe "formatFormatInfo" $ do

    it "shows OGG Vorbis for ogg files" $ do
      let mf = mkOggFile (Just (emptyTag TagVorbisComment))
      formatFormatInfo mf `shouldBe` "OGG Vorbis [Vorbis Comment]"

    it "shows MP3 with tag versions" $ do
      let mf = mkMp3File (Just sampleV2Tag) (Just sampleV1Tag)
      formatFormatInfo mf `shouldBe` "MP3 [TagID3v2_3] [TagID3v1]"
