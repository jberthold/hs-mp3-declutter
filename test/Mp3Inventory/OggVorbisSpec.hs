{-# LANGUAGE OverloadedStrings #-}
module Mp3Inventory.OggVorbisSpec (spec) where

import Test.Hspec
import qualified Data.ByteString as BS
import Mp3Inventory.OggVorbis
import Mp3Inventory.Types

spec :: Spec
spec = describe "OGG Vorbis Parser" $ do

  describe "parseOggVorbis" $ do

    it "returns Nothing for empty data" $
      parseOggVorbis BS.empty `shouldBe` Nothing

    it "returns Nothing for non-OGG data" $
      parseOggVorbis (BS.replicate 100 0xFF) `shouldBe` Nothing

    it "parses Chick Corea - Anna" $ do
      bs <- BS.readFile "test-files/Chick Corea - Anna.ogg"
      case parseOggVorbis bs of
        Nothing -> expectationFailure "Expected Vorbis Comment"
        Just vc -> do
          tagArtist vc `shouldBe` Just "Chick Corea"
          tagTitle vc `shouldBe` Just "Anna"
          tagAlbum vc `shouldBe` Just "Expressions"
          tagTrack vc `shouldBe` Just "13"
          tagYear vc `shouldBe` Just "1994"
          tagGenre vc `shouldBe` Just "play"

    it "parses Chick Corea - Oblivion" $ do
      bs <- BS.readFile "test-files/Chick Corea - Oblivion.ogg"
      case parseOggVorbis bs of
        Nothing -> expectationFailure "Expected Vorbis Comment"
        Just vc -> do
          tagArtist vc `shouldSatisfy` (/= Nothing)
          tagTitle vc `shouldSatisfy` (/= Nothing)

    it "parses Chick Corea - Stella by Starlight" $ do
      bs <- BS.readFile "test-files/Chick Corea - Stella by Starlight.ogg"
      case parseOggVorbis bs of
        Nothing -> expectationFailure "Expected Vorbis Comment"
        Just vc -> do
          tagArtist vc `shouldSatisfy` (/= Nothing)

    it "parses Manu Chao - Por el suelo" $ do
      bs <- BS.readFile "test-files/Manu Chao - Por el suelo.ogg"
      case parseOggVorbis bs of
        Nothing -> expectationFailure "Expected Vorbis Comment"
        Just vc -> do
          tagArtist vc `shouldSatisfy` (/= Nothing)

    it "parses all test OGG files without crashing" $ do
      let testFiles =
            [ "test-files/Chick Corea - Anna.ogg"
            , "test-files/Chick Corea - Oblivion.ogg"
            , "test-files/Chick Corea - Stella by Starlight.ogg"
            , "test-files/Manu Chao - Por el suelo.ogg"
            ]
      mapM_ (\f -> do
        bs <- BS.readFile f
        case parseOggVorbis bs of
          Nothing -> expectationFailure $ "Expected Vorbis Comment in: " ++ f
          Just _  -> pure ()
        ) testFiles
