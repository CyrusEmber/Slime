## ADDED Requirements

### Requirement: Inspectable play controls
The game SHALL expose play bindings in the Inspector and use distinct menu keys.

#### Scenario: Switching menus
- **WHEN** the player presses Tab, clicks the guide tab and presses B
- **THEN** the backpack, guide and construction menu open in turn without stacking

### Requirement: Local map
The map SHALL track the player without stopping simulation.

#### Scenario: Toggle while moving
- **WHEN** the player presses M, moves and presses M again
- **THEN** the map shows local terrain with a centered player and then closes

### Requirement: Context interaction
One physical E press SHALL activate at most one available world interaction.

#### Scenario: Pickup near a kiln
- **WHEN** a player in range of a kiln and a reachable pickup presses E
- **THEN** the pickup takes priority and the kiln does not start
