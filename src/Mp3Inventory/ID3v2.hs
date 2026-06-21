{-# LANGUAGE OverloadedStrings #-}
module Mp3Inventory.ID3v2
  ( parseID3v2
  ) where

import qualified Data.ByteString as BS
import qualified Data.ByteString.Lazy as BL
import Data.Binary.Get
import Data.Bits (shiftL, testBit)
import qualified Data.Text as T
import qualified Data.Text.Encoding as TE
import Data.Word (Word8, Word32)
import Data.Maybe (catMaybes)

import Mp3Inventory.Types

-- | Parse an ID3v2 tag from the beginning of a ByteString.
-- Returns Nothing if no valid ID3v2 header is found.
parseID3v2 :: BS.ByteString -> Maybe AudioTag
parseID3v2 bs =
  case runGetOrFail getID3v2Tag (BL.fromStrict bs) of
    Left _          -> Nothing
    Right (_, _, t) -> Just t

getID3v2Tag :: Get AudioTag
getID3v2Tag = do
  -- Header: "ID3" + version(2) + flags(1) + size(4) = 10 bytes
  magic <- getByteString 3
  if magic /= "ID3"
    then fail "Not an ID3v2 tag"
    else do
      majorVer <- getWord8
      _minorVer <- getWord8
      flagsByte <- getWord8
      tagSize <- getSyncsafeInt

      let ver = case majorVer of
            2 -> TagID3v2_2
            3 -> TagID3v2_3
            4 -> TagID3v2_4
            _ -> TagID3v2_3 -- best effort

      -- Skip extended header if present
      let hasExtHeader = testBit flagsByte 6
      extHeaderSize <- if hasExtHeader
        then getSyncsafeInt
        else pure 0

      -- Read the frame data (tag body minus extended header)
      let frameDataSize = fromIntegral tagSize - fromIntegral extHeaderSize
      when (extHeaderSize > 0) $ skip (fromIntegral extHeaderSize)
      frameData <- getByteString (max 0 frameDataSize)

      let frameSize = if majorVer == 2 then 6 else 10
          frames = parseFrames majorVer frameSize frameData
          lookup' fids = case catMaybes [lookup fid frames | fid <- fids] of
                           (x:_) -> Just x
                           []    -> Nothing

      pure AudioTag
        { tagSource  = ver
        , tagTitle   = lookup' ["TIT2", "TT2"]
        , tagArtist  = lookup' ["TPE1", "TP1"]
        , tagAlbum   = lookup' ["TALB", "TAL"]
        , tagYear    = lookup' ["TYER", "TDRC", "TYE"]
        , tagTrack   = lookup' ["TRCK", "TRK"]
        , tagGenre   = lookup' ["TCON", "TCO"]
        , tagComment = lookup' ["COMM", "COM"]
        }

-- | Read a 4-byte synchsafe integer (7 bits per byte).
getSyncsafeInt :: Get Word32
getSyncsafeInt = do
  b0 <- getWord8
  b1 <- getWord8
  b2 <- getWord8
  b3 <- getWord8
  pure $ (fromIntegral b0 `shiftL` 21)
       + (fromIntegral b1 `shiftL` 14)
       + (fromIntegral b2 `shiftL` 7)
       +  fromIntegral b3

-- | Parse all frames from the tag body.
-- Returns a list of (FrameID, decoded text content).
parseFrames :: Word8 -> Int -> BS.ByteString -> [(T.Text, T.Text)]
parseFrames majorVer headerSize bs = go 0
  where
    len = BS.length bs
    go offset
      | offset + headerSize > len = []
      | otherwise =
          let frameIdBytes = BS.take (if majorVer == 2 then 3 else 4) (BS.drop offset bs)
          in if BS.all (== 0) frameIdBytes
             then [] -- padding reached
             else
               let (frameId, frameBodySize, nextOffset) =
                     if majorVer == 2
                     then parseV22FrameHeader offset bs
                     else parseV23FrameHeader offset bs majorVer
               in if frameBodySize <= 0 || offset + headerSize + frameBodySize > len
                  then go (offset + headerSize) -- skip broken frame
                  else
                    let body = BS.take frameBodySize (BS.drop (offset + headerSize) bs)
                        result = if isTextFrame frameId
                                 then Just (frameId, decodeTextFrame body)
                                 else if isCommentFrame frameId
                                 then Just (frameId, decodeCommentFrame body)
                                 else Nothing
                    in case result of
                         Just r  -> r : go nextOffset
                         Nothing -> go nextOffset

-- | Parse a v2.2 frame header (3-byte ID + 3-byte size)
parseV22FrameHeader :: Int -> BS.ByteString -> (T.Text, Int, Int)
parseV22FrameHeader offset bs =
  let frameId = TE.decodeLatin1 $ BS.take 3 (BS.drop offset bs)
      s0 = fromIntegral (BS.index bs (offset + 3))
      s1 = fromIntegral (BS.index bs (offset + 4))
      s2 = fromIntegral (BS.index bs (offset + 5))
      size = (s0 `shiftL` 16) + (s1 `shiftL` 8) + s2 :: Int
  in (frameId, size, offset + 6 + size)

-- | Parse a v2.3/v2.4 frame header (4-byte ID + 4-byte size + 2-byte flags)
parseV23FrameHeader :: Int -> BS.ByteString -> Word8 -> (T.Text, Int, Int)
parseV23FrameHeader offset bs majorVer =
  let frameId = TE.decodeLatin1 $ BS.take 4 (BS.drop offset bs)
      s0 = fromIntegral (BS.index bs (offset + 4)) :: Word32
      s1 = fromIntegral (BS.index bs (offset + 5)) :: Word32
      s2 = fromIntegral (BS.index bs (offset + 6)) :: Word32
      s3 = fromIntegral (BS.index bs (offset + 7)) :: Word32
      -- v2.4 uses syncsafe sizes, v2.3 uses plain big-endian
      size = if majorVer == 4
             then fromIntegral $ (s0 `shiftL` 21) + (s1 `shiftL` 14) + (s2 `shiftL` 7) + s3
             else fromIntegral $ (s0 `shiftL` 24) + (s1 `shiftL` 16) + (s2 `shiftL` 8) + s3
  in (frameId, size, offset + 10 + size)

-- | Is this a text frame? (starts with 'T', but not "TXXX"/"TXX")
isTextFrame :: T.Text -> Bool
isTextFrame fid = T.isPrefixOf "T" fid && fid /= "TXXX" && fid /= "TXX"

-- | Is this a comment frame?
isCommentFrame :: T.Text -> Bool
isCommentFrame fid = fid == "COMM" || fid == "COM"

-- | Decode a text frame body.
-- First byte is the encoding: 0=Latin1, 1=UTF16+BOM, 2=UTF16BE, 3=UTF8
decodeTextFrame :: BS.ByteString -> T.Text
decodeTextFrame bs
  | BS.null bs = ""
  | otherwise =
      let enc = BS.index bs 0
          body = BS.drop 1 bs
      in T.strip $ stripNulls $ decodeWithEncoding enc body

-- | Decode a COMM frame body.
-- encoding(1) + language(3) + short description (null-terminated) + text
decodeCommentFrame :: BS.ByteString -> T.Text
decodeCommentFrame bs
  | BS.length bs < 5 = ""
  | otherwise =
      let enc = BS.index bs 0
          body = BS.drop 4 bs -- skip encoding + 3 bytes language
          -- Find the null terminator for the short description
          text = case enc of
            1 -> dropUtf16Description body
            _ -> BS.drop 1 $ BS.dropWhile (/= 0) body
      in T.strip $ stripNulls $ decodeWithEncoding enc text

-- | Skip the UTF-16 description (null-terminated with double-null)
dropUtf16Description :: BS.ByteString -> BS.ByteString
dropUtf16Description = go 0
  where
    go i bs
      | i + 1 >= BS.length bs = ""
      | BS.index bs i == 0 && BS.index bs (i + 1) == 0 = BS.drop (i + 2) bs
      | otherwise = go (i + 2) bs

decodeWithEncoding :: Word8 -> BS.ByteString -> T.Text
decodeWithEncoding 0 body = TE.decodeLatin1 body
decodeWithEncoding 1 body = decodeUTF16WithBOM body
decodeWithEncoding 2 body = TE.decodeUtf16BE body
decodeWithEncoding 3 body =
  case TE.decodeUtf8' body of
    Right t -> t
    Left _  -> TE.decodeLatin1 body
decodeWithEncoding _ body = TE.decodeLatin1 body

-- | Decode UTF-16 with BOM. If no BOM, assume little-endian.
decodeUTF16WithBOM :: BS.ByteString -> T.Text
decodeUTF16WithBOM bs
  | BS.length bs < 2 = ""
  | b0 == 0xFF && b1 == 0xFE = safeDecodeUtf16LE (BS.drop 2 bs)
  | b0 == 0xFE && b1 == 0xFF = safeDecodeUtf16BE (BS.drop 2 bs)
  | otherwise = safeDecodeUtf16LE bs -- default LE
  where
    b0 = BS.index bs 0
    b1 = BS.index bs 1

safeDecodeUtf16LE :: BS.ByteString -> T.Text
safeDecodeUtf16LE bs =
  let aligned = if odd (BS.length bs) then BS.take (BS.length bs - 1) bs else bs
  in TE.decodeUtf16LE aligned

safeDecodeUtf16BE :: BS.ByteString -> T.Text
safeDecodeUtf16BE bs =
  let aligned = if odd (BS.length bs) then BS.take (BS.length bs - 1) bs else bs
  in TE.decodeUtf16BE aligned

stripNulls :: T.Text -> T.Text
stripNulls = T.takeWhile (/= '\0')

-- Reexport needed for Get monad
when :: Monad m => Bool -> m () -> m ()
when True  m = m
when False _ = pure ()
