extends "res://tests/test_phase_three.gd"

var _menu: CanvasLayer
var _state: Node3D
var _bag: Node3D


func _select(id: String) -> void:
	if not _menu.visible:
		await _press(&"cargo_collect")
	_check("open_" + id, _menu.visible)
	var tab: Control = _menu._leave if id.is_empty() else _menu._tabs[id]
	var hover := InputEventMouseMotion.new()
	hover.position = tab.get_global_transform_with_canvas() * (tab.size * 0.5)
	hover.global_position = hover.position
	root.push_input(hover, true)
	await process_frame
	_check("hover_" + id, _menu.selected == id)


func _change(id: String, after: float) -> void:
	await _select(id)
	await _press(&"cargo_collect")
	_check("changed_" + id, not _menu.visible and _state.form_id == id
			and is_equal_approx(_state.volume_ratio, after))
	await _ticks(18)


func _give(kind: String) -> void:
	_check("carry_" + kind, _bag.collect_item(_bag.add_item(kind, _state.checkpoint)))


func _drag_eye(side: int) -> void:
	var editor: Control = _menu.editor
	var start := Vector2(640 + side * 70, 302)
	var events := [InputEventMouseButton.new(), InputEventMouseMotion.new(), InputEventMouseButton.new()]
	for i in events.size():
		var event: InputEventMouse = events[i]
		if event is InputEventMouseButton:
			event.button_index = MOUSE_BUTTON_LEFT
			event.pressed = i == 0
		var at := start if i == 0 else start + Vector2(side * 65, -68)
		event.position = editor.get_global_transform_with_canvas() * at
		event.global_position = event.position
		root.push_input(event, true)


func _pointer(editor: Control, at: Vector2, button := MOUSE_BUTTON_NONE, down := true) -> void:
	var event: InputEventMouse
	if button == MOUSE_BUTTON_NONE:
		event = InputEventMouseMotion.new()
	else:
		event = InputEventMouseButton.new()
		event.button_index = button
		event.pressed = down
	event.position = editor.get_global_transform_with_canvas() * at
	event.global_position = event.position
	root.push_input(event, true)


func _inspect_chamber(editor: Control) -> void:
	var gel = editor._chamber.gel
	var bounds := AABB(gel.points[0], Vector3.ZERO)
	for point: Vector3 in gel.points:
		bounds = bounds.expand(point)
	_check("full_chamber_surface", bounds.size[bounds.size.min_axis_index()] > 1.95
			and bounds.get_center().length() < 0.01)
	var organs_ready: bool = editor._chamber._organs.size() == 5
	for organ in editor._chamber._organs:
		organs_ready = organs_ready and organ.mesh != null
	_check("organ_preview", organs_ready)
	var start: Vector3 = _state.body.body_center()
	var center := Vector2(640, 360)
	_pointer(editor, Vector2(300, 210), MOUSE_BUTTON_LEFT)
	_check("miss", gel.normal == Vector3.ZERO)
	_pointer(editor, Vector2(300, 210), MOUSE_BUTTON_LEFT, false)
	_pointer(editor, center + Vector2(145, -15), MOUSE_BUTTON_LEFT)
	await _ticks(37)
	var near := 1.0
	var far := 1.0
	for p: Vector3 in gel.points:
		var radial: Vector3 = p - gel.offset
		if radial.normalized().dot(gel.normal) > 0.98:
			near = minf(near, radial.length())
		elif radial.normalized().dot(gel.normal) < -0.98:
			far = radial.length()
	if gel != editor._chamber.legacy:
		_check("fem_bulge", Array(gel._length).max() > 1.001)
	_check("local_dent", gel.contact > 0.95 and near < 0.82 and absf(far - 1.0) < 0.04
			and gel.normal.x > 0.60 and gel.normal.z > 0.5 and gel.offset.length() > 0.06)
	_pointer(editor, center + Vector2(145, -15), MOUSE_BUTTON_LEFT, false)
	await _ticks(13)
	_check("spring_back", gel.contact == 0.0 and Array(gel._length).min() > 0.93)
	await _ticks(104)
	_check("float_settled", gel.offset.length() < 0.005 and gel.velocity.length() < 0.02
			and Array(gel._length).min() > 0.995 and Array(gel._length).max() < 1.005
			and start.distance_to(_state.body.body_center()) < 0.05)
	var camera: Camera3D = editor._camera
	var initial := camera.global_transform
	var size_before := camera.size
	_pointer(editor, center, MOUSE_BUTTON_MIDDLE)
	_pointer(editor, center + Vector2(110, 28))
	_pointer(editor, center, MOUSE_BUTTON_MIDDLE, false)
	_pointer(editor, center, MOUSE_BUTTON_WHEEL_UP)
	_pointer(editor, center, MOUSE_BUTTON_WHEEL_UP, false)
	_check("orbit_zoom", camera.size < size_before and initial.basis.z.dot(camera.global_basis.z) < 0.9
			and gel.orientation == Basis.IDENTITY)
	editor._reset.pressed.emit()
	for turn in [Vector2(460, 0), Vector2(0, 460)]:
		var from: Vector2 = center - turn * 0.5
		_pointer(editor, from, MOUSE_BUTTON_RIGHT)
		_pointer(editor, from + turn)
		_pointer(editor, from + turn, MOUSE_BUTTON_RIGHT, false)
		_check("turn_over", gel.orientation.z.z < -0.99)
		editor._reset.pressed.emit()
	_check("recenter", camera.global_transform.is_equal_approx(initial) and camera.size == size_before
			and gel.orientation == Basis.IDENTITY and _state.eye_offset == Vector2.ZERO)


