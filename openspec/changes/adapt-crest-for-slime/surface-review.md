# Surface review

## Stage 3 implementation

This section supersedes the earlier single-view measurements below. Player acceptance is pending under task 3.3.

| Crest 5.10.0 source | Island implementation |
| --- | --- |
| WaterBuilder.cs 147–173, 203–335, 376–535 and Vertex.hlsl 59–110 | The centre and twelve tiles per ring share one Godot ArrayMesh. UV holds tile position and UV2 holds the slice. The shader rotates through the scale bands using the baked patch orientation, snap correction, alternating vertex collapse and far skirt. |
| WaterRenderer.cs 1599–1804, ShapeFFT.cs 211–237, ShapeGerstner.cs 573–590 | Viewpoint correction uses the displacement probe. The island bed replaces Unity terrain for altitude selection. The power-of-two scale and fractional blend travel with the submitted camera pose. |
| PersistentLod.cs 327–377 and WaterRenderer.cs 2249–2292 | Slime uses body groups as extra viewpoints, selected by proximity within LOD 0. Only their Dynamic Waves history is private. The camera retains its own visual simulation. FFT evolution runs once per frame. Collision requests keep their world filter width as the camera moves. |
| Cascade.hlsl 405–495, Normal.hlsl, Refraction.hlsl 76–166, Meniscus.hlsl 129–151 and 226–256 | Sample displacement derivatives per slice, combine before final normal strength, project refraction twice and apply asymmetric waterline falloff. The Godot depth and terrain masks still reject exposed receivers. The gel uses its existing opaque depth and internal shading. |

**Focused results.** The 20 m dual-pulse fixture now submits distinct physical owners through the same view selection as gameplay. The original 10% peak and two-cell footprint limits passed at ticks 12, 17, 30, 42 and 60. Tick 12 peaks were both 7.38 mm. Tick 60 peaks were 6.920 and 6.922 mm. The six-second calm drop produced a 24.05 mm peak, 2.28 mm late peak, 1.52 mm body range and zero support displacement and speed.

**Visual round.** Seed 2485, Forward+ D3D12, RTX 5070, 60 Hz fixed step. Local captures in `screenshots/islet/cascade_final` cover the eight original sunset and rain views, then a 24 m ascent and return. The base scale went 4 → 16 → 4. In view 2 the eyes remain distinct. In view 3 upward refraction visibly distorts the eyes and face. The marker is shader cargo. Actual carried items, moving glints and perceived continuity need player review. The flight used discrete waypoints.

**Costs and limits.** A physical viewpoint adds 21,233,664 bytes of persistent buffer storage plus dispatches through Animated Waves. Rendering no longer allocates the 10,616,832-byte precomputed slope array. These are layout costs. Many separated moving bodies have no frame-time sign-off. Local wind interpolation, rain attenuation and highlight variance remain Slime adaptations.

## Camera centre and foam

The island now follows the active view in XZ, including the snap adjustment from `WaterRenderer.cs` 1599–1634. The terrain mesh stays fixed. Base scale remains at the profile minimum. Camera height scaling and Crest mesh transitions remain open.

`PersistentLod.cs` 146–185 and `UpdateFoam.compute` 46–90 define full and partial prewarming. The implementation maps newly exposed cells through the outer slice and uses the adjacent overflow lookup from `Cascade.hlsl` 102–124. The island has prewarming disabled. Its 256² foam slices now reach the fragment shader directly at undisplaced XZ as in `Fragment.hlsl` 189 and 225. The outer shoreline blend follows `WaterChunkRenderer.cs` 191–196, `FoamLod.cs` 89–102 and `SurfaceRenderer.cs` 330–337. The normal island camera does not reach that outer strip.

## Dynamic Waves cascade restoration

This replaces the fixed-grid implementation described in older rounds below. Stage 3 remains open.

- Crest 5.10.0 `PersistentLod.cs` 112–124, 193–236 and `UpdateDynamicWaves.compute` 49–149 drive the nine 384² slices, including zero-time reprojection. Sphere wavelength follows `WaterRenderer.cs` 1571 and `SphereWaterInteraction.compute` 56–86.
- Following `AnimatedWavesLod.cs` 407–462, the island samples ambient displacement before dynamic composition. Both queries invert displacement independently as in `Query.compute` 73–86. `ShapeCombine.compute` 71–110 and `Cascade.hlsl` 581–601 supply the coarse-to-fine displacement and horizontal clamp. Godot reuses the scratch buffer for the temporary target. Quiet GPU buffers total 95,208,304 bytes. The full surface feeds foam and rendering.
- Six-second calm drop, 357 samples. Peak 24.06 mm, late peak 2.28 mm, late body range 1.52 mm. Support displacement and speed stayed zero. Reviewed frames 45 and 330. Quiet startup and closed/open domain checks passed.
- **Open failure** in `test_water_surface.gd`. Simultaneous pulses 20 m apart share one camera. Tick 12 peaks were 7.38 and 1.72 mm, half-peak widths 0.250 and 0.625 m. The remote pulse starts outside the finest 16 m slice. The original 10% peak and two-cell footprint limits remain active. This comparison does not establish repeatability when the camera follows the player to each beach.

