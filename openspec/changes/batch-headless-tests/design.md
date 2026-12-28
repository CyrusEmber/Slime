## Decisions

Python owns discovery, deadlines, output validation and recovery. Godot owns
fixture lifetime and reports completion with a numeric exit status. Use an
explicit test base class so new SceneTree scripts remain isolated by default.
Replace the script on the live tree between cases to reset member variables.
Remove fixture nodes before loading the next script. Keep batches bounded
because engine singletons and resource caches survive a script change.
Keep tests requiring custom clocks, save directories or command lines separate.
Measure elapsed time and launch counts alongside results to guide further work.

## Timing and geometry

Group tick-driven checks separately with the existing fixed 60 FPS option.
The physics step and simulated durations stay unchanged. Keep impact audio on
the real clock because the audio mixer needs wall time to release its voices.
For the gate survey, index triangles by the grid cells their expanded bounds
touch. Retain the exact triangle tests, sample spacing, world seeds and tolerances.

## Gameplay integration

Use a separate gameplay batch for the default play entry. The surface survey
only reads terrain, wildlife exercises remote animals, and background simulation
works on crops and pickups. Their headless assertions can run at physics frame
five on the same den entry without advancing the world between probes. A repeated
probe or a different scenario requires a fresh scene. Keep the batch driver
outside the script being replaced. Share only deterministic preparation data
between fresh entries. Never keep a live player or inventory across scenarios.

The gameplay fixture supplies sampled ground arrays and vegetation transforms
to the normal scene builder. It compares generated terrain channels, water,
sites and road reservations for the batch and masks for each cell. Drop the
binding after scene construction so gameplay refreshes run the real generator.
Standalone runs bypass this cache. The five-case comparison in the Windows
guide went from 130.3 s in five processes to 59.2 s with three scene builds.

## Static world preparation

Use a batch-private temporary directory for the existing relief, capital recipe,
tree, collision and draw caches. Keep one island mesh template, height probes,
occlusion data and partitioned collision faces in memory. Match the generated
geometry inputs before reuse. Each build binds its own material, sampler, shapes
and physics bodies. The direct entry stays eager. Without an explicitly supplied
cache the normal single run, editor and slot scheduler keep their original paths.

The water bed stores unmodified RF pixels keyed by the island geometry, extent
and graded heights. Each scene reapplies its own reef stamps. Mill, timber and
pottery recipes store the capital geometry format plus village contact bins,
work anchors, pickups and mill sleeping assignments. Rehydrate them before
planting, actor binding or joint remapping. Avoid creating a directory for a
batch comprising only distinct probes of one live den.

Snapshot a successful mainland survey before mounting the world. Restore copied
grades and routes against a new field only for matching inputs. Keep forest
geometry, validated food and plant data, form prototypes and the offline
pilgrim fit within one batch. Bind new materials and instantiate all actors.

Cache vegetation buffers, clearance and village mesh templates before gameplay.
Mount static shapes directly on fresh bodies in batch tests where no logic
addresses individual collider nodes. Preserve transforms, shape order, layers,
surface tags and the normal standalone hierarchy. Keep room bindings local.

Prepare forest resources on the main thread, then run capital and cover preparation
against the accepted survey while detached samplers build bed strips. Join all
jobs before releasing the scene. Cache local five-ring geometry by seed and
reuse verified resident navigation in the private batch directory. Recreate
actors, physics owners, guard checks and night route objects in every scene.

Keep pristine beach prop and hinterland mesh templates in the gameplay fixture.
Use the pilgrim's existing low detail mode only for headless gameplay batches.
Measure elapsed time from scene readiness to teardown separately from setup
and cleanup, with the number of physics ticks for context.
