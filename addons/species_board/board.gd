@tool
extends VBoxContainer

signal inspect_requested

const Deer := preload("res://scripts/world/deer_def.gd")
const Animal := preload("res://scripts/world/animal_def.gd")
const Catalog := preload("res://data/world/catalog.tres")
const Biome := preload("res://scripts/world/biome_def.gd")
const Species := preload("res://scripts/world/species_def.gd")
const Names := preload("res://addons/species_board/names.gd")
const Specimen := preload("res://addons/species_board/specimen.gd")
var preview: Specimen
const ACTION_NAMES := {
	"graze": "吃草", "sniff": "嗅探", "peck": "啄食", "nibble": "啃食", "watch": "观察",
	"browse": "进食", "groom": "梳毛", "tuck": "蜷缩", "withdraw": "缩壳", "flee": "受惊",
}
const Actor := preload("res://scripts/biomes/meadow/actor.gd")
const ACTIONS := [&"idle", &"walk", &"run", &"graze", &"flee"]
const SPEEDS := [0.25, 0.5, 1.0, 1.5, 2.0]

var selected: Resource
var animal: Animal
var picker := OptionButton.new()
var category := OptionButton.new()
var groups := []
var details := Label.new()
var view := SubViewportContainer.new()
var resources: Array[Resource] = []
var intents := ACTIONS.duplicate()
var menus := HFlowContainer.new()
var controls := HFlowContainer.new()
var actor: Actor
var refresh_delay := -1.0
var playing := true
var simulation := CheckBox.new()
var remainder := 0.0
var simulated_steps := 0
var action := 0
var age := OptionButton.new()
var rate := OptionButton.new()
var play := Button.new()
const Course := preload("res://addons/species_board/course.gd")
const Overlay := preload("res://addons/species_board/overlay.gd")
var course := Course.new()
var overlay := Overlay.new()
var actions := OptionButton.new()
var route := OptionButton.new()
var terrain := OptionButton.new()
var debug_menu := MenuButton.new()
var radius := SpinBox.new()
var slope := SpinBox.new()
var step_button: Button
var status := Label.new()
var stage := SubViewport.new()
var camera := Camera3D.new()
var carrier := Node3D.new()
var orbit := Vector2(1.05, 0.19)
var zoom := 1.0
var offset := Vector3.ZERO
var height := 1.32
var chinese := chinese_editor()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and selected != null:
		_translate_mode(chinese_editor() if Engine.is_editor_hint() else Deer.chinese_editor(TranslationServer.get_locale()))


func _translate_mode(zh: bool) -> void:
	chinese = zh
	simulation.text = "固定步模拟" if zh else "Fixed-step simulation"
	for i in groups.size():
		category.set_item_text(i, groups[i][0 if zh else 1])
	if category.selected >= 0:
		for i in picker.item_count:
			picker.set_item_text(i, _title(groups[category.selected][2][i]))
	if preview and preview.rig:
		for i in preview.actions.size():
			var key: String = preview.actions[i]
			actions.set_item_text(i, Names.MOTION.get(key, key.capitalize()) if zh else key.capitalize())
		if simulation.button_pressed:
			status.text = "隔离模拟" if zh else "Isolated simulation"


static func chinese_editor() -> bool:
	return Engine.is_editor_hint() and Deer.chinese_editor()


