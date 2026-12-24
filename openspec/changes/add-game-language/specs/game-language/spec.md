## ADDED Requirements

### Requirement: Select and remember the game language
The game SHALL default to Simplified Chinese and allow switching between Simplified Chinese and English during play and from menus.

#### Scenario: First launch
- **WHEN** the preference is absent or unsupported
- **THEN** the player sees Simplified Chinese

#### Scenario: Switch with a menu open
- **WHEN** the player uses F10 or the language button
- **THEN** the open menu updates its labels and formatted quantities without changing selection, items or simulation state

#### Scenario: Restart
- **WHEN** a player restarts after selecting English
- **THEN** the game loads English and allows switching back to Chinese

### Requirement: Native translations and automatic coverage checks
Godot SHALL load English and Simplified Chinese from PO resources. Automated verification SHALL reject absent, empty, fuzzy or incompatible translations.

#### Scenario: Validate both catalogs
- **WHEN** a literal UI key is absent from both catalogs or a translation loses a formatting argument
- **THEN** quick verification fails and identifies the offending message

#### Scenario: Update a bound text
- **WHEN** a control receives new values and the player changes language
- **THEN** the control shows the latest values with translated labels and unchanged raw arguments
- **AND** rebinding or removing that control leaves no stale updates
