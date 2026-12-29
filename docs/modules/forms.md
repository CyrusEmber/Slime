---
owner_files:
  - scripts/core/controls.gd
  - scripts/core/player_bindings.gd
  - scripts/slime_forms/first_fire.gd
  - scripts/slime_forms/hearth_mesh.gd
  - scripts/slime_forms/loose_leaves.gd
  - scripts/slime_forms/mini_map.gd
  - scripts/slime_forms/tree_impacts.gd
  - scripts/gen/phase_one.gd
  - scripts/slime_forms/player.gd
  - scripts/slime_forms/form_station.gd
  - scripts/slime_forms/form_station_menu.gd
  - scripts/slime_forms/form_preview.gd
  - scripts/slime_forms/space_slime.gd
  - assets/shaders/space_slime.gdshader
  - assets/shaders/slime_water.gdshaderinc
  - scripts/slime_forms/profile.gd
  - scripts/slime_forms/form_data.gd
  - scripts/slime_forms/form_preset.gd
  - data/slime_forms/water.tres
  - data/slime_forms/stone.tres
  - data/slime_forms/rock.tres
  - scripts/slime_forms/form_table.gd
  - data/SlimeFormTable.tres
  - scripts/slime_forms/water.gd
  - scripts/slime_forms/flames.gd
  - assets/shaders/fire_contact.gdshaderinc
  - assets/shaders/fire_field.gdshaderinc
  - assets/shaders/fire_plume.gdshader
  - assets/shaders/fire_steam.gdshader
  - assets/shaders/fire_bubbles.gdshader
  - assets/shaders/slime_fire.gdshader
  - scripts/slime_forms/water_combat.gd
  - scripts/slime_forms/impact_target.gd
  - scripts/slime_forms/primitive_guard.gd
  - scripts/slime_forms/hit_feedback.gd
  - scripts/slime_forms/impact_burst.gd
  - scripts/slime_forms/water_attack_view.gd
  - scripts/slime_forms/practice_cap.gd
  - scripts/slime_forms/resonance.gd
  - scripts/slime_forms/stone.gd
  - scripts/slime_forms/stone_armor.gd
  - scripts/slime_forms/stone_core.gd
  - scripts/slime_forms/rock_surface.gd
  - data/world/training_course.tres
---

# Forms and courses

The survival course creates one [space slime](../design/inventory/space-slime.md) outside the colony. It tracks the current body's center and resets on the player's `spawned` signal. The shader uses a camera-facing quad and simulation time for breathing, glances and blinks. Run `./verify.ps1 space_slime island_playground`. Capture with `python tools/capture.py --fixed-fps 60 --script res://tools/probe_space_slime.gd -- <fresh_label>` on the hidden desktop. Set `SLIME_RECORD_FLIGHT=1` to include 30 fps frames of idle and pursuit.

`player.gd` checks available space before switching forms or resizing. It transfers velocity and load to the new body, then emits `form_changed`. Camera, [inventory](inventory.md) and energy displays bind to that signal. Form profiles validate physics, control and camera settings before spawning.

Open [SlimeFormTable.tres](../../data/SlimeFormTable.tres) in the Inspector.
Expand Forms to edit each embedded `SlimeFormData`. Keep IDs unique. Set
the body type and point `preset_path` to a JSON preset for controls, camera, appearance
and motion settings. Each load builds a separate dictionary with the row's
base mass and relative density. The growth item supplies the food ID unless
the course overrides it. Environment labels are descriptive only.

## Learning forms in island survival

Island survival starts at the den in **Primitive**, a neutral translucent soft body.
Primitive, Water and Fire create a fresh [XPBD player](slime.md) on each form change or resize. Rigid forms keep their rigid controllers. The soft mesh and the cage are scaled together before registration.
The original den starts with a form station. Move close and press E, point to a form
or Leave, then press E again. Walking away closes the panel. The backpack core is
read-only. F3 remains a developer preview and grants no permanent learning.

Read the live recipes from the Station subresource in [den.tres](../../data/gameplay/den.tres).
Under `form_station`, `recipes[form_id]` supplies the item, volume cost and optional
`requires` prerequisite. Each recipe consumes one item and enters that form immediately.
Rebuilding uses the station's `rebuild` volume cost without another item.
Primitive is free. The final volume must
exceed the death threshold. The physics step rechecks the body, material and placement
before spending. The player keeps learned forms through respawn and journal restore.
The resonance quest still grants its own form. Its rebuild uses the same station.

Hold Ctrl while moving through the gap as Water. Digestion of chia gel separately
provides temporary water retention and partial squeeze in Primitive. Water enables
diving, whip, marble and wet processing. Refill in water even with an empty bag.
Tune costs and station reach in `data/gameplay/den.tres#form_station` and retention in
`water_evolution`. Run `./verify.ps1 form_station chia_gel water_evolution survival_journal`.

