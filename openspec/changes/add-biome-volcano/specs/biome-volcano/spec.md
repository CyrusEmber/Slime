## ADDED Requirements

### Requirement: Lava volcano site selection
The generator SHALL require a dedicated volcanic profile from the shared field with a cool rim, basalt shelves, fissures and a hot crater. Prefer continuous cool approaches across stepped columns to a viewpoint with a return path outside gas jets. Distinguish active lava, cooled crust, vents and sheltered cave ceilings. Exclude flowing water, protected routes and ordinary temperate hills.

#### Scenario: Distribution gate
- **WHEN** the shared planner cannot supply a volcanic profile with a reachable return path
- **THEN** the survey SHALL return no sites on ordinary terrain and the regional checks SHALL exercise a generated volcanic fixture before enabling distribution

#### Scenario: Eligible transition
- **WHEN** a cool rim overlooks a hot fissure and a sheltered cave
- **THEN** living trees and ground fauna remain outside damaging heat, bats have overhead clearance and sparks stay near thermal sources

#### Scenario: Unsuitable terrain
- **WHEN** all routes cross active lava or no cave surface exists
- **THEN** the planner SHALL reject the unsafe route or omit the roost respectively, without treating open sky as a ceiling

#### Scenario: Repeatable survey
- **WHEN** preview and play survey the same seed and exclusions in different worker orders
- **THEN** their volcano home identifiers, tree transforms and omission reasons agree and no neighboring range claims the same home

### Requirement: Lava volcano tree set
The biome SHALL provide exactly three representative tree entries (Volcanic black pine, Dragon tree, Charred snag), with three distinguishable natural variants per entry, flexible foliage where present and collision matching supporting wood.

#### Scenario: Tree contact
- **WHEN** an eligible snag breaks at the burn boundary
- **THEN** charcoal detaches once and a cold fragment cannot ignite nearby fuel

### Requirement: Lava volcano species boundary
The regional roster SHALL register exactly three animal species (Rock lizard, Black scorpion, Cave bat) and exactly one monster species (Spark spirit). It SHALL exclude bosses and extra monster variants registered as species.

#### Scenario: Roster inspection
- **WHEN** the regional manifest is loaded with existing wildlife and player forms
- **THEN** its three animal keys and sole monster key remain unique, age and coat variants share their parent key and unrelated actors remain available

### Requirement: Rock lizard behavior
The rock lizard SHALL use the following model and motion cues with independent pose state. Flat grey body, orange ridge and tapering tail. Bask, taste air, scurry, scale a rock and slip into a crack.

#### Scenario: Rock lizard encounter
- **WHEN** Water approaches a basking lizard
- **THEN** it darts along safe warm stone into a fissure, giving the player a safe foothold cue

### Requirement: Black scorpion behavior
The black scorpion SHALL use the following model and motion cues with independent pose state. Glossy plates, paired claws and a segmented tail. Alternate eight feet, threaten, clamp, sting and burrow.

#### Scenario: Black scorpion encounter
- **WHEN** a visitor jumps clear after the raised-tail warning
- **THEN** the strike misses at its committed position and any prior clamp clears before recovery

### Requirement: Cave bat behavior
The cave bat SHALL use the following model and motion cues with independent pose state. Large ears, grasping feet and folding membranes. Hang, unfold, launch, circle, skim and reattach.

#### Scenario: Cave bat encounter
- **WHEN** an impact or flame disturbs a roost
- **THEN** bats leave along a clear cave passage and settle only on supported ceilings after danger passes

### Requirement: Spark spirit behavior
The spark spirit SHALL use the following model and motion cues with independent pose state. Floating ember core and short trailing sparks. Bob, orbit heat, gather, dive, rebound, fall dark and rekindle. Fire-form visitors attract the group.

#### Scenario: Spark spirit encounter
- **WHEN** a water projectile interrupts a dive toward eligible dry fuel
- **THEN** the cooled core falls without igniting fuel and can relight only at a valid heat source

#### Scenario: Interrupted spark spirit action
- **WHEN** the acting monster leaves simulation before its next contact resolves
- **THEN** pending hits and physical attachments are cleared and resuming cannot replay the abandoned action
