extends Control

## All coordinates here are relative to the gel's current half-extents, as in expression().
const UI := preload("res://scripts/ui/gm_theme.gd")
const EYE := Vector2(0.285, 0.235)
const FRAME_HEIGHT := 2.92
const Chamber := preload("res://scripts/slime_forms/culture_chamber.gd")
const Draft := preload("res://scripts/slime_forms/slime_editor_draft.gd")
const CHAMBER_HEIGHT := 3.56

const STROKES := {"both": "Paired stroke", "alternate": "Alternate strokes", "left": "Left paddle",
	"right": "Right paddle", "down": "Paddle down", "": "Stop paddling"}
const Gel := Chamber.Experiment
var _stroke_panel := VBoxContainer.new()
var _genes := VBoxContainer.new()
var _strokes := {}
var _panel := PanelContainer.new()
var _dna := {}
var _placement := 1
var _fields := {}
var _mirror := Button.new()
var _pulse := Button.new()
var _inspect := CheckButton.new()
var _binding: RefCounted
var _draft_state: Draft
var _player: Node3D
var _body: Node3D
var _camera: Camera3D
var _follow: Camera3D
var _radius := 0.0
var _side := 0
var _grab := Vector2.ZERO
var _apply := Button.new()
var _hint := Label.new()
var _mode := Button.new()
var _reset := Button.new()
var _chamber: Chamber
var _orbit := Vector2.ZERO
var _turn := Vector3.ZERO
var _zoom := 1.0
var _drag := MOUSE_BUTTON_NONE
var _last := Vector2.ZERO

var draft: Vector2:
	get:
		return _draft_state.eye_offset if _draft_state else Vector2.ZERO
	set(value):
		if _draft_state:
			_draft_state.eye_offset = value


func setup(player: Node3D) -> void:
	_player = player
	hide()
	size = Vector2(1280, 720)
	theme = UI.build(20)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hint.position = Vector2(394, 34)
	_hint.size = Vector2(492, 50)
	_hint.add_theme_stylebox_override("normal", UI.frame(12, 4, true))
	_hint.add_theme_color_override("font_color", UI.TEXT)
	add_child(_hint)
	_mode.pressed.connect(_switch_mode)
	_reset.pressed.connect(_reset_view)
	_apply.add_theme_stylebox_override("normal", UI.box(UI.GOLD, 12, 6, 6))
	_apply.add_theme_color_override("font_color", UI.INK)
	_apply.pressed.connect(_confirm)
	var left := 392
	for button: Button in [_mode, _reset, _apply]:
		button.position = Vector2(left, 618)
		button.size = Vector2(156, 52)
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		add_child(button)
		left += 170
	_build_panel()


func _build_panel() -> void:
	_panel.position = Vector2(992, 90)
	_panel.custom_minimum_size.x = 264
	_panel.theme = UI.build(16)
	_panel.add_theme_stylebox_override("panel", UI.frame(12, 10, true))
	add_child(_panel)
	var column := VBoxContainer.new()
	_panel.add_child(column)
	var switch := Button.new()
	switch.text = "Ventral paddles"
	switch.pressed.connect(grow_paddles)
	column.add_child(switch)
	column.add_child(_genes)
	column.add_child(_stroke_panel)
	_stroke_panel.hide()
	for command in STROKES:
		var action := Button.new()
		action.text = STROKES[command]
		action.toggle_mode = true
		action.pressed.connect(stroke.bind(command))
		_strokes[command] = action
		_stroke_panel.add_child(action)
	var list := _genes
	var labels := ["Length", "Diameter", "Gel hardness", "Tissue fraction", "Fiber angle", "Contraction"]
	for key in Gel.LIMITS:
		var row := HBoxContainer.new()
		list.add_child(row)
		var label := Label.new()
		label.text = labels[_fields.size()]
		label.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(label)
		var field := SpinBox.new()
		var bounds: Vector3 = Gel.LIMITS[key]
		field.min_value = snappedf(bounds.x, 0.001)
		field.max_value = snappedf(bounds.y, 0.001)
		field.step = snappedf(bounds.z, 0.001)
		field.value_changed.connect(_change_gene.bind(key))
		row.add_child(field)
		_fields[key] = field
	_inspect.text = "Show tissue"
	_inspect.toggled.connect(_highlight)
	list.add_child(_inspect)
	_mirror.pressed.connect(_flip)
	list.add_child(_mirror)
	_pulse.text = "Contract"
	_pulse.pressed.connect(pulse)
	list.add_child(_pulse)
	list = column
	for pair in [["Regrow", grow], ["Restore DNA", _restore], ["Body only", _replace.bind({}, false)],
			["Original preview", _replace.bind({}, true)]]:
		var button := Button.new()
		button.text = pair[0]
		button.pressed.connect(pair[1])
		list.add_child(button)


