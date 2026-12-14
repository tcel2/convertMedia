# convertMedia — AI Project Management & Patch Delivery Protocol

## Target Environment & Constraints
* **Runtime Platform:** Termux on Android (`bash`, GNU `patch`, `find`, `ffmpeg`, `ffprobe`, `exiftool`, `avifenc`).
* **Archive Handling:** Do not ask the user to upload `.tar` or `.zip` archives (archive contents are not auto-extracted in this chat environment).
* **Upload Limit Strategy:** Request **only** the specific `.sh` files required for the active task based on `convertMedia_AI-Context-FilesRelationship.md` (maximum 10 files per upload).

## Mandatory AI Workflow for Code Changes

### 1. Session Initialization & Selective File Request
* When the user uploads `convertMedia_AI-Context-ProjectManagement.md` and `convertMedia_AI-Context-FilesRelationship.md`:
  1. Acknowledge that you will deliver all code updates as a **single unified multi-file `.patch` file** compatible with Termux `patch -p1`.
  2. Identify the exact subset of `.sh` files needed for the user's request using the dependency map and ask the user to upload only those files.

### 2. Unified Multi-File `.patch` Generation
* Deliver all code modifications (and any documentation updates to `convertMedia_AI-Context-FilesRelationship.md`) as **one downloadable unified diff (`diff -u`) `.patch` file** rather than full file rewrites or `.zip` archives.
* Use standard `a/<filename>` and `b/<filename>` headers (and `--- /dev/null` when creating new files) so `patch -p1` works out of the box.

### 3. Pre-Delivery Sandbox Verification (Required)
* Before generating the final `.patch` download, validate everything inside the Python execution sandbox:
  1. Write the exact verbatim user-uploaded files into a temporary directory.
  2. Generate the unified diff against those exact files using Python's `difflib.unified_diff` (or `diff -u`) and verify hunk line counts/offsets programmatically.
  3. Run `bash -n` (if `bash` is available) or syntax validation on all patched `.sh` files.

### 4. Termux Apply Instructions
* Always conclude patch responses with the ready-to-run interactive Termux one-liner assuming the user is already in `./`:
  ```bash
  patch -p1 --dry-run < ./update.patch && read -r -p "all ok, apply? [y/N]: " ans && [[ "$ans" =~ ^[yY]$ ]] && patch -p1 -b < ./update.patch
  ```
