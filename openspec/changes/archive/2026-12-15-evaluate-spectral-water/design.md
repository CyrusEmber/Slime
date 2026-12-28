# Spectral water experiment

## Reuse decisions

Use [GodotOceanWaves](https://github.com/2Retr0/GodotOceanWaves/tree/a171446f8174348895aaafc426576c26261058b9) alone for the first trial. The import notes recorded provenance and Godot 4.7 adaptations. That addon was removed in `81018f0`; read the notes with `git show 81018f0^:addons/godot_ocean_waves/README.md`. Keep the existing island mesh, lighting, local simulation, foam and spray. Do not change the generator's scheduling to coordinate splash timing.

At each review show the regular gameplay shot first, then a close-up and a moving-camera replay. Compare calm stretches, the leading fold and quiet gaps between glints. A physically more complex variant can be dropped for visible tiling, metallic outlines, distracting sparkle or worse contact. If the FFT trial is dropped, use the analytic provider's slopes and displacement in later trials.

## Comparison

Start from the current working build. Record the source fingerprint, hardware, renderer, resolution, preset, seed and phase before changing it. Reproduce [the prior close-ups](../2026-12-16-refine-water-optics/close-up.md) and [motion masks](../2026-12-16-refine-water-optics/trial-4.md). Use `opt5_e` as historical evidence. Capture a fresh baseline if the build has changed. Compare each trial with the last retained build and keep the original for cumulative comparisons.

Keep camera, weather, phase sequence, lighting, resolution and input replay fixed within a comparison. The first reference shows broken light on moving folds. The calmer reference shows a thin, continuous line next to a distinct dark face. Inspect both at normal speed. Record 10–90% edge distance, half-prominence width, the number of sampled peaks, off-path luma and temporal variation. Reject an apparent gain obtained by removing most peaks, darkening the entire view or introducing flashing lines. The photographs do not supply a known wind speed, exposure or physical scale.

Use at most two parameter groups per round. Keep the provider switch in review tooling during the experiment. A rejected trial restores the last retained configuration, including its resource lifetime. If a later trial depends on a rejected output, revise its design before proceeding.

## 1. Ambient wave field

Use the upstream JONSWAP/TMA spectrum, directional spreading, 20 m depth, seed 1234 and staggered cascade updates. Run three 256 × 256 layers. The host requests updates at a nominal 50 Hz and the generator completes remaining cascades on the next request. Review captures step time explicitly and allow each layer to finish. The shader samples the latest available displacement and gradient maps directly.

| Tile (m) | Wind (m/s) | Heading (°) | Fetch (km) | Spread | Displacement gain | Normal gain |
|---:|---:|---:|---:|---:|---:|---:|
| 32 | 3 | 20 | 7 | 0.2 | 0.225 | 0.26 |
| 8 | 2 | 15 | 2 | 0.4 | 0.16 | 0.18 |
| 1.6 | 4 | 20 | 10 | 0.4 | 0 | 0.085 |

These settings scale the demo to the island. The spectra overlap. Preserve the 6 cm displacement limit and shoreline fade. Compare the actual visible result and measure cost before deciding whether to keep it. Only the offline swell probe reads displacement layers back. Headless checks and review runs with `SLIME_ANALYTIC_WATER=1` retain the analytic path.

## 2. Geometry and reflection detail

Use local mesh sampling distance and projected pixel footprint to allocate each band. The current 20 cm playable grid cannot resolve all short waves. Evaluate a camera-local finer grid with continuous transitions and stable world coordinates. Preserve the existing coverage, shore and contact resolution. Do not subdivide the entire island to the finest FFT spacing.

Compute normals from the tangents of the displaced surface, including horizontal displacement. Transfer visible detail below the mesh limit into slopes. Transfer only the remaining subpixel slope variance into directional reflection filtering. Avoid counting the same roughness again through a fixed blur. Follow [Bruneton, Neyret and Holzschuch](https://morpho.inrialpes.fr/Publications/2010/BNH10/article.pdf). Keep the sun model fixed until this transition is reviewed.

## 3. Direct sun and sky

Use the actual key direction, colour, energy, angular diameter, shadow attenuation and rain response. Evaluate the finite sun once. Separate it from the reflected environment and transmitted scene. Test without the hand-shaped warm band and remove it from the candidate. Exclude a second sun in the mirror or fallback. Use the same resolved slopes and residual distribution for the sun and reflected sky.

Use [Cox and Munk](https://userpages.umbc.edu/~martins/phys650/Cox%20and%20Munk%20Glint%20paper.pdf) as an open-water plausibility check. Document the wind measurement height, wave bandwidth and along-wind and crosswind mean square slopes. Compare trends across two controlled wind strengths. Their total slope measurements include waves already present in geometry and normals. Adding the total again as microfacet roughness would double count them. Do not fit the island directly to a single offshore observation.

Repeat the fixed-phase light isolation with the direct sun and reflected sky separately disabled. Compare calm line continuity, disturbed glint groups, gaps, shadowed water, rain and both reflection tiers. Check for changes in illumination of the refracted slime.

## 4. Local interaction

Keep the existing fixed-step flow solver, rain and body emitters. Treat the ambient height as the background and local displacement as a perturbation. Start with one-way flow coupling. Use the existing local current to advect the phase coordinates of short ambient waves through the wake. Fade that correction at the moving window boundary and as the current decays. Leave the offshore field in world space. Use [Jeschke and Wojtan](https://research-explorer.ista.ac.at/download/14240/14725/2023_ACMToG_Jeschke.pdf) for the distinction between bulk flow and dispersive motion. This trial tests a limited approximation.

Combine height and slope contributions once at the surface and sheet roots. Avoid injecting ambient motion into contact impulses or applying the same current twice. Keep physical buoyancy on the current water level. Compare coupling on and off at the same swim speed. Inspect entry, dense swimming, turning, spin, release, a window shift and return to calm.

## Cost and review

Use a warmed RTX 5070 Forward+ run at 1280 × 720 with 4× MSAA for the existing matched views. Also record the actual gameplay resolution and a water-heavy moving view. Match mirror state, scene, weather and frame pacing on both builds. Run at least three paired passes per view. Exclude shader compilation and screenshot writes from steady-state timing. Record startup separately.

Record median and P95 GPU frame time, whole-frame wall time, per-pass GPU timings and peak allocated water texture and buffer bytes. Include spectrum updates, transforms, derivatives, geometry, shading and local coupling. Account for displaced analytic work. Report the candidate minus original median GPU frame time per matched view. The proposed cumulative target is at most 2.0 ms extra in the matched 720p runs. An overrun or missing GPU measurement leaves performance pending. The existing planar probe reports wall time and cannot certify this target alone. Check total frame time against 16.67 ms and 8.33 ms separately. Neither frame rate is guaranteed.

Use [visual rounds](../../../../docs/playbook.md#visual-rounds) and the [water guide](../../../../docs/modules/water.md). Retain all adopted thresholds and report inherited misses separately. Keep implementation, verification and player acceptance distinct.
