extends Control

## F7. The editor projects onto the island's water plane, in world metres.
const Rules = preload("res://scripts/gen/poi_regions.gd")
const LocalizedText := preload("res://scripts/ui/localized_text.gd")
const KingdomTour = preload("res://scripts/entry/kingdom_tour.gd")
const ValleyMap = preload("res://scripts/pcg/valley_map.gd")
const Palette = preload("res://scripts/ui/gm_theme.gd")
const COLORS := {"fixed": Palette.MINT, "chance": Color("ffd48c"), "weighted": Palette.BLUE,
		"gradient": Color("c7eb8b"), "exclude": Color("ffa190")}
const WIDTH := 360
const ANIMAL_NAMES := {
	"red_fox": "Red fox", "hedgehog": "Hedgehog", "rabbit": "Wild rabbit",
	"sika_deer": "Spotted fawn", "red_squirrel": "Red squirrel", "hen": "Hen",
	"tortoise": "Tortoise", "raccoon": "Raccoon",
}

var plan: Rules
var selected := -1
var _island: Node3D
var _camera: Camera3D
var _previous: Transform3D
var _projection: Camera3D.ProjectionType
var _camera_size: float
var _start := Vector2.INF
var _end := Vector2.INF
var _reshape := false
var _fields := VBoxContainer.new()
var _status := Label.new()
var _panel := PanelContainer.new()
var _opener: HBoxContainer
var _tour: KingdomTour
var _result_label: Label
var _odds_label: Label
var _focus_button: Button
var _trial_button: Button
var _dragging_slider := false
var _tags: Array[Dictionary] = []
var _map := ValleyMap.new()
var _panning := false
var _span_label: Label
var _zones: OptionButton
var _show_animals := false
var _animal_list: VBoxContainer


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		queue_redraw()
		if _show_animals and is_instance_valid(_animal_list) and _animal_list.is_inside_tree():
			_animal_rows()
		if is_instance_valid(_zones) and _zones.is_inside_tree() and selected >= 0:
			for i in plan.regions.size():
				_zones.set_item_text(i, _zone_name(plan.regions[i]))
			_describe(plan.regions[selected])


func _zone_name(zone: Dictionary) -> String:
	return "%02d　%s · %s" % [zone.id, tr(Rules.MODES[zone.mode]), tr(Rules.KINDS[zone.kind])]


