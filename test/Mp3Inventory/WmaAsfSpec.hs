{-# LANGUAGE OverloadedStrings #-}
module Mp3Inventory.WmaAsfSpec (spec) where

import Test.Hspec
import qualified Data.ByteString as BS
import Mp3Inventory.WmaAsf
import Mp3Inventory.Types

spec :: Spec
spec = describe "WMA/ASF Parser" $ do

  describe "parseWmaAsf" $ do

    it "returns Nothing for empty data" $
      parseWmaAsf BS.empty `shouldBe` Nothing

    it "returns Nothing for non-ASF data" $
      parseWmaAsf (BS.replicate 100 0xFF) `shouldBe` Nothing

    it "parses Elina Duni - Ces Petits Riens" $ do
      bs <- BS.readFile "test-files/Elina Duni - Ces Petits Riens.wma"
      case parseWmaAsf bs of
        Nothing -> expectationFailure "Expected ASF tags"
        Just asf -> do
          tagTitle asf `shouldBe` Just "Ces Petits Riens"
          tagArtist asf `shouldBe` Just "Elina Duni"
          tagAlbum asf `shouldBe` Just "Baresha"
          tagTrack asf `shouldBe` Just "4"

    it "parses George Benson - On Broadway" $ do
      bs <- BS.readFile "test-files/George Benson - On Broadway.wma"
      case parseWmaAsf bs of
        Nothing -> expectationFailure "Expected ASF tags"
        Just asf -> do
          tagTitle asf `shouldSatisfy` (/= Nothing)
          tagArtist asf `shouldSatisfy` (/= Nothing)

    it "parses Miles Davis - Blues For Pablo" $ do
      bs <- BS.readFile "test-files/Miles Davis - Blues For Pablo.wma"
      case parseWmaAsf bs of
        Nothing -> expectationFailure "Expected ASF tags"
        Just asf -> do
          tagArtist asf `shouldSatisfy` (/= Nothing)

    it "parses Herbie Hancock - Watermelon Man" $ do
      bs <- BS.readFile "test-files/Herbie Hancock - Watermelon Man.wma"
      case parseWmaAsf bs of
        Nothing -> expectationFailure "Expected ASF tags"
        Just asf -> do
          tagTitle asf `shouldSatisfy` (/= Nothing)

    it "parses all test WMA files without crashing" $ do
      let testFiles =
            [ "test-files/Billy Cobham - a. Snoopy's Search b. Red Baron.wma"
            , "test-files/cassandra wilson_you don't know what love is.wma"
            , "test-files/Desafinado (1).wma"
            , "test-files/dianne reeves_in a sentimental mood.wma"
            , "test-files/dianne reeves_speak low.wma"
            , "test-files/dinah washington_you don't know what love is.wma"
            , "test-files/Elina Duni - Ces Petits Riens.wma"
            , "test-files/Elina Duni - Lule.wma"
            , "test-files/George Benson - On Broadway.wma"
            , "test-files/Herbie Hancock - Watermelon Man.wma"
            , "test-files/jobim_desafinado.wma"
            , "test-files/McCoy Tyner - You'll Never Get To Heaven....wma"
            , "test-files/Miles Davis - Blues For Pablo.wma"
            , "test-files/Miles Davis - Corcovado.wma"
            , "test-files/sarah vaughan_come rain and come shine.wma"
            , "test-files/sarah vaughn - smilin' hour.wma"
            ]
      mapM_ (\f -> do
        bs <- BS.readFile f
        case parseWmaAsf bs of
          Nothing -> expectationFailure $ "Expected ASF tags in: " ++ f
          Just _  -> pure ()
        ) testFiles
