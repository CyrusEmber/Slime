## Approach

Settlement generators supply furnished beds in site coordinates. DailyLife reserves one destination per resident, checks routes against the physics world and adds bunks only in room slots checked against doorways, furniture and aisles. The home terrace supplies a cabin beside the camp and the spring pier encloses a side room under its roof. A missing reachable bed is a generation error. Check unique bed assignments in world space to include cross-site workers. NightRoute owns travel and bed pose. Guard selectors keep priority over breaks and return through the entrance before resuming their grid. The mill keeps its existing lanes. Solitary actors use the same transform as batched workers.

## Verification

Exercise every populated site in the playable entry, plus both deck layouts. Check that sleeping follows arrival, waking reverses travel and patrol coverage survives shift changes. The prison guard uses the same duty clock and wakes into its encounter tree when a player is detected. Other creatures keep their own behavior.
