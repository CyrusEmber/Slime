# Diorama Rework — Plan

> Scope: replace the smooth realistic meadow with a stylized low-poly diorama.
> Locked decisions: third-person follow camera at a high pitch, islet terrain with one short
> dry-stone wall, soft sunset key light, post-processing, clouds. No creatures.

---

## Review of sections 2.7–9

| Section | What runs in the current build |
| --- | --- |
| 2.7 Clouds | Two drifting five-octave noise layers form flat-toned cloud banks. The coverage control is 0.35. Directional shading warms the underside and lights the sun-facing rim. Depth fog affects the sky by 8%. |
| 3 Sunset | One 14° key, cool ambient fill, sky reflections and depth fog. The art pass kept a 0.78° angular diameter to avoid speckling on the sand. Key energy is 2.25 and fill energy is 0.59. |
| 4 Post-processing | Filmic tonemapping at 0.90 exposure and white point 2.4, soft-light glow, then one fullscreen pass for the vignette, tint and blue-noise dither. |
| 5 Camera | A 50° pitch, 9 m distance, 28° field of view and critically damped follow rate of 8 per second are set in render.json. Walking preserves yaw and the mouse controls orbit. |
| 6 Review tools | Ten fixed views include an upward-facing cloud camera. The Python tools generate matched before/after panels, an amplified difference, an optional reference panel and per-shot measurements. |
| 7 Structure | The scene entry owns both configurations. The environment builder and sunset rig have separate responsibilities. The original meadow remains runnable with its own assets. |
| 8–9 Work order and art decisions | The recorded rounds cover the stone tool, model revisions, blockout, dressing and rendering. The islet has one wall, pale flower heads and frozen animation phases for reviews. |

The cloud view originally rendered as a tan field. The revised view shows blue-grey banks and peach sunlit edges. In the rebuilt pack, the slime walked 0.96 m sideways and 1.02 m inland, jumped 0.70 m and landed. Its centre stayed in frame during both walks and the jump. Restart restored the beach spawn. [Cloud, beach and reef comparison](../diorama-reviews/2026-12-09-clouds-and-grade/clouds-and-coast.png)

The beach camera recorded 89 draw calls and a 1.72 ms mean capture interval. Reef depth span was 0.318 and foam contrast was 0.135. Beach median luma, clipping, saturation and three of the four reference deltas met their targets. Hue-histogram distance increased from 0.63 to 0.70 against a target below 0.35. Dark-pixel hue (156°), green coverage (17.2%) and edge density (0.027) remain below their beach targets. [Beach and reference](../diorama-reviews/2026-12-09-clouds-and-grade/beach-reference.png) · [Ten-view measurements](../diorama-reviews/2026-12-09-clouds-and-grade/metrics.json)

## Earlier playable build and review

Press **F5** in Godot 4.7.2 to start on the beach, or run [Play-Islet.cmd](../build/Play-Islet.cmd) with the exported pack beside it. WASD moves the slime, Space jumps, the mouse orbits the camera, Esc releases the pointer, and R returns to the spawn point.

The stone turntable and fixed-camera capture tools came first. The playable scene uses procedural meshes for fractured stones, the dry-stone wall, grass blades and flowering tufts, folded palm leaflets, shells and submerged shelves. The island uses triangulated rings with collision built from the terrain mesh. Its open sand route connects the spawn to the palm and the reef. The original design and proposed file layout follow below.

The [matched-camera comparison](../diorama-reviews/2026-12-09-final-islet/art-comparison.png) records how the planting and shoreline changed at three distances. The [reference comparison](../diorama-reviews/2026-12-09-final-islet/reference-comparison.png) pairs the original image with the finished beach. Three independent repeat captures of the hero, beach and reef produced byte-identical PNGs.

The [gameplay recording](../diorama-reviews/2026-12-09-final-islet/gameplay.mp4) uses the exported pack. The movement check covered 1.58 m across the beach, 2.03 m inland, a 0.75 m jump, landing and restart. The slime stayed in the camera frustum throughout the measured route.

The beach had 89 draw calls and zero clipped highlights or shadows. The nine fixed-camera views averaged 1.30–1.85 ms per frame on an RTX 3060 Ti. These timings measure the capture viewport. The beach is brighter and less saturated than the reference, with a hue-histogram distance of 0.63 against the 0.35 target. The exposed sand and olive cover are especially visible in the side-by-side image. See the [per-view measurements](../diorama-reviews/2026-12-09-final-islet/metrics.json).

