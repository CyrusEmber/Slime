# Forward+ optical trial

## Capture conditions

Godot 4.7.2, D3D12, RTX 3060 Ti. The generated play entry used 1920 × 1080
and a fixed 60 Hz clock. Local captures are under `screenshots/islet/`.
Compare `optics_base`, `optics_proto`, `optics_accept` and `optics_replay`.
The baseline includes the earlier waterline patch on top of 95fc939 and
concurrent island edits. The play probe intentionally fails on that baseline
because the airborne fire disappears when looking up.

## Decision

The lit deformed mesh already supplies the necessary colour and depth for
eyes, cargo, stone and the fire core. The prototype reproduced transmission
and lens overlap without rendering a second island. Keep this path and
evaluate round or fitted lenses and heat intervals at the current sample.
The first prototype fogged the eyes at the distance of the seabed. The
candidate attenuates their light to the curved front. Airborne filaments and
steam use one additional colour capture, shared by the view. The capture is
disabled when the camera is dry or the effects are hidden.

## Measurements

The central fire patch looking up had 0% warm coverage in the baseline and
100% in the candidate. Looking down it changed from 0% to 81.5%. Grazing
coverage was 0%. Dry coverage remained 86.6%. The frozen visibility pair
changed 5,572 sampled pixels with the lens in front and zero behind.

At a fixed body pose 2.62 m below datum, disabling distortion gave a reference
for the mean absolute RGB difference. The 20% field measured 0.0257 and the
full field 0.0655. The lateral control measured zero. Hiding just the bubble
emitter gave 0.0380 contrast above the body. The alternate clear material
measured 0.0669 against the same body with its lens removed. These are image
differences, not physical displacement measurements. The replay holds the
body still and samples every second frame. It covers a camera crossing and
an underwater orbit through lens overlap.

| Play view | GPU median ms | GPU p95 ms | Reported draw calls |
|---|---:|---:|---:|
| Air baseline | 4.68 | 5.14 | 39 |
| Air candidate | 4.87 | 5.26 | 40 |
| Overlap baseline | 4.86 | 5.31 | 245 |
| Overlap candidate | 4.78 | 5.16 | 251 |
| Transmission window | 4.72 | 5.12 | 22 |
| Sustained underwater heat | 5.40 | 5.83 | 46 |
| Six analytic inputs, two omitted | 4.96 | 5.43 | — |

The root viewport reported 24 timed frames after 12 warmup frames per case.
These samples do not isolate auxiliary viewport time. Reported process video
memory rose from 1,036,263,424 to 1,178,148,864 bytes across the run.
The PCG hero control used 64 draws in both runs, with 6.02 and 5.94 ms wall
time. The separate ten-view Crest probe found zero bright horizon leaks.

## Review fixes

The matched 1920 x 1080 run `optics_review_r8` compares a frozen frame
against zero surface refraction. Median horizontal silhouette displacement
was 30.5 px looking down, 16 px looking up near contact and 48.5 px looking
up with an air gap. Two consecutive disabled frames measured zero drift in
all three cases. The edge follows the red to blue transition of the pale
shell. The saturated core coverage checks remain separate.

The attachment view now draws opaque layer 1 for depth and clears its
colour before transparent drawing. A half-width blocker removed all 753
covered samples and retained 964 on the open side. The viewport reported
0.68 ms median and 0.68 ms p95 while updating. The main view reported
4.58 and 5.01 ms. Godot disables subsurface scattering in the transparent
capture. Only depth survives the opaque pass there.

Four bends are shared across the entire ray. In the six-input view one
projected centre exceeded the bend limit. The isolated lens measured
0.0085 contrast and the fifth overlapping lens retained eye contrast
of 0.0032. The main view measured 6.60 ms median and 7.86 ms p95 in this
case. Single cargo contrast in clear gel was 0.0267. The front and back
lens checks changed 5,572 and zero pixels respectively.

## Remaining review

Beyond 32 inputs, mesh lenses fall back to their ordinary materials and
heat is omitted. The overflow estimate samples projected centres. Deep
folds can diverge from fitted ellipsoids and the fire core approximates
amber scattering. Screen edges and disocclusion cannot recover missing
scene data. Gameplay-speed review, local light response and performance
acceptance remain open.
