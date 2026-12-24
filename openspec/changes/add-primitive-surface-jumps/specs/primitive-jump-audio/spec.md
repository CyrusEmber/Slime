## ADDED Requirements
### Requirement: Primitive surface sounds
The primitive form SHALL play its existing body cue together with a material response at the real support point.

#### Scenario: Crossing materials
- **WHEN** the slime leaves wood and lands on grass
- **THEN** the takeoff uses wood and the landing uses grass

#### Scenario: Interrupted charge
- **WHEN** a charge is cancelled without launch
- **THEN** there is no takeoff sound

#### Scenario: Repeated landings
- **WHEN** a material is struck repeatedly
- **THEN** the response varies without immediate repeats and follows landing intensity

#### Scenario: Other forms
- **WHEN** a non-primitive form jumps
- **THEN** it keeps its own sounds without the primitive surface layer
