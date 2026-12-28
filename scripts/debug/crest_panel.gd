extends "res://scripts/ui/water_panel_layout.gd"

const Preview := preload("res://scripts/environment/crest_preview.gd")
var _preview: Preview
const Presets := preload("res://scripts/environment/crest_presets.gd")
var _slot := 0
var _page := 0
var _band := 0
const PAGES := ["Spectrum", "Interactions", "Foam", "Fields", "Shadows", "Camera", "Optics", "Buoyancy", "Advanced FFT", "Presets", "Areas"]
var _area_index := 0
const CHANNELS := {
	"FlowLod": ["Flow X", "Flow Z"], "LevelLod": ["Level"],
	"FoamLod": ["Foam"], "ShadowLod": ["Soft", "Hard"],
	"AbsorptionLod": ["Red", "Green", "Blue"], "ScatteringLod": ["Red", "Green", "Blue"],
	"AlbedoLod": ["Red", "Green", "Blue", "Alpha"], "ClipLod": [],
}


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and _preview:
		_select_page.call_deferred(_page)


func setup_crest(preview: Preview) -> void:
	_preview = preview
	_preview.wind_changed.connect(_sync_wind)
	_layout()
	_build_controls()


func _sync_wind() -> void:
	if _page != 0 or not _preview.follows_weather():
		return
	for key in ["speed", "heading"]:
		var bar := _box.find_child(key, true, false) as HSlider
		if bar:
			bar.set_value_no_signal(_preview.tuning[key])
			var label := bar.get_parent().get_child(-1) as Label
			label.text = str(bar.value)


func _reset() -> void:
	_preview.reset_tuning()
	_select_page(0)


func _select_page(index: int) -> void:
	_page = index
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	_build_controls()


func _build_controls() -> void:
	var top := _row()
	_box.add_theme_constant_override("separation", 5)
	UI.title(_text(top, "Crest 5.10", 114), 17)
	_box.add_child(HSeparator.new())
	var pages := OptionButton.new()
	for title in PAGES:
		pages.add_item(title)
	pages.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pages.select(_page)
	pages.item_selected.connect(_select_page)
	top.add_child(pages)
	if _page == 10:
		_areas()
		return
	if _page == 9:
		_presets()
		return
	if _page in [0, 8] and not _preview.has_fft:
		_text(_row(), tr("%s has no global ShapeFFT.") % tr(_preview.sample_name), 370)
		_text(_row(), "Wind · Reference preset", 270)
		return
	if _page == 8:
		_button(top, "Reset FFT", _reset_fft)
		_advanced_fft()
		return
	if _page > 0:
		_button(top, "Reset", _reset_page)
		_build_fields()
		return
	_button(top, tr("Reset %s") % tr(_preview.sample_name), _reset)
	var selector := OptionButton.new()
	selector.name = "Spectra"
	for id in _preview.spectra.keys() + [Preview.STORM_WAVES]:
		selector.add_item(id)
		if id == _preview.selected:
			selector.select(selector.item_count - 1)
	selector.item_selected.connect(func(index: int):
		_preview.select_spectrum(selector.get_item_text(index))
		_select_page(0)
	)
	_box.add_child(selector)
	_box.add_theme_constant_override("separation", 4)
	var values := _preview.tuning
	var spectrum: Dictionary = values.spectrum
	var source := _row()
	if _preview.sample_name == "Island":
		var caption := "Wind · Water override" if _preview.wind_override else "Wind · Island weather"
		_text(source, caption, 210).name = "WindSource"
		_button(source, "Use island wind", func():
			_preview.follow_weather()
			_select_page(0)
		)
	else:
		_text(source, "Wind · Reference preset", 270)
	_control("Wind · km/h", values, "speed", 0, 200, 1)
	_control("Heading · °", values, "heading", -180, 180, 1)
	_control("Turbulence", values, "turbulence", 0, 1, 0.005)
	_control("Alignment", values, "alignment", 0, 1, 0.01)
	_control("Multiplier", spectrum, "_Multiplier", 0, 10, 0.01)
	_control("Chop", spectrum, "_Chop", 0, 2, 0.01)
	_control("Gravity scale", spectrum, "_GravityScale", 0, 25, 0.01)
	_text(_row(), "Wavelength (m)                         Power (log10)", 400).add_theme_color_override("font_color", UI.GOLD)
	for i in 14:
		var row := _row()
		var enabled := CheckBox.new()
		enabled.name = "Octave%d" % i
		enabled.text = str(0.0625 * (1 << i))
		enabled.custom_minimum_size.x = 134
		enabled.button_pressed = not spectrum._PowerDisabled[i]
		row.add_child(enabled)
		var bar := _range_control(row, spectrum._PowerLogarithmicScales[i], -8, 5, 0.01)
		bar.editable = enabled.button_pressed and not spectrum._Model
		bar.value_changed.connect(func(value: float):
			spectrum._PowerLogarithmicScales[i] = value
			_preview.apply_tuning()
		)
		enabled.toggled.connect(func(on: bool):
			spectrum._PowerDisabled[i] = not on
			bar.editable = on and not spectrum._Model
			_preview.apply_tuning()
		)
	_text(_row(), "Live edits last until the scene restarts.", 380).modulate = UI.MUTED