func _change_gene(value: float, key: String) -> void:
	if _chamber:
		_dna[key] = snappedf(value, 0.001)


func _load_defaults() -> void:
	_dna = Gel.DEFAULT.duplicate()
	_placement = 1
	for key in _fields:
		_fields[key].set_value_no_signal(_dna[key])


func _restore() -> void:
	_load_defaults()
	grow()


func _flip() -> void:
	_placement *= -1
	if not grow():
		_placement *= -1


func grow_paddles() -> bool:
	return _replace({}, false, true)


func stroke(command: String) -> void:
	if _chamber and _chamber.gel is Chamber.Paddles and STROKES.has(command):
		_chamber.gel.stroke(command)
		for key in _strokes:
			_strokes[key].set_pressed_no_signal(key == command)


func grow() -> bool:
	return _replace(_dna, false)


func pulse() -> void:
	if _chamber and not _pulse.disabled:
		_chamber.pulse_left = 0.65


func _highlight(enabled: bool) -> void:
	if is_instance_valid(_body):
		_body.body_surface_material().set_shader_parameter("inspect_tissue", enabled and not _pulse.disabled)


func _replace(design: Dictionary, compare: bool, paired := false) -> bool:
	if not _chamber or not _bound():
		return false
	if not _chamber.replace(design, _placement, compare, paired):
		_hint.text = "Growth failed. Check DNA and engine."
		return false
	var skin := _body.get_node_or_null("GelSkin")
	if skin:
		skin.chamber = _chamber.gel
	_drag = MOUSE_BUTTON_NONE
	_turn = Vector3.ZERO
	_hint.text = "Left: poke    Right: turn    Middle: orbit    Wheel: zoom"
	_hint.autowrap_mode = TextServer.AUTOWRAP_OFF if paired or design.is_empty() else TextServer.AUTOWRAP_WORD_SMART
	if not paired and not design.is_empty():
		_hint.text = "Poke with left click\nTurn with right click\nOrbit with middle click\nZoom with wheel"
	_hint.position = Vector2(312, 34) if paired or design.is_empty() else Vector2(22, 265)
	_hint.size = Vector2(656, 50) if paired or design.is_empty() else Vector2(270, 150)
	_pulse.disabled = paired or design.is_empty()
	_genes.visible = not paired
	_stroke_panel.visible = paired
	if paired:
		stroke("")
	_mirror.text = "Move tissue left" if _placement == 1 else "Move tissue right"
	_highlight(_inspect.button_pressed)
	return true


func _bound() -> bool:
	return is_instance_valid(_body) and _body == _player.body and _player.form_id == "primitive" \
			and _binding and _binding.valid(_player) and _binding.entity == _player.entity \
			and _player._entities.alive(_player.entity) \
			and _draft_state.entity == _player.entity and _draft_state.body_generation == _player.action_epoch