To reproduce the captures and comparison from the project root with Godot on PATH:

```powershell
godot --path . --script res://tools/shoot.gd -- final_islet
python tools/compare_islet.py screenshots/islet/bare_beach screenshots/islet/final_islet docs/diorama-reviews/2026-12-09-final-islet/art-comparison.png --shots beach hero islet_overview
python tools/measure_islet.py screenshots/islet/final_islet docs/diorama-reviews/2026-12-09-final-islet/metrics.json --reference ref.png
godot --headless --path . --export-pack Islet build/Slime-Islet.pck
```

---

## 0. Style contract (what "done" means)

Five rules. A render that breaks any of them is wrong no matter how much detail it has.

| # | Rule | How it is checked |
| --- | --- | --- |
| 1 | The shore has a clean contour and stones have readable planes at play distance | Neutral-lit silhouette and profile views, followed by the hero shot |
| 2 | Terrain colour follows height and slope | Inspect the wet sand, dry sand and grass bands in an unlit terrain shot |
| 3 | Warm key from low sun, cool sky fill; shadows are soft and blue-shifted | 6.1 `shadow_hue_deg` |
| 4 | Water is depth-tinted in three steps, with a foam line at the shore | 6.1 `water_*` samples |
| 5 | Grass patches leave open sand between them. Blade shape, density and realism are art choices | Inspect the patch edge up close and the gaps from the play camera |

Reference for tone: 04/08 "Dawn" — pink-cream sand, teal water going deep blue, olive
grass tufts, single warm key, no visible sun disc, no hard black anywhere.

---

## 1. What is being thrown away

| Existing | Why it cannot stay |
| --- | --- |
| `terrain_field.gd` 320x320 smooth heightfield, interpolated normals | Guaranteed mush; faceting is impossible |
| 45 000-instance continuous sward | The reference grows in clumps, not turf |
| Terrace + full-length retaining wall | The reference is a sandbar, not a cliff top |
| `terrain_blend.gdshader` noise mixing | Palette discipline requires height bands |
| Volumetric fog, high-contrast AgX | Sunset is soft; contrast fights the pastel palette |

Keep the generator/JSON architecture and build on the screenshot harness. Review existing
tuft, rock and flower meshes as candidates. Author replacements in Blender or in the
procedural generators according to which gives better control of the form.

---

## 2. Scene systems

### 2.1 Terrain

- World 64 x 64 m, grid 1.0 m, ~8 k faces.
- Height: island dome + radial falloff + three noise octaves. Seabed at -2.0, ridge at +2.2.
- One normal per face. Vertices are not shared; write the face normal before committing.
- Vertex colour is computed in GDScript from **height and slope**, nothing else:

```
y <  -0.20                        seabed sand      #8FA98F tinted blue
-0.20 .. 0.25                      wet sand        #A87A50
 0.25 .. 0.45                      dry sand        #F0DCB4
 0.45 .. 0.90                      sand->grass     blend
 y >  0.90 and slope < 30 deg      grass           #6E8F3C
 slope > 40 deg                    rock            #8A8578
```

Transitions are 0.10–0.15 m wide `smoothstep`, not noise. The wet-sand band therefore
survives even if the water is disabled.

- Collision: `HeightMapShape3D` at the same 1 m resolution.

### 2.2 Water

- Plane at y = 0, 64 x 64 m, subdivided 64 x 64 for gentle vertex swell.
- `terrain_field.gd` bakes `height_at` into a 512 x 512 single-channel `Image` in
  `build()`. The water shader samples it at world XZ and derives:

```
depth   = -terrain_y                     (0 at the shoreline)
shallow #59BEB8   mid #2A738C   deep #0F3859
alpha   = smoothstep(0.0, 3.0, depth) * 0.85
foam    = 1.0 - smoothstep(0.0, 0.25, depth)   x scrolling noise threshold
```

- Normal detail: two scrolling noise layers, amplitude falls off with depth.
- Because water is alpha-blended depth-tinted, submerged rocks and sand are tinted
  automatically. No separate underwater pass.

### 2.3 Wet sand