## Player feedback repair

The following results supersede the earlier player support measurements. Source references are from the verified 5.10.0 archive.

* CollisionProvider.cs defines AfterAnimatedWaves as layer 1. FloatingObject.cs 65 selects it by default. AnimatedWavesLod.cs 407–462 queries this layer before adding dynamic displacement. The imported FloatingBox sample selected Everything. The island now selects layer 1 for the player. A single readback carries the incident displacement in the consumed request slot and the complete surface in the usual channel. This keeps the two results at the same position and time.
* FloatingObject.cs 252–267 selects the wave velocity with the smallest magnitude across three samples before adding flow. The island applies this to the support channel, with separate history per probe generation. SphereWaterInteraction.cs 135 and SamplingHelpers.cs 234 still use full displacement. The additional ring filter was removed.
* With weight 6 and damping 0.8 held constant, the late body range fell from 222.93 mm to 1.52 mm. The unfiltered wave remained large at 303.69 mm. This isolates the feedback repair from reduced input strength.
* DynamicWavesLodSettings.cs 21 defaults to damping 0.05. At this damping, component weight 1 (SphereWaterInteraction.cs 30) produced 98.42 mm, exceeding the 60 mm game limit. Keeping the existing game weight 0.35 yielded 34.50 mm peak, 2.56 mm late and 1.52 mm late body range. Support height and velocity remained zero in calm water. At example weight 6, peak was 591.64 mm and late body range remained 1.52 mm. The example stress run fails the wave limit. The separate absolute 0.1 mm surface test remains unmet.

Replay with `--contact-entry` and optionally `--entry-views` or `--source-weight`. The two simultaneous fixed pulses exercise the full and incident channels through jumps at ticks 17 and 42. The incident layer excludes other dynamic wakes and returning waves as well. This is the Crest default for FloatingObject. Per-source feedback, full dynamic cascade composition and foam remain open.

## Crest 5.10.0 source comparison

Historical findings before the player feedback repair follow.

Reviewed the supplied Oceans Rivers Lakes 5.10.0 Unity archive. The measurements below describe an experimental island branch. They do not establish the cause of the oscillation. Stage 3 implementation is open.

| Path | Crest source | Island finding |
| --- | --- | --- |
| History | PersistentLod.cs 112–124, 193–236 and UpdateDynamicWaves.compute 49–63 | Crest remaps prior slices and dispatches across cascades, even for a zero-time camera shift. The fixed 1536² field in crest_simulation.gd bypasses this. The nine ocean slices do not restore dynamic wave cascades. |
| Composition | ShapeCombine.compute 84–88 | Crest adds dynamic displacement with horizontal sharpening and a clamp. The worldContact branch in crest_fields.glsl skips this and adds height separately. |
| Probe filtering | Query.cs 357–379 and Query.compute 53–86 | Crest derives a minimum slice from spatial length and blends cascade samples. The additional contactSample ring in crest_fields.glsl has no counterpart here. The reported peak is filtered. |
| Sphere input | SphereWaterInteraction.cs 135–156, 202–218, 248–267 and SphereWaterInteraction.compute 78–126 | The immersion curve, radius factor and combined gravity coefficient in crest_simulation.gd agree algebraically. Check per-slice wavelength, edge weight, flow sampling and feedback timing separately. |
| Parameters | DynamicWavesLodSettings.cs 21 and Wakes_Lod_DynamicWaves.asset 16 | Default damping is 0.05 and the Wakes asset uses 0. Neither establishes the correct island value. settings.json uses 0.8 and overrides the imported Wake 0.5m weight of 6 with 0.35 in crest_preview.gd. Both overrides remain experimental. |
| Optics | Refraction.hlsl 118–160 and Meniscus.hlsl 129–147, 226–248 | Crest uses depth-dependent refraction and radius falloff. The extra screen-pixel limits in crest_surface.gdshader and crest_volume.gdshader are local choices. |
| Wind | FFTCompute.cs 286–296 | The FFT receives speed, direction, alignment and turbulence. The 4/s interpolation in crest_simulation.gd has no basis in this binding. Trace upstream controls before claiming equivalence. |

### Second audit of the feedback loop

