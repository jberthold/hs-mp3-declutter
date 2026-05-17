# Audio Tag Formats

This document describes the metadata tag formats parsed by `hs-mp3-inventory`
and the binary layouts the parsers are built on.

---

## 1. ID3v1 / ID3v1.1

### Overview

ID3v1 is the original MP3 metadata format, created by Eric Kemp in 1996. It is
a fixed 128-byte block appended to the **end** of the file. The format is
trivial to parse but severely limited: fixed-width fields, no Unicode, and only
a single-byte genre index.

ID3v1.1 (Michael Mutschler) adds a track number by stealing one byte from the
comment field.

### Binary Layout

The tag occupies the last 128 bytes of the file and begins with the ASCII
string `TAG`:

```
Offset  Length  Field
------  ------  ---------------------------
  0       3     Header         "TAG" (0x54 0x41 0x47)
  3      30     Title          ASCII/Latin-1, null-padded
 33      30     Artist         ASCII/Latin-1, null-padded
 63      30     Album          ASCII/Latin-1, null-padded
 93       4     Year           ASCII digits, null-padded
 97      30     Comment        ASCII/Latin-1, null-padded (see v1.1 below)
127       1     Genre          Index into predefined genre list (0–79 standard, 80–125 Winamp extensions; 255 = unset)
```

**Total: 128 bytes**

#### ID3v1.1 Track Number

If byte 125 (comment[28]) is `0x00` and byte 126 (comment[29]) is non-zero,
the comment field is shortened to 28 bytes and byte 126 carries the track
number (1–255):

```
Offset  Length  Field
------  ------  ---------------------------
 97      28     Comment        (shortened)
125       1     Zero byte      always 0x00
126       1     Track number   1–255
127       1     Genre
```

### How We Parse It

Module: `Mp3Inventory.ID3v1`

1. Read the last 128 bytes of the file.
2. Check for the `TAG` magic at offset 0.
3. Slice out each fixed-width field and decode as Latin-1 (with UTF-8 fallback).
4. Strip trailing nulls and whitespace.
5. Detect v1.1 by checking byte 125 == 0 && byte 126 != 0.

### References