func _edit_eyes() -> void:
	var previous_size := root.size
	root.size = Vector2i(1280, 720)
	await process_frame
	var follow := root.get_camera_3d()
	var old_mode := Input.mouse_mode
	var editor: Control = _menu.editor
	await _select("primitive")
	_menu._edit.pressed.emit()
	await process_frame
	_check("enter_editor", editor.visible and root.get_camera_3d() == editor._camera)
	await _inspect_chamber(editor)
	_check("bare_fem", editor._replace({}, false))
	await _inspect_chamber(editor)
	_check("paddles", editor.grow_paddles())
	var paddle_space: WeakRef = weakref(editor._chamber.gel.space)
	editor._strokes.alternate.pressed.emit()
	await _ticks(8)
	var language_before := TranslationServer.get_locale()
	var button: Button = editor._strokes.alternate
	root.get_node("Language").set_language("en", false)
	var en := button.tr(button.text)
	root.get_node("Language").set_language("zh_CN", false)
	_check("paddle_language", en != button.tr(button.text) and button.button_pressed
			and editor._chamber.gel.mode == "alternate" and editor._chamber._organs[2].visible
			and editor._chamber._organs[3].visible and not editor._chamber._organs[0].visible)
	root.get_node("Language").set_language(language_before, false)
	_check("grown", editor.grow())
	_check("paddle_disposal", not paddle_space.get_ref() and not editor._stroke_panel.visible)
	var old_space: WeakRef = weakref(editor._chamber.gel.space)
	editor._dna.length = 9.0
	_check("reject_growth", not editor.grow() and old_space.get_ref() == editor._chamber.gel.space)
	editor._restore()
	_check("dispose_old", not old_space.get_ref() and editor._chamber.gel.contact == 0)
	editor._fields.angle.value = 25
	editor._flip()
	editor.pulse()
	await _ticks(5)
	var locale := TranslationServer.get_locale()
	root.get_node("Language").set_language("en", false)
	var caption: String = editor._mirror.tr(editor._mirror.text)
	root.get_node("Language").set_language("zh_CN", false)
	_check("live_dna", caption != editor._mirror.tr(editor._mirror.text)
			and editor._chamber.gel.activation > 0 and editor._dna.angle == 25)
	root.get_node("Language").set_language(locale, false)
	var preview: WeakRef = weakref(editor._chamber.gel.space)
	editor._mode.pressed.emit()
	_check("cancel_pulse", not preview.get_ref())
	_drag_eye(-1)
	_check("draft_only", editor.draft == _state.EYE_MAX and _state.eye_offset == Vector2.ZERO
			and _state.body.body_surface_material().get_shader_parameter("eye_offset") == editor.draft)
	var lang := root.get_node("Language")
	var original := TranslationServer.get_locale()
	lang.set_language("en", false)
	var title: String = editor._hint.tr(editor._hint.text)
	lang.set_language("zh_CN", false)
	_check("draft_language", editor._hint.tr(editor._hint.text) != title and editor.draft == _state.EYE_MAX)
	lang.set_language(original, false)
	await _press(&"cargo_collect")
	_check("no_form_input", editor.visible and _state.eye_offset == Vector2.ZERO)
	_menu.close_game_menu()
	_check("cancel_editor", not editor.visible and root.get_camera_3d() == follow
			and _state.body.body_surface_material().get_shader_parameter("eye_offset") == Vector2.ZERO
			and Input.mouse_mode == old_mode)
	await _select("primitive")
	_menu._edit.pressed.emit()
	root.size = Vector2i(800, 600)
	await process_frame
	editor._mode.pressed.emit()
	_drag_eye(1)
	editor._apply.pressed.emit()
	_check("apply_eyes", not _menu.visible and _state.eye_offset == _state.EYE_MAX
			and _bag.carried.is_empty() and _state.volume_ratio == 1.0)
	await _select("primitive")
	_menu._edit.pressed.emit()
	editor.grow()
	editor.pulse()
	_pointer(editor, Vector2(640, 360), MOUSE_BUTTON_LEFT)
	await _ticks(12)
	_state.spawn("primitive", _state.checkpoint)
	await _ticks(12)
	_check("interrupted_editor", not editor.visible and not editor._chamber and not editor.open()
			and _state.body.body_surface_material().get_shader_parameter("eye_offset") == _state.EYE_MAX)
	_state.spawn("primitive", _state.station.global_position + Vector3(0.46, 0.53, 0.75))
	await _ticks(30)
	await _select("primitive")
	_menu._edit.pressed.emit()
	_check("binding_pulse", editor.grow())
	editor.pulse()
	var original_binding: RefCounted = _state.Objects.lookup(_state.body)
	_state.body.remove_meta(_state.Objects.META)
	editor._physics_process(1.0 / 60)
	_state.body.set_meta(_state.Objects.META, original_binding)
	_check("binding_loss", not editor.visible and not editor._chamber)
	await _select("primitive")
	_menu._edit.pressed.emit()
	_check("form_pulse", editor.grow())
	editor.pulse()
	await _ticks(5)
	_state.spawn("stone", _state.checkpoint)
	await _ticks(12)
	_check("form_discards_growth", not editor.visible and not editor._chamber and editor._dna.is_empty())
	root.size = previous_size
	await process_frame