The package SHA-256 matches the island profile. Wakes_Scene.prefab lines 1232 and 1267–1273 confirm a 0.5 m radius, weight 6 and velocity offset 0.04 s. These are example settings for a sphere. They do not prescribe a soft body setup.

Run the six-second drop with `--contact-entry`, then repeat with `--contact-entry --source-weight`. The latter changes only the running test's sphere weight. Both use the island grid, damping 0.8, the existing player trajectory feedback and 357 distinct player observations. The body is free to respond, so subsequent inputs can diverge. The second run correctly exits with failure.

| Peak or range | Island weight 0.35 | Example weight 6 |
| --- | ---: | ---: |
| Unfiltered dynamic height at player | 17.70 mm | 302.18 mm |
| Player support query height | 3.63 mm | 62.32 mm |
| Separate 0.2 m diagnostic height | 6.43 mm | 110.28 mm |
| Body Y range during seconds 4–6 | 3.61 mm | 222.93 mm |
| Wave speed before drag | 0.02732 m/s | 0.47486 m/s |
| Three-sample minimum speed, observation only | 0.02692 m/s | 0.46939 m/s |

The historical 6.43 mm peak describes the diagnostic probe only. The actual player query receives the sphere radius (0.49856 m). Query.cs 358–367 divides minimum spatial length by four to obtain minimum grid size. SphereWaterInteraction.cs 135–142 requests the diameter. Slime uses half the radius, which gives the same minimum grid size for this sphere. The extra ring in contactSample still changes the result. FloatingObject.cs 239 uses a separate object width for support. Slime reuses the sphere query.

FloatingObject.cs 183 and 252–267 picks the smallest wave velocity vector by magnitude across three frames before adding flow. crest_floating.gd consumes the current surface velocity directly. The diagnostic compares distinct accepted samples without applying the selection to drag. It cannot measure a change in closed-loop stability. FloatingObject.cs 308–330 cubes depth in metres. Slime first divides by radius to adapt the one-metre box, changing the force response. Also, UpdateFoam.compute 101–113 reads combined displacement. Island foam reads WAVES before the separate contact height is added.

The weight comparison confirms sensitivity in the current solver. It does not identify the first divergence from Crest. Next replay a fixed sphere trajectory without body feedback, comparing per-slice injection, wave composition and support before restoring feedback. Keep the existing calm-entry failure visible.

## Controlled comparisons

Keep the 64 m island, seed 2485, 60 Hz, D3D12 Forward+ and the same physical and visual thresholds. Separate the contact coverage round from optical filtering. Use the earlier calm-entry drop at (4, −7) from 0.75 m above rest. Record maximum water height during 6 s, maximum during seconds 4–6 and body Y range in that final window. The still-water limit remains 0.06 m. Retain visible local motion. Flag late water motion above 0.01 m or body range above 0.01 m. The original 0.497 m initial and 0.478 m late excursion failed.

For the GPU contact fixture use a uniform 2 m depth, no wind or current and identical simultaneous sphere pulses of radius 0.36 m at XZ (0,0) and (20,0). Compare radial profiles at 1/24 m intervals across 2 m after 12, 30 and 60 ticks. Require a nonzero crest, peak within 10%, half-maximum width and outermost 10% crossing within two cells. Demand unchanged contact ownership during a view jump. The 16 spectral bands and nine ocean cascades retain their source dimensions. Recheck the gate and reference sample.

For optics capture the same water form with a controlled visible cargo marker near (4, −7). Review clear, rainy, above, split and below-water views. Check support and motion separately from appearance. Compare runtime wind changes against the same swell table and advancing simulation clock. A visual pass does not establish player acceptance.

## Underwater review on the RTX 3060 Ti

The 60 Hz sunset run in `screenshots/islet/uw510_final` uses the same ten views as `uw510_base`. The R32F centre sample ranged from −0.04568 to +0.08743 m. At 65° pitch the central 560 × 320 region averaged RGB (136.5, 169.0, 183.4) at 1.10 m depth and (174.3, 184.0, 188.9) at 0.45 m. The earlier red averages were 187.4 and 193.9. The horizontal view shows the seabed fading into blue and the final above-water view clears. Refraction still stretches the silhouette at the crossing.

These are Godot before and after views. The reference for the equations and pass order is the local Crest 5.10 URP source. Forward+ supplies sky irradiance, directional shadows and material highlights. No matched Unity captures or player acceptance yet.

### Lighting follow-up with the sloping seabed

