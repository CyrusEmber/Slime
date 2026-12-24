## Decisions
Use the existing body sound as the timing source. Resolve each support independently, with an audible water layer on submerged terrain. Package three mono variations per material and action, using a no-repeat selector. Scale surface presence and pitch with load or impact speed. Place the emitter at contact and keep it still when the slime moves.

Use generated dry elastic impacts for the primitive body. The original jump and squish cue IDs select short bright launches and lower landings. Keep field recordings confined to the surface layer.

## Verification
Exercise a real XPBD jump between two materials, blocked and cancelled inputs, secondary forms and voice cleanup. Record a matched audition in Godot and verify levels.