Already covered by the terrain height bands. Water and sand never need to agree on a
shader: both read the same water level 0.0 and their own geometry.

### 2.4 Grass clumps

- Trial the existing 6-blade tuft beside a more natural variant. Judge blade taper and
  lean up close, then judge the shape of the whole patch against exposed sand from the play camera.
- Distribution: low-frequency noise threshold, height 0.55–2.40, slope < 30 deg.
- Target ~2000 tufts (12 k blades) — cheaper than the current 45 k.
- Density halves within 1 m of the shoreline; a handful of stray tufts on the sand.
- Colour: two-stop gradient plus per-tuft brightness, four hues maximum.

### 2.5 Rocks and reef

- Review the seeded shore slab in neutral light. Look for a broad crown, chipped edges,
  variation in the exposed ledge and distinct silhouettes where stones overlap.
- Reef: clusters of 3–7 stones at depth 0.3–1.5 m, placed by cluster, never uniformly.
- Land: 3–5 single stones on the island, 40 % buried.

### 2.6 Short dry-stone wall

- One segment, 8–10 m, following the `y ~= 1.0` contour on one side of the island.
- Three courses, stone width 0.30–0.50 m, both ends break off and sink into the sand.
- Reuses the existing course-stacking code with a shorter extent and no full loop.

### 2.7 Clouds

- Custom `Sky` shader, not billboards. Billboards need alpha sorting and read as stickers
  at this pitch.
- FBM noise, 5 octaves, thresholded hard into flat-toned masses so the clouds keep the
  faceted language. Bottom lit `#FFC9A0`, top `#8EA6C8`, sun-ward edge lifts to `#FFE6C8`.
- Coverage 0.35, two layers scrolling at different speeds, no self-shadow.
- The sky exists mainly to give the water a reflection and a horizon tint. It should not
  dominate the frame.

---

## 3. Lighting — soft sunset

One key, one fill, nothing else.

| Item | Value | Note |
| --- | --- | --- |
| Sun colour | `#FFB877` | warm, slightly desaturated |
| Sun elevation | 10–14 deg | long shadows, but no sun disc in frame |
| Sun energy | 2.0 | |
| `light_angular_distance` | 3.5 deg | this is what makes the shadows soft |
| `shadow_blur` | 1.5 | second softness control |
| Shadow bias | 1.0 | low sun needs less bias than the old top light |
| Ambient source | colour `#7C93B8`, energy 0.60 | cool fill, never black |
| Ambient reflection | sky | water picks up the sunset |
| Fog | depth fog, colour `#FFD3A8`, density 0.004 | aerial warmth, no volumetric fog |

Hard rules: no `volumetric_fog`, no second directional light, no shadow-casting flashes.
Soft sunset means one broad key and a cool bounce, not a light show.

---

## 4. Post-processing

Order matters: tonemap in `Environment`, then one fullscreen pass.

| Stage | Setting | Value |
| --- | --- | --- |
| Tonemap | Filmic | `tonemap_white` 2.4 |
| Exposure | | 1.0 |
| Glow | threshold / intensity | 1.30 / 0.18 (only the water sparkle) |
| Glow blend | softlight | keeps highlights from blooming white |
| Saturation | | 0.94 |
| Contrast | | 1.03 |
| SSAO | | off (faceting does the work) |
| SSIL / SSR | | off |
| Depth of field | | off (diorama reads as a model, not a photo) |

Fullscreen pass, `assets/shaders/post.gdshader` on a `ColorRect` in a `CanvasLayer`:

```
vignette        0.35, start radius 0.65
shadow tint     #2E3A52 at 8 %, screen blend, weighted by luma
highlight tint  #FFD9A8 at 6 %
dither          +-1/255 blue-noise, kills gradient banding on the sky
```

Keep it one pass. If a look needs two, it belongs in the shaders upstream.

---

## 5. Camera

- Third-person follow, retained for slime play, but the default framing is diorama-like.
- Pitch 50 deg, distance 9 m, FOV 28. Narrow FOV at distance compresses depth and
  approximates the orthographic read of the reference without losing parallax.
- Follow smoothing: 8 m/s critically damped, no rotation follow — the rig keeps its yaw so
  the composition stays stable while the player moves.
