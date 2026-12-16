## ADDED Requirements

### Requirement: New forms participate by construction

The shared renderer SHALL resolve visibility and optical interactions from geometry, coverage and material properties. Correctness SHALL be independent of form identity, registration order, node order and per-form priority assignments.

#### Scenario: Add an unknown transparent material

- **WHEN** a test creates a refractive body using the standard form visual path with an unseen identifier and material, then swaps it with an existing body and respawns it
- **THEN** it participates in both directions of water transmission, underwater attenuation, heat distortion and depth ordering without a renderer edit or a bespoke water shader
- **AND** the old body leaves no duplicate, stale distortion, light or invisible depth blocker

#### Scenario: A material omits required optical data

- **WHEN** a new refractive material lacks a valid geometry or coverage provider
- **THEN** validation fails with its resource and missing input before visual acceptance
- **AND** a conventional opaque form continues to use ordinary scene depth

### Requirement: Visibility follows the nearest covered surface

The renderer SHALL evaluate depth along each sampled ray using the current deformed shape. Each covered layer SHALL contribute its own light and transmit only the share allowed by its material. Uncovered fragments SHALL leave colour and depth untouched.

#### Scenario: Exchange front and back

- **WHEN** the space lens passes in front of, intersects in projection with and moves behind the fire shell while the camera orbits
- **THEN** its curved front determines the overlap, its foreground magnification acts on the shell and an opaque part of the shell hides the rear lens
- **AND** reversing creation order and exchanging two instances of the same form preserves those relationships

#### Scenario: Look past an occluder

- **WHEN** a lens, hot plume and refracted body move behind a rock and across the screen edge
- **THEN** no displaced sample drags the foreground into the background, reveals a hidden body, stretches the edge or produces a black border
- **AND** the HUD stays sharp and fixed

### Requirement: Waves transmit visible slimes in both directions

The surface and forms SHALL share Crest's displaced interface, local normals and near-plane classification per pixel. Transmission SHALL bend the visible image of the far side, including transparent bodies, faces, cargo and attached effects, exactly once per crossing.

#### Scenario: Look up from water

- **WHEN** an airborne slime crosses from inside the transmission window into a region of total internal reflection
- **THEN** the visible portion inside the window moves with the refracted background as wave slope changes
- **AND** outside the window reflected underwater scenery replaces direct transmission without a full-strength airborne overlay

#### Scenario: Look down from air

- **WHEN** a shallow slime carrying a visible item is viewed at steep and grazing angles over advancing waves
- **THEN** the immersed silhouette, face and item bend together with the scene and receive water tint while exposed features retain their dry appearance

#### Scenario: Cross a moving wave

- **WHEN** the camera and a deformed slime independently enter and leave water, including a frame with the near plane partly wet
- **THEN** the split follows a single moving boundary with plausible optical displacement and no duplicate outline, missing strip, full-frame switch or residual fog

### Requirement: Optical effects compose in spatial order

The renderer SHALL apply absorption and scattering once per submerged path segment and keep surface refraction, local heat distortion and intrinsic gel or lens refraction distinct.

#### Scenario: Stay entirely submerged

- **WHEN** the camera and subject remain submerged with no interface between them
- **THEN** distant features lose contrast with water path length, the space lens still magnifies the background and ambient water motion causes at most a subtle local shimmer
- **AND** overhead waves do not impose a second surface warp across the frame

#### Scenario: Combine lens, heat and waves

- **WHEN** a camera above water sees a submerged space lens behind a hot plume with textured scenery beyond
- **THEN** the lens magnifies the scenery, the plume bends the lens image and the waves refract the combined view
- **AND** moving the lens in front of the plume removes heat displacement from its front contour while its transmitted background can still shimmer

### Requirement: Submerged fire heats nearby water

Submerged fire SHALL emit bubbles and distort nearby water even when fully detached from the surface. Heat effects SHALL follow the current submerged body and respond to burn intensity without changing fuel, movement or buoyancy.

#### Scenario: Burn at depth

- **WHEN** a hot fire slime remains several body diameters below the waves
- **THEN** bubbles originate on its submerged skin, travel upward along the body, detach, grow and rise through water
- **AND** a warm local glow reaches nearby surfaces and bubble rims, with stronger distortion near the shell and in a rising plume than in adjacent cool water
- **AND** no airborne flame, steam or detached patch of boiling foam appears at the surface above it

#### Scenario: Increase heat and move away

- **WHEN** the same view is replayed from low to high burn and the body moves away or changes form
- **THEN** bubble emission and local background displacement increase with burn while the distant control region stays stable
- **AND** old emission and heating stop, remaining bubbles finish their travel and distortion dissipates without a persistent trail

#### Scenario: Reach the surface

- **WHEN** bubbles reach the moving interface or the hot body breaks the surface
- **THEN** bubbles end at the local wave, steam remains in air and foam and wave disturbance stay local to actual contact
- **AND** exposed fire retains its dry flame and heat haze

### Requirement: Bounded composition preserves visibility

The renderer SHALL bound rendering work independently of the number of form types. If a ray exceeds the supported layer count or lacks a valid screen sample, it SHALL retain the nearest valid surfaces and use a stable local fallback.

#### Scenario: Saturate a pixel

- **WHEN** more transparent bodies overlap than the measured layer capacity and the camera pans past them
- **THEN** opaque blockers and the nearest supported optical layers remain correctly ordered, with no priority reversal, recursive feedback or stale image from another camera
- **AND** the diagnostic reports the overflow so reviewers can distinguish a fallback from normal rendering
