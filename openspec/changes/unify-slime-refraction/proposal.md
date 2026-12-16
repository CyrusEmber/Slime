# Unify slime refraction and visibility

## Why

An underwater camera currently loses airborne slime pixels even where the ocean transmits the sky. The space lens and fire gel read an opaque scene copy that omits each other and transparent water. Local priorities solve individual overlaps until a new form or effect enters the view. The current camera probe even rewards complete disappearance above the waterline.

## What Changes

- Give each view one owner for visibility, refraction and water attenuation. Every slime, companion, carried item and attached effect uses the same depth and medium rules.
- Show the opposite side through moving waves in both directions. Preserve total internal reflection, opaque occlusion, the space lens and the readable gel face.
- Let hot submerged fire generate rising bubbles, local distortion, buoyant heat plumes and warm illumination. Reserve steam and surface disturbance for surface contact.
- Make an unseen material and reversed draw order part of regression coverage.

## Capabilities

### New Capabilities

- [slime-refraction](specs/slime-refraction/spec.md) defines the shared optical contract, including onboarding and acceptance checks.

### Modified Capabilities

None. This adds coverage to [water-surface](../../specs/water-surface/spec.md), [water-immersion](../../specs/water-immersion/spec.md), [water-slime-appearance](../../specs/water-slime-appearance/spec.md) and [space-slime-follower](../../specs/space-slime-follower/spec.md). Coordinate the shared moving boundary with [adapt-crest-for-slime](../adapt-crest-for-slime/specs/water-surface/spec.md).

## Impact

Godot 4.7.2 Forward+, the existing Crest camera and materials, slime visuals, GPU probes and module guides. Keep the two generated entries, current resolution, gameplay, physics, heat controls, wave solver and visual thresholds. No new playable form or general renderer replacement. [Design](design.md) separates the required behaviour from the GPU prototype. [Tasks](tasks.md) separate implementation, verification and acceptance.
