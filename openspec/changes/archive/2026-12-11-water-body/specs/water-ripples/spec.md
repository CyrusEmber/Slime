# Spec Delta

## Purpose

Defines visible water disturbances from object crossings, wakes and rain. These effects never feed buoyancy.

## ADDED Requirements

### Requirement: Entry ripples scale with impact

An object crossing the surface downward SHALL raise waves whose amplitude and expansion speed increase with impact speed up to their caps. Object size sets the wave scale and lifetime.

#### Scenario: Impact speed scales amplitude
- **WHEN** two entries are made at one third and at full impact speed
- **THEN** their peak source amplitudes below the cap differ in approximately a 3:1 ratio, within 15%

#### Scenario: Weak entry stays quiet
- **WHEN** an object crosses the surface at very low speed
- **THEN** no visible ring is produced

#### Scenario: Slime splash reaches the edge of the body
- **WHEN** the playable slime drops from 1.0 m above still water
- **THEN** the initial round crest starts near its body radius and the source amplitude is at least 7 mm

### Requirement: The entry footprint shapes the ripple

The ripple footprint SHALL respond to the cross-section and shape an entering object presents to the surface. Directional footprints stay oriented with the contact that produced them.

#### Scenario: An elongated object strikes in two orientations
- **WHEN** the same elongated body enters end-first and broadside at matched impact speeds
- **THEN** the end-first entry produces a compact round ripple, and the broadside entry produces a wider, stronger ripple elongated along the contact

### Requirement: Slime splashes show water displaced by energetic contact

An energetic slime crossing SHALL disturb the water when the lower skin passes the waterline. The footprint SHALL scale with the body. Fine outgoing ripples SHALL bend the surface normals and refraction, alongside broad mesh displacement. The curved crown mesh SHALL carry the main splash silhouette and release smaller ballistic droplets from its lip. Fast or sharply turning shallow wading SHALL throw a small sideways spray.

#### Scenario: A fast drop splashes

Judge the matched captures against `ref/water splash.png` first. Look for a rolled foot that stays connected to the displaced surface, clear water spanning the lower front of the slime, uneven peaks with clustered beads, and a coherent outer swell with short foam breaks after the crown folds. Use the size ranges as secondary checks.
- **WHEN** the slime drops from 1 m into still water
- **THEN** the surface mesh dips near the body while a translucent, petaled sheet lifts from the displaced waterline
- **AND** the rim stays low during initial contact, then opens into a connected scalloped wall as the body descends, and thins back into the moving surface
- **AND** the lower skirt rolls outward along the waterline, then flattens as the upper sheet stretches, keeping the membrane rooted in the surface
- **AND** around 167 ms broad outward-leaning tongues are separated by low saddles. Where a bead breaks away the local rim drains while a neighbouring tongue is still extended
- **AND** the wall shows tinted transmission and refraction, with brighter highlights on the rounded lip and thinner tips
- **AND** at its peak the crown reaches roughly 1.3–1.8 body radii with the continuous wall around 15–25% of the exposed slime height and a few irregular lobes rising higher
- **AND** 2–6 larger drops and 8–32 smaller drops peel away from the crown over the course of the impact
- **AND** beads first pool at the lip, then climb crooked necks that pinch before breaking in staggered groups. At peak the lip shows attached, stretching and recently released drops together, some chains carrying a second accumulated bead, and each break sheds one or two smaller satellites
- **AND** a bead keeps its visible width when it detaches, and the lower spray stays close to the surface during collapse
- **AND** the crown and impact droplets clear within 0.55 s while the outer crest travels beyond two body radii
- **AND** as the wall falls back, two short uneven waves fill a wider band around the slime with intermittent narrow foam fragments and low churn droplets, then fade inside the continuing outer crest
- **AND** patches of pale foam appear intermittently on the spreading crest and dissolve

#### Scenario: An oblique drop carries momentum into the splash
- **WHEN** the slime enters with comparable downward speed and appreciable horizontal motion
- **THEN** the crest pushes farther and rises higher along the direction of travel
- **AND** the crown and airborne drops carry the same directional bias
- **AND** as horizontal momentum increases the trailing sheet drains to the waterline while the leading sheet retains its raised lip, as in the directional silhouette of `ref/directional splash.png`

#### Scenario: The slime leaves the water
- **WHEN** upward motion carries the slime clear of the water
- **THEN** the surface briefly lifts under the departing body and settles into a depression with ripples spreading outward
- **AND** a narrower draining sheet pulls inward toward the departing body, sheds a few drops, and falls back into the moving surface
- **AND** the drainage trails the slime when it moves sideways
- **AND** the next energetic landing produces a fresh entry splash

#### Scenario: Gentle movement stays quiet
- **WHEN** the slime crosses the waterline gently, floats at rest or wades slowly without turning sharply
- **THEN** no airborne spray appears

#### Scenario: Fast wading throws spray to the sides
- **WHEN** the wet slime moves quickly or makes a sharp turn at speed in shallow water
- **THEN** it throws a small sideways spray separate from the trailing wake

#### Scenario: A half-submerged slime pushes water ahead
- **WHEN** the slime advances while its body intersects the water surface in shallow or deep water
- **THEN** a low bow wave forms at its leading waterline and grows into an outward-curving sheet as speed increases, following the contact while earlier disturbances spread behind
- **AND** at speed drops separate from the front shoulders while the trailing side stays low, following `ref/directional splash.png`
- **AND** when the body stops pushing or leaves the water, the raised sheet drains into the surface and the displaced water continues to travel

### Requirement: A moving body leaves a wake

A body floating and moving across still water SHALL leave a trailing wake pattern.

#### Scenario: Wake visibility
- **WHEN** a floating prop moves at 0.6 m/s across still water
- **THEN** a V-shaped wake is visible in the seabed-detail capture

### Requirement: Rain raises ripples

When rain intensity is above zero, droplets SHALL inject ripples across the surrounding water area at the configured rate.

#### Scenario: Rain off is silent
- **WHEN** rain intensity is zero
- **THEN** no rain-driven rings appear

### Requirement: Ripple animation advances on a fixed step

The ripple field SHALL advance on a fixed simulation step accumulated from frame time.

#### Scenario: A frame spans multiple steps
- **WHEN** the accumulated frame time covers two simulation steps
- **THEN** the field advances two steps and carries the remaining time into the next frame

### Requirement: Ripples are centred without swimming

The ripple region SHALL be positioned so that its contents do not drift relative to the seabed as a body moves.

#### Scenario: No drift over a long walk
- **WHEN** a body moves the ripple window for 10 s
- **THEN** visible rings within the overlap stay anchored to fixed seabed features
