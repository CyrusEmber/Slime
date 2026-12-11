# Spec Delta

## ADDED Requirements

### Requirement: Waves displaced by the slime continue to propagate

A partly immersed slime SHALL displace water at its moving waterline. Once a crest leaves that contact, it SHALL propagate across the surface on its own heading and lose amplitude with distance. Judge the forward sheet, successive curved wave ridges and lower trailing disturbance against `ref/directional splash.png`. Compare the near-side waterline, raised forward shoulder, and vacated path together at gameplay scale. Judge their motion in fixed-camera playback.

#### Scenario: Sustained forward movement produces a wave train
- **WHEN** the half-submerged slime accelerates and continues straight through still water
- **THEN** a low wave builds at the leading contact and steepens into a sheet during the stronger push
- **AND** the near-side lip connects the disturbed surface to a broad, outward-leaning sheet on the leading shoulder. Its irregular rim draws into narrow necks and detached beads, with the rear open to lower churning water as in the reference
- **AND** in the forward-push still a lower tongue rises across part of the visible body waterline. Several curved ridges with water visible between them lead back from the near shoulder to the shorter, broken folds in the vacated path
- **AND** successive crests spread away from the shoulders with troughs visible between them. A crest can be followed past a stationary point in the scene as a newer crest forms nearer the body

#### Scenario: Water continues to churn where the body has passed
- **WHEN** the partly immersed slime passes a fixed patch of water and moves fully clear of it
- **THEN** low, uneven folds continue to rise and fall within the vacated path, inside the outward-travelling wake crests
- **AND** in fixed-camera playback the folds change shape and gradually subside into the surrounding ambient swell as the slime moves away or turns

#### Scenario: A front crest travels beyond a stopped slime
- **WHEN** the moving slime comes to rest with a visible crest immediately ahead of it
- **THEN** that same crest advances beyond the stopping point and the gap between it and the stationary body grows
- **AND** the water piled against the body subsides while more distant waves continue to travel and weaken. After the water settles, the stationary body produces no further wave train

#### Scenario: Old and new waves coexist through a turn
- **WHEN** the half-submerged slime makes a 90-degree turn after producing a visible wave train
- **THEN** a crest identified before the turn continues on its original heading relative to the shore
- **AND** a new crest builds at the newly loaded side as the body pushes into it. Both sets of waves remain visible during the turn and can overlap near the bend

#### Scenario: A sharp turn releases the old sheet and builds a new bow
- **WHEN** the player switches direction sharply while a raised sheet is still touching the leading side of the moving slime
- **THEN** the old lip carries on from its pre-turn location, loses height and spreads into a broader, lower ridge. This transition is visible from the fixed camera at normal playback speed
- **AND** as the body gains speed into the new heading, a separate rise starts at the new contact patch. It grows from a low bulge into a sheet if the push is strong enough
- **AND** during the transition the lowering old lip and the growing new rise can be identified at distinct positions relative to the shore

#### Scenario: Steering reverses while the body is still coasting
- **WHEN** the player commands a reversal while the half-submerged body still slides along its previous path
- **THEN** the timing and position of the new ridge follow the immersed body's displacement relative to the water. A developed reverse-facing sheet appears only after that contact has built a ridge on the new side
- **AND** a brief opposite input that barely displaces water on the new side produces at most a small local disturbance there

#### Scenario: A gradual bend produces a continuous curved wake
- **WHEN** the slime follows a smooth arc at sustained speed
- **THEN** newly displaced ridges join along the curved path, with a continuous rise at the leading contact through small heading changes
- **AND** older ridges spread away from the earlier portions of the arc and remain traceable relative to the shore