In Water, aim the whip or marble
at a home companion with exposed oil or flames. The first unobstructed hit
rinses the film and stops the burn before the next damage tick. A dry companion
lets shots pass through. Check both attacks with `./verify.ps1 water_combat`.

Fire ignites dry [vegetation](islet-environment.md#vegetation-contact) on body contact at any flame setting. Water wets it and puts out fires even with empty storage. Both water attacks also wet plants along their unobstructed paths. Run `./verify.ps1 vegetation_contact`.

Fire shares water's movement preset. Ice still uses the solid rock preset and
is only loaded by tests. Phase 1 keeps its three-form rotation.
Run `./verify.ps1 form_data form_inventory` for definitions, preset isolation,
inventory limits and [loaded density](../design/slime/volume.md#形态总表与负重).

## Rendering and preview

### Fire preview

In island survival open F3, choose Fire and drag the intensity slider.
The player remembers the target through resizing and form changes. Each new
body blends toward it. The shader traces a looping Blender fire volume inside
the gel and preserves the face and cargo masks. The core follows the simulated
mesh axes as the slime rolls and keeps its own slower rotation even at low heat.
The amber shell writes the simulated surface, face, cargo and internal flame to
the scene receiver buffer. Crest refracts it in either direction. The fire
volume bends detail rays inside the skin and approximates amber transmission
with internal scattering. Dry filaments and steam remain air-side effects.

Heat adds short tips, half arcs and full arches in a 3:2:1 ratio. Each gets a fresh position on
the body bounds when it respawns. Loops fade over the centre of the projected
body to keep the expression visible.
A fringe of fine flames follows the visible skin. Valid contact with the island
water drives the regular Crest wake plus five local, alternating wave inputs.
Submerged heat emits world-space bubbles independently of foam and steam.
The shell guides the bubbles outward as they rise. They stop at displaced
water or expire. Local heat bends the scene in a rising volume. Foam and
steam require surface contact. Water contact and fuel do not alter heat.

### Adding an optical form

Ordinary mesh forms participate through colour and depth with no extra
registration. For clear soft gel, add `"lens_strength": 0.8` to the material
in its preset. The valid range is 0.01 through 1. The factory fits an
ellipsoid to the current skin in view space, while the expression and cargo
keep mesh depth. Deep folds remain approximate. For a hovering round lens,
provide a mesh and ShaderMaterial with a positive radius and call
`Optics.register_lens(mesh)`. Missing input reports the resource or node.
The shared camera owns draw order. See [optical ordering](water.md#optical-ordering).

Run `python tools/capture.py --fixed-fps 60 --script res://tools/probe_form_water.gd -- <fresh_label>`
to check silhouette displacement in both directions, partial occlusion of
flames, overlapping and isolated lenses, heat and cargo inside a new material.
Set `SLIME_RECORD_OPTICS=1` to capture two four-second takes at 30 fps.
The fixture holds the physics pose while the orbit, waves and particles run.

Run `./verify.ps1 fire_form form_inventory form_data phase_one_water`.
Use `python tools/capture.py --fixed-fps 60 --script res://tools/probe_fire.gd -- <fresh_label>`
on the hidden desktop for gameplay and 10%, 40%, 70% and 100% close-ups.
Set `SLIME_RECORD_FIRE=1` to capture 48 motion frames at 20 fps.

### Baking the fire texture

To regenerate the texture, run the following from the project root with
Blender 5.3.1 and an unused cache directory under `screenshots/fire_bake`.
The packer reads frames 25–80 and blends the final eight frames into the
pre-roll. Each column stores one 64 × 88 × 32 volume in the grayscale PNG.
Keep the file's import mode set to Keep File for direct byte loading.

```sh
blender --background --factory-startup --threads 8 --python-exit-code 1 --python tools/bake_fire.py -- mantle_a 96 80
python tools/pack_fire.py
```

## Phase 1 course and stone forms

The Phase 1 tests instantiate the course directly. Press F to cycle
through water, armored stone, and solid rock. In water form, hold Ctrl to
squeeze on land or dive below the lake surface. Release Ctrl to let buoyancy
take over. Visit the surface as water and the lakebed as either stone form
in either order. The exit displays any remaining objectives.
The lake ramp meets the front edge of the exit platform at water level.
For this plane, `route.lake.flat_water_drag` sets the soft body's water
resistance and enables the same buoyancy calculation in graphical and headless runs.
The island keeps its Crest sampler.
Form settings live under `data/slime_forms/`. Geometry and
encounters read `data/world/training_course.tres`, and item loads and health values read
`data/gameplay/carry.tres`. Run `python tests/run.py phase_one_water phase_one_stone
phase_one_camera phase_one_mobility phase_one_slot phase_one_lake phase_one_route
phase_one_resources phase_one_stone_core phase_one_stone_visual phase_one_rock` for focused
coverage. The stone form generates armor plates and an inset gel core from
`stone.tres`'s `visual` section. The rigid body's strongest contact drives
gel-only recoil, and a volume rebuild carries forward the animation.
Solid rock uses `data/slime_forms/rock.tres` for the solid model, material and control parameters.
A zero `control.jump_speed_mps` disables takeoff.

## Primitive guard

Primitive [impact feedback](../design/visual-effects.md) tracks the newest confirmed contact on a fixed patch of XPBD surface vertices. Its mean radius relative to the resting radius estimates compression. Radial speed drives a second spray on outward rebound. Guard blocks never spray. Pounce stretch uses actual reverse velocity along the hit normal. Loaded mass and resting radius scale the 0.40 s skin response by 0.76–1.24. Damage resizes rebind the patch with fresh velocity history. Spawn and form changes clear it. Detached drops move independently in world space for up to 0.36 s after release. These visual responses never feed back into the solver, damage, or hit stop.

Pounces retain the charge fraction at takeoff. From tap to full charge, the skin and spray durations scale continuously from 59% to 100% and the first spray grows from 5 to 15 beads. Normal collision energy limits the squeeze and spray size on glancing hits. The hit signal still carries physical damage.

While guarding, Primitive turns its face toward the winding-up attacker without redirecting movement. The lower half braces over 0.20 s. Actual contact drives a brief whole-body compression and recovery. A reflected club reverses from its sampled contact pose. Check the facing, surface height and weapon motion with `./verify.ps1 primitive_guard`.

Hold the middle mouse button in Primitive to lower the body and reduce enemy attack damage by 60%. Guarding cancels jump preparation and blocks new jumps and pounces. After 0.12 s of charge, release up to 0.10 s before or 0.08 s after actual contact to negate one hit. Counter strength reaches its maximum at 0.45 s. Early release outside the window leaves the body exposed. Holding through the window commits reduced damage once. The compressed soft surface still determines club and arrow contact.

A successful release pushes the player away, repels a melee attacker or reverses the arrow along its incoming path. Arrow counters use half the camera kick of a melee counter at equal charge, directed along the return flight without hit stop. A returned arrow stops at the first wall or active resident and deals one point on contact. Falls, fire and oil use their usual damage paths. Menus, split preview, respawn and leaving Primitive cancel the guard. Damage resizing preserves a held guard. Check with `./verify.ps1 primitive_guard guard_contact pounce camera_shake`.

## Island water attacks

Primitive shares the island RMB binding. Tap for a short pounce or hold and release for a longer low jump. During the first 0.55 s, the soft body's forward extent approximates its contact radius. An unobstructed impact on a practice cap or active outpost resident counts once per target. Closing speeds below 1 m/s deal no damage. Above that threshold, damage equals normal collision energy (0.5 × effective mass × closing speed squared) divided by 3.5 joules per HP and multiplied by the [volume-dependent pounce damage factor](../design/slime/movement.md#原始形态的扑击与防御). Damage and recoil share the same effective mass. For horizontal hits this is the product of the two masses divided by their sum. Targets retain fractional HP and display it to two decimal places. Pounces apply no water effects. Check with `./verify.ps1 pounce outpost guard_contact`.

Standing residents and upright caps block Primitive even while walking. Each attack area carries a solid at 90% scale on a separate collision layer. The solid switches off when the target falls and returns on recovery. Pounce damage uses relative closing speed along the contact normal. Both bodies exchange an impulse with restitution 0.65 using the loaded player mass and a 5 kg resident or 4 kg cap. The ground supports the target vertically. Its horizontal velocity decays at 4 m/s² and stops at world obstacles. Residents resume navigation after sliding. Caps return to their anchor after at least one second. A miss retains the original jump trajectory.

On the survival course, water attacks also affect residents inside the gate. Stagger one and use E near the campfire to learn resonance. At the den E consumes one clay and unlocks Resonance at the home station. E beside the sealed pod collects one sunberry in that form. If all clay was used, learning the plans or attempting to craft without clay restores one at the shore. Clay in the storage sac still counts. A pod berry carries delivery credit into pulp and mash, cleared once when brought home. Run `./verify.ps1 phase_three_loop outpost` for the route and boundary checks.

Press F5 and face the spotted practice caps to the left of the gap. While in water form, turn the camera horizontally and click LMB to sweep or RMB to send a water marble. Menus and split previews block new attacks while play continues.

`water_combat.gd` samples the attack path against the world and practice caps. The whip starts a quarter of the way from the center to the deformed underside. It counts each cap once per swing. The aim ring and marbles share a sight line 6 cm above the center. Marbles travel independently until contact or range expiry. `water_attack_view.gd` draws the water effects and projected aim ring. Tune the row and timing under `data/gameplay/combat.tres#water_combat`. Run `./verify.ps1 water_combat phase_three island_cycle`.
