# convertMedia

> **AI Disclosure:** This codebase and documentation were generated with AI assistance and tested in a **Termux on Android** environment.

A modular Bash CLI utility for batch-optimizing legacy image and animation assets (`.gif`, `.jpg`, `.jpeg`, `.png`, `.bmp`, `.tiff`, `.tif`, `.tga`) into **AVIF** and **WebP** while preserving timestamps, metadata, and sidecar transaction receipts.

## Features

- **Competitive Dual Encoding:** Encodes candidates to both AVIF (`avifenc` / `libaom-av1`) and WebP (`libwebp`), keeping whichever format beats the original size by `MIN_SAVINGS_PERCENT` (or keeping both with `--keep-all`).
- **3-Method Alpha Transparency Pipeline:** Automatically probes pixel-level transparency (`ffprobe` + `alphaextract`) and falls back across three AVIF encoding methods if alpha channels are dropped.
- **Metadata & Timestamp Preservation:** Copies EXIF/XMP/IPTC tags from source assets into winning files using `exiftool -tagsFromFile ... -all:all` (unless `IGNORE_ORIG_METADATA=true`), stamps an XMP conversion note, and clones original modification timestamps via `touch -r`.
- **Safe Transaction Ledgers & Cleanup Sweeps:** Writes `.convertMedia_info.txt` and `.convertMedia_KEEP.txt` receipts so originals aren't deleted by default (`-d` required) and can be safely audited or archived to `.trash/` via `--trash`, `--trash-bigger`, `--trash-avif`, and `--fixkeep`.
- **Generic Self-Patching Manager (`patch_self.sh`):** Includes a standalone, project-agnostic patch applier that pulls `update.patch` from your download inbox into the project folder, previews changes, runs dry-run + `bash -n` checks, archives backups/artifacts into `.trash/`, and can also be invoked from anywhere via `--patch-self`.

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

## Termux `~/bin` Wrapper Setup (`PATH`)

Android shared storage (`/storage/emulated/0`) does not support executable permissions (`chmod +x`). To run `convertMedia.sh` from any media directory without typing its full path, copy the wrapper script into Termux's internal `$HOME/bin` folder and ensure `$HOME/bin` is in your `PATH`:

```bash
mkdir -p "$HOME/bin"
cp ./wrapper_at_temux_home_bin/convertMedia.sh "$HOME/bin/convertMedia.sh"
chmod +x "$HOME/bin/convertMedia.sh"

# Add $HOME/bin to PATH in ~/.bashrc if not already present:
grep -qxF 'export PATH="$HOME/bin:$PATH"' ~/.bashrc || echo 'export PATH="$HOME/bin:$PATH"' >> ~/.bashrc
source ~/.bashrc
```

*(Edit the target path inside `$HOME/bin/convertMedia.sh` if your repository lives somewhere other than `/storage/emulated/0/DriveSyncFiles/bin/convertMedia`.)*

## Usage

```bash
convertMedia.sh [options] #bash /path/to/convertMedia.sh [options]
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
# In convertMedia (from any directory via the ~/bin wrapper, or from project root):
convertMedia.sh --patch-self #bash ./patch_self.sh

# Override inbox directory or patch filename:
bash ./patch_self.sh --source-dir ~/downloads --name fix.patch
```

### Using `patch_self.sh` in Other Projects

1. **Install into target project:** Copy `patch_self.sh` into the root directory of any other repository (alongside its `.git/` folder or main scripts).
2. **Stage a patch:** Place `update.patch` in that project's root folder or save it to your inbox folder (`/storage/emulated/0/Download/update.patch`).
3. **Run from that project's root folder:**
   ```bash
   cd /path/to/other-project
   bash ./patch_self.sh
   ```
   *(Optional)* Add a `--patch-self` hook in your other project's main CLI script—or create a small `$HOME/bin/<other-project>.sh` wrapper—so you can trigger it from any working directory without `cd`-ing first.
4. **Automatic cleanup:** Applied patches (`.old`), rejected patches (`.fail`), discarded patches (`.trashed`), and `.orig` backups are automatically moved to `.trash/` inside that project folder.

**Environment overrides:** `PATCH_SOURCE_DIR` (default `/storage/emulated/0/Download`), `PATCH_DEFAULT_NAME` (default `update.patch`), `PATCH_BACKUP_SUFFIX` (default `.orig`).

## Reusable by Other Projects

Besides `patch_self.sh`, several companion utilities, Termux wrappers, and AI workflow files in this repository are project-agnostic and can be copied into other repositories:

| File | Category | Reusability Notes |
| :--- | :--- | :--- |
| `patch_self.sh` | Patching CLI | Drop-in interactive `patch -p1` manager with inbox auto-staging, duplicate detection, dry-run, `bash -n` syntax checks, and `.trash/` cleanup. |
| `AI-Context_promptAddon-percentRemaining.txt` | AI Workflow | Drop-in prompt addon instructing AI assistants to append a conservative remaining chat capacity estimate to every reply. |
| `tmp_generateUpdatePatch.py` | Patching Helper | Reusable scratchpad script for pasting and executing Python `update.patch` generators when a direct download attachment does not render. |
| `convertMedia_AI-Context-ProjectManagement.md` | AI Workflow | Adaptable AI patch-delivery protocol (selective file uploads, multi-part splitting, sandbox verification, and `update.patch` output). |
| `convertMedia_AI-NextTask_TODO.txt` | AI Workflow | Reusable handoff scratchpad pattern for carrying task recovery summaries between AI chat sessions. |
| `wrapper_at_temux_home_bin/convertMedia.sh` | Termux Wrapper | Minimal `$HOME/bin` `PATH` launcher template for invoking scripts stored on Android `/storage/emulated/0` from any directory. |
| `termux-patch-handler.sh` | Patching CLI (Draft) | Experimental multi-project Termux patch dispatcher (file or `http(s)://` URL); currently disabled via early `exit` pending testing. |
