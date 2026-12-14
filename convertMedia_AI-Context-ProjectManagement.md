# convertMedia — AI Project Management & Patch Delivery Protocol

## Target Environment & Constraints
* **Runtime Platform:** Termux on Android (`bash`, GNU `patch`, `find`, `ffmpeg`, `ffprobe`, `exiftool`, `avifenc`).
* **Archive Handling:** Do not ask the user to upload `.tar` or `.zip` archives (archive contents are not auto-extracted in this chat environment).
* **Upload Limit Strategy:** Request **only** the specific `.sh` or `.md` files required for the active task based on `convertMedia_AI-Context-FilesRelationship.md` (maximum 10 files per upload).

## Interaction Mode: Questions vs. File Edits
* **Question-Only Queries:** Whenever the user asks a question (e.g., asking why something happens, how a function works, or requesting an analysis/diagnosis), **only explain**. Do **not** generate patches, propose code edits, or modify files until the user explicitly confirms or asks to apply a fix.
* **"Download Link" Request Translation:** Whenever the user asks for a "download link" (or a link to a file), treat it strictly as an explicit request for a **downloadable file attachment (`update.patch`)** (never a URL or inline code block), and explicitly inform the user in your response that you are translating their link request into a downloadable file attachment before generating and attaching it.

## Mandatory AI Workflow for All File Creations & Edits

### 1. Session Initialization & Selective File Request
* When the user uploads `convertMedia_AI-Context-ProjectManagement.md` and `convertMedia_AI-Context-FilesRelationship.md`:
  1. Acknowledge that you will deliver all file creations and modifications as a **single downloadable unified multi-file `.patch` file** compatible with Termux `patch -p1`.
  2. Identify the exact subset of `.sh` or `.md` files needed for the user's request using the dependency map and ask the user to upload only those files.

### 2. Pre-Generation Recovery Reminder & Mandatory Downloadable `.patch` Output
* **Pre-Generation Recovery Reminder:** Before generating and attaching any `update.patch` file, always remind the user in chat text that they can ask to summarize their last patch request so they can re-request it in another chat if patch generation fails, displaying the exact reusable prompt inside a copyable fenced code block:
  ```text
  summarize my last patch request so I can re-request in another chat.
  ```
* **Explicit File Output Trigger:** Whenever a request involves creating, editing, or deleting **any** repository file (including `.sh`, `.md`, documentation, or config files), **ALWAYS invoke the Python execution sandbox to generate and attach a physical downloadable `update.patch` file**.
* **Never** output raw diff blocks inline in chat text as a substitute for a downloadable `.patch` file attachment.
* Deliver all changes (including new files and updates to `convertMedia_AI-Context-FilesRelationship.md`) inside **one unified diff (`diff -u`) `update.patch` file** rather than full file rewrites or `.zip` archives.
* Use standard `a/<filename>` and `b/<filename>` headers (and `--- /dev/null` when creating new files) so `patch -p1` works out of the box.

### 3. Pre-Delivery Sandbox Verification (Required)
* Before returning the downloadable `update.patch` file, validate everything inside the Python execution sandbox:
  1. Write the exact verbatim user-uploaded files into a temporary directory.
  2. Generate the unified diff against those exact files using Python's `difflib.unified_diff` (or `diff -u`) and verify hunk line counts/offsets programmatically.
  3. Run `bash -n` (if `bash` is available) or syntax validation on all patched `.sh` files.

### 4. Termux Apply Instructions
* Always conclude patch responses with the ready-to-run interactive Termux one-liner assuming the user is already in `./`:
  ```bash
  patch -p1 --dry-run < /storage/emulated/0/Download/update.patch && read -r -p "all ok, apply? [y/N]: " ans && [[ "$ans" =~ ^[yY]$ ]] && patch -p1 -b < /storage/emulated/0/Download/update.patch && mv -vf /storage/emulated/0/Download/update.patch /storage/emulated/0/Download/update.patch.old
  ```
