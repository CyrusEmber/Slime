## ADDED Requirements

### Requirement: Shared activity levels
The world service SHALL provide L0 through L4 and common per-channel cadence presets without dispatching by species or item type.

#### Scenario: Distance and visibility change
- **WHEN** an active routine moves from 24 m to 64 m and then beyond 64 m from both observers while visible
- **THEN** it receives L0, L1 and L2 respectively, subject to the owner's original activation bounds

#### Scenario: Occluded routine
- **WHEN** a distant active actor is reliably unseen and cannot safely sleep
- **THEN** its routine preset runs at 1 Hz in L3 and its pose receives no periodic calls while gameplay sensing continues

#### Scenario: Unknown observation
- **WHEN** a view changes or no valid visibility data exists
- **THEN** the service assumes possible visibility and preserves the owner's original activation boundary

#### Scenario: A crop notifier has not been drawn
- **WHEN** a distant growing crop registers a visibility notifier and another physics step runs before the next draw
- **THEN** individual and batched updates retain the distance level until a draw makes the notifier usable, after which a confirmed offscreen crop can enter L3

### Requirement: Independent work channels
The scheduler SHALL own cadence, phasing and elapsed game time while the owner retains action semantics, authoritative events and fixed-step duties.

#### Scenario: Reusing an action
- **WHEN** a routine decision is not due
- **THEN** the current action advances exactly once with the original physics delta and the decision is reused

#### Scenario: Concurrent urgent reasons
- **WHEN** escape ends while an injury still demands urgent execution
- **THEN** the affected channel remains at L0 until all urgent reasons clear

#### Scenario: Distinct views
- **WHEN** a wall hides an object from the main camera but its shadow or reflection contributes to a view
- **THEN** the relevant pass retains the contributor and gameplay collisions remain unchanged

### Requirement: Safe suspension and recovery
The service SHALL remove L4 work from periodic dispatch only with explicit permission and a reliable wake source, and invalidate stale registrations on unload.

#### Scenario: Crop matures during suspension
- **WHEN** visual work sleeps through a harvest deadline and the world is saved and restored
- **THEN** the harvest exists exactly once and the first visible frame reflects the current growth state

#### Scenario: Water reaches a resting pickup
- **WHEN** a remote pickup moves or loses its dry clearance
- **THEN** the original contact checks resume in the required physics step regardless of camera visibility

#### Scenario: World replacement
- **WHEN** a delayed event targets a handle from a previously unloaded world
- **THEN** no work is dispatched to a replacement object

### Requirement: Auditable scheduling cost
The service SHALL report candidate visits, due work, dispatches and scheduling cost separately from business execution.

#### Scenario: Dormant population grows
- **WHEN** dormant regions are added without changing active candidates or due events
- **THEN** normal steady-state dispatch does not iterate every dormant registration

#### Scenario: Remote crop wake candidates
- **WHEN** a stable roster contains distant groups outside the expanded frustum and both observers' wake ranges
- **THEN** the query skips disjoint groups before per-plot checks and returns the same ordered wake list as a full scan, including the 64 m boundary

#### Scenario: Isolating dispatch overhead
- **WHEN** individual and batched dispatch are compared
- **THEN** both receive the same ordered due work, timestamps and inputs and the report includes grouping, execution and commit costs

### Requirement: Phase-safe batching
The service SHALL support batches of compatible work in the original execution phase while preserving per-item elapsed time, owner ordering and single execution.

#### Scenario: Different cadences share one batch
- **WHEN** two pose updates with different last-execution times become due on the same step
- **THEN** the handler receives each member's elapsed time and recovery flag and neither item runs through the individual path as well

#### Scenario: Multiple sources nominate one task
- **WHEN** a spatial transition, an urgent reason and a periodic slot nominate the same channel in one step
- **THEN** it runs once and independent authoritative events retain their distinct identities