- All four values live in `render.json` under `camera`, never in code. Framing is a
  presentation decision, so it sits with the light, not with the terrain.

---

## 6. Screenshot / compare / iterate tool

Build the asset preview before changing geometry. Start with shore stones. After the asset
loop works, extend the meadow capture for terrain, water and full-scene review.

The first tool is `tools/stone_preview.gd`. Run the following from the project root
with the Godot executable on PATH (or use its absolute path):

```powershell
Godot_v4.7.2-stable_mono_win64_console.exe --path . --script res://tools/stone_preview.gd -- revision-name
```

It writes `screenshots/stones/revision-name.png`. The four panels show the reef detail
from `ref.png`, the model in three-quarter view, its side profile, and a three-stone group.
The last panel is a native-pixel crop from the planned 1280 × 720 camera at 9 m, 50° pitch
and 28° FOV. Geometry rounds use fixed seeds, light, floor and cameras. Later, test the
same group on the actual seabed with the production water material.

#### Stone review, 2026-12-09

The first shelf lowered the silhouette but left an even bevel around the crown. The second
revision tapers that ledge into one flank and breaks the opposite top plane. The three
models are shown under the same light at the same three camera positions.
[Stone model comparison](../diorama-reviews/2026-12-09-shore-stones/stone-model-comparison.png)

The meadow seed (12345) had no fully submerged stone. For the water check,
`tools/stone_water_check.gd` places the preview group (seed 824) on the meadow seabed and
captures it twice with the production water hidden and visible. The highest crown sits
0.23 m below the surface. All three silhouettes remain distinct, but the water reduces
the contrast of the thin ledges. Recheck these edges when the depth-tinted water and
production reef placement are ready.
[Shallow-water comparison](../diorama-reviews/2026-12-09-shore-stones/stone-water-comparison.png)

#### Islet composition review, 2026-12-09

Open `scenes/islet_graybox.tscn` for the sand point, grass patches, palm, short wall
and two reef groups. Its two review positions use the 9 m distance, 50° pitch and 28°
FOV in `data/render.json`. They are fixed samples of the planned follow-camera framing.

In the first blockout the palm crown crossed the upper edge in both shots and the reef
groups lined up along the shore. Moving a smaller palm inland brought its crown into
both frames. Separating the reef groups left open water between them in the hero shot.
The second position shows the wall end and the open sand beside the grass. Grass, fronds
and wall blocks are provisional meshes for the next asset review.
[View the two-position comparison](../diorama-reviews/2026-12-09-islet-graybox/composition-comparison.png)

Run the following from the project root to capture the scene and compare a revision
against an earlier capture. Each output folder includes its camera manifest. The comparison
tool checks that both runs used the same shots and camera settings.

```powershell
Godot_v4.7.2-stable_mono_win64_console.exe --path . --script res://tools/shoot.gd -- new_revision hero along_shore
python tools/compare_islet.py screenshots/islet/composition screenshots/islet/new_revision screenshots/islet/review.png
```

#### Grass, palm and wall review, 2026-12-09

The procedural grass now has folded, tapered blades growing from darker roots. The
palm has arching ribs with paired leaflets. The wall uses variable-width stones with
chipped edges and staggered joints. The five-view comparison holds lighting and cameras
fixed for the three detail shots and the two shore views. A second foliage pass
darkened the grass tips and filled gaps in the palm crown.
[Five-view asset comparison](../diorama-reviews/2026-12-09-islet-assets/asset-comparison.png)

Open `scenes/islet.tscn` and run the scene to play. It uses the same generator as the
fixed-camera review scene, plus the slime and its follow camera. A rendered 50-frame
walk moved 1.77 m to the right and kept the slime center inside the camera frustum in
every frame. The center ended 0.27 m above the terrain. Water, sunset lighting and
post-processing are still scheduled for step 5.
[Gameplay frame at the shoreline](../diorama-reviews/2026-12-09-islet-assets/playable.png)

#### Water and sunset review, 2026-12-09

The islet now bakes its seabed elevation into a 512 × 512 floating-point texture.
The water uses it for shallow-to-deep tint, swell and a broken foam line. A single
14° key casts the palm shadow across the sand. A cool fill and a reflected cloud
sky light the reef. Filmic tonemapping and the final screen grade soften highlights.
The two reef groups remain visible. The reference has more small-scale variation
in the seabed and a narrower palm silhouette.
[Reference and hero view](../diorama-reviews/2026-12-09-islet-sunset/reference-comparison.png)

