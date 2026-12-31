# Verification results · 2026-12-30 to 31

The pilot actions passed. **Full verification remains red.** The two independent sweeps found the same three failing Godot drivers. No gameplay changes, test removal, threshold changes or acceptance decisions were made.

## Scope and reproducibility

Windows 11, HIH-D-29272, Python 3.14.6, custom Godot 4.7.2 console, working tree at d3a0dc464d6b77644347ef241eb17c76d4cd83a8 with local changes. See the [candidate status](../../../output/verification/organize-after/revision.txt). Both runs used the existing import cache and runner grouping, fixed clocks and private caches where specified. No cold-import or GPU speed claim. The local output directory is ignored by Git.

The [baseline](../../../output/verification/organize-before/report.json) and [candidate](../../../output/verification/organize-after/report.json) join the two group logs and original Python attempts to the current inventory. Use the separate [Python retry](../../../output/verification/organize-after/python-retry.log) for the final Python verdict. Each report records individual status, disposition, command, source and group log. Static labels can omit dynamic observations. Names and categories are navigation aids. Detailed action evidence covers 11 routes on 9 drivers. Remaining drivers have technical classification only. Helpers and standalone tool candidates are listed for review. Visual rounds, performance budgets, manual feel and third-party authoring workflows were outside these headless runs.

The direct Quick and full commands stopped in both rounds at the index reference to untracked `scripts/slime_forms/face_editor.gd`. Independent scene checks passed 2/2. Both [drift checks](../../../output/verification/organize-after/docs.log) identified missing owners for chamber_paddles, chamber_tentacle and player_volume. No staging changes were made.

## Paired evidence

| Workload | Baseline | Candidate | Interpretation |
| --- | --- | --- | --- |
| Godot drivers | 216/219 | 216/219 | Identical names, order, grouping and failing drivers |
| Independent groups / launches | 114 / 117 | 114 / 117 | Four folding modes, no extra integrated launch |
| 113 groups excluding interrupted group 18 | 3864.375 s | 4196.527 s | +8.6% observed, includes failures and new assertions |
| 108 passing groups excluding 8, 12, 18, 53, 59, 99 | 3211.477 s | 3529.654 s | +9.9% observed, one sample per group and different sessions |
| Movement | 3.99 s, 7 checks | 4.10 s, 7 checks | Tap 0.262 m and charged 0.754 m in both |
| Build menu | 31.23 s, 99 checks | 31.70 s, 101 checks | Site and preview readiness added |
| Language | 34.72 s, 56 checks | 32.41 s, 63 checks | Added settings, selection, hit and switch checks |
| Python discovery | 236 run, 1 error, 17 skips | 237 run, 1 error, 17 skips, then 241 run, 17 skips and no errors | Changed test set, no timing comparison |

Group 18 recorded 27196.036 s across the interruption, versus 32.456 s initially. A [separate replay](../../../output/verification/organize-after/group18-retry.log) passed in 34.61 s. Do not substitute this into the original result. The baseline was a rolling run. Focused baseline runs preceded the driver edits, group 8 finished before placement extraction and group 59 before language changes. Later baseline groups used the corrected timeout path. The original unpacking failure was reproduced independently. There is no clean-revision performance attribution.

## Decisions and findings

