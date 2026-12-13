# Crest dynamic interaction trial

Player review pending. The [adapter](../../../addons/crest_dynamic_waves/README.md) swaps the fine shoulder waves only. The FFT field, island shading, water clarity, broad displacement, spin, spray and buoyancy are unchanged. Two RG16F maps add 0.5 MiB plus GPU bookkeeping. There is one extra compute dispatch per active 60 Hz flow tick and no additional gameplay readback. Frame cost has not been isolated.

## Matched runs

Use 1280 × 720 Forward+ with 4× MSAA and fixed 60 Hz input. For each of `cruise`, `dense` and `release`, run `tools/probe_wake.gd` with a fresh label. Compare `crest_base_*` with `SLIME_LEGACY_FLANKS=1` against `crest_a_*` with the trial enabled. The local `screenshots/islet/crest_a/water.html` contains 40, 60 and 60 paired frames respectively at 50 ms intervals. Zoom in on the water immediately behind the slime.

Measure absolute peaks over 33 samples spaced 6.25 cm apart along +Z, one metre behind the centre. The fine channel includes the existing short detail from the flow solver. The isolated Crest field contributes to this channel.

| Run | Fine peak before / after (mm) | Crest alone (mm) | Broad peak before / after (mm) |
|---|---:|---:|---:|
| Cruise | 13.55 / 11.60 | 4.83 | 54.89 / 54.89 |
| Dense | 10.45 / 9.83 | 3.41 | 37.04 / 37.04 |
| Release | 9.64 / 7.79 | 2.90 | 31.58 / 31.58 |

The main visual change is a subtle shift in reflected streaks along the wake. The dense swim has little visible change in silhouette. Release tick 93 still measured 22.17 mm at stern index 1. The coast run reached zero area over 5 mm at tick 360. In a separate moving-window test a 0.48 m contact circled for eight seconds at 2.2 m/s. The sampled map peak reached 6.58 mm and a complete window shift cleared the previous wake. Explicit zero initialization avoids starting with nonzero height or velocity.

The same 20 island reference metrics missed in `opt8_a` and `crest_a`. Weather, water waves, ripples, splash, entry and buoyancy passed. The GPU cruise and coast checks passed. No gameplay or acceptance thresholds changed.
