## ADDED Requirements

### Requirement: Conservative static occlusion
The playable generator SHALL derive occluders from terrain and opaque static structures without creating new gameplay contacts.

#### Scenario: Play viewport
- **WHEN** the valley enters play
- **THEN** the viewport enables native occlusion by default unless launched with `--no-world-occlusion`, leaves preview settings untouched and restores the previous value on unload

#### Scenario: Mountain slope
- **WHEN** a high terrain tile is built
- **THEN** its low resolution occluder stays below the rendered surface at all terrain detail levels

#### Scenario: Structural opening
- **WHEN** a wall, roof or curtain contains an opening
- **THEN** the generated triangles leave gaps, glazing and movable parts unobstructed

### Requirement: Local building batches and adaptive terrain
The generator SHALL preserve placement, color, animation and contacts when splitting long architectural batches, and preserve a conservative lower bound at every subdivision.

#### Scenario: Distant street
- **WHEN** repeated structural parts occupy separate districts
- **THEN** dense static batches have district-local bounds while articulated instances retain their motion

#### Scenario: Narrow summit
- **WHEN** coarse sampling loses a ridge
- **THEN** use finer aligned blocks under elevated terrain while keeping flat areas coarse and never crossing the surface

### Requirement: Live occlusion diagnostics
The GM panel SHALL let players independently switch native occlusion and inspect the generated geometry in both languages.

#### Scenario: Inspect while playing
- **WHEN** the overlay is toggled on and off
- **THEN** actual terrain and structure occlusion geometry can be distinguished while the native viewport setting is unchanged and no diagnostic meshes remain when hidden

### Requirement: Spatial forest rendering
Dense forest batches SHALL restrict their bounds to local active instances while preserving detail and contact rules.

#### Scenario: Change of detail
- **WHEN** a tree changes detail during camera motion
- **THEN** its active trunk and crown remain present exactly once with original transforms and its old slot no longer expands the active bounds

#### Scenario: Town canopy
- **WHEN** a settlement is generated in GPU play
- **THEN** full and distant tree parts use the same 16 m local XZ grouping and the existing ForestHLOD thresholds, without duplicating trunk bodies

#### Scenario: Nested valley density
- **WHEN** a 64 m forest cell holds at least 48 trees and a 32 m quadrant contains at least 20 of them
- **THEN** that quadrant uses 16 m groups at levels 0 and 1, 32 m at level 2, and the parent at levels 3 and 4
- **AND** less dense quadrants retain the previous grouping

#### Scenario: Moving forest camera
- **WHEN** controllers select tree levels for the current viewport during motion or a camera switch
- **THEN** each tree retains the level given by the original per-tree projection and strict hysteresis comparisons, including equality at either limit
- **AND** shared samples cannot carry across frames or different active cameras or survive a change of camera pose, projection or viewport height within the same frame
- **AND** first selection starts from level zero with the original strict downward cut comparisons

#### Scenario: Conservative cell reuse
- **WHEN** the camera moves in multiple small steps
- **THEN** skipped updates retain the last complete scan as the motion anchor
- **AND** an uncertain cell evaluates each tree once, deriving its next bound from the resulting level without a second selection pass
