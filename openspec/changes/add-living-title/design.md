## Decisions
The presentation controls the map, initial population and camera. It never sets a resident's mood, activity or pose. The unoccupied nursery does not offer travel, chores or rides on an absent player. It shares normal birth sizes and growth bounds, decisions, play objects, fatigue and invitations. No gameplay input or offline simulation runs in this world.

## Interfaces
Colony owns residents and behaviour ticks. Nursery senses facilities and player presence where available. HomeSocial owns invitations. The island viewport owns World3D, camera, sunset rig and menu-local weather. The journal remains the sole entry point to saved games.
