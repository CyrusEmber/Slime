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
  - scripts/slime_forms/control_transfer.gd
  - scripts/slime_forms/colony_motion.gd
  - scripts/slime_forms/form_station.gd
  - scripts/slime_forms/form_station_menu.gd
  - scripts/slime_forms/face_editor.gd
  - scripts/slime_forms/culture_chamber.gd
  - scripts/slime_forms/chamber_gel.gd
  - scripts/slime_forms/slime_editor_draft.gd
  - scripts/slime_forms/slime_organ_preview.gd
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

[同化与换形](#learning-forms-in-island-survival) · [渲染与预览](#rendering-and-preview) · [防御](#primitive-guard) · [战斗](#island-water-attacks)

`player.gd` 换形或缩放前检查净空，转交速度与载荷后发出 `form_changed`。相机、[背包](inventory.md)和能量显示订阅它。[SlimeFormTable.tres](../../data/SlimeFormTable.tres) 的 ID 必须唯一。`preset_path` 指向控制、镜头、外观和动作预设。加载时独立复制质量和相对密度，生成前校验配置。食物默认取自成长物品，可由关卡覆盖，环境标签仅作说明。

The survival course creates one [space slime](../design/inventory/space-slime.md) outside the colony. It tracks the current body's center and resets on the player's `spawned` signal. The shader uses a camera-facing quad and simulation time for breathing, glances and blinks. Run `./verify.ps1 space_slime island_playground`. Capture with `python tools/capture.py --fixed-fps 60 --script res://tools/probe_space_slime.gd -- <fresh_label>` on the hidden desktop. Set `SLIME_RECORD_FLIGHT=1` to include 30 fps frames of idle and pursuit.

## 同行伙伴临时接管

默认沿用同行者原有移动。建世界前设置 `SLIME_ECS_CROWD=mixed` 可接入分级物理，`full` 用于同场景的全身体对照。通过 `colony.request_control(outing.adult)` 请求接管，准备失败时仍由玩家操控原身体。只有 `player.control_changed` 表示已经换手。传入 `null` 归还。相机和体积条跟随当前身体。伙伴只能移动和卸下自己的货物，不能使用原玩家的背包、制作或形态操作。读档后原玩家恢复控制，同行者仍按居民序号取回货物。

运行 `./verify.ps1 colony_control colony_crowd slime_drivers slime_physics_lod slime_crowd` 检查失败、归还、恢复、落点、载荷和混合体积。移除环境变量并重建世界恢复原路径。详见[接管与对照记录](../../openspec/changes/evolve-slime-ecs-v4/audit.md#e--control-handoff)。

## Learning forms in island survival

- [新档入口](scenes.md#entries-and-presets)和换形机位置分开看。初始为原始形态。原始、水、火在换形或缩放时重建 [XPBD 身体](slime.md)，注册前同步缩放网格与笼体。火复用水的移动预设，冰仅用于测试并复用岩石预设。第一阶段保留三态轮换。
- 原巢换形机读取 [den.tres](../../data/gameplay/den.tres) 的 `form_station.recipes[form_id]`。首次同化检查前置、物品和体积，立即换形。重建只扣 `rebuild` 体积，原始形态免费。物理步复查身体、材料、净空及扣费后体积高于死亡阈值才提交。复活和读档保留学习记录。共鸣由任务解锁，重建共用换形机。离开即关面板，背包核心只读，F3 预览不解锁。
- `water_evolution` 管奇亚胶暂时保水和部分挤压。水形态支持下潜、鞭击、水弹和湿加工，空包也能补水。水击首次无遮挡命中可洗去同伴油膜并在下次伤害前灭火，干燥同伴不挡攻击。两种攻击都能润湿沿途植物。火形态接触干燥[植被](islet-environment.md#vegetation-contact)即点燃，水形态空包也能扑灭。
- 复测 `./verify.ps1 form_station chia_gel water_evolution survival_journal water_combat vegetation_contact`，定义隔离、格数与[负载密度](../design/slime/volume.md#形态总表与负重)用 `./verify.ps1 form_data form_inventory`。
Island survival starts at the den in **Primitive**, a neutral translucent soft body.
Primitive, Water and Fire create a fresh [XPBD player](slime.md) on each form change or resize. Rigid forms keep their rigid controllers. The soft mesh and the cage are scaled together before registration.
The original den starts with a form station. Move close and press E, point to a form
or Leave, then press E again. Walking away closes the panel. The backpack core is
read-only. F3 remains a developer preview and grants no permanent learning.

In Primitive, click **Edit slime** at the station. Left-click to poke or hold to
press. Drag with the right button to tumble the body or the middle button to
orbit the camera, and scroll to zoom. **Reset view** restores the front view.
The chamber drives the player's gel skin from its rest directions using damped
radial springs with shared volume correction. A second spring models suspension
and drag. This response stays local to the chamber and never changes the world
collider. See [the editing design](../design/slime/life-design.md#在哪里编辑身体).

**Adjust eyes** stabilizes the face. Drag either eye to adjust spacing
and height. Reset previews the original face. Apply changes keeps the new eyes
without spending items or volume. Cancel, Escape, a body replacement or leaving
reach discards the draft. The journal stores only the confirmed offset in
`eyes` and defaults to the original placement for older saves. The close camera
frames the live gel skin on the device while the physics body stays in place.
Check with `./verify.ps1 form_station home_berry_care language survival_journal`.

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

[受击表现](../design/visual-effects.md)只读最近确认接触的 XPBD 顶点片。平均半径估算压缩，径向回弹触发二次飞溅，防御不飞溅。扑击按离地蓄力和接触法向实际反向速度计算，擦碰受法向能量限制。负载质量与静止半径缩放皮肤响应。伤害重建时重绑并清速度历史，出生、换形时清空。离体液滴独立运动，视觉效果不反向修改求解、伤害或顿帧。

防御时脸朝攻击者，移动方向不变。以压缩后表面的实际接触为准，反弹棍棒从接触姿态反向。防御取消蓄跳并阻止新跳跃和扑击。蓄力 0.12 秒后，在命中前 0.10 秒至命中后 0.08 秒松开可抵消一次，0.45 秒达到最大反击。过早松开暴露身体，持续按住只结算一次减伤 60%。

反击推开自身和近战敌人，箭矢沿入射路径反向并在第一面墙或首名有效居民处停止，命中扣 1 点。箭矢震动沿返程方向、强度为同蓄力近战的一半，无顿帧。摔落、火和油走各自伤害路径。菜单、分裂预览、重生或换形取消防御，受伤缩放保留。运行 `./verify.ps1 primitive_guard guard_contact pounce camera_shake`。

## Island water attacks

**扑击。** [起跳](slime.md#jump-and-pounce)后 0.55 秒内用身体前缘估计触及范围。无遮挡才命中，每目标一次。法向相对接近速度低于 1 米/秒无伤害。法向动能按每点 3.5 焦耳换算，再乘[体积倍率](../design/slime/movement.md#原始形态的扑击与防御)。伤害与反冲共用有效质量，水平接触取约化质量。生命保留小数，显示两位。扑空保留轨迹，无水效果。

Standing residents and upright caps block Primitive even while walking. Each attack area carries a solid at 90% scale on a separate collision layer. The solid switches off when the target falls and returns on recovery. Pounce damage uses relative closing speed along the contact normal. Both bodies exchange an impulse with restitution 0.65 using the loaded player mass and a 5 kg resident or 4 kg cap. The ground supports the target vertically. Its horizontal velocity decays at 4 m/s² and stops at world obstacles. Residents resume navigation after sliding. Caps return to their anchor after at least one second. A miss retains the original jump trajectory.

**水击。** `water_combat.gd` 采样世界与目标，`water_attack_view.gd` 画特效和瞄准环。鞭根从中心到形变底面四分之一处起算，每次挥击每靶只算一次。瞄准与水弹共用中心上方 6 厘米视线，发射后独立运行至碰撞或超距。菜单和分裂预览阻止新攻击。调 `data/gameplay/combat.tres#water_combat`，运行 `./verify.ps1 water_combat phase_three island_cycle pounce outpost guard_contact`。

On the survival course, water attacks also affect residents inside the gate. Stagger one and use E near the campfire to learn resonance. At the den E consumes one clay and unlocks Resonance at the home station. E beside the sealed pod collects one sunberry in that form. If all clay was used, learning the plans or attempting to craft without clay restores one at the shore. Clay in the storage sac still counts. A pod berry carries delivery credit into pulp and mash, cleared once when brought home. Run `./verify.ps1 phase_three_loop outpost` for the route and boundary checks.