Each comparison uses the same three cameras. The first shows the water treatment
under the original light. The second adds sunset, grading and reduced shallow-water
specular reflection. Three repeated final captures matched byte-for-byte. Water
and clouds animate during play and use fixed phases in review mode.
[Water comparison](../diorama-reviews/2026-12-09-islet-sunset/water-comparison.png) ·
[Sunset comparison](../diorama-reviews/2026-12-09-islet-sunset/sunset-comparison.png)

At 1280 × 720, hero median luma was 0.541 with zero pixels outside the 0.02–0.98
luma limits. The reef transect measured 0.232 depth span and 0.112 foam contrast.
The reef close-up averaged 0.255 saturation, below the 0.30 whole-scene target.
Mean frame intervals over 60 rendered frames ranged from 1.72 to 2.03 ms in the
uncapped capture viewport on an RTX 3060 Ti. The separate gameplay walk moved
1.77 m with the slime in frame throughout.
[Per-shot metrics](../diorama-reviews/2026-12-09-islet-sunset/metrics.json) ·
[Gameplay frame](../diorama-reviews/2026-12-09-islet-sunset/playable.png)

#### Seabed model review, 2026-12-09

Seven low outcrops occupy the sand around the two larger reef groups. The first
meshes had similar oval outlines. The revised shelves split along irregular seams,
dip into the sand at their ends, and carry small stone fragments and eelgrass in
local groups. The hero, reef and new seabed-detail cameras held position across
the comparison. The water shader, lighting and grading were held fixed.
[Before and after](../diorama-reviews/2026-12-09-seabed/seabed-comparison.png) ·
[Full-size detail](../diorama-reviews/2026-12-09-seabed/detail.png)

The rock and plant geometry use two batched meshes. At 1280 × 720 the hero
capture used 51 draw calls, up from 47. Foam contrast on the fixed reef sample
was 0.113. Its depth-span reading now also includes seabed detail in the water
column. The gameplay walk moved 1.77 m with the slime in frame for all 50 frames.
[Capture metrics](../diorama-reviews/2026-12-09-seabed/metrics.json) ·
[Gameplay view](../diorama-reviews/2026-12-09-seabed/playable.png)

### 6.1 Capture and comparison tools

Run the Godot commands in a graphical session from the project root. The capture tool writes PNGs, a camera manifest and render counters under `screenshots/islet/<label>/`. The Python tools operate on those saved files.

```powershell
godot --path . --script res://tools/shoot.gd -- my_review cloud_bank beach reef
python tools/compare_islet.py screenshots/islet/before_cloud_review screenshots/islet/my_review screenshots/islet/my_review/compare.png --shots cloud_bank beach reef --diff
python tools/compare_islet.py screenshots/islet/before_cloud_review screenshots/islet/my_review screenshots/islet/my_review/reference.png --shots beach --reference ref.png
python tools/measure_islet.py screenshots/islet/my_review screenshots/islet/my_review/metrics.json --reference ref.png
```

### 6.2 Capture contract

1. Load the fixed-camera islet into its own 1280 × 720 SubViewport, disable vsync and freeze the cloud and water phases.
2. Apply each requested camera preset from `data/render.json`. With no shot names the tool captures all ten views.
3. Wait 30 process frames, time 60 rendered frames, then read the texture after the next draw.
4. Save each PNG, `shots.json` and `render_metrics.json`. The comparison tool checks the camera manifests before comparing revisions. The difference panel amplifies absolute RGB differences fourfold.
5. Use the beach for whole-scene colour targets and the calibrated reef transect for foam and depth. The cloud camera is a diagnostic view of the sky. The art reference has a different composition, so it gets a separate comparison panel.

### 6.3 Metrics — cheap, objective, and each one mapped to a rule

