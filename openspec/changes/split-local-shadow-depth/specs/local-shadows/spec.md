## ADDED Requirements

### Requirement: Reuse static local shadow depth
Forward+ SHALL preserve live gel shadows and reuse unchanged static depth for opted-in laboratory point lights.

#### Scenario: Gel deforms
- **WHEN** the gel changes shape within a stationary lamp's range
- **THEN** its current shadow is drawn against cached room depth without retaining its previous silhouette

#### Scenario: Cached view changes
- **WHEN** the light projection, resolution or static caster set or revision changes
- **THEN** the affected depth is regenerated before use

#### Scenario: Other lights
- **WHEN** rendering the sun or a nonparticipating lamp
- **THEN** the existing shadow path remains active
