---
owner_files:
  - scripts/audio/game_audio.gd
  - scripts/audio/virtual_voices.gd
  - scripts/audio/course_audio.gd
  - scripts/audio/shore_audio.gd
  - scripts/audio/impact_audio.gd
  - scripts/audio/primitive_jump_audio.gd
  - scripts/audio/impact_resonance.gd
  - scripts/audio/adaptive_music.gd
  - scripts/audio/sound_mix.gd
  - scripts/audio/audio_editor.gd
  - scripts/audio/bus_mixer.gd
  - scripts/audio/mix_dynamics.gd
  - scripts/audio/mixer_panel.gd
  - data/GameAudio.tres
  - scripts/slime/slime_controller.gd
  - scripts/core/physics_layers.gd
  - scripts/slime/slime_motion.gd
  - scripts/slime/slime_volume_motion.gd
  - scripts/debug/volume_motion_editor.gd
  - scripts/slime/xpbd_controller.gd
  - scripts/slime/slime_force_debug.gd
  - scripts/render/occlusion_debug.gd
  - scripts/slime_forms/gel_skin.gd
  - data/player_tets.json
  - data/presets/player_cage.json
  - scripts/slime/slime_anchor_crawl.gd
  - scripts/slime/slime_appearance.gd
  - scripts/slime/slime_cargo.gd
  - scripts/slime/slime_cargo_motion.gd
  - data/SlimeCamera.tres
  - scripts/camera/slime_camera.gd
  - scripts/camera/camera_action.gd
  - scripts/camera/camera_vista.gd
  - scripts/camera/camera_follow.gd
  - scripts/camera/camera_obstruction.gd
  - scripts/camera/camera_shake.gd
  - assets/shaders/slime_jelly.gdshader
  - assets/shaders/slime_jelly.gdshaderinc
  - assets/shaders/slime_jelly_body.gdshader
  - assets/shaders/slime_jelly_water.gdshader
---

# Slime (physics, impulse, jump, camera)

## 1. One-line role

Soft-body character: movement impulse, jump, landing absorption, follow camera.

## 2. Entry and interface

