extends Control

const UI := preload("res://scripts/ui/gm_theme.gd")
const Sounds := preload("res://data/GameAudio.tres")
const SLIDER_TICK_MS := 80
const Type := preload("res://scripts/slime_forms/ember_type.gd")
const LocalizedText := preload("res://scripts/ui/localized_text.gd")
const Slot := preload("res://scripts/slime_forms/survival_slot.gd")
const GAME_NAME := "Slime"
enum Page { HOME, NEW, LOAD, REPLACE, SETTINGS, LOADING }

var page := Page.HOME
var slots: Array[Slot] = []
var records: Array[Dictionary] = []
var latest := -1
var _journal: CanvasLayer
var _camera: Camera3D
var _settings_path: String
var _volume := 100
var _sensitivity := 100
var _body := VBoxContainer.new()
var _status: Label
var _background: Control
var _viewport: Viewport
var _was_disabled: bool
var _holding_frame := false
var _finishing_draw := false
var _next_tick_ms := 0


func setup(journal: CanvasLayer, folder: String, summary := Callable()) -> void:
	_journal = journal
	if not summary.is_valid():
		_camera = journal.snapshot.course.camera
		summary = journal.snapshot.valid
	_settings_path = folder.path_join("preferences.cfg")
	if DisplayServer.get_name() != "headless":
		Sounds.load_mix()
	var prefs := ConfigFile.new()
	if prefs.load(_settings_path) == OK:
		_volume = clampi(int(prefs.get_value("game", "volume", 100)), 0, 100)
		_sensitivity = clampi(int(prefs.get_value("game", "sensitivity", 100)), 25, 200)
		_apply()
	_read_slots(folder, summary)
	theme = UI.build(21)
	get_window().title = GAME_NAME
	for state in ["grabber_area","grabber_area_highlight"]:
		theme.set_stylebox(state, "HSlider", UI.box(Type.GOLD, 0, 3, 3))
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_viewport = get_viewport()
	_was_disabled = _viewport.disable_3d
	_viewport.disable_3d = true
	_set_background(load("res://scripts/slime_forms/menu_island.gd").new())
	add_child(_body)
	_body.custom_minimum_size.x = 456
	_body.add_theme_constant_override("separation", 15)
	resized.connect(_fit)
	_body.resized.connect(_fit)
	show_page(Page.HOME)


func _exit_tree() -> void:
	_resume_drawing()
	if is_instance_valid(_viewport):
		_viewport.disable_3d = _was_disabled


func _present_loading() -> void:
	if RenderingServer.render_loop_enabled:
		# The render server can still flush pending GPU work after the loop stops.
		RenderingServer.viewport_set_update_mode(get_window().get_viewport_rid(), RenderingServer.VIEWPORT_UPDATE_ONCE)
		RenderingServer.frame_post_draw.connect(_hold_frame, CONNECT_ONE_SHOT)


func _hold_frame() -> void:
	if page == Page.LOADING and is_inside_tree() and RenderingServer.render_loop_enabled:
		RenderingServer.render_loop_enabled = false
		_holding_frame = true


func _resume_drawing() -> void:
	if not _holding_frame and not _finishing_draw and not RenderingServer.frame_post_draw.is_connected(_hold_frame):
		return
	_finishing_draw = false
	RenderingServer.viewport_set_update_mode(get_window().get_viewport_rid(), RenderingServer.VIEWPORT_UPDATE_ALWAYS)
	if RenderingServer.frame_post_draw.is_connected(_hold_frame):
		RenderingServer.frame_post_draw.disconnect(_hold_frame)
	if _holding_frame:
		RenderingServer.render_loop_enabled = true
		_holding_frame = false


func draw_world_behind_loading(sheltered: bool, wet: bool) -> void:
	busy()
	_resume_drawing()
	_viewport.disable_3d = _was_disabled
	var device := RenderingServer.get_rendering_device()
	var slots := device.get_frame_delay() if device else 1
	# Submit the initial opaque passes behind the loading screen, then wait
	# for the last submission's fence without drawing any more worlds.
	_finishing_draw = true
	# In the laboratory the first two opaque passes can still use fallback
	# pipelines. Submit the settled view before handing over to gameplay.
	var draws := 1
	if device:
		if sheltered:
			draws = 3
		elif wet:
			# The wet view takes two more submissions to reach its steady
			# GPU cost after the initial waterline and scene draws.
			draws = 4
	for i in draws:
		RenderingServer.viewport_set_update_mode(_viewport.get_viewport_rid(), RenderingServer.VIEWPORT_UPDATE_ONCE)
		await RenderingServer.frame_post_draw
	for i in range(1, slots):
		await RenderingServer.frame_post_draw
	_resume_drawing()


func advance_water() -> void:
	if _holding_frame:
		# Submit Crest work and readbacks without presenting the window.
		RenderingServer.force_draw(false)


