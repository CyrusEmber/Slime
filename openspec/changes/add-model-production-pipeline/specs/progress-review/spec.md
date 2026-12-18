## ADDED Requirements

### Requirement: Common progress records and explicit review decisions

The board SHALL consume records with stable subject and parent IDs, target, title, status, versions, media, changes, checks, issues, accepted revision and update time. Model-specific evidence SHALL remain optional for the shared record reader. Production, verification and human acceptance SHALL be tracked independently. The latest candidate and accepted revision SHALL be independently identifiable. Only an explicit human decision SHALL mark a revision accepted or request changes.

#### Scenario: A newer revision passes its automated checks

- **WHEN** a subject has an accepted V2 and a completed V3 passes required checks
- **THEN** V3 appears as awaiting review and V2 remains the accepted revision
- **AND** the summary counts the subject once and distinguishes production, verification and acceptance of V3

#### Scenario: A reviewer requests a change

- **WHEN** the reviewer requests a revision with a reason
- **THEN** the decision remains attached to the selected revision after refresh and the reason appears among the outstanding issues
- **AND** the next candidate starts with its own pending checks

#### Scenario: An unrelated module provides a progress record

- **WHEN** a fixture supplies an item with a target, media and checks without model geometry or a skeleton
- **THEN** the common reader can show its status and evidence without requiring a new game module or a model-specific field

### Requirement: Minimal image and video review

The default browser view SHALL expose subject and part selection, current status, target and result, available views, version history, a change summary and review actions. It SHALL place measurements, spatial evidence, export, archive and restore in secondary actions. Production configuration and analysis controls SHALL stay in scripts. Pending or missing media SHALL be distinguishable from a reviewed result.

#### Scenario: A part has still images only

- **WHEN** the reviewer opens a part with registered images and no video
- **THEN** the default comparison shows the target and latest available candidate with their identities and view
- **AND** no empty video control or configuration panel occupies the main view

#### Scenario: A generated clip is available

- **WHEN** the reviewer selects a registered motion or turntable video beside the image views
- **THEN** the main area plays the local clip with pause, seek, looping, playback speed and fullscreen controls
- **AND** seeking works through byte-range requests and switching revisions stops the old clip and shows only the selected revision's media

### Requirement: Local project comparisons

The board SHALL show local gameplay, PCG, LOD, material and slime comparisons without requiring model manifests. New comparisons SHALL support numbered version folders and saved visual rounds. A review entry SHALL NOT imply acceptance or camera calibration.

#### Scenario: Two versions have motion clips

- **WHEN** a reviewer starts video comparison
- **THEN** both clips use elapsed time from the start, share playback, pause, speed and seek controls and stop or loop at the shorter duration
- **AND** switching subjects releases both clips and the board warns that actions may differ in timing

#### Scenario: A saved round includes a baseline

- **WHEN** both folders have images for the recorded views
- **THEN** the reviewer can compare the baseline and candidate in matching named views

### Requirement: Shared comparison and transparent overlays

The browser and CLI SHALL use the same resolver and export function for registered references, original projections, part revisions and whole assemblies. A comparison SHALL identify its source revisions, view, transform, crop, scale, pose and match quality. Pair and overlay SHALL be directly accessible. Existing split and pixel difference views, three-way reference comparisons and contour evidence SHALL be available on demand. Valid cached inputs SHALL be reusable without running Blender.

#### Scenario: A reviewer compares two nonadjacent revisions

- **WHEN** a reviewer selects V4 and V9 in a common registered view and chooses overlay
- **THEN** the opacity slider appears with A alone at zero, equal blending at half and B alone at full opacity
- **AND** both layers share the viewport pan and zoom and retain their registered alignment
- **AND** exporting the same comparison from either entry point uses the same pinned layers, crop, background and opacity

#### Scenario: A camera or calibration differs

- **WHEN** a requested comparison has different poses, incompatible cameras or an uncalibrated reference
- **THEN** the reviewer sees the exact limitation and can inspect available images side by side
- **AND** unsupported geometric metrics are unavailable and the board distinguishes pixel differences from physical offsets

#### Scenario: A matched whole-model comparison is requested

- **WHEN** a reviewer opens a pinned assembly alongside its design and a previous assembly
- **THEN** the board shows the selected compositions and matched images and identifies trial snapshots separately from confirmed assemblies
- **AND** selecting another part revision does not silently alter the recorded assembly
