## ADDED Requirements

### Requirement: Independent weather progression
F5 SHALL enable automatic weather by default, start from the configured conditions and use elapsed weather simulation time to choose weighted, compatible transitions. The schedule SHALL permit consecutive clear intervals and SHALL NOT reset at any hour.

#### Scenario: First departure
- **WHEN** a new default game starts at 18:00 with no manual intervention
- **THEN** the first weather step chooses a compatible continuation immediately, without a scripted opening interval
- **AND** reaching 20:00 does not itself trigger a change

#### Scenario: Long clear spell and overnight rain
- **WHEN** a controlled sequence selects consecutive clear intervals spanning two days and then a shower across midnight
- **THEN** no forced precipitation interrupts the clear days and midnight leaves the shower and its remaining duration intact

#### Scenario: Hold and pause
- **WHEN** Hold is active halfway through cloud buildup
- **THEN** the phase, blend and remaining weather time freeze while daylight advances
- **AND** full game pause stops both clocks and resuming consumes no paused time

### Requirement: Legible changes and recovery
Automatic transitions SHALL blend from current channel values over positive durations. The scheduler SHALL preserve accumulated wetness, snow, impacts and pending thunder. Severe weather SHALL pass through recovery before another severe event.

#### Scenario: Passing shower
- **WHEN** clear weather develops into a shower
- **THEN** wind and cloud cover increase before the first rain, light rain precedes heavier rain if any, and rain stops before full clearing
- **AND** the last rings fade while wet ground dries according to the existing surface rules

#### Scenario: Thunderstorm
- **WHEN** a shower intensifies into a thunderstorm
- **THEN** gusts and rain strengthen before automatic lightning begins
- **AND** new strikes cease during recovery, previously triggered thunder can still arrive and residual mist gradually lifts

#### Scenario: Cold spell
- **WHEN** a wet cold front develops into a blizzard
- **THEN** cooling and mixed precipitation precede snowfall, rain reaches zero before peak wind and snow, and lightning stays off
- **AND** snowfall eases before cold clearing, retained snow survives the clearing and subsequent warming allows thaw

#### Scenario: Dry mist
- **WHEN** a calm clear interval develops into mist and clears again
- **THEN** visibility changes without rain, snow or lightning

### Requirement: Manual control without surprise overrides
F3 SHALL show Auto or Manual and allow either mode. An accepted manual atmospheric edit or preset SHALL take control until Auto is explicitly restored. Viewing controls, Hold, surface inspection, reduced flash and a single manual strike SHALL NOT switch modes.

#### Scenario: Interrupt an automatic blend
- **WHEN** the player edits fog during an automatic shower transition
- **THEN** the scheduled blend stops at its current values, only fog changes and the abandoned deadline cannot override the edit
- **AND** re-enabling Auto blends from the displayed conditions without resetting the hour or surface history

#### Scenario: Deliberate preset selection
- **WHEN** the player uses Rain / Clear, Now or Blend
- **THEN** the selected instant or timed change runs in Manual and remains in control after the panel closes
- **AND** a rejected request leaves mode, timing and future choices unchanged

### Requirement: Repeatable weather sequences
Equal explicit seeds, initial conditions, simulation steps and timed inputs SHALL reproduce phase choices and timing independently of draw rate and camera motion. The PCG entry SHALL start in Manual and standard fixed captures SHALL keep automatic progression disabled.

#### Scenario: Repeat a forecast sequence
- **WHEN** the same explicit seed is run at two draw rates with different camera paths
- **THEN** phase order, deadlines and atmospheric targets agree at matching steps
- **AND** changing only the weather seed can change that sequence without changing terrain

#### Scenario: Replay a transition
- **WHEN** a take starts mid-blend, crosses an automatic decision and includes a manual override and return to Auto
- **THEN** replay restores the starting blend, repeats the same decisions, weather events and recorded hours exactly once
- **AND** stopping continues from the displayed weather mode and remaining phase time with the independently advancing live hour

#### Scenario: Fixed review
- **WHEN** fixed inspection or a standard capture warms up beyond an automatic deadline or changes shot order
- **THEN** the requested weather and hour remain fixed and no automatic choice is consumed
