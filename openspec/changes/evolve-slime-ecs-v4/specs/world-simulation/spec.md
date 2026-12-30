## ADDED Requirements

### Requirement: Shared world simulation across Slime physics levels

The world SHALL use ECS-backed spatial candidates, life and metabolism updates, local heat exposure, checked item transfers, group avoidance and existing growth schedules across full and lightweight Slimes. Each gameplay change SHALL have one writer and retain its action point. Only koi food observation changes freshness as specified below.

#### Scenario: A crowd approaches a harvest near fire

- **WHEN** several Slimes approach the last ripe item on a plot near a flame, change physical representation and compete for the harvest, then the plot leaves view and becomes due
- **THEN** observers retain their original food eligibility and sight rules, respond to the current heat snapshot and respect obstacles and freshly occupied ground
- **AND** each individual advances its applicable life, feeding and fire state once, independent of control source and physical representation
- **AND** only the first valid transfer succeeds, failed claims leave items and deadlines unchanged and only the actual eater receives the meal effect if the item is consumed
- **AND** the emptied plot produces one scheduled yield even while hidden, and separate quota, bush and tree sources keep their own timing and counts

### Requirement: Ordered local search without duplicate population scans

Food consumers SHALL obtain candidates from the existing spatial provider, retain original selection order and revalidate the target at the action point. Local search SHALL avoid repeated whole-population traversal including membership checks.

#### Scenario: Five observers inspect the same food in a transformed region

- **WHEN** fixed, protected, occluded and equal-distance fruit are present inside and outside the search bounds
- **THEN** outing search keeps its 0.25 second cadence, fixed-fruit rule, two sight checks and last equal match
- **AND** home foraging preserves ripe priority, burrow safety distance and early rechecks
- **AND** meadow selection preserves height, ray, fixed and protected exclusions and the first equal match, while the bear keeps its own range and shared edible-berry test
- **AND** the lake uses the latest committed floating food at its scheduled school update, preserving the original diet, surface test and first equal match

#### Scenario: Floating food changes between former refreshes

- **WHEN** a berry moves out of reach, is packed or is replaced by a nearer eligible item before the former 0.1 second refresh would have elapsed
- **THEN** the next active school update uses the current selection or no food without reading a retained position from a previous update
- **AND** no inactive region wakes for this query and no additional movement, feeding or reaction step occurs
- **AND** script and native paths agree on the same current input, including independent interrupts and event order

#### Scenario: Several fish share one feeding origin

- **WHEN** multiple fish share an origin, another school has a different origin and equal-distance fruit lie in different cells
- **THEN** one search per distinct active origin supplies its fish in that update, with the first eligible item in loose order winning an equal distance
- **AND** the existing 1.25 m reach and 0.16 m surface limits remain strict and no later query treats a packed item as loose

#### Scenario: Remote items grow while local candidates stay fixed

- **WHEN** the same local search runs with additional distant items outside every queried cell
- **THEN** selection remains identical and diagnostics show no complete loose-list scan per query, returned candidate or retained target in script or native code
- **AND** inventory, save and global resource counting still cover their full eligible populations

### Requirement: Checked ownership changes

The resource owner SHALL validate and commit each transfer once in existing action order. Rejected requests SHALL preserve the original item, holder, visible membership, outputs, deadlines and business effects. Domain owners SHALL finalize prevalidated effects once after successful transfer and before publishing notifications.

#### Scenario: A camp meal fails at commitment

- **WHEN** the diner passes the initial eligibility check but another actor takes the serving first or final validation rejects the transfer
- **THEN** the failed attempt starts no digestion, resets no reaction timer, grants no growth and consumes no second serving
- **AND** the winning holder and remaining meal order are preserved

#### Scenario: A camp meal succeeds

- **WHEN** the diner successfully consumes a serving and a notification triggers another claim
- **THEN** observers see consistent ownership, leftovers, digestion and growth, and neither transfer nor effects can repeat
- **AND** any failure during finalization is resolved locally before publication without losing the item or publishing a partial result

#### Scenario: A claim changes between search and pickup

- **WHEN** a stale, cross-world, full-container or unauthorized request targets a carried or already transferred item
- **THEN** no item moves, no recipe input is consumed and no reward or regrowth notification fires
- **AND** a valid wetland carrier retains its claim until authorized release or delivery

#### Scenario: Success triggers another observer or a save is restored

- **WHEN** a success callback tries to claim the same item from the prior holder, a failed creation is rolled back or saved cargo is reconstructed
- **THEN** the callback observes committed ownership, rollback leaves no orphan and restore creates one holder without replaying effects

### Requirement: Snapshot and deadline semantics

The world SHALL retain the existing heat snapshot, reaction writers, biological clocks and resource schedules across visibility and control changes.

#### Scenario: A spark and a sustained flame reach the same individual

- **WHEN** the strongest contact differs from the nearest sustained flame and another source ignites during resolution
- **THEN** contact uses the strongest eligible source, avoidance ignores sparks and the new ignition joins the next snapshot
- **AND** oil reaction, meal and life updates each run once when applicable and volume loss cannot undo maturity

#### Scenario: A resident leaves play for a meal

- **WHEN** the resident is hidden, changes activity or loses a selected portion before taking a bite
- **THEN** chewing and satiety advance before selection, only participating residents update play energy and only a successful bite changes growth or starts meal timers
- **AND** an earlier diner cannot consume the next resident's turn and an adult remains ineligible for nursery food after losing volume

#### Scenario: A plot changes without a loose-list length change

- **WHEN** an equal-length replacement or in-place thaw changes attachment, followed by partial and final removal
- **THEN** reconciliation detects the change, only final detachment starts regrowth and the detachment step consumes no growth time
- **AND** rate changes and restore preserve remaining work and produce no duplicate yield
