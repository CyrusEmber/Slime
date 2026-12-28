## ADDED Requirements

### Requirement: Survival weather coverage
The world SHALL apply material weather to harvests, pickups, animal bodies, rabbit habitat, camp structures, furniture and practice caps while preserving pickup cues.

#### Scenario: Exposure changes
- **WHEN** exposed objects experience rain, freezing snowfall and thaw
- **THEN** their finishes show moisture, slope-dependent snow and melt according to the shared profiles

#### Scenario: Coverage regression
- **WHEN** a required opaque surface has no weather binding
- **THEN** the coverage check fails and identifies the missing surface

### Requirement: Root clearance
The meadow SHALL limit grass suppression to the vicinity of harvest roots.

#### Scenario: Meadow verge
- **WHEN** a grass sample is near a harvest on suitable ground
- **THEN** grass can grow near the canopy while tree and rock clearance remains unchanged
