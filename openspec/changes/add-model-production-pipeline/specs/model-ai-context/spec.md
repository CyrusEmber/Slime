## ADDED Requirements

### Requirement: Task-scoped local context retrieval

Before revising a model, the assistant SHALL invoke a local context command with model, part, revision selector, views and task focus. The command SHALL pin the revision, baseline, design, pose and camera IDs for the request and return a compact JSON record. Retrieval SHALL work offline without an upload or API key.

#### Scenario: Request a left greave silhouette and fit revision

- **WHEN** the assistant requests the latest Ashen Dawn left greave in front and left views with silhouette and fit as the focus
- **THEN** the result identifies the exact revision, matching design, GLB projection, working renders, knee and ankle frames, relevant profiles and adjacent attachment constraints
- **AND** it includes units, frames, representative section samples, review state, open issues and evidence IDs
- **AND** it excludes unrelated armor histories and identifies which values are measured, inferred or approved
- **AND** retrieval leaves source assets, review decisions and version history unchanged

#### Scenario: Follow up on a narrow section interval

- **WHEN** the assistant requests detailed samples for a height interval from the previously resolved evidence while a newer revision appears
- **THEN** the query returns the requested interval in the original frame with sample coordinates and source IDs pinned to the earlier request
- **AND** the assistant can trace samples back to the full profiles without receiving all meshes or unrelated tables

### Requirement: Image handoff to the current assistant

The local result SHALL list readable project image paths with roles, captions, view, side, source identity, registration quality and visibility. The assistant workflow SHALL open the relevant images through its local image reader and consume their paired spatial records before making visual claims. It SHALL retain the evidence IDs used by a new revision. No manual screenshot or reattachment by the user SHALL be required for accessible registered images.

#### Scenario: The assistant sees the selected images

- **WHEN** the user asks for a shape correction and the matching material is available
- **THEN** the assistant receives the actual part artwork, neighboring context where relevant, GLB projection and candidate render for the requested views alongside their measurements
- **AND** the review can identify the evidence for a visible feature and its corresponding spatial constraint
- **AND** a run that only prints filenames fails the image handoff check

#### Scenario: A reference is occluded or requires a mirrored view

- **WHEN** a selected view uses a mirrored source or contains hidden surfaces
- **THEN** the returned evidence labels the original side, transformation and unknown regions
- **AND** the assistant limits conclusions about those regions to the evidence available from other views or geometry

### Requirement: Explicit evidence gaps and conflicts

The resolver SHALL distinguish unavailable, stale, ambiguous and conflicting evidence from usable evidence. It SHALL identify affected views and the input that requires attention. A request for an unknown subject or an unresolvable pinned revision SHALL exit unsuccessfully with a diagnostic. A partial response SHALL make usable and unavailable items explicit. The assistant SHALL respect the confirmed spatial constraints and report conflicts with visible design targets.

#### Scenario: The requested design has changed

- **WHEN** the registered crop was derived from an older source hash and no current registration exists
- **THEN** the result marks that crop stale and identifies the registration needed for the requested design
- **AND** it never silently substitutes another version, side or design set

#### Scenario: Design and anatomy disagree

- **WHEN** the reference silhouette would require moving a confirmed ankle pivot or a protected adjacent plate
- **THEN** the result exposes both the target and the constraint in their documented frames
- **AND** the assistant flags the conflict and preserves the confirmed frame pending an explicit change to the baseline
