# Slime cargo prototype

## ADDED Requirements

### Requirement: A player can try and repeat each interaction at the shoreline

The prototype SHALL provide a wood ball, a stone ball and an elastic ball within reach of the existing land and water play area. The player SHALL be able to choose their order and repeat an experiment in the same session.

#### Scenario: Try the same object twice
- **WHEN** the player spits a ball onto the shore and approaches it again
- **THEN** the same ball is available to swallow, and the other balls remain available for comparison

### Requirement: Swallowing and release are deliberate and reversible

The player SHALL be able to swallow one nearby ball on command, move and jump while carrying it, and spit it out on command on land or underwater. The transition into the body, the loaded state and the release SHALL be distinguishable from the gameplay camera.

#### Scenario: Carry a ball past a second ball
- **WHEN** the player swallows a ball, moves past another ball and jumps
- **THEN** the first ball travels with the slime, the player retains movement and jump control, and the second ball stays outside

#### Scenario: Spit the ball out
- **WHEN** the player releases the carried ball
- **THEN** one ball of the same material emerges in the intended spit direction and resumes independent motion and collisions
- **AND** the empty slime recovers its unloaded movement and flotation response under the same starting conditions

### Requirement: The carried ball rolls and rebounds inside the deforming body

After entry, the carried ball SHALL move under gravity and gel drag. The simulated soft-body surface SHALL constrain the ball and push it as the surface moves. Its position inside the gel SHALL be visible from the gameplay camera.

#### Scenario: Move and land while carrying a ball
- **WHEN** the slime changes direction or lands with a ball inside
- **THEN** the ball can shift relative to the slime's center and rebound off the deforming surface
- **AND** the ball remains inside until released

#### Scenario: Compare stone and wood against the same patch
- **WHEN** the stone ball and wood ball strike the inside surface at comparable speeds
- **THEN** each impact pushes the nearby surface outward and the stone ball deflects it more
- **AND** a ball at rest inside the slime produces no repeated impact kick

### Requirement: Cargo changes movement and flotation in comparable trials

Carried mass SHALL affect the slime's response to movement input. Wood and stone SHALL produce distinguishable flotation behaviour. Mass and displaced volume attributable to the cargo SHALL each be counted once when determining the loaded response.

#### Scenario: Compare inertia on level ground
- **WHEN** the empty slime and the stone-loaded slime start from rest on the same ground and receive the same brief movement input
- **THEN** the stone-loaded slime gains less speed during the input

#### Scenario: Compare wood and stone in still water
- **WHEN** the player repeats the same still-water trial with wood and with stone
- **THEN** the wood-loaded slime floats higher than the stone-loaded slime, or stays afloat while the stone-loaded slime sinks

#### Scenario: Release stone underwater
- **WHEN** the player spits out the stone while submerged in still water and releases movement input
- **THEN** the stone descends independently and the empty slime returns toward its normal floating depth

### Requirement: The player can compare landing response with elastic cargo

The player SHALL be able to repeat a drop from the same ledge with an empty body and with the elastic ball, and see the first impact and subsequent rebound from the gameplay camera.

#### Scenario: Compare two drops
- **WHEN** the slime drops from rest onto the same surface in each condition
- **THEN** the peak height after the first impact can be compared between the two trials, and the elastic ball stays inside until released
