# Verification cost

Measured on 2026-12-28 with the local custom engine, one Windows machine,
hidden consoles. These numbers describe the headless functional suite only.
Performance checks, GPU checks and visual rounds are separate and not included.

## What was measured

| Run | Cases | Launches | Wall time | Result |
|---|---|---|---|---|
| Full headless suite | 202 (+3 `playground_folding` modes) | 102 | 3982 s (66.4 min) | `SUMMARY 178/205` |
| Candidate fast set | 65 (48 `default` + 17 `physics`) | 22 | 299 s (5.0 min) | `SUMMARY 62/65` |
| `-Quick` (static + Python) | 224 Python tests | 0 | 70.8 s | not a clean baseline here |
| One gameplay batch | 2 | 1 | 33 s | 2/2 |

Full-suite order is `groups(names, True)`, which groups by clock first and
keeps each route intact. The candidate fast set is every case whose
`batch_kind()` is `default` or `physics`.

## Where the time goes

Gameplay routes build their scene once per process and reuse it:

| Batch | Builds | First build | Later builds | Assertion time |
|---|---|---|---|---|
| 1 | 4 | 20.49 s | 4.44 s avg | 255.82 s |
| 2 | 6 | 19.20 s | 4.09 s avg | 115.85 s |
| 3 | 6 | 19.43 s | 4.18 s avg | 115.92 s |
| 4 | 7 | 20.73 s | 11.49 s avg | 228.39 s |
| 5 | 1 | 19.46 s | — | 87.61 s |

Assertions account for about 803 s of the full run. A cold scene build costs
about 20 s before a single assertion runs, which is why a gameplay case is
expensive even when its assertions take under a second.

The slowest single cases were `valley_editor` 180.02 s and `xpbd_player`
180.01 s, both hitting the 180 s timeout, then `capital_island` 174.76 s,
`valley_play` 148.51 s and `poi_regions` 128.72 s. Those five alone are about
812 s.

In the candidate fast set the slowest were `valley_geography` 32.95 s,
`pcg_vegetation` 27.23 s, `mainland` 22.14 s, `biome_lake` 19.12 s and
`phase_one_water` 16.54 s.

## The measurement was disturbed

The full run started at 15:32 and ended at 16:38. During that window the
working tree was edited by another process: 41 tracked files changed,
including `data/valley_wildlife.json`, `scripts/pcg/wildlife_plan.gd`,
`scripts/biomes/meadow/actor.gd` and `scripts/biomes/meadow/survey.gd`.

Consequences for reading the numbers:

- `world_audio` failed in the full run with a repeated
  `Invalid access to property or key 'sika_deer'` error, and passed when rerun
  alone. `sika_deer` is a pair entry added by the uncommitted
  `data/valley_wildlife.json` change, so that failure came from the concurrent
  edit, not from a defect in the case.
- `language` and `water_menu` failed both in the full run and when rerun
  alone, so those two are reproducible on their own.
- The 27 failures are therefore not a defect baseline. Treat the wall times as
  indicative and the pass/fail split as unreliable until a run on a quiet
  tree.

Failure classes in the full run: 20 assertion failures, 5 script or shader
errors, 2 timeouts.

## What a fast layer can and cannot cover

The candidate fast set reproduced its own three failures exactly
(`kingdom_stairs`, `presets`, `slime_forces`), so `default` and `physics`
cases behave the same when run as a subset.

It did not contain the other 24 full-run failures. Those sit in `standalone`
and `gameplay` cases. Case shape is therefore not a proxy for coverage: a case
that never enters the play entry can still fail, as `world_audio` and
`language` show.

## Open questions

- A full run on a quiet tree is needed before any of these numbers is used as
  a regression baseline.
- `valley_editor` and `xpbd_player` spend 180 s each on timeouts. Whether they
  are slow or stuck was not investigated.
- The `-Quick` figure is not usable here: 1 failure and 9 errors came from
  `dubious ownership` on a temporary Git directory inside the sandbox, and the
  Python suite accounted for 67.5 s of the 70.8 s.
