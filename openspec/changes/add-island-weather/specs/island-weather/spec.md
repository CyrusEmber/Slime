# Spec Delta

## Purpose

Let a player experience a change of weather on the same island and read its direction, intensity and timing from the scene.

## ADDED Requirements

### Requirement: Independent weather conditions

The island SHALL support rain, snowfall, mean wind, gusts, fog, cloud cover, air temperature and lightning frequency as independent inputs. Weather SHALL preserve the selected base sun direction and the running world.

#### Scenario: A shower passes

- **WHEN** rain stops while cloud cover, fog and wind stay fixed
- **THEN** the cloud cover, mist and wind continue while new raindrops cease
- **AND** the player, camera, inventory, placed vegetation and active water configuration stay in place

#### Scenario: Mixed precipitation becomes a blizzard

- **WHEN** the player combines rain and snow, then reduces rain to zero and raises the wind and snowfall
- **THEN** drops and flakes first coexist, then only windblown snow remains
- **AND** no lightning occurs with its frequency set to zero and no manual trigger

### Requirement: Live weather controls and transitions

F3 SHALL retain the instant sunset and rainy switch and offer independent controls for all weather inputs, surface wetness, snow cover, transition duration and a single lightning event. A timed transition SHALL begin at the current conditions, including when interrupted.

#### Scenario: Adjust a single channel

- **WHEN** the reviewer opens the weather controls, edits fog alone and reopens the controls
- **THEN** the selected fog value is reflected in the view and controls, and the other weather inputs retain their values

#### Scenario: Reject an invalid preset consistently

- **WHEN** play and fixed inspection already have a valid sample and request the same unknown preset or invalid weather input
- **THEN** both report the offending preset or field and preserve the last valid conditions, surface state and event sequence

#### Scenario: Inspect the ground separately

- **WHEN** a reviewer sets wetness and snow cover with precipitation off and freezes the sample
- **THEN** both readings and surface responses reflect the requested levels without starting rain, snow or lightning
- **AND** the edits leave plant ignition, existing water contact deadlines and actor burns unchanged
- **AND** advancing simulation again resumes drying and thaw from those levels

#### Scenario: Reverse a transition

- **WHEN** rain has risen partway from zero toward full intensity and the reviewer requests a timed return to clear air
- **THEN** rain decreases continuously from its current intensity and reaches zero at the end of the return interval
- **AND** accumulated surface water remains available to dry

#### Scenario: Switch instantly

- **WHEN** the existing quick switch or a transition with zero duration selects rainy and then sunset
- **THEN** the target atmospheric conditions apply on each selection without resetting surface history or requiring another scene

### Requirement: Spatial precipitation

Near rain and snow SHALL move through the scene, respect solid cover and stop at the receiving surface. Distant precipitation SHALL remain behind nearer opaque objects.

#### Scenario: Walk under an eave

- **WHEN** the camera moves from open ground under a solid overhang during rain
- **THEN** nearby drops show parallax and brief splashes on exposed ground and leaves
- **AND** the sheltered view still shows rain beyond the eave with no rain streaks or impacts inside

#### Scenario: Watch snow beside a wall

- **WHEN** the camera moves past an exposed wall during snowfall
- **THEN** nearby flakes drift and turn at visibly different depths, the wall occludes distant flakes and snow does not pass through the roof

### Requirement: Wind in world space

Wind SHALL keep its direction relative to the island as the viewer turns. Gusts SHALL travel across exposed foliage. Clouds, precipitation, cloth, flame and smoke SHALL each respond to the same wind.

#### Scenario: Follow one gust across the meadow

- **WHEN** a gust crosses two successive patches of grass toward a palm
- **THEN** the upwind patch bends first, roots remain planted and the crown moves farther than the trunk
- **AND** blades recover before the heavier fronds settle

#### Scenario: Turn against the wind

- **WHEN** the camera turns around an exposed cape and flame in a crosswind
- **THEN** the cape, flame, smoke and precipitation still drift toward the same downwind landmark and the clouds advance in that direction
- **AND** visual bending leaves fire contact, propagation timing, collisions and movement controls unchanged

