{-# LANGUAGE OverloadedStrings #-}
module Mp3Inventory.ID3v1
  ( parseID3v1
  , id3v1TagSize
  ) where

import qualified Data.ByteString as BS
import qualified Data.Text as T
import qualified Data.Text.Encoding as TE
import Mp3Inventory.Types

-- | ID3v1 tag is always 128 bytes at the end of the file
id3v1TagSize :: Int
id3v1TagSize = 128

-- | Parse an ID3v1 tag from exactly 128 bytes.
-- Returns Nothing if the bytes don't start with "TAG".
parseID3v1 :: BS.ByteString -> Maybe AudioTag
parseID3v1 bs
  | BS.length bs /= 128 = Nothing
  | BS.take 3 bs /= "TAG" = Nothing
  | otherwise = Just AudioTag
      { tagSource  = TagID3v1
      , tagTitle   = nonEmpty $ decodeField $ BS.take 30 (BS.drop 3 bs)
      , tagArtist  = nonEmpty $ decodeField $ BS.take 30 (BS.drop 33 bs)
      , tagAlbum   = nonEmpty $ decodeField $ BS.take 30 (BS.drop 63 bs)
      , tagYear    = nonEmpty $ decodeField $ BS.take 4 (BS.drop 93 bs)
      , tagComment = nonEmpty $ decodeField commentBytes
      , tagTrack   = fmap (T.pack . show) track
      , tagGenre   = fmap (T.pack . show) genre
      }
  where
    commentArea = BS.take 30 (BS.drop 97 bs)
    -- ID3v1.1: if byte 29 is 0 and byte 30 is non-zero, byte 30 is track number
    isV1_1 = BS.length commentArea == 30
             && BS.index commentArea 28 == 0
             && BS.index commentArea 29 /= 0
    commentBytes = if isV1_1
                   then BS.take 28 commentArea
                   else commentArea
    track = if isV1_1
            then Just (fromIntegral (BS.index commentArea 29) :: Int)
            else Nothing
    genreByte = BS.index bs 127
    genre = if genreByte == 255 then Nothing else Just (fromIntegral genreByte :: Int)

-- | Convert a Text to Maybe Text, returning Nothing for empty strings
nonEmpty :: T.Text -> Maybe T.Text
nonEmpty t = if T.null t then Nothing else Just t

-- | Decode a fixed-width field, stripping trailing nulls and spaces.
-- Tries UTF-8 first, falls back to Latin-1.
decodeField :: BS.ByteString -> T.Text
decodeField = T.strip . stripNulls . decodeLatin1OrUtf8
  where
    stripNulls = T.takeWhile (/= '\0')
    decodeLatin1OrUtf8 raw =
      case TE.decodeUtf8' raw of
        Right t -> t
        Left _  -> TE.decodeLatin1 raw
