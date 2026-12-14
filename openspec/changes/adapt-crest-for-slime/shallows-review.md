# Shallows · candidate comparison

## Source and units

The supplied Shallow Water 1.4.7 manifest names core 5.11.0. The island uses core 5.10.0. This comparison ports the compute expressions to Godot and supplies a prescribed incident elevation. It does not link the Unity assemblies.

- `Beach_Scene.prefab` uses the Waves preset, 128 m / 1024 cells, 2 m active depth, 0–3 m mask, ten mask blurs, 0.1 push-up, 0.02 friction, 0.01 s timestep, 0.5 Courant number and 0.25 overshoot reduction. The reference drains 0.01 m per step near the edge. `River_Scene.prefab` uses Level injection, 0.1 friction and 1/60 s. Keep the presets separate.
- `ShallowWaterSimulation.cs` 629–660, 847–913 and 993–1056 set the bottom datum, effective spacing, velocity bound and pass order. `ShallowWaterSimulation.compute` 107–255 places liquid thickness at cell centres and X/Z velocity on positive faces. Height and bed use metres. Velocity uses m/s. Multiply by face depth for discharge per unit width. Dry-face threshold is 0.001 m.
- Compute 262–680 advects velocity and thickness, applies friction, updates height with upwind depth and a limiter, reduces overshoot and accelerates faces. The positive incident difference adds thickness per step at the blend. Record that pump separately. Compute 685–747 and 857–1069 distinguish mask smoothing, display-only height processing, squared shape replacement, curvature foam and flow. Never use the display depression as liquid depth.
- The existing trial in `water_flow.glsl` 94–116, 263–300 and 447–486 advances height anomaly and discharge with a hydrostatic face flux and two RK passes. It relaxes toward the incident height in the 0.20–0.46 m band, damps at the edge and caps anomaly at ±0.11 m. Its wet history is separate from the liquid. Compare the beach branch with the native-contact flag off.

## Registered comparison

Use Forward+ D3D12 on the RTX 5070, deterministic analytic beds without random inputs. Crop both to 128² cells at 0.125 m, sea level zero, deep limit 2 m. Run at 0.01 s for 4 s. The two slopes rise 0.10 and 0.20 m/m towards +X with the still line at X = 0. For each candidate use the same incident signal, +0.08 m through 0.40 s then zero. Run an additional unforced gentle slope with edge drainage disabled. No body, wind, evaporation or imposed current. Preserve the source-specific injection and damping. Compare raw state before display smoothing.

Sample the centre row every 0.10 s. Record the furthest initially dry cell reaching 1 mm, peak and late elevation at X nearest −1 m, speed and elapsed GPU submission plus synchronization. Check all sampled cells for finite values and nonnegative thickness within 0.000001 m. At rest require height drift and speed below 0.0001 m and 0.0001 m/s respectively. Record volume change and explicit Crest pump and drain. A late signal is not an isolated reflection coefficient. Forced and performance limits await matched baseline review. This comparison cannot certify the open-edge budget or the stream.

For the edge comparison repeat the forced runs at 256² over 32 m with the same spacing, bed slope and incident pulse. Use a second run without a pulse at each width to subtract the boundary-only response. Compare signed elevations at X = −0.9375 m over the final second. Report the maximum absolute difference of the two corrected traces. This measures sensitivity to the domain including its forcing area. Do not claim a pure reflection coefficient or an accepted limit.

## Decision and measurements

Select Crest Shallow Water 1.4.7 Beach for the island ocean to preserve the supplied simulation and its run-up. Keep the finite-volume trial as a comparison. It has a smaller late signal and less sensitivity to the domain extent in these cases.

| Slope | Front Crest / trial (m) | Late Crest / trial (mm) | Domain difference Crest / trial (mm) | Dispatch + sync Crest / trial (ms) |
| --- | --- | --- | --- | --- |
| 0.10 | 1.1875 / 0.1875 | 68.66 / 2.99 | 85.51 / 0.004 | 65.65 / 62.28 |
| 0.20 | 0.5625 / 0.1875 | 91.99 / 3.12 | 135.72 / 0.318 | 62.96 / 68.87 |

Run tools/compare_shallows.gd with --edges. Timings cover the comparison interval. Unforced drift was below 0.00000003 m with zero speed for both. On the forced 16 m beds the integrated Crest pump was +71.186 / +80.811 cubic metres and drain was -77.527 / -80.781. Stored volume changed by -3.115 / -3.829 cubic metres. The difference after pump and drain was +3.227 / -3.860 cubic metres. This includes unaccounted transport and corrections. Open-boundary balance and reflection remain unaccepted.

## Island integration