- [ID3v1 specification](https://id3.org/ID3v1) — id3.org
- [ID3v2 informal standard (includes v1 history)](https://id3.org/Introduction) — id3.org

---

## 2. ID3v2 (v2.2, v2.3, v2.4)

### Overview

ID3v2 is a container-based tag placed at the **beginning** of the file. Unlike
v1, it supports arbitrary-length text, Unicode, album art, and hundreds of
defined frame types. The tag consists of a 10-byte header followed by a
sequence of frames.

### Binary Layout

#### Tag Header (10 bytes)

```
Offset  Length  Field
------  ------  ---------------------------
  0       3     File identifier    "ID3" (0x49 0x44 0x33)
  3       1     Major version      2, 3, or 4
  4       1     Revision           (minor version)
  5       1     Flags              %abc00000
                                     a = unsynchronisation
                                     b = extended header present
                                     c = experimental
  6       4     Tag size           Synchsafe integer (28 effective bits)
```

**Synchsafe integers**: Each byte uses only the lower 7 bits (bit 7 is always
0). A 4-byte synchsafe integer decodes as:

```
value = (byte0 << 21) | (byte1 << 14) | (byte2 << 7) | byte3
```

This avoids false MPEG sync signals (`0xFF 0xEx`) inside the tag.

#### Frame Header

**v2.2** (6 bytes):

```
Offset  Length  Field
------  ------  ---------------------------
  0       3     Frame ID      Three ASCII characters (e.g., "TT2", "TP1")
  3       3     Size          Plain big-endian 24-bit integer
```

**v2.3** (10 bytes):

```
Offset  Length  Field
------  ------  ---------------------------
  0       4     Frame ID      Four ASCII characters (e.g., "TIT2", "TPE1")
  4       4     Size          Plain big-endian 32-bit integer
  8       2     Flags         %abc00000 %ijk00000
```

**v2.4** (10 bytes): Same structure as v2.3, but the size field uses synchsafe
encoding (4 × 7 bits = 28 effective bits).

#### Text Frame Body

All text frames (IDs starting with `T`, except `TXXX`) share this layout:

```
Offset  Length  Field
------  ------  ---------------------------
  0       1     Text encoding    0x00 = Latin-1
                                 0x01 = UTF-16 with BOM
                                 0x02 = UTF-16BE (v2.4 only)
                                 0x03 = UTF-8 (v2.4 only)
  1       *     Text string      Encoded per above
```

#### Comment Frame Body (COMM)

```
Offset  Length  Field
------  ------  ---------------------------
  0       1     Text encoding    (same values as above)
  1       3     Language         ISO-639-2 (e.g., "eng")
  4       *     Short description    Null-terminated string
  *       *     Comment text         Full text string
```

#### Frames We Extract

| v2.3/v2.4 | v2.2 | Content            |
|-----------|------|--------------------|
| `TIT2`    | `TT2`| Title              |
| `TPE1`    | `TP1`| Artist             |
| `TALB`    | `TAL`| Album              |
| `TYER` / `TDRC` | `TYE` | Year      |
| `TRCK`    | `TRK`| Track number       |
| `TCON`    | `TCO`| Genre              |
| `COMM`    | `COM`| Comment            |

### How We Parse It

Module: `Mp3Inventory.ID3v2`

1. Read the 10-byte header; verify `ID3` magic.
2. Decode the synchsafe tag size.
3. Skip the extended header if flag bit 6 is set.
4. Iterate through frames:
   - Read frame ID and size (adapting for v2.2 vs v2.3/v2.4).
   - Stop at null padding (frame ID all zeros).
   - For text frames: decode body using the encoding byte.
   - For `COMM` frames: skip language + description, decode comment text.
5. Look up known frame IDs and populate the `ID3v2Tag` record.

### References

- [ID3v2.3.0 specification](https://id3.org/id3v2.3.0) — id3.org (primary reference)
- [ID3v2.4.0 structure](https://id3.org/id3v2.4.0-structure) — id3.org
- [ID3v2.4.0 frames](https://id3.org/id3v2.4.0-frames) — id3.org
- [ID3v2.2.0 specification](https://id3.org/id3v2-00) — id3.org

---

## 3. OGG Vorbis Comments

### Overview

Vorbis Comments are the standard metadata format for OGG Vorbis (and other
Xiph.Org codecs like FLAC and Opus). They are UTF-8 key=value pairs stored in
the second header packet of the Ogg bitstream. The format is simple, flexible,
and natively Unicode.

### Binary Layout

#### Ogg Page Header

Every Ogg page begins with a fixed header. We scan through pages to find the
one containing the Vorbis Comment header:

```
Offset  Length  Field
------  ------  ---------------------------
  0       4     Capture pattern    "OggS" (0x4F 0x67 0x67 0x53)
  4       1     Stream version     0x00
  5       1     Header type        Bitflags
  6       8     Granule position   Int64 LE
 14       4     Stream serial      Uint32 LE
 18       4     Page sequence      Uint32 LE
 22       4     CRC checksum       Uint32 LE
 26       1     Segment count (N)  Number of segment entries
 27       N     Segment table      N bytes, each 0–255
 27+N     *     Page data          Sum of segment table values
```

#### Vorbis Comment Header

The Vorbis Comment packet is identified by the 7-byte signature `\x03vorbis`
(type byte 0x03 + "vorbis"). After this signature:

```
Offset  Length  Field
------  ------  ---------------------------
  0       4     Vendor length      Uint32 LE
  4       *     Vendor string      UTF-8, [vendor_length] bytes
  *       4     Comment count      Uint32 LE
                                   Then, for each comment:
  *       4       Length           Uint32 LE
  *       *       Comment string  UTF-8, [length] bytes, format "KEY=value"
```

Comments are **not** null-terminated; the length prefix defines the extent.

#### Field Name Convention

Field names are case-insensitive ASCII. Standard fields:

| Field         | Description                    |
|---------------|--------------------------------|
| `TITLE`       | Track title                    |
| `ARTIST`      | Performing artist              |
| `ALBUM`       | Album name                     |
| `DATE`        | Recording date (often YYYY)    |
| `TRACKNUMBER` | Track number                   |
| `GENRE`       | Genre                          |
| `COMMENT`     | Free-form comment              |
| `DESCRIPTION` | Short description              |

Field names need not be unique — multiple `ARTIST` entries are valid and
encouraged for multi-artist tracks.

### How We Parse It

Module: `Mp3Inventory.OggVorbis`

1. Scan forward through Ogg pages by reading the `OggS` capture pattern and
   segment table to compute each page's data size.
2. In each page's data, look for the `\x03vorbis` signature.
3. After the signature, use `Data.Binary.Get` to decode:
   - Vendor string (length-prefixed, skipped).
   - Comment count (LE32).
   - Each comment (LE32 length + UTF-8 bytes), split on `=` into key/value.
4. Case-insensitive lookup of standard field names. `DATE` is truncated to
   the first 4 characters (year). `TRACKNUMBER` and `TRACK` are both accepted.

### References

- [Vorbis I Comment specification](https://xiph.org/vorbis/doc/v-comment.html) — xiph.org (primary reference)
- [Ogg bitstream framing](https://xiph.org/ogg/doc/framing.html) — xiph.org
- [Vorbis I codec specification](https://xiph.org/vorbis/doc/Vorbis_I_spec.html) — xiph.org

---

## 4. WMA / ASF (Advanced Systems Format)

### Overview

WMA files use Microsoft's Advanced Systems Format (ASF) container. ASF
organises data into GUID-identified "objects". Metadata lives in two objects
inside the ASF Header Object:

- **Content Description Object** — holds Title, Author, Copyright, Description,
  and Rating as UTF-16LE strings.
- **Extended Content Description Object** — holds arbitrary key-value
  descriptors (e.g., `WM/AlbumTitle`, `WM/Genre`, `WM/TrackNumber`).

### Binary Layout

#### ASF Header Object

Every ASF file begins with the Header Object:

```
Offset  Length  Field
------  ------  ---------------------------
  0      16     GUID               30 26 B2 75 8E 66 CF 11 A6 D9 00 AA 00 62 CE 6C
 16       8     Object size        Uint64 LE (entire header including children)
 24       4     Child count        Uint32 LE
 28       1     Reserved1          0x01
 29       1     Reserved2          0x02
 30       *     Child objects      [child_count] objects follow
```

Each child object has the same outer structure: 16-byte GUID + 8-byte size +
body. The size includes the 24-byte GUID+size prefix.

#### Content Description Object

GUID: `33 26 B2 75 8E 66 CF 11 A6 D9 00 AA 00 62 CE 6C`

```
Offset  Length  Field
------  ------  ---------------------------
  0       2     Title length       Uint16 LE (in bytes, including null terminator)
  2       2     Author length      Uint16 LE
  4       2     Copyright length   Uint16 LE
  6       2     Description length Uint16 LE
  8       2     Rating length      Uint16 LE
 10       *     Title              UTF-16LE, [title_length] bytes
  *       *     Author             UTF-16LE, [author_length] bytes
  *       *     Copyright          UTF-16LE, [copyright_length] bytes
  *       *     Description        UTF-16LE, [description_length] bytes
  *       *     Rating             UTF-16LE, [rating_length] bytes
```

All strings are null-terminated UTF-16LE. A length of 0 means the field is absent.

#### Extended Content Description Object

GUID: `40 A4 D0 D2 07 E3 D2 11 97 F0 00 A0 C9 5E A8 50`

```
Offset  Length  Field
------  ------  ---------------------------
  0       2     Descriptor count   Uint16 LE
                                   Then, for each descriptor:
  *       2       Name length      Uint16 LE (bytes)
  *       *       Name             UTF-16LE string
  *       2       Value type       Uint16 LE (see below)
  *       2       Value length     Uint16 LE (bytes)
  *       *       Value            [value_length] bytes
```

Value types:

| Type | Meaning        | Decoding                         |
|------|----------------|----------------------------------|
| 0    | Unicode string | UTF-16LE, null-terminated        |
| 1    | Byte array     | Raw bytes                        |
| 2    | Boolean        | Uint32 LE (0 or 1)               |
| 3    | DWORD          | Uint32 LE → rendered as string   |
| 4    | QWORD          | Uint64 LE → rendered as string   |
| 5    | WORD           | Uint16 LE → rendered as string   |

#### Descriptors We Extract

| Descriptor Key     | Maps To |
|--------------------|---------|
| Title (from Content Description) | Title |
| Author (from Content Description) | Artist |
| Description (from Content Description) | Comment |
| `WM/AlbumTitle`    | Album   |
| `WM/AlbumArtist`   | Artist (preferred over Author) |
| `WM/Year`          | Year    |
| `WM/TrackNumber`   | Track   |
| `WM/Track`         | Track (fallback) |
| `WM/Genre`         | Genre   |
| `WM/Title`         | Title (preferred over Content Description) |

### How We Parse It

Module: `Mp3Inventory.WmaAsf`

1. Verify the first 16 bytes match the ASF Header Object GUID.
2. Read child count from the header.
3. Iterate through child objects:
   - Match each child's GUID against Content Description and Extended Content
     Description.
   - **Content Description**: read 5 length fields (Uint16 LE), then decode
     Title, Author, Copyright, Description, Rating as UTF-16LE strings.
   - **Extended Content Description**: read descriptor count, then for each
     descriptor read name (UTF-16LE), value type, value length, and decode
     the value according to type.
   - Skip unrecognised child objects by their declared size.
4. Merge results: Extended Content Description keys override Content
   Description where both provide the same field (e.g., `WM/Title` over
   the Content Description Title).

### References

- [Overview of the ASF Format](https://learn.microsoft.com/en-us/windows/win32/wmformat/overview-of-the-asf-format) — Microsoft Learn
- [ASF Specification (downloadable .doc)](https://download.microsoft.com/download/7/9/0/790fecaa-f64a-4a5e-a430-0bccdab3f1b4/ASF_Specification.doc) — Microsoft
- [Header Object (ASF)](https://learn.microsoft.com/en-us/windows/win32/wmformat/asf-file-structure) — Microsoft Learn
