## 1. Obtain and eat chia gel

- [x] 1.1 Reuse `gel` for the edible material. Check the new label, edible hint, unchanged material uses, zero nutrition and `hydrate` recipe conservation.
- [x] 1.2 Validate a generated Primitive route to the seed, food, shallows and gap. Check resupply from both sides and a retry after spending the first gel on construction.
- [x] 1.3 Implement loose seed soaking with actual water contact and simulation time. Test natural and dropped seeds, early pickup, pause, simultaneous pickup and completion, and one output per instance.
- [x] 1.4 Add the visible eat target and single-item digestion transaction. Test mixed cargo, a full life bar, storage, space bag isolation, duplicate input and cancellation of a stale substrate batch.

## 2. Water retention and first assimilation

- [x] 2.1 Track water separately from living volume. Compare the same walk with untreated Primitive, carried gel and active digestion. Check refill, pause, expiry and unchanged split eligibility.
- [x] 2.2 Inspect existing water, core and cargo views in play. Show dripping, water pockets, redistribution and the first change with existing materials where practical. Keep the face, core and carried items legible.
- [x] 2.3 Add the core preview and confirmation in the inventory. Verify cost visibility, postponement, stale selection, insufficient water or food, blocked placement and double submission.
- [x] 2.4 Guard survival Water requests and preserve learning across switches, resize and respawn. Verify exact payment on first assimilation and later reconstruction. Check a clean new run and unchanged earlier courses.
- [x] 2.5 Verify partial compression in Primitive and full passage in Water with the same starting size, geometry and load. Bring a berry back and refill with an empty bag.
- [x] 2.6 Update affected form and inventory guides. Check selector hints, ordinary campfire control before learning, and Water rescue and processing afterward.

## 3. Verification

- [x] 3.1 Register focused `chia_gel` and `water_evolution` checks. Run `./verify.ps1 chia_gel water_evolution` and ensure failed assertions return a failing command status.
- [x] 3.2 Run `./verify.ps1 survival_catalog survival_transactions form_data form_inventory space_bag homestead foraging phase_three phase_three_loop`. Include the campfire and oil checks when integrating their change. Preserve existing behavioral thresholds.
- [x] 3.3 Replay the generated survival entry with ordinary inputs from fresh spawn to shallow soaking, eating, assimilation, round trip, empty-bag refill and paid reconstruction. Use no grants, teleportation or forced timers.

  `tools/probe_water_evolution.gd` at 60 Hz, headless. Lake to gap took 5.90 s with 90.27 water and 14.57 s of the 24 s meal left. First trial reserves 30 after the 20 water and one Sunberry payment. The route returned with a Sunberry, refilled empty, rebuilt on the clay side and returned home empty. The `--build-first` replay spent the first gel on nest lining, picked a dry seed, released it into the lake and collected the resulting gel. Its return took 6.37 s with 88.73 water and 13.08 s of digestion left. Both runs used mouse clicks for the core and selector. With 60 g cargo and 100 starting water, the 90-tick walk in `tests/test_water_evolution.gd` left 80.5 untreated, 80.5 carrying gel and 97.0 digesting gel.

  `tools/probe_survival.gd` uses the same first assimilation. The player stowed the grinding stone in the space bag during each climb and retrieved it at the top by dragging between inventory grids. All three descents produced the expected food. Two natural mushroom harvests and the final mash brought the companion to 1.2 volume with five points left in the pool.

- [x] 3.4 Record matched hidden-desktop views and timings for each walk, the moment of assimilation and the same gap before and after. Follow the project's visual rounds workflow.

  Forward+ at fixed 60 fps. `screenshots/islet/water_route_r2/` shows the bank, return, core choice and pulse. The choice showed 85.2 water and 12 s of digestion. `screenshots/islet/water_learning_r3/` showed the space slime obscuring the face. In `screenshots/islet/water_learning_r4/` the follower moved clear during all three 90-tick walks. Fewer drops and extra pockets were visible during digestion. The face turns out of view during a failed squeeze. The 420-tick gap views show the original opening with Primitive and Water.

  `screenshots/islet/water_learning_r5/` shows the final pressure response. In the walking views the follower is clear of the face, with fewer drops and visible pockets during digestion. At the gap, digesting Primitive stretches vertically at the entrance and the face rotates out of view. Water narrows inside the passage. This Water view follows a test respawn with zero stored water. The ordinary-input routes above cover paid crossings. After 900 ticks of forward input in the headless check, relative Z was −0.291 m untreated, −0.153 m carrying gel and −0.359 m digesting. All three withdrew within 240 ticks.

  In `screenshots/islet/water_learning_r5/phase3_assimilated.png`, the earlier placement warning was still visible after a successful retry. The matched `screenshots/islet/water_learning_r6/` views show the core quoting one carried Sunberry and 20 water at 99.1 stored, then the blue body at 79.0 water with the Water ready and Ctrl prompt. The berry in the space bag was excluded from the quote.

- [x] 3.5 Run full verification and strict validation of both the Water and campfire changes. Record remaining regressions separately from play observations.

  Both changes passed strict validation. The scene and module checks and 52 Python tests passed. Gameplay passed 62/64. The [campfire baseline checks](../add-campfire-oil-discovery/tasks.md) also recorded both failures on `45446be`. `guard_contact` failed `survives_three_whips` with 1 HP remaining and the club hit already resolved at tick 50. `slime_cargo` failed `cargo_inertia` with 1.857 m/s empty and 2.853 m/s loaded on the separate shore fixture. Thresholds unchanged.

  `water_combat` verified whip and marble rescue without volume loss, a pre-ignition rinse and no second ignition from the same meal. `water_menu` verified that changing solver precision rebuilds the current Water body without clearing storage.

## 4. Player acceptance

- [ ] 4.1 Observe whether a new player can discover shallow soaking, distinguish carrying from eating, and decide to use the core before splitting.
- [ ] 4.2 Check whether the player returns to the gap, retries a missed opportunity and explains why a second refill requires no seed.
- [ ] 4.3 Review the proposed organic payment, retained water cost, walking time and return access with the player before acceptance and archive.
