## ADDED Requirements

### Requirement: Model production workspace

The pipeline SHALL store each model's production records under `assets/models/production/<model>/` and isolate production files with `assets/models/production/.gdignore`. Stable IDs SHALL identify models, parts, sides, design sets, spatial baselines, cameras, media and revisions. Each completed revision SHALL pin its source, parent when applicable, dependency revisions, evidence and generation settings. The pipeline SHALL distinguish pending writes from completed revisions.

#### Scenario: Independent model and part histories

- **WHEN** two models have a left greave V2 and one also has V10 being rendered
- **THEN** each model resolves its own assets and the incomplete V10 is visibly pending
- **AND** after completion V10 sorts above V2 without changing the accepted revision or runtime imports

### Requirement: Traceable original geometry and joint frames

The analyzer SHALL preserve source identity, hierarchy, node transforms and the reversible mapping between original world space and a documented millimetre frame. It SHALL record proportions, sided landmarks, joint centers, orientations, local axes and parent relationships. Joint data SHALL distinguish source bones, geometric estimates and reviewed corrections, with method, evidence and review state. Approved corrections SHALL create a new baseline and identify affected descendants.

#### Scenario: An unskinned character is analyzed

- **WHEN** the analyzer reads an unskinned GLB with multiple transformed mesh nodes
- **THEN** measured landmarks round trip through the documented transform within the declared numeric precision
- **AND** the report identifies mesh membership, scale, character left, grounding and unresolved joint axes
- **AND** inferred joints remain unconfirmed until reviewed

#### Scenario: An ankle estimate is corrected

- **WHEN** a reviewer confirms a different ankle orientation
- **THEN** the next baseline retains the estimate and correction separately, flags dependent fit checks for review and keeps the previous revision reproducible

### Requirement: Surface projections

Source boundaries, creases, curvature, surface normals and attachment regions SHALL be traceable to source geometry. Projection evidence SHALL include silhouette, depth, normals, part IDs and relevant landmarks from registered cameras.

#### Scenario: Inspect a greave ridge

- **WHEN** a reviewer selects the front ridge of a greave in a registered view
- **THEN** the projection identifies the corresponding source region and camera frame for checking its depth and surface orientation

### Requirement: Section evidence

The analyzer SHALL produce world-horizontal and limb-local sections at the existing or finer sampling resolution. It SHALL retain ordered intersections, resampled profiles, connected components, holes, exclusions and section frames. Valid profiles SHALL include extents, area, centroid, principal directions and twist where identifiable.

#### Scenario: A limb is tilted and a neighboring plate intersects its cutting plane

- **WHEN** a local section intersects the selected limb and a separate plate
- **THEN** the profile identifies the two components and records which surface contributes to the limb measurement
- **AND** the local plane follows the limb axis and the original intersections remain inspectable in world space

#### Scenario: Source geometry leaves an open or ambiguous section

- **WHEN** connectivity prevents a reliable enclosed area or orientation measurement
- **THEN** the profile retains the observed edges, flags the affected measurements as unavailable and records the reason

### Requirement: Reusable registered design library

The pipeline SHALL inventory all declared parts against every applicable design view. Each entry SHALL identify its source art, design revision, side, crop, context image, visible mask, visibility, anchors, registration transform and calibration quality. It SHALL preserve source pixels and distinguish mirrored, occluded and missing evidence. It SHALL reuse valid crops and projections and invalidate dependent data when inputs change.

#### Scenario: A shoulder has a dedicated design

- **WHEN** a revision uses a new shoulder drawing while the torso still uses the full-body design
- **THEN** the shoulder resolves its own registered crop and the torso retains its original reference
- **AND** hidden shoulder surfaces remain unknown and the previous shoulder revision retains its earlier drawing

#### Scenario: Only the greave geometry changes

- **WHEN** the master art, registration, original GLB and camera inputs remain unchanged between iterations
- **THEN** the next review reuses part art, source projections and matching previous renders without a new capture
- **AND** a subsequent edit to one mask invalidates only evidence derived from that mask

### Requirement: Assembly and fit verification

The pipeline SHALL preserve confirmed attachment frames while using visible design features for shape targets. It SHALL record deviations and conflicting evidence. Each assembly SHALL pin the exact part revisions and baseline used, distinguish accepted and latest trial configurations, and record static intersections, interface clearance, sampled poses and motion interference separately. Existing thresholds and pose coverage SHALL be maintained.

#### Scenario: A new greave is tried against accepted adjacent parts

- **WHEN** a trial assembly uses a new left greave with accepted knee and boot revisions
- **THEN** its composition and matched whole-model views are reproducible and the accepted assembly remains unchanged
- **AND** the report separates knee and ankle offsets, measured clearance and tested poses from any untested movement

### Requirement: Reversible migration and archival

The pipeline SHALL inventory legacy model outputs, source references, review evidence, archives and script dependencies before migration. It SHALL verify ownership, hashes, consumers and rollback mappings before retiring legacy model paths. It SHALL preserve unrelated outputs and prevent silent replacement of missing dependencies. Archival SHALL move the complete eligible revision and restoration SHALL refuse a conflicting destination.

#### Scenario: A legacy render is stored in another version's folder

- **WHEN** a V4 shoulder render is discovered in V5 and a builder reads V5 by path
- **THEN** the inventory maps the image to V4 and records the builder dependency before any move
- **AND** unresolved ownership, active writes or verification failures leave the original files recoverable and block cleanup of the affected path

#### Scenario: A revision is referenced by an assembly

- **WHEN** archival would break a pinned assembly or a builder's file reference
- **THEN** the operation identifies the affected consumers and preserves their access before allowing the move
- **AND** restoring an eligible archived revision preserves its original ID, media, source content and history