func _add_area(layer: String) -> void:
	var items := _preview.area_inputs.duplicate(true)
	items.append({"layer": layer, "transform": Transform3D(Basis.from_scale(Vector3.ONE * 4), Vector3.ZERO),
			"value": Vector4.ZERO, "_Primitive": 5})
	if _preview.set_inputs(items):
		_area_index = items.size() - 1
		_select_page(10)


func _areas() -> void:
	var row := _row()
	var layers := OptionButton.new()
	for layer in _preview.enabled_layers:
		if CHANNELS.has(layer):
			layers.add_item(layer)
	row.add_child(layers)
	var items := _preview.area_inputs.duplicate(true)
	var count := items.size() + _preview.source_inputs.size()
	if layers.item_count and count < Preview.Solver.MAX_INPUTS:
		_button(row, "Add", func(): _add_area(layers.get_item_text(layers.selected)))
	_text(_row(), tr("%d local / %d imported (read-only)") % [items.size(), _preview.source_inputs.size()], 390)
	if items.is_empty():
		return
	_area_index = clampi(_area_index, 0, items.size() - 1)
	row = _row()
	var picker := OptionButton.new()
	for i in items.size():
		picker.add_item("%d   %s" % [i + 1, tr(items[i].layer)])
	picker.select(_area_index)
	picker.item_selected.connect(func(index: int):
		_area_index = index
		_select_page(10)
	)
	row.add_child(picker)
	_button(row, "Remove", func():
		items.remove_at(_area_index)
		_preview.set_inputs(items)
		_select_page(10)
	)
	var item: Dictionary = items[_area_index]
	var pose: Transform3D = item.transform
	var state := {"center": pose.origin, "size": pose.basis.get_scale(),
			"yaw": rad_to_deg(pose.basis.orthonormalized().get_euler().y)}
	for axis in [0, 2, 1]:
		if axis == 1 and item.layer != "ClipLod":
			continue
		_area_slider(["Center X", "Center Y", "Center Z"][axis], state.center[axis], -128, 128,
				func(v): state.center[axis] = v; _move_area(items, state))
		_area_slider(["Width", "Height", "Length"][axis], state.size[axis], 0.1, 128,
				func(v): state.size[axis] = v; _move_area(items, state))
	_area_slider("Yaw", state.yaw, -180, 180, func(v): state.yaw = v; _move_area(items, state))
	_area_slider("Queue", item.get("_Queue", 0), -100, 100,
			func(v): item._Queue = int(v); _preview.set_inputs(items), 1)
	var mode := OptionButton.new()
	_row().add_child(mode)
	if item.layer == "ClipLod":
		for id in [0, 3, 5]:
			mode.add_item({0: "Sphere", 3: "Cube", 5: "Rectangle"}[id], id)
		mode.select(mode.get_item_index(item.get("_Primitive", 3)))
		mode.item_selected.connect(func(i): item._Primitive = mode.get_item_id(i); _preview.set_inputs(items))
		var invert := CheckBox.new()
		invert.text = "Invert"
		invert.button_pressed = item.get("_Inverted", false)
		invert.toggled.connect(func(on): item._Inverted = on; _preview.set_inputs(items))
		mode.get_parent().add_child(invert)
		return
	for label in ["Replace", "Add", "Minimum", "Maximum", "Alpha"]:
		mode.add_item(label)
	mode.select(item.get("_Blend", 0))
	mode.item_selected.connect(func(i): item._Blend = i; _preview.set_inputs(items))
	_area_slider("Weight", item.get("_Weight", 1), 0, 1, func(v): item._Weight = v; _preview.set_inputs(items))
	_area_slider("Feather", item.get("_FeatherWidth", 0), 0, 0.5,
			func(v): item._FeatherWidth = v; _preview.set_inputs(items))
	var channels: Array = CHANNELS[item.layer]
	var signed_value: bool = item.layer in ["FlowLod", "LevelLod"]
	for i in channels.size():
		_area_slider(channels[i], item.value[i], -16 if signed_value else 0, 16 if signed_value else 1,
				func(v): item.value[i] = v; _preview.set_inputs(items))