#### Scenario: Growing crops return on a dispatch step
- **WHEN** unloaded crops resume before the current step's visual dispatch
- **THEN** each returning crop receives one growth update at its current progress in owner order, including when the individual fallback is active

#### Scenario: Order-sensitive work
- **WHEN** wildlife or pickup selection is batched
- **THEN** direct sensing precedes group communication, movement retains the original write order and equal-distance pickups retain the original tie breaker

#### Scenario: Removal during dispatch
- **WHEN** an earlier member removes a later member and its slot is reused
- **THEN** the stale handle is skipped and the new member cannot inherit the removed member's pending work

### Requirement: Authoritative deadlines and fallback
The owner SHALL retain authoritative state and prevent duplicate effects when deadlines change, a module falls back or deferred results arrive late.

#### Scenario: Growth rate changes during sleep
- **WHEN** a sleeping crop changes growth rate and later reaches maturity
- **THEN** time before the change uses the prior rate, the old deadline is invalidated and exactly one harvest is produced

#### Scenario: Fallback with work in flight
- **WHEN** a module restores its original owner before an outstanding calculation returns
- **THEN** stale results cannot overwrite current state and consumed events, active urgent reasons and pending deadlines remain consistent

### Requirement: Compact activity storage
The first release SHALL store live candidate positions, extents, levels and deadlines in contiguous field arrays with generation-checked handles independent of storage order.

#### Scenario: Slot reuse after migration
- **WHEN** a candidate moves between cells, another is removed by swapping and the vacated slot is reused
- **THEN** all surviving handles resolve to their own fields, stale handles fail and dispatch retains the owner's semantic order

### Requirement: Event-driven deadlines
The first release SHALL drive crop maturity with a shared cancellable game-time queue independent of visibility and periodic work.

#### Scenario: No due crops
- **WHEN** the next maturity deadline is in the future
- **THEN** maturity dispatch does not poll all crops and visual sampling cannot trigger a second harvest

#### Scenario: Simultaneous deadlines after pause
- **WHEN** two valid events share a deadline with a cancelled event and play resumes after a pause
- **THEN** paused time contributes no progress and only the two valid events fire once in stable business order at their game-time deadline

### Requirement: Stable staggered scheduling
The first release SHALL share deterministic phase assignment across routine AI and at least one non-AI channel using stable business identities.

#### Scenario: Different registration orders
- **WHEN** the same identities are registered in a different order under the same cadence and clock
- **THEN** each identity retains its phase, periodic work is distributed across available slots and an urgent wake cannot double-dispatch an already due channel

### Requirement: Shared environment snapshots
The first release SHALL supply immutable versioned inputs to at least two distinct gameplay owners and scope observations by world, phase, region and view.

#### Scenario: Shared reads and camera transition
- **WHEN** two owners need the same observations in one phase and a camera switch invalidates the view
- **THEN** they reuse the original capture while valid and subsequent consumers cannot use the old view as current or replace local contact samples with shared regional values

### Requirement: Native and multithreaded execution
The first release SHALL integrate script reference, single-threaded C++ and multithreaded C++ paths for the same live candidate distance and base level workload. It SHALL measure preparation, queueing, waiting, computation and commit and verify actual use of multiple worker threads on a supported build.

#### Scenario: Deterministic threshold decisions
- **WHEN** the three paths process identical inputs including empty batches, negative coordinates and positions around both range boundaries with different worker completion orders
- **THEN** candidate membership, levels and owner-visible order match the reference and workers access only immutable inputs and disjoint outputs

#### Scenario: Late worker during unload
- **WHEN** a worker finishes after synchronous fallback or world replacement
- **THEN** the result is rejected without duplicate effects and the input storage remains valid until all readers have exited

### Requirement: Global frame budget
The runtime SHALL share a single noncritical work allowance per rendered frame across streaming, presentation activation, shadow cache work and reclamation. It SHALL account for overruns and bound deferral without changing authoritative simulation.

