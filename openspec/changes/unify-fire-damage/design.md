## Context

The kiln already emits through HeatField. Campfire also gathers the player and companions and advances oil. Keep the existing contact geometry and settings.

## Goals / Non-Goals

Allow a new fire source and a new vulnerable receiver to work together without either knowing the other's type. Avoid a general damage framework, temperature grid or new tuning pass.

## Decisions

1. Gather active sources once per physics step before resolving receivers. Reuse HeatField segments, emitter exclusion and strongest contact. Fire intensity scales the Fire body's output. A newly burning actor contributes from the next snapshot, so chain reactions are independent of iteration order.
2. Reuse the existing simulation tick. Move target selection out of campfire-specific logic. Each participating receiver supplies identity and bounds and receives simulation delta, local contact point and power, including zero power for cooling. Remove participation on despawn. Keep presentation separate.
3. Keep accumulated exposure per receiver. Use existing cooling, injury threshold and contact loss. Offer exposed film ignition first, then resolve dry injury only if ignition did not occur. Oil owns fuel and scheduled burn loss. Apply volume loss once through existing actor paths.

## Risks / Trade-offs

Strongest contact ignores weaker simultaneous fires but keeps damage independent of overlapping flame geometry. Test body rebuilds and pause for lost exposure or duplicate registration. Compare both actor paths to the existing oil and Water checks.