func _move_area(items: Array, state: Dictionary) -> void:
	var basis := Basis(Vector3.UP, deg_to_rad(state.yaw)).scaled_local(state.size)
	items[_area_index].transform = Transform3D(basis, state.center)
	_preview.set_inputs(items)


func _area_slider(title: String, value: float, low: float, high: float, action: Callable, step := 0.01) -> void:
	var row := _row()
	_text(row, title, 120)
	var slider := _range_control(row, value, low, high, step)
	slider.name = "Area" + title.replace(" ", "")
	slider.value_changed.connect(action)


func _presets() -> void:
	_text(_row(), tr("Renderer    %s") % tr(_preview.sample_name), 420)
	var slots := OptionButton.new()
	slots.name = "PresetSlot"
	for i in Presets.SLOTS:
		var exists := FileAccess.file_exists(Presets.path_for(_preview, i))
		slots.add_item(tr("Slot %d    %s") % [i + 1, tr("Saved" if exists else "Empty")])
	slots.select(_slot)
	_box.add_child(slots)
	var row := _row()
	var status := _text(_row(), "Saves are local to this renderer and package.", 430)
	slots.item_selected.connect(func(index: int):
		_slot = index
		status.text = tr("Slot %d selected") % [index + 1]
	)
	_button(row, "Save slot", func():
		var error := Presets.save(_preview, _slot)
		if error == OK:
			slots.set_item_text(_slot, tr("Slot %d    Saved") % [_slot + 1])
			status.text = "Saved all pages and area inputs."
		else:
			status.text = error_string(error)
	)
	_button(row, "Load slot", func():
		var loaded := Presets.load_slot(_preview, _slot)
		if loaded:
			_preview.wind_override = true
		status.text = "Loaded." if loaded else "Empty or incompatible slot."
	)
	_button(row, "Restore defaults", func():
		_preview.tuning.clear()
		_preview.reset_tuning()
		_preview.set_inputs([])
		status.text = "Renderer defaults restored."
	)
	_text(_row(), "Active simulation layers", 420).add_theme_color_override("font_color", UI.GOLD)
	for layer in _preview.enabled_layers:
		_text(_row(), layer, 320)


func _reset_fft() -> void:
	_preview.tuning.advanced = _preview.original.advanced
	_preview.select_spectrum(_preview.selected)
	_select_page(8)