Compared `sand_grade_1215` with `crest_light_c` on the same 60 Hz sunset sequence. In `crest_light_b` the cached ambient (0.0682, 0.0993, 0.1542) contained only the fixed fill. Sampling after the sky renders gives (0.3528, 0.2757, 0.3080). At 1.10 m looking horizontally, the central RGB mean changed from (6.5, 38.9, 85.3) to (6.4, 46.7, 103.8). A thin bright line remains near the distant water horizon. The two upward views still show stronger red attenuation at depth. The panel check changed the extinction distance from 99.28 m to 38.37 m when increasing absorption.

The surface uses the second URP refraction sample, vertical incident attenuation and the refracted segment for caustic mip selection. The ambient source remains the island sky, with a cached probe per lighting profile. Forward+ adds built-in specular after fragment outputs, so the fog on those highlights is still different from the final URP blend.

### Horizon and waterline at the current island probe

At (11.2, −16.8) the 60 Hz sunset sequence compares `horizon_baseline` with `horizon_near`. At 1.10 m depth, the 360 × 35 centre horizon strip had 244 pixels above 0.2 red before and zero after. Isolating the sky radiance removed the leak. The shader now applies indirect occlusion explicitly underwater and integrates fog after lighting. The common transmission factor also covers environment highlights. Nonzero indirect highlights still use Forward+ environment filtering.

The Main and Wakes camera records both specify a 0.30 m near plane. Switching from 0.05 m to that distance with the same review FOV restored the split view. The lower strip mean changed from RGB (130.3, 109.6, 120.7) to (18.8, 59.8, 122.4). Ctrl dive registered 118 grounded frames and returned to 0.074 m against 0.078 m support. Close geometry within 0.30 m may clip.

## Results on the RTX 5070

The fixed grid alone amplified the old 5 m wake. Switching the player to Wake 0.5m with weight 0.35 and damping 0.8 reduced the peak to 17.7 mm. Sampling over the probe footprint brought the 0.2 m query peak to 6.43 mm, late peak to 0.73 mm and late body range to 3.61 mm over 357 valid samples. These are filtered heights. The rendered surface retains local detail. The interactive drop passed. The original 0.1 mm absolute calm limit remains unmet and unchanged.

At ticks 12, 17, 30, 42 and 60 both profiles had the same sampled width and reach. The outer crossing advanced from 0.50 to 0.792 m. Final peaks were 5.791 and 5.794 mm. The view moved 20 m and doubled scale at tick 17, returning at tick 42. The closed lake remained at zero at both scales and the open gate transmitted waves. Three quiet start and stop cycles used 31,507,344 buffer bytes plus 18,874,368 contact texture bytes, saving 22.5 MiB against the former buffers. This excludes other textures and driver overhead.

The live panel test measured 37.2 degrees after eight frames of a 90 degree turn with increasing wind speed, unchanged swell parameters and advancing time. Calm mode stopped FFT work and all 18 undisturbed samples measured zero. Swimming still produced a local response. Both hull checks, FFT resumption and the Waterfall reference passed.

Local captures under `screenshots/islet/` compare `surface_baseline3`, `surface_optics3` and `surface_optics4`. At the split and submerged views (2 and 3) limiting screen-space refraction restored the eyes and reduced silhouette stretching. A dark strip still crosses the face at the split. View 4 shows no lingering haze. Views 5–7 show softened caustics in rain. The orange marker exercises the cargo shader only. Recheck glint flicker, foam continuity and the split in motion during player review. No frame-time comparison under concurrent GPU load.

### Shadow and environmental light review

The local Crest 5.10 URP references are UpdateShadow.compute, UnderwaterRenderer.EnvironmentalLighting.cs, UnderwaterRenderer.UpdateChunkCulling, Surface/Fragment.hlsl and Surface/VolumeLighting.hlsl. Fixed 60 Hz island captures compare crest_light_base15, crest_default_review15 and crest_lighting_review15. The last capture enables ShadowLod and environmental lighting together. All three pass the horizon and split-view checks. The default underwater sky probe was (0.353, 0.276, 0.308) and the extinction sphere was 99.28 m.

With the optional features enabled, the soft and hard shadow peaks on slice 2 were 0.169 and 0.792. At 6 m the environmental weight was 0.0987 and 52 of the 109 surface patches were omitted. All returned on resurfacing. At 1.1 m the horizontal centre crop averaged (7.6, 47.9, 104.7) compared with (7.6, 48.5, 105.7) before. A separate frozen-water point light check changed only the additional direct term from 0 to 1. Mean blue in the centre sample rose from 0.424 to 0.847.

Godot uses a directional visibility receiver for the previous rendered frame, a sky panorama for ambient SH and a single indexed mesh for the surviving patches. The environment is restored after each frame. Background and reflected sky energy share a Forward+ control. These checks establish behaviour in Godot. No matched Unity capture was available.
