# convertMedia

> **AI Disclosure:** This codebase and documentation were generated with AI assistance and tested in a **Termux on Android** environment.

A modular Bash CLI utility for batch-optimizing legacy image and animation assets (`.gif`, `.jpg`, `.jpeg`, `.png`, `.bmp`, `.tiff`, `.tif`, `.tga`) into **AVIF** and **WebP** while preserving timestamps, metadata, and sidecar transaction receipts.

## Features

- **Competitive Dual Encoding:** Encodes candidates to both AVIF (`avifenc` / `libaom-av1`) and WebP (`libwebp`), keeping whichever format beats the original size by `MIN_SAVINGS_PERCENT` (or keeping both with `--keep-all`).
- **3-Method Alpha Transparency Pipeline:** Automatically probes pixel-level transparency (`ffprobe` + `alphaextract`) and falls back across three AVIF encoding methods if alpha channels are dropped.
- **Metadata & Timestamp Preservation:** Copies EXIF/XMP/IPTC tags from source assets into winning files using `exiftool -tagsFromFile ... -all:all` (unless `IGNORE_ORIG_METADATA=true`), stamps an XMP conversion note, and clones original modification timestamps via `touch -r`.
- **Safe Transaction Ledgers & Cleanup Sweeps:** Writes `.convertMedia_info.txt` and `.convertMedia_KEEP.txt` receipts so originals aren't deleted by default (`-d` required) and can be safely audited or archived to `.trash/` via `--trash`, `--trash-bigger`, `--trash-avif`, and `--fixkeep`.
- **Generic Self-Patching Manager (`patch_self.sh`):** Includes a standalone, project-agnostic patch applier that pulls `update.patch` from your download inbox into the project folder, previews changes, runs dry-run + `bash -n` checks, and can also be invoked via `--patch-self`.

## Tested Environment & Dependencies

Tested on **Termux (Android)** using:
- `bash`
- `ffmpeg` & `ffprobe`
- `avifenc` (`libavif`)
- `exiftool` (`perl-image-exiftool`)
- `find` & GNU `patch`

```bash
pkg install bash ffmpeg libavif perl-image-exiftool findutils patch
```

## Usage

```bash
bash ./convertMedia.sh [options]
```

| Flag | Description |
| :--- | :--- |
| `-r`, `--recursive` | Scan subdirectories recursively (current directory only by default) |
| `-d`, `--delete` | Delete original files when a converted file wins |
| `--no-avif` | Skip AVIF encoding and evaluate WebP only |
| `--keep-all` | Keep both AVIF and WebP side-by-side when both meet the savings threshold |
| `--trash` | Move originals of previously converted files (and ledgers) to `.trash/` |
| `--trash-bigger` | Keep only the smaller file of an AVIF/WebP pair created with `--keep-all` |
| `--trash-avif` | Trash AVIF files that fail to beat WebP by `MIN_SAVINGS_PERCENT` |
| `--fixkeep` | Retroactively rename older original winners with `_cvMkeepBest` |
| `--patch-self` | Run `patch_self.sh` from `convertMedia.sh`'s directory (forwards extra options) |
| `-h`, `--help` | Show CLI help message |

## Generic Patch Manager (`patch_self.sh`)

`patch_self.sh` is a self-contained, project-agnostic utility that can be dropped into the root directory of **any** Bash/Git repository to safely apply unified diff (`.patch`) updates:

```bash
# Default: checks ./update.patch first, or moves it from /storage/emulated/0/Download/update.patch
bash ./patch_self.sh

# Or invoke through convertMedia.sh from any working directory:
bash /path/to/convertMedia.sh --patch-self

# Override inbox directory or patch filename:
bash ./patch_self.sh --source-dir ~/downloads --name fix.patch
```

**Environment overrides:** `PATCH_SOURCE_DIR` (default `/storage/emulated/0/Download`), `PATCH_DEFAULT_NAME` (default `update.patch`), `PATCH_BACKUP_SUFFIX` (default `.orig`).
