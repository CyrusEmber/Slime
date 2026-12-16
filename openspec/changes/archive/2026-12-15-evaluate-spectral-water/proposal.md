# Evaluate water appearance and object interaction in four trials

## Why

Visual quality in play comes first. The aim is graceful reflections on calm water, broken highlights on moving folds and convincing contact with the slime and floating objects. Physical models are tools for achieving this. Keep the simpler implementation when the alternative offers no visible benefit.

In the latest sunset close-ups, smooth faces still look soft and the brightest ripples sometimes look outlined. At the 0.65 m camera, disabling the added warm band reduced the count of pixels above display luma 180 from 12,212 to 3,237. That observation motivates testing what the wave field and the actual light can produce independently. A narrow line alone cannot demonstrate a convincing wave.

## What Changes

1. Generate directional wind waves with a seeded GPU inverse FFT. Examine the moving surface under fixed lighting.
2. Transfer wave detail continuously between visible geometry, shading normals and the distribution of slopes smaller than a pixel.
3. Evaluate the sun and sky using that distribution. Check the result against measured sun-glitter statistics and the two visual references.
4. Couple the retained surface to the existing local water flow. Verify swimming, entry, coasting and floating driftwood. Check object contact in every earlier trial too.

Run one controlled trial at a time. Keep, revise or drop each result after matched review and player feedback. Measure the cumulative GPU cost against the original build. The proposed target is at most 2.0 ms extra per frame on the review GPU.

## Impact

- Extends `water-surface` and `water-ripples`. The likely changes concern the ambient wave provider, shared water and splash sampling, water shading, local flow integration and review probes.
- [The preceding optics experiment](../2026-12-16-refine-water-optics/proposal.md) excluded FFT displacement. Its latest revision is a comparison point with acceptance still pending. Preserve that change and its evidence.
- Keep the two generated entries, gameplay camera, exposure, weather presets, palette, buoyancy, contact thresholds and existing simulation resolutions. No new gameplay wind system, photographic blur or volumetric fluid solver.
- Exclude sluices, water release from reservoirs, free-flowing channels and changes to global water levels. Keep the existing local shallow-water simulation for contact.
