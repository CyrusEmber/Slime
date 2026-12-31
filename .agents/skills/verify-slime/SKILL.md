---
name: verify-slime
description: Choose and replay Slime player actions, inspect headless evidence and diagnose coverage drift, failed checks or verification changes.
---

# Verify Slime

From the project root use Python 3.11+ with pywin32 and the project engine. Follow [Windows](../../../docs/ai/windows.md) for hidden execution and engine discovery. Run `python -B tools/verify_slime.py doctor --json` before live checks. A successful doctor checks local prerequisites only.

## Select by intent

Use `python -B tools/verify_slime.py search 跳跃 --json` or search by driver name. Read the matching [feature map](feature_map.json) entry via `plan movement --related --json` with the same Python prefix. Use `list` for exact routable IDs. Other inventory entries provide a direct command or need manual review. A static label is a search hint. Confirm behavior in its driver.

- For changed player behavior use `python -B tools/verify_slime.py run movement --related --json`. Each distinct mapped invocation gets its own process. Use `placement` for the first campfire only and `build_menu storage` for shared integration. Check action observations AND the whole driver verdict.
- Use `./verify.ps1 food_index` for a focused direct check. Reproduce ordered batches through [the runner](../../../docs/ai/windows.md#headless-test-batches). Use `./verify.ps1 -Quick` for static and Python checks, `./verify.ps1` for full verification. A failed preflight leaves subsequent coverage unknown.
- For visual claims use [visual rounds](../../../docs/playbook.md#visual-rounds). For performance use [the budget checks](../../../docs/performance/performance-budget.md). Link their existing screenshots, measurements or traces. Keep feel and visual acceptance separate.

## Review and maintain

Read the run's manifest and stdout after teardown. Compare two matching movement records with `python -B tools/verify_slime.py compare BASE_MANIFEST CANDIDATE_MANIFEST`. Check environment, engine and input equivalence before claiming a change. Keep earlier evidence and never terminate processes by name.

When actions, bindings, drivers or prerequisites change, run `python -B tools/verify_slime.py audit`. Update the relevant area and journey, then replay the affected route in a fresh process. Audit checks references. Live replay verifies the actual controls. Record attempts, first failed condition, observed state and rerun paths. Distinguish blocked prerequisites, stale instructions, driver limitations, suspected gameplay defects and unknowns. Repair the responsible verification layer and replay before restoring a coverage claim.

For suite refactors use `inventory --json` and `./tools/measure_verification.ps1 -Label NAME` with a fresh label per revision. Budget for both full and independent groups. Run `python -B tools/verify_slime.py report output/verification/NAME --json` even if Quick or full fails. A nonzero report retains failures. It joins saved results to the current map, so save the report with the run. Compare equivalent groups separately from new coverage.
