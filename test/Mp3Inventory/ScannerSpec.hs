{-# LANGUAGE OverloadedStrings #-}
module Mp3Inventory.ScannerSpec (spec) where

import Test.Hspec
import Mp3Inventory.Scanner
import Mp3Inventory.Types

spec :: Spec
spec = describe "Scanner" $ do

  describe "scanDirectory" $ do

    it "finds all MP3 files in test-files directory" $ do
      result <- scanDirectory "test-files"
      srScanned result `shouldSatisfy` (>= 19)  -- we know there are ~19 MP3s
      srErrors result `shouldBe` []

    it "returns empty for non-existent directory" $ do
      result <- scanDirectory "non-existent-dir-12345"
      srScanned result `shouldBe` 0
      length (srErrors result) `shouldSatisfy` (> 0)

    it "only picks up .mp3 files, not .wma or .ogg" $ do
      result <- scanDirectory "test-files"
      -- test-files also contains .wma and .ogg files which should be skipped
      let paths = map mfPath (srFiles result)
      all (\p -> ".mp3" `elem` [drop (length p - 4) p]) paths `shouldBe` True

  describe "readMusicFile" $ do

    it "reads a music file and extracts both ID3v1 and ID3v2 tags" $ do
      mf <- readMusicFile "test-files/Christof Sänger - Over The Rainbow.mp3"
      tagV1 (mfTags mf) `shouldSatisfy` (/= Nothing)
      tagV2 (mfTags mf) `shouldSatisfy` (/= Nothing)

    it "file size is positive" $ do
      mf <- readMusicFile "test-files/Jim Hall - stella by starlight.mp3"
      mfSize mf `shouldSatisfy` (> 0)

  describe "supportedExtensions" $ do

    it "includes .mp3" $
      supportedExtensions `shouldSatisfy` elem ".mp3"
