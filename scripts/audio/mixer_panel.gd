extends VBoxContainer

const GM := preload("res://scripts/ui/gm_theme.gd")
const Sounds := preload("res://data/GameAudio.tres")
const LABELS := {
	"Master": "Master", "Music": "Music", "Ambience": "Ambience", "UI": "Interface",
	"SFX": "Effects", "Motion": "Motion", "Action": "Action", "Combat": "Combat",
	"Interaction": "Interact", "Creature": "Creature",
}

var _mix := Sounds.mixer
var _strips := HBoxContainer.new()
var _slots := HBoxContainer.new()
var _status := Label.new()
var _channels := {}
var _monitor := {}
var _dynamic := CheckBox.new()
var _controls := {}


class Meter extends Control:
	var index: int
	var peaks := Vector2(-60, -60)

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		var sample := Vector2(AudioServer.get_bus_peak_volume_left_db(index, 0),
				AudioServer.get_bus_peak_volume_right_db(index, 0))
		var next := sample.max(peaks - Vector2.ONE * delta * 36.0).max(Vector2(-60, -60))
		if next != peaks:
			peaks = next
			queue_redraw()

	func _draw() -> void:
		var step := size.y / 40.0
		var lane := size.x * 0.5
		for side in 2:
			for i in 40:
				var db := (i - 40) * 1.5
				var color := Color("283d50")
				if peaks[side] > db:
					color = Color("ff867c") if db >= -3 else Color("efca7e") if db >= -9 else GM.MINT
				draw_rect(Rect2(side * lane, size.y - step * (i + 1), lane - 2, step - 1), color)


func _ready() -> void:
	size_flags_vertical = SIZE_EXPAND_FILL
	var bar := HBoxContainer.new()
	add_child(bar)
	var caption := Label.new()
	caption.text = "Mix preset"
	bar.add_child(caption)
	bar.add_child(_slots)
	for id: String in _mix.SLOTS:
		var button := Button.new()
		button.name = "Preset" + id
		button.text = id
		button.pressed.connect(_select.bind(id))
		_slots.add_child(button)
	_status.size_flags_horizontal = SIZE_EXPAND_FILL
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_status.clip_text = true
	bar.add_child(_status)
	var reset := Button.new()
	reset.text = "Reset preset"
	reset.pressed.connect(_reset)
	bar.add_child(reset)
	var save := Button.new()
	save.text = "Save presets"
	save.theme_type_variation = "Primary"
	save.pressed.connect(_save)
	bar.add_child(save)
	_strips.size_flags_vertical = SIZE_EXPAND_FILL
	add_child(_strips)
	for bus: StringName in _mix.BUSES:
		_strip(bus)
	var row := HBoxContainer.new()
	add_child(row)
	_dynamic.text = "Dynamic mix"
	_dynamic.toggled.connect(_toggle)
	row.add_child(_dynamic)
	for bus in ["Motion", "Music"]:
		var label := Label.new()
		label.text = "Motion trim" if bus == "Motion" else "Music duck"
		row.add_child(label)
		var slider := HSlider.new()
		slider.name = "Strength" + bus
		slider.size_flags_horizontal = SIZE_EXPAND_FILL
		slider.size_flags_vertical = SIZE_SHRINK_CENTER
		slider.max_value = 150
		slider.step = 5
		row.add_child(slider)
		var value := Label.new()
		row.add_child(value)
		var key := "motion_trim" if bus == "Motion" else "music_duck"
		_controls[key] = [slider, value]
		slider.value_changed.connect(_strength.bind(key))
	var help := Label.new()
	help.text = "M  Mute      S  Solo      ·      Double-click a fader to return to 0 dB"
	add_child(help)
	_select(_mix.slot)


func _toggle(on: bool) -> void:
	_mix.set_option("dynamic", int(on))
	for key: String in _controls:
		_controls[key][0].editable = on
	_status.text = ""


func _strength(amount: float, key: String) -> void:
	_mix.set_option(key, int(amount))
	_controls[key][1].text = "%d%%" % int(amount)
	_status.text = ""


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	for bus: StringName in _mix.offsets:
		var label: Label = _channels[bus].trim
		var db: float = _mix.offsets[bus]
		label.text = "%.1f dB" % db if db < -0.05 else ""


