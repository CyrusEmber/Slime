---
owner_files:
  - scripts/slime_forms/resources.gd
  - scripts/slime_forms/cargo_input.gd
  - scripts/activity/spatial_index.gd
  - scripts/activity/dense_cell.gd
  - scripts/activity/production.gd
  - scripts/activity/remote.gd
  - scripts/activity/deadlines.gd
  - scripts/activity/environment.gd
  - scripts/slime_forms/crop_plot.gd
  - tests/test_activity_services.gd
  - tests/test_background_simulation.gd
  - scripts/slime_forms/pickup_card.gd
  - scripts/slime_forms/pickup_light.gd
  - scripts/slime_forms/pickup_prompt.gd
  - scripts/slime_forms/world_guide.gd
  - scripts/slime_forms/oil_reaction.gd
  - scripts/slime_forms/oil_settings.gd
  - scripts/slime_forms/oil_view.gd
  - scripts/slime_forms/campfire.gd
  - scripts/slime_forms/build_menu.gd
  - scripts/slime_forms/storage_menu.gd
  - scripts/slime_forms/build_sites.gd
  - scripts/slime_forms/family_heat.gd
  - scripts/slime_forms/heat_field.gd
  - scripts/slime_forms/cargo_physics.gd
  - scripts/slime_forms/cargo_view.gd
  - scripts/slime_forms/fall_damage.gd
  - scripts/slime_forms/inventory_hud.gd
  - scripts/slime_forms/inventory_slot.gd
  - scripts/slime_forms/item_data.gd
  - scripts/slime_forms/item_table.gd
  - scripts/slime_forms/colony.gd
  - scripts/slime_forms/colony_view.gd
  - scripts/slime_forms/companion.gd
  - scripts/slime_forms/foraging.gd
  - scripts/slime_forms/forage_view.gd
  - scripts/slime_forms/survival_catalog.gd
  - scripts/slime_forms/survival_crops.gd
  - scripts/slime_forms/survival_journal.gd
  - scripts/slime_forms/survival_snapshot.gd
  - scripts/slime_forms/survival_slot.gd
  - scripts/slime_forms/start_menu.gd
  - scripts/slime_forms/menu_island.gd
  - scripts/slime_forms/ember_coast.gd
  - scripts/slime_forms/ember_family.gd
  - scripts/slime_forms/ember_type.gd
  - scripts/slime_forms/survival_world.gd
  - scripts/slime_forms/saved_weather.gd
  - scripts/slime_forms/body_processing.gd
  - scripts/slime_forms/homestead.gd
  - scripts/slime_forms/garden_view.gd
  - scripts/gen/slime_kiln.gd
  - data/gameplay/carry.tres
  - data/gameplay/den.tres
  - data/gameplay/growth.tres
  - data/tables/plants.tres
  - data/tables/harvests.tres
  - data/tables/habitats.tres
  - data/tables/recipes.tres
  - data/tables/structures.tres
  - data/visuals/models.json
---

# Course inventory

