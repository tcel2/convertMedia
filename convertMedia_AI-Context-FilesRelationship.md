# convertMedia Codebase Architecture & AI Reference Map

## Overview
`convertMedia.sh` is a modular Bash CLI tool that scans directories for legacy image/animation assets (`.gif`, `.jpg`, `.jpeg`, `.png`, `.bmp`, `.tiff`, `.tif`, `.tga`) as well as bloated `.webp` files, encodes them into **AVIF** and **WebP**, evaluates byte-size savings against `MIN_SAVINGS_PERCENT`, preserves timestamps/XMP metadata, writes transaction sidecar ledgers (`.convertMedia_info.txt` / `.convertMedia_KEEP.txt`), and provides standalone trash/cleanup sweeps.

## File Inventory & Dependency Graph

| File | Role | Key Exports / Functions | Depends On |
| :--- | :--- | :--- | :--- |
| `README.md` | GitHub repository overview, AI-generation disclosure, Termux `~/bin` wrapper setup, CLI usage & multi-project `patch_self.sh` guide | None | None |
| `LICENSE.txt` | Short repository license notice / summary | None | None |
| `LICENSE-APACHE-2.0.txt` | Full Apache License 2.0 legal text | None | None |
| `convertMedia_AI-NextTask_TODO.txt` | Multi-part patch manifest (`TASK`, `TARGET FILES`, `PLAN BY PART`) written in Part 1 of multi-part patches and cleared on final Part Y, plus manual recovery handoff scratchpad between chats | None | None |
| `AI-Context_promptAddon-percentRemaining.txt` | Cross-project AI prompt addon instructing the assistant to append a conservative remaining chat capacity estimate at the end of every response | None | None |
| `convertMedia_AI-Context-ProjectManagement-ExtremeConditions.md` | Opt-in, user-overrideable AI protocol addon enforcing dynamic atomic function/module splitting and a soft proactive chat-capacity gate for large or complex tasks | None | None |
| `tmp_generateUpdatePatch.py` | Scratchpad/runner script for pasting the sandbox Python patch generator when no direct file download link is rendered | Standalone Python script (`update.patch` generator) | None |
| `wrapper_at_temux_home_bin/convertMedia.sh` | Termux `$HOME/bin` `PATH` wrapper forwarding CLI arguments to the repository's `convertMedia.sh` | `exec bash /storage/emulated/0/DriveSyncFiles/bin/convertMedia/convertMedia.sh "$@"` | `convertMedia.sh` |
| `patch_self.sh` | Generic drop-in interactive self-patching utility (auto-stages from inbox, early discard, dry-run, `bash -n` syntax check, `.trash/` archival) | Standalone CLI script (`--source-dir`, `--name`, `PATCH_SOURCE_DIR`) | `patch_self.py` |
| `patch_self.py` | AST write-target inspector & Termux `/tmp` path rewriter for fallback Python patch generator scripts | `main()` CLI (`<py_path> <expected_patch> <resolved_tmp>`) | None |
| `termux-patch-handler.sh` | Untested/draft Termux URL-or-file multi-project patch dispatcher (currently disabled via early `exit`) | Standalone draft CLI script | None |
| `convertMedia.sh` | Entry point, CLI flag parser, main file processing loop | Parses CLI flags (`--patch-self` and `--dbg-env-info` early hooks), sources all 16 libraries, orchestrates scan -> encode -> evaluate -> summary -> `termux-media-scan` | All 16 `convertMedia_lib*.sh` modules + `patch_self.sh` |
| `convertMedia_libCfg.sh` | Global default configuration | `MIN_SAVINGS_PERCENT`, `QUALITY_AVIF_IMG`, `QUALITY_AVIF_GIF`, `PRESET_AVIF`, `QUALITY_WEBP_IMG`, `LOG_FILE`, `TRASH_DIR`, `IGNORE_ORIG_METADATA`, `RECURSIVE_MODE`, `ENABLE_TTS`, `TTS_MIN_DURATION`, `IGNORE_BIG_WEBP`, `BIG_WEBP_DEEPSCAN`, `WEBP_MIN_SCAN_BYTES`, `WEBP_MAX_BPP_X100` | None |
| `convertMedia_libCore.sh` | Process lifecycle, dependency checks, ETA, animation probe, batch `termux-media-scan` flush, TTS completion alert, post-run prompt | `record_media_scan_path()`, `flush_termux_media_scan()`, `notify_tts_completion()`, `cleanup_handler()`, `verify_dependencies()`, `calculate_eta()`, `check_if_animated()`, `prompt_post_conversion_trash()` | `libMsg.sh` (`print_interrupted_banner`), `libCfg.sh` (`ENABLE_TTS`, `TTS_MIN_DURATION`) |
| `convertMedia_libDebugInfo.sh` | Runtime, terminal, dependency version, and config diagnostics (`--dbg-env-info`) | `dbg_probe_cmd_version()`, `dbg_probe_ffmpeg_codecs()`, `print_dbg_env_info()` | `libCfg.sh` flags |
| `convertMedia_libScan.sh` | File discovery via `find` & bloated `.webp` filtering | `discover_target_assets()` (respects `RECURSIVE_MODE`, `IGNORE_BIG_WEBP`, excludes `*_original.webp`) | `libCfg.sh`, `libWebp.sh` |
| `convertMedia_libWebp.sh` | Bloated `.webp` size/BPP/bitstream inspection | `inspect_webp_container()`, `is_webp_bloated_candidate()` (supports `--big-webp-deepscan` / `-W`) | `libCfg.sh`, `libLog.sh` |
| `convertMedia_libEngine.sh` | FFmpeg / `avifenc` encoding & alpha transparency verification | `encode_webp()`, `verify_pixel_transparency()`, `encode_avif()` (3-method alpha fallback pipeline) | `libLog.sh` (`log_message`), `libCfg.sh` |
| `convertMedia_libFormat.sh` | Winner selection & format constraint resolution | `resolve_format_constraints()`, `evaluate_and_finalize_winners()` | `libCore.sh`, `libFinalize.sh` |
| `convertMedia_libFinalize.sh` | Post-win metadata, timestamp sync, ledger writes, `_cvMkeepBest` & `_original.webp` collision-safe renaming, MediaStore path queuing | `stage_original_webp_source()`, `promote_staged_webp_target()`, `finalize_single_winner()`, `finalize_dual_winners()`, `finalize_original_winner()` | `libCore.sh`, `libMetadata.sh`, `libLog.sh`, `libMsg.sh` |
| `convertMedia_libMetadata.sh` | `exiftool` native copy + deterministic XMP JSON envelope injection & order-/whitespace-proof verification | `build_xmp_metadata_payload()`, `apply_conversion_metadata()`, `get_metadata_description()`, `validate_metadata_stamp()` | `libCfg.sh`, `libSidecar.sh` |
| `convertMedia_libSidecar.sh` | Pre-conversion `-G1` non-thumbnail JSON extraction & `_metadata.json` / `_keep.json` promotion | `extract_source_metadata_json()`, `cleanup_source_metadata_json()`, `finalize_metadata_sidecar()` | `libCfg.sh` (`IGNORE_ORIG_METADATA`) |
| `convertMedia_libLog.sh` | Session logging & sidecar ledger generation | `initialize_log()`, `log_message()`, `write_transaction_info()` | `libCfg.sh` (`LOG_FILE`) |
| `convertMedia_libMsg.sh` | ANSI terminal UI banners, help text, progress/status output | `show_help()`, `print_startup_banner()`, `print_scan_results()`, `print_skip_*()`, `print_processing_status()`, `print_winner_msg()`, `print_original_winner_msg()`, `print_interrupted_banner()`, `print_final_summary()` | `libCfg.sh` flags |
| `convertMedia_libTrashCore.sh` | Safe file archival helper (supports `--dry-run`) & MediaStore removal queuing | `archive_to_trash()` | `libCore.sh`, `libCfg.sh` (`TRASH_DIR`), `DRY_RUN_MODE` |
| `convertMedia_libTrashPost.sh` | Standalone `--trash` sweep (moves originals & ledgers to `.trash/`) | `execute_trash_sweep_generic()` (respects `RECURSIVE_MODE`) | `libTrashCore.sh`, `libMetadata.sh`, `libCfg.sh` |
| `convertMedia_libTrashBigger.sh` | Standalone `--trash-bigger` and `--trash-avif` sweeps | `execute_trash_bigger_sweep()`, `execute_trash_avif_sweep()` (both respect `RECURSIVE_MODE`) | `libTrashCore.sh`, `libMetadata.sh`, `libCfg.sh` |
| `convertMedia_libFixKeep.sh` | Standalone `--fixkeep` retroactive KEEP-ledger & `_cvMkeepBest` repair sweep | `execute_fix_keep_sweep()` (respects `RECURSIVE_MODE`) | `libCore.sh`, `libCfg.sh` |

