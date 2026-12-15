# Island player contact with Crest 5.10

## Crest component defaults, 2026-12-15

The island uses a 1 m sphere with weight 1 and wave compensation 0.45. FloatingObject samples AfterAnimatedWaves at 3 m width. Dynamic Waves remains enabled for interaction. The Wakes measurements below are historical.

At 60 Hz on the same D3D12 device, the turn and release replay passed. Peak foam at the player fell from 3.114 to 0.0604. Outside displacement reached 182.72 mm during motion and 255.10 mm after release. Frames 119 and 220 show a clear silhouette without the broad white trail. Local captures use the prefixes `.godot/foam_before_1215` and `.godot/foam_final_1215`.

The quiet contact entry still failed. Peak height was 58.83 mm against 60 mm. Late height was 15.80 mm against 10 mm. Late body range was 1.16 mm. Support height and filtered speed on AfterAnimatedWaves both peaked at zero. The configuration, buoyancy and cargo checks passed.

## Previous Wakes source and scope

Use the settings from the imported Wakes_Scene Wake 0.5m sphere and Examples_FloatingBox FloatingObject. The graphical island reads local copies. The crest_data test compares both dictionaries with the local package when available and checks the packed sphere input independently of the package.

- Runtime/Scripts/Data/Input/SphereWaterInteraction.cs and Runtime/Shaders/Data/Input/Hidden/SphereWaterInteraction.compute define the single sphere. Centre motion drives it at radius 0.5 m, weight 6 and vertical multiplier 0.5. Sample displacement and flow at 1 m diameter. Subtract sampled flow once after the speed clamp. Reconstruct substep positions with absolute motion. The shader receives radius 0.55 m and weight 4.5 before immersion at unit gravity multiplier.
- Runtime/Scripts/Interaction/FloatingObject.cs defines the simple lift and drag model. The sample selects Everything (layer 0) at 3 m width. The component default AfterAnimatedWaves differs from this preset. The bottom offset is −1 m, lift strength 10, cap 100 and drag factors (2, 3, 1). Filter the three wave velocities before adding current once.
- Godot distributes translational force over SoftBody3D points. The port does not apply Unity rigid orientation torque to the soft body. No separate volume, sector, cargo, particle, contact foam or return model runs on the player. The island uses Wakes damping 0 and the original three enabled layers. The reference renderer and headless comparison remain separate.

## Island results

Forward+ D3D12 on RTX 3060 Ti at a fixed 60 Hz, 2026-12-15. Run tools/measure_island_water.gd with one mode per capture. The matched views are in screenshots/islet/crest_wakes_1215 locally.

| Run | Result |
|---|---|
| `--contact-entry --entry-views` | Failed. 357 samples. Peak 435.70 mm exceeds 60 mm and late peak 41.37 mm exceeds 10 mm. Late body range 1.16 mm. No comparison resources were cached. |
| `--calm-entry` | Failed. Peak 435.29 mm exceeds the separate 0.1 mm limit. |
| `--wake-views` | Passed motion checks. Peak displacement relative to the incident layer at probes outside the player reached 504.04 mm in motion and 492.51 mm after release. A prominent foamy wake follows the turn and can obscure the body after stopping. |
| `--steering` | Passed. Calm horizontal speeds were 2.13 m/s and 2.16 m/s before slowing to 0.27 m/s. |
| `--surface` | Passed the camera and waterline replay. The base scale moved from 4 to 16 and back to 4. |
| test_water_surface.gd `--packets` | The near/far check failed. At tick 12 the two impacts peaked at 7.41 and 1.73 mm. Their footprints differed beyond the two-cell limit. Both share the Wakes camera. At tick 90 the short and long components peaked at 1.04 m and 1.42 m from the source. |

The earlier runtime, domains, surface and shallow-water reviews document the previous experimental configuration. The existing acceptance thresholds remain unchanged. Player acceptance remains open.
