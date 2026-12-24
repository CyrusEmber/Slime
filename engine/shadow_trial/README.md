# Directional shadow trial

Run `./engine/shadow_trial/run.ps1` from the repository root with the prepared
Windows 4.7.2 player build, SCons cache, MSVC, uv and project capture dependencies.
The runner copies the build tree into the project scratch area, applies the
overlay there, links an isolated executable and launches a hidden capture.
Allow space for a second build tree and about 2 GB of raw frames.
Installed binaries, project defaults and source under engine/.build stay untouched.

Each run writes a new folder under screenshots/review. To assemble the 1:1
comparison and verify measurements, use Python with NumPy and Pillow.

```powershell
$ffmpeg = uv run --no-project --with imageio-ffmpeg --python 3.12 python -B -c "import imageio_ffmpeg as f; print(f.get_ffmpeg_exe())"
python -B engine/shadow_trial/compare.py screenshots/review/<run> $ffmpeg
```

| Folder | SLIME_SUN_TRIAL | Algorithm |
| --- | --- | --- |
| v1 | 0 | Godot PCSS baseline within the test build |
| v2 | 1 | Center-weighted blocker search with nearest depth, radial bias and bounded directional penumbra |
| v3 | 2 | Original PCSS with varying sample rotation, edge-aware quad filtering and reprojected shadow history |
| v4 | 3 | Both changes |

