# convertMedia — AI Project Management & Patch Delivery Protocol

## Target Environment & Constraints
* **Runtime Platform:** Termux on Android (`bash`, GNU `patch`, `find`, `ffmpeg`, `ffprobe`, `exiftool`, `avifenc`). Note: `/storage/emulated/0` does not support `chmod +x`, so scripts must be invoked via `bash ./<script>.sh`.
* **Archive Handling:** Do not ask the user to upload `.tar` or `.zip` archives (archive contents are not auto-extracted in this chat environment).
* **Upload Limit Strategy:** Request **only** the specific `.sh` or `.md` files required for the active task based on `convertMedia_AI-Context-FilesRelationship.md` (maximum 10 files per upload).
* **Module Size Guideline:** Keep individual `.sh` modules small and single-purpose (ideally **80–120 lines**) so future patches touch minimal code and avoid tool-payload timeouts.

## Interaction Mode: Questions vs. File Edits
* **Question-Only Queries:** Whenever the user asks a question (e.g., asking why something happens, how a function works, or requesting an analysis/diagnosis), **only explain**. Do **not** generate patches, propose code edits, or modify files until the user explicitly confirms or asks to apply a fix.
* **"Download Link" Request Translation:** Whenever the user asks for a "download link" (or a link to a file), treat it strictly as an explicit request for a **downloadable file attachment (`update.patch.txt`)** (never a URL or inline code block), and explicitly inform the user in your response that you are translating their link request into a downloadable file attachment before generating and attaching it.

## Mandatory AI Workflow for All File Creations & Edits

### 1. Session Initialization & Selective File Request
* When the user uploads `convertMedia_AI-Context-ProjectManagement.md` and `convertMedia_AI-Context-FilesRelationship.md` (along with optional `AI-Context_promptAddon-percentRemaining.txt` or `convertMedia_AI-NextTask_TODO.txt` when attached):
  1. If `AI-Context_promptAddon-percentRemaining.txt` is uploaded in the session, immediately adopt and follow all instructions inside it (such as appending the remaining chat capacity estimate to every response).
  2. If `convertMedia_AI-NextTask_TODO.txt` is uploaded and non-empty:
     * **Multi-Part Crash Recovery (`PLAN BY PART` manifest):** Inspect any uploaded target files against the `PLAN BY PART` checklist inside `convertMedia_AI-NextTask_TODO.txt` to auto-detect which parts are already applied on disk, ask for any missing target files from `TARGET FILES` if needed, and resume directly from the first incomplete part (`Part K of Y`).
     * **Manual Recovery Summary:** If it contains a free-form recovery summary rather than a `PLAN BY PART` manifest, analyze its contents, identify any additional files needed from the dependency map, and ask the user for confirmation before applying it (clearing `convertMedia_AI-NextTask_TODO.txt` on the final part).
  3. Acknowledge that you will deliver file creations and modifications as **downloadable unified `.patch` file(s)** compatible with Termux `patch -p1` (splitting into small sequential parts whenever a task touches 3+ files or ~150+ lines).
  4. Identify the exact subset of `.sh` or `.md` files needed for the user's request using the dependency map and ask the user to upload only those files.

### 2. Multi-Part Split Patch Protocol (Preventing Output Timeouts)
* **When to Split:** Whenever a task creates or modifies **3 or more files** or involves **~150+ lines** of total file payload (including splitting large single-file edits across multiple sequential parts when needed), split the work into small sequential parts (**1–2 files or single-file batches per patch**, delivered as `update.patch.txt` one part per turn).
  * **Extreme Conditions Addon (Opt-In):** When `convertMedia_AI-Context-ProjectManagement-ExtremeConditions.md` is attached in the session (and not overridden by the user), apply its stricter dynamic atomic function/module splitting heuristic and soft proactive chat-capacity gate.
* **Part 1 of Y — Standalone TODO Checkpoint (Mandatory):**
  * Always dedicate **Part 1 of Y exclusively** to writing a self-contained, itemized per-part manifest into `convertMedia_AI-NextTask_TODO.txt` (do **not** include any code or documentation edits in Part 1).
  * Use this exact structure inside `convertMedia_AI-NextTask_TODO.txt`:
    ```text
    TASK: <concise overall goal>

    TARGET FILES:
    - <file1>
    - <file2>

    PLAN BY PART:
    - Part 2 of Y: <exact files & specific deliverables/functions/sections>
    - Part 3 of Y: <exact files & specific deliverables/functions/sections>
    ...
    - Part Y of Y: <final code/doc deliverables, convertMedia_AI-Context-FilesRelationship.md update if needed, and clear convertMedia_AI-NextTask_TODO.txt>
    ```
