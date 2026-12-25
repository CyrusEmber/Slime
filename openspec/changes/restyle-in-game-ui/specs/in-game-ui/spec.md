## ADDED Requirements
### Requirement: Readable in-game controls
The game SHALL display legible, consistently themed survival controls and development panels without clipping either language at 1280×720 and 3840×2160.

#### Scenario: Live language change
- **WHEN** the player switches language in an open menu
- **THEN** its entries remain usable with the same choices and values

#### Scenario: Construction and inventory
- **WHEN** the player opens the building list or either bag
- **THEN** the cursor targets the visible controls and the world remains visible for placement or inspection

#### Scenario: Debug overlay
- **WHEN** F3 opens the development controls
- **THEN** the player can inspect performance and change graphics without the panel extending beyond the viewport
- **AND** closing F3 removes the performance readout from the normal HUD
