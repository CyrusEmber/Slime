# Spec Delta

## Purpose

Defines how props are placed on a sampled surface: zones and stamps decide where a region is filled, a density field decides where within it, minimum spacing removes overlaps, and batching keeps the draw-call budget.

## ADDED Requirements

### Requirement: Zones partition the field before any placement

The field SHALL be split into deterministic Voronoi zones, each cell carrying one role from the configured role list, and no cell SHALL be left unlabelled.

#### Scenario: Every cell has a role
- **WHEN** the zone pass runs with roles `landmark`, `fill` and `empty`
- **THEN** every cell carries exactly one of those three roles

#### Scenario: Zone layout is deterministic
- **WHEN** the same seed and the same zone count are used twice
- **THEN** the two label arrays are identical index for index

#### Scenario: Zone count changes with the parameter
- **WHEN** the zone count is raised from 8 to 32 on the same seed
- **THEN** the number of distinct labels increases and every label still appears at least once

### Requirement: Stamps pack inside their allowed zones

A stamp SHALL occupy a rectangular footprint inside a single zone whose role admits it. Accepted footprints SHALL be separated by at least `min_gap_m`.

#### Scenario: No overlap
- **WHEN** any two stamps are accepted
- **THEN** their footprints are separated by at least `min_gap_m`

#### Scenario: Sloped ground rejects a stamp
- **WHEN** a stamp declares `max_slope_deg` 20 and its candidate footprint crosses terrain steeper than 20°
- **THEN** that placement is rejected and reported with the stamp id

#### Scenario: Count cap is honoured
- **WHEN** a stamp declares `max_count` 3 and the field has room for more
- **THEN** at most three instances of that stamp are accepted

### Requirement: Exclusion rules block conflicting neighbours

Stamp roles listed in the exclusion matrix SHALL NOT be accepted closer than the paired `min_distance_m`.

#### Scenario: Landmarks stay apart
- **WHEN** the matrix pairs `landmark` with `landmark` at 40 m
- **THEN** every accepted pair of landmark stamps is at least 40 m apart

#### Scenario: Non-paired roles ignore the rule
- **WHEN** an otherwise eligible `fill` stamp sits 5 m from a `landmark` and no pair lists that combination
- **THEN** the `fill` stamp is accepted

### Requirement: Stamps place contents by rule, not by stored transforms

A stamp SHALL declare the scatter rule ids it owns. Its footprint SHALL filter the candidates that pass each owned rule's base density before spacing is applied. No transform list SHALL be stored for a stamp.

#### Scenario: Contents follow the rule
- **WHEN** a stamp owning one rule is rebuilt after that rule's density is halved
- **THEN** its instance count falls to roughly half, and the stamp's stored data is unchanged

#### Scenario: A stamp narrows a footprint
- **WHEN** the same rule, surface and seed are evaluated over the whole field and with a stamp mask
- **THEN** before spacing, the masked candidates are exactly the whole-field candidates inside the stamp

#### Scenario: An outside candidate cannot block placement inside a stamp
- **WHEN** two eligible candidates straddle a stamp edge within `min_spacing_m` and the outside point comes first in pruning order
- **THEN** the unmasked run keeps the outside point and the stamp-only run keeps the inside point

### Requirement: Density is a product of terms

Each candidate point SHALL be accepted with probability equal to the product of its density terms, clamped to 0–1.

#### Scenario: Zero term blocks placement
- **WHEN** any term evaluates to 0 at a point
- **THEN** no instance is placed at that point

#### Scenario: Count tracks density
- **WHEN** the same rule runs at density 0.1 and at density 0.4 over the same area
- **THEN** the instance counts differ by a factor between 3 and 5

### Requirement: Minimum spacing is honoured

After placement, no two instances of the same rule SHALL be closer than `min_spacing_m` measured on the XZ plane, including instances in different stamps.

#### Scenario: No pairs closer than the spacing
- **WHEN** a rule with `min_spacing_m` 1.4 places 500 instances
- **THEN** every pairwise XZ distance is at least 1.4 m

#### Scenario: Pruning keeps the count plausible
- **WHEN** the same rule runs with and without pruning
- **THEN** the pruned count is lower and at least 40% of the unpruned count

### Requirement: Placement follows the surface

Each instance SHALL be placed at the surface height at its XZ position, offset by `sink_m`, and SHALL optionally align its up axis to the surface normal.

#### Scenario: Height matches the field
- **WHEN** an instance is placed at any XZ
- **THEN** its Y equals the field height at that XZ minus `sink_m`, within 0.01 m

#### Scenario: Alignment is partial
- **WHEN** `align_to_normal` is 0.5 on a 30° slope
- **THEN** the instance up axis sits halfway between world up and the surface normal

### Requirement: Placement is deterministic

The same rule, surface and seed SHALL produce the same instance transforms in the same order.

#### Scenario: Repeat build matches
- **WHEN** the same rule is built twice
- **THEN** every transform matches index for index

### Requirement: Batching keeps the draw-call budget

Instances of one asset and one material SHALL be emitted as a single multi-mesh draw, and collision SHALL be opt-in per rule.

#### Scenario: One draw per group
- **WHEN** a rule places 200 instances of one asset
- **THEN** at most one `MultiMeshInstance3D` is added for that rule

#### Scenario: Collision is opt-in
- **WHEN** a rule sets `collision` to `none`
- **THEN** no collision shape is created for its instances

### Requirement: Rules validate before building

A rule referencing a missing asset, a missing material id, or an out-of-range density map type SHALL fail before any instance is created. A stamp referencing an unknown rule id, a zone role outside the configured role list, or an exclusion pair naming an unknown role SHALL fail the same way.

#### Scenario: Bad rule aborts the build
- **WHEN** a rule names an asset that does not exist
- **THEN** the build reports the rule id and creates no instances for any rule

#### Scenario: Bad stamp aborts the build
- **WHEN** a stamp references a rule id that is not in the scatter list
- **THEN** the build reports the stamp id and creates no stamp and no instance
