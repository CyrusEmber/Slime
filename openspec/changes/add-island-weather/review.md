# Island weather review · 2026-12-20

**Implemented in F5 and F6. Owner review pending.** Start in F5 and open F3 → **Weather…**. Try **Sleet → Now**, then **Blizzard → Blend**. Switch precipitation off, wait with the air below freezing, then warm it. **Strike** uses the camera direction. **Reduce flash** works for live strikes and for a recording replayed in the same session.

- [24.7 s control](../../../screenshots/review/20261220-015828-weather-island-weather-play/v1/motion.mp4) and [weather sequence](../../../screenshots/review/20261220-015828-weather-island-weather-play/v2/motion.mp4) use the same generated village, Hero1 assembly v11 and Vespers v8. The route visits the shore, grass, kiln, cape, eaves, lake, waterline, entrance and returning shore. See [rain rings](../../../screenshots/review/20261220-015828-weather-island-weather-play/v2/06-lake.png), [mist at the gate](../../../screenshots/review/20261220-015828-weather-island-weather-play/v2/09-arch.png), [lightning](../../../screenshots/review/20261220-015828-weather-island-weather-play/v2/10-flash.png), [snowy roofs](../../../screenshots/review/20261220-015828-weather-island-weather-play/v2/13-village.png) and [thaw](../../../screenshots/review/20261220-015828-weather-island-weather-play/v2/18-shore.png).
- At the new entrance compare [sheltered boards in play](../../../screenshots/review/20261220-015636-weather-timber-snowline/v2/10-inside.png), [sheltered boards in inspection](../../../screenshots/review/20261220-015241-weather-preview-shelter/v2/08-eaves.png) and [the stone form under cover](../../../screenshots/review/20261220-015931-weather-sheltered-rock/v2/03-rock.png). In F6 press **P** to open the region editor. The comparison uses the project’s example layout without loading or changing the owner’s draft.
- The separate [4K starting capture](../../../screenshots/review/20261220-000221-island-weather/v1/motion.mp4) and [4K integrated capture](../../../screenshots/review/20261220-000221-island-weather/v2/motion.mp4) span development. The island seed and views match. Other workspace edits changed a fallen log, mushrooms, village props and the knight. A foreground object occludes the original gate view in both versions. Use the current-layout control to isolate weather and see the open entrance.
- The MP4s are silent. Thunder timing, audio playback, pause and teardown were checked in the running game. Recorded takes reproduce weather and camera samples in the same scene. They do not rewind physics, actor decisions, inventory or fire spread.

