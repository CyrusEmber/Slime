# Island water with native Crest interaction

Player review pending. Compare `crest_mix_*` against `crest_motion_*` in the local `island_native_motion` round. The island keeps its sunset, transparency, reflection and GodotOceanWaves spectrum. Native Crest sphere input replaces the adapted player solver. The separate sheet and airborne droplets are off.

| Replay | Sphere dispatches | Maximum position difference (m) |
| --- | ---: | ---: |
| Cruise | 170 | 0 |
| Default density | 170 | 0 |
| Shore | 167 | 0 |

Each run used 180 physics ticks at 60 Hz, 60 matched frames at 1280 × 720. Crest FFT dispatches stayed at zero. The entry ring at tick 33 expands into open water. At tick 105 the surface swimmer leaves a thin wake while the submerged swimmer has a much weaker visible trail. The shallow view retains the submerged rocks. The native sphere tracks translation and immersion, so spin alone has no dedicated response.

All seven focused water and weather checks passed. Against `island_restored`, static hero, reef and beach visual metrics stayed unchanged within 0.000001. The same 20 reference misses remain in color, edge density and scene coverage. No targets were changed.

## Single vertical weight and fallback checks

Compare `crest_motion_*` to `crest_fix_*` in `island_crest_fixes/water.html`. Vertical sphere velocity now has one 0.5 multiplier. The three matched trajectories retained the same positions. The stronger ring shows angular edges at close range near tick 33. Mesh resolution and movement remain unchanged.

| Probe | Median column contrast at ticks 78, 90, 105 | Sphere dispatches |
| --- | --- | ---: |
| Island cruise | 0.329, 0.315, 0.283 | 170 |
| Island default density | 0.328, 0.298, 0.293 | 170 |
| Island disabled | 0.075, 0.087, 0.081 | No native node |
| Full ocean cruise | 0.246, 0.249, 0.297 | 170 |
| Full ocean disabled | 0.087, 0.091, 0.093 | 0 |

The full ocean retained 201 FFT updates with ripples off. The missing-addon simulation and explicit legacy runs kept island flow active without sheets or droplets. The shore run recorded 167 dispatches and was inspected separately. All eight Forward+ probes, seven focused gameplay tests and 20 quick tests passed. Player review pending.
