# Survival tables verification · 2026-12-13

## Input replay

On Godot 4.7.2 Mono, run the console executable with `--headless --fixed-fps 60 --path . --script res://tools/probe_survival.gd`. One continuous session uses movement, form changes and normal interactions. It does not set player positions, grant items or adjust timers. It waits through crop growth in simulation time. A missed waypoint or failed check exits nonzero.

| Path | Observation |
|---|---|
| Slope to bowl | Gathered clay, fired and installed a shell, ate two berries and split. Three intact berries and a stone reached the top. After rolling down in water form the same tool remained and the ordinary shell accepted pulp. Juvenile volume rose from 35 to 65. |
| Field to storage | Two seed trips paid for lining and a sac. The stored stone and berry returned in reverse order with the same object identities. |
| Wild to cultivated | A wild mycelium pickup mixed with gel on the return trip. Two natural 35-second bed cycles each yielded one mushroom. After feeding both through the pool the juvenile reached 85. |
| Second use of the slope | Grain and berries made separate descents. Flour retrieved from the sac mixed with pulp. The juvenile took 35 of 40 points and reached 120. The pool retained five points. |

The input replay uses the stone form before approaching wheat and before carrying the grinding batch up the ramp. In water form a sufficiently long approach can grind the cargo before reaching the hill. The slope is a repeatable opportunity to grind. The recipe has no location check.

## Verification results

- Both `define-survival-data-tables` and `produce-survival-models` passed strict validation. Quick verification passed 19 Python tests, module ownership and both generated entries.
- `./verify.ps1` passed 50 of 50 Godot runs. The focused `homestead foraging phase_three phase_three_loop phase_two_inventory phase_one_resources survival_catalog survival_transactions` run passed eight of eight.
- The final mushroom growth and feeding adjustments were checked with the rendered homestead replay, the direct Phase 3 transaction test and the full input replay. The latter's local log is `screenshots/islet/survival_tables_04/route.log`.

## Focused checks

- `survival_catalog` compares the migrated berry with its baseline, rejects invalid fixtures and confirms deep read-only catalog data and isolated reloads.
- `survival_transactions` covers shared meshes, reach and quota boundaries, death drops, competing recipes, ownership loss, storage, overflow, pod credit through mash, a bowl upgraded with 30 points, a five-point final meal and two independent copies of an added crop. The suite also ran with `--phase-three`.
- `homestead` isolates both descents, soaking across pause and form changes, independent purchases, mixing, two crop cycles and automatic feeding. It uses controlled starts and shortens waits. The input replay above checks the full route separately.

## Matched gameplay views

Local captures are under `screenshots/islet/`. The baseline is `survival_tables_base_01`, taken from the working tree before gameplay edits. Use `--fixed-fps 60 --path . --script res://tests/test_homestead.gd -- --capture --round=<fresh_label>` for comparison. The files are 3840 × 2160. Measurements use full-frame median Rec. 709 luma and the fraction above 0.98. The island's reef transect and landscape reference thresholds do not apply to these gameplay cameras.

| Frame | Baseline median | Final median | Baseline high clip | Final high clip |
|---|---:|---:|---:|---:|
| phase3_whole | 0.48224 | 0.48044 | 0.0000156 | 0.0000123 |
| phase3_grinding | 0.49816 | 0.49725 | 0.0000153 | 0.0000127 |
| phase3_pulp | 0.45801 | 0.45027 | 0.0000059 | 0.0000055 |
| phase3_garden | 0.41480 | 0.41508 | 0.0000979 | 0.0000993 |

1. `survival_tables_01` tested physical work and automatic processing. An initial headless trial reached only 68% of 2.5 berry work units at the end of the slope. Tuned the berry and grain thresholds to 1.35 and 1.75. The rolling and relative motion samples use the same cargo physics. The ramp label occluded intact cargo.
2. `survival_tables_02` adjusted internal projection and nearby labels. The ramp marker clears the body at the top. The orange mass and life core can be seen separately at rest.
3. `survival_tables_03` checked shared pickup geometry and harvested plant heads. The unfinished mushroom bed looked empty until maturity.
4. `survival_tables_04` shows emerging mushrooms in `phase3_garden.png` and the harvestable cluster in `phase3_ripe.png`. At tick 65, berry progress was 90.7% and grain progress 51.7%. The two measured displacements were 5.93 m and 5.97 m with drops of 0.79 m and 0.81 m. Each settled view contained one product plus the retained stone.

## Review fixes

- `./verify.ps1 -Spec define-survival-data-tables` passed strict validation, module ownership checks, both generated entries, 20 Python tests and all 50 Godot runs.
- `survival_catalog` accepts five simultaneous items and rejects six across consumed inputs, retained tools or facility costs. It rejects missing or unrelated primary IDs for multi-output harvests.
- `survival_transactions` checks successful and refused deposits, including a deposit beyond the den radius. It also covers direction changes after stopping, time-scaled turn limits, independent berries alongside a partially filled shared quota and reversed wild fungus output keys.
- With each batch tracking its own heading and turn credit capped at one revolution per second, the input-only replay still completed both mixes and all four paths. The juvenile reached 120 and five points remained.
- The rendered homestead replay passed both harvest cycles. Compared with `survival_tables_04`, the 3840 × 2160 views in `survival_tables_fixes_01` retained the wild and cultivated cap displays and labels. Median luma and high clipping matched at the recorded precision for crops (0.41561, 0.0000080), growing bed (0.41508, 0.0000993) and ripe bed (0.41535, 0.0001068).

## Acceptance

The replay uses planned inputs. Unaided discovery, player preference, balance approval and production art review remain open. No capture has been promoted.
