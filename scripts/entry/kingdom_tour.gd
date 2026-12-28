extends Control

## Reuse the F6 camera. All targets and eye points are in the scale model's space.
signal back

const Kingdom = preload("res://scripts/gen/kingdom.gd")
const PropLod = preload("res://scripts/environment/prop_lod.gd")
const Palette = preload("res://scripts/ui/gm_theme.gd")
# On the ground floor the curtain wall screens the rest of the island.
# Retain the full frustum wherever the gateway could still enter the picture.
const LOWER_WARD := AABB(Vector3(-18, 0, -3.75), Vector3(36, 2.82, 11))
const MODEL_BOUNDS := AABB(Vector3(-26, -9, -21), Vector3(52, 35, 43))
const GATE_OPENING := AABB(Vector3(-1.6, 0, 8), Vector3(3.2, 4.2, 2.2))
const VIEWS := {
	"总览": {
		"全城鸟瞰": [Vector3(27, 35.9, 68.4), Vector3(0, 5.1, 0), 35],
		"进城大道": [Vector3(-5, 6.5, 44), Vector3(0, 7.1, -1)],
		"市集街景": [Vector3(0.16, 2.38, 8.16), Vector3(-0.36, 1.56, -2.12), 65],
		"晾衣巷": [Vector3(-9.51, 1.68, 3.69), Vector3(-14.33, 1.31, 4.11), 65],
	},
	"城外": {
		"城外全景": [Vector3(5.1, 26, 49), Vector3(0, 2.4, 13), 36],
		"农田": [Vector3(-21.6, 10.92, 24.97), Vector3(-14.53, 1.09, 15.17)],
		"风车": [Vector3(-18.24, 7.33, 30.71), Vector3(-10.84, 4.82, 13.52)],
		"墓园": [Vector3(10.73, 6.96, 24.13), Vector3(15.01, 1.23, 14.28)],
		"难民营": [Vector3(7.55, 7.93, 25.56), Vector3(6.87, 0.84, 14.52)],
		"废弃哨塔": [Vector3(24.68, 7.83, 23.42), Vector3(20.55, 2.47, 12.53)],
	},
	"外城区": {
		"外城全景": [Vector3(1.04, 35.73, 13.14), Vector3(0, 1.44, 2.015), 36],
		"城门": [Vector3(1.26, 5.11, 29.78), Vector3(0, 4.72, 8.68)],
		"集市": [Vector3(0, 9.83, 8.21), Vector3(0, 1.16, 2.42)],
		"酒馆": [Vector3(-9.61, 2.42, 8.28), Vector3(-9.04, 1.42, 5.4), 62],
		"贫民窟": [Vector3(-8, 3.51, 8.41), Vector3(-10.97, 1.62, 3.69), 46],
		"牲畜市场": [Vector3(6.61, 4.43, 8.52), Vector3(10.26, 0.55, 6.14), 51],
		"手工作坊": [Vector3(9.72, 3.07, 5.87), Vector3(8.19, 1.73, -0.01), 44],
		"仓库": [Vector3(12.23, 6.59, 9.48), Vector3(15.63, 3, 0.41)],
	},
	"内城区": {
		"内城全景": [Vector3(9.44, 26.69, 33.9), Vector3(0, 10.85, -10.5)],
		"教堂": [Vector3(-8.17, 10.57, 5.61), Vector3(-12.99, 7.4, -10.74)],
		"钟楼": [Vector3(-21.95, 12.1, 6), Vector3(-17.51, 10.17, -10.38)],
		"骑士团": [Vector3(11.19, 12.9, 1.31), Vector3(12.91, 5.2, -7.55), 46],
		"贵族宅邸": [Vector3(16.11, 12.69, -7.03), Vector3(14.51, 7.61, -12.99), 62],
		"王宫": [Vector3(-3.08, 18.91, 24.14), Vector3(0, 12.1, -12.45)],
	},
	"地下": {
		"地下剖面": [Vector3(12.6, 44.04, 45.39), Vector3(0, 0.42, -0.3)],
		"排水渠": [Vector3(0.57, 5.37, 12.28), Vector3(0, 2.42, -4.14)],
		"地窖": [Vector3(-8.35, 8.57, 16.83), Vector3(-12.53, 1.47, 6.36)],
		"地牢": [Vector3(-9.84, 6.1, 0.62), Vector3(-11.89, 2.48, -8.74)],
		"古代遗迹": [Vector3(9.33, 9.37, 14.54), Vector3(10.64, 4.13, -3.51)],
	},
}

var _city: Kingdom
var _props: PropLod
var _camera: Camera3D
var _prior: Transform3D
var _fov: float
var _far: float
var _area := 0
var _site := 0
var _target: Vector3
var _yaw := 0.0
var _pitch := 0.0
var _distance := 0.0
var _lens_fov := 0.0
var _buttons: Array[Button] = []
var _sites := OptionButton.new()
var _dragging := false


func _ready() -> void:
	hide()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	theme = Palette.build(15)
	var top := _bar(PRESET_TOP_LEFT, Vector2(16, 16))
	_button(top, "{key.toggle_regions}  区域编辑", back.emit)
	var title := Label.new()
	title.text = "王国城市"
	Palette.title(title, 18)
	top.add_child(title)
	var hint := Label.new()
	hint.text = "{key.orbit_tour}旋转   ·   {key.zoom_in} / {key.zoom_out}缩放   ·   {key.previous_stop} {key.next_stop} 切换地点"
	top.add_child(hint)
	var row := _bar(PRESET_CENTER_BOTTOM, Vector2(0, -16))
	for area in VIEWS:
		var choice := _button(row, area, show_site.bind(_buttons.size(), 0))
		_buttons.append(choice)
	row.add_child(VSeparator.new())
	_button(row, "‹", _step.bind(-1))
	_sites.custom_minimum_size.x = 130
	_sites.focus_mode = FOCUS_NONE
	row.add_child(_sites)
	_sites.item_selected.connect(func(index: int): show_site(_area, index))
	_button(row, "›", _step.bind(1))
	_button(row, "复位", func(): show_site(_area, _site))
	resized.connect(_orient)