- crest_simulation.gd gathers Animated Waves from the camera cascades before shallow injection and dynamic wakes. One 64 m terrain raster preserves the Beach cell spacing. ShallowWaterSimulation.cs 849-851 supplies the signed time remainder. Each physical view consumes the same solved state without advancing it.
- Beach prefab 709-724 selects Waves, render blur, four margin passes, flow strength 1 and foam strength 0.5. The solver follows ShallowWaterSimulation.compute 174-255 and 262-680. The overshoot stencil at 535-573 uses both neighbours on each axis. No owner, wet history or contact policy enters the stencil. Compute 707-853 uses the positive FLT_MIN defined at line 34 for expansion. The display height remains separate from liquid thickness.
- ShallowWaterSimulation.cs 721-744, 1068-1079 and 1542-1549 specify two velocity mip levels and previous-frame Flow before Animated Waves. The Godot port snapshots that field once before advancing and generates the second level by bilinear sampling at half resolution. Both camera and physical views use the snapshot. Compute 1031-1069 selects mip via log2 of the world distance across eight cascade cells. Within positive alpha the target receives its original value plus the blended value, including any nonzero prior current. The earlier replacement-only implementation was incorrect.
- Compute 881-1028 samples the mask at the target UV before edge weighting. Shape uses squared weight. Foam samples raw thickness, ground relative to the simulation origin and face velocity at the cascade UV. Apply 0.5 strength and the foam timestep. The prior cell-centred foam approximation has been removed.
- The Slime adapter island_shallows.gd converts PCG bed heights and offsets into an ocean depth probe. It fills enclosed basins up to the highest terrain elevation in this probe only. The original bed and lake remain available to the host. The field adapter excludes lake cells from ocean output. This replaces the former lake exceptions inside advection, overshoot reduction and acceleration. The original unadapted probe caused the one-cell closed gate to report wet. The unchanged gate check passed on D3D12 at distances 5 and 16. The closed, open and reclosed lake peaks in mm were 0 / 50.50 / 0 and 0 / 21.53 / 0. Before restoring injection they were 0 / 50.49 / 0 and 0 / 21.79 / 0. These checks establish isolation only.
- island_wet_ground.glsl consumes the raw thickness read-only after the solve. Sand drying follows water_flow.glsl. Coverage uses current thickness. Calm and bed revisions clear the history. The comparison fixture bypasses this adapter.
- Stream transport and acceptance remain open.

## Read-only transport and deferred extensions

ShallowWaterSimulation.compute 106-173 uses cell-centred thickness and a half-cell offset per velocity component. The island query adapter samples these fields at the same position after checking cell coverage. It returns h times velocity (m²/s), h (m), and squared shape alpha in a separate readback block. Native field channels and forces are unchanged. This diagnostic is neither integrated face transport nor a volume conservation result.

The 1.4.7 Waves input is LodIndependent (ShallowWaterSimulation.cs 1942). Core 5.10 AnimatedWavesLod.cs 371 and 413-462 composes the separate Dynamic Waves contribution later. No additional return source or sphere volume split was found in this configuration. Both are deferred under 4.2b.

On D3D12 at fixed 60 fps, seed 2485, tools/measure_island_water.gd -- tracer --transport followed a passive marker on a 10% beach for 120 frames. The final run returned 118 distinct samples, 0.15114 m path length, XZ offset (0.05512, 0.01446) m and peak specific discharge 0.11237 m²/s. A dry control returned zero. This checks the query path only.

## River Level and island integration

River_Scene.prefab 923-1043 supplies a fixed 70 m domain, 1 m bottom offset, 0.1 friction, 0.01666667 s timestep, 0.475 Courant number, 0.25 overshoot reduction, no edge drain, no evaporation, unit push-up, eight edge expansions, two metres of padding, flow strength 1 and foam strength 0.3. ShallowWaterSimulation.cs 655-659 caps ceil(width / 0.0625) at 768. The depth probe is 1024. The two geometry inputs set 16.86 m and 5.11 m, outside the solver output. The Unity terrain and rock placements are local review inputs. The review uses Godot mesh projection and a simple ground material, so exact Unity depth capture and rendering remain unverified.

- ShallowWaterSimulation.compute 174-253, 413-466, 916-924 and 956-1069 specify direct level initialization, positive level pumping, hard margin, maximum Level injection and the River flow and foam weights. ShallowWaterSimulation.cs 1196-1213, 1409-1454 and 1486-1523 distinguish Waves-only mask blur, the independent level raster and execution at LevelLod. The simulation uses the native update order. DefaultTimeProvider.cs 12 supplies elapsed time without the previous adapter's 0.1 s truncation.
- The game-specific island_stream.gd supplies a terrain-relative southeast channel, a local headwater input and a 16 m crop at 256 cells. This runs alongside Beach in crest_simulation.gd. The Slime adapter selects active stream cells above the datum and retains Beach offshore. The standalone reference uses its own River layer configuration while F5 retains the island renderer and Dynamic Waves. No flow is prescribed along the path. No additional contact or deep-wave source was introduced.
- The earlier isolated 4.3 run at 30 and 60 fps included a 200 ms delayed frame at 60 fps. Both still runs took 400 substeps over four seconds. Peak drift was below 0.00000005 m, velocity zero. Forced 10% and 20% slopes reached 1.1875 m and 0.5625 m into dry ground over the first four seconds. The four-second window missed drying on the gentle slope. Extending the wet-history observation to twelve seconds showed first exposure with retained moisture at 6.0 and 3.8 seconds, followed by decay. Both forced schedules took 1200 substeps. Open-volume residuals remain those reported above.
- On the isolated constricted reach at 24 s, section discharges were 1.078, 1.034, 0.973 and 1.046 cubic metres per second. Branches carried 0.490 and 0.483 around a dry centre. After cutting the feeder, the depth-weighted speed after twelve steps was 0.798 m/s at friction 0.02 and 0.753 at 0.1. These observations establish flow and friction response. They do not establish a closed section budget.
- These measurements precede the dual-domain F5 hookup. The integrated island has not been play-reviewed. Player acceptance, storage-corrected throughput and open-balance limits are outstanding. No stage 5 forces were changed.
