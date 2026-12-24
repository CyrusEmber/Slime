## ADDED Requirements
### Requirement: Resolved contact feedback
Combat SHALL publish a single feedback event per resolved pounce hit or successful melee counter without recalculating damage or applying a second impulse.

#### Scenario: Primitive hits a target
- **WHEN** a pounce deals damage
- **THEN** the event includes the participants, contact point, direction and impact magnitude

### Requirement: Local hit stop
Feedback SHALL hold only the participating bodies for a bounded number of physics ticks and preserve their pending recoil.

#### Scenario: A club strike is countered
- **WHEN** the guard successfully reflects the strike
- **THEN** the slime and attacker hold their pose while bystanders and detached projectiles continue
- **AND** both resume recoil without changing global simulation speed

#### Scenario: Holds overlap
- **WHEN** a second hold arrives before expiry
- **THEN** the longer remaining hold wins without adding the durations

#### Scenario: A participant despawns
- **WHEN** one participant leaves during a hold
- **THEN** the other still resumes on schedule
