# Step 1-b: OGG Vorbis and WMA/ASF Format Support

**Commit:** `18c0f93` — *Add OGG Vorbis and WMA/ASF format support*
**Files changed:** 9 (+552, −44 lines)

## What Was Built

Extended the scanner from MP3-only to three formats: MP3, OGG Vorbis, and
WMA. This required two new parsers, a type system refactor, and updates to the
scanner, CLI, and test suite.

## New Modules

### `Mp3Inventory.OggVorbis` (src/Mp3Inventory/OggVorbis.hs)

Pure parser for Vorbis Comments embedded in OGG containers:

- Scans through Ogg pages by reading the `OggS` capture pattern and segment
  table to compute page boundaries.
- Identifies the Vorbis Comment header by the 7-byte `\x03vorbis` signature.
- After the signature, decodes using `Data.Binary.Get`:
  - Vendor string (LE32 length-prefixed, skipped).
  - Comment count (LE32).
  - Each comment: LE32 length + UTF-8 string in `KEY=value` format.
- Case-insensitive field name lookup. Accepts both `TRACKNUMBER` and `TRACK`,
  both `YEAR` and `DATE` (truncated to 4 chars), both `COMMENT` and
  `DESCRIPTION`.

### `Mp3Inventory.WmaAsf` (src/Mp3Inventory/WmaAsf.hs)

Pure parser for ASF metadata in WMA files:

- Validates the ASF Header Object GUID (16 bytes at file start).
- Uses an accumulator pattern (`ParseState`) to collect metadata while
  iterating through child objects.
- Parses two GUID-identified child objects:
  - **Content Description Object**: 5 UTF-16LE length-prefixed strings
    (title, author, copyright, description, rating).
  - **Extended Content Description Object**: descriptor count + typed
    key-value pairs. Supports value types: Unicode string (0), DWORD (3),
    QWORD (4), WORD (5).
- Merges results: Extended Content Description keys (`WM/Title`,
  `WM/AlbumArtist`) take precedence over Content Description fields.
- Extracted descriptors: `WM/Title`, `WM/AlbumTitle`, `WM/AlbumArtist`,
  `WM/Year`, `WM/TrackNumber`, `WM/Track`, `WM/Genre`.

## Modified Modules

### `Mp3Inventory.Types`

Major refactor of the tag representation:

- **Removed**: `ID3Tag` (which held `Maybe ID3v1Tag` + `Maybe ID3v2Tag`).
- **Added**: `AudioFormat` enum (`FormatMP3 | FormatOGG | FormatWMA`).
- **Added**: `AudioTags` sum type:
  - `MP3Tags { mp3V1 :: Maybe ID3v1Tag, mp3V2 :: Maybe ID3v2Tag }`
  - `OggTags { oggVorbis :: Maybe VorbisComment }`
  - `WmaTags { wmaAsf :: Maybe AsfTags }`
- **Added**: `VorbisComment` record (title, artist, album, year, track,
  genre, comment — all `Maybe Text`).
- **Added**: `AsfTags` record (same field set as VorbisComment).
- **Updated**: `MusicFile` now carries `mfFormat :: AudioFormat` and
  `mfTags :: AudioTags`.

### `Mp3Inventory.Scanner`

- `supportedExtensions` expanded from `[".mp3"]` to
  `[".mp3", ".ogg", ".wma"]`.
- Added `formatForExtension` to map file extension to `AudioFormat`.
- `readMusicFile` now dispatches to format-specific parsing based on
  extension.
- Extracted `readMP3Tags` helper for the MP3-specific path.

### `Main` (app/Main.hs)

- Replaced the old `printMusicFile` (which accessed `tagV1`/`tagV2` directly)
  with a new version that pattern-matches on `AudioTags`.
- Added `extractFields` function that returns a uniform 7-tuple
  (title, artist, album, year, track, genre, formatInfo) from any tag
  variant.
- For MP3: prefers ID3v2 data, falls back to v1.
- Verbose output now shows `Format: MP3 [ID3v1] [ID3v2_3]` instead of
  separate ID3v1/v2 presence lines.

## Test Suite Changes

Total: 37 tests (was 21).

### New Specs

- **OggVorbisSpec** (7 tests): empty/invalid data, 4 real OGG files
  (Chick Corea - Anna verified with exact field values), bulk parse of all
  test OGGs.
- **WmaAsfSpec** (7 tests): empty/invalid data, 4 real WMA files
  (Elina Duni - Ces Petits Riens verified with exact field values), bulk
  parse of all 16 test WMAs.

### Updated Specs

- **ScannerSpec**: changed from "finds all MP3 files" (≥19) to "finds all
  music files" (≥39). Replaced ".mp3 only" assertion with format presence
  checks (`FormatMP3`, `FormatOGG`, `FormatWMA` all present). Updated
  `readMusicFile` test to pattern-match on `MP3Tags`. Added extension tests
  for `.ogg` and `.wma`.

## Design Decisions

- **Sum type over type class**: `AudioTags` uses a simple sum type rather than
  a type class for tag access. This keeps pattern matching explicit and avoids
  the complexity of existential types for a small, fixed set of formats.
- **Maybe wrappers at format level**: Each variant wraps its tag in `Maybe`
  (e.g., `OggTags (Maybe VorbisComment)`) to represent files where parsing
  failed but the format was identified by extension.
- **WMA ParseState accumulator**: The ASF parser uses a fold-style accumulator
  rather than multiple passes, since child objects can appear in any order.
- **Rewritten WmaAsf.hs**: An initial draft used `unsafeCoerce` — this was
  completely rewritten with a clean `ParseState` pattern before committing.
