## ADDED Requirements

### Requirement: Fit a body under a shared budget
The player SHALL be able to equip up to two distinct organs on a functional base body and inspect sensing range, movement cost per metre, capacity and upkeep before committing a design.

#### Scenario: Trade range for storage
- **GIVEN** a scent fan and an elastic foot occupy both slots
- **WHEN** the player attempts to add a storage sac
- **THEN** the editor preserves both existing organs until the player chooses a replacement
- **AND** replacing the fan with the sac reduces range and raises capacity without increasing starting energy

#### Scenario: Pay for an idle organ
- **WHEN** the player compares equal periods of rest with a bare body and with an elastic foot
- **THEN** the foot costs additional upkeep in both the preview and the trial
- **AND** its movement savings apply only to distance travelled

### Requirement: Author and inspect instincts
The player SHALL be able to edit reserve thresholds, sensed food conditions, actions, rule priority and an unconditional fallback. The autonomous slime SHALL execute the first matching rule with an available action, exposing the facts and rule behind each decision.

#### Scenario: Resolve conflicting priorities
- **GIVEN** a slime with 30 energy senses a ripe berry
- **AND** a rule to rest below 40 precedes a rule to eat sensed food
- **WHEN** the player reverses the two rules and retries from the same initial state
- **THEN** the first decision changes from resting to approaching the berry
- **AND** each run identifies the winning rule and shows the reserve and sensed target

#### Scenario: Lose the target
- **GIVEN** the only sensed berry has been consumed and another lies outside sensing range
- **WHEN** no conditional rule can run
- **THEN** the slime executes the selected fallback without receiving the unseen berry's location

#### Scenario: Reach the exact reserve threshold
- **GIVEN** the only rule is to explore below 40 energy and the fallback is rest
- **WHEN** the slime has exactly 40 energy
- **THEN** it rests until its reserve drops below 40 and then explores at the next decision

### Requirement: Test a design without changing survival
The player SHALL be able to practice manually and observe a fresh autonomous run with the same body, food and energy rules in an isolated trial from the generated play entry.

#### Scenario: Practice then release
- **WHEN** the player eats a berry during practice and launches an autonomous run
- **THEN** the trial restores the starting pose, reserve, berry states and timers
- **AND** the blueprint acts without movement commands from the player
- **AND** practice results are excluded from autonomous comparisons

#### Scenario: Leave mid-run
- **WHEN** the player cancels a trial
- **THEN** the trial is marked incomplete and cannot count as survival
- **AND** the player resumes control of the original slime with the same form, inventory, residents, companion cargo and world resources as on entry

### Requirement: Survive on renewable food
The trial SHALL offer compact and scattered generated patches and require positive energy through three berry renewal periods. Each patch SHALL support at least one successful autonomous design and defeat a slime that only rests.

#### Scenario: Wait for a second meal
- **WHEN** a slime eats at a bush and stays nearby
- **THEN** that bush yields nothing until its renewal period elapses
- **AND** it becomes detectable again when ripe within sensing range

#### Scenario: Make the same meal fit
- **GIVEN** a berry yields more than the free capacity of the base body but fits with a storage sac
- **WHEN** both bodies eat it with the same reserve immediately before food credit
- **THEN** the base body loses the excess as overflow and the sac retains the full meal
- **AND** the report shows the sac's ongoing upkeep separately from food saved

#### Scenario: Exhaust the reserve at contact
- **WHEN** movement and upkeep exhaust the remaining reserve on the tick of berry contact
- **THEN** the run ends in starvation before food credit, even on the final tick
- **AND** the report identifies the last action, reserve before the debit and actual energy spent

### Requirement: Revise and compare blueprints
The player SHALL be able to name, reopen, fork and retest immutable blueprint revisions across trial visits within a session. Direct comparisons SHALL require completed autonomous runs with matching preset, seed, starting conditions, horizon and rules version.

#### Scenario: Isolate one change
- **GIVEN** a saved blueprint and its completed report
- **WHEN** the player changes only the feeding threshold in a copy and reruns the same trial
- **THEN** the original design and report remain accessible
- **AND** the comparison identifies the threshold change and shows both outcomes, elapsed times, meals, starting and final reserves, gross intake, overflow, upkeep and movement costs
- **AND** each final reserve equals starting reserve plus gross intake less overflow, upkeep and movement

#### Scenario: Repeat a baseline
- **WHEN** an unchanged revision repeats an autonomous trial under identical conditions on the same build
- **THEN** the opening food layout, rule choices, outcome and reported totals match at displayed precision

#### Scenario: Change habitat
- **WHEN** the player selects runs from different patches for comparison
- **THEN** the report identifies the habitat mismatch and offers a fresh run under the baseline conditions
- **AND** no improvement is attributed to the blueprint change alone

### Requirement: Switch trial language in place
The editor, live decision view and report SHALL support live Chinese and English switching.

#### Scenario: Inspect a failure in another language
- **WHEN** the player changes language while editing, observing or comparing
- **THEN** labels, conditions, validation messages and outcome explanations update in place
- **AND** the draft, player-authored names, trial progress and recorded values are preserved
