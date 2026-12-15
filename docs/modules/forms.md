---
owner_files:
  - scripts/gen/phase_one.gd
  - scripts/slime_forms/player.gd
  - scripts/slime_forms/space_slime.gd
  - assets/shaders/space_slime.gdshader
  - scripts/slime_forms/profile.gd
  - scripts/slime_forms/form_data.gd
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
  - scripts/slime_forms/water_attack_view.gd
  - scripts/slime_forms/practice_cap.gd
  - scripts/slime_forms/resonance.gd
  - scripts/slime_forms/stone.gd
  - scripts/slime_forms/stone_armor.gd
  - scripts/slime_forms/stone_core.gd
  - scripts/slime_forms/rock_surface.gd
  - data/phase_one.json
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

Fire shares water's movement preset. Ice still uses the solid rock preset and
is only loaded by tests. Phase 1 keeps its three-form rotation.
Run `./verify.ps1 form_data form_inventory` for definitions, preset isolation,
inventory limits and [loaded density](../design/slime/volume.md#形态总表与负重).

### Fire preview

In island survival open Tab, choose Fire and drag the intensity slider.
The player remembers the target through resizing and form changes. Each new
body blends toward it. The shader traces a looping Blender fire volume inside
the gel and preserves the face and cargo masks. The core follows the simulated
mesh axes as the slime rolls and keeps its own slower rotation even at low heat.
The amber shell and rising hot air refract the main view's opaque screen
copy with a foreground depth check. Transparent Crest water is absent from
that copy. The shell blends over the rendered water using the displaced
surface height at each pixel and attenuates the submerged core. Heat haze
and filaments fade below the same surface.
Heat adds short tips, half arcs and full arches in a 3:2:1 ratio. Each gets a fresh position on
the body bounds when it respawns. Loops fade over the centre of the projected
body to keep the expression visible.
A fringe of fine flames follows the visible skin. Valid contact with the island
water drives the regular Crest wake plus five local, alternating wave inputs.
Bubbles rise under the displaced surface, Crest foam gathers near the body,
and each bubble becomes steam at the surface after 28% of its lifetime. Heat sets the intensity
of boiling. Water contact and fuel do not alter heat.

Run `./verify.ps1 fire_form form_inventory form_data phase_one_water`.
Use `python tools/capture.py --fixed-fps 60 --script res://tools/probe_fire.gd -- <fresh_label>`
on the hidden desktop for gameplay and 10%, 40%, 70% and 100% close-ups.
Set `SLIME_RECORD_FIRE=1` to capture 48 motion frames at 20 fps.

To regenerate the texture, run the following from the project root with
Blender 5.3.1 and an unused cache directory under `screenshots/fire_bake`.
The packer reads frames 25–80 and blends the final eight frames into the
pre-roll. Each column stores one 64 × 88 × 32 volume in the grayscale PNG.
Keep the file's import mode set to Keep File for direct byte loading.

```sh
blender --background --factory-startup --threads 8 --python-exit-code 1 --python tools/bake_fire.py -- mantle_a 96 80
python tools/pack_fire.py
```

The Phase 1 tests instantiate the course directly. Press F to cycle
through water, armored stone, and solid rock. In water form, hold Ctrl to
squeeze on land or dive below the lake surface. Release Ctrl to let buoyancy
take over. Visit the surface as water and the lakebed as either stone form
in either order. The exit displays any remaining objectives.
Form settings live under `data/slime_forms/`. Geometry and
encounters read `data/phase_one.json`, and item loads and health values read
`data/slime_resources.json`. Run `python tests/run.py phase_one_water phase_one_stone
phase_one_camera phase_one_mobility phase_one_slot phase_one_lake phase_one_route
phase_one_resources phase_one_stone_core phase_one_stone_visual phase_one_rock` for focused
coverage. The stone form generates armor plates and an inset gel core from
`stone.json`'s `visual` section. The rigid body's strongest contact drives
gel-only recoil, and a volume rebuild carries forward the animation.
Solid rock instantiates `data/slime_forms/rock.json#visual.solid.model` and reads
`data/slime_forms/rock.json#visual.solid.material` for rock tint and roughness.
A zero `data/slime_forms/rock.json#control.jump_speed_mps` disables takeoff.

## Island water attacks

On the survival course, water attacks also affect residents inside the gate. Stagger one and use J near the campfire to learn resonance. At the den J consumes one clay and unlocks Resonance in the Tab GM panel. J beside the sealed pod collects one sunberry in that form. If all clay was used, learning the plans or attempting to craft without clay restores one at the shore. Clay in the storage sac still counts. A pod berry carries delivery credit into pulp and mash, cleared once when brought home. Run `./verify.ps1 phase_three_loop outpost` for the route and boundary checks.

Press F5 and face the spotted practice caps to the left of the gap. While in water form, turn the camera horizontally and click LMB to sweep or RMB to send a water marble. Only this course disables the water body's poke input. The inventory pauses play and a split preview blocks new attacks.

`water_combat.gd` samples the attack path against the world and practice caps. The whip counts each cap once per swing. Marbles travel independently until contact or range expiry. `water_attack_view.gd` draws the water effects and projected aim ring. Tune the row and timing under `data/phase_three.json#water_combat`. Run `./verify.ps1 water_combat phase_three island_cycle poke`.