func _bar(alignment: LayoutPreset, shift: Vector2) -> HBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Palette.frame(11, 9, true))
	add_child(panel)
	panel.set_anchors_and_offsets_preset(alignment)
	if alignment == PRESET_CENTER_BOTTOM:
		panel.grow_horizontal = GROW_DIRECTION_BOTH
		panel.grow_vertical = GROW_DIRECTION_BEGIN
	panel.position += shift
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 9)
	panel.add_child(row)
	return row


func _button(row: HBoxContainer, caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.pressed.connect(action)
	button.focus_mode = FOCUS_NONE
	button.flat = true
	row.add_child(button)
	return button


func open(city: Kingdom, camera: Camera3D, props: PropLod) -> void:
	_city = city
	_props = props
	_camera = camera
	_prior = camera.transform
	_fov = camera.fov
	_far = camera.far
	show()
	show_site(0, 0)


func close() -> void:
	_props.inspection_planes = []
	_city.cutaway(false)
	_camera.fov = _fov
	_camera.far = _far
	_camera.transform = _prior
	_dragging = false
	hide()
	_city = null
	_props = null


func show_site(area: int, site: int) -> void:
	_area = area
	_site = site
	var district: String = VIEWS.keys()[area]
	var views: Dictionary = VIEWS[district]
	for i in _buttons.size():
		_buttons[i].flat = i != area
		_buttons[i].theme_type_variation = "Primary" if i == area else ""
	_sites.clear()
	for label in views:
		_sites.add_item(label)
	_sites.select(site)
	_city.cutaway(district == "地下")
	var pair: Array = views.values()[site]
	_camera.fov = pair[2] if pair.size() == 3 else 39
	_lens_fov = _camera.fov if views.keys()[site] == "酒馆" else 0.0
	_target = pair[1]
	var offset: Vector3 = pair[0] - _target
	_yaw = atan2(offset.x, offset.z)
	_distance = offset.length()
	_pitch = asin(offset.y / _distance)
	_orient()


func _orient() -> void:
	if not visible or not _city or size.x <= 0:
		return
	var offset := Vector3(0, sin(_pitch), cos(_pitch)).rotated(Vector3.UP, _yaw)
	var fit := maxf(1, size.y * 1.7 / size.x)
	# The inn table backs onto the curtain wall. Fit narrow screens and zoom
	# through the lens so neither operation pushes the eye through the wall.
	if _lens_fov > 0.0:
		_camera.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(_lens_fov) * 0.5) * fit))
		fit = 1.0
	var eye := _target + offset * _distance * fit
	_camera.look_at_from_position(_city.to_global(eye), _city.to_global(_target))
	_clip_view(eye, -offset)


func _clip_view(eye: Vector3, forward: Vector3) -> void:
	_camera.far = _far
	_props.inspection_planes = []
	if VIEWS.keys()[_area] == "地下" or not LOWER_WARD.has_point(eye):
		return
	var along := forward.dot(eye)
	if along <= 0.0:
		return
	# In camera space a point fits horizontally when depth >= abs(x) * projection.x.x.
	# Keep the island until the entire arch is outside one side of the view or behind us.
	var side := forward.cross(Vector3.UP).normalized() * _camera.get_camera_projection().x.x
	for normal: Vector3 in [forward, forward + side, forward - side]:
		if normal.dot(GATE_OPENING.get_support(normal) - eye) < 0.0:
			var depth := forward.dot(MODEL_BOUNDS.get_support(forward)) - along
			_camera.far = minf(_far, depth * _city.scale.x)
			return
	# The full horizon stays visible through the gate. Only island props are
	# clipped by the two vertical planes from the eye through the jambs.
	if forward.z > 0.0:
		var gap := GATE_OPENING.get_center() - eye
		var planes: Array[Plane] = []
		for sign_x: int in [-1, 1]:
			var normal := Vector3(sign_x * gap.z, 0, -sign_x * gap.x - GATE_OPENING.size.x * 0.5)
			planes.append(Plane((_city.global_basis * normal).normalized(), _city.to_global(eye)))
		_props.inspection_planes = planes


func _step(direction: int) -> void:
	var area := _area
	var site := _site + direction
	if site < 0:
		area = posmod(area - 1, VIEWS.size())
		site = VIEWS.values()[area].size() - 1
	elif site >= _sites.item_count:
		area = (area + 1) % VIEWS.size()
		site = 0
	show_site(area, site)


func handle_key(key: Key) -> bool:
	var keys := preload("res://scripts/core/player_bindings.gd").active
	if key in [keys.previous_stop, keys.next_stop]:
		_step(-1 if key == keys.previous_stop else 1)
		return true
	return false


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.is_action("orbit_tour"):
			_dragging = event.pressed
		if event.is_action_pressed("zoom_in") or event.is_action_pressed("zoom_out"):
			var factor := 0.88 if event.is_action_pressed("zoom_in") else 1.14
			if _lens_fov > 0.0:
				_lens_fov = clampf(_lens_fov * factor, 30.0, 90.0)
			else:
				_distance = clampf(_distance * factor, 3.0, 115.0)
			_orient()
	elif _dragging and event is InputEventMouseMotion:
		_yaw -= event.relative.x * 0.007
		_pitch = clampf(_pitch + event.relative.y * 0.006, 0.075, 1.5)
		_orient()
