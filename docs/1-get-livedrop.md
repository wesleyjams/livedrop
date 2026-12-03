# 1. Getting livedrop

livedrop is one folder. It arrives from GitHub or on a USB drive, and works
the same either way.

## From GitHub

- **ZIP:** the green **Code** button → **Download ZIP**, then unzip.
- **git:** `git clone` with the repository's address (from the same button).
  `git pull` later fetches updates.

A fresh download has no content yet: library collections and the map are
large, so they are fetched separately with `./setup content`
([Choosing content](2-choose-content.md)).

## From a USB drive

A drive made with `./setup drive` holds a `livedrop-kit` folder: the same
project, usually with content already in `content/`. Its `SHA256SUMS` file
confirms nothing changed on the way:

```
cd livedrop-kit
shasum -a 256 -c SHA256SUMS      # macOS, or Linux with perl
sha256sum -c SHA256SUMS          # Linux
```

Every line should end in `OK`. If the drive also has `SHA256SUMS.minisig`,
the maker signed it; the maker's public key confirms who made it.

## Making a drive for someone else

```
./setup drive /Volumes/MYDRIVE
```

This copies the whole folder, including chosen content and any offline
bundle, and writes the checksums. The drive is best formatted as **exFAT**:
FAT32 can't hold a file over 4 GB, and most large collections are bigger.

## Next

[Choosing content](2-choose-content.md), then [Hardware](3-hardware.md).