func setup(island: Node3D) -> void:
	_island = island
	plan = island.pcg_plan
	_camera = island.camera
	hide()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	resized.connect(_layout)
	theme = Palette.build(15)
	add_child(_map)
	_panel.add_theme_stylebox_override("panel", Palette.frame(15, 15))
	add_child(_panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(scroll)
	_fields.size_flags_horizontal = SIZE_EXPAND_FILL
	_fields.add_theme_constant_override("separation", 9)
	scroll.add_child(_fields)
	add_child(_status)
	_status.add_theme_stylebox_override("normal", Palette.frame(14, 9, true))
	_status.add_theme_color_override("font_color", Palette.TEXT)
	# Keep the standard review cameras clean for off-screen capture tools.
	if get_tree().current_scene in [island, island.get_parent()]:
		_opener = HBoxContainer.new()
		get_parent().add_child(_opener)
		_opener.theme = theme
		_opener.position = Vector2(18, 18)
		_button(_opener, "{key.toggle_regions}   区域编辑", toggle)
		_button(_opener, "{key.region_editor}   开始试玩", start_play)


func _working_view() -> Dictionary:
	if not plan.valley:
		return {}
	return {"selected": selected, "center": _map.center, "span": _map.span,
			"terrain_seed": plan.valley.terrain_seed, "animals": _show_animals}


func start_play() -> void:
	_island.switch_pcg(plan, true, -1, _working_view())


func _trial() -> void:
	if selected >= 0 and plan.valley and plan.valley.routes.access.has(plan.regions[selected].id):
		_island.switch_pcg(plan, true, plan.regions[selected].id, _working_view())


func _toggle_mainland() -> void:
	if _island.is_pcg_entry():
		return
	var data := plan.draft()
	if plan.valley.mainland:
		data.valley.erase("mode")
	else:
		data.valley.mode = "mainland"
	var next := Rules.new()
	if next.parse(data) and _prepare_plan(next):
		_island.switch_pcg(next, false, -1, _working_view())


func _prepare_plan(next: Rules) -> bool:
	if not next.valley or not next.valley.mainland:
		return true
	next.capital_island = _island.is_pcg_entry()
	var activate := Callable()
	if next == plan:
		activate = _island.sync_landmarks
	if _island.generate_plan(next, _island._environment_settings.water.level, activate):
		return true
	_message(next.valley.mainland.error)
	return false


func _apply_terrain(text: String) -> void:
	var value := text.strip_edges()
	if value.length() > 10 or not value.is_valid_int() or value.to_int() < 0 or value.to_int() > Rules.MAX_DRAFT_INT:
		_message("地形种子须为 0 到 2147483647 的整数，当前地图未改变")
		return
	var number := value.to_int()
	if number == plan.valley.terrain_seed:
		_message("当前地形种子已是 %d", [number])
		return
	# Keep the outgoing scene and Crest bed on their own plan until the
	# replacement is ready. Reuse the draft parser, including lock validation.
	var draft: Dictionary = plan.draft()
	draft.valley.terrain_seed = number
	var next := Rules.new()
	if not next.parse(draft):
		_message("布局无效，已保留当前地图")
		return
	if not _prepare_plan(next):
		return
	_message("正在生成地形 %d…", [number])
	_island.switch_pcg(next, false, -1, _working_view())


func restore_view(view: Dictionary) -> void:
	_show_animals = view.get("animals", false)
	_select(view.selected)
	_view(view.center, view.span)
	if view.terrain_seed != plan.valley.terrain_seed:
		_message("地形 %d 已生成，区域设置已保留", [plan.valley.terrain_seed])


func _load_plan(path: String, success: String) -> void:
	var loaded := Rules.new()
	if not plan.valley or not plan.valley.mainland:
		loaded.valley = plan.valley
	if not loaded.read_file(path):
		_message("文件不存在或布局无效，已保留当前地图")
		return
	if _island.is_pcg_entry() and loaded.valley and not loaded.valley.mainland:
		var data := loaded.draft()
		data.valley.mode = "mainland"
		if not loaded.parse(data):
			_message("布局无效，已保留当前地图")
			return
	if not _prepare_plan(loaded):
		return
	if loaded.valley != plan.valley and (_island.has_node("Water/Sea") or (loaded.valley and loaded.valley.mainland)):
		# A different bed needs a fresh simulation. The outgoing editor still
		# renders this frame, so keep its regions paired with their own rolls.
		_island.switch_pcg(loaded, false)
		return
	plan = loaded
	_island.pcg_plan = plan
	selected = 0
	_reshape = false
	_refresh(success)


func handle_key(key: Key) -> bool:
	var keys := preload("res://scripts/core/player_bindings.gd").active
	if _tour and _tour.visible:
		if key in [keys.toggle_regions, keys.close_menu]:
			_exit_tour()
			return true
		if key in keys.region_views:
			_exit_tour(false)
			return false
		return _tour.handle_key(key)
	if key == keys.toggle_regions or (visible and key == keys.close_menu):
		toggle()
		return true
	if not visible:
		return false
	if key == keys.reroll_regions:
		_reroll()
		return true
	if key in keys.region_views:
		toggle()
	return false


func toggle() -> void:
	visible = not visible
	if _opener:
		_opener.visible = not visible
	_start = Vector2.INF
	_reshape = false
	_panning = false
	if visible:
		_previous = _camera.transform
		_projection = _camera.projection
		_camera_size = _camera.size
		_layout()
		_controls()
	else:
		_restore_lens()
		_camera.transform = _previous


func _restore_lens() -> void:
	_camera.projection = _projection
	_camera.size = _camera_size


func _layout() -> void:
	if not visible or size.y <= 0:
		return
	_panel.position = Vector2(size.x - WIDTH - 18, 18)
	_panel.size = Vector2(WIDTH, size.y - 36)
	_status.position = Vector2(18, size.y - 58)
	var usable := maxf(1, size.x - WIDTH - 35)
	var tangent := tan(deg_to_rad(_camera.fov * 0.5))
	var distance := maxf(132.0, 85.0 * size.y / (2.0 * usable * tangent))
	var target := Vector3(-10.0, 0, 2.8)
	_restore_lens()
	if distance > 132.0:
		target.x = -26.0 + (size.x - usable) * 42.5 / usable
	if plan.regions.any(func(zone): return zone.get("full_size", false)):
		distance = maxf(60.0, 60.0 * size.y / usable) / tangent
		target = Vector3(-35.0 + (size.x - usable) * distance * tangent / size.y, 0, -12)
	if plan.valley:
		# Orthographic projection keeps a summit and a bank under the same
		# cursor at any zoom. Keep the eye safely above all ridge tops.
		_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		_camera.size = _map.span * maxf(1.0, size.y / usable)
		distance = maxf(72, _camera.size / (2.0 * tangent))
		target = Vector3(_map.center.x + (size.x - usable) * _camera.size * 0.5 / size.y, 0, _map.center.y)
	_camera.look_at_from_position(target + Vector3.UP * distance, target, Vector3.FORWARD)
	_map.project(size, Rect2(_world(Vector2.ZERO), _world(size) - _world(Vector2.ZERO)))
	queue_redraw()


func _world(pixel: Vector2) -> Vector2:
	var hit: Vector3 = Plane(Vector3.UP, 0).intersects_ray(
			_camera.project_ray_origin(pixel), _camera.project_ray_normal(pixel))
	return Vector2(hit.x, hit.z)


func _pixel(at: Vector2) -> Vector2:
	return _camera.unproject_position(Vector3(at.x, 0, at.y))


func _gui_input(event: InputEvent) -> void:
	if plan.valley and _navigate(event):
		accept_event()
		return
	if event is InputEventMouseMotion and _start.is_finite():
		_end = event.position
		queue_redraw()
	elif event is InputEventMouseButton and event.is_action("region_select"):
		accept_event()
		if event.pressed:
			_start = event.position
			_end = _start
		elif _start.is_finite():
			var start := _start
			_start = Vector2.INF
			_finish(start, event.position)
			queue_redraw()


func _navigate(event: InputEvent) -> bool:
	if _start.is_finite():
		return false
	if event is InputEventMouseButton and event.is_action("region_pan"):
		_panning = event.pressed
		return true
	if event is InputEventMouseMotion and _panning:
		_pan(_world(event.position - event.relative) - _world(event.position))
		return true
	if event.is_action_pressed("zoom_in") or event.is_action_pressed("zoom_out"):
		var anchor := _world(event.position)
		_map.span = clampf(_map.span * (0.8 if event.is_action_pressed("zoom_in") else 1.25), 22, ValleyMap.FIT)
		_layout()
		_pan(anchor - _world(event.position))
		return true
	return false


func _pan(delta: Vector2) -> void:
	var bounds := Rules.Valley.BOUNDS
	_map.center = (_map.center + delta).clamp(bounds.position, bounds.end)
	_layout()


func _view(at: Vector2, width: float) -> void:
	_map.center = at
	_map.span = width
	_layout()


func _finish(start: Vector2, end: Vector2) -> void:
	var at := _world(end)
	if start.distance_to(end) < 6.0:
		if not _reshape:
			for tag in _tags:
				if tag.box.has_point(end) and tag.index < plan.regions.size():
					_select(tag.index)
					return
			for i in range(plan.regions.size() - 1, -1, -1):
				if Rules.contains(plan.regions[i], at):
					_select(i)
					break
		return
	var area := Rect2(_world(start), at - _world(start)).abs()
	if plan.valley and not Rules.Valley.BOUNDS.encloses(area):
		_message("请在 512 × 512 米的地图边界内圈选")
		return
	if area.size.x < 1.0 or area.size.y < 1.0:
		_message("圈选范围至少 1 × 1 米")
		return
	if _reshape:
		var zone := plan.regions[selected]
		var shape := Rules.region(zone.id, area)
		for key in ["x", "z", "rx", "rz"]:
			zone[key] = shape[key]
		_reshape = false
	else:
		var index := plan.add(area)
		if index == -1:
			_message("已达到 %d 个区域", [Rules.LIMIT])
			return
		selected = index
	_refresh()


func _select(index: int) -> void:
	selected = index
	_reshape = false
	_controls()
	queue_redraw()


func _refresh(message := "", values := []) -> void:
	if not _prepare_plan(plan):
		message = plan.valley.mainland.error
		values = []
		if plan.valley.mainland.accepted.is_empty():
			push_error(message)
			return
	selected = clampi(selected, 0, plan.regions.size() - 1) if not plan.regions.is_empty() else -1
	_island.inspection_props.preview_regions(plan)
	_map.refresh(_island, plan.valley)
	_layout()
	_controls()
	if not message.is_empty():
		_message(message, values)
	queue_redraw()


func _message(text: String, values := []) -> void:
	LocalizedText.bind_text(_status, text, values)
	_status.reset_size()


func _reroll() -> void:
	if selected >= 0:
		var zone := plan.regions[selected]
		if zone.locked < 0 and zone.mode != "exclude":
			plan.reroll(zone)
			_refresh("已重抽 %02d 区　·　其余区域保留原种子", [zone.id])


func _focus() -> void:
	var zone := plan.regions[selected]
	var city := _island.get_node_or_null("RegionPOI/Kingdom%d" % zone.id)
	if city:
		toggle()
		if not _tour:
			_tour = KingdomTour.new()
			get_parent().add_child(_tour)
			_tour.back.connect(_exit_tour)
		if _opener:
			_opener.hide()
		_tour.open(city, _camera, _island.get_node("PropLod"))
		return
	var point := Rules.center_of(zone)
	var span := Rules.radii(zone)
	if plan.valley:
		for site in plan.valley.sites:
			if site.id == zone.id:
				point = site.at
				span = site.bounds.size * 0.5
				break
	var center := Vector3(point.x, _island.height_at(point.x, point.y) + 0.7, point.y)
	var offset := Vector3(-0.22, 0.76, 0.68).normalized() * maxf(5, maxf(span.x * 3, span.y * 4.3))
	toggle()
	_camera.look_at_from_position(center + offset, center)


func _exit_tour(reopen := true) -> void:
	_tour.close()
	if _opener:
		_opener.show()
	if reopen:
		toggle()


func _button(parent: Node, text: String, action: Callable, disabled := false) -> Button:
	var button := Button.new()
	button.text = text
	button.disabled = disabled
	button.size_flags_horizontal = SIZE_EXPAND_FILL
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _row() -> HBoxContainer:
	var row := HBoxContainer.new()
	_fields.add_child(row)
	return row


func _label(parent: Node, text: String, color := Palette.MUTED) -> Label:
	var label := Label.new()
	label.text = text
	if parent == _fields:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _options(parent: Node, names: Array, index: int, action: Callable, disabled := false) -> OptionButton:
	var choice := OptionButton.new()
	choice.size_flags_horizontal = SIZE_EXPAND_FILL
	for title in names:
		choice.add_item(title)
	choice.select(index)
	choice.disabled = disabled
	choice.item_selected.connect(action)
	parent.add_child(choice)
	return choice


func _kind(zone: Dictionary, key: String, names: Array, locked: bool) -> void:
	var row := _row()
	_label(row, "候选 B" if key == "other" else ("候选 A" if zone.mode == "weighted" else "内　容"))
	_options(row, names.map(func(k): return Rules.KINDS[k]), names.find(zone[key]), func(index: int):
		zone[key] = names[index]
		if zone.other == zone.kind:
			zone.other = "rocks" if zone.kind == "grove" else "grove"
		_refresh(), locked)


func _slider(zone: Dictionary, key: String, title: String) -> void:
	var row := _row()
	_label(row, title)
	var slider := HSlider.new()
	slider.size_flags_horizontal = SIZE_EXPAND_FILL
	slider.size_flags_vertical = SIZE_SHRINK_CENTER
	slider.value = zone[key]
	slider.editable = zone.locked < 0
	row.add_child(slider)
	var number := _label(row, "%d%%" % slider.value, Palette.MINT)
	number.custom_minimum_size.x = 45
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	slider.drag_started.connect(func(): _dragging_slider = true)
	slider.value_changed.connect(func(value: float):
		number.text = "%d%%" % value
		zone[key] = int(value)
		if not _dragging_slider:
			_apply_slider(zone))
	slider.drag_ended.connect(func(_changed: bool):
		_dragging_slider = false
		_apply_slider(zone))


func _apply_slider(zone: Dictionary) -> void:
	if not _prepare_plan(plan):
		_refresh(plan.valley.mainland.error)
		return
	# Preserve keyboard focus and the mouse grab. A drag may emit its first value before drag_started.
	_island.inspection_props.preview_regions(plan)
	_map.refresh(_island, plan.valley)
	_animal_rows()
	_describe(zone)
	queue_redraw()


func _animal_rows() -> void:
	if not is_instance_valid(_animal_list):
		return
	for child in _animal_list.get_children():
		_animal_list.remove_child(child)
		child.queue_free()
	_animal_list.visible = _show_animals and plan.valley != null
	if not _animal_list.visible:
		return
	var groups: Array = _island.valley_region.wildlife.survey.groups
	for i in groups.size():
		var group: Dictionary = groups[i]
		var names := PackedStringArray()
		for id: String in group.homes:
			names.append(tr(ANIMAL_NAMES[id]))
		var button := _button(_animal_list, "", _view.bind(group.at, 22.0))
		button.text = "%02d    %s" % [i + 1, "  ·  ".join(names)]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_color_override("font_color", COLORS.chance)
		button.tooltip_text = tr("Range centre   X %.1f   Z %.1f") % [group.at.x, group.at.y]


func _controls() -> void:
	_dragging_slider = false
	_animal_list = null
	for child in _fields.get_children():
		_fields.remove_child(child)
		child.queue_free()
	var row := _row()
	var title := _label(row, "区域编辑", Palette.TEXT)
	Palette.title(title, 21)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	_button(row, "{key.toggle_regions}  返回", toggle)
	_button(_fields, "{key.region_editor}   开始试玩", start_play)
	if plan.valley:
		row = _row()
		_button(row, "全图", _view.bind(Rules.Valley.BOUNDS.get_center(), ValleyMap.FIT))
		var capital := Vector2(-35, -12)
		for site in plan.buildings:
			if site.get("full_size", false):
				capital = site.bounds.get_center() + Vector2.DOWN * 10.0
				break
		_button(row, "王城", _view.bind(capital, 120.0))
		if selected >= 0:
			var edit := plan.regions[selected]
			_button(row, "定位选区", _view.bind(Rules.center_of(edit), clampf(maxf(edit.rx, edit.rz) * 2.8, 32, 146)))
		_label(_fields, "大陆王国" if plan.valley.mainland else "河谷王国    512 × 512 米    ·    64 米网格", Palette.MINT)
		var animals := CheckButton.new()
		animals.name = "WildlifeToggle"
		animals.text = "Wildlife ranges"
		animals.button_pressed = _show_animals
		_fields.add_child(animals)
		_animal_list = VBoxContainer.new()
		_fields.add_child(_animal_list)
		_animal_rows()
		animals.toggled.connect(func(enabled: bool):
			_show_animals = enabled
			_animal_rows()
			queue_redraw())
		if not _island.is_pcg_entry():
			_button(_fields, "切换到河谷" if plan.valley.mainland else "生成大陆", _toggle_mainland)
		_terrain_controls()
	row = _row()
	var title_seed := "区域种子" if plan.valley else "种子"
	_label(row, title_seed, Palette.BLUE)
	_label(row, str(plan.world_seed), Palette.BLUE).size_flags_horizontal = SIZE_EXPAND_FILL
	_button(row, "换种子", func():
		plan.world_seed = (plan.world_seed + 1) % (Rules.MAX_DRAFT_INT + 1)
		_refresh())
	_fields.add_child(HSeparator.new())
	_message("{key.region_select}圈选　·　{key.zoom_in} / {key.zoom_out}缩放　·　{key.region_pan}平移　·　{key.toggle_regions} 返回" if plan.valley else "{key.region_select}拖动圈选新区域　·　单击选中　·　{key.toggle_regions} 返回")
	if selected >= 0:
		_zone_controls(plan.regions[selected])
	else:
		_label(_fields, "在岛上拖动，添加第一个区域")
	_fields.add_child(HSeparator.new())
	row = _row()
	_button(row, "恢复示例", _load_plan.bind(Rules.WORLD, "已恢复示例，未覆盖本地草稿"))
	_button(row, "保存草稿", func():
		_message("已保存本地草稿" if plan.save_file(Rules.DRAFT) else "写入草稿失败")
	).theme_type_variation = "Primary"
	_button(row, "载入草稿", _load_plan.bind(Rules.DRAFT, "已载入本地草稿"))
	_label(_fields, "{key.region_editor} 试玩当前布局　·　重开项目恢复王国地图")


func _terrain_controls() -> void:
	var row := _row()
	_label(row, "地形种子", Palette.BLUE)
	var field := LineEdit.new()
	field.name = "TerrainSeed"
	field.text = str(plan.valley.terrain_seed)
	field.custom_minimum_size.x = 121
	field.size_flags_horizontal = SIZE_EXPAND_FILL
	field.select_all_on_focus = true
	field.text_submitted.connect(_apply_terrain)
	field.gui_input.connect(func(event: InputEvent):
		if event.is_action_pressed("confirm") and not event.is_action("ui_text_submit"):
			field.accept_event()
			_apply_terrain(field.text))
	row.add_child(field)
	var apply := _button(row, "重建地形", func(): _apply_terrain(field.text))
	apply.tooltip_text = "重建地形、河流和道路，保留区域设置。保存草稿后才会写入文件。"
	field.tooltip_text = "输入 0 到 2147483647 的整数，按{key.confirm}应用"


func _zone_controls(zone: Dictionary) -> void:
	var names := plan.regions.map(_zone_name)
	_zones = _options(_fields, names, selected, _select)
	var locked: bool = zone.locked >= 0
	var row := _row()
	_label(row, "规　则")
	_options(row, Rules.MODES.values(), Rules.MODES.keys().find(zone.mode), func(i: int):
		zone.mode = Rules.MODES.keys()[i]
		var kinds := Rules.choices(zone.mode, plan.valley != null)
		if zone.kind not in kinds or zone.mode == "exclude":
			zone.kind = "all" if zone.mode == "exclude" else kinds[0]
		if zone.other == zone.kind:
			zone.other = "rocks" if zone.kind == "grove" else "grove"
		_refresh(), locked)
	_kind(zone, "kind", Rules.choices(zone.mode, plan.valley != null), locked)
	if zone.mode == "weighted":
		var others := Rules.choices(zone.mode, plan.valley != null)
		others.erase(zone.kind)
		_kind(zone, "other", others, locked)
	if zone.mode in ["chance", "weighted"]:
		_slider(zone, "chance", "出现概率")
	if zone.mode == "weighted":
		_slider(zone, "weight", "A 的占比")
		_odds_label = _label(_fields, "")
	if zone.mode == "gradient":
		_slider(zone, "edge", "边缘密度")
	_result_label = _label(_fields, "")
	_span_label = _label(_fields, "")
	row = _row()
	_button(row, "解锁" if locked else "锁定", func():
		plan.lock(zone)
		_reshape = false
		_refresh())
	_button(row, "{key.reroll_regions}  重抽", _reroll, locked or zone.mode == "exclude")
	_focus_button = _button(row, "近看", _focus)
	_trial_button = _button(_fields, "在此试玩", _trial) if plan.valley and not _island.is_pcg_entry() else null
	if _trial_button:
		_trial_button.theme_type_variation = "Primary"
	_describe(zone)
	row = _row()
	_button(row, "取消重画" if _reshape else "重画范围", func():
		_reshape = not _reshape
		_controls(), locked)
	_button(row, "删除区域", func():
		plan.regions.remove_at(selected)
		_reshape = false
		_refresh(), locked)
	if _reshape:
		_message("拖动重新圈选 %02d 区", [zone.id])


func _describe(zone: Dictionary) -> void:
	var result: Dictionary = plan.results[zone.id]
	var span := Rules.radii(zone) * 2
	var lock_status := "已锁定" if zone.locked >= 0 else "优先排除" if zone.mode == "exclude" else "可编辑"
	_span_label.text = tr("%.1f × %.1f 米　·　%s") % [span.x, span.y, tr(lock_status)]
	# The slider can remove this site or choose another one while it keeps
	# keyboard focus. Update the actions in place alongside the draw result.
	var kingdom: bool = result.kind == "kingdom" and result.count == 1
	_focus_button.text = "分区近看" if kingdom else "近看"
	_focus_button.theme_type_variation = &"Primary" if kingdom else &""
	if _trial_button:
		_trial_button.visible = plan.valley.routes.access.has(zone.id)
	if zone.mode == "weighted":
		var a: float = zone.chance * zone.weight * 0.01
		_odds_label.text = tr("A %.2f%%　B %.2f%%　空地 %d%%") % [a, zone.chance - a, 100 - zone.chance]
	var status := tr("本次为空地") if result.kind == "" else tr("已生成 %s") % tr(Rules.KINDS[result.kind])
	if zone.mode == "exclude":
		status = tr("排除范围内的%s内容") % tr(Rules.KINDS[zone.kind])
	elif result.blocked != "":
		status = tr(result.blocked)
	elif zone.mode in ["chance", "weighted"]:
		status += tr("　·　抽签 %d / 100") % result.draw
	_result_label.text = status
	_result_label.add_theme_color_override("font_color", Palette.MINT if result.blocked == "" else COLORS.exclude)


func _ring(at: Vector2, span: Vector2, color: Color, active: bool, dashed := false) -> void:
	var points := PackedVector2Array()
	for i in 80:
		points.append(at + span * Vector2.from_angle(i * TAU / 80.0))
	draw_colored_polygon(points, Color(color, 0.18 if active else 0.09))
	points.append(points[0])
	if active:
		draw_polyline(points, Color(Palette.INK, 0.7), 5.0, true)
	if dashed:
		draw_multiline(points.slice(0, 80), color, 2, true)
	else:
		draw_polyline(points, color, 2.5 if active else 1.6, true)


func _draw() -> void:
	if not visible:
		return
	var font := get_theme_default_font()
	_tags.clear()
	if plan.valley:
		_map.overlay(self, _pixel)
	for i in plan.regions.size():
		var zone := plan.regions[i]
		var at := _pixel(Rules.center_of(zone))
		var span := _pixel(Rules.radii(zone)) - _pixel(Vector2.ZERO)
		var color: Color = COLORS[zone.mode]
		_ring(at, span, color, selected == i, zone.mode in ["chance", "weighted"])
		if zone.mode == "gradient":
			_ring(at, span * 0.55, color, false)
		var result: Dictionary = plan.results[zone.id]
		var text := "%02d  " % zone.id
		if zone.mode == "exclude":
			text += tr("排除")
		elif not result.blocked.is_empty():
			text += tr("受限")
		else:
			text += tr("空地" if result.kind == "" else Rules.KINDS[result.kind])
			if zone.mode in ["chance", "weighted"]:
				text += "  %d%%" % zone.chance
		if zone.locked >= 0:
			text += tr(" · 锁")
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 18
		for offset in [Vector2(-w * 0.5, -span.y - 23), Vector2(-w * 0.5, span.y - 3),
				Vector2(-span.x - w, -13), Vector2(span.x, -13)]:
			var box := Rect2(at + offset, Vector2(w, 26))
			if box.position.y < 0 or box.end.y > size.y or box.position.x < 0 or box.end.x > _panel.position.x:
				continue
			if _tags.any(func(entry): return entry.box.grow(2).intersects(box)):
				continue
			_tags.append({"box": box, "color": color, "text": text, "index": i})
			break
	for entry in _tags:
		var edge: Color = entry.color if entry.index == selected else Palette.LINE
		draw_style_box(Palette.box(Palette.INK, 0, 0, 6, edge), entry.box)
		draw_string(font, entry.box.position + Vector2(9, 18), entry.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, entry.color)
	if plan.valley and _show_animals:
		_map.draw_ranges(self, _pixel, _island.valley_region.wildlife.survey.groups, _tags)
	if _start.is_finite() and absf(_end.x - _start.x) > 1 and absf(_end.y - _start.y) > 1:
		_ring((_start + _end) * 0.5, (_end - _start).abs() * 0.5, Palette.TEXT, true)
