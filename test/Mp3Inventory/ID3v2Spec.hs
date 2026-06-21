{-# LANGUAGE OverloadedStrings #-}
module Mp3Inventory.ID3v2Spec (spec) where

import Test.Hspec
import qualified Data.ByteString as BS
import Mp3Inventory.ID3v2
import Mp3Inventory.Types

spec :: Spec
spec = describe "ID3v2 Parser" $ do

  describe "parseID3v2" $ do

    it "returns Nothing for empty data" $
      parseID3v2 BS.empty `shouldBe` Nothing

    it "returns Nothing for non-ID3 data" $
      parseID3v2 (BS.replicate 100 0xFF) `shouldBe` Nothing

    it "parses Christof Sänger file" $ do
      bs <- BS.readFile "test-files/Christof Sänger - Over The Rainbow.mp3"
      case parseID3v2 bs of
        Nothing -> expectationFailure "Expected ID3v2 tag"
        Just t  -> do
          tagSource t `shouldBe` TagID3v2_3
          tagTitle t `shouldBe` Just "Over The Rainbow"
          tagAlbum t `shouldBe` Just "Reflections on Art Tatum"
          tagYear t `shouldBe` Just "2006"
          tagTrack t `shouldBe` Just "3"
          tagGenre t `shouldBe` Just "(8)Jazz"

    it "parses artist with UTF-16 encoding" $ do
      -- Christof Sänger has a UTF-16 encoded artist name (ä)
      bs <- BS.readFile "test-files/Christof Sänger - Over The Rainbow.mp3"
      case parseID3v2 bs of
        Nothing -> expectationFailure "Expected ID3v2 tag"
        Just t  -> do
          tagArtist t `shouldBe` Just "Christof S\228nger"

    it "parses Stan Getz file" $ do
      bs <- BS.readFile "test-files/Stan Getz & Chet Baker - Stella By Starlight.mp3"
      case parseID3v2 bs of
        Nothing -> expectationFailure "Expected ID3v2 tag"
        Just t  -> do
          tagSource t `shouldBe` TagID3v2_3

    it "parses Chet Baker file" $ do
      bs <- BS.readFile "test-files/chet baker - my funny valentine (short).mp3"
      case parseID3v2 bs of
        Nothing -> expectationFailure "Expected ID3v2 tag"
        Just t  -> do
          tagSource t `shouldBe` TagID3v2_3

    it "parses St Germain file" $ do
      bs <- BS.readFile "test-files/St Germain-La Goutte d'Or.mp3"
      case parseID3v2 bs of
        Nothing -> expectationFailure "Expected ID3v2 tag"
        Just t  -> do
          tagSource t `shouldBe` TagID3v2_3
          tagTitle t `shouldBe` Just "La Goutte d'Or"

    it "parses all test MP3 files without crashing" $ do
      let testFiles =
            [ "test-files/04 Don't Waste Your Time.mp3"
            , "test-files/05 - vai minha tristeza.mp3"
            , "test-files/10 - Fever (Various Artists).mp3"
            , "test-files/Baares - Track 07.mp3"
            , "test-files/De-Phazz-Dummes_Spiel(Daily_Lama).mp3"
            , "test-files/Howard Johnson - Lower Egypt.mp3"
            , "test-files/Jim Hall - stella by starlight.mp3"
            , "test-files/Peter Gabriel - Shaking the Tree (Secret World Live CD 1).mp3"
            , "test-files/Quincy Jones - Body Heat (01) Body Heat.mp3"
            , "test-files/The Ventures - Hawaii Five-O.mp3"
            , "test-files/thrillisgoneGS.mp3"
            , "test-files/Wes Montgomery - I'm Just a Lucky So and So.mp3"
            ]
      mapM_ (\f -> do
        bs <- BS.readFile f
        case parseID3v2 bs of
          Nothing -> expectationFailure $ "Expected ID3v2 tag in: " ++ f
          Just _  -> pure ()
        ) testFiles
