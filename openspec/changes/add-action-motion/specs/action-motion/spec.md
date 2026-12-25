## ADDED Requirements

### Requirement: Reusable action execution
An actor SHALL advance its own preparation, execution and recovery only when its behavior is executed.

#### Scenario: Preview and interruption
- **WHEN** the scorer is previewed and a higher-priority threat later wins
- **THEN** preview leaves timing and movement untouched, and the canceled action cannot complete afterward

#### Scenario: Steering
- **WHEN** a target changes direction
- **THEN** turn rate and speed change are bounded by elapsed simulation time

### Requirement: Visible meadow reactions
The terrace fox and rabbit SHALL use the shared action phases while retaining the existing food and contact rules.

#### Scenario: Missed hunt
- **WHEN** the fox sees a distant exposed rabbit and the rabbit reaches cover
- **THEN** the fox prepares and pursues, slows down, searches the last known area, and eventually returns to normal activity

#### Scenario: Rabbit escape
- **WHEN** danger interrupts foraging
- **THEN** bite progress clears immediately, the rabbit turns and accelerates toward safety, and can emerge again after hiding

#### Scenario: Contact
- **WHEN** the fox reaches the rabbit outside cover
- **THEN** capture still requires clear contact, does not consume fruit and does not trigger a missed-hunt search
