## Decisions
Resolve damage and impulses once before feedback. Emit kind, participants, world point, direction and magnitude. Use a local physics tick budget per participant, merging overlaps by maximum remaining duration. Sleep the slime while suspending control, preserve collision queries and pause enemy animation, movement and AI. Release on expiry or teardown.

Start with two to four ticks for pounce by impact energy and four for melee counters at 60 Hz. Ranged hits may publish without holding the shooter. No global slow motion, camera shake or sound changes.

## Verification
Compare the same club counter at fixed frame rate, check physical displacement, independent world updates, and run combat regressions.