func _advanced_fft() -> void:
	var spectrum: Dictionary = _preview.tuning.spectrum
	var model := OptionButton.new()
	model.name = "Model"
	model.add_item("Manual spectrum")
	model.add_item("Pierson-Moskowitz")
	model.select(int(spectrum._Model))
	model.item_selected.connect(_preview.set_spectrum_model)
	_box.add_child(model)
	var advanced := CheckBox.new()
	advanced.name = "Advanced"
	advanced.text = "Apply per-band chop and time scales"
	advanced.button_pressed = _preview.tuning.advanced
	advanced.toggled.connect(func(on: bool):
		_preview.tuning.advanced = on
		_preview.apply_tuning()
		_select_page(8)
	)
	_box.add_child(advanced)
	var bands := OptionButton.new()
	bands.name = "Band"
	for i in 14:
		bands.add_item(str(0.0625 * (1 << i)) + " m")
	bands.select(_band)
	bands.item_selected.connect(func(i: int):
		_band = i
		_select_page(8)
	)
	_box.add_child(bands)
	for item in [["Chop scale", "_ChopScales", 4], ["Time scale", "_GravityScales", 4],
			["Attenuation", "_Attenuation", 1]]:
		var row := _row()
		_text(row, item[0], 134)
		var key: String = item[1]
		var bar := _range_control(row, spectrum[key][_band], 0, item[2], 0.01)
		bar.name = key
		bar.editable = advanced.button_pressed or key == "_Attenuation"
		bar.value_changed.connect(func(value: float):
			spectrum[key][_band] = value
			_preview.apply_tuning()
		)


func _control(title: String, target: Dictionary, key: String, low: float, high: float, step: float) -> void:
	var row := _row()
	_text(row, title, 134)
	var bar := _range_control(row, float(target[key]), low, high, step)
	bar.name = key
	bar.value_changed.connect(func(value: float):
		if key in ["speed", "heading"] and _page == 0:
			_preview.wind_override = true
			var source := _box.find_child("WindSource", true, false)
			if source:
				source.text = "Wind · Water override"
		target[key] = value
		_preview.apply_tuning()
	)


func _range_control(row: Control, initial: float, low: float, high: float, step: float) -> HSlider:
	var bar := HSlider.new()
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.min_value = low
	bar.max_value = high
	bar.step = step
	bar.value = initial
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(bar)
	var label := _text(row, str(bar.value), 70)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.add_theme_color_override("font_color", UI.TEXT)
	label.add_theme_stylebox_override("normal", UI.box(UI.INK, 8, 2, 4))
	bar.value_changed.connect(func(value: float): label.text = str(value))
	return bar


func _reset_page() -> void:
	var groups: Array = [[], ["dynamic", "interaction"], ["foam"], ["fields"], ["shadow"], ["camera"], ["optics"], ["lift"]][_page]
	for key in groups:
		_preview.tuning[key] = _preview.original[key].duplicate(true)
	_preview.apply_tuning()
	_select_page(_page)


func _color_control(title: String, key: String) -> void:
	var row := _row()
	_text(row, title, 155)
	var picker := ColorPickerButton.new()
	picker.name = key
	picker.color = _preview.tuning.fields[key]
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(picker)
	picker.color_changed.connect(func(color: Color):
		_preview.tuning.fields[key] = color
		_preview.apply_tuning()
	)


