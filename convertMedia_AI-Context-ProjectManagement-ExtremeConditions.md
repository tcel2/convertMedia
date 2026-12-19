# convertMedia — Extreme Conditions & Large-Task Safeguards (Opt-In Addon)

## Activation & User Override Directive
* **Opt-In Scope:** These rules apply **only** when this file (`convertMedia_AI-Context-ProjectManagement-ExtremeConditions.md`) is explicitly attached in the active chat session alongside `convertMedia_AI-Context-ProjectManagement.md`.
* **Unconditional User Override:** Every guideline in this file is strictly advisory and user-overrideable. If the user explicitly instructs to bypass, relax, or ignore any constraint (for example: *"ignore extreme conditions"*, *"combine into one patch"*, *"skip the capacity check"*, or *"proceed anyway"*), immediately honor the user's instruction without pushback or extra confirmation prompts.

## Dynamic Atomic Splitting Heuristic
When planning multi-part patches (`Part 1 of Y` through `Part Y of Y`) on large modules, dense logic, or broad refactors:
* **Dense Functions & Single Modules:** Prefer **1 complex/dense function (>60–80 lines)** or **1 small module (80–120 lines)** per intermediate patch part so every generated diff stays compact, ends cleanly at a closed brace (`}`), and passes `bash -n` without risking output truncation or tool timeouts.
* **Smart Micro-Grouping:** Allow grouping up to **2 small, closely related functions (<40 lines each)** within the same file into a single part whenever the combined diff payload remains under **~100–120 lines**, preventing unnecessary turn overhead and context burn.
* **Safe Dependency Order:** Always introduce new helper functions, variables, or sourced modules in an earlier part before removing or refactoring their callers in later parts.

## Soft Proactive Chat-Capacity Gate
* **Pre-Flight Check:** Before starting a new multi-part patch sequence (or resuming an in-progress `PLAN BY PART` manifest), check the current `Estimated chat capacity` percentage.
* **Low-Capacity Advisory (~35–40% or lower):** If remaining capacity is near or below **~35–40%**, pause before generating `Part 1` (or the next part) to warn the user that the current session may run out of context mid-sequence, and recommend starting a fresh chat with `convertMedia_AI-NextTask_TODO.txt` and the listed `TARGET FILES`.
* **Overrideable Execution:** Treat this gate as a soft recommendation—if the user replies to continue in the current chat anyway, proceed immediately with the next patch part.
