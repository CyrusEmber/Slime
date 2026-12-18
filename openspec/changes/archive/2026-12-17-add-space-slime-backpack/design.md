## Context

The player grid maps pickup IDs to visible positions. Cargo and recipes operate on the player's carried instances.

## Goals / Non-Goals

Keep both grids visible during a drag. Preserve pickup identity and the existing form limits. Leave automatic routing, adjacent reactions and upgrades for later.

## Decisions

Use eight nullable pickup references in row order for the companion. Scope drags to a single HUD. Stage the player layout before the load signal refreshes both grids. On rejection restore the original layout. An item entering the player bag goes through normal cargo attachment.

## Risks / Trade-offs

Companion items survive player respawn while she follows continuously. Revisit this rule when she can wait at the death site. Inventory persistence across game restarts is out of scope.
