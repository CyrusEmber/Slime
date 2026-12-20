extends HBoxContainer

## Gameplay viewport only. Keep the HUD and the window at their native size.
const Rig := preload("res://scripts/render/islet_sunset.gd")
const Sounds := preload("res://data/GameAudio.tres")
const SCALES := [1.0, 0.75, 2.0 / 3.0, 0.5]
const FILTER_SETTING := "rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality"

var profile_path := "user://slime_graphics.cfg"
var _rig: Rig
var _scale := OptionButton.new()
var _msaa := OptionButton.new()
var _shadows := OptionButton.new()
var _original_scale: float
var _original_msaa: Viewport.MSAA


func setup(rig: Rig) -> void:
	name = "Graphics"
	_rig = rig
	var view := get_viewport()
	_original_scale = view.scaling_3d_scale
	_original_msaa = view.msaa_3d
	_option(_scale, "RenderScale", "内部渲染分辨率。仅缩放 3D 画面，界面保持清晰。")
	_option(_msaa, "MSAA", "多重采样抗锯齿。降低采样数可以减轻显卡负担。")
	_option(_shadows, "Shadows", "太阳阴影。平衡档保留 30 米投影，低档缩短至 18 米。")
	_scale.item_count = SCALES.size()
	_update_sizes()
	view.size_changed.connect(_update_sizes)
	for label in ["Off", "2×", "4×"]:
		_msaa.add_item("MSAA  " + label)
	for label in ["Off", "Low", "Balanced", "High"]:
		_shadows.add_item("Shadows  " + label)
	var config := ConfigFile.new()
	if config.load(profile_path) != OK:
		config.clear()
	_restore(config, _scale, 0)
	_restore(config, _msaa, Viewport.MSAA_4X)
	_restore(config, _shadows, Rig.Shadows.BALANCED)


func _option(button: OptionButton, id: String, hint: String) -> void:
	button.name = id
	button.tooltip_text = hint
	button.accessibility_name = id
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.item_selected.connect(_change.bind(button))
	add_child(button)


func _update_sizes() -> void:
	var size := get_viewport().get_visible_rect().size
	for i in SCALES.size():
		var pixels := Vector2i(size * float(SCALES[i]))
		_scale.set_item_text(i, "3D  %d×%d  ·  %d%%" % [pixels.x, pixels.y, roundi(SCALES[i] * 100)])


func _restore(config: ConfigFile, button: OptionButton, fallback: int) -> void:
	var index: Variant = config.get_value("graphics", button.name, fallback)
	button.select(index if index is int and index >= 0 and index < button.item_count else fallback)
	_apply(button)


func _apply(button: OptionButton) -> void:
	if button == _scale:
		get_viewport().scaling_3d_scale = SCALES[button.selected]
	elif button == _msaa:
		get_viewport().msaa_3d = button.selected as Viewport.MSAA
	else:
		_rig.set_shadows(button.selected as Rig.Shadows)


func _change(_index: int, button: OptionButton) -> void:
	_apply(button)
	Sounds.play_ui(self, "ui_select")
	var config := ConfigFile.new()
	for option: OptionButton in [_scale, _msaa, _shadows]:
		config.set_value("graphics", option.name, option.selected)
	if config.save(profile_path) != OK:
		push_warning("Could not save graphics settings. Changes apply to this session only.")


func _exit_tree() -> void:
	# The shadow filter belongs to the rendering server, not the directional light.
	if _rig != null:
		RenderingServer.directional_soft_shadow_filter_set_quality(ProjectSettings.get_setting(FILTER_SETTING))
		get_viewport().scaling_3d_scale = _original_scale
		get_viewport().msaa_3d = _original_msaa
