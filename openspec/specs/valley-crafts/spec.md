# valley-crafts Specification

## Purpose
让玩家通过观察锯架、窑门、矿脉、网笼与古闸印记，自行发现五个聚落各自的交互和藏品。用物体反应和就近的单个按键提供反馈，避免提前说出谜底。

## Requirements

### Requirement: Timber interaction
The timber site SHALL produce a distinct loose pickup through a local action.
#### Scenario: Timber harvest
- **WHEN** the slime pushes the log to the saw
- **THEN** the saw moves and releases pine resin
- **AND** the player can collect the reward with the normal inventory action

### Requirement: Pottery interaction
The pottery site SHALL produce a distinct loose pickup through a local action.
#### Scenario: Pottery harvest
- **WHEN** the slime spits clay at the lit kiln
- **THEN** one glazed ring is fired and unrelated cargo is untouched
- **AND** the player can collect the reward with the normal inventory action

### Requirement: Mine interaction
The mine site SHALL produce a distinct loose pickup through a local action.
#### Scenario: Mine harvest
- **WHEN** the slime jumps and lands on the ore seam
- **THEN** a copper nugget comes loose
- **AND** the player can collect the reward with the normal inventory action

### Requirement: Harbour interaction
The harbour site SHALL produce a distinct loose pickup through a local action.
#### Scenario: Harbour harvest
- **WHEN** the slime backs away from the hooked net along the pier
- **THEN** the net rises with a pearl
- **AND** the player can collect the reward with the normal inventory action

### Requirement: Ruins interaction
The ruins site SHALL produce a distinct loose pickup through a local action.
#### Scenario: Ruins harvest
- **WHEN** the slime crosses the two seals in order
- **THEN** the lock exposes a bronze token
- **AND** the player can collect the reward with the normal inventory action

### Requirement: Discovery through local feedback
The five workshops SHALL use physical feedback and at most one actionable key at a time. The shared presentation SHALL also apply to the mill village and pier.

#### Scenario: Arrive or leave
- **WHEN** the player enters a settlement
- **THEN** the controls card and routine tutorial are hidden without suppressing confirmations or vital status
- **AND** leaving restores ordinary HUD behavior
- **AND** preview contains no interaction key

#### Scenario: Discover a mechanism
- **WHEN** the player passes a workshop, pushes a log, crosses seals or waits for processing
- **THEN** no instruction, sequence, progress text or reward caption appears
- **AND** a grounded slime on the seam or a hooked slime facing the crane can see the applicable key alone

#### Scenario: Valid actions only
- **WHEN** the closest loose item is reachable, unobstructed and fits
- **THEN** its pickup key takes priority and disappears on collection or loss of eligibility
- **WHEN** no pickup takes priority and the next release would feed clay into the nearby idle kiln
- **THEN** only the release key appears
- **AND** unsuitable cargo, blocked release, missed aim and busy receivers give no feed key