func _ready() -> void:
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	size_flags_vertical = SIZE_EXPAND_FILL
	size_flags_horizontal = SIZE_EXPAND_FILL
	var top := HBoxContainer.new()
	add_child(top)
	top.add_child(category)
	category.item_selected.connect(func(index):
		bind_resource(groups[index][2][0])
		inspect_requested.emit()
	)
	top.add_child(picker)
	picker.fit_to_longest_item = false
	picker.custom_minimum_size.x = 130
	picker.size_flags_horizontal = SIZE_EXPAND_FILL
	_populate()
	picker.item_selected.connect(func(index):
		bind_resource(groups[category.selected][2][index])
		inspect_requested.emit()
	)
	_button(top, "属性" if chinese else "Inspect", inspect_requested.emit)
	top.add_child(age)
	age.item_selected.connect(func(_index): rebuild())
	status.size_flags_horizontal = SIZE_EXPAND_FILL
	status.clip_text = true
	top.add_child(status)
	_button(top, "重置视角" if chinese else "Reset View", reset_camera)

	details.size_flags_vertical = SIZE_EXPAND_FILL
	details.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	details.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.hide()
	add_child(details)
	view.size_flags_vertical = SIZE_EXPAND_FILL
	view.stretch = true
	view.gui_input.connect(_navigate)
	view.tooltip_text = "左键旋转   ·   中键平移   ·   滚轮缩放" if chinese else "Left drag to orbit · Middle drag to pan · Scroll to zoom"
	add_child(view)
	stage.own_world_3d = true
	stage.msaa_3d = Viewport.MSAA_4X
	view.add_child(stage)
	stage.add_child(carrier)
	stage.add_child(camera)
	stage.size_changed.connect(_position_camera)
	camera.fov = 34.0
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("293443")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("d7e5ff")
	env.ambient_light_energy = 0.55
	camera.environment = env
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 18
	stage.add_child(sun)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("536170")
	course.material_override = material
	carrier.add_child(course)
	course.configure(0, 8)
	stage.add_child(overlay)
	overlay.camera = camera

	menus.alignment = FlowContainer.ALIGNMENT_CENTER
	add_child(menus)
	_options(menus, actions, "动作" if chinese else "Action",
			["待机", "行走", "奔跑", "吃草", "受惊"] if chinese else ["Idle", "Walk", "Run", "Graze", "Flee"], select_action)
	_options(menus, route, "路径" if chinese else "Path", ["直线", "左转", "右转", "绕圈", "8 字", "掉头"]
			if chinese else ["Straight", "Left", "Right", "Circle", "Figure 8", "U-turn"], _path_changed)
	_options(menus, terrain, "地形" if chinese else "Terrain", ["平地", "上坡", "下坡", "横坡", "台阶", "起伏"]
			if chinese else ["Flat", "Uphill", "Downhill", "Side slope", "Steps", "Waves"], _terrain_changed)
	menus.add_child(debug_menu)
	debug_menu.text = "调试 ▾" if chinese else "Debug ▾"
	var popup := debug_menu.get_popup()
	popup.hide_on_checkable_item_selection = false
	var labels := ["骨骼", "关节", "落脚点", "足迹", "逆向运动学目标", "运动数据"] if chinese else [
			"Bones", "Joints", "Foot contacts", "Footprints", "IK targets", "Motion data"]
	for title in labels:
		popup.add_check_item(title)
	popup.index_pressed.connect(func(index):
		popup.set_item_checked(index, not popup.is_item_checked(index))
		overlay.flags ^= 1 << index
		overlay.queue_redraw()
	)
	for input in [radius, slope]:
		menus.add_child(input)
		input.hide()
		input.min_value = 1
	radius.prefix = "半径" if chinese else "Radius"
	radius.suffix = "m"
	radius.max_value = 10
	radius.step = 0.25
	radius.value = 2
	radius.value_changed.connect(_path_changed)
	slope.prefix = "坡度" if chinese else "Slope"
	slope.suffix = "°"
	slope.max_value = 18
	slope.value = 8
	slope.value_changed.connect(_terrain_changed)
	route.disabled = true

	controls.alignment = FlowContainer.ALIGNMENT_CENTER
	add_child(controls)
	controls.add_child(play)
	play.text = "暂停" if chinese else "Pause"
	play.pressed.connect(toggle_play)
	_button(controls, "重播" if chinese else "Replay", replay)
	step_button = _button(controls, "单帧" if chinese else "Step", step_once)
	step_button.disabled = true
	controls.add_child(rate)
	controls.add_child(simulation)
	simulation.text = "固定步模拟" if chinese else "Fixed-step simulation"
	simulation.toggled.connect(func(_enabled: bool): rebuild())
	for speed in SPEEDS:
		rate.add_item(str(speed) + " ×")
	rate.select(2)


func _options(row: Control, menu: OptionButton, title: String, items: Array, callback: Callable) -> void:
	row.add_child(menu)
	menu.tooltip_text = title
	for item in items:
		menu.add_item(item)
	menu.item_selected.connect(callback)


func _path_changed(_value: float) -> void:
	radius.visible = not route.disabled and route.selected == Course.Path.CIRCLE
	course.distance = 0
	course.heading = actor.rotation.y if actor else 0.0