func _run() -> void:
	var route = _start_at_den().get_node("Islet").course
	_state = route.player_state
	_bag = route.resources
	_check("full_volume", _state.resize(1.0))
	var station = _state.station
	_menu = station.menu
	var at: Vector3 = station.global_position + Vector3(0.46, 0.53, 0.75)
	await _ticks(30)
	_check("initial", not station.nearby() and not _menu.visible)
	_check("no_remote_editor", not _menu.editor.open())
	_check("den_only", not _state.request_form("fire") and not _state.request_form("stone"))
	_state.spawn("primitive", at)
	await _ticks(30)
	await _edit_eyes()
	_state.spawn("primitive", at)
	await _ticks(30)
	_give("fired_shell")
	await _select("rock")
	_check("requires_armor", _menu.quote.reason == "Learn Armored Stone first")
	await _press(&"cargo_collect")
	_check("no_spend", _menu.visible and _bag.carried.size() == 1 and _state.volume_ratio == 1.0)
	await _select("")
	await _press(&"cargo_collect")
	_check("leave", not _menu.visible and _state.learned_forms.is_empty())
	_give("stone")
	await _select("stone")
	var language := root.get_node("Language")
	var original := TranslationServer.get_locale()
	language.set_language("en", false)
	await _ticks(3)
	var english: String = _menu._material.text
	language.set_language("zh_CN", false)
	await _ticks(3)
	_check("live_language", _menu.selected == "stone" and _menu.quote.cost == 10
			and _menu._material.text != english and _menu._material.text.contains("1 / 1"))
	language.set_language(original, false)
	await _press(&"cargo_collect")
	await _ticks(18)
	_check("armor", _state.form_id == "stone" and is_equal_approx(_state.volume_ratio, 0.9)
			and _bag.carried.size() == 1 and _bag.carried[0].kind == "fired_shell")
	await _change("rock", 0.7)
	_give("oil_fruit")
	await _change("fire", 0.5)
	_check("learned", _state.learned_forms == ["stone", "rock", "fire"] and _bag.carried.is_empty())
	await _change("primitive", 0.5)
	await _change("rock", 0.45)
	await _change("stone", 0.4)
	await _change("fire", 0.35)
	await _change("stone", 0.30)
	_check("last_five", _state.resize(0.05))
	await _ticks(18)
	await _select("fire")
	await _press(&"cargo_collect")
	_check("lethal", _menu.visible and _menu.quote.reason == "Not enough gel"
			and _state.form_id == "stone" and is_equal_approx(_state.volume_ratio, 0.05))
	await _change("primitive", 0.05)
	await _select("water")
	_state.spawn("primitive", _state.checkpoint)
	await _ticks(20)
	_check("safe_exit", not _menu.visible and not station.nearby() and _state.learned_forms.size() == 3)
	_state.unlock_variant("resonance", "stone")
	_state.volume_ratio = 0.7
	_state.spawn("primitive", at)
	await _ticks(36)
	_give("berry")
	await _change("resonance", 0.65)
	_check("resonance_keeps_cargo", _bag.carried.size() == 1 and _bag.carried[0].kind == "berry")
	await _change("primitive", 0.65)
	_bag.consume_carried("berry", 1)
	var snapshot := preload("res://scripts/slime_forms/survival_snapshot.gd").new(route)
	_state.water_learned = true
	var saved: Dictionary = JSON.parse_string(JSON.stringify(snapshot.capture(), "", true, true))
	_check("valid_snapshot", snapshot.valid(saved))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--test-slot="):
			var slot := preload("res://scripts/slime_forms/survival_slot.gd").new(
					arg.trim_prefix("--test-slot="), snapshot.valid)
			_check("save", not slot.exists() and slot.write(saved))
			_check("read", slot.read().get("learned", []) == saved.learned)
	var legacy := saved.duplicate(true)
	legacy.erase("learned")
	legacy.erase("eyes")
	_check("legacy", snapshot.valid(legacy))
	var broken_face := saved.duplicate(true)
	broken_face.eyes = [0.4, 0.0]
	_check("reject_invalid_eyes", not snapshot.valid(broken_face))
	var invalid := saved.duplicate(true)
	invalid.learned.erase("stone")
	_check("reject_rock_without_armor", not snapshot.valid(invalid))
	current_scene.free()
	await process_frame
	route = _start_at_den().get_node("Islet").course
	_state = route.player_state
	snapshot = preload("res://scripts/slime_forms/survival_snapshot.gd").new(route)
	snapshot.restore(saved)
	_check("restore_eyes", _state.eye_offset == _state.EYE_MAX
			and _state.body.body_surface_material().get_shader_parameter("eye_offset") == _state.EYE_MAX)
	_check("restore", _state.learned_forms == ["stone", "rock", "fire", "water"]
			and _state.water_learned and _state.form_quote("fire").cost == 5)
	_case_done(0 if _passed else 1)