- `scripts/xpbd_controller.gd` drives the native `SlimeCage3D` in playable soft forms. Use the [player build](../../engine/README.md#play-the-game). The physics loop in `scripts/slime_controller.gd` shares surface sampling, support checks, momentum, buoyancy and cargo. Only the XPBD controller handles soft-body jumps.
- `scripts/camera_follow.gd` follows `body_center()` and applies the final pose. It passes a shared [SlimeCamera.tres](../../data/SlimeCamera.tres) resource to each layer. Per-camera runtime state stays in the layer instances. Form profiles own distance, pitch, FOV and baseline follow and transition rates. Global multipliers default to 100%.
- `scripts/camera_action.gd` converts charge into a distance adjustment. `scripts/camera_shake.gd` offsets the lens on impact. `scripts/camera_vista.gd` handles the opening composition, beat timing, arc sweep and return. The mainland opening owns the once-per-run trigger and the music player supplies the clock.
- Edit [the sound bank](../../data/GameAudio.tres) in the Inspector. The soft-body preset also has default sounds for isolated fixtures. Playable forms select jump and impact sounds from the bank. See the [audio guide and recordings](../../assets/audio/README.md).
- F5 attaches one [adaptive score](../../scripts/audio/adaptive_music.gd) to CourseAudio. It follows movement, coast, canopy, weather and the resources' injury and death signals across body replacements. See [playtest controls](../design/music/adaptive.md#f5-海岛试玩) and run `./verify.ps1 adaptive_music world_audio`.
- `CourseAudio` survives changes of body. Soft movement uses XPBD friction work per kg per second, radial strain rate and changes in the fraction of particles touching a fixed support. The audio mixer caps friction work at the summed friction force magnitudes times the mean tangential distance travelled by the bottom layer of surface points over a tick. This excludes substep corrections cancelled by static friction. Run `./verify.ps1 shore_rest xpbd_player` for dry banks, sleep, sliding and compression. A sleeping step, loss of support or immersion fades friction. Body replacement clears contact history. Rigid rolling uses grounded speed. Swimming uses horizontal travel and submerged belly speed relative to the current. The underwater loop also follows vertical travel. The crossfade allows for a dip of 20% of the radius during a stroke. Each campfire owns its spatial loop. Combat, foraging and construction play spatial sounds on successful actions. Rain, wind and snow follow the island weather and shelter.
- `transformed` marks a successful form switch. `form_changed` also runs on growth, damage and spawn. Jump charge follows the controller’s supported charge fraction. Rigid contacts go through the course’s wall break check first. Soft bumps require deceleration and a nearby wall. Each burning actor has one loop and burning vegetation shares one nearest loop. Injury follows a successful damage resize. Fatal damage and leaving the world play a centered death and revival pair.
- F3 → Audio opens the live editor. `sound_mix.gd` binds preview and game voices by cue, preserving the speed and impact modulation when a trim changes. The F5 game loads local file paths and trims from `user://slime_audio.json`. Headless checks use the project defaults. Run `./verify.ps1 audio world_audio event_audio action_audio body_audio weather_atmosphere`.
- F3 → Audio → Bus mixer controls the [native bus layout](../../default_bus_layout.tres). `bus_mixer.gd` owns monitoring and three presets in `user://slime_mixer.cfg`. `CourseAudio` feeds movement, submersion, menus and impacts to `mix_dynamics.gd`. Its offsets clear on respawn and exit. See [mix settings](../design/sound-effects.md#f3-混音台) and run `./verify.ps1 audio_mixer adaptive_music action_audio`.
- The follow orbit allows 80° above and below horizontal. When looking up against the seabed the camera projects its desired position onto the floor with clearance, then checks the new sightline for obstacles.
- In the centred exploration view the body rests near 60% of screen height. The follow spring filters up to 0.14 m of body motion relative to the floor. Collision still starts at the live body centre. At low angles three samples toward the eye measure rising ground across a crest. The camera lifts along its orbit before the slope forces it inward, preserving the requested heading and pitch for recovery. Opening, interior and crawl framing keep their own constraints. Run `./verify.ps1 phase_one_camera` for a downhill walk under a roof, return to level ground and vertical bob.
- Primitive's right-button pounce leaves the first 15% of supported charge unchanged, then eases the requested orbit inward before collision checks. Open [SlimeCamera.tres](../../data/SlimeCamera.tres) in the Godot Inspector and expand **动作镜头** to tune charge zoom (0–25%, default 15%), full pullback time (120–450 ms, default 250) and pounce impact shake (0–150%, default 100%). Save the resource and restart the game. Impact scale applies only to the existing directional hit response and respects its offset cap. A miss only releases the zoom. FOV, steering, Space jumps and water attacks are unchanged. Run `./verify.ps1 phase_one_camera camera_shake pounce` for the curve, hit response and tuning.
- `scripts/camera_obstruction.gd` resolves the requested eye position and focus correction. The follow camera owns the orbit, spring, composition and final transform. A centre ray and a swept 0.18 m sphere check the actual sightline. Under a low ceiling, try a lower pitch at the same radius. The wider raised sweep anticipates turns and tight corners. It cannot independently shorten an unobstructed straight approach. After an obstruction, wait for 0.10 s of opening, then accelerate and brake under the 12 m/s return cap. Manual steering keeps its own response. A teleport beyond the orbit radius resets the spring. Check the lip, ceiling and brief gaps with `./verify.ps1 phase_one_camera`, and the box-to-tunnel approach with `./verify.ps1 tunnel_camera`.
- Follow rays and sweeps query only 3D layer 13 (`CameraBlocker`). Generators set `PhysicsLayers.SOLID_WORLD` on camera obstacles and `PhysicsLayers.WORLD` on pass-through bodies. [PhysicsLayers](../../scripts/physics_layers.gd) contains only constants. The starting causeway batches rails, posts and lamps separately from the deck, piers and guard stations. Only the followed body needs a RID exclusion. See [layer assignments and runtime changes](../design/slime/physics.md#相机碰撞层).
- During outdoor mouse turns with a centred camera, sample the higher sweep up to 12 physics ticks ahead along the orbit. Shorten the arm before a post so retraction leaves the requested heading free. The current sightline always limits the radius. Shoulder views, close quarters, crawling and interior framing retain their own motion constraints. Run `./verify.ps1 bridge_camera` for full turns on the starting drawbridge and causeway with input every tick and every other tick.
- At short range the aim eases toward the actual body centre. At a wall, try a higher view, then a level or lateral view under a low ceiling. Sweep the previous sightline before turning around a jamb. If the arc is blocked, retract or slide one step along a clear direction. An immediate correction remains possible when there is no safe step. Movement uses the requested orbit heading throughout. Run `./verify.ps1 phase_one_camera camera camera_shake mill_croft` and the courtyard fixture with `-- --routes` and `-- --unloaded`.
- Close turns use a combined yaw and pitch budget of 3.5 rad/s. Limit the orbit direction separately from radial retraction and check the intermediate sightline again. At a post, try holding position or taking a quarter step before sliding the full distance. Smooth the aim only while the projected centre has 0.46 m of room on each side. Framing and collision avoidance take priority over the turn budget. The two inner north visits check both angular and linear steps at 60 Hz.
- `scripts/gen/islet.gd::create_player_slime()` — creates the blue slime for the shore fixture and physics probes. Gameplay uses `scripts/slime_forms/water.gd` with the pressure in `data/slime_forms/water.tres`.

### Force display

The F3 diagnostics row toggles native viewport occlusion and [occluder wireframes](../../scripts/render/occlusion_debug.gd) independently. Cyan marks terrain and orange marks structures. Wireframes remain visible with F3 closed. Hide them before profiling. Run `./verify.ps1 water_menu world_occlusion`.

In play, toggle **F3 → Forces**, then close F3 to keep the overlay while moving. The display reads the active XPBD body's published sample without changing the drive. It clears the five-second history when the body changes or the display is disabled. Run `./verify.ps1 slime_forces water_menu` for the contact measurements and menu toggle.

For static ground contacts with normal Y above 0.55, the solver sums tangential impulses and normal constraint impulses over all substeps and divides by the tick duration. The support estimate excludes restitution. Grip is the sum of the local Coulomb limits. Utilization sums the magnitudes of local friction impulses before dividing by the summed limit, so opposing forces can consume grip even when their net force is small. The dashed arrow represents capacity. Arrows use a shared scale within each frame and are projected onto the camera plane.

The downhill component projects the applied gravity force onto the support plane, falling back to the ground ray between contacts. The plot shows signed uphill friction (green), available grip (purple) and downhill gravity magnitude (orange). On flat ground the signed reference is world −Z. Moving objects, walls, buoyancy and other forces are outside this display.

## 3. Invariants

### Ground movement and slopes

- The `SoftBody3D` node position stays at `(0,0,0)` for the entire simulation. Follow `body_center()` (vertex average), never the node transform.
- On open ground the playable XPBD body drives only its lower half through a cycle of fore-aft shear and compression. The upper half follows through elastic coupling. WASD steers the stroke. Holding Shift (the `roll` action) increases its amplitude. Floor friction supplies propulsion and braking. On inclined static supports during uphill strides, the combined friction coefficient scales with the commanded belly stroke. Increasing shear moves the belly target backward (1.50×), decreasing shear recovers forward (1.00×), and unchanged shear keeps 1.25×. The impulse remains capped at the amount needed to stop slip. Level ground, release and downhill strides keep the material coefficient. In survival, [volume-dependent movement](../design/slime/physics.md) scales stride buildup, reach, cadence and braking. A bounded horizontal impulse assists short or soft strokes on supported level ground. Run `./verify.ps1 volume_motion` to compare takeoff, cruise, braking and contact. Small hops emerge from contact.
- During continuous open-ground strides the belly follows the input vector with a 0.06 s time constant divided by the ground turn multiplier. Its length scales shear so a reversal unloads along the same line and a tight turn shortens the stroke. Face yaw turns independently. Friction changes the direction of travel. Run `./verify.ps1 phase_one_water` to check lateral drift and shear during a running reversal.
- When braking or turning, horizontal velocity loss excites a damped spring (12 rad/s, damping ratio 0.32). The resulting shear loads the upper shell and fades above the contact patch. Its forces balance in translation and torque. Straight strides retain passive upper motion. Jumps, bracing, water, stairs and confined movement reset the spring.
- On turns the fraction of incoming speed across the requested heading increases upper-shell shear by up to 72% and lowers the damping ratio to 0.19. The effect fades over at most two thirds of a second, keeping the first recoil visible. Straight reversals and stops add no lateral load. Pressure stays at the form setting. `phase_one_water` checks outward lean and recoil on a right-angle turn, volume retention and a running reversal followed by a charged jump.
- On level ground, the idle rest target follows 80% of measured vertical compression up to 11%, with a 0.28 s time constant. Supported walking uses an 8% target to avoid feeding the active belly stroke back into the body. Primitive and Fire ease this spread during turns. Both horizontal axes widen to preserve target volume. Ground compression fades by a 10° incline. Charging holds the current stance. Running and ordinary jump takeoff release it, and automatic steps deduct the stored extension from their stroke. Check idle width, walking height and low ledges with `./verify.ps1 phase_one_water`.
- Ordinary strides can trigger the belly push at a static ledge up to 0.10 m high with a level top. The automatic step adjusts belly extension to the vertical stride velocity and adds forward traction up to 2.4 m/s during the first 0.10 s while grounded. Body size, approach and deformation determine which gaps can be crossed. Use a directional jump for higher ledges.
- When walking uphill, shorten belly shear with the square of the uphill component of the input, down to half the stroke at 30°. Level travel and descents keep their usual stroke. During uphill propulsion and the slope rest pose, the [native solver](../../engine/README.md) removes the tangential displacement corresponding to slip stopped by friction. Rebuild with `./engine/build.ps1` after updating the solver.
- When running uphill on a generated `grip_ramps` surface, reduce belly compression by the uphill component of the input direction. Carry the last ramp normal through each stride hop so the belly regains contact sooner. Releasing run or landing on another surface clears the adjustment. Run `./verify.ps1 kingdom_depths` for the loaded market ascent.
- Playable kingdom stairs use a continuous collision slope with a horizontal landing. Supported strides retain the walking rhythm at half the usual belly shear and compression. Traction targets up to 1.5 m/s along the surface. Releasing movement brakes downhill drift and damps the remaining outward bounce. The visible treads do not provide individual horizontal supports. Run `./verify.ps1 kingdom_stairs` for belly motion and stops on all three flights.
- On open ground the belly frame follows the support normal with a 0.05 s time constant and holds through short stride hops. The ground-facing hemisphere compresses along this normal, expands in the tangent plane and shears along the projected heading. Grip still uses the raw hit. Stairs, jumps, confined motion and water retain the upright frame. On ordinary slopes the solver only applies local contact friction. The rest pose has no additional downhill brake. Run `tools/probe_slime_slopes.gd` headlessly at 60 Hz to measure signed distance over 300 ticks, peak rollback and drift over 120 ticks after release. Test with `./verify.ps1 slime_forces kingdom_stairs abbey kingdom_depths phase_one_water`.
- On release, a stationary slope pose blends in over 0.40 s and unfolds over 0.45 s on movement. Target normal height interpolates through 100%, 97%, 90%, 80% and 75% at 0°, 10°, 20°, 30° and 40°, capped there. Tangential expansion preserves target volume. Static support forces can orient the pose when steep contacts miss the ground rays. This fallback does not grant jump support. Check settled geometry, force balance and movement recovery with `./verify.ps1 slime_forces`.

### Jump and pounce

- Space loads the XPBD belly against the floor. At standard volume the full charge target retains 65% of standing height with more compression below the face. Release extends the cage to 112% in 0.10 s and relaxes it over 0.15 s. A tap starts from the unloaded shape. Holding a direction sweeps the belly backward during extension. A press during a hop waits up to 0.8 s for support and a settled stroke. Floating clears pending jumps so Space cannot interrupt swimming. A brief contact gap during charging pauses the load for up to 0.10 s.
- In survival, [volume tuning](../design/slime/movement.md#生存模式的体积跳跃) adjusts charge time, first landing restitution, range and steering. After the contact stroke, a single impulse corrects the remaining rise and charged run-up travel using the unloaded mass. Steering only affects horizontal velocity. F3 opens the live editor. Run `./verify.ps1 volume_jump volume_motion water_menu pounce`.
- A tap targets 118% of resting height to push off without a preload. F3 adjusts charge time, the compression curve and support checks. Contact and deformation determine takeoff speed.
- Primitive's RMB pounce reuses the supported jump stroke at 55% preload with a base horizontal kick of 4.1 to 7.8 m/s scaled by the square root of the range multiplier. Full charge removes the additional horizontal belly sweep to prevent inverted cells at takeoff. Extension scales from half the jump stroke on a tap to 1.325 times the stroke at full preload so the belly clears the floor during recoil. During a walking or running stride, RMB buffers for up to 0.8 s while the belly settles and regains support. While charging on open, dry ground, WASD drives a short belly stroke at walking cadence. A bounded horizontal impulse compensates for friction toward 50% of the same volume’s measured walking speed. Edit [SlimeMotion](../../data/SlimeMotion.tres) in the Inspector. F3 edits session copies of its three volume profiles. A tap and a charged pounce both hold the existing ground compression through the stroke so the standing shape does not add a second vertical extension. Release adds a single horizontal ground impulse scaled by unloaded mass. WASD at release overrides camera forward. No midair thrust. Space retains the normal stroke. See [island attacks](forms.md#island-water-attacks) and run `./verify.ps1 pounce phase_one_water`.

### Swimming and diving

- While afloat, WASD drives the submerged belly at 0.98 Hz. A backward sweep takes 11.5% of the cycle, followed by a slow forward reach. Each submerged point catches water according to its velocity relative to the current. The downward reaction and buoyancy produce the bob. Releasing input stops thrust immediately and lets the stroke relax while the body coasts. The [swimming replay](../../tools/probe_slime_swim.gd) checks the controller in the island lake.
- Wading with ground contact, squeezing and confined passages retain velocity-target impulses. The shore fixture also uses impulses scaled by unloaded mass, so cargo changes acceleration. Diving adds a downward force.
- On the forward reach, the belly shortens as the contact patch grows. The strongest push waits for solver support after a hop. Run `./verify.ps1 phase_one_water` to check floor seams, charged launch, walking, Shift transitions on a 3° incline, upper-body lean, reversal and the zero-friction control.
- The graphical island uses Crest's FloatingObject simple model for lift and drag. The controller distributes the resulting force evenly over the soft body and handles player dive input separately.
- In the dive area, hold Ctrl once the water form touches the waterline. During a dive the controller caps lift at gravity before applying drag and the configured downward input. Release Ctrl to restore normal lift. Check bottom contact, the upward view and resurfacing with `python tools/capture.py --fixed-fps 60 --script res://tools/measure_island_water.gd -- dive_check --dive`.
- Island support and wake queries use [separate widths](water.md#island-contact-waves).

### Air control and landing

- No free acceleration in mid-air; gravity and solver own vertical motion.
- Landing absorption is a controller impulse, not solver damping; squash depth on ordinary landings is unaffected.

### Body geometry, pressure and contact

- `get_point_transform(i)` returns **world** space. `body_center()` averages it and falls back to `global_position` only when the mesh has no points.
- The playable [GPU skin](../../scripts/slime_forms/gel_skin.gd) binds the 729 render vertices of `assets/models/slime_soft.obj` to 642 boundary particles. UV copies share their position and one-ring normal. The independent 1,280-triangle skin reads the completed step in world space. Inventory and support queries use the physical boundary. The shore and test-room presets keep the original ball.
- Playable soft forms have 642 boundary particles, 283 interior particles and 3,478 tetrahedra. The [batch builder](../../engine/native/controls.inc) fills 870 four-lane batches once per cage and preserves both sweep orders at every shared particle. [FEM XPBD](../../engine/native/fem.inc) uses a volume-preserving active rest shape, followed by damped shape recovery and contact. The 1,920 welded hinges remain available for fold diagnostics. `./verify.ps1 slot_crease` measures local dents during sustained forward input at the slot without Ctrl, even when every triangle still faces outward.
- The island uses `slime_jelly_body` for primitive and water forms with reflections off. With SlimeSSR on it selects `slime_jelly_water`. Warm the selected shader after slot choice. Switch shaders on the live material to preserve skin and cargo bindings. Keep both surfaces in the transparent pass and avoid writing the opaque SSS output. Verify with `tools/check_slime_ssr.gd` and `tools/check_world_load.gd`.
- Water starts at pressure 7.5. Ctrl lowers its profile. Opposing walls detected across the approach, middle and tail cause lateral contraction instead. The pressure cap in a narrow gap or under a low ceiling is 3.25. A body inside the passage retains the contraction until clear. Check `./verify.ps1 xpbd_player slot_crease water_folds phase_one_slot tunnel_camera phase_three_loop` after tuning. Repeat the tunnel run in Forward+ because the exact fold counts can differ from headless.
- Under a low static roof, Ctrl keeps crawl speed while the added compression fades. Steering into a static side wall slows the approach and spreads the contact side along the wall. Releasing input lets the shell round out. Run `./verify.ps1 tunnel_side` to check contact span, lateral travel, reversal and volume retention.
- Jolt uses a project-wide soft body point radius of 0.029 m. On Godot 4.7.2 the water form reattaches to its space once before its first step to apply that radius. Recheck this workaround on engine upgrades with `phase_one_water` (3 cm floor seam and jump) and `phase_one_slot` (intentional squeeze).
- The shore fixture spawns the blue slime from `data/presets/tunable_slime.json`. Its opaque water-facing shader shares the face, bubbles and gel highlights with the lakeshore shader. The water pass reads the blue slime from the opaque scene buffer and applies its own tint and refraction below the waterline.
- A single Crest sphere follows the body centre. The graphical island has no custom crossing threshold, splash, droplet or entrained-air system.

## 4. Tunables (project physics settings + scene parameters)

| Parameter | Current value | Role |
|---|---|---|
| `simulation_precision` | 5 | Solver iterations; main stability/cost knob |
| `total_mass` | 1.0 kg | Scales all impulse calculations |
| `linear_stiffness` | 0.5 | Shape recovery |
| `pressure_coefficient` | 4.0 | Volume retention (1.0 → pancake at rest height 0.363 m) |
| `damping_coefficient` | 0.05 | Jitter suppression |
| `accel` | 30 m/s² | Per-frame velocity cap = `accel × delta` |
| `target_speed` | 2.2 m/s | Cruise speed |
| `landing_restitution` | 0.15 | 0 = dead stop, 1 = solver unchanged |
| Island ground reach | 0.65 m | Shorter → false airborne on deform |
| `ground_friction` | 0.3 | Lower → skating; higher → box stuck |

Water interaction (`data/environment/environment.tres` → `water`):

| Key | Current value | Role |
|---|---|---|
| `level` | 0.0 | Surface height; the slime floats at it |
| `density` | 0.62 | Default slime density relative to water. Each slime can set its own `relative_density`. A value of zero on the node uses the default. |
| `buoyancy_gain` | 1.0 | Legacy multiplier on the Archimedes force |
| `drag` | 1.8 | Linear drag, applied per unit of submerged volume |
| `pressure` | 4.0 | Forced onto `pressure_coefficient` in `_ready()`; must stay at the scene value or push damping regresses |

Both water models require the sampled shell to touch water before applying forces. Crest refreshes its surface sample before this check. Zero force skips the point calls because they reset the sleep timer. The graphical island uses the default FloatingObject offset and the height sampled before dynamic waves to measure depth in metres. This model has no deformable volume or cargo buoyancy correction. The density checks below apply to headless physics fixtures.

The headless cargo fixture uses one equivalent displaced volume for the loaded body. The ball's mass and volume each contribute once while it is carried. After release, the ball's own rigid-body water forces resume. Elastic cargo raises the first-impact rebound allowance.

After the entry animation, the carried ball has its own world-space velocity. Gravity and gel drag move it until it contacts the current soft-body triangles. The contact response uses the wall's local velocity, so a moving or deforming patch can push the ball and make it bounce. An impact also pushes the surrounding soft-body points outward. The strongest impact each tick drives that response, scaled by cargo mass and capped per point. When a squeeze leaves insufficient room, the shader draws a smaller ball until there is room again.

Measured: `submerged_fraction=0.6059`, centre y `−0.109`, residual speed `0.026 m/s` after 5 s. Identical float height at 60 Hz and 120 Hz.

The shore fixture uses the 2,562-vertex sphere from `assets/models/make_slime.py`. Volume 0.52247 m³ and surface area 3.13782 m² both come from `surface_get_arrays(0)`.

## 5. How to verify

See [Forms and courses](forms.md) for switching, diving and stone behavior. See [Inventory](inventory.md) for the backpack, energy and kiln.

The performance display shows the player body's world XYZ position in metres, the camera's horizontal heading, in-game time and current weather. While visible, the display samples renderer texture and buffer memory once per frame. VRAM is their sum in MiB and Peak is the highest sampled sum for this HUD instance. Zero faces −Z and 90° faces +X. In play, floating text above characters and objects starts hidden. Toggle **F3 → Debug** to show it while playing. Lettering attached to road signs and the screen HUD remain independent.

In `play_test`, F3 opens the right-hand GM panel in any form without pausing movement or jumps. Choose an unlocked form directly. VSync toggles vertical synchronization immediately for the current session. Pressure and damping preview live, and Reset restores the profile pressure. Save Settings persists the body values. Changing precision, stiffness or base mass also rebuilds the water body. Jump has its own save button. The base mass excludes volume and cargo. Water overrides persist in the `water_slime` section of `user://slime_physics.cfg` across form changes and restarts. Tick rate remains project-wide. The Windows player requires Jolt Physics. Its platform setting takes priority over older engine selections. Run `./verify.ps1 water_menu` to check the menu with a temporary save file.

The shore fixture exercises the cargo prototype. E swallows the nearest reachable ball. Turn or land to see it shift inside the gel and press against the shell. Compare the stone and wood balls. Q releases the ball in the horizontal look direction with a slight upward lift. 8 repeats the same dry drop with the current cargo. `python tests/run.py slime_cargo` checks the shore fixture, two-way impacts inside the deforming shell, inertia, underwater release and repeatable drops.

The lakeshore, shore cargo and crawl fixtures use a plain soft body without a jump action. On the obstacle course, movement uses dual-anchor crawling by default, Ctrl squeezes the body, and Shift switches to rolling while held. Jump checks spawn the playable XPBD water form on the same floor. See [Forms](forms.md) for the playable island.

```
python tests/run.py bounce movement landing push camera buoyancy
```

The landing test uses the island slime on the test-room floor. Key measured values include displacement > 0.3 m, cruise 1.5–4.0 m/s, tap jump rise > 0.15 m, bounce drift < 0.15 m over 12 launches, and submerged fraction 0.62 ± 10%.

Frame-rate check: `SLIME_DOUBLE_TICKS=1` doubles `physics_ticks_per_second` inside `tests/test_buoyancy.gd`.

## 6. Known traps

- Input device must be `−1` (any device). A concrete device number passes headless tests but breaks real keyboards.
- Camera `physics_process` not `process` — visual jitter results from updating in render frame.
- `body_center()` reads vertex positions; the slime must be in the scene tree before calling it.
- `simulation_precision` × vertex count drives frame cost superlinearly; dropping subdivision is the cheapest perf lever.
- Per-point hydrostatic buoyancy (`-ρ g A_i h_i n_i`) stretches this soft body to 1.86× its rest height. The stretch feeds back into the displaced-volume integral, so the body never floats: it descends at 0.54 m/s with `V_sub/V = 1.85`. Use `apply_central_impulse` for movement and handoff velocity. For sustained buoyancy use an equivalent-sphere integral spread evenly over every point, which translates without deforming.
- `pressure_coefficient` below 4.0 lets the body flatten; 12.0 stiffens it enough that push damping fails its test.
