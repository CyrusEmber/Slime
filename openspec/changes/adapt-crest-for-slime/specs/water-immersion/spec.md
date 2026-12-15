## ADDED Requirements

### Requirement: Island player uses Crest FloatingObject

The graphical island SHALL use the default FloatingObject simple model settings for player translation. Its support query SHALL be independent of the wake sphere. The adapter SHALL distribute the resulting force uniformly over the soft body without adding a separate displaced-volume or cargo force.

#### Scenario: Player enters the water

- **WHEN** the player receives a valid AfterAnimatedWaves sample at the preset width of 3 m
- **THEN** bottom depth is the water level plus displacement minus the centre height minus the preset offset of −1 m
- **AND** outside a dive positive depth produces upward acceleration of 10 times depth cubed capped at 100, while nonpositive depth produces no lift or drag

#### Scenario: Dive and look up from the seabed

- **WHEN** the water form touches the waterline in the dive area and the player holds Ctrl
- **THEN** lift is limited to gravity while drag and downward input remain active so the player can reach the bed
- **AND** the follow camera can look up toward the surface at the bed
- **AND** releasing Ctrl restores normal lift so the player resurfaces

#### Scenario: Player moves with the current

- **WHEN** the player moves at the sum of the smallest wave velocity by magnitude in the last three samples and the sampled current
- **THEN** relative velocity and translational drag are zero
