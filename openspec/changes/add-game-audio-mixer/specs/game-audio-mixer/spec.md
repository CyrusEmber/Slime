## ADDED Requirements

### Requirement: Live mix
The game SHALL route audio through named buses and provide localized live metering, gain, mute, solo and independent local presets in the F3 editor.

#### Scenario: Isolate an action
- **WHEN** the user solos Action
- **THEN** jump body and surface sounds reach Master via SFX while background music and friction are isolated out

#### Scenario: Recall a preset
- **WHEN** the user saves a preset and starts another session
- **THEN** its manual settings return without the prior solo state or changes to cue overrides

### Requirement: Dynamic mix
The game SHALL keep automatic attenuation separate from manual gains and restore them on exit.

#### Scenario: Sustained movement
- **WHEN** the player moves continuously for twenty seconds at a steady pace
- **THEN** Motion falls by 6 dB at default strength without ducking Music and recovers on rest

#### Scenario: Priority feedback
- **WHEN** heavy landing and combat feedback overlap
- **THEN** the strongest active music reduction wins and releases without accumulating gain changes

#### Scenario: Environmental transition
- **WHEN** the player surfaces or closes the inventory
- **THEN** ambience returns smoothly to the chosen preset
