# Shared optical composition for the island

## Implementation decision

The [Forward+ trial](review.md) selected mesh receivers plus four bends
per ray and a shared depth-tested attachment capture. The depth-peeling experiment
described below remains an alternative if arbitrary translucent meshes
need independent layers.

## Starting point

Crest already supplies displacement, a signed camera waterline, surface normals, optical coefficients, reflection and a meniscus. The existing volume runs before transparent water. The opaque screen copy used by `space_slime.gdshader` and `fire_field.gdshaderinc` cannot contain the later transparent draws. `slime_water.gdshaderinc` estimates underwater visibility, the shell discards the dry side, and `space_slime.gd` draws after the fire shell. In `flames.gd`, boiling strength falls to zero at depth and bubbles start relative to the surface. These are the migration points.

## Ownership and inputs

| Owner | Supplies | Responsibility |
|---|---|---|
| Crest camera and surface | Current view matrices, displaced interface depth, normal, near-plane mask, valid water extent, optical fields | Define the water boundary, transmission window, reflected radiance and water path response |
| Form visual factory and companion | Lifetime handle, current geometry, coverage, local optical properties and shading | Describe the material and its actual shape, including face, cargo, emission and animation |
| Fire visual | Submerged emitter shape, existing burn value, local distortion field with depth extent, particles and light | Describe heat sources and contact. Leave other objects' visibility to the resolver |
| Per-view optical resolver | Opaque colour and depth, covered optical layers, water and heat inputs | Select valid samples, order and compose interactions, produce final world colour and depth |

Use linear HDR colour, premultiplied local radiance, RGB transmission, eye depth in metres and view-space normals. Convert device depth at the boundary. Keep coverage separate from transmission. A solid eye can block a layer behind clear gel. Use current mesh depth for soft bodies and the analytic curved front for the breathing lens. Give refractive thickness a geometric exit or a documented material approximation. Use instance identity only to associate contributions and exclude self-sampling.

New forms declare opaque, transmissive or emissive contributions through the existing visual construction path. A body may combine them. Standard mesh providers supply geometry automatically. Custom shapes supply coverage and depth. Register on creation, update after deformation and release on switch, resize, respawn or destruction. Validate all form resources and the companion. No per-form water sampling, ordering constants or pairwise exceptions in form scripts. Keep any backend pass ordering in one renderer.

## Composition per view

1. Capture the opaque scene once. Keep the original depth for terrain, props and solid forms. Exclude migrated transparent contributions from the ordinary colour draw to avoid duplicates. Keep reflections isolated from main-view history.
2. Gather covered surface fragments and heat intervals with the same camera, animation tick and wave phase. Resolve visibility per pixel against opaque depth. A screen quad or particle bounds alone cannot supply object depth.
3. Follow the view ray from near to far. Insert the displaced water interface where it is actually encountered. Use the local normal and the two media to choose refraction, Fresnel reflection or total internal reflection. Re-evaluate depth and coverage at the displaced coordinate. Reject foreground crossings, invalid water regions and off-screen taps. Fall back to the nearest valid undistorted sample or Crest's reflection fallback.
4. Compose the resulting path from far to near. Each layer adds local radiance and attenuates what lies behind it. Integrate each water segment once with Crest coefficients, ending at the actual receiver or boundary. Apply caustics at eligible receivers once. Keep meniscus and UI separate. A fully dry path skips immersion work.
5. For example, looking down through a wave at hot water, a space lens and a reef, start with the reef, magnify through the lens, distort that result through the hot interval and transmit through the wave. Reversing the lens and plume changes this order. Adding all UV offsets to a single opaque lookup loses the lens image.

## GPU feasibility and limits

Prototype a shared, bounded set of depth-peeled optical layers plus the Crest boundary, with separate read and write targets for successive resolves. Start with two refractive bodies, one water crossing and a local heat interval. This is a minimum demonstration case, not a final layer budget. Include eye and cargo coverage in the owning body where possible. A single colour/depth snapshot loses the second transparent body. A separate full scene render per slime scales poorly.

Prove on the project's Forward+ backend that the chosen capture path can access current skinned or deformed geometry, preserve lighting, exclude duplicate draws and supply resolved colour to Crest. Compare a shared auxiliary viewport with a render-stage integration if needed. Do not assume an opaque screen copy or a later callback alone exposes transparent layers. If the prototype fails the overlap case, revise the capture design before migrating materials.

Bound work by visible coverage, layer capacity and view count. Record overflow, GPU time, memory, draw calls and additional passes. Keep nearest layers on overflow and use a depth-safe backing colour for unresolved transmission. Screen-space disocclusion cannot recover unseen scenery. Never sample the current output recursively. Invalidate buffers on camera, viewport, projection or resolution changes. No per-type or per-instance full-screen pass. Select the backend and layer budget from matched evidence before committing to a rollout.

## Heat and bubbles

Separate submerged skin heating from surface-contact boiling. Use the existing burn control for a bounded, upward-flowing refractive field. Weight distortion by submerged path length inside the field and fade at its boundary. Advect small variations upward, strongest near the shell and plume axis. Keep the cool control region and foreground geometry stable. Preserve the existing local light and verify warm receivers and bubble highlights.

Spawn on wet skin, guide bubbles upward along the body, then release into the water. End at the displaced interface or expire out of view. Bound particle lifetime and count. Retain surface foam, impulses and airborne steam only at actual contact. Sample water independently of the emitter's proximity to the surface. Do not change the simulation's heat or buoyancy rules.

## Migration and evidence

Keep the current renderer as a matched baseline during prototyping. Switch the participating materials together once the shared path passes. Remove competing priority and alpha workarounds, temporary comparison switches and duplicate fog. Retain the existing Crest wave and waterline sources.

Use `tools/capture.py --fixed-fps 60 --script res://tools/probe_form_water.gd -- <fresh_label>` via Python on the hidden desktop. Extend the current probe in place. Its `below` check currently rejects any strong airborne signal. Replace that obsolete disappearance expectation with separate positive transmission and negative reflection checks. Keep the existing occlusion, resolution and gameplay thresholds. Use the generated play entry, its normal spawn path, camera motion and existing scenery. Use the generated PCG entry as the water-only control.

| Matched captures | Evidence that distinguishes a correct result |
|---|---|
| Frozen waves, then advancing phases, body shown and hidden | Track face, cargo and background features inside transmitted rays. Compare with the predicted refracted direction and a disabled-refraction control. Outside the window reject direct leakage. Exclude the transition band from both masks and inspect it in motion. |
| Air, deep, split, entry and exit | Compare contour continuity, water path attenuation and return to dry colour. Check moving footage for one-frame switches and double images. |
| Lens before and behind fire, same-form pair, unknown material, reversed submission | Compare visible contribution in covered regions and blocked controls. Verify magnification of a feature behind the lens, not just a bright rim. |
| Rock edge, screen edge, camera swap and excess layers | Check foreground stability, missing taps, overflow count and stale frames. |
| Low and high burn at depth, surfacing and form change | Track background motion in shell, plume and cool regions against heat-off footage at matched wave phases. Count rising bubbles, inspect release and termination, measure warm receivers and verify cleanup. |
| Dry, typical play and worst visible overlap | Report baseline and candidate median and p95 GPU frame time after warmup, peak target memory, resolution, hardware and additional draw calls. |

Derive new tolerances from repeated controls and record them before judging the candidate. Keep existing targets intact. Isolate at most two parameter groups per visual round. Use feature motion and visibility metrics plus matched playback. A successful validator checks the proposal structure only.
