## ADDED Requirements

### Requirement: Identify and remember a pickup
The game SHALL show the localized name above the target and a separate fixed action prompt with the bound key. It SHALL retain collected kinds in the Tab guide.

#### Scenario: Retarget within reach
- **WHEN** the nearest eligible item changes
- **THEN** the name follows the new item while the key stays in place without restarting its fade
- **AND** successful collection briefly compresses the keycap

#### Scenario: Collect and release
- **WHEN** a player takes a new item then releases it and reloads the save
- **THEN** Tab lists that kind once with its description and available recipes

#### Scenario: Collection fails
- **WHEN** neither player nor companion can take an item
- **THEN** no pickup prompt, discovery or absorption occurs

### Requirement: Browse discovery progress
The guide SHALL group the active item catalog by category, show discovery counts and filter by discovery status.

#### Scenario: Browse undiscovered items
- **WHEN** an undiscovered entry is selected within a category
- **THEN** its stable number and unknown state appear without its name, image, description or recipe
- **AND** switching languages preserves the category, filter and selection

#### Scenario: First collection
- **WHEN** the player first collects that kind
- **THEN** its existing number becomes discovered and both category and overall counts advance once

### Requirement: Absorption feedback
Successful personal pickups SHALL animate independently of gameplay timing.

#### Scenario: Jelly body collects
- **WHEN** the pickup enters inventory
- **THEN** the mesh travels into the body and its soft surface briefly rebounds without altering physics
