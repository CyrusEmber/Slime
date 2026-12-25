extends Control

const UI := preload("res://scripts/gm_theme.gd")
const Type := preload("res://scripts/slime_forms/ember_type.gd")
const LocalizedText := preload("res://scripts/localized_text.gd")
const Slot := preload("res://scripts/slime_forms/survival_slot.gd")
const GAME_NAME := "Slime"
enum Page { HOME, NEW, LOAD, REPLACE, SETTINGS }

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


func setup(journal: CanvasLayer, folder: String, summary := Callable()) -> void:
	_journal = journal
	if not summary.is_valid():
		_camera = journal.snapshot.course.camera
		summary = journal.snapshot.valid
	_settings_path = folder.path_join("preferences.cfg")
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
	var art: TextureRect = load("res://scripts/slime_forms/menu_island.gd").new()
	add_child(art)
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_body)
	_body.custom_minimum_size.x = 456
	_body.add_theme_constant_override("separation", 15)
	resized.connect(_fit)
	_body.resized.connect(_fit)
	show_page(Page.HOME)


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
	process_mode = Node.PROCESS_MODE_DISABLED
	for child in _body.get_children():
		if child is Button:
			child.disabled = true
	LocalizedText.bind_text(_status, "Loading   ·   %s", [&"Island"])
	_status.show()


func attach_course(journal: CanvasLayer, folder: String) -> void:
	_journal = journal
	_camera = journal.snapshot.course.camera
	_apply()
	_read_slots(folder, journal.snapshot.valid)


func retry(unreadable: bool) -> void:
	process_mode = Node.PROCESS_MODE_INHERIT
	show_page(Page.HOME)
	_status.text = "Unreadable save" if unreadable else "Save failed. Check available disk space and permissions."
	_status.show()


func _fit() -> void:
	var factor := minf(size.x / 1330.0, size.y / 810.0)
	_body.scale = Vector2.ONE * factor
	_body.position = Vector2(size.x * .213, size.y * .485) - _body.size * factor * .5


func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed or event.echo:
		return
	var key: Key = event.keycode if event.keycode else event.physical_keycode
	match key:
		KEY_ENTER, KEY_KP_ENTER:
			var focused := get_viewport().gui_get_focus_owner() as Button
			if not focused or not is_ancestor_of(focused) or focused.disabled:
				return
			focused.pressed.emit()
		KEY_ESCAPE:
			if page == Page.SETTINGS:
				_save_settings()
			else:
				show_page(Page.NEW if page == Page.REPLACE else Page.HOME)
		KEY_HOME, KEY_END:
			var buttons := _body.find_children("*", "Button", false, false)
			if key == KEY_END:
				buttons.reverse()
			for button in buttons:
				if not button.disabled:
					button.grab_focus()
					break
		_:
			return
	get_viewport().set_input_as_handled()


func _title(title: String) -> void:
	var home := page == Page.HOME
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
	page = next
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	var first: Control
	match page:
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
	_status = _label("", 16, Color("ffcb8a"))
	_status.hide()
	_body.reset_size()
	_fit()
	first.grab_focus()


func _select(index: int) -> void:
	if page == Page.LOAD:
		_load(index)
	elif slots[index].exists():
		show_page(Page.REPLACE, index)
	else:
		_create(index)


func _load(index: int) -> void:
	if index >= 0 and not records[index].is_empty():
		_journal.enter(slots[index], records[index])


func _create(index: int) -> void:
	if not _journal.enter(slots[index], {}):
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
		_apply())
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
		_status.text = "Could not save settings."
		_status.show()
		return
	show_page(Page.HOME)