[背包事务](#背包事务) · [存读档](#survival-journal) · [聚落交互](#settlement-discovery) · [加工](#harvest-processing-and-home) · [建造](#free-placement) · [目录与回放](#catalog-ownership)

## 背包事务

[CargoInput](../../scripts/slime_forms/cargo_input.gd) dispatches player actions inside the resource physics callback after respawn and before moving pickup selection. Test control changes and same-step release with `./verify.ps1 colony_control foraging survival_transactions`.

A home courier keeps the original item generation until arrival. `serve_stored` uses `consume_stored` to check the exact storage array and consume one current item before serving and notifying. A wood carrier that leaves the owning Activity may clean up its original reservation through `release_wood`. Delivery requires membership in the same world. Check `home_berry_care` and `slime_claims`.

`resources.gd` 统一拾取、消耗与释放。HUD 启动时读一次 `inventory_summary()`。提交后更新负载并通过 `inventory_changed(summary)` 发布同一只读快照。窑炉的 `consume_carried` 必须整份扣料或不改变背包。界面与包内反馈居中，拾取、加工和种植在实际发生处播放，只有成功事务才发声。见[音频](audio.md)，用 `./verify.ps1 action_audio space_bag homestead` 复测。

The pickup grid uses the world's pickup entity as its handle. Reassigning a saved key removes the old row before registration. Keep the `pickup/` prefix internal to the registry so existing save keys survive a round trip. The pickup grid stores local positions in dense rows. Always resolve the current handle after a move or swap. Reach and highlights share the same distance sample. Recheck loose ownership and line of sight before taking an item. A tie still goes to the last eligible item in `loose`. Only the highlight channel sleeps outside its 6 m radius. Preserve water contact and soaking in the physics step.

Only [Resources](../../scripts/slime_forms/resources.gd) edits `loose`. Each publication assigns a fresh order number, so a drop wins a last-equal tie even after a spatial row swap. Read membership through `is_loose` and check an ordinary claim through `can_take_loose`. Use `hold_loose` and `return_held` for an actor, `pack_loose` for a container and `consume_loose` for a completed meal. The holder must match by identity. A beaver's outdoor wood stays loose but reserved until delivery, interruption or restore. Delayed actions recheck the original generation. Save the existing item key and rebuild order on load. Run `./verify.ps1 slime_claims campfire_dinner biome_wetland survival_journal`.

For food searches use `food_candidates(center, radius)` in world coordinates. Pass `true` for a den in the resource owner's local space. Candidates keep publication order and have passed the current ownership check for this synchronous read. Each observer still checks diet, reach, ties and sight, then rechecks any retained target before acting. The search leaves player sampling, pickup lighting and claims untouched. Koi share one result per enabled school origin within the current update. Start a fresh world with `SLIME_ECS_LOCAL_FOOD=0` to replay the full-scan reference and its lake timer. Run `./verify.ps1 food_index biome_lake foraging companion_outing biome_meadow biome_forest`.

Retain food by entity across action steps. Resolve it through `pickup_for` and recheck eligibility before a transfer. A replacement on the same node must wait for a new decision. Bear feeding publishes the contact only after the resource owner commits consumption. Run `./verify.ps1 food_index slime_claims biome_forest meadow_hunt` for competing decisions.

The native pickup pass processes the selected indices in order after input. It refreshes existing water centre requests only. Registration, rest transitions, offset meshes and hydration retain their script handlers. The nearby query retests membership and world rays against the current body. Set `SLIME_NATIVE_PICKUP_STEP=0` for the reference path. Run `./verify.ps1 floater_batch floater_sleep survival_transactions` with `SLIME_REQUIRE_ACTIVITY_STEPS=1` to require the native pickup checks.

The active garden registers plot identities under `crop/`. A dormant component stores the departure order. Rebuild the remote BVH roster from the compiled query only when membership changes. Resolve `plot_order` against the current plot array and check both handle and generation before a delayed wake. Live plots use [CropPlot](../../scripts/slime_forms/crop_plot.gd). Reading `wait` computes remaining work from the game clock. Setting it replaces the event in the [deadline queue](../../scripts/activity/deadlines.gd). Save only work and duration, then rebuild deadlines when loading. An empty bed reference is null. Visual sampling shares a read-only gameplay snapshot with pickup lighting. Run `./verify.ps1 activity_services background_simulation survival_journal companion_outing phase_two_inventory campfire_dinner`.

- `carry_slots` 来自[训练场](../../data/world/training_course.tres)或[携带配置](../../data/gameplay/carry.tres)，和[形态](forms.md)上限取较小值。超限旧物仍可取出，禁用空位拒绝放入。所有物品都检查 `capacity_ratio`。体积占空间，体内载荷仅以质量影响浮力。着地损伤缩放被挡时重试，死亡落物并在检查点按当前上限复活，体积恢复至 20。
- 核心不可移动。手动换位后 HUD 用 `summary.ids` 保持位置至清空，新物品补第一个空位。加工、吐出和储藏仍按原拾取顺序。凝胶最多显示八个独立物品或一个背包。岸边单球是[独立夹具](slime.md#5-how-to-verify)。
- `./verify.ps1 phase_one_resources phase_two_inventory phase_two_kiln` 检查各阶段限制、交换和烧制。

## Island survival

HUD 建立前启用 `resources.space_bag`。物品只能属于一个包。`exchange_space_item` 先扣除换出物再判容量，只更新一次负载。仅 `carried` 参与身体物理、配方和死亡落物。生存模式禁用传送和测试掉落。运行 `./verify.ps1 space_bag form_inventory phase_two_inventory survival_transactions`。

### Survival journal

1. **选档前**　双语标题均显示 Slime，保留内部项目名以免更改 `user://`。标题视口的幼体和天气独立于存档，太阳固定在黄昏。继续选择最新可读档，新档覆盖须确认。语言、音量和镜头灵敏度跨档共享。
2. **进入世界**　先查封装、版本与摘要，根据落点排程。释放标题岛后禁用游玩视口 3D，加载页只在首次、改尺寸或切语言时重绘，排程与水体 GPU 查询继续。建完按完整快照验证并尝试备份恢复。失败回到选档，成功等落点模型与水体就绪后恢复绘制和光影。见[加载设计](../design/world/loading.md#当前生存入口)。
3. **写入**　F9 暂停并打开手记。手动保存、累计 60 秒游玩、正常关窗、回菜单或编辑器时写当前槽。`user://survival.save` 和带 `_2`、`_3` 后缀的文件保存带摘要的版本化 JSON。临时文件验证通过后才轮换有效副本至 `.bak`。槽一兼容旧手记，按修改时间排序并补缺失世界字段。
4. **恢复范围**　恢复双包及顺序、位置与视角、巢与设施、作物、物资、窑炉、居民、随行货物、已学形态、磨坊培养与共鸣进度，以及时间天气、野生资源、掉落、采收、访问、生产和守卫状态。不续算破坏、体内加工和临时效果，无离线生长。目标可乱序完成，取走已交浆果不撤销里程碑，完成后可继续游玩。

`./verify.ps1 living_title nursery island_lighting survival_journal` 检查标题交接、读写、坏档恢复、语言和替换。区域试玩、脚本回放和无头测试隔离正式存档。

### First crossing and first birth

- 水中散落奇亚籽连续浸泡 3 模拟秒成胶，提前拾起重置。满体积也能吃，携带和建造不触发消化。首次同化留一份未吃的胶给[换形机](forms.md#learning-forms-in-island-survival)。
- 水形态穿缝取黏土和浆果，回炉烧壳、巢边安装并供果。初始 80/100，达到 100 可在巢边把上限升至 180。分裂需至少 100，幼体得 35，亲体至少留 65。最多养育三只。首生后结束引导，可继续预览、确认或推迟分裂。
- 从原巢选择[成年同伴](../design/civilization.md#第一次分裂与同伴分工)。普通溢出交给附近同伴，周围无拾取物时可按容量取回最后一件。随行快照保存出生序号和至多一件物品，独立于空间包。`./verify.ps1 companion_outing survival_journal`。
- 刚进食的幼体给饥饿同胞让位 10 秒，营养池分口进食。全员长成后不再从玩家扣果。

### Home workers and foraging

On the survival terrace, turn left from spawn and look past the nest. The bush grows one berry every 30 seconds after harvest. A nearby rabbit alternates late and early starts. It can also eat ordinary loose berries settled near the burrow. A pursuing fox can interrupt its bite without consuming the fruit. Approach before it finishes eating to scare it back into its burrow. Without a sac, the oldest adult brings one berry to the empty leaf. E collects it through normal bag checks, then C can eat it. A full bag leaves the reserve untouched.

Home workers prefer the original sac and dish, otherwise the closest placed sac or dish within six metres of the den. Storage limits apply. A delivery keeps the same pickup in its source until arrival. Taking it or filling the dish cancels service. Only berries from the sac supply the empty bowl or nutrient pool while juveniles remain. The player’s bags are never used. Verify with `./verify.ps1 home_berry_care homestead`.

Tune rabbit movement under `data/gameplay/companions.tres#foraging`. The two original patches refill every 12 seconds up to six loose berries including releases and death drops. Exclude the contested fruit, transport, leaf and fruit still on independently regrowing plants. Pod delivery follows the harvest through storage, milling and mixing. Entering the den or successfully depositing the harvest in the bowl or pool grants credit once.

### Oil fruit

Parent each heat source and receiver under its world root. The heat pass visits members in scene order only when `Runtime.find` matches the family. A detached test fixture with no runtime sees only other unregistered participants. Check `heat_snapshot` for coincident worlds.

For [vegetation contact](islet-environment.md#vegetation-contact), use `field.add_flame` for direct contact with a steady flame. `field.add_segment` contributes only to actor damage. This keeps the dinner spark out of vegetation and lets burning grass harm actors without bypassing the plant spread delay.

C uses the displayed target. Primitive keeps chia gel priority. For berries and oil fruit, the nearest reachable loose food wins, then the most recently carried eligible item. Collect-only fruit requires E first. A changed target or owner cancels the press. Transport and storage have no digestive effect. Oil fruit grants its nutrition once up to the volume cap, even if growth is zero. A blocked required resize or active oil meal keeps the fruit intact.

The late pass in `family_heat.gd` seals the flame snapshot before resolving contact. Register sources with `HeatField.GROUP` and implement `emit_heat(field)`. A new ignition contributes on the next pass. Repeated reads of large snapshots skip distant blocks of eight consecutive segments. A resident reads contact and warning together. The first strongest source wins contact and the last nearest sustained flame wins warning. Set `SLIME_ECS_LOCAL_HEAT=0` before launch to compare separate linear reads.

Independent targets join `HeatField.RECEIVERS` and implement `sample_heat(field, delta)`. Call `field.sample(self, center, radius)`, then pass the strongest external power to a persistent `HeatField.Exposure.step(delta, field.power, field.settings)` and apply the returned loss. Zero power cools the target. Submersion alone leaves oil and fire intact. Run `./verify.ps1 heat_snapshot fire_damage`.

Each actor owns one `oil_reaction.gd` instance configured from `catalog.oil_reaction`. The late survival pass calls `resources.step_oil(delta)` once per eligible physics step, adding the local contact point and sampled body RID for live contact. It advances digestion and existing burns before checking ignition. The player takes damage through the normal pending damage queue. Only exposed film ignites, once per meal. Leaving Primitive spends the film and ends burning. Resizing preserves progress. Burnout leaves scorch until death or reset. A direct Water whip or marble hit rinses an exposed or burning home companion before damage. Run `./verify.ps1 oil_digestion chia_gel water_combat`.

### Settlement discovery

- 聚落共用一个世界空间按键提示，预览不建提示。仅显示当前绑定，保留确认、错误、存档失败和生命状态。名称跟随目标，动作固定在画面右下。淡入 0.15 秒，淡出 0.10 秒，换目标保留透明度，淡出即释放按键。
- 目标筛选与实际拾取共用距离、视线和容量检查，包含同伴可接收的物品。先提交再做飞入和回弹。窑炉和磨坊用末件货物真实吐出路径与速度试算接收。矿脉只在缝上提示跳，码头只在挂钩且朝向吊车时提示后退。
- 首次拾取或体内产出写入 `item/<kind>`，消费与释放不删除。首次获得展示用途和新解锁建筑 4 秒。世界图鉴按物品 ID 排序，未发现项隐藏图标、名称、说明和产物。切页保留分类、筛选与选择至关包。

### Mill village

Push the banded roller between the two fields to its stop. Pick up the oats with E. Face the grinding stone under the shed beside the windmill and spit the oats with Q from just outside the stone. The miller turns toward the mill and the runner spins for 2.4 seconds. Pick up the oatcake with E or eat it with C in primitive form. Walking past the stone preserves cargo. The roller resets after the oats are removed from the ground and the slime spends 45 seconds away from the field.

The covered drain between the two grain stores contains mill amber. It occupies a cargo slot and is a collectible with no recipe.

### Valley workshops

Validate clay and oats outputs before consuming the input. On publication failure, local and transferred jobs retain their last positive remainder. A saved pending order retries without charging again. Only successful output creation marks a site spent or increments settlement counts. Check `region_jobs` with both clocks.

For remote production comparisons, `SLIME_ECS_ORDERS=1` moves the remaining and elapsed times of transferred orders into the current world. The region still checks ownership, visibility and completion in site order. Read the job's remaining work for saves. Returning workers consume the accumulated time once. Run `./verify.ps1 native_ecs region_jobs` in both modes. Leave the variable unset for normal play.

Each workshop leaves one physical treasure for E to collect. An uncollected reward blocks further output. Once collected, the log, seam, net and seals reset after 45 seconds spent more than six metres away. The kiln can take another clay after collection. These five treasures have no crafting or feeding uses.

| Site | Action | Pickup |
| --- | --- | --- |
| Timber | Push the log along its rails into the saw and wait for the cut. | Pine resin |
| Pottery | Collect clay by the basin, face the burning kiln and use Q to spit it into the opening. This consumes one clay. | Glazed ring |
| Mine | Jump on the copper seam between the rails and land on it. | Native copper |
| Harbour | Stand on the gold line at the pier head, face the crane and back away along the deck. | River pearl |
| Ruins | Walk from the single diamond to the double diamond on the dry ledge without leaving it. | Lock token |

### Harvest, processing and home

Use E to take one ripe item. Wheat grows by the ramp, chia near the return route and fungi on the sheltered side. Wild fungi supply a mushroom and mycelium separately. Both must be picked before renewal. Approach from the side of the item you want.

Use `Resources.thaw_loose` for an in-place release. A successful transfer or thaw marks the original plot. The garden checks each changed plot once in plot order. A frozen return before that step can cancel the mark if every original item is back. When the last item leaves, regrowth starts with the full period. A save between release and the next step records the same wait. The garden still checks seated bodies for direct physics edits. Berry quotas count released fruit globally. Start with `SLIME_ECS_CROP_NOTICES=0` to compare loose-list reconciliation. Run `./verify.ps1 background_simulation region_jobs survival_journal`.

| In water form | Result |
|---|---|
| Roll with a stone and three berries or a grain | Pulp (30 points) or flour (10). The stone stays in the bag. Switch to stone to transport ingredients intact to the ramp. |
| Carry a chia seed for three simulation seconds | Gel, including during travel |
| Turn or tumble with pulp and flour, or gel and mycelium | Mash (40 points) or substrate |

Processing uses relative cargo motion. While rolling on the ground, grinding combines surface roll with sliding between the stone and its ingredients. Only the strongest pair counts per step, capped by horizontal travel and weighted by proximity. Each mixing batch measures turns during continuous travel, capped at one revolution per second. Slowing to 0.45 m/s or less resets its heading. No processing action is required. Processing and digestion continue in the bag and build menus and pause in the survival journal. A different form suspends work. Losing a selected ingredient or tool cancels its batch.

- E installs a fired shell or deposits food at the bowl.
- B opens the building list for nests, storage, pools and mushroom beds. Use E at a sac to store or retrieve items through its panel. Use E to harvest mature mushrooms.

### Controls and local map

Open [PlayerBindings.tres](../../data/PlayerBindings.tres) in the Inspector. Bindings apply at launch. M toggles a north-up 48 m terrain map. The arrow shows camera direction and the house marks the original den when in range. E handles the station, split confirmation, pickups and resonance tasks, then the nearest eligible kiln or home facility. Scripted actions for individual facilities have no default keys.

### Free placement

- 建造、背包、换形和 F3 互斥。界面占用指针，移动、伤害和 AI 继续。交互优先换形机、分裂确认、可拾取目标和任务，再选最近合格设施，最后取同伴货物。
- [配方发现](../design/civilization.md#建筑配方的发现)写入 `build/<id>`。免费营火初始可用，其他项需认识各类材料且已建前置设施。原有和新建设施均计入。读档时等双包、家园、站点储藏与随行货物恢复后静默补齐旧记录。
- 仅显示已学配方，编号固定。距玩家 6 米内选平坦干地，预览颜色表示有效性。成功放置才按背包实际数量扣全价。两种育幼设施各耗一份胶，还须距原巢 6 米内。
- 营养池原位升级保留碗中食物。储藏囊按末件存取，离开范围关闭。各设施独立存档，家庭晚餐仍在原营地。用 `./verify.ps1 build_menu survival_journal nursery homestead survival_transactions` 验证。

### Catalog ownership

Duplicate [berry.tres](../../data/items/berry.tres) or create a `SlimeItemData` Resource in Godot. Save it under `data/items/` with a unique ASCII ID. Set the label, category, description, positive physical values and nutrition in the Inspector. The optional icon overrides the generated bag icon. Model IDs refer to `data/visuals/models.json`. For pickup models, keep the mesh key when reusing a model. A transparent tint inherits the model color. The four basic course assets under `data/items/shared/` supply their own tint and also work without the survival catalog.

On island startup `item_table.gd` recursively collects the item resources. `survival_catalog.gd` validates the item rows together with the model, plant, harvest, habitat, recipe and structure tables, derives direct recipe outputs for hover cards and publishes read-only definitions keyed by ID. Adding a definition does not place it on the island. Reference its ID in a harvest or recipe to make it obtainable. Run `./verify.ps1 survival_catalog survival_transactions phase_two_inventory`.

A habitat can override the plant harvest or interval. Anchors use island course coordinates. Each output count is individually collectible. Harvests with multiple outputs must name one of them in `primary_item_id` for the plant display. Single outputs supply their own ID by default.

Recipe priorities are unique, highest first. Inputs and retained tools use item IDs and positive integer counts. Their combined count and each facility's total cost must fit `data/gameplay/carry.tres#carry_slots`. Outputs preserve the nutrition of consumed inputs. Colony capacity changes still emit `capacity_changed`.

### High-poly pickup preview

Intact pickups share native mesh LOD indices generated at first use. Close views retain the full mesh, and the atlas tile and physical bounds stay fixed. The four plant bindings use the [original high-poly meshes](procedural-props.md#survival-demo-source-meshes) up close and the three reduced harvest levels at distance. The shared bushes hide decorative fruit and use their sockets to display the actual quota berries. Picking a mushroom removes the visible cluster. Picking mycelium first leaves the cluster available. Harvest markers keep their interaction positions while the visible piles sit on the soil. Low piles and stored items receive light without casting shadows. Each pile occupies one slot.

Inside the water body, small soft-edged patches of color follow the simulated items. The five-cell atlas contributes pigment only. Stone has three visible cube faces. Grinding brings the berries together and the resulting pulp inherits their mean display offset. The maximum displayed radius is 0.078 m and the trail is limited to 0.8 displayed radii. Set `cargo_sway` in `data/gameplay/carry.tres` before starting play. Zero holds the settled arrangement, 1 follows the full filtered motion and 0.55 is the default. This setting does not change mass, collisions or recipe progress.

Rebuild from the existing `production/models/pickups/model.blend` with `blender --factory-startup -b --python-exit-code 1 -P assets/models/export_pickups.py`, then use the Godot console with `--headless --path . --script res://tools/bake_pickups.gd`. The intermediate binary and atlas are under `screenshots/harvest/pickups/`. Ship the resulting six `.res` files together. After changing a source mesh, check the triangle counts, pivot and contact before updating the expected values in `test_survival_transactions.gd`.

For matched survival views run the Godot console with `--path . --fixed-fps 60 --script res://tools/probe_pickups.gd -- <fresh_label>`. This captures the follow camera, ripe items, cargo, release, storage and bowl under `screenshots/islet/<fresh_label>/` with per-view render counters. The probe uses controlled inventory transactions.

### 事务与输入回放

Run `./verify.ps1 survival_catalog survival_transactions homestead foraging phase_three phase_three_loop phase_two_inventory phase_one_resources`. Use the console executable with `--path . --fixed-fps 60 --script res://tests/test_homestead.gd -- --capture --round=<fresh_label>` for a matched replay. Tests isolate mechanics using controlled starts. Player acceptance requires independent play.

For an input-only Water replay, run the Godot console executable with `--headless --path . --fixed-fps 60 --script res://tools/probe_water_evolution.gd`. It starts at the den, collects food and naturally soaked gel, confirms assimilation, returns with a berry, refills empty and rebuilds Water on the clay side. It uses no grants, manual timer edits or teleportation. Append `-- --build-first` to spend the first gel on the nest, collect a dry seed and release it into the lake before learning Water.

For the longer home replay, run `--headless --path . --fixed-fps 60 --script res://tools/probe_survival.gd`. It learns Water through the same core interaction, then covers the kiln, splitting, storage, cultivation and feeding. To keep ingredients intact on the climb, it moves the grinding stone into the space bag and retrieves it at the top.
