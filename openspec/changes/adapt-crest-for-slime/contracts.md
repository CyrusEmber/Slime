# Shared water contracts

These conventions govern the proposed gameplay water configuration. Observable obligations and acceptance scenarios live in the six capability deltas. The reference port retains its native channels. Convert at the provider boundary. Preserve existing OpenSpec fixture thresholds, resolution and units.

## Crest source comparison for every step

Before changing a water algorithm, setting or rendering pass, identify the matching source in the supplied Crest package and record its version, file, relevant function or lines, units and active preset. Trace the corresponding Slime path, including callers and consumers. If Crest has no equivalent, record the gap and the specific Slime requirement. Keep shallow 1.4.7 evidence separate from core 5.10.

Check the source behavior first. Isolate any required engine or gameplay adaptation and explain its effect before changing it. Discuss consequential departures with the player first. Compare each change against the same fixture and unchanged thresholds, recording both failures and improvements. A better measurement alone does not establish a correct port or player acceptance.

Keep the supplied Crest algorithms, pass order, sampling and blend operations intact, including operations that appear redundant. Put Slime ownership, terrain conversion, wet history and gameplay policy in adapters. If a result appears incorrect, compare the native inputs and outputs and discuss the discrepancy before changing the algorithm.

## 1. Space, identity and level

Use world XZ in metres, Y up, seconds, kilograms, cubic metres and newtons. A domain identifies a connected water body. A region inside it may change wave forcing, clarity or current. Resolve containment and connectivity from the generated bed and barriers before sampling. Exactly one owner publishes the surface at a point. A dry divide excludes remote water even below its rest level. An ambiguous overlapping configuration without an owner is a setup error.

| Quantity | Meaning |
|---|---|
| bed_y | Current world elevation of the solid bed used for blockage |
| level_y | World rest level including any local offset exactly once |
| surface_y | Final world elevation after inverse horizontal lookup, depth transition and contact displacement |
| depth | Water column thickness, max(0, surface_y − bed_y) inside coverage, zero on confirmed dry ground |
| clearance | Signed point Y minus surface_y for a valid column. Negative means submerged |
| shore_distance | Horizontal signed distance to the terrain shoreline, positive on the water side. Actual inundation controls wet contact |

A Crest displacement carrying the level offset already in Y must not add W again. Convert relative heights to world elevation once. Dry samples have no usable water plane. A point above a wet column is in air even though depth is positive. A wet mark never establishes coverage.

## 2. Time and queries

Each request and response carries domain and terrain revision, body and probe identity, contact generation, requested world position and filter width, source tick and simulation time. Return column status, surface position and normal, bed, depth, wave velocity and current with the same sample provenance. Stamp the time of the sampled state, not callback arrival. Reject superseded, out-of-order, out-of-range and wrong-generation results.

| State | Consumer behavior |
|---|---|
| Fresh wet or dry | Update forces from confirmed geometry. Publish entry or exit once for a confirmed change of point immersion |
| Briefly missing | Report unavailable. Within the validated age and travel limits, retain or extrapolate the last compatible estimate for continuous forces only. Never extrapolate across a barrier |
| Expired or never sampled | Discard the estimate. Use a current trusted domain/bed and rest-level estimate for bounded support if available, otherwise retire stale forces. Emit no crossing, spray or wave from fallback |
| Fresh again | Reconcile support without an impulse, compare to the last confirmed state of the same generation and emit at most one net transition. Never replay missed motion |

First sample, teleport, split, form replacement, domain discontinuity or invalidated geometry starts a new contact history. Reinitialize only the affected probes. A camera move or crossing a connected outlet preserves identity. Keep the fixed contact timestep and carry fractional time. A render frame with several simulation ticks consumes each contact interval once. Record prediction age, rejected results and recovery force.

## 3. Velocity and contact ownership

| Field | Definition in world m/s | Owner |
|---|---|---|
| body_velocity | Absolute local point velocity including translation, rotation and deformation | Body adapter |
| flow_velocity | Advecting current, including local shallow flow in its region | Water composition |
| wave_velocity | Local oscillatory motion with background transport excluded | Water composition |
| water_velocity | flow_velocity + wave_velocity, each counted once | Sample provider |
| relative_velocity | body_velocity − water_velocity for resistance against the incident water | Force consumer |

If a shallow solve already includes the incident motion, publish its total once and decompose only the residual. A total surface velocity from an adapter already includes flow. Never add flow to it again. Estimate wave motion at a consistent spatial or material reference with known time separation. Differencing heights along a moving probe path confounds travel over slopes with water motion.

