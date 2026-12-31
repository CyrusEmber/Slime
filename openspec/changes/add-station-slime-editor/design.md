## Decisions

Use a close camera on the existing station and the player's gel skin. Move only the rendered surface for the session. The collision body stays in reach and the original camera returns on exit. The editor owns a bounded two-dimensional draft. The shader uses its offset for both eyes and catchlights. Only the confirmed primitive offset survives rebuilding or saving.

## Editor state and ownership

Keep the current editor as the session controller. It owns the UI, camera, input routing and the existing chamber preview. Add a small `SlimeEditorDraft` value object for the values that may survive an Apply action. The draft stores the body instance, body generation, original eye offset and current eye offset. It can reset and report whether it is dirty. It does not run the chamber simulation, update materials or write the player.

`chamber_gel.gd` remains the temporary surface simulation. `culture_chamber.gd` remains the device and probe presentation. Their velocities, contact weights, probe motion, camera orbit and other animation state are session-only. They are discarded on Cancel, Escape, leaving reach, body replacement, respawn or form change.

The player is the only writer of confirmed appearance. `face_editor.gd` previews a draft through the existing material, then calls the player's editor commit method on Apply. The player rechecks the current body, body generation, player entity, station reach, form and eye bounds before changing `eye_offset`. A failed check leaves the draft and confirmed appearance unchanged. A successful commit updates the material and the value used by the survival journal.

The station exposes its editor anchor and reach through a public interface. The editor does not read private station nodes. The collision body, XPBD state, inventory, recipes and form costs remain outside the editor session.

## ECS boundary

The editor session does not register an ECS entity or store chamber state in `SlimeECS`. The preview is local to one view, has no world gameplay effect and has no batch or cross-entity consumer. The confirmed eye offset remains player-owned for this change. Add an ECS appearance field only when confirmed appearance is required by another entity system, batch query or remote view.

## Chamber interaction

The station supplies a world-space chamber at its core. The editor owns the camera, zoom and pointer gestures. A temporary elastic surface uses the player's tetrahedral boundary directions, damped radial motion and volume compensation. Its vertex positions feed the existing gel skin instead of moving the world collider. The same surface defines pointer hits and fingertip contact. The device owns the liquid, bubbles and one articulated round probe. Recentring clears momentum. Eye placement locks a stable frontal view until the player applies or cancels.

## Non-Goals

No remote editing, new scenes or cost changes. The small tentacle and small tail trials cover authored placement, size, motion response and signal attachment. Full organ construction, arbitrary signal graphs and remote editing remain outside this change.

## Verification

Keep the existing station checks and add regression coverage for Apply, Cancel, Reset, missing legacy `eyes`, body replacement, respawn, leaving station reach and out-of-range offsets. The editor must never move the collision body or leave a chamber binding after it closes. Run `./verify.ps1 form_station home_berry_care language survival_journal` after the refactor.
