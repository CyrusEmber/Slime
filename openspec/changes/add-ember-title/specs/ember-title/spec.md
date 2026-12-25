## ADDED Requirements

### Requirement: Living title
The title SHALL display Slime and an independent animated 3D island while gameplay is paused.

#### Scenario: Waiting on the menu
- **WHEN** a player watches the title
- **THEN** companions play and rest by a flickering ember while the distant ocean and ruins remain independent of save progress
- **AND** time in the survival game does not advance

#### Scenario: Navigation and entry
- **WHEN** a player switches languages or opens settings and slots
- **THEN** the title world continues without resetting its animation
- **AND** entering the game removes the title viewport without changing the selected save path