- Retain the existing movement thresholds. All pilot PASS labels and multiplicities remained present. The new report extracts both rises and rejects missing values. The measured delta is 0.492 m. Physical bindings and feel require playtesting.
- Keep one placement implementation and the full build workflow. The [focused route](../../../output/verification/20261230T180216671896Z-a35d60c9/manifest.json) took 29.53 s. Splitting every step into a separate launch would repeat world setup. Group 8 retained seven builds and 22258 ticks. [Two actions](../../../output/verification/organize-after/shared.json) used one launch in 35.11 s. An injected false storage assertion in runner output fails the shared result while leaving placement observed. No gameplay fault was injected.
- Language passed on the desktop before edits. The earlier sandbox persistence errors do not establish a gameplay defect. An isolated configuration probe now gates persistence. The [failed pointer replay](../../../output/verification/20261230T180509987902Z-aa3e538a/stdout.log) found the button at y = -26.75 on the dummy 64×64 viewport. The [corrected replay](../../../output/verification/20261230T180603460612Z-1ac48d43/stdout.log) hit LanguageSwitch twice at 1280×720 and restored selection. Signal and F10 remain distinct.
- The runner now retains partial timeout output. An isolated 0.1 s [timeout](../../../output/verification/20261231T025546216162Z-06ba9c79/manifest.json) followed by a normal 180 s budget [retry](../../../output/verification/20261231T025546370177Z-10e5022c/manifest.json) left the unrelated process, sentinel file and scratch inventory intact. The CLI correctly returned 1 then 0.
- [Abbey](../../../output/verification/organize-after/group12.log) stopped near (-11.31, 2.20, -12.51) en route to (-11.26, -15). [Market](../../../output/verification/organize-after/group53.log) stopped near (-0.06, -2.64, -13.88) en route to (0, -17.46). Preserve both paths. The shared parent assertion masked different destinations. Movement, layout and driver causes remain open.
- [Valley editor](../../../output/verification/organize-after/group99.log) exceeded 180 s twice. Last new marker was gate play before the legacy reload. Profile scene transitions before changing setup. No evidence yet distinguishes cumulative cost from a stalled transition.
- The baseline local model board connection aborted at test_model_board.py:120 and passed on both subsequent attempts. The candidate inventory encountered an unavailable Git configuration. Tracking now becomes unknown when the index cannot be read. A regression covers that fallback. Missing local model evidence accounts for the skipped cases. No checks were retired.

## Remaining work

The [checklist](tasks.md) tracks implementation separately from user acceptance. The inventory covers 219 Godot drivers, 26 Python files, 21 helpers and 20 tool candidates. The two original inventories had 285 entries before the measurement script was added. The final structural audit covered 286 entries. All 42 focused verification tests passed.

| Tasks | Evidence still needed |
| --- | --- |
| 1.4, 2.5 | Review generic retain decisions against actual overlapping observations. Document distinct setup, fault detection and potential savings before changing additional drivers. No retirement has been justified. |
| 3.1 | Check the eight area assignments against their maintained guides. The 11 runnable routes cover 9 drivers. The other 236 test files have no detailed action mapping. Record technical-only and uncovered paths separately. |
| 3.3 | Shared and related runs passed. Verify equivalent direct and CLI execution for an ordered multi-driver route, including hand-off, timing and isolation. |
| 4.2 | The [bounce](../../../output/verification/20261230T180250413440Z-3ec54e31/manifest.json) and [native ECS](../../../output/verification/20261230T180252896314Z-f3fc1e2e/manifest.json) runs succeeded. Verify that a fresh session can reproduce and diagnose a stale route using only the skill. |
| 4.4 | Pilot logs retain every original assertion label. The other grouped summaries do not establish assertion-by-assertion equivalence. Complete the coverage review and retain open failures for review. |

## Reproduction

Run from the project root with the desktop environment described in [Windows](../../../docs/ai/windows.md). Each measurement label must be fresh. The independent groups run even when the normal entry fails. A failing command retains evidence and returns nonzero.

```powershell
python -B tools/verify_slime.py audit
python -B tools/verify_slime.py plan movement --related --json
python -B tools/verify_slime.py run build_menu storage --json
python -B tools/verify_slime.py run language --json
python -B tools/verify_slime.py compare output/verification/20261230T180246361446Z-920a9094/manifest.json output/verification/organize-after/movement.json
python -B tests/test_verification.py
./verify.ps1 abbey kingdom_depths valley_editor
./tools/measure_verification.ps1 -Label review01
python -B tools/verify_slime.py report output/verification/review01 --json
openspec validate organize-slime-verification --strict
```