#### Scenario: Simultaneous activation
- **WHEN** multiple physics steps, a door opening and queued decoration work occur in one rendered frame
- **THEN** the allowance is issued once, contacts and deadlines remain on time, and deferred work is completed, explicitly degraded or reported overdue without silent starvation

### Requirement: Presentation capacity and pooling
The runtime SHALL budget high-detail presentation independently of activity cadence and reuse presentation instances without transferring authoritative state.

#### Scenario: Crowded settlement and reuse
- **WHEN** near residents exceed the presentation budget and a pooled visual is reassigned
- **THEN** critical actors retain necessary presentation, overflow is reported and the new resident inherits no stale signals, targets, materials, animation or sounds while each identity retains its inventory

### Requirement: Memory and graphics residency
Resource owners SHALL track separate CPU and GPU budgets with high and low watermarks, deduplicate shared allocations and account for in-flight and retiring resources.

#### Scenario: Repeated crossings under pressure
- **WHEN** repeated crossings raise tracked residency above the high watermark
- **THEN** speculative requests are curtailed, unused resources are reclaimed without releasing live references, retiring allocations stay charged until safe and normal prefetch resumes below the low watermark

### Requirement: Room lighting and shadow budgets
The runtime SHALL evaluate room openings, light receivers, static cache reuse and dynamic casting separately for the spawn chamber and kingdom lighting paths.

#### Scenario: Opening with a contributing offscreen caster
- **WHEN** a door exposes outdoor receivers while an offscreen caster contributes to a visible surface
- **THEN** the first exposed frame retains required lighting, player shadows and reflected contributions, and per-light budget and cache decisions are recorded

#### Scenario: Terrain shared across directional cascades
- **WHEN** the shore camera exposes terrain in more than one directional shadow split
- **THEN** terrain retains its caster geometry and shoreline clipping in every required split, while depth-only shadow draws skip surface shading and the visible image matches the full-material reference

#### Scenario: Foliage, rocks and shoreline buildings cast shadows
- **WHEN** a directional cascade contains foliage, valley rocks or shoreline building components
- **THEN** depth passes preserve wind deformation, alpha cutouts, burned leaf edges and mirror clipping while omitting colour-only weather work, with the same shadow geometry and visible output as the full-material reference

### Requirement: Configuration hot reload
The runtime SHALL validate and atomically publish versioned scheduling and budget presets at safe phase boundaries with rollback and save isolation.

#### Scenario: Reject and revert
- **WHEN** an invalid edit is followed by a valid edit and a rollback with jobs in flight
- **THEN** the invalid version never takes effect, consumers see whole versions only, stale work is revalidated and deadlines, urgent reasons and player saves are preserved

### Requirement: Unloaded region persistence
The world SHALL preserve authoritative identity and settle deterministic growth and production exactly once while regions are unloaded using elapsed game time and actual inputs.

#### Scenario: Save and restore during absence
- **WHEN** the player leaves, saves while the region is unloaded, pauses or exits, restores and returns
- **THEN** identity, inventory, yields and deadlines match a resident simulation over the same game time, with no wall-clock progress or duplicate owner

### Requirement: Automated traversal and heatmaps
The performance tools SHALL run repeatable traversal routes, validate checkpoints and link position and direction heatmap cells to replayable frame intervals and configuration versions.

#### Scenario: Contact resumes after the return waypoint
- **WHEN** a shore diagnostic reaches the dry waypoint but the body ends the observation in contact with water
- **THEN** the report retains the observed transitions, rejects dry-exit acceptance and cannot be used as a real-time performance reference

#### Scenario: Partial route and sparse samples
- **WHEN** a traversal stalls or misses a checkpoint
- **THEN** the route fails, missing or sparse coverage is marked and the partial result cannot replace a valid baseline

#### Scenario: Inspect a slow interval
- **WHEN** a tester selects a sampled hotspot on a completed route
- **THEN** the report exposes sample count, frame distribution, direction, associated events and a reproducible replay reference

