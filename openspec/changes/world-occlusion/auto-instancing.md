# Kingdom static building parts • Forward+ experiment

Run `./tools/profile-building-instances.ps1 -Repeat` from the project root. Without `-Repeat` the launcher runs one A/B pair. This experiment changes the disposable play scene only.

## Scope

- A keeps the existing district MultiMeshes. B converts 9,647 static pieces from 54 source batches in Surface and Courtyard into separate MeshInstance3D nodes. Both keep 570 moving parts on the animated MultiMesh path. B rebinds their compacted slots. Paving, stairs, lamps, unique house meshes and gameplay objects are outside the conversion.
- Both modes already share one material per family (wood and masonry). B reuses those two ShaderMaterials, pools eight matching mesh shapes across both areas and passes color via `weather_tint` per instance. No material copies per tint. Sharing resources allows [Forward+ automatic instancing](https://docs.godotengine.org/en/stable/tutorials/performance/optimizing_3d_performance.html#use-automatic-instancing) but does not force a single draw per material across passes.
- Both use isolated user data with 262,144 global shader variable slots. The project default of 65,536 cannot accommodate 9,647 additional instance uniform blocks of 16 slots each. No shipped settings changed. Nodes increased from 15,650 to 25,275. Conversion time includes reading back existing buffers and is excluded from steady-state samples.
- 1920 × 1080, native occlusion enabled, play seed 2485, weather seed 5821, sunset preset at review hour 14. Fixed 60 Hz simulation step. No claim about live physics catch-up, night rendering or frame rate. The first two runs captured matching gate, street and courtyard clips after measurement under `性能调试/20261225-1526-auto-instance` (v1 A, v2 B).

## Measurements

Four fresh processes in A B B A order. Each warms up for 80 frames then visits gate, street, court, bridge and the reverse, with 40 settling and 90 measured frames per visit. Each mode contributes 360 frames per view. CPU and GPU are root viewport render timings in milliseconds. CPU excludes gameplay and is not whole-process CPU. Each visit uses the upper middle frame for timings. Tables use the median of four visit values for timings and arithmetic means for counts, then weight all four views equally. Draws and primitives are whole-frame counters including other scene objects. Main and shadow draws are separate root viewport counters.

### All visits

| View | CPU A → B | GPU A → B | Draws A → B | Primitives A → B | Main A → B | Shadow A → B |
| --- | --- | --- | --- | --- | --- | --- |
| Gate | 2.017 → 3.430 | 8.600 → 8.106 | 645.2 → 836.6 | 7310733 → 6736713 | 271.5 → 274.6 | 350.7 → 539.0 |
| Street | 1.877 → 2.345 | 7.423 → 6.545 | 429.0 → 512.6 | 3833176 → 3534723 | 213.0 → 214.3 | 193.0 → 275.3 |
| Court | 1.481 → 1.931 | 5.718 → 5.469 | 278.4 → 292.4 | 3639884 → 3318259 | 92.0 → 80.0 | 163.3 → 189.3 |
| Bridge | 1.776 → 3.324 | 12.504 → 7.146 | 527.0 → 580.2 | 3914879 → 3750338 | 290.0 → 291.0 | 214.0 → 266.2 |
| Mean | 1.788 → 2.757 | 8.561 → 6.816 | 469.9 → 555.4 | 4674668 → 4335008 | 216.6 → 215.0 | 230.3 → 317.4 |

### Sensitivity check using the final B/A pair

| View | CPU A → B | GPU A → B | Draws A → B | Primitives A → B | Main A → B | Shadow A → B |
| --- | --- | --- | --- | --- | --- | --- |
| Gate | 1.819 → 3.430 | 8.436 → 8.171 | 645.2 → 836.6 | 7310732 → 6736713 | 271.5 → 274.6 | 350.7 → 539.0 |
| Street | 1.500 → 2.269 | 6.797 → 6.749 | 429.0 → 512.6 | 3833175 → 3534723 | 213.0 → 214.3 | 193.0 → 275.3 |
| Court | 1.200 → 1.954 | 5.638 → 5.473 | 278.4 → 292.4 | 3639884 → 3318259 | 92.0 → 80.0 | 163.3 → 189.3 |
| Bridge | 1.401 → 3.374 | 7.344 → 7.314 | 527.0 → 580.2 | 3914878 → 3750338 | 290.0 → 291.0 | 214.0 → 266.2 |
| Mean | 1.480 → 2.757 | 7.054 → 6.927 | 469.9 → 555.4 | 4674667 → 4335008 | 216.6 → 215.0 | 230.3 → 317.4 |

The first A gate visits measured 36.736 and 8.683 ms on the GPU for almost the same submitted work. Both first A bridge visits exceeded 17 ms versus 7.415 and 7.273 in the repeat. The source of the timing variation is unknown. The apparent 20.4% GPU saving across all runs drops to 1.8% for the final reversed pair. This pair is a sensitivity check only. Mean frame interval changes direction too (18.15 → 15.98 ms overall, 15.03 → 16.40 ms in the final pair).

Keep the district path. B submits 7.3% fewer primitives but increases CPU rendering time in every view. Main draws average 1.6 fewer and shadow draws average 87.2 more, explaining the net increase of 85.6 draws. The gate alone adds 188.3 shadow draws. A follow-up could isolate shadow submission there before considering any change to production.

### Per-visit readings in process order

```text
COUNT capacity=262144
MODE auto=false method=forward_plus
COUNT batches=54 static=9647 moving=570 meshes=8 materials=2 setup_ms=71.391
COUNT nodes=15650
COLUMNS view frame_ms p95_ms render_cpu_ms gpu_ms draws primitives main_draws shadow_draws
DATA gate 39.967 42.463 2.698 36.736 647.6 7323580 272.0 352.6
DATA street 34.577 38.780 2.073 31.823 430.0 3835520 214.0 193.0
DATA court 22.285 26.144 1.830 9.600 278.0 3639726 92.0 163.0
DATA bridge 29.105 32.611 2.722 25.149 527.0 3914880 290.0 214.0
DATA bridge 22.012 26.237 2.117 17.593 527.0 3914880 290.0 214.0
DATA court 20.209 24.678 1.737 5.792 278.7 3640041 92.0 163.7
DATA street 21.095 24.718 2.367 8.043 428.0 3830832 212.0 193.0
DATA gate 17.861 22.555 2.056 8.683 642.8 7297886 271.0 348.8
COUNT capacity=262144
MODE auto=true method=forward_plus
COUNT batches=54 static=9647 moving=570 meshes=8 materials=2 setup_ms=1072.026
COUNT nodes=25275
COLUMNS view frame_ms p95_ms render_cpu_ms gpu_ms draws primitives main_draws shadow_draws
DATA gate 18.468 24.017 3.815 8.076 841.0 6738258 274.8 543.2
DATA street 14.957 18.775 2.314 6.553 514.4 3537066 215.7 275.7
DATA court 14.122 20.835 1.910 5.467 292.0 3318102 80.0 189.0
DATA bridge 18.400 22.447 3.418 7.140 579.5 3750338 291.0 265.5
DATA bridge 16.689 21.815 3.093 7.139 580.9 3750338 291.0 266.9
DATA court 13.426 16.881 1.867 5.468 292.7 3318417 80.0 189.7
DATA street 13.951 18.268 2.375 6.537 510.8 3532378 213.0 274.8
DATA gate 14.245 20.057 3.100 8.118 832.2 6735169 274.5 534.7
COUNT capacity=262144
MODE auto=true method=forward_plus
COUNT batches=54 static=9647 moving=570 meshes=8 materials=2 setup_ms=1124.236
COUNT nodes=25275
COLUMNS view frame_ms p95_ms render_cpu_ms gpu_ms draws primitives main_draws shadow_draws
DATA gate 17.402 21.740 3.583 8.094 841.0 6738258 274.8 543.2
DATA street 16.478 19.893 2.425 6.961 514.4 3537066 215.7 275.7
DATA court 15.725 19.879 1.956 5.470 292.0 3318101 80.0 189.0
DATA bridge 19.457 26.291 3.520 7.477 579.5 3750338 291.0 265.5
DATA bridge 17.072 22.814 3.229 7.152 580.9 3750338 291.0 266.9
DATA court 15.592 18.668 1.953 5.476 292.7 3318417 80.0 189.7
DATA street 13.142 17.187 2.114 6.537 510.8 3532380 213.0 274.8
DATA gate 16.312 19.239 3.277 8.248 832.2 6735168 274.5 534.7
COUNT capacity=262144
MODE auto=false method=forward_plus
COUNT batches=54 static=9647 moving=570 meshes=8 materials=2 setup_ms=14.606
COUNT nodes=15650
COLUMNS view frame_ms p95_ms render_cpu_ms gpu_ms draws primitives main_draws shadow_draws
DATA gate 17.746 23.523 1.978 8.516 647.6 7323578 272.0 352.6
DATA street 16.137 20.462 1.681 6.791 430.0 3835518 214.0 193.0
DATA court 13.820 17.880 1.176 5.633 278.0 3639726 92.0 163.0
DATA bridge 15.098 18.567 1.435 7.415 527.0 3914878 290.0 214.0
DATA bridge 14.582 19.826 1.366 7.273 527.0 3914878 290.0 214.0
DATA court 15.026 17.993 1.225 5.643 278.7 3640041 92.0 163.7
DATA street 12.356 18.066 1.320 6.803 428.0 3830832 212.0 193.0
DATA gate 15.512 23.137 1.659 8.356 642.8 7297886 271.0 348.8
```
