# Spec Delta

## Purpose

Show where precipitation reaches the island, how each material responds and what remains visible or combustible after the weather changes.

## ADDED Requirements

### Requirement: Exposure and local conditions

Exposed surfaces SHALL share the current weather while retaining their own response, shoreline minimum wetness and direct water contact. Solid overhead shelter SHALL exclude new precipitation from covered surfaces. Submerged surfaces SHALL receive no snow or airborne gusts.

#### Scenario: Compare a roof and the boards beneath it

- **WHEN** rain falls on a generated outpost roof above dry boards with matching boards out in the open, including where the solid roof has no collider
- **THEN** the roof and open boards darken while the covered boards stay dry
- **AND** a direct local wetting under cover still affects its intended receiver

#### Scenario: Compare shore and seabed

- **WHEN** wind and cold snowfall reach a shore with exposed and submerged instances of the same grass and stone
- **THEN** air bends the exposed blades and snow collects on exposed upper faces
- **AND** the submerged blades and stones show neither wind-driven bending nor snow

#### Scenario: Walk indoors while holding the weather

- **WHEN** a wet actor enters a porch, tunnel or transformed kingdom gateway with the weather clock held
- **THEN** drops stop reaching the actor while its retained deposits and drying clock stay fixed
- **AND** returning outdoors restores exposure even before releasing Hold

#### Scenario: Cross the raised river

- **WHEN** a soft or floating rigid receiver crosses below the observed river surface above sea level
- **THEN** its sample sheds snow during live weather and resumes accumulation only above the local waterline
- **AND** snow and drop impacts on the bank respect the active displacement field

#### Scenario: Change the settlement in a frozen preview

- **WHEN** the reviewer replaces a generated village with a walled town and then removes the settlement in F6
- **THEN** the gate roof, eaves, belfry and deck shelter the surfaces beneath them in each layout, including buildings without collision shapes
- **AND** removing the last structure restores open sky to its former footprint for materials, precipitation and water impacts while the sampled weather time stays fixed

### Requirement: Wetting and drying

Exposed wetness SHALL build during sustained rain, remain when rain stops and diminish over dry time. Wetness and snow cover SHALL each stay within zero and one. A preset change SHALL preserve both histories. A same-session rebuild SHALL retain session wetness unless an explicit initial value overrides it before the first draw. A deliberate fresh run SHALL start from its own initial conditions.

#### Scenario: Watch a shower at the beach

- **WHEN** an initially dry beach receives sustained rain followed by clear weather
- **THEN** exposed sand grows darker under matched lighting, stays darker immediately after the rain and recovers as it dries
- **AND** the shore retains its original wet band even after exposed sand dries out

#### Scenario: Inspect a partially wet island

- **WHEN** the scene is rebuilt within one session at wetness 0.7 with no override and then rebuilt with an explicit zero
- **THEN** responsive surfaces first draw with 0.7 on the first rebuild and zero external wetness on the second

#### Scenario: Rebuild a wet body in place

- **WHEN** a slime grows or reconstructs the same form while retaining its appearance
- **THEN** its wetness, snow, meltwater and recorded exposure identity survive the body replacement
- **AND** a fresh spawn gets an independent history

#### Scenario: Shelter a mixed outfit

- **WHEN** a knight wearing metal, leather and cloth moves indoors with snow and rain deposits
- **THEN** the three materials stop receiving new rain together and retain their own drying rates and snow capacities during playback
- **AND** the player's gel, rock, movable wood, walls, riverbank and kiln use the same validated response fields without overriding fire or emissive passes

#### Scenario: Restart the game after a storm

- **WHEN** the GM starts a fresh run without authored surface deposits after a run with soaked plants, char, snow and pending thunder
- **THEN** the first view shows dry exposed ground above the tide band, clear surfaces and fresh plant states
- **AND** no prior receiver or thunder event affects the new run

#### Scenario: Respect existing wetness validation

- **WHEN** a session receives two successive wetness writes of 1.4 and then a non-finite write
- **THEN** the first two writes clamp to 1.0, the last keeps 1.0 and the wetness error counter increases by three

### Requirement: Surface history belongs to its receiver

Fixed deposits SHALL remain at their world locations. Each mobile surface SHALL carry its own wetness and snow through changes in exposure. Sharing a material, changing visibility or reusing a draw slot SHALL never transfer deposits, wet protection or burn state.

#### Scenario: Exchange two objects across shelter

