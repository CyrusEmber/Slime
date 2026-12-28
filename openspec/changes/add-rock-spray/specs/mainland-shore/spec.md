## ADDED Requirements

### Requirement: Rocky shore spray
The coast SHALL emit wind-driven spray only from actual incoming shallow water impacts without injecting water. Independent coastal rock meshes SHALL obstruct Beach flow at the original simulation resolution.

#### Scenario: Independent rocks
- **WHEN** the Beach patch moves to a mainland outcrop or island reef
- **THEN** its bed includes the projected rock cap and incoming water can produce spray on the exposed face

#### Scenario: Rock removal
- **WHEN** a rock is removed from a gentle beach
- **THEN** the underlying terrain is restored and the empty footprint no longer triggers spray

#### Scenario: Breaking wave on a steep shore
- **WHEN** a wet incoming wave strikes a steep coast
- **THEN** the impact launches droplets that fall under gravity and drift with the wind

#### Scenario: No impact
- **WHEN** the shore is dry, gently sloped or flow is retreating
- **THEN** no new rock spray or impact cue is emitted
