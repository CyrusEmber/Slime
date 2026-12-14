## ADDED Requirements

### Requirement: Depth-dependent transfer of waves and contacts

The shoreline SHALL transfer incident waves into terrain-driven flow as depth decreases. Each contact SHALL contribute one total disturbance across deep and shallow regions. Visual displacement, water queries and contact forces SHALL use the same transition.

#### Scenario: One impact in the transition
- **WHEN** an identical contact is replayed in deep, blended and shallow water with ambient forcing disabled
- **THEN** the integrated volume and impulse after grid and time conversion match the single input within predeclared limits
- **AND** the transition shows no duplicated first crest or second force pulse from crossing the blend

#### Scenario: A wave reaches two slopes
- **WHEN** the same incident wave reaches a gentle beach and a steep rocky shore
- **THEN** the shallow front advances and retreats according to each bed, diverts around solid rocks and carries foam and props with the return flow
- **AND** the incident wave is not added again on top of its shallow response

### Requirement: Stable wet and dry boundaries

The shallow domain SHALL limit unstable velocities and height overshoot, account for bed friction and distinguish physical barriers from open simulation boundaries. Water balance SHALL be evaluated against explicit input and output.

#### Scenario: Closed lake at rest
- **WHEN** a level lake over an uneven bed runs with no external forcing, drainage, evaporation or body motion
- **THEN** the surface stays level, depth remains nonnegative and dry cells do not generate flow
- **AND** at two frame rates the recorded volume residual, peak speed and surface deviation stay within predeclared limits over the same duration

#### Scenario: Repeat shoreline run-up
- **WHEN** repeated incoming waves leave the simulation through an open boundary
- **THEN** the record distinguishes inflow, outflow and retained water
- **AND** no standing wall forms at the grid edge, no spikes climb the shore and equal cycles do not cause continuing water buildup

### Requirement: Wet ground outlasts surface water

Surface coverage SHALL follow current inundation. Wetness SHALL remain on exposed ground after drainage and fade according to elapsed drying time.

#### Scenario: Leave and revisit a wet beach
- **WHEN** a wave retreats from sloping sand beside a depression and the camera leaves and returns
- **THEN** connected water drains, trapped water follows the depression's outlet and exposed sand retains a fading mark at the same world position
- **AND** the wet mark alone never supplies buoyancy or active water depth

#### Scenario: Separate transient run-up from the existing wet-sand fixture
- **WHEN** the adopted still-water beach and open-water taper checks run without additional shallow forcing
- **THEN** the existing wet-band alignment and displacement limits continue to apply
- **AND** a separate forced run measures instantaneous inundation and the retained wet edge independently against its declared run-up range

### Requirement: Bidirectional transition without feedback

Deep and shallow updates SHALL share a world elevation datum, exchange incoming and outgoing disturbances once and distinguish transferred discharge from vertical wave speed. They SHALL account for boundary flux, artificial sources, corrections and solid displacement over the same interval.

#### Scenario: Follow an outgoing return
- **WHEN** a single deep incident packet runs up a slope and a return crosses back into deep water
- **THEN** the returned disturbance travels away without reinjecting the incident packet
- **AND** measured reflected amplitude at a computational edge stays within its declared limit against a matched extended-domain run

#### Scenario: Push across the blend
- **WHEN** a prescribed partially submerged footprint crosses the transition in both directions, stops and withdraws
- **THEN** surface elevation, effective current and sampled support stay continuous within declared limits
- **AND** total liquid volume after accounting for boundary exchange, sources, sinks and solid occupancy remains within the agreed residual limit

### Requirement: Stable shallow time integration

The solver SHALL respect a documented stable substep limit for its local grid spacing, depth and current. It SHALL retain elapsed time across render frames and keep physical barriers impermeable.

#### Scenario: A fast front reaches a dry bank
- **WHEN** the same forcing replays at two frame rates including a delayed frame
- **THEN** the report compares maximum velocity, overshoot, front positions, run-up distance, drainage time and substep limits over equal elapsed time
- **AND** no non-finite values, skipped intervals, disconnected wet jumps or flow through barriers occur
- **AND** the measured differences remain within the predeclared limits for this forced fixture

### Requirement: Sustained stream transport

A supplied channel SHALL carry water downhill around barriers to an outlet, responding to bed friction, slope and channel width. Under steady forcing it SHALL approach a bounded flow.

#### Scenario: Narrow and reopen a channel
- **WHEN** the same feeder supplies a sloped reach with a constriction, a solid rock and a wider downstream section
- **THEN** flow divides around the rock, rejoins downstream and changes speed through the constriction
- **AND** after settling, section discharges agree within the declared tolerance after accounting for storage and explicit inputs

#### Scenario: Change friction in a controlled reach
- **WHEN** the same initial flow coasts over two otherwise identical beds with different friction after the feeder stops
- **THEN** the higher-friction reach loses mean speed faster over the matched initial interval
