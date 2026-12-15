## ADDED Requirements

### Requirement: Island player uses one Crest sphere

The island SHALL use the default SphereWaterInteraction settings. Dynamic Waves and Foam SHALL provide the water response. The player SHALL have no additional contact foam source, crossing impulse, crown, spray, bubbles or returning drops.

#### Scenario: Moving sphere in water

- **WHEN** the player moves with a fresh water sample
- **THEN** one sphere of radius 1 m and weight 1 tracks the body centre
- **AND** the sphere uses absolute motion for substep travel, clamped motion relative to the sampled current for horizontal forcing and a vertical multiplier of 0.5

#### Scenario: Player stops or leaves

- **WHEN** the player stops in still water or leaves the water
- **THEN** the existing wave field continues to evolve without a separate release pulse