| Key | Computation | Target | Rule |
| --- | --- | --- | --- |
| `luma_p50` | median of 0.2126R+0.7152G+0.0722B | 0.42–0.62 | overall exposure |
| `clip_high` | share of pixels with luma > 0.98 | < 0.005 | no blown clouds or sand |
| `clip_low` | share of pixels with luma < 0.02 | < 0.02 | no crushed shadow |
| `saturation_mean` | mean of (max-min)/max | 0.30–0.45 | pastel, not neon |
| `shadow_hue_deg` | mean hue of pixels with luma < 0.25 | 190–260 | blue-shifted shadow |
| `unique_colors_5bit` | unique quantised RGB | < 3000 | limited palette |
| `top8_hue_share` | share of pixels in the 8 commonest 15-deg hue bins | > 0.65 | palette discipline |
| `edge_density` | mean Sobel magnitude / 4 | 0.04–0.10 | faceted but not noisy |
| `green_share` | share of pixels with hue 70–150 | 0.20–0.40 | grass is not the whole frame |
| `sand_share` | hue 20–55, sat < 0.45 | 0.20–0.45 | beach is present |
| `blue_share` | hue 175–250, sat > 0.15 | 0.10–0.30 | water is present |
| `water_depth_span` | luma along a vertical transect across the shoreline: max-min | > 0.10 | depth tint works |
| `foam_contrast` | local contrast in a 24 px band at the detected shoreline | > 0.06 | foam line exists |
| `frame_ms` | mean over 60 frames | < 12.0 | perf |
| `draw_calls` | `Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME` | < 120 | batching held |
| `primitives` | `RENDER_TOTAL_PRIMITIVES_IN_FRAME` | < 900 k | budget |

`measure_islet.py --reference ref.png` adds the following reference-delta columns.

| Key | Computation | Target |
| --- | --- | --- |
| `delta_luma` | mean abs diff of per-channel means | < 0.10 |
| `delta_hue_hist` | L1 distance of normalised 24-bin hue histograms | < 0.35 |
| `delta_sat` | abs difference of `saturation_mean` | < 0.08 |
| `delta_edge` | abs difference of `edge_density` | < 0.03 |

`delta_*` numbers are proxies for "does it read like the reference", not ground truth. The
eye is still the judge; the numbers only say *which* axis is off.

### 6.4 Iteration loop

One round tests one visible defect. Choose the source that controls it. Change the
Blender model or procedural mesh for silhouette, the placement generator for repetition
or intersections, the material for surface response, or JSON for an exposed parameter.

```
1. Capture the baseline at the scale where the defect is visible and at play distance.
2. Describe the defect and choose a source edit that can change it.
3. Rebuild and capture with the same seed, transforms, camera and light.
4. Compare both scales. Record which change is visible and which defects remain.
5. Keep, revise or revert the candidate. Use the scene metrics for the properties they measure.
```

Reporting format, no adjectives:

```
ROUND 3
file: render.json
changed: light.elevation_deg 17 -> 11 ; post.tonemap_white 4.0 -> 2.4
before: luma_p50 0.71  clip_high 0.041  edge_density 0.12
after:  luma_p50 0.58  clip_high 0.004  edge_density 0.10
verdict: exposure fixed, framing unchanged
```

Review fixtures may use explicit placements so overlapping forms can be reproduced.
Keep production asset changes in the sources used by the scene. Keep metric thresholds
stable across a comparison and attach both images when reporting a visual improvement.

### 6.5 Known limits, stated up front

- `frame_ms` in a `SubViewport` is not the in-game frame time; it is comparable between
  rounds, not absolute.
- Hue/saturation metrics are global; a single bright flower can move `top8_hue_share`.
  Read them next to the image, not instead of it.
- `edge_density` cannot tell clean facets from aliasing. Inspect the matched-camera difference panel and the full-resolution PNG for stair-stepping.

---

## 7. File layout

The playable and fixed-camera scenes both enter through `scripts/gen/islet.gd`. It loads the two JSON files, builds the island through `scripts/env/islet_graybox.gd`, then configures `scripts/render/islet_sunset.gd`. The environment builder owns the seabed depth bake and the water shader. The sunset rig owns the sky, light and fullscreen grade. The earlier meadow still uses its original generator, data and shaders.

The tables below preserve the initial migration proposal. They document the design history. The paths above and the commands in §6.1 are the current implementation.


### 7.1 Layout

Two folders, split by question: `env/` answers "what is in the world", `render/` answers
"how the frame looks". Each side has its own JSON, so a lighting round cannot touch terrain.

