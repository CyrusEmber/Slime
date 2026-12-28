# Spec Delta

## Purpose

Defines how a height field is produced from a parameter block, and the derived fields every other module samples. A height field is the single source of truth for ground height; nothing else may invent terrain height.

## ADDED Requirements

### Requirement: Height field construction is deterministic

A parameter block and a seed SHALL produce a byte-identical height array on every run and on every machine.

#### Scenario: Same inputs, same field
- **WHEN** the same parameter block and seed are built twice in one process and once in a separate process
- **THEN** all three arrays are identical element for element

#### Scenario: Different seed, different field
- **WHEN** only the seed differs
- **THEN** at least 50% of cells change by more than one grid cell of height

### Requirement: Operator order is explicit and observable

Operators SHALL run in the order listed in `terrain.operators`.

#### Scenario: Swapping two operators changes the result
- **WHEN** a flat 0 m fixture with fully quantised 1 m terraces and a 0.4 m centreline carve is processed with the carve before or after terracing
- **THEN** only the carve applied after terracing produces a 0.4 m centreline drop from the original height

#### Scenario: Erosion is visible in the field
- **WHEN** a field is built with and without `droplet_erosion`
- **THEN** the eroded field has a lower mean absolute slope and a lower 99th percentile height than the un-eroded field

#### Scenario: Terracing quantises height
- **WHEN** `terrace` runs with `step_m` of 0.5
- **THEN** the height histogram shows accumulation at multiples of 0.5 m within one quarter of a step

#### Scenario: Spline carve is local
- **WHEN** a carve of `depth_m` 1.0 and `width_m` 3.0 runs over a flat field
- **THEN** height at the centreline drops by 1.0 m within 2%, and height at 3.0 m from the centreline drops by less than 5% of that

### Requirement: Thermal erosion bounds slope

After `thermal_erosion` runs with `talus_deg` θ, no interior cell SHALL have an interior downhill neighbour steeper than θ plus one grid diagonal's worth of tolerance. The tile perimeter follows the shared-edge constraint.

#### Scenario: Slope ceiling holds
- **WHEN** a field with an initial cliff steeper than 60° is thermally eroded at `talus_deg` 35
- **THEN** the maximum slope between interior neighbours is at or below 35° plus the tolerance

### Requirement: Flow accumulation follows terrain

`flow_accumulation` SHALL assign each cell the upstream area draining into it.

#### Scenario: Valley axis collects the most
- **WHEN** a synthetic V-valley draining to one edge is analysed
- **THEN** the cell with the maximum accumulated area lies within one cell of the valley axis

#### Scenario: Peaks collect nothing
- **WHEN** the same field is analysed
- **THEN** cells on the divide have accumulated area equal to one cell

### Requirement: Derived fields are consistent with the height field

`slope_field`, `curvature_field` and `water_distance` SHALL agree with an independent finite-difference or distance recompute.

#### Scenario: Slope matches finite difference
- **WHEN** slope is sampled at any cell and compared against a central-difference recompute of the height field
- **THEN** the two values differ by less than 1°

#### Scenario: No invalid values
- **WHEN** any derived field is sampled at every cell, including border cells
- **THEN** every value is finite

### Requirement: Tiles regenerate in isolation

Tiles with the same recipe and grid spacing SHALL sample noise at shared world grid coordinates using the world seed. Tile-local random choices SHALL use a seed derived from the world seed and tile coordinates. Warp and erosion that operate on the local array SHALL leave the tile perimeter unchanged.

#### Scenario: Isolated rebuild matches
- **WHEN** one tile is regenerated alone and compared against the same tile from a full-world build
- **THEN** the two height arrays are identical

#### Scenario: Seams are clean
- **WHEN** two adjacent tiles use the same recipe and grid spacing and are generated independently with noise, warp and erosion enabled
- **THEN** every final sample height along their shared edge is identical from both sides

### Requirement: Terrain colour follows height and slope only

Terrain vertex colour SHALL be a function of height and slope, assigned from three hue groups, with variation limited to lightness and saturation.

#### Scenario: No noise mixing
- **WHEN** the same height and slope occur at two distant positions
- **THEN** the assigned band index is the same at both

#### Scenario: Hue group count is three
- **WHEN** the band table is validated
- **THEN** every band references group 0, 1 or 2, and any other value is rejected with an error
