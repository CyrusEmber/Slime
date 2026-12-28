# Running Slime on Windows

Install the local commit guard once per clone with `python -B tools/install_resource_guard.py`. Repeat after changing the checker or Python installation. The hook checks the Git index, including forced additions and partial commits, and leaves LFS hooks intact. Use `./tools/verify-index.ps1` before committing shared changes for a clean staged checkout with Quick tests. It uses the local engine toolchain and Blender. GitHub runs the resource check on pushes and pull requests. Required status checks are configured separately on the server.

Keep checks in the background and hide console windows. Ask before opening a visible window unless explicitly requested. Use approved desktop execution for Godot in Codex. Sandboxed Mono can report missing assemblies.
Use the console executable with `--headless --path <repo>` for logic tests. For GPU checks use [capture.py or round.py](../playbook.md#visual-rounds).

Double-click `run-slime.bat` to open the custom editor. See [scene entries](../modules/scenes.md#entries-and-presets) for F5, F6 and F7.

| Goal | Command |
|---|---|
| Focused gameplay check | `./verify.ps1 bounce movement` |
| Gameplay integration or full verification | `./verify.ps1` |
| Static checks and Python tests | `./verify.ps1 -Quick` |
| Regenerate both scenes | `python tools/generate_entries.py` |
| Visual comparison | `python tools/round.py <label> <baseline> [shots…]` |

The full headless suite takes about 66 minutes on the measured machine. See
[verification cost](verification-cost.md) for the measured times, the
conditions they were taken under and what a faster subset does not cover.

For live Godot inspection, use Godot MCP when connected. If needed, run `./tools/start-slime-mcp.ps1` before opening the chat.

The commit guard selects performance checks from staged changes and reuses matching local passes. Merges into main or master and version-tag pushes run all eight checks before proceeding. The pre-push wrapper forwards refs to Git LFS. See [per-machine baselines](../performance/performance-budget.md#提交检查与单向收紧) for setup and release checks.

## Headless test batches

On Windows, named checks run in request order. Adjacent compatible checks share
one Godot process in groups of up to 12. Full verification groups by clock first.
To reproduce a failure in a fresh process, pass just that name to `./verify.ps1`.
The summary counts launches and lists the slowest checks. Standalone timings
include startup. Batched timings include fixture loading and teardown.

Keep ordinary SceneTree tests isolated when they depend on global state, custom
arguments, saves or real-time audio. For a reusable fixture, extend
`res://tests/batch_case.gd` directly and end with `_case_done(code)`. Return
false from the physics callback so the shared main loop stays alive. The runner
removes fixture nodes and releases input between cases. Autoloads, static
variables and resource caches survive, so verify standalone and grouped results.
Only add physics checks to `PHYSICS_CASES` in `tests/run.py` after verifying
that they can run at fixed 60 FPS without wall-clock waits.
Use `FIXED_STANDALONE` for scenes that also advance by physics ticks but need
their own process. This keeps the 60 Hz simulation step and removes real-time
pacing. Keep audio and other wall-clock checks on the default clock.

### Gameplay integration

Run `./verify.ps1 world_surface_play background_simulation wildlife ground_motion meadow_animals`
to check the shared startup. Expect five results, one process and three scene
builds. The first three checks share the den at physics frame five. Repeating a
probe, failing it or advancing the simulation ends that shared scene. The other
two checks each get fresh players, inventories, AI and physics bodies.

Run `./verify.ps1 action_motion outpost guard_contact mill_foraging mill_neighbors mill_croft`
for six results in one scene. The full suite keeps this order. The hunt can also lead
directly into guard contact. Each handoff requires a passing case and an
adjacent supported destination. Reversing the order or failing a check starts
the next case in a fresh scene.

The meadow continues running while the player visits the outpost, village
watch and mill. The timed chase starts at the guards' original patrol stops.
After combat the next spawn uses the starting volume. The village check
releases the whip and clears the alarm before the mill checks for an empty
bag and unused equipment. The silo crossing and harvest still use movement
and interaction inputs.

After harvest the neighbor check unloads the amber, restores the starting
volume and returns the player to the checkpoint. The householder starts
a fresh garden visit. After the night attack the croft check waits up to
900 ticks for the alarm to expire and the householder to fall asleep again.
Only then does the original 300-tick morning lock check begin. The croft
check ends the route because it changes the garden, supplies and alarms.

Run `./verify.ps1 settlement_life valley_crafts homestead` for three results
in one scene. This route starts with a fresh world so the resident check can
record generated beds before the first physics tick. It restores the survival
body preset and releases the clock override before the workshop visits.
After collecting all five workshop products, the homestead check unloads
each one and spawns at the den with an empty bag. The production and feeding
checks change the garden and colony, so this route ends at the den.

The next full-suite batch runs these four routes in one process. Each row
starts a fresh scene. Pass the names from one row to `./verify.ps1` to run
that route alone, or all four rows in order for 12 results and four builds.

| Checks in order | Handoff |
|---|---|
| `space_slime bridge_camera tunnel_camera tunnel_side primitive_guard` | Restore the survival volume after respawn and the water body dimensions after the wall test. |
| `fire_damage fire_form oil_digestion` | Remove the heat target, reset burning, then unload the fire form's berry before testing oil growth. |
| `water_evolution water_combat` | Withdraw the stored gel and restore starting volume before combat. |
| `ground_motion chia_gel` | Test animal motion in an empty world first. Return to the den while the fallen seed is still soaking. |

The following routes also share the default play world. A batch stops before
a route if its remaining slots would split the route. Named runs preserve
the requested order. Passing a single name still runs that case in isolation.

| Checks in order | Handoff |
|---|---|
| `meadow_animals nursery_ride nursery_wake nursery_mat` | Replace the children and nursery between birth scenarios. The mat is placed last. |
| `wildlife_encounters space_bag` | Open the inventory with the companion present. Restore the window size after dragging items. |
| `phase_three_loop slime_interactions` | Return to the den in primitive form after delivering the berry. |
| `pounce nursery` | Resume the patrol and camera input. Play at 20°C before checking the children's cold response at −8°C. |
| `form_station home_berry_care` | Use the world created by the form restoration check. |
| `survival_transactions vegetation_contact foraging` | Keep live plant and rock LOD updates. Foraging uses the world created by the vegetation restart. |
| `meadow_hunt build_menu` | Keep both hunts. Clear the worker and both berry pickups before using the bowl. |
| `valley_play companion_outing` | Keep individual collision nodes. Reload for the companion snapshot check. |
| `driftwood mainland_dragon phase_three` | Drop the log, check flight and return to the den for the family tutorial. |
| `valley_travel campfire_dinner region_jobs` | Load the kingdom valley plan for the uninterrupted walk from the sign. Visit the campfire and check regional production in that valley. |

The form station, vegetation restart, second hunt and companion restoration
each require another world within a case. Setup and simulation totals include
these worlds. The vegetation restart goes through the normal game scene switch.

Only the default play entry in a gameplay batch reuses terrain samples and
vegetation placements. Terrain channels, road and site inputs must match, and
each cell checks its own exclusion masks. Cache lifetime ends with the process.
When another scene is needed the runner creates a private directory under
`temp/` and removes it on exit or timeout. It holds the existing relief,
capital, planting, draw and collision caches. Island geometry, pristine bed
pixels and village recipes live only in memory. The survey count tracks copied
mainland sites, graded fields and routes for matching drafts and terrain.
Forest and beach hits copy mesh templates into a fresh material library
when the recipes and grass mode match. Hinterland hits reuse the mesh for
identical height samples. Hinterland and valley tiles reuse height map shapes
after checking their dimensions and samples. Prepared tiles retain occlusion
geometry for the same water level. The actors
count tracks reuse of the frozen survival catalog. The same batch keeps unscaled
form templates and an offline pilgrim fit when available. Each scene gets new materials,
physics bodies, workers, joints and mutable state. The gameplay summary reports
construction time, reused cells and cache hits. It also counts physics ticks
and wall time from scene readiness through the last assertion, including
waits and probe work, with teardown reported separately. Same-frame probes
share one interval. Headless gameplay batches use the pilgrim's low detail
mode for decorative effects, which also disables the debug sword preview.
They skip camera-based mesh swaps for island props and garden harvests.
Plant interactions, crop growth and animal poses continue at their usual cadence.
Single-case runs and the dedicated sunset test retain full detail.
The island count includes its
triangle partitions. The solids and batches counts refer to the capital.
The houses and instances counts measure village meshes and vegetation buffers
restored during construction. A changed exclusion mask invalidates the shared
rock clearance and affected placement data. Batch tests register static tree,
rock, shrub, ring district, capital, courtyard, outpost, church and valley site
shapes directly on fresh physics bodies. Triangles are compared in body space
before reusing each double-sided collision shape. Run a single case for
checks that inspect individual collision nodes.
The headless fixture prepares capital signs, vegetation and settlement props
on the main thread. These paths can allocate mesh RIDs even before a node
is mounted. Parallel mesh allocation in Godot's dummy renderer can corrupt
RID initialization, so the runner fails on these errors even with exit code zero.
Later builds reuse the survey and prepare sites with a fresh furniture pool.
The bed uses independent row strips at the original sampling resolution. The
runner reports first and subsequent scene setup separately. The rings count
tracks reuse of seed-matched five-ring geometry, convex hulls and district
indices. The housing count covers settlements that
finished loading validated bed routes from the batch directory. Authored
routes and unfinished queries do not contribute. Workers, seating checks and
guard placement are recreated per scene.
Run `./verify.ps1 ground_motion world_surface_play background_simulation wildlife meadow_animals`
to exercise the surface checks after a warm rebuild.
Keep generation, save/load, real-time audio and language changes outside this
group. Run one name to compare with a fresh, uncached scene.
