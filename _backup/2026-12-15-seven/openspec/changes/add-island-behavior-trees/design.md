## Context

The order of contested pickups and the single village warning are observable gameplay. The two generated scenes cannot acquire authored AI subscenes.

## Decisions

Use one shared .tres per species, instanced by manual BTPlayers on the actors. A dynamic selector checks ordered sequences on each physics step. Conditions read live state. The chosen action always finishes one step, including waits and blocked motion. This prevents fallthrough, stale targets and duplicate updates. Store persistent progress in existing gameplay objects. Keep a private blackboard per actor for context.

The colony refreshes pickups before the home decision and advances the rabbit afterwards. The follower runs last. The outpost samples the player once, updates residents in array order and resolves one shared pulse after all decisions. Preserve form-change guards and existing thresholds.

## Risks and verification

GDExtension requires editor discovery on a fresh checkout. Test import with Godot 4.7.2 Mono. Check independent players and interruptions in Godot, then run integration tests. Revert the actor wiring and resources together if the dependency must be removed.