### Requirement: Incremental invalidation
The first release SHALL coalesce repeated changes and recompute affected dependencies only.

#### Scenario: Several edits touch the same record before commit
- **WHEN** several edits touch the same record before commit
- **THEN** the committed result matches full recomputation and unrelated records are not rebuilt

### Requirement: Resource sharing
The first release SHALL deduplicate immutable resource variants and isolate writable instance state.

#### Scenario: Two regions request the same variant and one unloads
- **WHEN** two regions request the same variant and one unloads
- **THEN** the payload is loaded once, the remaining reference stays valid and mutations cannot leak between instances

### Requirement: Predictive streaming
The first release SHALL prioritize prefetch using movement and measured readiness latency within residency budgets.

#### Scenario: The player reverses direction or teleports
- **WHEN** the player reverses direction or teleports
- **THEN** stale predictions yield to the actual destination and required contacts are ready before play resumes

### Requirement: Pipeline warmup
The first release SHALL prepare representative pipeline variants before first use and retain a normal creation path.

#### Scenario: Crossing the waterline after sheltered loading
- **WHEN** the player loads a dry sheltered view and later triggers air transmission
- **THEN** the loading pass cannot contribute visible pixels, the first transmitted image uses the current full viewport size and a wet or already prepared view is never replaced by a warmup target

#### Scenario: Empty precipitation batch
- **WHEN** all otherwise eligible airborne MultiMeshes have zero visible instances and no other receiver contributes
- **THEN** the optical layer does not submit a live transmission view and restores it on the first eligible nonempty batch

#### Scenario: A variant misses warmup or preparation fails
- **WHEN** a variant misses warmup or preparation fails
- **THEN** the correct material still renders and compilation misses and first-use frame times are recorded

### Requirement: Physics query batching
The first release SHALL batch compatible queries within the original physics phase without reducing precision.

#### Scenario: Queries use different masks or exclusions or a body moves between phases
- **WHEN** queries use different masks or exclusions or a body moves between phases
- **THEN** each result matches its sequential reference and invalid candidates are refreshed before use

### Requirement: Building cluster HLOD
The first release SHALL provide distant building proxies while retaining gameplay collision and interaction state.

#### Scenario: A camera approaches an opening or a proxy is unavailable
- **WHEN** a camera approaches an opening or a proxy is unavailable
- **THEN** the required detailed view is restored without holes, duplicate geometry or changes to collision

### Requirement: Hierarchical navigation
The first release SHALL combine region routing and local navigation with versioned traversal-aware route caching.

#### Scenario: A gate closes or an agent needs different clearance
- **WHEN** a gate closes or an agent needs different clearance
- **THEN** invalid segments are rejected before use and the agent replans or reports no valid route

### Requirement: Automated regression localization
The first release SHALL narrow repeatable regressions using comparable revisions and isolated replay.

#### Scenario: Measurements are noisy or a revision cannot be built
- **WHEN** measurements are noisy or a revision cannot be built
- **THEN** the report preserves the last good and first bad bounds when available, flags uncertainty and leaves the workspace and baseline intact

### Requirement: Baked material inputs
The renderer SHALL bake static stone inputs while evaluating changing wetness and lighting at runtime.

#### Scenario: Moving across stone seams
- **WHEN** the camera moves under changing light and the bake becomes unavailable
- **THEN** the live material preserves detail and wetness without new seam flicker and the reference path remains usable

### Requirement: Particle budgets
Effects SHALL prioritize gameplay cues when allocating weather and fire particles.

#### Scenario: Combat in heavy weather
- **WHEN** rain and fire exceed the budget as an attack starts
- **THEN** the attack cue survives, cosmetic emissions stay within their allocation and recover when pressure falls

### Requirement: Dynamic resolution
The renderer SHALL bound 3D scaling with hysteresis and keep UI resolution independent.

