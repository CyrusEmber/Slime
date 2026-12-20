# Island weather design

## Context

Stages 0–6 are implemented. See the [review record](review.md) for final measurements, regression results and outstanding water and image checks. The owner review remains open.

[The shore walk](../../../docs/design/world/weather.md) crosses several systems. Before this change, `Islet.set_weather()` changed lighting, fog and streaks. The [material library](../../../docs/modules/materials.md) read a separate session wetness value. [Survival vegetation](../../../docs/design/world/pcg.md#草木遇到水和火) checked the preset name and wet plants in registration order. Crest supplied its own wind controls. The cape probe worked separately from the playable knight.

## Goals / Non-Goals

A player should read current weather, shelter, past exposure and whether a tuft will burn from one follow-camera view. Repeat the same changes on the same generated island. Preserve both entry points, fixed palette groups, collisions, heat rules and the existing timing thresholds. Defer a calendar, save data, a continuous terrain simulation, puddles, tracks, local heat trails, wind-driven fire spread and snow as a gameplay extinguishing agent.

## Decisions

### 1. Make weather reproducible before tuning effects

Use the existing island API and `data/render.json`. Resolve the base `sunset` look, the `rainy` override and combinations through one validated path for play and captures. Preserve defaults, the immediate GM shortcut and errors for unknown presets. F3 exposes individual inputs, a transition duration, a manual strike, reduced flash, surface inspection, hold and resume. Include the resolved values and the active water wind source in inspection.

| Input | Unit and convention |
|---|---|
| Rain, snowfall, cloud cover, fog strength, gust strength | Independent fractions in [0, 1]. Zero added fog retains the base depth fog |
| Mean wind | Downwind velocity on world XZ in m/s. Display km/h and heading from +X toward +Z. Retain the last heading at zero speed |
| Air temperature, lightning rate, transition duration | °C, events per simulation minute, seconds. Rates and durations are nonnegative |

Advance one island snapshot per running physics step before vegetation contacts. Rendering samples the result. Retarget from the current sample and reach the exact endpoint, including zero precipitation. An instant switch changes the air without advancing time or clearing a receiver. Keep the base sun direction. At scene startup retain the existing warning and sunset fallback for an unknown preset. Reject invalid live edits before changing the current state.

| Mode | Time and contact behavior |
|---|---|
| Play | Advance the weather and gameplay clocks. Process contacts even off camera |
| F3 weather hold | Hold the weather phase, weather-driven deposits, transitions and delayed thunder. Play can continue. Actual rain at the held intensity still counts as contact each gameplay step. Direct Water and fire timers keep their gameplay rules |
| Game pause | Stop both clocks, contacts and delayed events. Resume with the remaining delay |
| Fixed inspection | Advance the recorded start once to the requested instant, then freeze both clocks through camera warmup and all shots. Do not emit contacts, impacts or audio per view |

Preserve `SLIME_WEATHER` and the preset field in `shots.json`. Record the island seed, weather seed and random sequence position, starting conditions, surface and receiver histories, camera and input timeline, timed edits, transition progress, event locations and times, pending thunder and sample time. Keep the water phase independently controllable. Use a settled sample for comparisons and request time zero for onset. Replay from the same starting state and simulation steps, independent of draw rate or shot order. No new scene or game save format is required.

### 2. Assign each history to the place or object that owns it

| Owner | State | Lifetime |
|---|---|---|
| Island weather | Current atmospheric inputs, gust phase, transitions and event queue | One active island writer. Unbind and cancel events on exit |
| Fixed receiver | Exposed wetness and snow histories by surface response and exposure, shoreline minimum, localized ground scorch | Stable world positions. Equivalent static samples can share an accumulator. Changes of camera and LOD leave them intact |
| Moving receiver | Wetness and deposits in local coordinates, identified by the live owner and surface | Follow the owner through shelter. Start clean unless explicitly initialized, unregister on removal and never reuse a previous occupant's history |
| Living plant | Wet deadline, ignition, burn progress and char by placement. One identity for all parts of a palm | Independent of draw slot and material id. Reset on a fresh run |

Keep `WetnessState` as the exposed reference and sole publisher of `world_wetness`. Share the reference history for default exposed ground. Use shared response histories for differing drying rates or retention and a static shelter mask for protected samples. An explicit session wetness write updates the visual reference and eligible responses together on the next draw. Routine weather integration advances each response from its own history. Never multiply a local history by the reference a second time.

A dry box crossing into rain integrates only future exposure. A wet one carried under cover still dries. Use two controlled receivers in tests without adding a carry mechanic. A character leaving shelter after snowfall cannot acquire the snow already on the ground.

- A same-session rendering or library rebuild rebinds the existing state before first draw. With no local differences or override, a session value of 0.7 first draws at 0.7. An explicit `environment.weather.wetness` wins at scene entry. Preserve the existing clamp and error counter.
- A deliberate GM restart starts a fresh run. Clear old contacts, char, deposits, weather events and ground history, then initialize from authored starting values or dry, clear ground before first draw. A replay instead restores its recorded start.
- A wetness or cover inspection edit sets the corresponding visual sample for a controlled sweep, respecting shelter, shoreline and eligibility. Resume evolution from it. It cannot synthesize a rainfall contact, change a plant's protection deadline or rescue an actor.

Generate shelter from actual solid roofs and decks, including roof meshes without colliders. Compare point height with the overhead cover at that world position. Keep the roof top exposed and its underside sheltered. Sample a stable tuft top or palm crown for contact, independent of wind deformation. Reuse the same exposure for deposits, nearby drops, splashes and rings. Mark submerged batches when built, even for land recipes reused on the seabed. Review angled precipitation at the overhang boundary. The outpost generator clears vegetation from the platform, so use boards there and controlled plant fixtures for propagation.

The generated architecture supplies the eave footprint, solid arch roof and slab over the bell chamber. The outpost supplies the deck and apron in both entries. In F6, replacing the layout rebinds shelter for fixed materials, falling particles and water, then refreshes mist placement. Removing every building clears the bindings. Neither action advances the frozen weather clock.

### 3. Share material responses without sharing object state

Extend [the material table](../../../data/materials.json) with optional response metadata. Resolve each value once per material id. Preserve the existing declared-float `uniforms` path. Keep simulation-only values out of that path. Reject duplicate definitions, unknown keys, wrong types, non-finite or out-of-range values and invalid shader bindings with the id and field. Full-table validation also checks unused entries. Follow the [material criteria](../procedural-props-materials/specs/environment-materials/spec.md).

| Response | Unit and range | Effect and fallback |
|---|---|---|
| `wet_darkening` | Fraction [0, 1] | Saturated loss of dry base luminance. Use existing `sand_darkening` or the `albedo_scale_dry` and `albedo_scale_wet` pair when present. Otherwise keep the shader response or zero loss |
| `roughness_wet` | [0, `roughness_dry`] with dry roughness in [0, 1] | Saturated endpoint. Reuse the existing uniform. Fall back to the shader endpoint or dry roughness |
| `drying_rate` | Positive normalized wetness units per second | Dry-weather surface loss. Inherit the island reference rate. The plant protection timer is independent |
| `snow_retention` | Fraction [0, 1] | Capacity on a horizontal face. Default zero until enabled |
| `snow_slope` | Degrees [0, 90] from horizontal | Fade retention to zero at the cutoff. Zero disables accumulation. Default 90° for enabled surfaces. Use upward geometric normals |
| `wind_response` | Fraction [0, 1] | Scale bend or flutter. Default zero on rigid surfaces |
| `wind_stiffness` | Fraction [0, 1] | Higher values reduce deflection and shorten recovery at equal response. Default to the receiver's existing stiffness, otherwise 0.5 |

Apply a shared shader function or equivalent adapter to the library, outpost wood and stone, character metal and cloth, gel and stone forms. Keep one scene-local material per shared id. Supply identity-dependent values per receiver. Preserve texture bindings, tint, emissive lamps, gel optics and face masks. All four vegetation `INSTANCE_CUSTOM` components already carry variation, state, type or first zone, and fire progress. Keep them intact. Sweep wetness under fixed lighting with snow held constant. Apply each darkening curve only once, including the sand shader's correction for the painted wet band.

### 4. Integrate rain, snow and thaw at the receiver

Use bounded [0, 1] wetness and cover. Integrate inputs over elapsed simulation time. At or below 0 °C, retain cold snowfall up to local capacity determined by material, upward slope and exposure. Keep existing deposits when snow stops or the receiver moves into shelter. Above 0 °C, arriving flakes supply water and old cover melts. Rain and snow can coexist at either temperature.

```text
retained = min(eligible cold snowfall, remaining local capacity)
lost     = min(existing cover, potential thaw)
cover'   = clamp(cover + retained - lost, 0, 1)
gain     = local rain + warm flakes + water from lost cover
wet'     = clamp(wet + gain - dry loss, 0, 1)
visible wetness = max(shoreline floor, direct wetting, wet')
```

Apply dry loss only during intervals without liquid input. Stop meltwater when the actual deposit is gone. Split a step at depletion when needed. Use the local value once, including on sheltered or mobile receivers. Draw snow over the wet base. Preserve the tide band and exclude open water, submerged surfaces and face windows from accumulation. Gel retains only a brief surface trace. The terrain and contact shapes stay fixed.

### 5. Resolve fire before drawing a wet sheen

Try this short-shower rule on flammable grass, sedge and palms. Leave crops and structures outside the vegetation contact system. Any positive rain intensity at an exposed plant on a physics step extinguishes and protects it on that step, independent of particle hits and visibility. Direct Water has the same priority. Snow, thaw, cosmetic wetness and a nearby wet surface do not count as contacts. A 0.2 s shower at 60 Hz gives all exposed plants the same 12 wet steps.

1. Resolve local rain and direct Water before ignition, heat, burning progression or spread. Stop an affected fire and refresh only the touched plant's deadline to six seconds after its last contact. Sheltered plants can dry while others remain in rain.
2. Check dryness at the initial target, every dense grass neighbour in `_collect_grass`, and every later spread target. Never traverse a protected tuft to reach a dry one. Preserve the existing one-palm lifetime and burn front.
3. Show the wet cue at once. Use the 0.6 s interval only to reach full rain sheen for the current intensity. Stop building sheen on rain cessation. Optional batched visual work must finish the last eligible item at the deadline. Keep the dark, bright-edged root cue until protection ends even if general wetness dries sooner.
4. A dry root remains readable under snow or beside wet stone. Spent stubble stays dark and short for the run. The ground scorch fades over its own 8 s interval from flame extinction, including time hidden under snow. Actor heat, oil and rescue rules stay separate.

The review found a previous rounding failure at 977 placements, with the last burning plant skipped. The current [contact code](../../../scripts/environment/vegetation_contact.gd) divides elapsed time by duration first and the [test](../../../tests/test_vegetation_contact.gd) covers 31 placements. Keep that check. Exercise 973, 977 and 978 separately from generated counts. Repeated short bursts and reversed registration test a different failure where only the same leading plants receive protection.

### 6. Match precipitation and wind to the playable scene

Use depth-tested nearby drops and flakes with world-space drift, ground and leaf impacts and a distant veil behind foreground geometry. Replace overlapping streaks in the grade. Use the moving water boundary for split views, including air seen from below. Emit bounded rain rings on exposed sea, lake and river water in surface shading. At zero rain stop new impacts and age existing rings out. Keep them independent of player wakes, foam and buoyancy.

Move a seeded gust across world-space placement anchors. Bend tips more than roots, expand visual culling bounds and keep contact volumes fixed. Drive cloud travel, precipitation drift, flame and smoke from the same direction. In [the playable knight](../../../scripts/hero1.gd), bind the [cloth receiver](../../../scripts/hero1_cloth.gd) to the visible cape, feed its world force, retain motion from the wearer and release it with the owner. The [isolated probe](../../../tools/probe_hero1_cloth.gd) exercises the cloth API. Verify the actual F5 knight at the kiln under calm and reversed wind.

### 7. Use one wind with three water responses

Initialize mean wind from the Island profile at 10 km/h and 0°. Convert units once. Keep local gusts out of the FFT. Explicit Water editor wind overrides and reference presets own the water input alone until released. Show the source and restore the current island wind on release. Preserve the chosen spectrum, swell source, camera, query history and active contacts across weather edits.

| Region | Apply wind | Preserve |
|---|---|---|
| Open sea | Pass the mean vector as speed and heading to the next existing Crest spectrum update. Use its existing response time | Long swell, wakes and contact history. No extra smoothing or preset rebuild |
| Central lake | Add directional fine normals in surface shading after the existing lake suppression. Fade to still reflections at calm | Keep incident sea waves, sea normals, current and foam excluded. Retain local displacement from swimmers and boats |
| River reach | Layer directional surface detail over the existing flow, using the region mask | Preserve the inlet, downstream flow, drift and local wakes. Never add wind velocity to the current |

Respect the lake masks in [the field computation](../../../assets/shaders/environment/crest_fields.glsl) and [surface shader](../../../assets/shaders/environment/crest_surface.gdshader). Keep [the calm lake check](../../../tools/check_ocean_regions.gd) at absolute wave height and flow magnitude each below 0.01 in its undisturbed sample. Keep the separate [calm entry](../../../docs/modules/water.md#dx12-island-preview) peak limit of 0.1 mm. Verify [adopted shallow caustics](../../specs/water-surface/spec.md) under the softer rainy key. Preserve [Crest's default material](../adapt-crest-for-slime/specs/water-surface/spec.md) without adding a second rain attenuation factor. Record any remaining miss explicitly.

### 8. Combine mist, flash and thunder

Reuse depth fog for distance. Drift low mist along banks and water. Share atmospheric lighting with reflections and keep airborne fog out of the underwater segment. A seeded or manual event fixes one time and location for the cloud pulse, branched bolt, light on wet surfaces and one thunder sound. Compute delay from listener distance at the flash. Compose the pulse over the changing key and fill each frame, including Crest's temporary underwater lighting. Keep one shadow-casting key and one fullscreen grade. Reduced flash lowers peak brightness with unchanged event timing and sound.

## Risks / Trade-offs

- Static exposure approximates the windward edge of a roof. Compare the same edge from inside and outside, including a non-colliding roof and angled rain.
- Shared static histories cannot represent arbitrary tracks. Exercise simultaneous dry and soaked owners of the same material and inspect after culling, a camera return and slot reuse.
- Transparent precipitation, mist, extended bounds and receiver updates can cost frame time. Compare matched frame times, draws and primitives against the [visual contract](../../../docs/contract.md). Record pre-existing misses separately.

## Delivery

Use the [development order](../../../docs/design/roadmap.md#岛屿天气) and [task list](tasks.md). Establish replay before adding effects. Verify contact behavior before covering it with particles or snow. Keep mixed-weather integration, automated checks and owner acceptance separate.