func open() -> bool:
	if visible or not _player.station.can_confirm() or _player.form_id != "primitive":
		return false
	_body = _player.body
	_binding = _player.Objects.lookup(_body)
	_hint.autowrap_mode = TextServer.AUTOWRAP_OFF
	_hint.size.y = 50
	_genes.show()
	_stroke_panel.hide()
	_panel.show()
	_load_defaults()
	_pulse.disabled = true
	_mirror.text = "Move tissue left"
	_inspect.set_pressed_no_signal(true)
	_draft_state = Draft.new()
	_draft_state.begin(_body, _player.action_epoch, _player.entity, _player.eye_offset)
	_follow = get_viewport().get_camera_3d()
	_radius = _player.body_radius("primitive", _player.volume_ratio)
	_camera = Camera3D.new()
	var focus := CameraAttributesPractical.new()
	focus.dof_blur_far_enabled = true
	focus.dof_blur_far_distance = _radius * 2.7
	focus.dof_blur_far_transition = 0.6
	focus.dof_blur_amount = 0.5
	_camera.attributes = focus
	add_child(_camera)
	_camera.make_current()
	_chamber = Chamber.new()
	add_child(_chamber)
	_chamber.setup(_body, _player.station._core.global_position, _radius)
	var skin := _body.get_node_or_null("GelSkin")
	if skin:
		skin.station_center = _chamber.global_position
		skin.chamber = _chamber.gel
	_player.station.show_editor(_radius, true)
	_hint.text = "Left: poke    Right: turn    Middle: orbit    Wheel: zoom"
	_hint.position.y = 34
	_hint.position.x = 312
	_hint.size.x = 656
	_mode.text = "Adjust eyes"
	_reset.text = "Reset view"
	_apply.text = "Leave"
	_reset_view()
	show()
	_preview(_player.eye_offset)
	return true


func _switch_mode() -> void:
	if not _chamber:
		_cancel()
		return
	_remove_chamber()
	_player.station.show_editor(_radius)
	_hint.text = "Drag either eye to move the pair"
	_hint.autowrap_mode = TextServer.AUTOWRAP_OFF
	_hint.size.y = 50
	_hint.position.y = 34
	_hint.position.x = 394
	_hint.size.x = 492
	_mode.text = "Cancel"
	_reset.text = "Reset"
	_apply.text = "Apply changes"
	_camera.global_transform = Transform3D(Basis.IDENTITY,
			_player.station._core.global_position + Vector3.BACK * (_radius * 1.6))
	fit_camera()


func _remove_chamber() -> void:
	_panel.hide()
	_highlight(false)
	_dna = {}
	_drag = MOUSE_BUTTON_NONE
	if is_instance_valid(_body):
		var skin := _body.get_node_or_null("GelSkin")
		if skin:
			skin.chamber = null
	if _chamber:
		_chamber.free()
		_chamber = null


func _reset_view() -> void:
	if not _chamber:
		_preview(Vector2.ZERO)
		return
	_zoom = 1.0
	_orbit = Vector2.ZERO
	_turn = Vector3.ZERO
	_drag = MOUSE_BUTTON_NONE
	if _chamber.gel is Gel:
		_chamber.gel.orientation = Basis.IDENTITY
		_chamber.gel.release()
	else:
		_chamber.gel.reset()
	fit_camera()


func fit_camera() -> void:
	if _camera:
		# Match the letterboxed menu even on tall windows.
		var fit: float = get_viewport_rect().size.y / (size.y * get_parent().scale.y)
		var frame := CHAMBER_HEIGHT / _zoom if _chamber else FRAME_HEIGHT
		_camera.set_orthogonal(_radius * frame * fit, 0.02, 100.0)
		if _chamber:
			var axes := Basis(Vector3.UP, _orbit.x) * Basis(Vector3.RIGHT, _orbit.y)
			_camera.global_transform = Transform3D(axes, _chamber.global_position + axes.z * _radius * 2.45)


func finish() -> void:
	if not visible:
		return
	hide()
	_side = 0
	_remove_chamber()
	if is_instance_valid(_body):
		var skin := _body.get_node_or_null("GelSkin")
		if skin:
			skin.station_center = Vector3.INF
		_preview(_player.eye_offset)
	_player.station.show_editor(0.0)
	if is_instance_valid(_follow) and _follow.is_inside_tree():
		_follow.make_current()
	_camera.queue_free()
	_camera = null
	_body = null
	_binding = null
	_draft_state = null


