# Water reflection trials

## Visual target

Use the second photograph from the discussion for calm water. Follow the thin warm reflection where it bends around a smooth dark face. Use the first for disturbed water. Look for short highlights clustered on folds with quieter gaps between them. Preserve the island's teal depths and warm sky. The photographs have different focus and exposure, so their black levels and lens blur are poor targets for gameplay.

## Baseline and decisions

Start from the current 12 displaced waves and 12 shading waves, including the existing gust modulation. Capture this state before editing. Retain this original comparison throughout. For each trial, also compare to the last accepted build. Limit a controlled round to two parameter groups. Keep the camera, weather, exposure, water phase sequence, seed and resolution fixed.

Present matched views, normal-speed motion, measurements and costs after each trial. Wait for the player's verdict before continuing. Keep advances the baseline. Revise repeats the trial against the same baseline. Drop removes that trial's changes and leaves the prior baseline in place. If a trial is dropped, adjust the pending requirements before archive. Do not introduce permanent rendering modes just for comparisons.

## Trials

### 1. Reflection and transmission

Trace the contributions from the reflected sky, refracted scene, water colour and engine lighting in `islet_water.gdshader`. Check for extra illumination of an already lit reflection. Tune the relative contributions and the reflection filter separately. Preserve view-path absorption, grazing Fresnel, sky fallback and the existing planar reflection gate. Keep direct sunlight and all wave inputs fixed.

Compare a reflected shore edge and an unobstructed sky reflection outside the sun path. Record the width of a matched edge transition and the dark and median water luminance. Check that any gain in definition survives camera motion and that the submerged slime contour and reef remain visible.

### 2. Local patches of short waves

At the accepted optical settings, vary the strength and coverage of the existing short waves in moving world-space patches. Keep wavelengths, headings and broad displacement fixed. Reduce local shading slopes and their unresolved variance together in smooth areas. Preserve the independent wake gradients, foam and spray.

Track neighbouring smooth and rippled patches through time. Compare local brightness variation within each at comparable distances. Check that the contrast between them moves with the water, survives a camera pan and has no visible mask boundary. Verify that the wake remains legible in both.

### 3. Directional ocean spectrum

Keep the patch distribution and long swell fixed. First trial a seeded, band-limited directional spectrum sampled into the existing shading components in `water_waves.gd`. Derive each component's amplitude from the energy in its wavelength and direction interval. Start with matched total short-wave slope variance so a strength increase cannot masquerade as improved distribution. Document the chosen spectrum, units, cutoffs and directional spread.

Use resolved slopes for reflection and carry unresolved variance into roughness once. Compare foreground streak length, repeated patterns and distant shimmer at normal speed. Record frame time and any additional texture memory. Consider a precomputed multiscale slope texture only if discrete samples still repeat visibly. A full FFT solver would require a separate decision.

### 4. Water-specific sunlight

Keep the accepted surface and environment reflection fixed. Evaluate direct sunlight using the existing key direction, colour, intensity and angular size, the resolved surface orientation and the remaining slope distribution. Account for the engine's direct specular contribution so the sun appears once. Preserve shadows and the weaker light under rain. Check the optical fallback with the planar mirror off.

Compare the extent of the largest connected near-white highlight and the gaps between bright groups on a fixed transect through the sun path. Check warm colour around bright cores, smooth motion and the absence of isolated flashing pixels. Dimming the whole scene would invalidate this comparison.

## Evidence and regression checks

- Before trial 1, reproduce the low sunset view used in the discussion in an existing probe. The earlier diagnostic script was temporary. Record the transform, FOV, phase, frame size and water-only measurement regions. Capture calm water and a disturbed pass under the same sun. Hold the phase for stills and advance at 60 Hz for motion.
- Use `tools/shoot.gd` and `tools/round.py` for matched `hero`, `reef` and `beach` shots under the existing visual contract. Keep all adopted thresholds and resolutions. Apply shot targets to their designated views. For the sunset close-up, define sample locations and thresholds on the baseline and freeze them for the round. Report local diagnostics alongside the images.
- Use `probe_planar.gd` at 35° and 50° for reflection tiers and timing. Use `probe_wake.gd` with `horizon`, `swell`, `cruise` and `release` for distant water, beach alignment, swimming and coasting. Check the submerged view with `probe_underwater.gd`. Review sunset and rain in gameplay.
- Run `./verify.ps1 water_waves ripples splash water_entry buoyancy` for affected behavior. Record any failure. Inspect matched clips for shimmer or loss of detail even if metrics pass. Follow [Visual rounds](../../../../docs/playbook.md#visual-rounds) for attachment and promotion after acceptance.