```
data/
  env.json                island, bands, water, grass, flowers, rocks, wall
  render.json             sun, ambient, sky/clouds, fog, tonemap, glow, post, camera, shots

scripts/
  gen/
    gen_scene.gd          orchestrator: loads both JSON files, builds env then render
  env/
    terrain_field.gd      island height, flat normals, vertex bands, depth bake
    water.gd              water plane, consumes the depth bake
    vegetation.gd         grass clumps, flowers
    props.gd              land rocks, reef clusters, palms
    stone_wall.gd         one short contour segment (was terrace_wall.gd)
  render/
    sun_rig.gd            DirectionalLight3D: sunset key, soft shadows
    sky.gd                Sky + cloud shader material, frozen cloud time for captures
    world_env.gd          Environment: ambient, depth fog, tonemap, glow, adjustments
    post_layer.gd         CanvasLayer + ColorRect fullscreen pass

assets/shaders/
  env/                    terrain_flat, water, grass, flower
  render/                 sky, post

tools/                    shoot.gd, metrics.gd, compare.gd, refs/, out/
```

### 7.2 Proposed dependency rule

- `env/` never references `render/`, and `render/` never references `env/`.
- `gen_scene.gd` is the only file that loads both.
- The one data flow across the line is the water depth bake, and it stays inside `env/`
  (`terrain_field.gd` to `water.gd`). Water picks up the sunset through the scene's
  `Environment` reflection, not through a direct reference.
- `render.json` owns the camera because framing is a presentation decision. Gameplay follow
  logic stays in `scripts/camera_follow.gd`; it only reads pitch, distance and FOV.

### 7.3 Originally proposed moves

| File | Action |
| --- | --- |
| `data/scene_gen.json` | split into `data/env.json` and `data/render.json`, then delete |
| `scripts/gen/terrain_field.gd` | move to `scripts/env/`, rewrite |
| `scripts/gen/vegetation.gd` | move to `scripts/env/`, grass to clumps, flowers rescaled |
| `scripts/gen/props.gd` | move to `scripts/env/`, add reef clusters |
| `scripts/gen/terrace_wall.gd` | move to `scripts/env/stone_wall.gd`, one short segment |
| `scripts/env/water.gd` | new |
| `scripts/render/sun_rig.gd`, `sky.gd`, `world_env.gd`, `post_layer.gd` | new, light/env code pulled out of `gen_scene.gd` |
| `scripts/gen/gen_scene.gd` | shrink to orchestration only |
| `assets/shaders/grass.gdshader`, `flower.gdshader` | move to `assets/shaders/env/` |
| `assets/shaders/env/terrain_flat.gdshader`, `water.gdshader` | new |
| `assets/shaders/render/sky.gdshader`, `post.gdshader` | new |
| `assets/shaders/terrain_blend.gdshader` | delete |
| `tools/shoot.gd`, `tools/metrics.gd`, `tools/compare.gd` | new |
| `tests/shoot_scene.gd` | delete, superseded by `tools/shoot.gd` |

Move files inside the Godot editor or move the `.uid` file alongside, otherwise `preload`
paths and UIDs break.

---

## 8. Order of work

| Step | Content | Passes when |
| --- | --- | --- |
| 1 | Prove the stone preview tool on the existing mesh | Repeating a labeled capture gives matching views. A model edit shows up under the same cameras. |
| 2 | Iterate the shore stone, then a small group | Profile reads low and fractured. Overlapping stones can be distinguished at play distance. |
| 3 | Build the scene capture tools and graybox the islet, sand point, grass patches, palm, reef and short wall | The shore contour and open beach read from the hero shot and a second follow-camera position. |
| 4 | Review grass, palm and wall meshes; assemble the accepted assets | Close-ups show intentional shapes. Their silhouettes and spacing still read in the playable scene. |
| 5 | Integrate water and depth bake, then sunset, clouds and post-processing | Reef shapes survive the water material. Check foam, depth, exposure, clipping and frame cost on the final shots. |

---

## 9. Art decisions in the playable build

- One short dry-stone wall marks the inland edge of the beach. The sandy point remains open.
- The fixed-camera review freezes animation time so silhouettes and lighting can be compared across revisions. The playable scene animates the water and sky.
- Pale flower heads rise above the denser dune grass. The beach view shows their spacing, and the grass detail view shows the individual stems.
