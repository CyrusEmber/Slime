# Ember v1 verification · 2026-12-24

## Current result

The runtime has one eclipsed sun. Its 11.8° disc and two dark-gold arcs follow the moving directional light. White-gold filaments pass behind moving clouds. At 18:00 the sun is 21° above the western horizon. The mainland opening aligns west with the cave exit. Night has stars and local lights without a moon.

| Check | Evidence |
| --- | --- |
| Geometry | 3,646 triangles in the reduced ring and 2,400 in the sphere. The two arcs retain their open southwest quarter. |
| Heraldry | The gables and banners use the shared standard A mesh. Its double flame belongs to the human crest. |
| Mainland opening | [Cave exit, return and Water revisit](#opening-checks) passed. A separate visibility fixture checks that rebuilding landmarks cannot replay the response. |
| Royal depths | **Passed** the [return with clay](#royal-depths-return), then fired the clay and collected the shell. See the [slope, abbey and cellar checks](#slope-abbey-and-cellar). |
| Lighting | Forward+ `island_lighting` passed on an RTX 5070 at fixed 60 fps, including reflections, moving shadows, moonless nights and zero night scattering. The [earlier paired captures](#reduced-eclipse-and-atmospheric-light) remain local under `screenshots/review`. |
| Repository checks | Strict OpenSpec validation and static checks passed. The [Quick rerun](#checks) failed in Python tests. |
| Pending | [Fourth-ring playtest and expansion agreement](#decision-still-open) and [first-choice playtest](../../../docs/design/world/opening.md#大陆生成与验收). |

The dated sections preserve earlier experiments and their test results. The loose fragments, second light at night and earlier solar elevations were superseded.

## Survey and integration

The [mainland planner](../add-mainland-pcg/design.md) passes the complete descriptor, including its detail seed, to the [v1 provider](../../../scripts/pcg/ember/ember_landmarks.gd). The raised origin is the raw center plus 4.25 m. The survey sphere has a 7.5 m radius and an offset of (0, 36, −12) m from that origin.

| Building | Local +Z door distance | XZ half extents |
| --- | --- | --- |
| Chapel | 5 m | 4 × 5 m |
| Cathedral | 9 m | 9 × 9 m |

The full-size city owns the base abbey. The layer adds the crossing tower, both external churches and the eclipsed sun. In play, the layer registers generated roof boxes in settlement cover before weather setup. Preview omits physics and collects the layer's world-space roof boxes in `valley_region.weather_cover`.

The descriptor's corona center and radius are survey proxies. At runtime the [render rig](../../../docs/modules/render-rig.md#3-invariants) positions the sphere relative to the camera. The provider animates the current body's cargo color for 1.2 s and restores it on exit.

## Opening checks

At 1× the clock advances from 17:40 to 18:00 in 20 seconds. [Opening.observe](../../../scripts/pcg/mainland/opening.gd) waits for the active camera to leave the cave exclusion area. The sun's center, 16 points on its apparent rim, the player core and at least one tower target must all pass the frustum and layer 1 ray checks. The first frame that meets these conditions triggers the response. Check cloud contrast and the gap between towers and ring in the rendered view.

All three opening checks passed in the `d951d71` workspace. [mainland_view](../../../tests/test_mainland_view.gd) uses a test double to count calls. Facing away, an obstruction, a hidden core or a cropped disc delays the response. Turning in place triggers it once. Rebuilding the landmarks keeps the count at one.

[mainland_play](../../../tests/test_mainland_play.gd) used the real landmarks at fixed 60 fps. The clock was sampled 24 physics ticks after reaching the lip. The minimum camera-to-body distance covers the outward and return walks and must exceed 1 m.

| Arguments | Response at the exit | Lip sample | Minimum distance |
| --- | --- | --- | --- |
| `--real` | The follow view shows the evening sun over the capital and triggers the response. | 17:59:45 | 4.025 m |
| `--real --shoal --backwards` | On terrain seed 76 the response waits until the camera turns back toward the capital. | 18:00:38 | 1.997 m |

On both routes Primitive returned to the nest, walked the loop and could not cross the fissure. After gathering resources and learning Water the player crossed it both ways. Headless `kingdom_ember`, `kingdom_ember_crest` and `island_lighting` also passed.

For a hidden Forward+ comparison, run `tools/capture.py` at 1920 × 1080 with `--fixed-fps 60 --script res://tests/test_mainland_play.gd --` and one mode below. Use a separate [scratch folder](../../../tools/with-temp.ps1) for each run. Each mode exits after capture, before the return and Water checks.

| Mode | Frames to inspect |
| --- | --- |
| `--real --lip $scratch` | 48 frames with the normal clock at the cave lip. Check the gap above the towers and the complete disc. |
| `--real --daylight --lip $scratch` | 48 frames from clear noon to 18:00. Compare the noon sky, exposure and moving shadows. |
| `--real --nightfall --lip $scratch` | 48 frames from 18:00 to midnight plus `sky.png` at the former moon bearing. Check the local lights and absence of lunar glow. |

## Royal depths return

[test_kingdom_depths.gd](../../../tests/test_kingdom_depths.gd) passed with the same body throughout. The test checks that collecting clay adds its mass to the body and that the same item IDs and loaded mass reach the street. At fixed 60 fps the loaded return reached XZ (−0.001, 3.805) on tick 795 of 820, within the original 0.16 m tolerance of (0, 3.93). The player continued to the smithy, fired the clay and collected one shell.

On `d951d71` the return timed out twice at Z 2.854 m despite a forward velocity of 2.50 m/s on the last tick. Loading the original city scripts reproduced the same failure. The [controller](../../../scripts/xpbd_controller.gd) now reduces belly compression when running uphill on tagged ramps, shortening the airborne part of the stroke. The route, cargo mass, friction limits and tick budgets are unchanged.

自定义对比 `20261224-232409-kingdom-clay-ascent` shows ticks 200–319 (zero-based) of the loaded run. Both takes used seed 2485, the same route and a close camera tracking the ascent. The first take loaded the pre-fix controller from `d951d71` in scratch. At tick 290 the old and new local Z positions were −11.293 m and −10.881 m. The board found both 3840 × 2160 H.264 clips at 60 fps. Checked the matching stills and verified decoder seeks at frames 0, 60 and 119. The clips cover the ramp only. The headless test verifies delivery and firing.

The first pass also cleared `kingdom`, `kingdom_stairs`, `phase_one_water`, `movement`, `phase_two_inventory` and `valley_travel`. The following three failures reproduced with both versions of the controller.

## Slope, abbey and cellar

Rebuild the [native player](../../../engine/README.md) with `./engine/build.ps1` before running `./verify.ps1 slime_forces abbey depths_encounters kingdom_depths`. The checks keep the existing timing, position tolerances and input routes.

| Check | Before | After |
| --- | --- | --- |
| [30° slope](../../../tests/test_slime_forces.gd) | Peak rollback 164 mm and drift 4.054 m. | Peak rollback 26.0 mm, steady rollback 1.54 mm and drift 6.47 mm over 300 ticks after settling. Limits are 30, 10 and 10 mm respectively. The frictionless control still slides and intentional descent works. |
| [Abbey](../../../tests/test_abbey.gd) | The walk stopped at Z −4.173 m on the way to −6.65 m. | The generator reserves the west ramp beside the bread stall and cuts the palace paving at the crest. The 1 m wide, 0.9 m high clearance check passed. The west ramp took 576 of 900 ticks and the return up the crypt passage took 985 of 1,100. |
| [Cellar](../../../tests/test_depths_encounters.gd) | Fire rebounded out of contact before the web could burn in time for passage. | Drag perpendicular to the web keeps the body in contact. First burn and clearance occurred at ticks 81 and 111 (zero-based, 60 Hz). The body center crossed the web within 165 ticks. |

The loaded route also passed with the updated solver. For gel, applying the standing compression response only at rest prevents a walking stroke from feeding its own strain back into the next step. Water keeps its spreading response while walking. The canal turn took 143 of 160 ticks. The loaded ascent reached XZ (0.004, 3.799) in 661 of 820 ticks, with the same item IDs, body and loaded mass. The shell collection check passed.

自定义对比 `20261225-001800-slope-abbey-web` shows one second each of release on the 30° fixture, the approach beside the bread stall and Fire at the cellar web. Both versions use seed 2485, matched cameras and 60 fps. The baseline uses the original engine, the original ramp capture and temporary copies of the pre-fix slope and web logic for the reframed or retried shots. The repaired body holds on the slope, climbs past the stall and clears the web earlier. The web disappears in both takes. The crossing assertion checks the body position. Rendered and headless contact times differ. The board found both 3840 × 2160 H.264 videos. All 180 frames decoded in each video and seeks matched each segment's first, middle and last sampled frames.

## Checks

In the `d951d71` workspace, strict validation, 965 localization messages, resource checks, module ownership and both generated scenes passed. Quick reported 26 failures, 2 errors and 4 skips across 143 Python tests. The reports point to `test_model_evidence.py:168`, `test_model_review.py:47,85,120,185,204` and `test_localization.py:111`. All 13 localization tests passed on an isolated rerun. The model evidence and review failures remain open.

Run the focused checks from the project root using the [Windows guide](../../../docs/ai/windows.md). Quick includes static checks and Python tests. Run each Godot command separately and treat a nonzero exit, script or shader error, or false assertion as a failure.

```powershell
./verify.ps1 -Quick -Spec add-kingdom-ember-pcg
$g = & ./tools/godot-path.ps1 -Console
& $g --headless --path . --script res://tests/test_mainland_view.gd
& $g --headless --path . --fixed-fps 60 --script res://tests/test_mainland_play.gd -- --real
& $g --headless --path . --fixed-fps 60 --script res://tests/test_mainland_play.gd -- --real --shoal --backwards
& $g --headless --path . --script res://tests/test_kingdom_ember.gd
& $g --headless --path . --script res://tests/test_kingdom_ember_crest.gd
& $g --headless --path . --script res://tests/test_island_lighting.gd
& $g --headless --path . --script res://tests/test_kingdom_ember_capture.gd
& $g --headless --path . --fixed-fps 60 --script res://tests/test_kingdom_ember_block.gd -- --all
& $g --headless --path . --script res://tests/test_mainland_editor.gd -- --real
& $g --headless --path . --script res://tests/test_kingdom.gd
& $g --headless --path . --script res://tests/test_kingdom_stairs.gd
& $g --headless --path . --script res://tests/test_kingdom_depths.gd
```

### Original integration run

- The descriptor, sampled finials, rotated extents, shuffled rebuild, deletion, refusal and response checks passed. Bad version, duplicate ID, unsupported kind, mirrored frame and missing seed intentionally emit warnings. Starting Primitive crossed both doorways. Two 6 s cycles give 16 abbey, 16 cathedral and 6 chapel departures from their independent schedules.
- Real provider checks passed for the F7 editor and the opening walk with seed 2485, including return and Water revisit. Recorded cave origin (−88, 1.407, 126) m and minimum follow distance 4.041 m. B retains responsibility for integrated visual review across terrain seeds.
- Kingdom and kingdom_stairs passed including tour, gate and bridge. The [royal depths return](#royal-depths-return) failed.
- The original full `./verify.ps1` stopped at doc_drift for unregistered mainland and slime_forms scripts. Focused checks ran independently. On `ab54d6a`, `./verify.ps1 -Quick -Spec add-kingdom-ember-pcg` passed with 119 Python tests passing and 17 skipped.

## Matched GPU evidence

Godot Forward+ on RTX 3060 Ti. Review folders under screenshots/review are local evidence. The board's 自定义对比 discovery returned both versions for each entry. Checked matching PNG keys and decoded both four-second 1920 × 1080 H.264 clips at 24 fps at frames 0, 47 and 95. No browser UI playback test.

- 20261224-154841-kingdom-ember uses city 173 and sites 72, 73. Matched opening, side, opposite night, chapel, cathedral and close backlight. The orbit changes the skyline overlap. The opaque shell stays closed as the view turns. Far sparks have lower contrast against the bright sky. These are controlled fixture lights and cameras.
- Additional probe3 stills use the primitive body and the gameplay jelly shader. Core and mean shell luminance in the same frames were (0.917, 0.319) at rest, (0.989, 0.375) at onset, (1.000, 0.442) at peak and (0.920, 0.328) on return. A black depth occluder covered a projected spark. The same pixel was bright when clear. Earlier exploratory probe folders used the wrong fixture shader or incomplete water settings and are excluded.
- 20261224-160418-ember-block uses parcel 2485. Compared the bare parcel and generated block from the front, side and rear. The roof layout and court read from above. Rear elevations are simple and the side crop clips the parcel edges. This is a traversal prototype.

Use tools/with-temp.ps1 for the frame directory and tools/capture.py on the hidden desktop. With GODOT set to the project console, run the following inside the scratch block with the desired fixture, version and output folder. v1 is the historical workspace capture. Use a fresh comparison for further changes.

```powershell
python tools/capture.py --resolution 1920x1080 --windowed --fixed-fps 24 --script $fixture -- $version $scratch $out
& $ffmpeg -framerate 24 -i "$scratch/%03d.png" -pix_fmt yuv420p -c:v libx264 -crf 16 -movflags +faststart "$out/motion.mp4"
```

Use res://tests/test_kingdom_ember_capture.gd for the city, version probe for the additional stills only, and res://tests/test_kingdom_ember_block.gd for the parcel. Copy frames 000, 047 and 095 as opening, side and opposite PNGs.

## Fourth ring trial

At 60 Hz, Primitive charged in place then moved forward from release. Require grounded support with absolute vertical speed below 0.1 m/s, then continued progress of more than 0.10 m and ground contact on the destination. Allow up to 60 ticks to observe settled contact and 12 ticks after the 36-tick drive to sample support. These single trials measure sensitivity.

| Charge ticks | Approach m | Rise m | Result |
| --- | --- | --- | --- |
| 3, 21, 40 | 0.6 | flat | All continued. Belly peaks 0.176, 0.425, 0.680 m |
| 21 | 0.5 | 0.20–0.35 by 0.05 | Only 0.20 continued |
| 21 | 0.6 | same | 0.20 and 0.30 continued |
| 21 | 0.7 | same | All failed |
| 40 | 0.5, 0.6, 0.7 | 0.25 | All failed |

At 21 ticks, approach 0.6 m and rise 0.2 m, the 0.4 m gap failed at 1.1 and 4 m landing depths. The 0.8 m gap failed at volume ratios 0.8 and 1.2 and at ratio 1 with 0.35 kg cargo. The 0.25 and 0.30 m outcomes differ from the preliminary trials. No mandatory jumps.

The 36 × 30 m fixture reserves a 10 × 8 m court and four 3 m streets before generating eight homes. Seed 2485 reproduced the same geometry and tints. Forced east obstruction rejected the block with seed and endpoints. Outbound and 0.35 kg loaded return ticks were east 631/820, west 625/793, north 538/672 and south 526/659. The 4.35 m trailing camera ray remained clear on the main streets. This measures a sightline only. The full orbit controller needs playtesting.

Primitive traversed the court perimeter, climbed to the shed roof and balcony, descended the other stairs, returned from the cellar and visited the porch. On the first miss at 1.35 m spacing the center was still 1.18 m high after 80 ticks. With 1.55 m spacing and 150 ticks it settled in the yard and walked out. Both factors changed. Water crossed the optional 0.40 m drain in both directions. No inventory pickups or player rules were added.

## Decision still open

Keep the prototype in tests. Obtain playtest feedback on return legibility, missed-jump recovery and the sightline at the cellar. Dimensions remain provisional. Before any v2 work, review the 250 m nave-and-apse length and 250 m main spire with B. Order the descending rings as clergy, lower royal precinct, commerce, commoners and industry. Reconcile the new bounds, gates, bridge gradients, depths, terrain, skyline and corona sightlines in both task lists. No v2 reservation or agreement is implied by this record.


## Second visual review · 2026-12-24

Feedback on the first pass was that the result was too sparse. The public v1 contract, movement settings and lot sizes are unchanged. The residential block is still an isolated fixture. There is no agreement on terrace dimensions or player acceptance yet.

The following comparisons are available in the board under 自定义对比. Each second round reuses the preceding result as its exact baseline. Use the capture commands above with iteration1 or iteration2 as the mode argument to include the generated content in both versions. The block orbit now includes the whole parcel and uses white ambient fill in both versions. All four pairs were found through the board gallery and matched at 1920 × 1080, 24 fps, 4 seconds. Both streams decoded at the three recorded seek points for each pair.

| Board entry | Controlled changes | Observation |
| --- | --- | --- |
| 20261224-161626-ember-neighbourhood | House construction and yard activities | Fronts, backs and gables now have timber framing, chimneys, differentiated upper floors and window boxes. Laundry obscured the stairs from the balcony camera. |
| 20261224-162300-ember-courtyard | Overhead clearance and upper paths | Laundry moved to the washing yard. The north loft, roofed landing and handrails identify the two routes. The central approach remains clear. |
| 20261224-161627-ember-sanctuaries | Church architecture and ember shading | The village porch has a warm roof and fenced garden. The cathedral has lateral wings, pinnacles, buttresses, bronze tracery and crested banners. The first apse intruded into the nave. |
| 20261224-162301-ember-crown | Portal and apse clearance, royal roof silhouette | The rear rose is visible through the portal again. The east court carries a three-tower cluster and gilded ribs outline the keep. The oblique apse camera is partly blocked by existing ramparts. Use the portal view and aisle regression for interior clearance. |

The final GPU probe measured core/shell luminance of (0.917, 0.323) before, (0.989, 0.380) at onset, (1.000, 0.448) at peak and (0.920, 0.331) after. The depth occluder test passed. Sparks have short directional tails and remain subtle in the distant daylight view.

The independent landmark test now checks all new capital vertices against the city footprint and corona clearance. Both external churches passed the rotated envelope check for the original seeds plus 76, 2485 and 2026. Both Primitive door crossings passed. The 12 s schedule is unchanged at 16/16/6.

The block test with --fixed-fps 60 and -- --routes checked seeds 76, 173 and 2026 for varied geometry and clear streets. Seed 2485 includes the forced obstruction and controller walk. A high brace and low wall shared a collision bin in the first audit. Testing each triangle bounds separately preserves the same clearance thresholds without treating the space below the loft as a wall. The forced obstruction still rejected the east route. The four main return timings and 4.35 m camera ray were unchanged. The Water drain took 284 and 350 ticks in the final geometry.

Final headless reruns of test_kingdom.gd and test_mainland_play.gd -- --real at fixed 60 fps passed. Earlier runs encountered a missing valley_craft preload and a missing Language autoload while the workspace was changing. Both dependencies were present on retry. The real walk recorded 4.041 m minimum camera clearance, harvest and Water revisit. Full-suite doc_drift and the previously reproduced depths issue remain outside this visual pass.

## Standard A correction · 2026-12-24

The previous triangular flames and solid spikes deviated from the approved standard. The church gables and both cathedral banners now share data/ember/standard_crest.tres traced from the left 887 × 710 panel of the [original sheet](../../../ref/models/shared/artwork/last-ember/crest-standard-and-fractured.png). The mask uses the same red channel threshold midpoint as tools/hero1_cape.py. Run test_kingdom_ember_crest.gd headless with -- --bake to regenerate, or omit the arguments to compare the stored mesh with the reference. The 10 contours produced 1,573 triangles and 98.72% intersection over union against the original gold silhouette. The test also checks winding. test_kingdom_ember.gd verifies the shared resource and upright orientation across rotated lots. Both door crossings passed.

The 自定义对比 entry 20261224-163229-ember-crest shows the left cathedral banner at seed 73. Use capture mode crest with the same fixed 24 fps, 1920 × 1080 settings. Both 4 s clips were checked at frames 0, 47 and 95, corresponding to left, front and right. The gable uses the same mark. No changes to royal pennants or the spherical corona.

## Ash shell and suspended frame · 2026-12-24

The generated ash_crust.png supplies charcoal and glowing seams through three planar projections. The opaque sphere retains its original radius. A separate procedural mesh echoes the standard crest with a southwest break, hollow rays and 72 fragments. The broken ends share the resonance pulse. The landmark profile and arrival points for sparks are unchanged.

自定义对比 entry 20261224-164427-ember-corona uses test_kingdom_ember_capture.gd mode corona, seed 173 and sites 72/73. Both versions have six matched stills and 4 s at 1920 × 1080, 24 fps. Gallery data and decoded frames 0, 47 and 95 checked. Front and wide views show the break, the side shows staggered sections and the night reverse shows the mirrored gap. Lighting and camera in this isolated fixture are controlled for comparison.

The headless kingdom_ember test checks mesh separation, southwest debris, repeatability and pulse reset. The Forward+ probe measured shell luminance 0.375 → 0.454 → 0.565 → 0.375. Paired response, core recovery and both spark occlusion checks passed. Strict OpenSpec validation and check_resources passed. doc_drift still reports missing module ownership outside ember.

## Ring only · 2026-12-24

自定义对比 20261224-165729-ember-ring reuses the preceding result as v1 with identical corona settings. Compared six views per version and verified both 4 s clips at 1080p24 with seeks to frames 0, 47 and 95. Rays and loose debris are gone. The southwest gap stays clear. Side and reverse views show darker outer faces and warm inner bevels. Sphere illumination on the ring is approximated in its material and does not light the city.

Headless kingdom_ember passed with radial bounds, open gap, normals and deterministic geometry checks. Forward+ shell luminance was 0.419 → 0.505 → 0.622 → 0.419. Paired response, recovery, both occlusion probes, check_resources and strict OpenSpec validation passed.

## Eclipsed sun and first sight · 2026-12-24

The daylight sphere subtends 11.8 degrees. The rig uses one direction for its position, the directional light and the moving shadows. This intermediate version still had a moon. The [nightfall round](#extended-streamers-and-moonless-night) removed it. The cave axis establishes west for each mainland map. Legacy plans without a cave use the gate approach. The clock runs during the crawl.

* 自定义对比 20261224-171851-ember-orbit uses test_kingdom_ember_capture.gd mode eclipse with the project sky, seed 173, the same clear weather and an accelerated 06:00–24:00 camera sweep. Compared six paired views and checked 1920 × 1080, 24 fps, 4 s, seeks 0/47/95. The separate Forward+ probe passed paired brightening, recovery and blocked/unblocked sparks.
* 自定义对比 20261224-172551-ember-lip uses test_mainland_play.gd -- --real --lip with an output directory. Both runs use seed 2485, the actual follow camera and fixed 60 fps. Rendering resumes at the lip for the last 48 frames. Compared 1920 × 1080 clips at 4/24/47 and verified board discovery and seeking. These are fixed-step captures, not frame-time benchmarks. Starting at 18:00 put the sun about 5 degrees past the capital. At 17:40 the normal crawl reaches the view at 17:59:45, within 0.063 degrees of the intended azimuth. The second pass also reduced cloud wash over the dark disc.
* Headless mainland_play --real passed with seed 2485. The --real --shoal --backwards run passed with seed 76, including delayed response until turning back. Both runs passed return, harvest and Water revisit. island_lighting and mainland_view passed. OpenSpec strict validation, resource checks and doc_drift passed.

## Two weathered arcs and white-gold corona · 2026-12-24

The selected medium view keeps the 11.8° solar diameter. Blender 5.3.1 built 6,080 vertices and 12,152 triangles in two closed arcs with staggered ends. To reproduce the mesh run Blender in background factory mode with --python-exit-code 1 -P tools/ember_halo.py -- <new-draft-directory>. The game consumes data/ember/ember_halo.obj as a mesh. The material, ember veins and animated corona remain in Godot. The glow plane sits behind the solid arcs and sphere.

The metal mode of test_kingdom_ember_capture.gd tracks the light at 22° vertical FOV from noon to sunset, then returns to the 47° capital view. The 20261224-182342-ember-metal round replaced ten segments. The 20261224-184305-ember-streamers round reduced highlights and separated the fine plasma into branching fans. Checked matched stills and 1920 × 1080, 24 fps, 2 s video seeks at frames 2, 24 and 47 in both pairs.

The headless kingdom_ember and island_lighting tests passed. The Forward+ probe measured shell luminance 0.277 → 0.381 → 0.500 → 0.275. Paired pulse and both depth probes passed. Resource and strict OpenSpec checks passed. Project verification stopped on four missing audio translations at scripts/audio/sound_mix.gd:4. doc_drift reported three unowned scripts outside this change.

## Extended streamers and moonless night

The 18:00 elevation increased from 16° to 21°. The initial mainland orbit pitch changed from 9° to 2° to keep the ring and core in frame. The disc remains 11.8° across. Wider views spread and brighten the two plasma fans. The solar key now stays below the horizon at night with zero energy outside weather flashes. Ambient fill remains at 42% of the weather profile at midnight.

自定义对比 20261224-184859-ember-nightfall uses test_mainland_play.gd -- --real --nightfall --lip with seed 2485. Both captures follow the same player input and accelerate 18:00 to midnight. Framing differs with the opening pitch. A separate fixed 38° sky view checks the former midnight moon location. Both 1080p60 clips decoded at frames 8, 15, 23 and 47. The ring clears the towers. The moon and lunar glow are absent at the old bearing. The road and local lights remain visible. The 0.8 s clips are fixed-step comparisons.

Real mainland_play, mainland_landmarks, island_lighting, check_resources and strict OpenSpec validation passed. Quick verification still stops at scripts/audio/sound_mix.gd:4 with four untranslated messages. doc_drift still reports primitive_jump_audio.gd, terrain_surface.gd and world_surface.gd.

## Reduced eclipse and atmospheric light

The Blender source and full OBJ remain in production/.local/ember/halo/20261224-183936. Run python -B tools/reduce_ember_halo.py with the full OBJ and a separate output OBJ. The meshoptimizer pass protects the torn ends and silhouette extrema, checks closed edges and compares two raster silhouettes. The game ring uses 3,646 of 12,152 triangles. Intersection over union measured 97.14% and 97.17% at 192 and 576 px disc diameters. SphereMesh now generates 2,400 triangles with 48 radial segments and 24 rings. The regression checks actual triangle budgets and angular coverage including triangle interiors.

Matched 自定义对比 captures use the same mainland input and fixed 1080p60 18:00 to midnight sequence as the nightfall round. Both versions in each pair have five stills and a 0.8 s clip. Checked video seeks at frames 8, 15, 23 and 47.

- 20261224-190317-ember-plasma adds the emission map, shared cloud erosion and solar attenuation. The clouded core looked too pale.
- 20261224-191124-ember-depth restores core contrast and adds surface relief, leaf transmission, multiscale glow and screen-space scattering. The first canopy projection streaked and the stone relief was too strong.
- 20261224-191500-ember-limb reduces the sphere, filters the surface gradients and samples foliage in three dimensions. At 360 one-degree intervals around the opening and clear discs, the first crossing of 155/255 luminance moved by at most 1 and 2 px respectively. Both rings of samples remained continuous. The midnight sky remained moonless.

Forward+ shell probe luminance 0.381 → 0.484 → 0.594 → 0.381. Paired pulse, recovery and both depth checks passed. Kingdom mesh, mainland play, landmark and weather tests passed. The clips are deterministic comparisons, not frame time measurements.

The Forward+ island lighting check initially sampled two sunlit patches after the change in solar azimuth. The shadow toggle showed that the rock casts toward the camera. Moved the 48 × 19 px samples to y=284 at x=460 and x=690 in the 1280 × 720 fixture. Thresholds unchanged. The shaded patch measured (0.358, 0.451, 0.525) and rose to (0.856, 0.659, 0.502) without shadows. The full GPU lighting test passed.

The four missing audio translations and three unowned scripts reported in the prior rounds were resolved before the Quick run on `ab54d6a`. See [current results](#current-result) for the later gameplay and repository checks.