#### Scenario: Load oscillates near the target
- **WHEN** GPU load crosses the target repeatedly then recovers
- **THEN** scaling respects bounds and hysteresis, UI stays sharp and fixed-quality acceptance holds the configured scale

### Requirement: Audio virtualization
Audio SHALL preserve warning priority and playback time when voices are virtualized.

#### Scenario: A listener returns to a crowded area
- **WHEN** ambient loops and one-shot sounds lose audible slots and later regain capacity
- **THEN** warnings remain audible, loops resume at the expected offset and expired one-shots stay silent

### Requirement: Adaptive quality
Quality management SHALL honor manual choices and quality floors while adapting presentation settings.

#### Scenario: Automatic mode is disabled under load
- **WHEN** a player locks settings or a fixed-quality benchmark starts
- **THEN** adaptation stops, the chosen settings hold and simulation thresholds remain unchanged

### Requirement: Shared group perception
Nearby agents SHALL share broad-phase perception candidates within a valid world phase while retaining individual decisions.

#### Scenario: Only one guard sees a threat
- **WHEN** two guards share candidates across a sight obstruction
- **THEN** each guard matches its independent visibility and danger checks and the original alert order is preserved

### Requirement: Shared animation poses
Animation SHALL reuse compatible skeleton poses and isolate actor-specific reactions.

#### Scenario: One resident is hit
- **WHEN** residents share a pose and one changes phase or takes a hit
- **THEN** the affected actor leaves the shared pose without moving its peers or breaking expected foot contacts

### Requirement: Vectorized distance classification
Native batch classification SHALL support SIMD with a scalar fallback and identical ordered results.

#### Scenario: A partial vector crosses a level boundary
- **WHEN** a batch contains tail elements and distances around 24 m and 64 m
- **THEN** every level and index matches the scalar reference and unsupported devices use the scalar path

### Requirement: Dense cell BVH
The spatial index SHALL support BVH pruning in dense cells with a conservative grid fallback.

#### Scenario: Objects move during a rebuild
- **WHEN** an item crosses a cell boundary or is removed before a rebuild completes
- **THEN** exact results match the grid reference in stable order without stale or duplicate identities

### Requirement: Potentially visible sets
Visibility SHALL use precomputed room sets with per-view conservative fallback on topology changes.

#### Scenario: A closed doorway opens
- **WHEN** a door opens while the main and reflected views face different rooms
- **THEN** each view includes newly reachable geometry in its first visible frame even while sets are stale

### Requirement: Distant impostors
Distant scenery SHALL support view-dependent impostors with geometry fallback and independent collisions.

#### Scenario: Approaching a distant grove
- **WHEN** the camera circles a grove then crosses the transition distance with a missing atlas
- **THEN** geometry remains available without missing silhouettes, duplicate shadows or changed collision results

### Requirement: Temporal upscaling
The renderer SHALL support temporal upscaling with validated history and a native-resolution fallback.

#### Scenario: A camera teleports across water
- **WHEN** the camera cuts, teleports or changes render scale near a transparent slime
- **THEN** invalid history is rejected and unsupported configurations restore the native reference path

### Requirement: Performance editor plugin
An independent editor plugin SHALL expose cross-scene performance inspection and reversible preset previews through validated configuration.

#### Scenario: A preview is undone
- **WHEN** an editor user changes scenes, submits an invalid preset, undoes a preview or disables the plugin
- **THEN** invalid edits have no effect, previous settings can be restored and gameplay runs without the plugin or save changes

### Requirement: Integrated acceptance
Each required capability SHALL have live gameplay evidence, automated correctness checks, comparative cost measurements and verified recovery before first-release acceptance.

#### Scenario: Capability present only in an unrelated module
- **WHEN** a prototype, a loading thread, a native physics module or a separate packed array exists without live integration into the corresponding activity workload
- **THEN** the capability remains incomplete regardless of the prototype's benchmark
