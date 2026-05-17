# hs-mp3-inventory — Implementation Plan

## Goal

A Haskell CLI tool that scans directories for audio files (MP3, OGG Vorbis,
WMA), reads their metadata tags, and produces a catalog where duplicates can be
identified and audio data checked for corruption.

## Technology Stack

- **Language**: Haskell (GHC 9.10.3 via Stack, LTS 24.39)
- **Parsing**: Pure Haskell only — `Data.Binary.Get`, `ByteString`, `Text`
  (no C bindings like htaglib)
- **Database**: PostgreSQL (for persistent catalog storage)
- **CLI**: `optparse-applicative`
- **Testing**: `hspec` + `hspec-discover`

## Steps

### Step 1: Directory Scanning and Tag Parsing

Scan a directory tree recursively, read audio metadata from each file, and
display the results via CLI.

**Sub-steps:**

- **Step 1** — MP3 support: ID3v1/v1.1 and ID3v2.2/2.3/2.4 parsers. Recursive
  directory scanner for `.mp3` files. CLI with `scan <dir> [-v]` command.
  Test suite covering both parsers and the scanner.

- **Step 1-b** — Multi-format support: Add OGG Vorbis Comment parser and
  WMA/ASF parser. Refactor the type system from MP3-specific (`ID3Tag`) to
  a format-agnostic sum type (`AudioTags`). Extend the scanner to detect
  `.ogg` and `.wma` files and dispatch to the correct parser. Update CLI
  output and tests for all three formats.

**Status: Complete** (commits `920d5cd`, `18c0f93`)

### Step 2: PostgreSQL Storage

Store the scanned catalog in a PostgreSQL database for persistent querying.

**Planned work:**

- Design a schema: `files` table (path, size, modified time, format, hash),
  `tags` table (file FK, title, artist, album, year, track, genre, comment,
  source tag type).
- Add a `postgresql-simple` (or `hasql`) dependency.
- Implement `Mp3Inventory.Database` module with functions for:
  - Creating/migrating the schema.
  - Upserting scanned files and their tags.
  - Querying the catalog.
- Add a `--db` connection string option to the CLI.
- Add a `store` command that scans and persists, and a `query` command for
  lookups.
- Test with a local PostgreSQL instance.

**Status: Not started**

### Step 3: Duplicate Detection

Identify duplicate tracks in the catalog using metadata similarity and/or
content hashing.

**Planned work:**

- Compute content hashes (e.g., MD5 or SHA-256 of audio data, excluding tags)
  during scanning.
- Store hashes in the database.
- Implement duplicate-finding queries:
  - Exact duplicates (same content hash).
  - Probable duplicates (same title + artist, different files).
  - Fuzzy matches (normalised title/artist comparison).
- Add a `duplicates` CLI command with output formatting options.
- Add tests for duplicate detection logic.

**Status: Not started**

### Step 4: Corruption Detection

Check audio files for structural damage or truncation.

**Planned work:**

- Validate MP3 frame headers: sync word, bitrate, sample rate consistency.
- Check for truncated files (file size vs. expected size from headers).
- Validate OGG page checksums (CRC-32).
- Validate ASF packet structure.
- Report corruption findings per file.
- Add a `check` CLI command.
- Add tests with known-good and intentionally-corrupted test files.

**Status: Not started**