func _notification(what: int) -> void:
	if _holding_frame and what in [NOTIFICATION_TRANSLATION_CHANGED, NOTIFICATION_RESIZED]:
		_resume_drawing()
		_present_loading()


func _set_background(next: Control) -> void:
	if _background:
		remove_child(_background)
		_background.queue_free()
	_background = next
	add_child(next)
	move_child(next, 0)
	next.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _read_slots(folder: String, validate: Callable) -> void:
	latest = -1
	slots.clear()
	records.clear()
	for index in Slot.COUNT:
		var slot := Slot.new(folder, validate, index)
		slots.append(slot)
		var data := slot.read()
		records.append(data)
		if not data.is_empty() and (latest < 0 or slot.timestamp(data) > slots[latest].timestamp(records[latest])):
			latest = index


func busy() -> void:
	if page == Page.LOADING:
		return
	process_mode = Node.PROCESS_MODE_DISABLED
	var backdrop := ColorRect.new()
	backdrop.color = Color("08182b")
	_set_background(backdrop)
	show_page(Page.LOADING)
	_present_loading()


func attach_course(journal: CanvasLayer, folder: String) -> void:
	_journal = journal
	_camera = journal.snapshot.course.camera
	_apply()
	_read_slots(folder, journal.snapshot.valid)


func retry(unreadable: bool) -> void:
	Sounds.play_ui(_journal, "ui_deny")
	_resume_drawing()
	process_mode = Node.PROCESS_MODE_INHERIT
	_set_background(load("res://scripts/slime_forms/menu_island.gd").new())
	show_page(Page.HOME)
	_status.text = "Unreadable save" if unreadable else "Save failed. Check available disk space and permissions."
	_status.show()


func _fit() -> void:
	var factor := minf(size.x / 1330.0, size.y / 810.0)
	_body.scale = Vector2.ONE * factor
	var center := size * .5 if page == Page.LOADING else size * Vector2(.213, .485)
	_body.position = center - _body.size * factor * .5


func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.is_action_pressed("confirm") or event.is_action_pressed("keypad_confirm"):
		var focused := get_viewport().gui_get_focus_owner() as Button
		if not focused or not is_ancestor_of(focused) or focused.disabled:
			return
		focused.pressed.emit()
	elif event.is_action_pressed("close_menu"):
		if page == Page.SETTINGS:
			_save_settings()
		else:
			show_page(Page.NEW if page == Page.REPLACE else Page.HOME)
	elif event.is_action_pressed("first_button") or event.is_action_pressed("last_button"):
		var buttons := _body.find_children("*", "Button", false, false)
		if event.is_action_pressed("last_button"):
			buttons.reverse()
		for button in buttons:
			if not button.disabled:
				button.grab_focus()
				break
	else:
		return
	get_viewport().set_input_as_handled()


func _title(title: String) -> void:
	var home := page in [Page.HOME, Page.LOADING]
	var label := _label(title, 125 if home else 51, Type.IVORY)
	Type.heading(label, home)
	var gap := Control.new()
	gap.custom_minimum_size.y = 24 if home else 10
	_body.add_child(gap)


func _label(title: String, px := 18, color := Type.MUTED) -> Label:
	var label := Label.new()
	label.text = title
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", color)
	_body.add_child(label)
	return label


func _button(title: String, action: Callable, active := true) -> Button:
	var button := Button.new()
	button.text = title
	button.disabled = not active
	button.custom_minimum_size.y = 57
	Type.action(button, page == Page.HOME)
	_body.add_child(button)
	button.pressed.connect(action)
	return button


func _stamp(index: int) -> String:
	var seconds := slots[index].timestamp(records[index]) / 1000
	var offset := int(Time.get_time_zone_from_system().bias) * 60
	return Time.get_datetime_string_from_unix_time(seconds + offset, true).left(16)