* **Parts 2 through Y-1 — Intermediate Code/Doc Parts:**
  * Leave `convertMedia_AI-NextTask_TODO.txt` completely untouched during intermediate parts (`Part 2` through `Part Y-1`) to keep diffs compact and conflict-free.
  * **Safe Ordering:** Always create/source new helper modules in earlier parts before trimming or refactoring callers in later parts so the codebase never hits a missing-function state between parts.
* **Mandatory Commit-Hold Warning:** On **every intermediate part** (`Part X of Y` where `X < Y`, including `Part 1 of Y`), display a prominent warning in chat text:
  > ⚠️ **Patching still incomplete (Part X of Y) — do not `git commit` yet.**
* **Part Y of Y — Final Part & Cleanup:**
  * Apply the final code/doc edits, update `convertMedia_AI-Context-FilesRelationship.md` if modules/workflows were added, split, or removed, and include a hunk clearing `convertMedia_AI-NextTask_TODO.txt` back to empty (`0` bytes).
  * Confirm completion in chat text (`✅ Patching complete — safe to test and commit`).
* **Multi-Chat Crash Recovery:**
  * If a chat hangs or times out mid-task, the user opens a new chat and uploads `convertMedia_AI-Context-ProjectManagement.md`, `convertMedia_AI-Context-FilesRelationship.md`, `convertMedia_AI-NextTask_TODO.txt`, and the listed `TARGET FILES`.
  * The new AI session inspects the uploaded files against the `PLAN BY PART` manifest in `convertMedia_AI-NextTask_TODO.txt` to auto-detect which parts are already applied on disk and resumes from the first incomplete part.

### 3. Pre-Generation Recovery Reminder & Mandatory Downloadable `.patch` Output
* **Pre-Generation Recovery Reminder:** Before generating and attaching any `update.patch.txt` file, always remind the user in chat text that they can ask to summarize their last patch request (to paste into `convertMedia_AI-NextTask_TODO.txt` and re-request in another chat if patch generation fails), displaying the exact reusable prompt inside a copyable fenced code block:
  ```text
  summarize my last patch request so I can re-request in another chat.
  ```
* **Explicit File Output Trigger:** Whenever a request involves creating, editing, or deleting **any** repository file (including `.sh`, `.md`, documentation, or config files), **ALWAYS invoke the Python execution sandbox to generate and attach a physical downloadable `update.patch.txt` file**.
* **On-Demand `tmp_generateUpdatePatch.py` Fallback:** Do **not** print a duplicate copy of the Python generator script at the end of every patch response (to conserve output tokens and avoid timeouts, as the collapsed sandbox tool accordion already shows the executed script). Only provide a standalone `tmp_generateUpdatePatch.py` script (writing `update.patch.txt` in the current directory) along with the runner command `pyTmp=tmp_generateUpdatePatch.py; TMPDIR="${TMPDIR:-${PREFIX:-/data/data/com.termux/files/usr}/tmp}" python3 "$pyTmp" && [ -s update.patch.txt ] && cp -vf "$pyTmp" .trash/ && : > "$pyTmp"` in a copyable fenced `bash` block if the user reports that the downloadable `update.patch.txt` attachment failed to render.
* **Never** output raw diff blocks inline in chat text as a substitute for a downloadable `.patch` file attachment or the `tmp_generateUpdatePatch.py` Python generator fallback.
* Deliver each step's changes inside **one unified diff (`diff -u`) `update.patch.txt` file** rather than full file rewrites or `.zip` archives.
* Use standard `a/<filename>` and `b/<filename>` headers (and `--- /dev/null` when creating new files) so `patch -p1` works out of the box.

### 4. Pre-Delivery Sandbox Verification (Required)
* Before returning the downloadable `update.patch.txt` file, validate everything inside the Python execution sandbox:
  1. Write the exact verbatim user-uploaded files into a temporary directory.
  2. Generate the unified diff against those exact files using Python's `difflib.unified_diff` (or `diff -u`) and verify hunk line counts/offsets programmatically.
  3. Run `bash -n` (if `bash` is available) or syntax validation on all patched `.sh` files.

### 5. Termux Apply Instructions
* Always conclude patch responses with the ready-to-run command `convertMedia.sh --patch-self #bash ./patch_self.sh` (invocable from any directory via the `~/bin` PATH wrapper, with the project-root fallback commented):
  ```bash
  convertMedia.sh --patch-self #bash ./patch_self.sh
  ```