func _strip(bus: StringName) -> void:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = SIZE_EXPAND_FILL
	_strips.add_child(panel)
	var column := VBoxContainer.new()
	panel.add_child(column)
	var title := Label.new()
	title.text = LABELS[bus]
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var value := Label.new()
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value.add_theme_color_override("font_color", GM.TEXT)
	column.add_child(value)
	var rails := HBoxContainer.new()
	rails.size_flags_vertical = SIZE_EXPAND_FILL
	rails.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(rails)
	var slider := VSlider.new()
	slider.name = "Gain" + bus
	slider.min_value = -60
	slider.max_value = 6
	slider.step = 0.5
	slider.tick_count = 12
	slider.value_changed.connect(_gain_changed.bind(bus))
	slider.gui_input.connect(_reset_fader.bind(slider))
	rails.add_child(slider)
	var meter := Meter.new()
	meter.index = AudioServer.get_bus_index(bus)
	rails.add_child(meter)
	var trim := Label.new()
	trim.add_theme_color_override("font_color", GM.MINT)
	trim.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(trim)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 4)
	column.add_child(buttons)
	_channels[bus] = {
		"panel": panel, "title": title, "value": value, "slider": slider, "meter": meter, "trim": trim,
	}
	for isolate in [false, true]:
		var button := Button.new()
		button.name = ("Solo" if isolate else "Mute") + bus
		button.text = "S" if isolate else "M"
		button.tooltip_text = "Solo channel" if isolate else "Mute channel"
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.toggle_mode = true
		button.toggled.connect(func(on: bool): _mix.monitor(bus, on, isolate))
		buttons.add_child(button)
		_monitor[button] = [bus, isolate]
		if bus == &"Master":
			break


func fit(px: int) -> void:
	var small := maxi(11, roundi(px * 0.81))
	_strips.add_theme_constant_override("separation", maxi(3, px / 3))
	for button in _slots.get_children():
		button.custom_minimum_size.x = px * 2.1
	for control: Array in _controls.values():
		control[1].custom_minimum_size.x = px * 3
	for bus: StringName in _mix.BUSES:
		var channel: Dictionary = _channels[bus]
		var slider: VSlider = channel.slider
		var accent := GM.MINT if bus in [&"Master", &"SFX"] else GM.BLUE
		var line := accent if bus in [&"Master", &"SFX"] else GM.LINE
		channel.panel.add_theme_stylebox_override("panel", GM.box(GM.INK, px / 4, px / 2, 9, line))
		GM.heading(channel.title, small, accent)
		channel.value.add_theme_font_size_override("font_size", small)
		channel.meter.custom_minimum_size.x = px
		slider.custom_minimum_size.x = px * 1.3
		slider.add_theme_stylebox_override("slider", GM.box(GM.LINE, 3, 0, 3))
		for style in ["grabber_area", "grabber_area_highlight"]:
			slider.add_theme_stylebox_override(style, GM.box(accent, 3, 0, 3))
		channel.trim.add_theme_font_size_override("font_size", small)
	for button: Button in _monitor:
		button.add_theme_font_size_override("font_size", small)
		for state in ["normal", "hover", "pressed", "hover_pressed"]:
			var color := GM.LINE if state == "hover" else Color("203246")
			if state.ends_with("pressed"):
				color = Color("1f625d") if _monitor[button][1] else Color("923e46")
			button.add_theme_stylebox_override(state, GM.box(color, 2, px / 3, 6))
		button.add_theme_color_override("font_pressed_color", GM.TEXT)


func _reset_fader(event: InputEvent, slider: Slider) -> void:
	if event is InputEventMouseButton and event.double_click and event.button_index == MOUSE_BUTTON_LEFT:
		slider.value = 0


func _gain_changed(db: float, bus: StringName) -> void:
	_mix.set_gain(bus, db)
	_channels[bus].value.text = "%.1f dB" % db
	_status.text = ""


func _select(id: String) -> void:
	_mix.select(id)
	_dynamic.set_pressed_no_signal(_mix.option("dynamic") != 0)
	for key: String in _controls:
		var amount := _mix.option(key)
		_controls[key][0].editable = _dynamic.button_pressed
		_controls[key][0].set_value_no_signal(amount)
		_controls[key][1].text = "%d%%" % amount
	for button: Button in _slots.get_children():
		button.disabled = button.text == id
		button.theme_type_variation = "ActiveForm" if button.disabled else ""
	for bus: StringName in _mix.BUSES:
		_channels[bus].slider.set_value_no_signal(_mix.gain(bus))
		_channels[bus].value.text = "%.1f dB" % _mix.gain(bus)
	for button: Button in _monitor:
		var key: Array = _monitor[button]
		button.set_pressed_no_signal(key[0] in (_mix.solo if key[1] else _mix.muted))
	_status.text = ""


func _reset() -> void:
	_mix.reset()
	_select(_mix.slot)


func _save() -> void:
	_status.text = "Presets saved" if _mix.save() == OK else "Save failed"
