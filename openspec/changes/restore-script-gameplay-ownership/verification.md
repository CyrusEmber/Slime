# Script gameplay ownership verification

Working tree based on `ed11cf2`. This includes untracked ECS work already in progress. Windows editor SHA-256 `2170526EC00A36475082F543F5032068A66E2AA9A11CBC975A113525E2450041` after the final build.

## Behavior

Run `./engine/build.ps1` before using the updated scripts. The following 16 distinct cases passed across serial focused runs. These were incremental reruns, not one full suite or player acceptance.

| Boundary | Cases |
| --- | --- |
| Region, pause and peer order | native_ecs, lake_fields, biome_lake, meadow_motion, activity_runtime |
| Current eligible candidates | food_index, floater_batch, slime_claims, biome_entry, biome_wetland |
| Custody, observers and save/load | survival_transactions, survival_journal, home_berry_care, campfire_dinner |
| Movement and stale input | colony_control, colony_crowd |

Initial failures exposed a test import indentation error and outdated fixture counts. After the two dormant sensor components were removed, the capacity test now fills 40 grouped or 29 scalar spare slots before asserting overflow at the unchanged limit of 63. The final school rerun passed all three store and lake cases, including late bad rows, permission denial and stale ownership. Read and commit validation are both counted. In a full active 30-member region the read selects 30 rows and the two preflights check 60 handles.

The sandbox prevented temporary hard links and Git hook execution. The desktop rerun of `./verify.ps1 -Quick` completed successfully with 228 Python cases, four skipped, with zero localization errors, both scenes current and no documentation drift. The original 4.0 full-suite gate remains independent. No new 4K run.

## Complete lake callback

Use the [existing replay](../evolve-slime-ecs-v4/evidence/lake-callback.gd.txt) under `tools/with-temp.ps1` with just the obsolete `or not lake.sensor_species.is_empty()` guard removed. Keep the probes and swan motion off, local food on. Run headless at fixed 60 Hz with seed 2485. Run `--check` separately for 240 steps, then default order and `--reverse` in fresh processes. Check actions, positions, phase, events, rig transforms, advancing clocks and cleanup.

A and B keep the same registered rows and views. A uses actor-local script simulation. B uses the same script decisions between the two checked store calls. Both include preparation and pose submission. Each launch measures 16 counterbalanced groups after one warm group. Average the two 120-call blocks per arm per group, then take the median of the paired differences. P95 uses 720 further individual callbacks per instance. Exclude the intermediate run overlapping Python checks.

The final isolated run passed the 240-step check. Six fish, eleven actors. All values below are microseconds per complete callback.

| Order | A median | B median | Paired B minus A | B slower | A P95 by instance | B P95 by instance |
| --- | ---: | ---: | ---: | ---: | --- | --- |
| Forward | 132.82 | 154.10 | +21.73 | 16/16 | 185, 169 | 194, 200 |
| Reverse | 134.24 | 155.23 | +21.08 | 16/16 | 174, 163 | 188, 195 |

An earlier implementation allocated a private actor and copied a second pose array each tick. Its separate runs gave +26.91 and +27.11 microseconds. The final implementation reuses the actor and delivers directly from committed rows. The runs used different builds and are not a controlled attribution of the difference to that edit.

This comparison isolates the cost of using stored state with today's script behavior. It does not compare the previous fused engine binary, establish frame performance, or cover changed GPU work. The local reference skips checked state writeback, so switching to it would forfeit ECS state continuity and the associated stale-owner checks.