func _preview(value: Vector2) -> void:
	draft = value.clamp(_player.EYE_MIN, _player.EYE_MAX)
	if is_instance_valid(_body):
		_body.body_surface_material().set_shader_parameter("eye_offset", draft)


func _confirm() -> void:
	if not visible or not _draft_state:
		return
	var reason: String = _player.commit_editor_draft(_body, _draft_state)
	if reason.is_empty():
		_cancel()
	else:
		_hint.text = reason


func _cancel() -> void:
	get_parent().close_game_menu()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("close_menu"):
		_cancel()
		get_viewport().set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouse:
		return
	if _chamber:
		_chamber_input(event)
		return
	var extent := Vector2.ONE * _radius
	if _body.has_node("GelSkin"):
		var axes: Vector3 = _body.body_surface_material().get_shader_parameter("face_extent")
		extent = Vector2(axes.x, axes.y)
	var scale_xy: Vector2 = extent * get_viewport_rect().size.y / (_camera.size * get_parent().scale.y)
	var point: Vector2 = (event.position - size * 0.5) / scale_xy
	point.y = -point.y
	var side := 1 if point.x >= 0.0 else -1
	var delta := Vector2(absf(point.x), point.y) - EYE - draft
	var over_eye := (delta / Vector2(0.125, 0.16)).length_squared() <= 1.0
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_side = side if event.pressed and over_eye else 0
		_grab = delta
	elif event is InputEventMouseMotion and _side != 0:
		_preview(Vector2(point.x * _side, point.y) - _grab - EYE)
	mouse_default_cursor_shape = CURSOR_DRAG if over_eye or _side != 0 else CURSOR_ARROW


func _chamber_input(event: InputEventMouse) -> void:
	var gel := _chamber.gel
	if event is InputEventMouseButton:
		if not event.pressed:
			if event.button_index == MOUSE_BUTTON_LEFT:
				gel.release()
			if event.button_index == _drag:
				_drag = MOUSE_BUTTON_NONE
			return
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				var factor := 1.13 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.13
				_zoom = clampf(_zoom * factor, 0.72, 2.4)
				fit_camera()
			MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
				if gel.reach == 0.0:
					_drag = event.button_index
					_last = event.position
					_turn = Vector3.ZERO
			MOUSE_BUTTON_LEFT:
				if _drag == MOUSE_BUTTON_NONE:
					var screen := get_global_transform_with_canvas() * event.position
					var ray := _chamber.to_local(_camera.project_ray_origin(screen))
					if gel.press(ray, _camera.project_ray_normal(screen)):
						_turn = Vector3.ZERO
	elif event is InputEventMouseMotion and _drag != MOUSE_BUTTON_NONE:
		var motion := (event.position - _last) * (PI / 460.0)
		_last = event.position
		if _drag == MOUSE_BUTTON_MIDDLE:
			_orbit.x -= motion.x
			_orbit.y = clampf(_orbit.y - motion.y, -0.4, 0.4)
			fit_camera()
		else:
			var angle := _camera.global_basis * Vector3(motion.y, motion.x, 0.0)
			_rotate_gel(angle)
			_turn = (angle * 6.0).limit_length(1.6)


func _rotate_gel(angle: Vector3) -> void:
	if not angle.is_zero_approx():
		var rotation := Basis(angle.normalized(), angle.length())
		_chamber.gel.orientation = (rotation * _chamber.gel.orientation).orthonormalized()


func _physics_process(delta: float) -> void:
	if _chamber and not _bound():
		_cancel()
		return
	if _chamber and not _turn.is_zero_approx():
		if _drag == MOUSE_BUTTON_NONE:
			_rotate_gel(_turn * delta)
		_turn *= exp(-6.0 * delta)
