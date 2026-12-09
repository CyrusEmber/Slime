# 0001 — Slime movement via velocity-target impulse

> date: 2026-12-09
> status: decided

## Context

Soft body has no single rigid contact point; many vertices touch ground at once and static friction locks them. A continuous force only deforms the contact surface.

## Options considered

- **A** — constant force each frame. 5 N cannot push the 1 kg box; 6 N penetrated 8 cm; 8 N, 13.6 cm.
- **B** — velocity-target impulse at the body center, clamped to `acceleration × delta`, multiplied by `total_mass`.

## Decision

B. Measured: 4.13 m in 2 s at 2.11 m/s cruise; box pushed 4.96 m, peak 3.03 m/s.

## Consequences

Horizontal impulse only; gravity and solver own vertical motion. Mass changes must not alter behaviour.

## Reopen when

Movement needs mid-air control or push force beyond the impulse model.
