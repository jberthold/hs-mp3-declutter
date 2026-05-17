# Step 1: MP3 Scanner with Pure Haskell ID3v1/v2 Parsers

**Commit:** `920d5cd` — *Step 1: MP3 scanner with pure Haskell ID3v1/v2 parsers*
**Files changed:** 12 (+791 lines)

## What Was Built

A working CLI tool that recursively scans a directory for `.mp3` files, parses
their ID3 metadata tags, and prints a formatted catalog to stdout.

## Modules Created

### `Mp3Inventory.Types` (src/Mp3Inventory/Types.hs)

Core data types for the application:

- `ID3v1Tag` — fixed-width fields: title, artist, album, year, comment, track
  (Maybe Int), genre (Maybe Int).
- `ID3v2Tag` — variable-length fields with version indicator (`ID3v2Version`:
  v2.2, v2.3, v2.4). All text fields are `Maybe Text`.
- `ID3Tag` — combines `Maybe ID3v1Tag` and `Maybe ID3v2Tag`.
- `MusicFile` — path, size, modified time, tags.
- `ScanResult` — list of files, count, list of errors.

### `Mp3Inventory.ID3v1` (src/Mp3Inventory/ID3v1.hs)

Pure parser for the 128-byte ID3v1/v1.1 tag at the end of MP3 files:

- Reads exactly 128 bytes from file end.
- Validates `TAG` magic bytes.
- Extracts fixed-width fields, decoding as Latin-1 with UTF-8 fallback.
- Detects v1.1 track number (byte 125 == 0x00, byte 126 != 0x00).
- Maps genre byte to index (255 = unset → Nothing).

### `Mp3Inventory.ID3v2` (src/Mp3Inventory/ID3v2.hs)

Pure parser for ID3v2.2/2.3/2.4 tags at the beginning of MP3 files:

- Parses the 10-byte header: magic, version, flags, synchsafe tag size.
- Handles optional extended header (flag bit 6).
- Iterates through frames, adapting for version differences:
  - v2.2: 3-byte frame IDs, 3-byte big-endian sizes (6-byte headers).
  - v2.3: 4-byte frame IDs, 4-byte big-endian sizes (10-byte headers).
  - v2.4: 4-byte frame IDs, 4-byte synchsafe sizes (10-byte headers).
- Decodes text frames with 4 encoding types: Latin-1 (0x00), UTF-16 with
  BOM (0x01), UTF-16BE (0x02), UTF-8 (0x03).
- Handles COMM (comment) frames: skips language code and null-terminated
  description, decodes comment text.
- Extracts: TIT2/TT2 (title), TPE1/TP1 (artist), TALB/TAL (album),
  TYER/TDRC/TYE (year), TRCK/TRK (track), TCON/TCO (genre), COMM/COM
  (comment).

### `Mp3Inventory.Scanner` (src/Mp3Inventory/Scanner.hs)

Recursive directory scanner:

- Walks directories using `System.Directory`, collecting `.mp3` files.
- For each file: reads content as ByteString, parses ID3v1 (last 128 bytes)
  and ID3v2 (from start), records file size and modification time.
- Errors are caught per-file and collected without aborting the scan.

### `Main` (app/Main.hs)

CLI entry point using `optparse-applicative`:

- `scan <directory> [-v|--verbose]` command.
- Summary output: file count, error count.
- Per-file output: path, artist, title, album, year.
- Verbose mode adds: track, genre, file size, ID3v1/v2 presence.

## Test Suite

21 tests across 3 spec modules:

- **ID3v1Spec** (7 tests): synthetic tag construction, v1.1 track detection,
  genre 255 handling, real file parsing.
- **ID3v2Spec** (8 tests): empty/invalid data, real files with v2.3 tags,
  UTF-16 encoded artist names, multiple test files.
- **ScannerSpec** (6 tests): directory scanning, error handling for
  non-existent directories, file reading, extension filtering.

## Design Decisions

- **Pure Haskell parsers** instead of C bindings (htaglib) or outdated
  packages (idiii from 2012) — per project requirement.
- **ID3v2 preferred over v1** for display when both are present — v2 has
  richer, Unicode-capable fields.
- **Per-file error handling** — a single unreadable file doesn't abort the
  entire scan.
