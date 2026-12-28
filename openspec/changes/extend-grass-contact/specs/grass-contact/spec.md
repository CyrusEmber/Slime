## ADDED Requirements

### Requirement: Local contact follows the moving actor
Play grass SHALL respond separately to the scaled supporting and lifted feet of humans and wildlife.

#### Scenario: A fawn takes a step beside a human
- **WHEN** one hoof lifts while another hoof and a human boot remain planted
- **THEN** grass below the lifted hoof recovers while taller tips can still bend and the supporting hoof and boot still bend their own grass

#### Scenario: Actors leave the area
- **WHEN** actors become hidden or move away
- **THEN** their old contacts no longer press the grass

### Requirement: Airborne recovery
Grass SHALL recover below an airborne Slime even if recent ground samples remain.

#### Scenario: Low pass over a wet meadow
- **WHEN** a player, companion or lifted AI foot passes between short and tall blade tips
- **THEN** only the tips above the underside bend and the pass adds no airborne puddle impulse

#### Scenario: Jump and landing
- **WHEN** the Slime jumps clear of the grass and lands again
- **THEN** ground pressure fades during ascent and returns at the landing position
