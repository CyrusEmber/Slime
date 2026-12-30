## 1. Reproduce and guard shared changes

- [x] 1.1 Reproduce cross-world delivery, foreign heat and failed output creation in headless tests.
- [x] 1.2 Validate wood custody and storage consumption, including stale, duplicate and interrupted requests.
- [x] 1.3 Scope heat dispatch to the current world and retain source order.
- [x] 1.4 Keep local and transferred orders recoverable when creation fails. Test both order clocks.

## 2. Simplify gameplay code

- [x] 2.1 Extract input handling without moving the pickup step. Share wild berry checks and preserve observer decisions.
- [x] 2.2 Pass the floating pickup boundary from script, rebuild and test player and camera edges.

## 3. Keep the rules executable

- [x] 3.1 Add static guard tests to Quick and update the AI guide and affected module contracts.
- [x] 3.2 Run focused Godot integration, Quick, documentation checks and strict spec validation. Record remaining issues.

## Verification

Before the fixes, `heat_snapshot` observed another world's source, `slime_claims` allowed foreign delivery and `region_jobs` failed the local retry and detached settlement checks. The missing recipes use a private copy of the read-only item definitions.

- Rebuilt the project engine with `./engine/build.ps1 -Jobs 4`.
- Passed 19/19 with `./verify.ps1 food_index biome_meadow biome_forest biome_wetland foraging companion_outing home_berry_care slime_claims survival_transactions colony_control build_menu campfire_dinner region_jobs heat_snapshot fire_damage slime_interactions floater_batch floater_sleep survival_journal`.
- Passed 2/2 with `SLIME_ECS_ORDERS=1` and `./verify.ps1 region_jobs native_ecs`. Kept the default unchanged.
- Passed `./verify.ps1 -Quick` with 231 Python tests including four skips, both scene checks current and no documentation drift. Strict OpenSpec validation passed.

The static checks cover recognizable source forms. Dynamic calls still require behavioral tests. Full-suite verification and player acceptance are separate from these targeted checks.
