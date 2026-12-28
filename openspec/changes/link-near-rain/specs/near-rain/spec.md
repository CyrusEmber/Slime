## ADDED Requirements

### Requirement: Shared rain contacts
Near rain SHALL converge on the same exposed ground point and weather tick used for splash and wet-film waves.
#### Scenario: Approaching contact
- **WHEN** a falling event reaches a wet surface
- **THEN** its successor splash and ripple share its position and birth time
#### Scenario: Ordinary terrain
- **WHEN** a rain cell covers only PCG terrain
- **THEN** its plane comes from generated height data without a physics ray
#### Scenario: Raised surfaces
- **WHEN** a cell overlaps a bridge, building or freestanding rock
- **THEN** a bounded ray query resolves the top surface
#### Scenario: Distant rain
- **WHEN** rain is outside the near field
- **THEN** the original particles retain their original flight and streak rendering