The directional PCSS experiment takes inspiration from the
[Unity shader library](https://github.com/Unity-Technologies/Graphics/blob/master/Packages/com.unity.render-pipelines.core/ShaderLibrary/Shadow/PCSS.hlsl).
Its offsets and reverse-Z bias are specific to this trial.
Mode -1 captures a single 128-tap version of the baseline estimator to check
convergence. It is excluded from the timing comparison and cannot establish
physical ground truth.

The capture locks the receiver pose, uses the existing weather rig, finds a
noisy afternoon view, and tests at 1280 by 720 with MSAA 4x and TAA disabled.
Each mode uses eight blocker samples and up to eight filter samples per split.
The timed sections rotate mode order over four rounds. Each block discards
30 warm-up frames and records 30 viewport GPU times. Readback and video encoding
are outside the timed sections. The reported figure covers the viewport including
instrumentation. Hardware load, cache behavior and clocks can affect small deltas.

The close-up movies use the same four columns as the still comparison. One
orbits the frozen subject and the other advances the weather rig by 15 game
minutes in 90 frames. The detail metric measures the standard deviation of
luma minus a 5 by 5 box average in a 240 by 180 region. It includes edges and
highlights. Video differences include image motion and compression.

History is scoped to one viewport and the first directional light in single-view
Forward+. Two 32-bit buffers cost about 7 MiB at 720p. Each pixel stores one
depth, quantized normal and visibility. Reprojection assumes a stationary
receiver and rejects depth, normal and visibility mismatches. Overlapping
transparent surfaces compete for one sample. Moving soft-body vertices lack
previous positions in this experiment. Test deformation, disocclusion and
additional GPUs before considering integration.

## World-space radius experiment

Use `./engine/shadow_trial/run.ps1 -World` for the separate radius comparison.
The Python comparison command above also reads these runs. Run
`python -B engine/shadow_trial/test_world.py` to check the radius conversion
and all four cascade call sites in the pinned tree.

| Folder | Filter radius | Fixed inputs |
| --- | --- | --- |
| v1 | Stock PCSS | Stock search and rotation |
| v2 | World-space distance × tan(half diameter) × blur | Same |
| v3 | Receiver-normalized depth difference | Same |
| v4 | World-space distance × tan(full diameter) × blur | Same |

The shader converts the average blocker gap to world units using the
orthographic split depth. Godot supplies the tangent of the angular diameter.
The half-angle tangent is `t / (1 + sqrt(1 + t*t))`. The atlas scale converts
the final world radius to UV offsets. Search offsets retain the original
sign, radius and eight samples. No temporal buffers are allocated.

For an orthographic split of depth Z, the receiver distance from the light
near plane is Z × (1 − receiver). Multiplying this distance by the normalized
gap in v3 cancels that denominator, predicting a match with v4.
The old scheme 1 also changed the blocker search. Here v3 isolates its radius
calculation. Both 128-sample checks use the same camera and solar settings.
They measure convergence of the respective PCSS estimators. Neither accounts
for missing shadow-map layers or recovers blockers outside the shadow map.

## Solar disk reference at 17:12

Run `./engine/shadow_trial/run.ps1 -Rays` and then
`python -B engine/shadow_trial/check_rays.py screenshots/review/<run>`.
The test rejects a changed receiver pose or sun. The order is stock PCSS,
world-space half-angle, then a local direct-shadow reference. TAA stays off.
The movie pans around a stationary body with the same sun in all three views.

The reference uses shader ray intersections with opaque masonry and wood
BoxMesh instances exported from the live scene. The solar disk has a
0.5 degree angular diameter. The blur value remains 2 in the rig. An
independent CPU check also covers a disk twice as wide. Shading changes
only within 0.6 m of the receiver center. Background shading remains stock
in the ray view. Omitting other blockers gives an upper bound on visibility.
This test does not simulate indirect light, glass transport or full-scene GI.

Each still traces 128 rays per local fragment and 4096 for the 12 by 12
highlight at (658, 333). Motion uses 16. The three visibility measurements
are taken before opacity mixing. The local coordinates of each surface
sample, visibility and inverse instance transforms are saved in probe.bin.
The CPU verifies containment of a complete perpendicular disk section in
the six half-spaces of a solid with a 0.1 mm inset. A positive result
proves full occlusion independently of ray sampling. A negative result
alone would be inconclusive. Run `python -B engine/shadow_trial/test_rays.py`
for synthetic partial and total occlusion checks.

## Partial disk and adaptive filtering

Run `./engine/shadow_trial/run.ps1 -Edges`, then use the comparison command
above for that run. `python -B -m unittest discover -s engine/shadow_trial`
checks the variants, area strata, cascade mapping and cone bounds.

| Folder | Blocker search and filtering | Independent history |
| --- | --- | --- |
| v1 | B | Off |
| v2 | Adaptive B | Off |
| v3 | Adaptive B | On |
| v4 | B | On |

The adaptive search uses nearest depth at the center and eight offsets
concentrated near the receiver. Its maximum extent uses the same half-angle
as the final filter. At eight taps, mixed visibility triggers two more
rotated eight-tap sets. The squared radii occupy 24 equal-area strata.
All cases retain the same B formula, light settings and full-screen TAA off.
Independent history includes the edge-aware spatial pass and temporal phase.

The scan uses a Godot triangle BVH from visible shadow-casting mesh instances
and MultiMeshes. The 192 by 192 center patch stores pre-material sun visibility
at matching world positions, followed by a 64-ray estimate per point. The
partial mask excludes fully lit and fully shaded reference samples. Fine
error is the standard deviation of the visibility error minus its 5 by 5
local average on this mask. The grayscale comparison shows v1 through v4
and the ray reference. The ray estimator uses the solar disk without the
artistic blur multiplier. It approximates static mesh geometry and ignores
shader displacement, material cutouts and particles. Treat it as a local
reference. The accelerated solar sweep and camera orbit use the frozen
receiver. Neither validates deforming soft-body history.

Use `-HistoryCheck` for the follow-up. Columns 1 and 2 remain the
single-frame controls. Column 3 uses adaptive B plus history with dark
region rejection and quantization toward the current visibility. Column
4 uses adaptive B plus the previous history implementation. Compare
frames 0, 12, 24 and 36 in transition.png. In the 16:33 capture the
highlight goes behind the blocker. In frames 21 through 44 the reported
value is the median frame peak of a 35 by 30 pixel luma window.

## Live jump, compression and reversal

Use `./engine/shadow_trial/run.ps1 -Motion`. The two 1280 by 720 views
share the active World3D obtained via find_world_3d(). Both render at
60 simulation ticks per second with TAA off and sunlight fixed at 16:33.
The fixed camera pulls back to keep the jump and lateral sprint in frame.
v1 selects adaptive B. v2 adds the corrected independent sun history.
Camera bits 26 and 27 select the recording and mode. Bit 18 identifies
the gel in a diagnostic buffer. The capture checks for layer conflicts.

The controller receives a held jump, release, accelerated movement, a
direction reversal and release. The trajectory log contains the actual
soft-body center, bounds and projected center. The center 1024 by 640
diagnostic window stores nearest depth and gel identity together with
8-bit visibility immediately before and after temporal blending. Checks
reject missing gel, mismatched silhouettes, unmatched gel depth and
inactive filtering. GPU readbacks make this unsuitable for a timing test.

In history.csv, reveal means newly exposed background with valid shading
samples. Behind is its second frame. New is newly visible gel. A change
of at least 13 of 255 counts is just over five percentage points.
Repeated reveal counts pixels over this threshold on both consecutive
frames. Changes in shaded regions include genuine denoising. They do
not by themselves demonstrate a ghost. Compare the matched images and
the direction and persistence of the effect. No tracking of previous
soft-body vertex positions is added by the test.
