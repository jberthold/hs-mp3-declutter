{-# LANGUAGE OverloadedStrings #-}
{-# LANGUAGE GADTs #-}
module Mp3Inventory.ScannerSpec (spec) where

import Test.Hspec
import Mp3Inventory.Scanner
import Mp3Inventory.Types

spec :: Spec
spec = describe "Scanner" $ do

  describe "scanDirectory" $ do

    it "finds all music files in test-files directory" $ do
      result <- scanDirectory "test-files"
      -- 19 MP3s + 4 OGGs + 16 WMAs = 39 files
      srScanned result `shouldSatisfy` (>= 39)
      srErrors result `shouldBe` []

    it "returns empty for non-existent directory" $ do
      result <- scanDirectory "non-existent-dir-12345"
      srScanned result `shouldBe` 0
      length (srErrors result) `shouldSatisfy` (> 0)

    it "picks up .mp3, .ogg, and .wma files" $ do
      result <- scanDirectory "test-files"
      let formats = map mfFormat (srFiles result)
      formats `shouldSatisfy` elem FormatMP3
      formats `shouldSatisfy` elem FormatOGG
      formats `shouldSatisfy` elem FormatWMA

  describe "readMusicFile" $ do

    it "reads a music file and extracts both ID3v1 and ID3v2 tags" $ do
      mf <- readMusicFile "test-files/Christof Sänger - Over The Rainbow.mp3"
      case mfTags mf of
        MkTags (MP3Tags v2 v1) -> do
          fmap tagSource v2 `shouldBe` Just TagID3v2_3
          fmap tagSource v1 `shouldBe` Just TagID3v1
        _ -> expectationFailure "Expected MP3Tags"

    it "file size is positive" $ do
      mf <- readMusicFile "test-files/Jim Hall - stella by starlight.mp3"
      mfSize mf `shouldSatisfy` (> 0)

  describe "supportedExtensions" $ do

    it "includes .mp3" $
      supportedExtensions `shouldSatisfy` elem ".mp3"

    it "includes .ogg" $
      supportedExtensions `shouldSatisfy` elem ".ogg"

    it "includes .wma" $
      supportedExtensions `shouldSatisfy` elem ".wma"
