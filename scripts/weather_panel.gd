extends PanelContainer

const GMTheme := preload("res://scripts/gm_theme.gd")
const Sounds := preload("res://data/GameAudio.tres")
const WeatherState := preload("res://scripts/environment/weather_state.gd")
const LABELS := {
	"rain": "Rain", "snow": "Snow", "temperature": "Temperature", "cloud": "Overcast",
	"fog": "Mist", "wind_speed": "Wind", "heading": "Direction", "gust": "Gusts",
	"lightning": "Lightning", "wetness": "Wetness", "cover": "Snow cover", "duration": "Blend time",
}

var _weather: Node
var _content := VBoxContainer.new()
var _presets := OptionButton.new()
var _sliders := {}
var _values := {}
var _hold := CheckBox.new()
var _soft := CheckBox.new()
var _record: Button
var _replay: Button
var _status := Label.new()
var _mode_button: Button
var _sequence := Label.new()
var _duration := 1.5


func setup(weather: Node) -> void:
	_weather = weather
	name = "WeatherControls"
	hide()
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_content)
	var top := _row()
	var title := Label.new()
	title.text = "Island weather"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_color_override("font_color", GMTheme.MINT)
	top.add_child(title)
	_button(top, "Close", hide)
	var mode := _row()
	_mode_button = _button(mode, "Auto", _toggle_mode)
	_sequence.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sequence.size_flags_stretch_ratio = 2.0
	mode.add_child(_sequence)
	var presets := _row()
	_presets.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	presets.add_child(_presets)
	for id in _weather.state.profiles():
		_presets.add_item(id.capitalize())
		_presets.set_item_metadata(_presets.item_count - 1, id)
	_button(presets, "Blend", _apply)
	_button(presets, "Now", _apply.bind(true))
	for key in LABELS:
		if key in ["wind_speed", "wetness"]:
			_content.add_child(HSeparator.new())
		_slider(key)
	var options := _row()
	for item in [_hold, _soft]:
		item.focus_mode = Control.FOCUS_NONE
		item.pressed.connect(Sounds.play_ui.bind(self, "ui_select"))
		options.add_child(item)
	_hold.text = "Hold"
	_hold.toggled.connect(func(on): _weather.inspect("held", float(on)))
	_soft.text = "Reduce flash"
	_soft.toggled.connect(func(on): _weather.inspect("reduced_flash", float(on)))
	_button(options, "Strike", _strike)
	var playback := _row()
	_record = _button(playback, "Record", _toggle_record)
	_replay = _button(playback, "Replay", _toggle_replay)
	_status.add_theme_color_override("font_color", GMTheme.BLUE)
	_content.add_child(_status)
	get_viewport().size_changed.connect(_fit)
	_fit()


func _fit() -> void:
	var area := get_viewport().get_visible_rect().size
	var px := clampi(int(area.y / 52), 13, 22)
	theme = GMTheme.build(px)
	add_theme_stylebox_override("panel", GMTheme.box(GMTheme.PANEL, px, px, 14, GMTheme.LINE))
	_content.add_theme_constant_override("separation", maxi(5, px / 2))
	position = Vector2(18, 20)
	size = Vector2(minf(area.x - 36, px * 27 + 42), minf(area.y - 40, px * 36 + 108))


func _row() -> HBoxContainer:
	var row := HBoxContainer.new()
	_content.add_child(row)
	return row


func _button(parent: Control, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(Sounds.play_ui.bind(self, "ui_select"))
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _slider(key: String) -> void:
	var row := _row()
	var title := Label.new()
	title.text = LABELS[key]
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	var slider := HSlider.new()
	slider.name = key
	var limits: Vector2 = WeatherState.LIMITS.get(key, Vector2(0, 15 if key == "duration" else 1))
	slider.min_value = limits.x
	slider.max_value = limits.y
	slider.step = 0.01 if limits.y == 1 else 0.1
	if key == "wind_speed":
		slider.max_value *= 3.6
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_stretch_ratio = 1.35
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.value_changed.connect(_move.bind(key))
	row.add_child(slider)
	var readout := Label.new()
	readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	readout.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	readout.add_theme_color_override("font_color", GMTheme.TEXT)
	row.add_child(readout)
	_sliders[key] = slider
	_values[key] = readout


func _move(value: float, key: String) -> void:
	match key:
		"duration":
			_duration = value
		"wetness", "cover":
			_weather.inspect(key, value)
		_:
			_weather.change({key: value / 3.6 if key == "wind_speed" else value})


func _toggle_mode() -> void:
	_weather.set_automatic(not _weather.schedule.automatic)


func _apply(instant := false) -> void:
	_weather.change({}, 0.0 if instant else _duration, _presets.get_selected_metadata())


func _strike() -> void:
	var camera := get_viewport().get_camera_3d()
	var forward := -camera.global_basis.z
	forward.y = 0
	var point := camera.global_position + forward.normalized() * 85.0
	point.y = 0
	_weather.strike(point)


func _toggle_record() -> void:
	if _weather.recording:
		_weather.stop()
	else:
		_weather.begin_recording()


func _toggle_replay() -> void:
	if _weather.replaying:
		_weather.stop()
	else:
		_weather.replay()


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	var state: WeatherState = _weather.state
	var schedule = _weather.schedule
	_mode_button.text = "Auto" if schedule.automatic else "Manual"
	_mode_button.tooltip_text = "Switch to Manual" if schedule.automatic else "Resume automatic weather"
	_mode_button.disabled = _weather.replaying
	_sequence.text = tr("Seed %d") % schedule.sequence_seed()
	for key in LABELS:
		var value: float = state.air.get(key, _duration)
		if key in ["wetness", "cover"]:
			value = state.get(key)
		var format := "%.0f%%"
		var scale := 100.0
		match key:
			"wind_speed":
				value *= 3.6
				format = "%.1f km/h"
				scale = 1
			"temperature", "heading", "lightning", "duration":
				format = {"temperature": "%.1f °C", "heading": "%.0f°", "lightning": "%.1f/min", "duration": "%.1f s"}[key]
				scale = 1
		_values[key].text = format % (value * scale)
		_sliders[key].set_value_no_signal(value)
		_sliders[key].editable = not _weather.replaying
	_hold.disabled = _weather.replaying
	_soft.disabled = _weather.replaying
	_hold.set_pressed_no_signal(state.held)
	_soft.set_pressed_no_signal(state.reduced_flash)
	_record.text = "Stop recording" if _weather.recording else "Record"
	_record.disabled = _weather.replaying
	_replay.text = "Stop replay" if _weather.replaying else "Replay"
	_replay.disabled = not _weather.has_take()
	var condition: String = schedule.phase if schedule.automatic else state.preset
	_status.text = tr("%s  ·  %.1f s  ·  Water wind: %s") % [tr(condition.capitalize()), state.time, tr(_weather.wind.source)]