- **WHEN** a dry wooden receiver under a roof and a wet receiver of the same material in rain exchange places
- **THEN** both retain their own wetness at the crossing, the newly exposed one wets over time and the sheltered one dries
- **AND** new drop impacts stop on the sheltered receiver while residual wetness can still be visible
- **AND** the wet boards outside and the dry boards beneath the roof keep their own histories

#### Scenario: Leave shelter after a snowfall

- **WHEN** snowfall stops in cold air and a clean character walks out beside a character carrying snow on the same armour material
- **THEN** the first armour stays clean and the second retains its snow when carried under cover
- **AND** leaving and returning to the view or changing detail level preserves each deposit and the snow on the fixed ledge

#### Scenario: Reuse a removed receiver's slot

- **WHEN** a wet receiver is removed and a clean receiver of the same material takes its rendering slot after precipitation ends
- **THEN** the newcomer is clean and the wetness, snow and fire states of surviving receivers are unchanged

### Requirement: Validated material responses

Each material id SHALL resolve to one shared instance per scene library. Its profile SHALL support wet darkening, saturated roughness, drying rate, snow retention, slope cutoff, wind response and stiffness. Existing configured endpoints SHALL remain authoritative. Invalid fields or conflicting definitions SHALL report the material id and field before use.

#### Scenario: Reuse existing wet endpoints

- **WHEN** two callers request the same sand or stone material and sweep wetness from 0 to 1 in ten equal steps
- **THEN** both receive the same instance and each exposed sample uses the configured endpoint curves exactly once
- **AND** no step raises base luminance or roughness at fixed lighting and cover

#### Scenario: Validate the response table

- **WHEN** separate entries supply an unknown field, a wrong type, a non-finite value, an out-of-range value, duplicate darkening sources or a binding to a missing or non-float shader uniform
- **THEN** validation identifies each invalid material and field, including unused entries in a full-table check
- **AND** a valid material that omits optional fields keeps its existing appearance in calm dry conditions

#### Scenario: Vary one response at a time

- **WHEN** equally wet samples dry with different positive drying rates, equal cold snowfall reaches samples with different retention and slope cutoffs, and matching blades face one gust
- **THEN** the faster-drying surface dries first, a zero-retention surface stays clear and cover stops at the configured slope cutoff
- **AND** zero wind response holds the blade still and higher stiffness at equal positive response reduces bending and shortens recovery

### Requirement: Material-specific appearance

At fixed lighting and snow cover, increasing wetness SHALL preserve or lower each responsive material's base luminance and roughness. Surfaces SHALL keep their characteristic texture, transparency and readable features.

#### Scenario: Compare exposed surfaces under the same light

- **WHEN** wetness rises from dry to saturated in the same shore view
- **THEN** bare stone gains a tighter highlight than moss, shells retain a small highlight, wood grain stays visible and cloth darkens
- **AND** wet leaves show narrow highlights and rock retains a smaller fraction of its dry roughness than grass at half wetness

#### Scenario: Change form in a shower

- **WHEN** rain strikes gel, stone armour and solid stone in turn
- **THEN** short-lived beads remain distinct from the gel's broad reflection and the eyes and core remain readable through the gel
- **AND** both stone forms retain opaque rock surfaces with wet highlights and a clear face

### Requirement: Snow retention and melt

Cold snowfall SHALL progressively cover exposed upward-facing surfaces according to their slope and material. Snow SHALL persist in cold air after snowfall ends. Warming through the melt point SHALL reveal damp surfaces that subsequently dry.

#### Scenario: Compare a ledge, wall and canopy

- **WHEN** snow settles on an exposed sloping rock, a roof, an upright wall and a tree
- **THEN** the ledge, roof and upper leaves hold more snow than steep sides or bark
- **AND** the ground under solid cover stays clear and the original terrain and collision heights remain unchanged

#### Scenario: Follow a moving character

- **WHEN** snow lands on a moving character
- **THEN** helmets, shoulders and stone shells retain snow on top, snow rests briefly on gel and the face stays visible
- **AND** visible deposits move with the receiving surface

#### Scenario: Clear cold air followed by a thaw

- **WHEN** snowfall stops below the melt point, the player leaves and returns in the cold, then raises the temperature above the melt point without rain
- **THEN** the same rock retains its cover through the cold interval, progressively sheds it during the thaw and shows a wet edge before it dries

#### Scenario: Thaw consumes a finite deposit

- **WHEN** a snowy ledge and a bare dry ledge warm above 0 °C with no further precipitation
- **THEN** only the snowy ledge gains meltwater, and that gain stops when its deposit runs out
- **AND** both end dry with zero snow and neither changes the ground height

