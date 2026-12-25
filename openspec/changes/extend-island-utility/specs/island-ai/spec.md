## ADDED Requirements

### Requirement: Scored island decisions
Each outpost resident and slime companion SHALL use a private meadow utility
selector to choose its main action on each eligible manual tree update. Preview
SHALL leave the last executed action and simulation state unchanged.

#### Scenario: Competing actions
- **WHEN** several actions are eligible
- **THEN** only the highest finite positive score executes, with tree order breaking ties

#### Scenario: Interrupted resident
- **WHEN** an alert guard becomes incapacitated while another guard can see the player
- **THEN** the first guard recovers while the other independently remains alert

#### Scenario: Companion roles
- **WHEN** an invited companion encounters dangerous heat
- **THEN** escape takes precedence over travel and travel resumes once safe if still invited

#### Scenario: Contested berry
- **WHEN** a home adult loses the contested fruit before arriving
- **THEN** preview selects return without moving or changing the last action and the next update turns the adult back

### Requirement: Mill household decisions
The mill resident and porch guard SHALL score their actions independently and
retain the current sight, noise and alarm timing.

#### Scenario: Alarm and pursuit
- **WHEN** sustained sight interrupts the resident's routine or investigation
- **THEN** warning wins until the intruder is lost or the resident flees and calls the guard
- **AND** previewing a visible target leaves the guard alarm unchanged while executing alert renews it

### Requirement: Meadow animal execution
All eight meadow species SHALL use private manual LimboAI instances to execute
their highest scoring action once per active step.

#### Scenario: Contested rabbit and roaming animals
- **WHEN** the terrace advances the rabbit and seven roaming animals
- **THEN** each uses its own selector and blackboard, and only the terrace fox can hunt the contested rabbit
- **AND** the rabbit can discover and approach a berry in one update

#### Scenario: Valley groups
- **WHEN** a valley pair becomes active
- **THEN** each uses the shared roaming tree with its own species reaction, including the wild rabbit
- **AND** inactive groups do not advance their decisions
