# Adapt Crest to Slime's island water

## Why

Use Crest’s own interaction components and example settings to review how the player floats and generates waves in the island water. Leave effects outside those components out of the player interaction.

## What Changes

Use the Crest 5.10 defaults for the renderer, optical material, spectrum and interactions. Enable Dynamic Waves for player contact. Bind the existing island, Godot camera and body transforms to those inputs. Use the 1.4.7 Beach solver on the existing bed and the River preset on a separate channel. The GM controls travel and water selection independently.

| Capability | Review question | Depends on |
|---|---|---|
| [1. Runtime and queries](specs/water-runtime/spec.md) | Can the island run on game assets and return a trustworthy sample? | Verified reusable passes |
| [2. Water domains](specs/water-domains/spec.md) | Does one Crest ocean cover the island and the sample districts? | 1 |
| [3. Surface and cascades](specs/water-surface/spec.md) | Do near contacts, distant waves and underwater views agree as the camera moves? | 1, 2 |
| [4. Shallows and wet ground](specs/water-shallows/spec.md) | Does Beach run from game resources without additional dependencies? | 2, 3 |
| [5. Immersion](specs/water-immersion/spec.md) | Does the player receive the imported FloatingObject lift and drag? | 1–4 |
| [6. Ripples](specs/water-ripples/spec.md) | Does the default sphere input produce waves during travel and after release? | 3–5 |

## Impact

Three new capabilities cover runtime, domains and shallows. Three deltas extend the adopted [surface](../../specs/water-surface/spec.md), [immersion](../../specs/water-immersion/spec.md) and [ripples](../../specs/water-ripples/spec.md) contracts. The [shared contracts](contracts.md) define units, ownership, coupling and measurement rules. Keep existing thresholds, fixture conditions, resolution and existing entry points. The [design](design.md) identifies decisions that require review before implementation. The [tasks](tasks.md) separate implementation, evidence and player acceptance.

The [5.10 reference](../archive/2026-12-15-add-parametric-water/proposal.md) documents the eleven available layers and sample configurations. Wakes enables three. Crest is the only island renderer. Earlier renderers are documented by saved screenshots. Earlier measurements for domains, shallow water and contact viewpoints describe retired experiments.