#### Scenario: Reverse the wind at the kiln in play

- **WHEN** the player observes the knight by the kiln in the generated play entry at rest, reverses a crosswind and then sets calm air
- **THEN** the visible cape deflects to the opposite side with the surrounding foliage and settles when the wind ceases
- **AND** the attachment remains on the knight and the knight's pose, position and collision remain unchanged

### Requirement: Mist at the shore

Fog SHALL soften distant detail independently of precipitation. Low mist SHALL drift along the ground and water with the air while keeping nearby route cues readable.

#### Scenario: Return through fog

- **WHEN** a player approaches the village from the lake in the fog preset with no precipitation
- **THEN** the distant wall loses fine detail while the roofline and entrance remain distinguishable
- **AND** the player can see nearby companions and the bank through gaps in drifting low mist without name labels

### Requirement: Lightning and delayed thunder

Each lightning event SHALL have one location and time shared by cloud illumination, a branched bolt, the response of lit surfaces and delayed thunder. A reduced-flash option SHALL lower the peak light change while preserving event timing. Lightning SHALL cause no ignition, injury or stun.

#### Scenario: See a flash while facing the ground

- **WHEN** a strike occurs outside the camera view over a wet shore
- **THEN** wet stone, armour, gel, mist and water brighten briefly and return to the evolving weather lighting
- **AND** the interface retains its brightness and no additional shadow direction appears

#### Scenario: Replay near and far strikes

- **WHEN** a stationary reviewer triggers one strike at each of two different distances with a clear view of the sky
- **THEN** each cloud flash and bolt precedes one thunder sound, with a longer delay for the farther strike
- **AND** replaying the same events with reduced flash lowers the peak change in scene brightness and keeps both thunder delays

#### Scenario: End a storm before its last thunder

- **WHEN** automatic lightning is turned off after a scheduled flash but before its thunder
- **THEN** the pending thunder still arrives once and no new flashes start
- **AND** unloading the island instead cancels the pending sound so it cannot play on the next island

### Requirement: Repeatable inspection and play

A fixed review SHALL hold the requested sample through warmup and every view. Play SHALL advance weather with simulation time and distinguish a weather hold from game pause. Replay SHALL restore the starting surface and receiver histories, seeds, conditions, timed inputs, view and event sequence without changing island generation.

#### Scenario: Inspect a snow squall

- **WHEN** several inspection views are captured from a single frozen weather sample
- **THEN** cloud and precipitation phases, gust position, wetness, snow cover and flash phase stay fixed and no new event is emitted
- **AND** warmup and extra views neither advance gameplay contact timers nor add impacts or thunder

#### Scenario: Hold weather while playing

- **WHEN** a reviewer holds a rainy sample during a transition and moves a Water attack across dry sheltered grass
- **THEN** the transition, gust phase, atmospheric deposits and pending thunder remain at the held time, while exposed grass remains protected by rain
- **AND** the sheltered plant receives the direct contact and can dry after 6 s of play under shelter
- **AND** resuming weather continues from the held values with no jump for the elapsed play time

#### Scenario: Compare the start and middle of a shower

- **WHEN** a reviewer captures rain onset on dry sand and then a later sample of the same sustained shower
- **THEN** the first sample has falling drops over dry sand and the later sample shows wetter sand and established rain rings
- **AND** changing the number or order of inspection views leaves the sampled conditions unchanged

#### Scenario: Pause and repeat a storm

- **WHEN** play pauses between a flash and its thunder, then resumes and the same sequence is replayed
- **THEN** the pause consumes no weather time, thunder plays once after the remaining delay and the replay reproduces the event time and location
- **AND** changing only the weather seed leaves terrain and prop placement unchanged

#### Scenario: Replay a wet start and an interrupted transition

- **WHEN** a reviewer repeats a recorded route with a wet exposed stone, two differently wetted receivers, a pending thunder sound, a timed wind reversal and a change back to clear air
- **THEN** the same simulation samples reproduce each starting history, the transition values, the event location and one sound at its recorded delay
- **AND** changing render speed or inspection order leaves the sampled weather and receiver histories unchanged
