{-# LANGUAGE OverloadedStrings #-}
module Mp3Inventory.ID3v1Spec (spec) where

import Test.Hspec
import qualified Data.ByteString as BS
import Mp3Inventory.ID3v1
import Mp3Inventory.Types

spec :: Spec
spec = describe "ID3v1 Parser" $ do

  describe "parseID3v1" $ do

    it "returns Nothing for data shorter than 128 bytes" $
      parseID3v1 (BS.replicate 100 0) `shouldBe` Nothing

    it "returns Nothing for data without TAG header" $
      parseID3v1 (BS.replicate 128 0) `shouldBe` Nothing

    it "parses a minimal ID3v1 tag" $ do
      let tag = buildV1Tag "Test Title" "Test Artist" "Test Album" "2024" "" 0 255
      case parseID3v1 tag of
        Nothing -> expectationFailure "Expected a parsed tag"
        Just t  -> do
          v1Title t `shouldBe` "Test Title"
          v1Artist t `shouldBe` "Test Artist"
          v1Album t `shouldBe` "Test Album"
          v1Year t `shouldBe` "2024"

    it "parses ID3v1.1 track number" $ do
      let tag = buildV1_1Tag "Song" "Artist" "Album" "2020" "" 7 8
      case parseID3v1 tag of
        Nothing -> expectationFailure "Expected a parsed tag"
        Just t  -> do
          v1Track t `shouldBe` Just 7
          v1Genre t `shouldBe` Just 8

    it "treats genre 255 as Nothing" $ do
      let tag = buildV1Tag "T" "A" "Al" "2000" "" 0 255
      case parseID3v1 tag of
        Nothing -> expectationFailure "Expected a parsed tag"
        Just t  -> v1Genre t `shouldBe` Nothing

    it "parses real MP3 file ID3v1 tag" $ do
      bs <- BS.readFile "test-files/Christof Sänger - Over The Rainbow.mp3"
      let tail128 = BS.drop (BS.length bs - id3v1TagSize) bs
      case parseID3v1 tail128 of
        Nothing -> expectationFailure "Expected ID3v1 tag"
        Just t  -> do
          v1Title t `shouldBe` "Over The Rainbow"
          v1Album t `shouldBe` "Reflections on Art Tatum"
          v1Year t `shouldBe` "2006"

    it "parses Stan Getz file ID3v1 tag" $ do
      bs <- BS.readFile "test-files/Stan Getz & Chet Baker - Stella By Starlight.mp3"
      let tail128 = BS.drop (BS.length bs - id3v1TagSize) bs
      case parseID3v1 tail128 of
        Nothing -> expectationFailure "Expected ID3v1 tag"
        Just t  -> do
          v1Title t `shouldBe` "Stella by Starlight"
          v1Artist t `shouldBe` "Chet Baker & Stan Getz"
          v1Year t `shouldBe` "2000"

-- Helper to build an ID3v1 tag (without v1.1 track)
buildV1Tag :: BS.ByteString -> BS.ByteString -> BS.ByteString
           -> BS.ByteString -> BS.ByteString -> Int -> Int -> BS.ByteString
buildV1Tag title artist album year comment _track genre =
  BS.concat
    [ "TAG"
    , padTo 30 title
    , padTo 30 artist
    , padTo 30 album
    , padTo 4 year
    , padTo 30 comment
    , BS.singleton (fromIntegral genre)
    ]

-- Helper to build an ID3v1.1 tag (with track number)
buildV1_1Tag :: BS.ByteString -> BS.ByteString -> BS.ByteString
             -> BS.ByteString -> BS.ByteString -> Int -> Int -> BS.ByteString
buildV1_1Tag title artist album year comment track genre =
  BS.concat
    [ "TAG"
    , padTo 30 title
    , padTo 30 artist
    , padTo 30 album
    , padTo 4 year
    , padTo 28 comment  -- 28 bytes comment
    , BS.singleton 0    -- null separator
    , BS.singleton (fromIntegral track)  -- track number
    , BS.singleton (fromIntegral genre)
    ]

padTo :: Int -> BS.ByteString -> BS.ByteString
padTo n bs = BS.take n (bs <> BS.replicate n 0)
