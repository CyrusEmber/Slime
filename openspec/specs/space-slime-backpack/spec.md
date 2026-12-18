# space-slime-backpack Specification

## Purpose
In island survival, players can move supplies between their own bag and the space slime’s bag to manage their load and choose which items to process.

## Requirements

### Requirement: Companion inventory beside the player

Island survival SHALL show a pale silver four-column, two-row companion bag beside the player grid when B opens inventory.

#### Scenario: Organize the companion bag

- **WHEN** the player rearranges items on the right and reopens the menu
- **THEN** the items keep their positions and show the usual hover details
- **AND** the player grid retains its fixed core and form-specific limits

### Requirement: Transfer individual pickups

Players SHALL be able to drag in either direction without duplicating or losing items.

#### Scenario: Move or exchange

- **WHEN** a pickup is dropped into an empty or occupied slot in the other bag
- **THEN** it moves to that position or swaps with the occupant
- **AND** only items in the player bag contribute to player load, processing and death drops

#### Scenario: Reject an invalid transfer

- **WHEN** the destination is the core, locked or outside the grids, the resulting player load would exceed capacity, or the drag is cancelled
- **THEN** both bags retain their items, positions and load
