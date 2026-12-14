extends "res://scripts/water_panel_layout.gd"

const SeaProfile := preload("res://scripts/environment/sea_profile.gd")
var _profile: SeaProfile
var _status: Label
var _surface: ShaderMaterial


func setup(profile: SeaProfile, surface: ShaderMaterial) -> void:
	_surface = surface
	_profile = profile
	_layout()
	_build()


func _build() -> void:
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	var top := _row()
	_text(top, "Water", 75).add_theme_color_override("font_color", Color("8cd9ec"))
	var picker := OptionButton.new()
	top.add_child(picker)
	for id in _profile.presets:
		picker.add_item(id)
		if id == _profile.active:
			picker.select(picker.item_count - 1)
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picker.item_selected.connect(func(index: int): _select(picker.get_item_text(index), false))
	_button(top, "Reset", func(): _select(_profile.active, true))
	_button(top, "Save", _save)
	_slider("Wind · m/s", "wind", 0.1, 28.0, 0.1)
	_slider("Heading · °", "direction", -180, 180, 1)
	_slider("Spread", "spread", 0, 1, 0.01)
	_slider("Swell", "swell", 0, 2, 0.01)
	_slider("Current · m/s", "current", 0, 1, 0.01)
	var quality := _row()
	_text(quality, "Detail", 126)
	var layers := OptionButton.new()
	layers.add_item("Surface only")
	layers.add_item("Surface + fine normals")
	layers.select(int(_profile.target.layers) - 2)
	layers.item_selected.connect(func(index: int):
		_profile.change("layers", index + 2)
		_build.call_deferred())
	quality.add_child(layers)
	var views := OptionButton.new()
	for title in ["Rendered", "Swell", "Local height", "Velocity", "Contact", "Body forces", "Foam"]:
		views.add_item(title)
	var mode = _surface.get_shader_parameter("sea_debug")
	views.select(mode if mode is int else 0)
	views.item_selected.connect(func(index: int): _surface.set_shader_parameter("sea_debug", index))
	quality.add_child(views)
	var header := _row()
	_text(header, "Wavelength", 116)
	_text(header, "Gain · dB", 155)
	_text(header, "Chop", 123)
	_text(header, "Mute", 45)
	for i in 14:
		var row := _row()
		var label := _text(row, str(pow(2, i - 4)) + " m", 116)
		if i > 10 or (i < 2 and _profile.target.layers < 3):
			label.modulate.a = 0.45
			_text(row, "Outside active range", 200).modulate.a = 0.55
			continue
		label.tooltip_text = "Shading only" if i < 2 else "Surface displacement"
		_band(row, "gain", i, -24, 12, 0.5)
		_band(row, "chop", i, 0, 1.8, 0.05)
		var mute := CheckBox.new()
		row.add_child(mute)
		mute.button_pressed = _profile.target.mute[i]
		mute.toggled.connect(func(value: bool): _profile.change("mute", value, i))
		_button(row, "↺", _reset_band.bind(i))
	_status = _text(_box, "Live preview   ·   Save keeps this profile for next launch", 0)
	_status.add_theme_font_size_override("font_size", 13)


func _select(id: String, reset: bool) -> void:
	_profile.select(id, 3.0, reset)
	_build.call_deferred()


func _save() -> void:
	_status.text = "Saved " + _profile.active if _profile.save() else "Could not save water settings"


func _reset_band(index: int) -> void:
	_profile.change("gain", 0.0, index)
	_profile.change("mute", false, index)
	_profile.change("chop", _profile.presets[_profile.active].sharpness, index)
	_build.call_deferred()


func _slider(title: String, key: String, low: float, high: float, step: float) -> void:
	var row := _row()
	_text(row, title, 126)
	_band(row, key, -1, low, high, step)


func _band(parent: Control, key: String, index: int, low: float, high: float, step: float) -> void:
	var bar := HSlider.new()
	bar.min_value = low
	bar.max_value = high
	bar.step = step
	bar.custom_minimum_size.x = 90 if key == "gain" else 70
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(bar)
	bar.value = _profile.target[key] if index < 0 else _profile.target[key][index]
	var readout := _text(parent, str(snappedf(bar.value, 0.01)), 47)
	readout.add_theme_font_size_override("font_size", 14)
	bar.value_changed.connect(func(value: float):
		readout.text = str(snappedf(value, 0.01))
		_profile.change(key, value, index))
