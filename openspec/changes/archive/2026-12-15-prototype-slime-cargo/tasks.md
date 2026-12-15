## 1. Build the P0 prototype

- [x] 1.1 Add the three reusable rigid-body balls to the generated shoreline play area. Verify availability and repeated access with `python tests/run.py`.
- [x] 1.2 Implement deliberate swallow, single-ball carrying and directional spit. Cover a second ball in reach, carry during a jump, release on land and underwater, and re-swallow. Verify with `python tests/run.py`.
- [x] 1.3 Compare short-input speed and still-water depth with empty, wood-loaded and stone-loaded bodies. Check recovery after release and preserve the existing empty-body movement and water checks. Verify with `python tests/run.py`.
- [x] 1.4 Provide a repeatable empty/elastic drop and record the first rebound height in each condition. Verify with `python tests/run.py`. The observed difference is input to the playtest.

## 2. Review the experiment

- [x] 2.1 Verify the interaction with `python tests/run.py slime_cargo`. Review the matched empty/loaded and loaded/released frames from the playable scene with Forward+.
- [ ] 2.2 After the full gameplay check (`python tests/run.py`), run the free-play trial in the proposal. Record spontaneous repeats, confusion and the reason to deepen, revise or shelve the mechanic. Only player observation can answer the playtest questions.

## Prototype evidence

The start-speed comparison uses a level, frictionless test surface to isolate inertia. The other readings come from the Windows Forward+ gameplay run. Water readings are relative to the mean waterline at the scripted sample times.

| Check | Observation | Verdict |
|---|---|---|
| Stone slows the same brief input on level ground | 1.990 m/s empty, 0.886 m/s loaded | Stone slows the start |
| Stone can be carried through a jump | Peak 0.449 m above the takeoff center | Jump remains available |
| Wood rides above stone and releasing stone restores flotation | Body center at −0.077 m with wood, −0.546 m with stone, −0.142 m after releasing stone | Expected ordering and recovery |
| Same dry drop with an empty body and elastic cargo | First rebound of 0.377 m empty and 0.417 m with elastic cargo | A 4 cm difference to evaluate in free play |
| The follow camera shows cargo on shore and when submerged | Four 3840×2160 frames show the stone inside the gel and separated after release | Both states are visible in the captured views |

To repeat the captures, run Godot with `--path . --script res://tests/test_slime_cargo.gd -- <existing-output-folder>`. The capture pairs are `shore_empty.png` and `shore_loaded.png`, then `water_loaded.png` and `water_released.png`.

## 2026-12-15

Historical record only. Open tasks are retired without acceptance or changes to adopted specifications.
