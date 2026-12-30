## ADDED Requirements

### Requirement: Multi-field components and shared lake motion

The store SHALL account for membership per component and retain typed columns and field-level permissions. Koi and swans SHALL share motion while retaining their own behavior.

#### Scenario: Group koi data without losing access control

- **WHEN** the same world registers the grouped koi layout in place of its 14 single-field definitions
- **THEN** all 14 values remain independently accessible using fewer membership bits, and field permissions still isolate speed from position even when field IDs exceed 63

#### Scenario: Read mixed lake motion

- **WHEN** a lake contains swimming koi and a swan defending its nest
- **THEN** the existing activity check reads both species through one motion definition, and each controller advances only its own members with the original timing and events

#### Scenario: Invalid definitions and cached field permissions

- **WHEN** a descriptor fails validation or a cached reader requests a denied sibling field above 63
- **THEN** no partial layout is published and no unauthorized field is exposed or changed
- **AND** relocation, swap removal and restore resolve the current columns and preserve legacy scalar access and dependencies

#### Scenario: A school loses a member during an interruption

- **WHEN** the region repairs order after removal and the remaining fish resume
- **THEN** survivor formation slots, action age, swim time and event order match the original trace and no swan receives koi-only state

### Requirement: Resolve fixed processor fields when compiling a query

The store SHALL resolve fixed component and field names, types, ownership and access rights when compiling a native processor query. A cached query SHALL reuse those checks within the same store and schema. Entity identity, layout membership, region ownership and current row and column locations SHALL remain runtime checks.

#### Scenario: Reuse fixed lake inputs across members and steps

- **WHEN** a world repeatedly calls `step_koi`, `step_swan` and `lake_in_range` with compiled queries
- **THEN** the processors perform zero name lookups for fixed ECS fields and components during execution, including the koi exclusions in the swan writer
- **AND** the range reader uses the optional position column where present, preserves the ordered script fallback and stops at the first hit
- **AND** legacy scalar koi fields and grouped fields produce the same motion, events and poses as their respective reference traces

#### Scenario: Reuse respects permissions and current storage

- **WHEN** a reader and a writer share a layout but differ in access to fields above 63, or a member moves after a swap, relocation or restore
- **THEN** each query retains its own access rights and resolves the current columns without retaining row or column pointers
- **AND** stale handles, wrong regions and attempts to move koi through the swan writer are rejected without partial writes