**Body to solver.** Send absolute point velocity, wet footprint, signed displaced-volume change over the interval and contact identity. For Crest sphere inputs the existing kernel subtracts Flow once. Do not pre-subtract current in its caller. A different solver accepting relative input owns the conversion in its adapter and must skip downstream subtraction. Apply horizontal displacement compensation only once. For drag and contact feedback exclude the same freshly emitted impulse from the incident sample while preserving later physical returns. A prescribed impulse and motion-derived forcing may not both represent the same push.

## 4. Immersion and load

Clip the deformed body against the water, including the fully submerged case. Surface intersection supplies the ripple footprint. Enclosed submerged volume and its centroid supply buoyancy even without a waterline. A dry body has neither. For a stationary body at unit gain, target total hydrostatic lift is water density × gravity magnitude × submerged volume, applied through the centre of buoyancy. Preserve both total force and moment when distributing weights. Measure drag, dive input and impact forces separately.

Count carried mass once in the loaded mass. Count cargo volume once in effective submerged geometry, including any contribution already represented by skin expansion. On release remove both contributions from the carrier and transfer ownership to the released body in the same physics interval. Normalize overlapping probes against the actual contact area and volume. Partial immersion changes can generate displacement even at zero centre velocity. Fully submerged translation can impart drag without injecting net volume.

## 5. Coupling and accounting

The current Beach adapter reports shallow_depth in metres, shallow_discharge in square metres per second along world XZ and shallow_weight as squared shape alpha. Specific discharge is instantaneous liquid thickness times reconstructed horizontal MAC velocity. It is diagnostic and must never be added to flow_velocity. All three values are zero for a dry or excluded sample. External return injection and partitioned body displacement below remain deferred under task 4.2b.

- Use one incoming deep-wave state and one final surface for rendering, sampling and buoyancy. In the transition partition a contact by its covered area and the same continuous depth weights. A crossing neither creates a new contact nor resets its history.
- Convert the contact into integrated displaced volume (m³) and horizontal impulse (N·s) over a named interval before assigning shares. Test their sums after conversion and area/time scaling. Vertical wave speed and horizontal discharge are distinct quantities. A grid without an explicit conserved channel must show its equivalent response in a matched single-solver calibration. Partition weights alone do not demonstrate conservation.
- Apply incoming waves through a boundary or equivalent forcing. The shallow solution owns total height and current where fully active. Blend absolute surfaces or add only residual displacement. Return outward disturbances through the deep interface once, excluding the incoming component. Do not import a solver's own outgoing wave back as fresh incident forcing.
- For a control area record stored liquid volume as the integral of depth over wet cell area less immersed solid volume if the grid includes that volume. For a solver tracking liquid directly, use its stored volume. A moving body redistributes liquid. It is not an external water source. Include swept volume at moving boundaries and count shared faces with opposite signs.
- Check residual = change in stored liquid − (inflow − outflow + explicit additions − explicit removals), all integrated over the same interval. Separate pumps, drains, evaporation and grid remapping. Track any correction used to limit negative depths. A closed, unforced fixture has zero net external flux.
- Bound the shallow substep by grid spacing and maximum local signal speed including flow and gravity waves. Keep discharges finite, block dry faces except valid advancing fronts and preserve time when substepping. Document bed friction, wet/dry transition thresholds and rejected overshoot. Retain deposited wetness on the terrain clock after the fluid drains.

## 6. Resources and verification

Active configurations declare producers, consumers, units, cadence, coverage, allocation and history for each field. Reuse constants for uniform data where equivalent. Disabled passes own no dedicated history or recurring dispatch. Release obsolete resources after in-flight readers finish. Keep wave history in world coordinates, foam in moving water and wetness on terrain. Preserve active-body samples independently of render culling.

For each capability fix the fixture, seed, device, resolution, duration, frame rates, sample points, measured quantity, comparison rule and tolerance **before** evaluating a candidate. Record the baseline and approved limits with the review evidence. Existing limits always apply. An unset limit leaves that measurement pending. Use fixed inputs or recorded fields for dependencies scheduled later. Identify them in the report and rerun with live providers during integration.

For new budgets compare CPU and GPU frame-time distributions, peak memory, active grid area, bytes allocated, dispatches, query age and dropped or merged contacts on the same hardware. Exercise only available workloads at each review. Run all workloads at integration. Report physical measurements and matched gameplay views separately from player acceptance. Do not infer approval from an automated pass.
