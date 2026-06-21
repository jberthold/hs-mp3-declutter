{-# LANGUAGE OverloadedStrings, MultiWayIf #-}
module Mp3Inventory.WmaAsf
  ( parseWmaAsf
  ) where

import qualified Data.ByteString as BS
import qualified Data.ByteString.Lazy as BL
import Data.Binary.Get
import qualified Data.Text as T
import qualified Data.Text.Encoding as TE
import Data.Word (Word16)

import Mp3Inventory.Types

-- ASF GUIDs (raw bytes as stored in files)
asfHeaderGuid :: BS.ByteString
asfHeaderGuid = BS.pack
  [0x30, 0x26, 0xB2, 0x75, 0x8E, 0x66, 0xCF, 0x11,
   0xA6, 0xD9, 0x00, 0xAA, 0x00, 0x62, 0xCE, 0x6C]

contentDescGuid :: BS.ByteString
contentDescGuid = BS.pack
  [0x33, 0x26, 0xB2, 0x75, 0x8E, 0x66, 0xCF, 0x11,
   0xA6, 0xD9, 0x00, 0xAA, 0x00, 0x62, 0xCE, 0x6C]

extContentDescGuid :: BS.ByteString
extContentDescGuid = BS.pack
  [0x40, 0xA4, 0xD0, 0xD2, 0x07, 0xE3, 0xD2, 0x11,
   0x97, 0xF0, 0x00, 0xA0, 0xC9, 0x5E, 0xA8, 0x50]

-- | Parse ASF metadata from a WMA file.
parseWmaAsf :: BS.ByteString -> Maybe AudioTag
parseWmaAsf bs
  | BS.length bs < 30 = Nothing
  | BS.take 16 bs /= asfHeaderGuid = Nothing
  | otherwise =
      case runGetOrFail getAsfTags (BL.fromStrict bs) of
        Left _             -> Nothing
        Right (_, _, tags) -> Just tags

-- Intermediate types for Content Description Object
data ContentDesc = ContentDesc
  { cdTitle       :: !(Maybe T.Text)
  , cdAuthor      :: !(Maybe T.Text)
  , cdDescription :: !(Maybe T.Text)
  }

-- Accumulated state while parsing child objects
data ParseState = ParseState
  { psContentDesc    :: !(Maybe ContentDesc)
  , psExtContentDesc :: !(Maybe [(T.Text, T.Text)])
  }

emptyState :: ParseState
emptyState = ParseState Nothing Nothing

getAsfTags :: Get AudioTag
getAsfTags = do
  _guid <- getByteString 16
  _headerSize <- getWord64le
  childCount <- getWord32le
  _reserved1 <- getWord8
  _reserved2 <- getWord8
  state <- parseChildren (fromIntegral childCount) emptyState
  pure (buildTags state)

buildTags :: ParseState -> AudioTag
buildTags ps =
  let cd  = psContentDesc ps
      ext = psExtContentDesc ps
      lookupExt key = ext >>= Prelude.lookup (T.toLower key)
                        . map (\(k,v) -> (T.toLower k, v))
      alt a b = case a of Just x -> Just x; Nothing -> b
  in AudioTag
    { tagSource  = TagAsf
    , tagTitle   = lookupExt "wm/title"
                   `alt` (cd >>= cdTitle)
    , tagArtist  = lookupExt "wm/albumartist"
                   `alt` (cd >>= cdAuthor)
    , tagAlbum   = lookupExt "wm/albumtitle"
    , tagYear    = lookupExt "wm/year"
    , tagTrack   = lookupExt "wm/tracknumber"
                   `alt` lookupExt "wm/track"
    , tagGenre   = lookupExt "wm/genre"
    , tagComment = cd >>= cdDescription
    }

parseChildren :: Int -> ParseState -> Get ParseState
parseChildren 0 st = pure st
parseChildren n st = do
  guid <- getByteString 16
  objSize <- getWord64le
  let bodySize = fromIntegral objSize - 24
  if | guid == contentDescGuid -> do
         cd <- getContentDesc
         parseChildren (n - 1) (st { psContentDesc = Just cd })
     | guid == extContentDescGuid -> do
         ext <- getExtContentDesc
         parseChildren (n - 1) (st { psExtContentDesc = Just ext })
     | bodySize > 0 -> do
         skip bodySize
         parseChildren (n - 1) st
     | otherwise ->
         parseChildren (n - 1) st

-- | Parse Content Description Object body.
-- title_len(LE16) + author_len(LE16) + copyright_len(LE16)
-- + description_len(LE16) + rating_len(LE16)
-- + title + author + copyright + description + rating
getContentDesc :: Get ContentDesc
getContentDesc = do
  titleLen   <- getWord16le
  authorLen  <- getWord16le
  copyLen    <- getWord16le
  descLen    <- getWord16le
  ratingLen  <- getWord16le
  title      <- decodeUtf16Field titleLen
  author     <- decodeUtf16Field authorLen
  _copyright <- decodeUtf16Field copyLen
  desc       <- decodeUtf16Field descLen
  _rating    <- decodeUtf16Field ratingLen
  pure ContentDesc
    { cdTitle       = nonEmpty title
    , cdAuthor      = nonEmpty author
    , cdDescription = nonEmpty desc
    }

-- | Parse Extended Content Description Object body.
-- descriptor_count(LE16) + descriptors...
getExtContentDesc :: Get [(T.Text, T.Text)]
getExtContentDesc = do
  count <- getWord16le
  parseDescriptors (fromIntegral count)

parseDescriptors :: Int -> Get [(T.Text, T.Text)]
parseDescriptors 0 = pure []
parseDescriptors n = do
  nameLen <- getWord16le
  nameRaw <- getByteString (fromIntegral nameLen)
  let name = stripNulls $ safeDecodeUtf16LE nameRaw
  valType <- getWord16le
  valLen  <- getWord16le
  valRaw  <- getByteString (fromIntegral valLen)
  let val = case valType of
              0 -> stripNulls $ safeDecodeUtf16LE valRaw   -- Unicode string
              3 -> T.pack $ show (leWord32 valRaw)          -- DWORD
              4 -> T.pack $ show (leWord64 valRaw)          -- QWORD
              5 -> T.pack $ show (leWord16 valRaw)          -- WORD
              _ -> TE.decodeLatin1 valRaw                    -- fallback
  rest <- parseDescriptors (n - 1)
  if T.null name then pure rest
  else pure ((name, val) : rest)

-- Helpers

decodeUtf16Field :: Word16 -> Get T.Text
decodeUtf16Field 0 = pure ""
decodeUtf16Field len = do
  raw <- getByteString (fromIntegral len)
  pure $ stripNulls $ safeDecodeUtf16LE raw

safeDecodeUtf16LE :: BS.ByteString -> T.Text
safeDecodeUtf16LE bs
  | BS.null bs = ""
  | odd (BS.length bs) = TE.decodeUtf16LE (BS.take (BS.length bs - 1) bs)
  | otherwise = TE.decodeUtf16LE bs

stripNulls :: T.Text -> T.Text
stripNulls = T.takeWhile (/= '\0')

nonEmpty :: T.Text -> Maybe T.Text
nonEmpty t = if T.null (T.strip t) then Nothing else Just (T.strip t)

leWord16 :: BS.ByteString -> Int
leWord16 bs
  | BS.length bs < 2 = 0
  | otherwise = fromIntegral (BS.index bs 0)
              + fromIntegral (BS.index bs 1) * 256

leWord32 :: BS.ByteString -> Int
leWord32 bs
  | BS.length bs < 4 = 0
  | otherwise = fromIntegral (BS.index bs 0)
              + fromIntegral (BS.index bs 1) * 256
              + fromIntegral (BS.index bs 2) * 65536
              + fromIntegral (BS.index bs 3) * 16777216

leWord64 :: BS.ByteString -> Integer
leWord64 bs
  | BS.length bs < 8 = 0
  | otherwise = sum [ fromIntegral (BS.index bs i) * (256 ^ i) | i <- [0..7] ]