## Reusable by Other Projects

Several files in this repository are project-agnostic and can be copied directly into other Bash, Termux, or AI-assisted repositories with zero or minimal adaptation:

| File | Reusability Scope | How to Reuse in Another Project |
| :--- | :--- | :--- |
| `patch_self.sh` + `patch_self.py` | **Drop-in module pair** (Bash + GNU `patch` + Python 3) | Copy both files into the root of any Bash/Git repository and run `bash ./patch_self.sh` (or wire a `--patch-self` CLI flag) to stage, preview, dry-run, `bash -n` validate, and apply `update.patch` files while archiving artifacts in `.trash/`. |
| `AI-Context_promptAddon-percentRemaining.txt` | **Drop-in AI prompt addon** (any project) | Attach alongside your project's AI instructions in any chat session to append a conservative remaining chat capacity estimate at the end of every response. |
| `tmp_generateUpdatePatch.py` | **Drop-in local fallback runner** (any project using `.patch` workflows) | Copy into any repository root as a reusable scratchpad for pasting and executing sandbox Python `update.patch` generators when a chat attachment link fails to render. |
| `convertMedia_AI-Context-ProjectManagement.md` | **Template / adaptable protocol** | Adapt the project name and target environment section to enforce selective file uploads, Part 1 `TODO` manifest checkpoints for multi-part patches, sandbox diff validation, and downloadable `update.patch` delivery in any AI-assisted repository. |
| `convertMedia_AI-Context-ProjectManagement-ExtremeConditions.md` | **Template / adaptable addon** | Attach alongside `convertMedia_AI-Context-ProjectManagement.md` (or adapt for other projects) when tackling large/complex refactors to add overrideable atomic function splitting and a soft low-capacity gate. |
| `convertMedia_AI-NextTask_TODO.txt` | **Pattern / adaptable scratchpad** | Copy (or rename to `<project>_AI-NextTask_TODO.txt`) as a persistent multi-part `PLAN BY PART` checkpoint and crash-recovery manifest across AI chat sessions. |
| `wrapper_at_temux_home_bin/convertMedia.sh` | **Template wrapper** (Termux Android) | Copy to `$HOME/bin/<other-project>.sh`, update the `exec bash /path/to/<other-project>.sh "$@"` target path, and `chmod +x` it so scripts stored on `/storage/emulated/0` can be invoked globally via `PATH`. |
| `termux-patch-handler.sh` | **Draft / experimental dispatcher** (Termux Android) | Once tested and enabled (currently disabled via early `exit`), provides a centralized multi-project patch dispatcher under `/storage/emulated/0/DriveSyncFiles/bin/` supporting local `.patch` files or `http(s)://` URLs. |

