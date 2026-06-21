{-# LANGUAGE OverloadedStrings #-}
module Mp3Inventory.OggVorbis
  ( parseOggVorbis
  ) where

import qualified Data.ByteString as BS
import qualified Data.ByteString.Lazy as BL
import Data.Binary.Get
import qualified Data.Text as T
import qualified Data.Text.Encoding as TE

import Mp3Inventory.Types

-- | Parse Vorbis Comments from an OGG Vorbis file.
-- Searches through Ogg pages for the Vorbis Comment header (type 0x03).
parseOggVorbis :: BS.ByteString -> Maybe AudioTag
parseOggVorbis bs = findVorbisComment bs 0

-- | Scan through Ogg pages to find the Vorbis Comment header
findVorbisComment :: BS.ByteString -> Int -> Maybe AudioTag
findVorbisComment bs offset
  | offset + 27 > BS.length bs = Nothing
  | BS.take 4 (BS.drop offset bs) /= "OggS" = Nothing
  | otherwise =
      let numSegments = fromIntegral (BS.index bs (offset + 26))
          segTableEnd = offset + 27 + numSegments
      in if segTableEnd > BS.length bs
         then Nothing
         else
           let segTable = BS.take numSegments (BS.drop (offset + 27) bs)
               pageDataSize = sum (map fromIntegral (BS.unpack segTable))
               pageData = BS.take pageDataSize (BS.drop segTableEnd bs)
               nextPage = segTableEnd + pageDataSize
           in -- Check if this page contains \x03vorbis (comment header)
              if BS.length pageData >= 7 && BS.take 7 pageData == "\x03vorbis"
              then parseVorbisCommentBlock (BS.drop 7 pageData)
              else findVorbisComment bs nextPage

-- | Parse the Vorbis Comment block (after the "\x03vorbis" header).
-- Layout: vendor_length(LE32) + vendor_string + comment_count(LE32) + comments...
-- Each comment: length(LE32) + "KEY=value" (UTF-8)
parseVorbisCommentBlock :: BS.ByteString -> Maybe AudioTag
parseVorbisCommentBlock bs =
  case runGetOrFail getVorbisComments (BL.fromStrict bs) of
    Left _          -> Nothing
    Right (_, _, c) -> Just c

getVorbisComments :: Get AudioTag
getVorbisComments = do
  -- Vendor string
  vendorLen <- getWord32le
  _vendor <- getByteString (fromIntegral vendorLen)

  -- Comment count
  commentCount <- getWord32le
  comments <- mapM (const getOneComment) [1..commentCount]

  let lookup' key = case filter (\(k, _) -> T.toLower k == key) comments of
        ((_, v):_) -> Just v
        []         -> Nothing

  pure AudioTag
    { tagSource  = TagVorbisComment
    , tagTitle   = lookup' "title"
    , tagArtist  = lookup' "artist"
    , tagAlbum   = lookup' "album"
    , tagYear    = lookup' "year" `orElse` (T.take 4 <$> lookup' "date")
    , tagTrack   = lookup' "tracknumber" `orElse` lookup' "track"
    , tagGenre   = lookup' "genre"
    , tagComment = lookup' "comment" `orElse` lookup' "description"
    }

orElse :: Maybe a -> Maybe a -> Maybe a
orElse (Just x) _ = Just x
orElse Nothing  y = y

getOneComment :: Get (T.Text, T.Text)
getOneComment = do
  len <- getWord32le
  raw <- getByteString (fromIntegral len)
  let text = case TE.decodeUtf8' raw of
               Right t -> t
               Left _  -> TE.decodeLatin1 raw
      (key, rest) = T.break (== '=') text
      value = if T.null rest then "" else T.drop 1 rest
  pure (key, value)