#### Scenario: Warm flakes and mixed precipitation

- **WHEN** exposed ground receives snow at 0 °C, then above 0 °C with rain also falling
- **THEN** the cold interval retains snow and the warm interval adds liquid from rain, incoming flakes and thaw without replenishing the deposit
- **AND** neither cover nor wetness exceeds 1.0

### Requirement: Rain and living vegetation

Any positive local rain on a physics step or direct Water contact SHALL extinguish and protect the entire living tuft, sedge or palm on that step before heat, ignition or spread. Protection SHALL expire 6 s after the plant's last contact. Sustained rain SHALL reach its full wet appearance within 0.6 s. Registration order and visual batching SHALL have no effect on protection.

#### Scenario: Exposed and covered plants

- **WHEN** sustained rain reaches a burning patch beside sheltered dry grass
- **THEN** the exposed fire goes out and the soaked plants resist ignition while the sheltered grass can still ignite
- **AND** a Water hit on the sheltered grass extinguishes it even if fire touches it on the same step

#### Scenario: A shower ends before the wet sheen peaks

- **WHEN** a 0.2 s shower at 60 Hz reaches 977 exposed plants including a burning last plant, then repeats after drying with the same and reversed registration orders
- **THEN** every exposed living plant is protected from the first wet step in every trial and every existing flame goes out before it can spread or apply heat
- **AND** no sheen continues building after the 12th wet step and all remain protected 5.9 s after the last wet step

#### Scenario: Finish the last item at the deadline

- **WHEN** sustained rain reaches batches of 31, 973, 977 and 978 plants with the final plant burning, first in 60 Hz steps and separately in one step spanning 0.6 s
- **THEN** every exposed living plant has its full wet appearance by 0.6 s and none burns or is omitted
- **AND** the counts remain correct after 45 and 60 ticks at 60 Hz

#### Scenario: A wet tuft divides a dense patch

- **WHEN** three tufts touch in a chain, only the middle tuft receives rain and fire touches the first sheltered tuft on that same step
- **THEN** the first tuft ignites, the middle tuft blocks both immediate patch ignition and later spread and the last sheltered tuft stays dry and unlit
- **AND** the last tuft can ignite on direct fire contact

#### Scenario: Protect the whole palm

- **WHEN** a single wet step reaches the exposed crown of a palm burning at its trunk while another dry palm remains under solid cover
- **THEN** the exposed palm loses all active flames and heat zones on that step while the sheltered palm can still ignite

#### Scenario: Rain ends and one plant is wetted again

- **WHEN** rain stops over two soaked plants and only one receives a Water hit 4 s later
- **THEN** in separate ignition trials both resist fire at 5.9 s, only the untouched plant can ignite at 6.1 s, and the other resists at 9.9 s and can ignite at 10.1 s
- **AND** switching views or reordering visible plants never transfers the wet state to a neighbour

#### Scenario: Dry under continuing rain outside

- **WHEN** a Water attack wets one sheltered tuft during sustained rain outside and no further water touches that tuft
- **THEN** the sheltered tuft resists ignition at 5.9 s and can ignite at 6.1 s while the exposed grass remains protected

### Requirement: Visible plant condition predicts ignition

The follow-camera view SHALL distinguish dry, protected and spent vegetation without an overlay. The protection cue SHALL follow the plant's contact deadline even when residual surface moisture or snow would otherwise obscure its state.

#### Scenario: Predict ignition through residual wetness and snow

- **WHEN** dry and protected tufts and spent stubble stand over wet ground with snow at the tips
- **THEN** dry tufts retain intact blades without a wet root edge, protected tufts show a dark root with a narrow sheen and spent stubble stays short and black
- **AND** only the dry tuft can ignite until the protected tuft loses its root cue at expiry, even if wet ground or melting snow is still visible

### Requirement: Independent fire history

Weather SHALL preserve burnt plant identity, ground scorch age, existing actor heat rules and oil burns. Snow cover, meltwater appearance and surface inspection controls alone SHALL cause no gameplay wetting, rescue or injury.

#### Scenario: Uncover a burned patch

- **WHEN** snow hides a charred tuft as its fire ends and melts more than 8 s later
- **THEN** the ground scorch has faded while the tuft remains charred and cannot reignite during this run

#### Scenario: Distinguish rain from rescue

- **WHEN** rain extinguishes grass near a burning oil-coated companion
- **THEN** the companion's burn follows its existing fuel and direct Water rescue rules even as the surrounding plants become wet