## Shared Global State & Contracts
* **CLI State Flags:** `DELETE_ORIGINALS`, `TRASH_MODE_ONLY`, `TRASH_BIGGER_ONLY`, `TRASH_AVIF_ONLY`, `FIX_KEEP_ONLY`, `DISABLE_AVIF`, `KEEP_ALL_CONVERSIONS`, `DRY_RUN_MODE`, `RECURSIVE_MODE`, `ENABLE_TTS`, `IGNORE_BIG_WEBP`, `BIG_WEBP_DEEPSCAN`.
* **MediaStore Queue:** `MEDIA_SCAN_PATHS` array in `libCore.sh` accumulates created, renamed, and deleted/trashed media paths, flushed once at batch completion (before optional `--trash`) and after `--trash*` / `--fixkeep` sweeps via `flush_termux_media_scan()`.
* **Sidecar Ledgers:**
  * `<file>.convertMedia_info.txt`: Written when AVIF and/or WebP beats `threshold_size` (for re-compressed `.webp` sources, named `<base>_original.webp.convertMedia_info.txt` with `source_file` pointing to `<base>_original.webp`). Contains `source_file`, `detected_codec`, `original_bytes`, `avif_bytes`, `webp_bytes`, `winning_format`.
  * `<file>.convertMedia_KEEP.txt`: Written when original beats compression targets; original file is renamed to `<base>_cvMkeepBest.<ext>`.
  * `<converted>_metadata.json`: Compact single-line `-G1` non-thumbnail metadata sidecar kept when XMP envelope verification succeeds (trash-eligible under `--trash*`).
  * `<converted>_keep.json`: Preserved permanently beside the converted image when XMP write or verification fails (ignored by `--trash*`).
* **Find Depth Rule:** All `find` commands across `libScan.sh`, `libTrashPost.sh`, `libTrashBigger.sh`, and `libFixKeep.sh` evaluate `${RECURSIVE_MODE:-false}`—inserting `-maxdepth 1` immediately after `.` when `false`.

## Quick Upload Guide for Future AI Sessions
Upload `convertMedia_AI-Context-ProjectManagement.md`, this map (`convertMedia_AI-Context-FilesRelationship.md`), and optionally `AI-Context_promptAddon-percentRemaining.txt` or `convertMedia_AI-Context-ProjectManagement-ExtremeConditions.md` (for large/complex refactoring) **plus only the files relevant to your task**:
* **CLI flags / execution flow / diagnostics:** `convertMedia.sh`, `convertMedia_libCfg.sh`, `convertMedia_libMsg.sh`, `convertMedia_libDebugInfo.sh`
* **File scanning / directory traversal / WebP inspection:** `convertMedia_libScan.sh`, `convertMedia_libWebp.sh`, `convertMedia_libTrashPost.sh`, `convertMedia_libTrashBigger.sh`, `convertMedia_libFixKeep.sh`
* **Encoding quality / codecs / alpha transparency:** `convertMedia_libEngine.sh`, `convertMedia_libCfg.sh`
* **Savings thresholds / winner logic / renaming:** `convertMedia_libFormat.sh`, `convertMedia_libFinalize.sh`, `convertMedia.sh`
* **Metadata / ExifTool behavior:** `convertMedia_libMetadata.sh`, `convertMedia_libSidecar.sh`, `convertMedia_libFinalize.sh`
* **Cleanup / `--trash*` / `--fixkeep` behavior:** `convertMedia_libTrashCore.sh`, `convertMedia_libTrashPost.sh`, `convertMedia_libTrashBigger.sh`, `convertMedia_libFixKeep.sh`
