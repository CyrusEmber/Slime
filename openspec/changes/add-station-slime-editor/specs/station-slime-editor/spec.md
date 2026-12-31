## ADDED Requirements

### Requirement: Station editing
The original home station SHALL allow direct symmetric eye placement on the current primitive slime while preserving form change controls.

#### Scenario: Drag and apply
- **WHEN** the player opens the editor at the station, selects eye placement, drags either eye and applies
- **THEN** both eyes and catchlights move symmetrically within the face and the new appearance remains after returning to play without consuming volume or items

#### Scenario: Interrupted draft
- **WHEN** the player cancels, leaves reach, replaces the body or opens another menu
- **THEN** the draft is discarded and the editor releases its camera and controls

#### Scenario: Away from home
- **WHEN** a player outside station reach tries to edit or confirm
- **THEN** the station refuses the change

#### Scenario: Change language
- **WHEN** the language changes during editing
- **THEN** labels update and the current draft remains visible

### Requirement: Suspended inspection
The station SHALL open on a suspended slime in liquid with a round mechanical finger and independent camera and body controls.

#### Scenario: Look around and turn over
- **WHEN** the player orbits, zooms or tumbles the body around either screen axis
- **THEN** the view can reveal the back and belly, and recentering restores the starting view without changing the saved face

#### Scenario: Press and release
- **WHEN** the player presses a visible part of the slime and releases
- **THEN** the fingertip reaches the hit, the nearby surface dents more than the far side, the dent rebounds and the displaced body settles in the liquid

#### Scenario: Miss or leave
- **WHEN** the pointer misses the surface or the player leaves the chamber
- **THEN** no new pressure is applied and the outside physics and stored appearance receive no chamber motion

### Requirement: Journal compatibility
Survival saves SHALL preserve only confirmed primitive eye placement.

#### Scenario: Load a saved face
- **WHEN** a valid save is restored
- **THEN** the primitive body uses the saved placement, or the original placement when the field is absent

#### Scenario: Bad placement
- **WHEN** a placement is malformed or outside the editing range
- **THEN** save validation rejects it

### Requirement: Draft ownership and commit
The editor SHALL keep unconfirmed values in a session draft and the player SHALL be the only writer of confirmed appearance.

#### Scenario: Preview without commit
- **WHEN** the player drags an eye or changes an editor preview value
- **THEN** the current material reflects the draft while the player's confirmed appearance, save data and collision body remain unchanged

#### Scenario: Apply a current draft
- **WHEN** the player applies a draft for the same body and body generation that opened the editor
- **THEN** the player validates the station reach, current form and value range before updating confirmed appearance and the journal value

#### Scenario: Stale draft
- **WHEN** the body is replaced, the player respawns or the body generation changes before Apply
- **THEN** the commit is rejected, the confirmed appearance remains unchanged and the session closes without leaving a chamber binding

### Requirement: Preview isolation
The chamber preview SHALL affect only the rendered surface used by the editor session.

#### Scenario: Chamber interaction
- **WHEN** the player presses, rotates or recenters the suspended body
- **THEN** the chamber updates its temporary surface, probe and camera while the world collider, XPBD state, inventory, recipes and form costs remain unchanged

#### Scenario: Session cleanup
- **WHEN** the player cancels, leaves reach, changes form or closes the editor
- **THEN** temporary chamber velocities, contact weights, camera state and GelSkin preview binding are discarded and the original camera is restored

### Requirement: Organ preview boundary
The station editor SHALL support the small tentacle and small tail as body design previews without turning their session state into world entities.

#### Scenario: Preview tentacle and tail
- **WHEN** the player previews a small tentacle or small tail position, size or motion response
- **THEN** the editor shows the authored preview and stores only the unconfirmed draft while the collision body and world simulation remain unchanged

#### Scenario: Confirm an organ design
- **WHEN** the player confirms a small tentacle or small tail design
- **THEN** only the confirmed design data is attached to the player's appearance or blueprint owner, and the session simulation state is discarded

#### Scenario: Cancel an organ design
- **WHEN** the player cancels an organ preview
- **THEN** the tentacle or tail draft, motion preview and camera changes are discarded without changing the player's body or save

### Requirement: ECS boundary
The editor session SHALL remain outside `SlimeECS` unless confirmed appearance data gains a cross-entity consumer.

#### Scenario: Local editor session
- **WHEN** the player opens the station editor and interacts with a draft or chamber
- **THEN** no temporary editor state is registered in ECS and no editor operation flushes shared world changes

#### Scenario: Shared appearance data
- **WHEN** a confirmed appearance field is later required by another entity system or batch query
- **THEN** only that confirmed field is added to the player's ECS-owned appearance state while draft and chamber state remain local