func show_page(next: Page, index := -1) -> void:
	if next != page and page != Page.LOADING and next != Page.LOADING:
		var back := next == Page.HOME or page == Page.REPLACE
		Sounds.play_ui(_journal, "ui_close" if back else "ui_open")
	page = next
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	var first: Control
	match page:
		Page.LOADING:
			_title(GAME_NAME)
			_status = _label("", 25, Type.GOLD)
			LocalizedText.bind_text(_status, "Loading   ·   %s", [&"Island"])
		Page.HOME:
			_title(GAME_NAME)
			first = _button("New game", show_page.bind(Page.NEW))
			var resume := _button("Continue", _load.bind(latest), latest >= 0)
			if latest >= 0:
				first = resume
			_button("Select save", show_page.bind(Page.LOAD))
			_button("Settings", show_page.bind(Page.SETTINGS))
			if latest >= 0:
				var info := _label("", 16)
				LocalizedText.bind_text(info, "Latest   ·   Slot %d   ·   %s", [latest + 1, _stamp(latest)])
		Page.NEW, Page.LOAD:
			_title("New game" if page == Page.NEW else "Select save")
			if page == Page.NEW:
				_label("Choose a slot for your new game.")
			for i in slots.size():
				var data := records[i]
				var button := _button("", _select.bind(i), page == Page.NEW or not data.is_empty())
				button.custom_minimum_size.y = 80
				button.add_theme_font_size_override("font_size", 18)
				if data.is_empty():
					var state := &"Unreadable save" if slots[i].exists() else &"Empty slot"
					LocalizedText.bind_text(button, "Slot %d   ·   %s", [i + 1, state])
				else:
					var summary := &"Slot %d   ·   %s\n%d min   ·   %d residents   ·   %d sites visited"
					LocalizedText.bind_text(button, summary, [i + 1, _stamp(i),
							int(data.get("played", 0) / 60), data.children.size(),
							data.get("world", {}).get("visited", []).size()])
					if slots[i].recovered:
						_label("Backup available", 16, Color("ffcb8a"))
				if (page == Page.NEW and not slots[i].exists() and not first) or (page == Page.LOAD and i == latest):
					first = button
			var back := _button("Back", show_page.bind(Page.HOME))
			if not first:
				first = back
		Page.REPLACE:
			_title("New game")
			LocalizedText.bind_text(_label("", 26, UI.TEXT), "Replace slot %d?", [index + 1])
			_label("This will permanently replace the progress in this slot.", 16)
			first = _button("Cancel", show_page.bind(Page.NEW))
			_button("Replace save", _create.bind(index))
		Page.SETTINGS:
			_title("Settings")
			_label("Language")
			get_node("/root/Language").add_switch(_body)
			Type.action(_body.get_node("LanguageSwitch"), false)
			_slider("Game volume", _volume, 0, 100, true)
			_slider("Camera sensitivity", _sensitivity, 25, 200, false)
			first = _button("Back", _save_settings)
	if page != Page.LOADING:
		_status = _label("", 16, Color("ffcb8a"))
		_status.hide()
	_body.reset_size()
	_fit()
	if first:
		first.grab_focus()
		# Connect after automatic focus so each page change has just one cue.
		for control in _body.get_children():
			if control is Button and control.disabled:
				continue
			if control is Button or control is HSlider:
				control.focus_entered.connect(_focus_sound)
				control.mouse_entered.connect(_hover_sound.bind(Engine.get_process_frames()))


func _focus_sound() -> void:
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		Sounds.play_ui(_journal, "ui_select")


func _hover_sound(created_frame: int) -> void:
	# A newly laid out page can appear under a stationary pointer.
	if Engine.get_process_frames() > created_frame + 1:
		_focus_sound()


func _select(index: int) -> void:
	if page == Page.LOAD:
		_load(index)
	elif slots[index].exists():
		show_page(Page.REPLACE, index)
	else:
		_create(index)


func _load(index: int) -> void:
	if index >= 0 and not records[index].is_empty():
		var entered: bool = _journal.enter(slots[index], records[index])
		Sounds.play_ui(_journal, "ui_accept" if entered else "ui_deny")


func _create(index: int) -> void:
	if _journal.enter(slots[index], {}):
		Sounds.play_ui(_journal, "ui_accept")
	else:
		Sounds.play_ui(_journal, "ui_deny")
		_status.text = "Save failed. Check available disk space and permissions."
		_status.show()


func _slider(title: String, value: int, low: int, high: int, volume: bool) -> void:
	var row := HBoxContainer.new()
	_body.add_child(row)
	var label := Label.new()
	label.text = title
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var reading := Label.new()
	reading.text = "%d%%" % value
	row.add_child(reading)
	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = 1
	slider.value = value
	slider.custom_minimum_size.y = 34
	slider.value_changed.connect(func(amount: float):
		if volume:
			_volume = int(amount)
		else:
			_sensitivity = int(amount)
		reading.text = "%d%%" % int(amount)
		_apply()
		var now := Time.get_ticks_msec()
		if now >= _next_tick_ms:
			Sounds.play_ui(_journal, "ui_select")
			_next_tick_ms = now + SLIDER_TICK_MS)
	_body.add_child(slider)


func _apply() -> void:
	AudioServer.set_bus_volume_linear(0, _volume / 100.0)
	if _camera:
		_camera.sensitivity = _sensitivity / 100.0


func _save_settings() -> void:
	var prefs := ConfigFile.new()
	prefs.set_value("game", "volume", _volume)
	prefs.set_value("game", "sensitivity", _sensitivity)
	if prefs.save(_settings_path) != OK:
		Sounds.play_ui(_journal, "ui_deny")
		_status.text = "Could not save settings."
		_status.show()
		return
	show_page(Page.HOME)