func _terrain_changed(_value: float) -> void:
	slope.visible = terrain.selected in [Course.Terrain.UP, Course.Terrain.DOWN, Course.Terrain.SIDE]
	course.configure(terrain.selected, slope.value)
	rebuild()


func _button(row: Control, title: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.pressed.connect(callback)
	row.add_child(button)
	return button


func _populate() -> void:
	var items := []
	for file in ResourceLoader.list_directory("res://data/items/shared"):
		if file.ends_with(".tres"):
			items.append(load("res://data/items/shared/" + file))
	groups = [
		["动物", "Animals", Catalog.species.filter(func(s): return s.kind == "animal")],
		["树木", "Trees", Catalog.species.filter(func(s): return s.kind == "tree")],
		["怪物", "Monsters", Catalog.species.filter(func(s): return s.kind == "monster")],
		["群系", "Biomes", Catalog.biomes],
		["玩家形态", "Player forms", Catalog.player_forms.get("forms")],
		["形态预设", "Profiles", [preload("res://data/slime_forms/water.tres"),
				preload("res://data/slime_forms/stone.tres"), preload("res://data/slime_forms/rock.tres")]],
		["世界", "World", [Catalog.mainland, Catalog, Catalog.player_forms]],
		["收集品", "Pickups", items],
		["居民", "Residents", [Specimen.People]],
	]
	for group in groups:
		var entries: Array = []
		entries.assign(group[2])
		group[2] = entries
		category.add_item(group[0] if chinese else group[1])
		resources.append_array(group[2])


func _title(item: Resource) -> String:
	if item == Specimen.People:
		return "铁匠" if chinese else "Smith"
	if item is Specimen.Item:
		var labels := {"water": "水", "stone": "磨石", "clay": "黏土", "fired_shell": "陶环"}
		return labels.get(item.id, item.label) if chinese else item.label
	if item == Catalog:
		return "世界目录" if chinese else "World Catalog"
	if item == Catalog.mainland:
		return "大陆配置" if chinese else "Mainland"
	if item == Catalog.player_forms:
		return "形态总表" if chinese else "Form Table"
	var key := String(item.id) if item is Biome or item is Species else item.resource_path.get_file().get_basename()
	if item.resource_path.contains("::"):
		key = item.resource_name.to_lower()
	if chinese:
		return Names.ZH.get(key, item.resource_name)
	return key.capitalize() if item is Deer else item.resource_name


func bind_resource(value: Resource) -> void:
	simulation.set_pressed_no_signal(false)
	selected = value
	offset = Vector3.ZERO
	zoom = 1.0
	animal = value as Animal
	for i in groups.size():
		var entries: Array = groups[i][2]
		if value in entries:
			category.select(i)
			picker.clear()
			for entry in entries:
				picker.add_item(_title(entry))
			picker.select(entries.find(value))
			break
	age.select(-1)
	action = 0
	actions.clear()
	for title in (["待机", "行走", "奔跑", "吃草", "受惊"] if chinese else ["Idle", "Walk", "Run", "Graze", "Flee"]):
		actions.add_item(title)
	actions.select(0)
	route.disabled = true
	radius.hide()
	menus.visible = animal != null
	controls.visible = animal != null
	for control in [route, terrain, debug_menu]:
		control.visible = animal != null
	slope.visible = animal != null and terrain.selected in [1, 2, 3]
	view.visible = animal != null
	details.visible = animal == null
	rebuild()


func rebuild() -> void:
	remainder = 0.0
	simulated_steps = 0
	simulation.visible = animal != null
	refresh_delay = -1
	if preview:
		preview.free()
		preview = null
	course.visible = animal != null
	overlay.reset()
	course.follow(Vector3.ZERO)
	course.distance = 0
	course.heading = 0
	if actor:
		actor.free()
		actor = null
	carrier.position = Vector3.ZERO
	var previous := age.selected
	age.clear()
	age.visible = animal is Deer
	if not animal and (selected is Species or selected is Specimen.Form or selected is Specimen.Preset
			or selected is Specimen.Item or selected == Specimen.People):
		_preview_resource(previous)
		return
	if not animal:
		status.text = "在右侧编辑属性" if chinese else "Edit in Inspector"
		details.text = _title(selected) + "\n\n" + selected.resource_path
		if selected is Biome:
			for group in [selected.trees, selected.animals, selected.monsters]:
				details.text += "\n\n" + "   ·   ".join(group.map(_title))
		elif selected is Species:
			for biome in Catalog.biomes:
				if selected in biome.trees or selected in biome.animals or selected in biome.monsters:
					details.text += "\n\n" + _title(biome)
		return
	if not animal.model:
		status.text = "缺少模型" if chinese else "Missing model"
		return
	for entry in animal.variants:
		if not entry or entry.id not in [&"fawn", &"adult"]:
			status.text = "请检查年龄变体" if chinese else "Check age variants"
			return
		var names := ["幼鹿", "成年鹿"] if chinese else ["Fawn", "Adult"]
		age.add_item(names[0 if entry.id == &"fawn" else 1])
	if animal is Deer and age.item_count == 0:
		status.text = "缺少年龄变体" if chinese else "Missing age variants"
		return
	var kind := animal.id
	if age.item_count:
		age.select(clampi(previous, 0, age.item_count - 1))
		kind = animal.variants[age.selected].id
	var recipe := animal.resolve_recipe(kind)
	for i in [3, 4]:
		var key: String = recipe.rest if i == 3 else recipe.reaction
		intents[i] = StringName(key)
		actions.set_item_text(i, ACTION_NAMES.get(key, key) if chinese else key.capitalize())
	height = recipe.shape.height
	if height <= 0 or recipe.radius <= 0 or recipe.stride <= 0:
		status.text = "请检查身高、半径和步幅" if chinese else "Check height, radius and stride"
		return
	var required := ["body", "head", "back_l", "back_r"]
	required.append_array(["wing_l", "wing_r"] if kind == &"hen" else ["front_l", "front_r"])
	if animal is Deer:
		required.append_array(["neck", "tail"])
	for part in required:
		if not animal.model.meshes.has(part) or not animal.model.pivots.has(part):
			status.text = ("模型缺少部件 " if chinese else "Missing part ") + part
			return
	actor = Actor.new()
	preload("res://scripts/world/world_object.gd").mount(carrier, actor,
			{"species": animal.id, "id": "Preview", "variant": kind})
	actor.setup({"id": "Preview", "species": animal.id, "variant": String(kind),
			"transform": Transform3D.IDENTITY}, {}, course.sample, {}, animal)
	overlay.actor = actor
	overlay.legs = actor.pose.locomotion.legs
	status.text = ("   %.2f 米    ·    左键旋转    中键平移    滚轮缩放" if chinese
			else "   %.2f m   ·   Orbit / Pan / Zoom") % height
	_position_camera()


func _preview_resource(previous: int) -> void:
	var region := ""
	if selected is Species:
		for entry in Catalog.biomes:
			if entry.member(selected.body_key()) != null:
				region = String(entry.id)
				break
		for entry in selected.variants:
			if not entry:
				continue
			var label := String(entry.id).capitalize()
			age.add_item(Names.VARIANT.get(String(entry.id), label) if chinese else label)
		if age.item_count:
			age.select(clampi(previous, 0, age.item_count - 1))
	age.visible = age.item_count > 1
	view.show()
	details.hide()
	preview = Specimen.new()
	carrier.add_child(preview)
	preview.build(selected, region, maxi(age.selected, 0), simulation.button_pressed)
	simulation.visible = preview.supports_simulation()
	var walking := preview.visitor != null
	debug_menu.visible = walking
	if walking:
		overlay.actor = preview.rig
		overlay.legs = preview.rig.model.gait.legs
	route.visible = walking
	route.disabled = not walking
	terrain.visible = walking
	slope.visible = walking and terrain.selected in [1, 2, 3]
	radius.visible = walking and route.selected == Course.Path.CIRCLE
	course.visible = walking
	if not preview.rig or not preview.bounds.is_finite() or preview.bounds.size.is_zero_approx():
		status.text = "模型不可用" if chinese else "Model unavailable"
		menus.hide()
		controls.hide()
		return
	height = maxf(preview.bounds.size.y, 0.1)
	actions.clear()
	for key: String in preview.actions:
		actions.add_item(Names.MOTION.get(key, key.capitalize()) if chinese else key.capitalize())
	menus.visible = actions.item_count > 0
	controls.visible = menus.visible
	if menus.visible:
		action = clampi(action, 0, actions.item_count - 1)
		actions.select(action)
	if simulation.button_pressed:
		status.text = "隔离模拟" if chinese else "Isolated simulation"
	else:
		status.text = ("   %.2f 米   ·   外观预览" if chinese else "   %.2f m   ·   Preview") % height
	_position_camera()


func select_action(index: int) -> void:
	action = index
	actions.select(index)
	if preview:
		preview.time = 0.0
		if not playing:
			toggle_play()
		return
	route.disabled = index in [0, 3] or intents[index] in [&"tuck", &"withdraw"]
	radius.visible = not route.disabled and route.selected == Course.Path.CIRCLE
	if not playing:
		toggle_play()


func toggle_play() -> void:
	playing = not playing
	step_button.disabled = playing
	play.text = ("暂停" if playing else "播放") if chinese else ("Pause" if playing else "Play")


func replay() -> void:
	rebuild()
	select_action(action)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if refresh_delay >= 0:
		refresh_delay -= delta
		if refresh_delay <= 0:
			rebuild()
	if not playing or not (actor or (preview and preview.rig and menus.visible)):
		return
	var remaining := minf(delta, 0.1) * float(SPEEDS[rate.selected])
	if simulation.button_pressed:
		remainder += delta * float(SPEEDS[rate.selected])
		var fixed := 1.0 / Engine.physics_ticks_per_second
		while remainder + 1e-10 >= fixed:
			remainder = maxf(0.0, remainder - fixed)
			_advance(fixed)
		return
	while remaining > 0.000001:
		var step := minf(remaining, 1.0 / 60)
		_advance(step)
		remaining -= step


func step_once() -> void:
	if not playing and (actor or preview):
		_advance(1.0 / Engine.physics_ticks_per_second if simulation.button_pressed else 1.0 / 60)


func _advance(step: float) -> void:
	if simulation.button_pressed:
		simulated_steps += 1
	if preview:
		if simulation.button_pressed:
			var before := preview.rig.position
			var yaw := preview.rig.rotation.y
			preview.simulate(step, course, route.selected, radius.value, action)
			if preview.visitor:
				overlay.update_pose(before.distance_to(preview.rig.position) / step,
						angle_difference(yaw, preview.rig.rotation.y) / step)
			return
		preview.advance(step, action)
		return
	var speed: float = actor.recipe.speed * [0.0, 1.0, 2.4, 0.0, 3.0][action]
	var before := actor.position
	var facing := actor.rotation.y
	var direction := course.direction(route.selected, radius.value)
	if route.disabled:
		direction = actor.basis.z
	actor.drive(intents[action], before + direction * 10, 0.0 if route.disabled else speed, step, actor.motion)
	var travel := ((actor.position - before) * Vector3(1, 0, 1)).length()
	course.distance += travel
	course.follow(actor.position)
	carrier.position = -actor.position
	overlay.update_pose(travel / step, angle_difference(facing, actor.rotation.y) / step)


func reset_camera() -> void:
	orbit = Vector2(1.05, 0.19)
	offset = Vector3.ZERO
	zoom = 1.0
	_position_camera()


func _position_camera() -> void:
	var target := Vector3.UP * height * 0.53 + offset
	var axis := Vector3.BACK.rotated(Vector3.RIGHT, -orbit.y).rotated(Vector3.UP, orbit.x)
	var aspect := maxf(1, stage.size.x) / maxf(1, stage.size.y)
	var distance := height * maxf(2.3, 2.65 / aspect)
	if preview:
		distance = maxf(0.2, preview.bounds.size.length() * 1.9 / minf(1, aspect))
	elif animal and animal.id == &"tortoise":
		distance *= 1.75
	camera.look_at_from_position(target + axis * distance * zoom, target)
	overlay.queue_redraw()


func _navigate(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			zoom = clampf(zoom * (0.9 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.1), 0.3, 4)
	elif event is InputEventMouseMotion:
		if event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			orbit.x -= event.relative.x * 0.009
			orbit.y = clampf(orbit.y + event.relative.y * 0.009, 0.03, 1.48)
		elif event.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
			offset += camera.basis * Vector3(-event.relative.x, event.relative.y, 0) * height * zoom * 0.003
	_position_camera()