func _build_fields() -> void:
	var v := _preview.tuning
	match _page:
		1:
			_text(_row(), "Dynamic waves", 250)
			_control("Damping", v.dynamic, "_Damping", 0, 1, 0.01)
			_control("Courant", v.dynamic, "_CourantNumber", 0.1, 1, 0.01)
			_control("Gravity", v.dynamic, "_GravityMultiplier", 0, 64, 0.01)
			_control("Horizontal", v.dynamic, "_HorizontalDisplace", 0, 20, 0.01)
			_control("Clamp", v.dynamic, "_DisplaceClamp", 0, 1, 0.01)
			_text(_row(), "Slime interaction  /  wake sphere", 340)
			var inputs := OptionButton.new()
			inputs.name = "WakeInputs"
			for id in _preview.wakes:
				inputs.add_item(id)
				if v.interaction._Radius == _preview.wakes[id]._Radius:
					inputs.select(inputs.item_count - 1)
			inputs.item_selected.connect(func(index: int):
				v.interaction = _preview.wakes[inputs.get_item_text(index)].duplicate(true)
				_preview.apply_tuning()
				_select_page(1)
			)
			_box.add_child(inputs)
			_control("Weight", v.interaction, "_Weight", -40, 40, 0.05)
			_control("Vertical", v.interaction, "_WeightVerticalMultiplier", 0, 2, 0.01)
			_control("Inner scale", v.interaction, "_InnerSphereMultiplier", 0, 10, 0.01)
			_control("Inner offset", v.interaction, "_InnerSphereOffset", 0, 1, 0.001)
			_control("Lead · s", v.interaction, "_VelocityOffset", 0, 2, 0.01)
			_control("Large waves", v.interaction, "_BoostLargeWaves", 0, 1, 1)
			_control("Max · km/h", v.interaction, "_MaximumSpeed", 0, 500, 1)
			_control("Teleport · km/h", v.interaction, "_TeleportSpeed", 0, 1000, 1)
			_control("Motion offset", v.interaction, "_CompensateForWaveMotion", 0, 1, 0.01)
		2:
			_control("Fade rate", v.foam, "_FoamFadeRate", 0, 20, 0.01)
			_control("Wave strength", v.foam, "_WaveFoamStrength", 0, 5, 0.01)
			_control("Coverage", v.foam, "_WaveFoamCoverage", 0, 1, 0.001)
			_control("Min wave LOD", v.foam, "_FilterWaves", 0, 7, 1)
			_control("Shore · m", v.foam, "_ShorelineFoamMaximumDepth", 0.01, 3, 0.001)
			_control("Priming · m", v.foam, "_ShorelineFoamPriming", 0, 20, 0.01)
			_control("Shore strength", v.foam, "_ShorelineFoamStrength", 0, 5, 0.01)
		3:
			_control("Level · m", v.fields, "level", -1, 1, 0.01)
			_control("Flow X · m/s", v.fields, "flow_x", -5, 5, 0.01)
			_control("Flow Z · m/s", v.fields, "flow_z", -5, 5, 0.01)
			_text(_row(), "Shore color   0 Off   1 Depth   2 Distance", 390)
			_control("Source", v.fields, "shore", 0, 2, 1)
			_control("Depth · m", v.fields, "distance", 0.01, 10, 0.01)
			_control("Falloff", v.fields, "falloff", 0.1, 10, 0.1)
			_control("Clip surface", v.fields, "clip", 0, 1, 1)
			_color_control("Water absorption", "absorption")
			_color_control("Water scattering", "scattering")
			_color_control("Shore absorption", "shore_absorption")
			_color_control("Shore scattering", "shore_scattering")
			_color_control("Albedo · RGBA", "paint")
		4:
			_control("Dynamic soft", v.shadow, "_DynamicSoftShadows", 0, 1, 1)
			_text(_row(), "Disable dynamic soft shadows for manual soft size.", 380)
			_control("Soft size · m", v.shadow, "_JitterDiameterSoft", 0, 32, 0.1)
			_control("Hard size · m", v.shadow, "_JitterDiameterHard", 0, 32, 0.1)
			_control("Soft weight", v.shadow, "_CurrentFrameWeightSoft", 0, 1, 0.01)
			_control("Hard weight", v.shadow, "_CurrentFrameWeightHard", 0, 1, 0.01)
		5:
			_control("Underwater", v.camera, "volume", 0, 1, 1)
			_control("Environment", v.camera, "environment", 0, 1, 1)
			_control("Light weight", v.camera, "weight", 0, 3, 0.01)
			_control("Cull tiles", v.camera, "culling", 0, 1, 1)
			_control("Visibility limit", v.camera, "limit", 0.000001, 0.01, 0.000001)
			_control("Meniscus", v.camera, "meniscus", 0, 1, 1)
			_control("Radius · m", v.camera, "radius", 0.001, 0.1, 0.001)
			_control("Refraction", v.camera, "refraction", 0, 1, 0.01)
			var island := _preview.sample_name == "Island" and _preview.example_guid.is_empty()
			if island:
				_text(_row(), "Planar   0 Off   1 On   2 Eco when still", 395)
			_control("Planar", v.camera, "mirror", 0, 2 if island else 1, 1)
			_text(_row(), "Reflection side   0 Both   1 Above   2 Below", 395)
			_control("Side", v.camera, "side", 0, 2, 1)
			_control("Foam glow", v.camera, "glow", 0, 1, 1)
		6:
			_control("Direct", v.optics, "_Crest_DirectTerm", 0, 10, 0.01)
			_control("Ambient", v.optics, "_Crest_AmbientTerm", 0, 10, 0.01)
			_control("Pinch SSS", v.optics, "_Crest_SSSEnabled", 0, 1, 1)
			_control("Intensity", v.optics, "_Crest_SSSIntensity", 0, 20, 0.01)
			_control("Pinch min", v.optics, "_Crest_SSSPinchMinimum", 0, 2, 0.01)
			_control("Pinch max", v.optics, "_Crest_SSSPinchMaximum", 0, 2, 0.01)
			_control("Pinch power", v.optics, "_Crest_SSSPinchFalloff", 0.01, 10, 0.01)
			_control("Sun power", v.optics, "_Crest_SSSDirectionalFalloff", 0.01, 10, 0.01)
			_control("Normals", v.optics, "_Crest_NormalMapStrength", 0, 2, 0.01)
			_control("Smoothness", v.optics, "_Crest_Smoothness", 0, 1, 0.01)
			_control("Far smooth", v.optics, "_Crest_SmoothnessFar", 0, 1, 0.01)
			_control("Fresnel", v.optics, "_Crest_Fresnel", 0, 10, 0.01)
			_control("Anisotropy", v.optics, "_Crest_Anisotropy", -0.99, 0.99, 0.01)
			_control("Water IOR", v.optics, "_Crest_RefractiveIndexOfWater", 1, 2, 0.01)
			_control("Refraction", v.optics, "_Crest_RefractionStrength", 0, 2, 0.01)
			_control("Internal", v.optics, "_Crest_TotalInternalReflectionIntensity", 0, 1, 0.01)
			_control("Caustics", v.optics, "_Crest_CausticsStrength", 0, 10, 0.01)
			_control("Foam normals", v.optics, "_Crest_FoamNormalStrength", 0, 5, 0.01)
			_control("Occlusion", v.optics, "_Crest_Occlusion", 0, 1, 0.01)
			_control("Submerged", v.optics, "_Crest_OcclusionUnderwater", 0, 1, 0.01)
			_control("Foam scale", v.optics, "_Crest_FoamScale", 0.1, 20, 0.1)
			_control("Feather", v.optics, "_Crest_FoamFeather", 0.01, 1, 0.01)
			_control("Glow", v.optics, "_Crest_FoamBioluminescenceIntensity", 0, 10, 0.1)
		7:
			_text(_row(), "Hull model    0 Probes    1 Align to normal", 390)
			_control("Model", v.lift, "model", 0, 1, 1)
			_control("Normal lift", v.lift, "normal_lift", 0, 20, 0.1)
			_control("Torque", v.lift, "torque", 0, 40, 0.1)
			_control("Angular drag", v.lift, "angular_drag", 0, 5, 0.01)
			_control("Downhill", v.lift, "downhill", 0, 2, 0.01)
			_control("Hull lift", v.lift, "probes", 0, 20, 0.1)
			_control("Slime lift", v.lift, "box", 0, 20, 0.1)
			_control("Side drag", v.lift, "drag_x", 0, 10, 0.1)
			_control("Up drag", v.lift, "drag_y", 0, 10, 0.1)
			_control("Forward drag", v.lift, "drag_z", 0, 10, 0.1)
