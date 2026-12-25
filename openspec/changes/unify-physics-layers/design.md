## Context

World geometry may also block the camera. Combat distinguishes selectable areas from inset solids. Numeric presets and form data must keep loading.

## Goals

Use the existing physics layer script for masks, project settings for editor labels and focused checks for agreement. Preserve native Godot filtering and keep unassigned bits free.

## Decisions

Expose single bits and named unions through the constant-only PhysicsLayers class. Generators own membership at construction, including mesh colliders and preset fixtures. Scene entry and reparenting never change layers. Use World for pass-through details and Solid World for camera obstacles. State changes restore the intended full layer set. Preserve caller-provided contact masks and verify existing serialized properties without rewriting scenes.

## Risks

A layer number can be mistaken for a mask. Verify editor names, bit positions, real query hits and runtime transitions. Roll back the names and references together if a mismatch appears.
