# GodotOceanWaves trial

The player chose FFT waves with the island material after the [material comparison](ocean-material.md). Compare the previous `opt5_e` shots with `opt6_c` (working tree f6feb4f, source fingerprint e6c7927bea2c6a90e4340652e673d4b8964d0e147228b24edb299ea30310a4a9). The local `screenshots/islet/opt6_c/water.html` compares sunset, the swimming pan and rain. The moving pan follows normal frame scheduling. Static sunset steps settle the maps at each phase. See [design](design.md) for the cascade settings.

## Appearance

Sun glints break into irregular patches and the previous loop-like outlines are less apparent in the 0.65 m close-up. Fine horizontal streaks are visible near the horizon. The distant temporal change increased. Check for shimmer during normal play. Detail does not improve uniformly.

Use the [previous close-up windows](../2026-12-16-refine-water-optics/close-up.md) at 1.75 s. Recompute both versions with left-inclusive, right-exclusive peak ties and first interpolated crossings on each side of the peak. Width counts the contiguous pixels above half prominence.

| Camera | Version | Peaks | Width px | 90–10% edge px |
|---|---|---:|---:|---:|
| 0.65 m | Analytic | 4272 | 3 | 2.99 |
| 0.65 m | FFT | 8758 | 5 | 3.34 |
| 0.42 m | Analytic | 3993 | 12 | 4.17 |
| 0.42 m | FFT | 2351 | 8 | 3.76 |

For the 41 sunset JPEG frames at 50 ms spacing, distant P99 absolute display luma change went from 22.05 to 34.57 and sun-path P99 from 128.06 to 144.01. See the [motion masks](../2026-12-16-refine-water-optics/trial-4.md). Median off-path luma in the first JPEG went from 50.53 to 52.84 using the trial 2 strips.

The sampled rock and beach height spans were 114.38 mm before and 114.78 mm after. Both views sample the same patch. The local stern sample at release tick 93 remained 22.17 mm at index 1. The mirror gate passed. The same 20 island reference metrics missed in both rounds. Weather, water waves, ripples, splash, water entry and buoyancy passed. Captures include actual play, impact, dense swimming, cruise, release, horizon, rainy reef and underwater.

## Cost

RTX 5070 with Godot 4.7.2 Mono Forward+, 1280 × 720 and 4× MSAA. Three pairs in AB, BA, AB order in a single process. Each uses 70 warmup frames and 120 measured frames per view with a fixed 60 Hz simulation step and VSync disabled. The baseline sets `SLIME_ANALYTIC_WATER=1`. The sunset camera pans around the key. Values are medians across the three runs of each run's median and P95, in ms.

| View | Version | Wall median / P95 | Main viewport GPU median / P95 | GPU update window median / P95 |
|---|---|---:|---:|---:|
| Hero | Analytic | 3.854 / 5.863 | 1.125 / 1.137 | <0.001 / <0.001 |
| Hero | FFT | 3.922 / 5.898 | 1.101 / 1.110 | 0.105 / 0.107 |
| Sunset | Analytic | 5.109 / 7.161 | 1.664 / 1.677 | <0.001 / <0.001 |
| Sunset | FFT | 5.107 / 7.091 | 1.635 / 1.652 | 0.100 / 0.109 |

The update window uses GPU timestamps from process_frame to frame_pre_draw, including the scheduled FFT dispatches. The main viewport counter excludes independent viewport work. Full-frame GPU cost remains unverified. A temporary timing run exited abnormally after reporting. Disconnecting the timing callback before freeing its viewport gave a clean repeat. Normal gameplay and visual probes exited cleanly. FFT textures and buffers total 16.53 MiB before driver overhead (three RGBA16F arrays with three layers each, a 12 MiB FFT buffer and 32 KiB of butterfly factors).
