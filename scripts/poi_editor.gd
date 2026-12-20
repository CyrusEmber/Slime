extends Control

## F7. The editor projects onto the island's water plane, in world metres.
const Rules = preload("res://scripts/gen/poi_regions.gd")
const KingdomTour = preload("res://scripts/kingdom_tour.gd")
const Palette = preload("res://scripts/gm_theme.gd")
const COLORS := {"fixed": Palette.MINT, "chance": Color("ffd48c"), "weighted": Palette.BLUE,
		"gradient": Color("c7eb8b"), "exclude": Color("ffa190")}
const WIDTH := 315

var plan: Rules
var selected := -1
var _island: Node3D
var _camera: Camera3D
var _previous: Transform3D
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
var _dragging_slider := false
var _tags: Array[Dictionary] = []


func setup(island: Node3D) -> void:
	_island = island
	plan = island.pcg_plan
	_camera = island.camera
	hide()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	resized.connect(_layout)
	theme = Palette.build(15)
	_panel.add_theme_stylebox_override("panel", Palette.box(Palette.PANEL, 15, 15, 14, Palette.LINE))
	add_child(_panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(scroll)
	_fields.size_flags_horizontal = SIZE_EXPAND_FILL
	_fields.add_theme_constant_override("separation", 9)
	scroll.add_child(_fields)
	add_child(_status)
	_status.add_theme_stylebox_override("normal", Palette.box(Palette.PANEL, 14, 9, 10))
	_status.add_theme_color_override("font_color", Palette.TEXT)
	# Keep the standard review cameras clean for off-screen capture tools.
	if get_tree().current_scene in [island, island.get_parent()]:
		_opener = HBoxContainer.new()
		get_parent().add_child(_opener)
		_opener.theme = theme
		_opener.position = Vector2(18, 18)
		_button(_opener, "P   区域编辑", toggle)
		_button(_opener, "F7   开始试玩", start_play)


func start_play() -> void:
	_island.switch_pcg(plan, true)


func handle_key(key: Key) -> bool:
	if _tour and _tour.visible:
		if key in [KEY_P, KEY_ESCAPE]:
			_exit_tour()
			return true
		if key in [KEY_1, KEY_2, KEY_3, KEY_4]:
			_exit_tour(false)
			return false
		return _tour.handle_key(key)
	if key == KEY_P or (visible and key == KEY_ESCAPE):
		toggle()
		return true
	if not visible:
		return false
	if key == KEY_N:
		_reroll()
		return true
	if key in [KEY_1, KEY_2, KEY_3, KEY_4]:
		toggle()
	return false


func toggle() -> void:
	visible = not visible
	if _opener:
		_opener.visible = not visible
	_start = Vector2.INF
	_reshape = false
	if visible:
		_previous = _camera.transform
		_layout()
		_controls()
	else:
		_camera.transform = _previous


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
	if distance > 132.0:
		target.x = -26.0 + (size.x - usable) * 42.5 / usable
	if plan.regions.any(func(zone): return zone.get("full_size", false)):
		distance = maxf(60.0, 60.0 * size.y / usable) / tangent
		target = Vector3(-35.0 + (size.x - usable) * distance * tangent / size.y, 0, -12)
	_camera.look_at_from_position(target + Vector3.UP * distance, target, Vector3.FORWARD)
	queue_redraw()


func _world(pixel: Vector2) -> Vector2:
	var hit: Vector3 = Plane(Vector3.UP, 0).intersects_ray(
			_camera.project_ray_origin(pixel), _camera.project_ray_normal(pixel))
	return Vector2(hit.x, hit.z)


func _pixel(at: Vector2) -> Vector2:
	return _camera.unproject_position(Vector3(at.x, 0, at.y))


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and _start.is_finite():
		_end = event.position
		queue_redraw()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if event.pressed:
			_start = event.position
			_end = _start
		elif _start.is_finite():
			var start := _start
			_start = Vector2.INF
			_finish(start, event.position)
			queue_redraw()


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
			_message("已达到 %d 个区域" % Rules.LIMIT)
			return
		selected = index
	_refresh()


func _select(index: int) -> void:
	selected = index
	_reshape = false
	_controls()
	queue_redraw()


func _refresh(message := "") -> void:
	selected = clampi(selected, 0, plan.regions.size() - 1) if not plan.regions.is_empty() else -1
	_island.inspection_props.preview_regions(plan)
	_controls()
	if not message.is_empty():
		_message(message)
	queue_redraw()


func _message(text: String) -> void:
	_status.text = text
	_status.reset_size()


func _reroll() -> void:
	if selected >= 0:
		var zone := plan.regions[selected]
		if zone.locked < 0 and zone.mode != "exclude":
			plan.reroll(zone)
			_refresh("已重抽 %02d 区　·　其余区域保留原种子" % zone.id)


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
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _options(parent: Node, names: Array, index: int, action: Callable, disabled := false) -> void:
	var choice := OptionButton.new()
	choice.size_flags_horizontal = SIZE_EXPAND_FILL
	for title in names:
		choice.add_item(title)
	choice.select(index)
	choice.disabled = disabled
	choice.item_selected.connect(action)
	parent.add_child(choice)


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
	# Preserve keyboard focus and the mouse grab. A drag may emit its first value before drag_started.
	_island.inspection_props.preview_regions(plan)
	_describe(zone)
	queue_redraw()


func _controls() -> void:
	_dragging_slider = false
	for child in _fields.get_children():
		_fields.remove_child(child)
		child.queue_free()
	var row := _row()
	var title := _label(row, "区域编辑", Palette.TEXT)
	Palette.heading(title, 21)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	_button(row, "P  返回", toggle)
	_button(_fields, "F7   开始试玩", start_play)
	row = _row()
	_label(row, "种子   %d" % plan.world_seed, Palette.BLUE).size_flags_horizontal = SIZE_EXPAND_FILL
	_button(row, "换种子", func():
		plan.world_seed = (plan.world_seed + 1) % 2147483648
		_refresh())
	_fields.add_child(HSeparator.new())
	_message("拖动圈选新区域　·　单击选中　·　P 返回")
	if selected >= 0:
		_zone_controls(plan.regions[selected])
	else:
		_label(_fields, "在岛上拖动，添加第一个区域")
	_fields.add_child(HSeparator.new())
	row = _row()
	_button(row, "恢复示例", func():
		if plan.read_file(Rules.WORLD):
			selected = 0
			_reshape = false
			_refresh("已恢复示例，未覆盖本地草稿"))
	_button(row, "保存草稿", func():
		_message("已保存本地草稿" if plan.save_file(Rules.DRAFT) else "写入草稿失败")
	).theme_type_variation = "Primary"
	_button(row, "载入草稿", func():
		if plan.read_file(Rules.DRAFT):
			selected = 0
			_refresh("已载入本地草稿")
		else:
			_message("没有可用草稿"))
	_label(_fields, "F7 试玩当前布局　·　重开项目恢复王国地图")


func _zone_controls(zone: Dictionary) -> void:
	var names := plan.regions.map(func(z): return "%02d　%s · %s" % [z.id, Rules.MODES[z.mode], Rules.KINDS[z.kind]])
	_options(_fields, names, selected, _select)
	var locked: bool = zone.locked >= 0
	var row := _row()
	_label(row, "规　则")
	_options(row, Rules.MODES.values(), Rules.MODES.keys().find(zone.mode), func(i: int):
		zone.mode = Rules.MODES.keys()[i]
		var kinds := Rules.choices(zone.mode)
		if zone.kind not in kinds or zone.mode == "exclude":
			zone.kind = "all" if zone.mode == "exclude" else kinds[0]
		if zone.other == zone.kind:
			zone.other = "rocks" if zone.kind == "grove" else "grove"
		_refresh(), locked)
	_kind(zone, "kind", Rules.choices(zone.mode), locked)
	if zone.mode == "weighted":
		var others := Rules.choices(zone.mode)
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
	_describe(zone)
	var span := Rules.radii(zone) * 2
	_label(_fields, "%.1f × %.1f 米　·　%s" % [span.x, span.y,
			"已锁定" if locked else "优先排除" if zone.mode == "exclude" else "可编辑"])
	row = _row()
	_button(row, "解锁" if locked else "锁定", func():
		plan.lock(zone)
		_reshape = false
		_refresh())
	_button(row, "N  重抽", _reroll, locked or zone.mode == "exclude")
	var kingdom: bool = plan.results[zone.id].kind == "kingdom" and plan.results[zone.id].count == 1
	var focus := _button(row, "分区近看" if kingdom else "近看", _focus)
	if kingdom:
		focus.theme_type_variation = "Primary"
	row = _row()
	_button(row, "取消重画" if _reshape else "重画范围", func():
		_reshape = not _reshape
		_controls(), locked)
	_button(row, "删除区域", func():
		plan.regions.remove_at(selected)
		_reshape = false
		_refresh(), locked)
	if _reshape:
		_message("拖动重新圈选 %02d 区" % zone.id)


func _describe(zone: Dictionary) -> void:
	var result: Dictionary = plan.results[zone.id]
	if zone.mode == "weighted":
		var a: float = zone.chance * zone.weight * 0.01
		_odds_label.text = "A %.2f%%　B %.2f%%　空地 %d%%" % [a, zone.chance - a, 100 - zone.chance]
	var status: String = "本次为空地" if result.kind == "" else "已生成 " + Rules.KINDS[result.kind]
	if zone.mode == "exclude":
		status = "排除范围内的" + Rules.KINDS[zone.kind] + "内容"
	elif result.blocked != "":
		status = result.blocked
	elif zone.mode in ["chance", "weighted"]:
		status += "　·　抽签 %d / 100" % result.draw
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
			text += "排除"
		elif not result.blocked.is_empty():
			text += "受限"
		else:
			text += "空地" if result.kind == "" else Rules.KINDS[result.kind]
			if zone.mode in ["chance", "weighted"]:
				text += "  %d%%" % zone.chance
		if zone.locked >= 0:
			text += " · 锁"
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
	if _start.is_finite() and absf(_end.x - _start.x) > 1 and absf(_end.y - _start.y) > 1:
		_ring((_start + _end) * 0.5, (_end - _start).abs() * 0.5, Palette.TEXT, true)