See the [Chinese play guide](../../../docs/design/world/weather.md), [development order](../../../docs/design/roadmap.md#岛屿天气) and [delivery checklist](tasks.md).

## Gameplay and rendering

Godot 4.7.2 mono, Forward+, D3D12 on an RTX 5070, project seed 2485. Run gameplay checks from the project root. The [module guide](../../../docs/modules/render-rig.md) documents the capture inputs. The in-game control test opens and closes the actual GM menu.

| Check | Observed result |
|---|---|
| Repeated inspection | Sleet with lightning at 60/min, seed 1092, initial wetness 0.25 and cover 0.10. The same hero and beach views ran forward after 30 warmup frames and in reverse after 6. At 0 and 4.25 s all atmospheric, receiver, random, pending-event and camera samples matched by view. Three flashes at the later sample, wetness 1, cover 0.8752. No weather time passed during either warmup or capture. |
| Shelter and deposits | Generated roof, deck, outside and roof-top probes stayed distinct. Two same-response samples exchanged positions and replayed their own exposure. An unloaded receiver left no history. The separate liquid sample keeps meltwater off steep faces. A submerged sample clears snow. |
| Generated architecture | The arch and bell chamber used to admit rain. A PCG preview had no roof data. The new F5 arch sample reads 4.840 m above world zero and the F6 gate reads 4.865 m. Changing the preview from village to town and back switched the courtyard sample from exposed to sheltered to exposed. Removing the last building cleared the bindings on sand, wood, masonry, rain, snow and water. The frozen weather sample stayed unchanged. |
| Platform | The deck and flat terrain shared a plane at the entrance. Their [overlap](../../../screenshots/review/20261220-015636-weather-timber-snowline/v1/10-inside.png) broke up the snow boundary as the camera moved. A 4 mm finish on the generated boards [keeps the grain visible](../../../screenshots/review/20261220-015636-weather-timber-snowline/v2/10-inside.png). The collision and navigation heights stayed fixed. |
| Mobile impacts | With rain at 1, the controlled stone form had wetness 0.54 after 45 ticks in the open. A fresh spawn under the arch stayed at zero. Impacts visible on the [dry face](../../../screenshots/review/20261220-015931-weather-sheltered-rock/v1/03-rock.png) are [excluded under cover](../../../screenshots/review/20261220-015931-weather-sheltered-rock/v2/03-rock.png). Two boxes sharing a mesh and wood material exchange positions in the separate receiver test. It checks retained wetness and current exposure independently. |
| Rain speed | With `streak_speed = 0.25` the old inspection reading advanced at quarter speed but the actual particles ran at full speed. At 0.75 and 5.25 s of rain the fixed drop phase was 0.1875 and 1.3125. The final snow phase remained 6.7333 in both captures. At zero speed, vertical rain travel stops and water rings keep their clock. |
| Rain and combustion | 31, 973, 977 and 978 placements including the last one burning. The first exposed tick extinguished the last plant. Checks include 0.2 s bursts in both orders, 36/45/60 ticks, one 0.6 s step, wet barriers, covered plants and the whole palm. Local Water at 4 s kept only the contacted plant protected until 10 s. Snow and thaw did not rescue a burning plant. Ground scorch expired at 8 s while char persisted. |
| Grass cue | For two generated tufts the 5.9 s contact was blocked, both were dry at 6.1 s, ignited with the next touch and ended charred. See [wet roots](../../../screenshots/review/20261220-010825-weather-grass-cues/v2/08-5-9.png), [dry roots](../../../screenshots/review/20261220-010825-weather-grass-cues/v2/08-6-1.png) and [stubble](../../../screenshots/review/20261220-010825-weather-grass-cues/v2/13-grass.png). The grass batch now identifies blades before the first water or fire contact. |
| Wind and water | In the live GPU check the knight and kiln stayed fixed and cloth and flame changed direction. The sea changed heading and retained the spectrum and swell. Water-only edits and release worked. With unrelated local hull impulses excluded from the undisturbed probe, the lake had zero displacement and current at 0 and 8 m/s. Reconnecting real inputs preserved swimming wakes. The ordinary region and preset route ran separately with unfiltered contacts. |
| River | With wind at 0° and then 180°, the swimmer travelled downstream from X 57.35 to 58.85 to 60.54 m. Measured wake peaks 43.4 and 43.9 mm. The elevated reach now supplies its shallow-water depth for wake propagation. The flow field receives no wind impulse. |
| Flash and thunder | Recorded time 4.88333 s, point (−0.4, 0, −31) m, sound delay 0.10744 s. At 4.93333 s the normal and reduced pulses were 0.996 and 0.159. The same bolt replayed at both levels. A strike during a blend returned to the evolving key. One key and one grade remained. The near/far, hold, storm end and teardown checks use the same audio queue. |
| Replay camera | Opening F3, starting replay and closing F3 used to disable orbit after replay. F3 now owns mouse input. After the same 46 motion events, yaw changed from 1.040 to −1.904 radians. The before capture stayed at 1.040. |

### Remaining water checks

- `python tools/capture.py --script res://tests/test_water_surface.gd` failed the simultaneous-pulse GPU test. At tick 12, near and far peaks were 7.05 and 1.73 mm with widths 0.250 and 0.625 m. Peak checks also missed at ticks 30, 42 and 60. This stand-alone solver fixture creates no weather scene. The headless configuration check omits its GPU section.
- `python tools/capture.py --fixed-fps 60 --script res://tools/measure_island_water.gd -- weather-quiet --calm-entry` failed the 0.1 mm limit. Peak 69.333 mm, late peak 17.089 mm over 357 samples. A control with the weather clock disabled and wind set to zero gave 69.333 and 17.093 mm. Both produced a late body range of 1.158 mm and zero support displacement and speed. This is a body entry, distinct from the empty central lake.
- The [Crest review](../adapt-crest-for-slime/surface-review.md) records earlier misses in both fixtures. The water thresholds remain active. The controls isolate the current results from wind. They do not establish identical contact responses across revisions.

### Regression commands

```powershell
./verify.ps1 islet weather material_wetness vegetation_contact fire_damage water_combat island_playground water_surface water_menu weather_timeline weather_surfaces weather_wind weather_atmosphere beach_props poi_regions outpost guard_contact
./verify.ps1 -Quick -Spec add-island-weather
./verify.ps1 -Spec add-island-weather
python tools/capture.py --fixed-fps 60 --script res://tests/test_weather.gd
python tools/capture.py --fixed-fps 60 --script res://tests/test_island_playground.gd
python tools/capture.py --fixed-fps 60 --script res://tests/test_weather_surfaces.gd
python tools/capture.py --fixed-fps 60 --script res://tests/test_weather_timeline.gd
python tools/capture.py --fixed-fps 60 --script res://tests/test_weather_wind.gd
python tools/capture.py --fixed-fps 60 --script res://tests/test_weather_atmosphere.gd
python tools/capture.py --fixed-fps 60 --script res://tests/test_vegetation_contact.gd
python tools/capture.py --fixed-fps 60 --script res://tools/check_crest_panel.gd
python tools/capture.py --script res://tools/check_ocean_regions.gd
```

The first full run passed 70 of 72 gameplay checks. During the run, `fire_damage` stopped on the missing wood roughness endpoint and `islet` used a scalar comparison after cloud motion became two-dimensional. The material table now supplies both endpoints and the cloud test checks displacement along the simulated drift. Both passed on repeat. After the settlement and mobile impact changes, the expanded headless run passed all 17 named suites together, including guard contacts and patrols.

The final GPU run covered surfaces, timeline, atmosphere, wind, preset changes and the island entry. All 133 assertions passed. The tests deliberately supply seven invalid material profiles and four invalid weather requests. The engine reported all of them. No shader or script error occurred.

The first capture stopped on two POI editor parse errors. The baseline was recaptured after they cleared. During changes to vegetation and Hero1, a palm culling check, a GPU flame attachment check and the new wearable test also failed on earlier runs. The GPU vegetation and entry suites passed on repeat. The quick checks identified a missing reference crop, moved script paths and a runtime dependency on the model workspace while the loader was changing.

**Preview cleanup.** Discarding an unopened PCG scene orphaned five weather nodes. Opening and immediately closing each preview left three additional nodes for an unbound Crest camera and its two meshes. The weather subtree now starts after island setup and the camera is allocated when its textures bind. The GPU weather test checks zero additional orphan nodes after each of the three releases. The F5 restart and shore controls ran without a resource leak. The Crest panel test also passed the 90° turn, unchanged swell, underwater pass, swimming and both shadow setting rebuilds.

**Full rerun.** `./verify.ps1 -Spec add-island-weather` completed successfully. All 72 gameplay cases passed, documentation ownership was clean, both generated scenes were current and strict OpenSpec validation passed. The Python runner reported 82 tests and four skips. With PyYAML in the temporary test environment, both Crest importer tests passed and the final quick run reported 82 tests and two skipped subtests. Both skips were in `test_model_spatial.SpatialTest.test_originals` because the local Hero1 and Ashen Dawn originals were unavailable. The two GPU water checks above and the image targets below run separately from this suite.

The material table, generated cover map and world-space gusts follow the project’s existing rendering path. Reference techniques include [Godot shading language](https://docs.godotengine.org/en/stable/tutorials/shaders/shader_reference/shading_language.html) and [GPU Gems 3 on vegetation motion](https://developer.nvidia.com/gpugems/gpugems3/part-i-geometry/chapter-16-vegetation-procedural-animation-and-shading-crysis).

## Matched measurements

**Shelter.** In the paired 1280 × 720 F6 town view after snowfall, the mean display luma on boards [beneath the eave](../../../screenshots/review/20261220-015241-weather-preview-shelter/v2/08-eaves.png) fell from 0.58460 to 0.22341 as the erroneous cover disappeared. The exposed boards remained at 0.60339 / 0.60335. The two rectangles are [340, 415) × [552, 630) and [980, 1100) × [500, 592) px. The test uses normalized RGB with weights 0.2126, 0.7152 and 0.0722. On the stone face at [446, 787) × [480, 590), the brightest removed impact was 0.203 and 0.276 luma in the two sheltered views. All four exterior controls retained the same highlights.

The PC inspection contract uses [metric targets](../../../data/metric_targets.json) at 1280 × 720. The [initial capture](../../../screenshots/islet/weather_base_20261220_0000/shots.json) preceded weather development. The four pending [rounds](../../../docs/diorama-reviews/index.md) include hero, beach, beach props, cloud bank and grass detail. A separate capture preserves the sixth, reef. All six camera transforms, FOV and resolution match. Each timing averages 60 post-draw frames. Maxima are per column.

| Condition | ms | Draws | Primitives | Exposed sand | Beach median / sand share | Reef median / sand share |
|---|---:|---:|---:|---:|---:|---:|
| [Starting dry](../../../screenshots/islet/weather_base_20261220_0000/beach.png) | 3.521 | 67 | 1,138,406 | 0.56189 | 0.54269 / 0.13088 | 0.56578 / 0.43600 |
| [Sunset](../../../screenshots/islet/weather_sunset_0117/metrics.json) · [reef](../../../screenshots/islet/weather_reef_sunset_0117/reef.png) | 3.317 | 90 | 1,157,564 | 0.56189 | 0.54042 / 0.13092 | 0.56619 / 0.42924 |
| [Wetness 1](../../../screenshots/islet/weather_wet_0117/metrics.json) · [reef](../../../screenshots/islet/weather_reef_wet_0117/reef.png) | 3.407 | 90 | 1,157,564 | 0.50431 | 0.49940 / 0.24503 | 0.53677 / 0.40293 |
| [Rainy](../../../screenshots/islet/weather_rain_0117/metrics.json) · [reef](../../../screenshots/islet/weather_reef_rain_0117/reef.png) | 3.677 | 92 | 1,180,414 | 0.57300 | 0.56991 / 0.47504 | 0.55799 / 0.34954 |
| [Snowfall](../../../screenshots/islet/weather_snow_0117/metrics.json) · [reef](../../../screenshots/islet/weather_reef_snow_0117/reef.png) | 3.452 | 92 | 1,180,414 | 0.68295 | 0.66203 / 0.13369 | 0.58748 / 0.34175 |

**Performance.** All F6 inspection samples stayed below 12 ms, 120 draws and the 2 million primitive warning. The F5 survival island has additional actors, HUD and water passes. It exceeded those inspection numbers in both controls. The first 4K route peaked at 786 / 795 draws and 6.372 / 5.928 million primitives before and after integration. The earlier 720p shore route peaked at 1,053 draws on each side. Those recordings preceded the new architecture and wearable.

The updated F5 run used the same poses and layout for [clear weather](../../../screenshots/review/20261220-015828-weather-island-weather-play/v1/metrics.json) and [the weather sequence](../../../screenshots/review/20261220-015828-weather-island-weather-play/v2/metrics.json). Peaks across the 19 keyframes rose from 14,339 to 14,341 draws and from 19,708,190 to 19,731,004 submitted primitives. Both peaks include the close cape view. The frame totals include all submitted passes. The same high cost is present in the clear control.

**F5 frame times in ms.** Two additional 1280 × 720 runs sampled the spawn and cape views in opposite orders. Each preset ran for 48 warmup frames and 90 measured post-draw intervals with fixed 60 Hz simulation, without frame export. Each range spans the observed medians. Sunset includes the opening and closing samples in both runs. Other checks shared the machine during these runs. The ranges overlap and cannot establish a precise incremental frame cost or live FPS.

| View | Sunset | Storm | Blizzard | Sleet |
|---|---:|---:|---:|---:|
| Spawn | 11.13–14.19 | 13.82–15.05 | 11.19–14.17 | 11.80–14.10 |
| Cape | 12.48–17.29 | 14.19–14.64 | 14.13–15.23 | 14.88–15.34 |

**Sand.** The beach rectangle is [740, 930) × [378, 510) px. Under unchanged sunset light, the endpoint drop of 0.05758 exceeds 0.02. A diagnostic requiring every *lit* step to darken failed around intermediate highlights. With unshaded rendering the eleven means decreased from 0.75474 to 0.67877. Configured albedo and roughness endpoints also passed the ten-interval sweep. Rain and snow change the light and haze, so their means are recorded separately.

**Visual targets remain pending.** On the six frames the all-shot checks missed 35 shot/metric pairs before development, 35 in sunset, 28 with wetness 1, 32 in rain and 35 in snow. Dry results missed the same keys on the same shots. Rain added shadow hue on beach props, sand share on cloud bank, grass-detail median (0.39645) and reef saturation (0.19065). Snow added shadow hue on beach props, beach and hero medians (0.66203 and 0.66090) and reef saturation (0.19278). The [target file](../../../data/metric_targets.json) retains the median range 0.42–0.62 and sand-share range 0.20–0.45.

| Original dry shot | Original misses against the all-shot bounds |
|---|---|
| `beach` | `saturation_mean` 0.49064 · `shadow_hue_deg` 61.0575 · `unique_colors_5bit` 3187 · `edge_density` 0.02016 · `green_share` 0.04601 · `sand_share` 0.13088 · `blue_share` 0.0263 |
| `beach_props` | `luma_p50` 0.41535 · `saturation_mean` 0.53869 · `unique_colors_5bit` 4282 · `edge_density` 0.03485 · `green_share` 0.04178 · `sand_share` 0.06251 |
| `cloud_bank` | `luma_p50` 0.75661 · `saturation_mean` 0.13096 · `edge_density` 0.00581 · `green_share` 0 · `blue_share` 0 |
| `grass_detail` | `saturation_mean` 0.61236 · `shadow_hue_deg` 58.93651 · `edge_density` 0.02394 · `green_share` 0.00705 · `sand_share` 0.06227 · `blue_share` 0 |
| `hero` | `saturation_mean` 0.47303 · `shadow_hue_deg` 66.4118 · `edge_density` 0.02316 · `green_share` 0.06072 · `sand_share` 0.15762 · `blue_share` 0.01927 |
| `reef` | `shadow_hue_deg` 47.54424 · `unique_colors_5bit` 3094 · `edge_density` 0.01918 · `green_share` 0.11099 · `blue_share` 0.07416 |

**Reef.** The initial and current reef eye is (8.4000, 6.5398, −1.6796) at 28°. The calibrated eye in `measure_islet.py` is (2.6, 6.5398, 2.6004). The old strip now crosses sand and rocks. The first six-shot round stopped at that guard. Direct [reef images](../../../screenshots/islet/weather_base_20261220_0000/reef.png) show the shallow caustics. Depth span and foam contrast are unscored. The thresholds of 0.10 and 0.06 are unchanged.

**Live wearable.** Both final cloth captures loaded assembly v11 with 708 registered mesh receivers on one actor. X force changed from +4.943 to −5.905. The dry control stayed at zero wetness and zero cover. In the second capture wetness reached 1.0, then frozen cover reached 1.0 and melted back to 0.308 by frame 531. The GPU wind and thunder suites also passed on this assembly.

**Flash.** On the [same recorded bolt](../../../screenshots/review/20261220-012136-weather-reduced-flash/v2/04-flash.png) and its [reduced replay](../../../screenshots/review/20261220-012136-weather-reduced-flash/v2/05-dim.png), mean scene luma changed from 0.64823 before impact to 0.77519 / 0.67420. The 99th percentile was 0.95747 / 0.84338, maximum 1.00000 / 0.95471. The share above 0.98 was 0.493% / 0%. The HUD peak stayed 0.96478. Scene rows [0, 600), HUD [30, 230) × [639, 692) px.

## 自定义对比

Open the named entry on the project board. Each link opens its local clip. Matching PNGs and `metrics.json` are beside it. The recordings used 60 fixed steps per second and one frame per three steps, encoded at 20 fps. Review media lives locally under `screenshots/review/`.

The project’s headless Chrome board test selected v1 and v2 for all 30 entries. Both clips played within 0.12 s and paused within 0.05 s at a seek to 65%. The 230 PNG pairs passed filename, size, tick and FOV checks. Camera positions and axes matched on 228 pairs. The remaining two are the intended mouse-orbit results in the final row. The inputs remained identical.

| Board entry | Local clips | Seconds | Focus |
|---|---|---:|---|
| 20261220-000221-island-weather | [v1](../../../screenshots/review/20261220-000221-island-weather/v1/motion.mp4) · [v2](../../../screenshots/review/20261220-000221-island-weather/v2/motion.mp4) | 12 | 4K pre-development route. Shot 07 is obstructed. Use the bank and arch below for navigation. |
| 20261220-015828-weather-island-weather-play | [v1](../../../screenshots/review/20261220-015828-weather-island-weather-play/v1/motion.mp4) · [v2](../../../screenshots/review/20261220-015828-weather-island-weather-play/v2/motion.mp4) | 24.7 | Final F5 route with the new village, cape and sword. Clear control and weather sequence. |
| 20261220-012308-weather-shore-walk | [v1](../../../screenshots/review/20261220-012308-weather-shore-walk/v1/motion.mp4) · [v2](../../../screenshots/review/20261220-012308-weather-shore-walk/v2/motion.mp4) | 24.7 | Earlier village and wearable. Calm versus the same camera sequence with changing weather. |
| 20261220-000220-weather-controls | [v1](../../../screenshots/review/20261220-000220-weather-controls/v1/motion.mp4) · [v2](../../../screenshots/review/20261220-000220-weather-controls/v2/motion.mp4) | 2 | F3 shortcut and controls. The first panel needed more vertical space. |
| 20261220-000725-weather-panel-fit | [v1](../../../screenshots/review/20261220-000725-weather-panel-fit/v1/motion.mp4) · [v2](../../../screenshots/review/20261220-000725-weather-panel-fit/v2/motion.mp4) | 2 | Weather panel fit and scroll after the first controls pass. |
| 20261220-000638-weather-surfaces | [v1](../../../screenshots/review/20261220-000638-weather-surfaces/v1/motion.mp4) · [v2](../../../screenshots/review/20261220-000638-weather-surfaces/v2/motion.mp4) | 3.6 | Wetting and drying on the shore, sheltered boards and gel. |
| 20261220-001700-weather-rain | [v1](../../../screenshots/review/20261220-001700-weather-rain/v1/motion.mp4) · [v2](../../../screenshots/review/20261220-001700-weather-rain/v2/motion.mp4) | 3.6 | Near drops, distant rain and a waterline crossing. |
| 20261220-002130-weather-impacts | [v1](../../../screenshots/review/20261220-002130-weather-impacts/v1/motion.mp4) · [v2](../../../screenshots/review/20261220-002130-weather-impacts/v2/motion.mp4) | 3.6 | Rain impact positions, roof edge and near waterline. |
| 20261220-002301-weather-wind | [v1](../../../screenshots/review/20261220-002301-weather-wind/v1/motion.mp4) · [v2](../../../screenshots/review/20261220-002301-weather-wind/v2/motion.mp4) | 3.6 | Rooted grass, the F5 cape and shore wind. |
| 20261220-003141-weather-lake-smoke | [v1](../../../screenshots/review/20261220-003141-weather-lake-smoke/v1/motion.mp4) · [v2](../../../screenshots/review/20261220-003141-weather-lake-smoke/v2/motion.mp4) | 4.5 | Kiln plume, lake response and crosswind on the river. |
| 20261220-003416-weather-lake-glint | [v1](../../../screenshots/review/20261220-003416-weather-lake-glint/v1/motion.mp4) · [v2](../../../screenshots/review/20261220-003416-weather-lake-glint/v2/motion.mp4) | 4.5 | Lake detail at speed and recovery in still air. |
| 20261220-003821-weather-inland-wakes | [v1](../../../screenshots/review/20261220-003821-weather-inland-wakes/v1/motion.mp4) · [v2](../../../screenshots/review/20261220-003821-weather-inland-wakes/v2/motion.mp4) | 4.5 | River contact depth, lake swimmer and opposing wind. |
| 20261220-004128-weather-basin | [v1](../../../screenshots/review/20261220-004128-weather-basin/v1/motion.mp4) · [v2](../../../screenshots/review/20261220-004128-weather-basin/v2/motion.mp4) | 4.5 | Investigated a disturbed lake sample with a local mask. |
| 20261220-004340-weather-local-wakes | [v1](../../../screenshots/review/20261220-004340-weather-local-wakes/v1/motion.mp4) · [v2](../../../screenshots/review/20261220-004340-weather-local-wakes/v2/motion.mp4) | 4.5 | Removed the trial mask. Local floating objects must retain their wakes. |
| 20261220-004613-weather-snow | [v1](../../../screenshots/review/20261220-004613-weather-snow/v1/motion.mp4) · [v2](../../../screenshots/review/20261220-004613-weather-snow/v2/motion.mp4) | 4.5 | Cold cover and thaw. Terrain and fabric needed a second pass. |
| 20261220-005100-weather-snow-cover | [v1](../../../screenshots/review/20261220-005100-weather-snow-cover/v1/motion.mp4) · [v2](../../../screenshots/review/20261220-005100-weather-snow-cover/v2/motion.mp4) | 4.5 | Terrain slope and fabric snow, including the exposed face. |
| 20261220-010340-weather-snow-contact | [v1](../../../screenshots/review/20261220-010340-weather-snow-contact/v1/motion.mp4) · [v2](../../../screenshots/review/20261220-010340-weather-snow-contact/v2/motion.mp4) | 11.7 | Stone forms and immersion. A log obscures this tuft. Use the next pair for ignition. |
| 20261220-010825-weather-grass-cues | [v1](../../../screenshots/review/20261220-010825-weather-grass-cues/v1/motion.mp4) · [v2](../../../screenshots/review/20261220-010825-weather-grass-cues/v2/motion.mp4) | 13.5 | Unobstructed generated tufts at 5.9 s, 6.1 s, ignition and char. |
| 20261220-011240-weather-material-endpoints | [v1](../../../screenshots/review/20261220-011240-weather-material-endpoints/v1/motion.mp4) · [v2](../../../screenshots/review/20261220-011240-weather-material-endpoints/v2/motion.mp4) | 9 | Authoring saturated roughness in the material table. Fixed light, dry and wet, then cover. |
| 20261220-005237-weather-fog-lightning | [v1](../../../screenshots/review/20261220-005237-weather-fog-lightning/v1/motion.mp4) · [v2](../../../screenshots/review/20261220-005237-weather-fog-lightning/v2/motion.mp4) | 4.5 | Mist and lightning. The original gate view is obstructed. |
| 20261220-005347-weather-mist-flash | [v1](../../../screenshots/review/20261220-005347-weather-mist-flash/v1/motion.mp4) · [v2](../../../screenshots/review/20261220-005347-weather-mist-flash/v2/motion.mp4) | 6.3 | Alternate bank and entrance views, ordinary and reduced flashes. |
| 20261220-005756-weather-flash-detail | [v1](../../../screenshots/review/20261220-005756-weather-flash-detail/v1/motion.mp4) · [v2](../../../screenshots/review/20261220-005756-weather-flash-detail/v2/motion.mp4) | 6.3 | Lower cloud peak and visible branches in the bright sky. |
| 20261220-012136-weather-reduced-flash | [v1](../../../screenshots/review/20261220-012136-weather-reduced-flash/v1/motion.mp4) · [v2](../../../screenshots/review/20261220-012136-weather-reduced-flash/v2/motion.mp4) | 6.3 | One recorded strike replayed with reduced flash. Compare frames 04 and 05 in v2. |
| 20261220-013316-weather-cloth-weather | [v1](../../../screenshots/review/20261220-013316-weather-cloth-weather/v1/motion.mp4) · [v2](../../../screenshots/review/20261220-013316-weather-cloth-weather/v2/motion.mp4) | 9 | Live F5 wearable v11 after the assembly loader changed. Calm control, reversed wind, wet metal and cloth, snow, thaw. |
| 20261220-014814-weather-rain-speed | [v1](../../../screenshots/review/20261220-014814-weather-rain-speed/v1/motion.mp4) · [v2](../../../screenshots/review/20261220-014814-weather-rain-speed/v2/motion.mp4) | 5.4 | Quarter-speed rain, crosswind and independently drifting snow. |
| 20261220-015208-weather-gate-shelter | [v1](../../../screenshots/review/20261220-015208-weather-gate-shelter/v1/motion.mp4) · [v2](../../../screenshots/review/20261220-015208-weather-gate-shelter/v2/motion.mp4) | 9 | F5 arch and belfry cover. Terrain and boards still compete at the entrance. |
| 20261220-015241-weather-preview-shelter | [v1](../../../screenshots/review/20261220-015241-weather-preview-shelter/v1/motion.mp4) · [v2](../../../screenshots/review/20261220-015241-weather-preview-shelter/v2/motion.mp4) | 9 | F6 settlement preview. Village, walled town, then village again. |
| 20261220-015636-weather-timber-snowline | [v1](../../../screenshots/review/20261220-015636-weather-timber-snowline/v1/motion.mp4) · [v2](../../../screenshots/review/20261220-015636-weather-timber-snowline/v2/motion.mp4) | 9 | F5 entrance in rain and snow, with the deck finish separated from the terrain. |
| 20261220-015931-weather-sheltered-rock | [v1](../../../screenshots/review/20261220-015931-weather-sheltered-rock/v1/motion.mp4) · [v2](../../../screenshots/review/20261220-015931-weather-sheltered-rock/v2/motion.mp4) | 5.4 | Controlled stone spawns outside, under the arch, then outside in the same rain. |
| 20261220-012628-weather-replay-camera | [v1](../../../screenshots/review/20261220-012628-weather-replay-camera/v1/motion.mp4) · [v2](../../../screenshots/review/20261220-012628-weather-replay-camera/v2/motion.mp4) | 4.6 | F3 replay and mouse recovery. The last orbit diverges deliberately with the same input. |

## Receiver and performance follow-up

The original F5 run used Hero1 v11 (708 meshes) and 1,055 plants. The board adopted v13 (711 meshes) during this review. The v11 capture used its original centre GLB from the local version record, with the same SHA-256 and Vespers v10. The v13 control and result both use the adopted assembly. No model files were changed for this comparison.

### CPU per update

Values are median / p95 in **microseconds**. The probe advanced weather, published the knight, published the remaining state and stepped real vegetation once at 60 Hz. The combined column measures elapsed time across the whole sequence. Each phase drops 8 warmup steps and measures 72. Transition rows use 24 repetitions. Expiry is the first step crossing 6 s after liquid contact.

| Scope | Original v11 | v13 control | v13 result |
| --- | ---: | ---: | ---: |
| Clear, combined | 173 / 690 | 137 / 227 | 145 / 243 |
| Rain building, combined | 1767 / 3866 | 956 / 1677 | 218 / 408 |
| Rain saturated, combined | 1458 / 3604 | 856 / 1494 | 147 / 235 |
| Drying, combined | 1159 / 2096 | 602 / 1142 | 224 / 364 |
| Dry again, combined | 138 / 211 | 137 / 239 | 137 / 215 |
| Knight while wetness changes | 381 / 843 | 63 / 152 | 57 / 137 |
| Plants while wetness changes | 1147 / 1968 | 721 / 1268 | 7 / 10 |
| Plants on first rain | 2217 / 2900 | 1973 / 2603 | 1641 / 1923 |
| Plants on the following step | 638 / 932 | 624 / 656 | 5 / 9 |
| Plants just before expiry, including weather edit | 251 / 296 | 245 / 261 | 8 / 13 |
| Plants at expiry | 1389 / 1654 | 1312 / 1386 | 1321 / 1431 |

The v13 control used the previous per-plant refresh in the probe process and the original light selection. Both v13 runs already include all four moving owners, split material histories, two-sided armour and cached material writes. The growing-rain CPU median fell 77.2% in this controlled comparison. The original run predates those bindings, used two moving owners and saw different system load. The v11 knight went from 708 mesh writes to 113 distinct material bindings (97 metal, 3 leather and 13 fabric). Time differences across assembly revisions include changes outside weather.

Rain onset and expiry still update the affected plants immediately. This preserves fire and collision behaviour at the cost of one synchronous burst. Steady rain advances the shared deadline. Local water can extend a single plant's protection. No frame-rate claim follows from these isolated tick timings.

### Matched viewport runs

Godot 4.7.2 Forward+, D3D12, RTX 5070. Fixed seed 2485. Each view ran dry, sleet, sleet, dry. The cells show the two GPU medians in milliseconds and draw calls per frame on v13. The 720p run measures 60 frames after 44 warmup frames. The 4K run measures 42 after 40. The timings refer to the viewport and exclude the rest of the game loop.

| View | 720p control → result | 4K control → result | Draws control → result |
| --- | --- | --- | --- |
| Shore, dry | 1.12 / 1.12 → 1.11 / 1.10 | 6.57 / 6.64 → 6.58 / 6.86 | 89 → 82 |
| Shore, sleet | 1.34 / 1.41 → 1.33 / 1.33 | 8.70 / 8.60 → 8.68 / 8.58 | 93 → 86 |
| Cape, dry | 3.55 / 3.93 → 3.55 / 3.50 | 8.61 / 8.53 → 8.73 / 8.14 | 17972 → 17964 |
| Cape, sleet | 4.57 / 4.00 → 3.84 / 3.55 | 10.24 / 10.10 → 10.09 / 9.69 | 17975 → 17967 |

The fill light had left PropLod without a shadow direction. Selecting the shadow caster reduced shore sleet primitives from 1,565,402 to 1,236,694. The camera, resolution, LOD thresholds and precipitation counts stayed fixed. Dry 4K shore medians rose slightly. At 4K the two sleet runs on the shore are essentially unchanged. The close-up still draws nearly 18,000 calls. Measuring an assembly merge or a particle-quality change would require a separate review. See the [repeatable probe](../../../tools/probe_weather_cost.gd) and [run instructions](../../../docs/modules/materials.md).

### Final v13 material verification

After the controlled comparison, the island startup test caught Blender suffixes on v13 finishes. Steel and gold had both fallen back to 1.0 dry roughness. Resolving the finish separately restored 0.428 and 0.319 on the chest and kept numbered doublets in the fabric group. The first vegetation fire batch now resolves the shared noise when created. The earlier shutdown issue with 32 retained resources no longer occurs in the F5 probe.

The final probe repeated the same workload. Combined update medians / p95 were 139 / 237 µs in clear conditions, 257 / 434 µs in building rain, 164 / 247 µs in sustained rain and 247 / 426 µs during drying. The knight took 66 / 142 µs and the vegetation took 8 / 11 µs during building rain. First rain cost 1809 / 2660 µs and synchronised expiry cost 1419 / 1851 µs. The transition costs remain measurable. These numbers include the material correction.

| Final v13 view | 720p GPU medians, ms | 4K GPU medians, ms | Draws |
| --- | --- | --- | ---: |
| Shore, dry | 1.11 / 1.17 | 6.65 / 6.30 | 82 |
| Shore, sleet | 1.34 / 1.35 | 8.39 / 8.45 | 86 |
| Cape, dry | 3.71 / 3.39 | 8.65 / 8.98 | 17964 |
| Cape, sleet | 3.59 / 3.55 | 11.50 / 10.44 | 17967 |

The first final 4K cape run was slower than the control despite fewer draws. A second launch gave 9.93 / 9.86 ms for sleet at the cape and 8.08 / 7.98 ms on the shore, with the same draw counts. Cape sleet p95 reached 19.39 ms in one sample. The variation crosses the control readings, so these measurements support a CPU improvement and leave close-up GPU cost open.

After the finish correction, the survival entry, wetness profiles, weather surfaces, atmosphere, wind, timeline, vegetation contacts and weather integration all passed on Forward+. Tests include the elevated river, front and back faces, the original chest roughness, gel and stone shaders, held exposure and offscreen palm fall. Startup, replay and fire checks were repeated after the noise lifetime change.

The headless suite returned 74/76 on its first run. The islet process failed after reporting a successful restart. Phase three encountered a transient compile error while the vegetation surface interface was changing. Both tests passed on rerun. An extra vegetation-contact run also exited unsuccessfully after all assertions passed. Direct headless execution then returned 0, the project runner passed the standalone retest and Forward+ passed. Each of the 76 checks has a passing result across these runs. A clean single full run remains unconfirmed. OpenSpec strict validation and the project quick checks passed, with two Python checks skipped.

### Matched captures

Each pair has 14 labelled views and 190 frames at 20 fps. The first two rounds share an identical boundary capture. The v13 round repeats the pre-optimisation vegetation implementation in memory to keep the same assembly across that pair. Its tunnel and river cameras were moved together on both sides because the first tunnel camera was occluded and the first river camera mostly saw water.

| Board entry | Motion | Check |
| --- | --- | --- |
| 20261220-024105-weather-receiver-fixes | [Before](../../../screenshots/review/20261220-024105-weather-receiver-fixes/v1/motion.mp4) · [After](../../../screenshots/review/20261220-024105-weather-receiver-fixes/v2/motion.mp4) | Same-form growth, porch and kingdom gate cover. The first tunnel angle is obstructed. |
| 20261220-024106-weather-materials-pass | [Before](../../../screenshots/review/20261220-024106-weather-materials-pass/v1/motion.mp4) · [After](../../../screenshots/review/20261220-024106-weather-materials-pass/v2/motion.mp4) | Wood, clay, armour and cloth. Riverbank visibility is limited in this angle. |
| 20261220-024107-weather-update-cost | [Before](../../../screenshots/review/20261220-024107-weather-update-cost/v1/motion.mp4) · [After](../../../screenshots/review/20261220-024107-weather-update-cost/v2/motion.mp4) | Rain update and shadow culling with the adopted v13 assembly. |
| 20261220-030944-weather-armor-finish | [Before](../../../screenshots/review/20261220-030944-weather-armor-finish/v1/motion.mp4) · [After](../../../screenshots/review/20261220-030944-weather-armor-finish/v2/motion.mp4) | The same v13 armour under snow and rain before and after restoring the named finishes. |

All four pairs were discovered in **自定义对比**. The paired camera and weather metadata matched for all 14 views in each round. Headless Chrome verified synchronised playback and seeking to 6.175 s in both 9.5 s clips of each pair.

## Owner review

Hide F3. Ask a player where the wind blows, which boards stay dry and which tuft will ignite after the rain. Then stop the snow, turn back to the lake and find the entrance through fog. Record the player's predictions before trying the actions. Leave approval of the one-tick rain rule, snow cues, route readability and open measurements to the owner. Keep the change active until that decision.
