## ADDED Requirements
### Requirement: Mainland dragon
Ordinary mainland play SHALL generate one neutral dragon and one rocky ridge roost.
#### Scenario: Flight and recovery
- **WHEN** a dragon finishes its patrol
- **THEN** it returns to the generated roost, rests and takes off again
#### Scenario: Visitors
- **WHEN** the player approaches a resting dragon
- **THEN** it raises its head in warning without dealing damage and relaxes after the player leaves
#### Scenario: Wing effects
- **WHEN** the dragon alternates between flapping and gliding
- **THEN** the wake pulses with the wing beat and lava remains confined to wing edges
