extends GridContainer

## Gameplay viewport only. Keep the HUD and the window at their native size.
const Rig := preload("res://scripts/render/islet_sunset.gd")
const Sounds := preload("res://data/GameAudio.tres")
const SCALES := [1.0, 0.75, 2.0 / 3.0, 0.5]
const FILTER_SETTING := "rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality"
const PROFILE := "user://slime_graphics.cfg"

var profile_path := PROFILE
var _rig: Rig
var _scale := OptionButton.new()
var _msaa := OptionButton.new()
var _shadows := OptionButton.new()
var _grass := OptionButton.new()
var _sun_denoise := OptionButton.new()
var _sun_history: RefCounted
var _indirect := OptionButton.new()
var _ray := OptionButton.new()
var _slime_ssr := OptionButton.new()
var _wet_ssr := OptionButton.new()
var _original_scale: float
var _original_msaa: Viewport.MSAA


func setup(rig: Rig) -> void:
	name = "Graphics"
	columns = 4
	_rig = rig
	var view := get_viewport()
	_original_scale = view.scaling_3d_scale
	_original_msaa = view.msaa_3d
	_option(_scale, "RenderScale", "内部渲染分辨率。仅缩放 3D 画面，界面保持清晰。")
	_option(_msaa, "MSAA", "多重采样抗锯齿。降低采样数可以减轻显卡负担。")
	_option(_shadows, "Shadows", "平衡档和高档保留 30 米日影，并为附近 2 或 4 盏王国灯具投影。低档只保留 18 米日影。")
	_option(_sun_denoise, "SunDenoise", "累积多帧日影，减少半影颗粒。独立于 TAA，会增加显卡开销。")
	_sun_denoise.add_item("日影降噪 关")
	_sun_denoise.add_item("日影降噪 开")
	if ClassDB.class_exists(&"SlimeSunShadows") and RenderingServer.get_current_rendering_method() == "forward_plus":
		_sun_history = ClassDB.instantiate(&"SlimeSunShadows")
	else:
		_sun_denoise.tooltip_text = "需要支持阴影降噪的 Forward+ 项目引擎。"
	_option(_indirect, "Indirect", "SSIL 保留近处反射光。SDFGI 增加视野外的动态反射光，显卡开销较高。")
	_indirect.add_item("SSIL")
	_indirect.add_item("+ SDFGI")
	# Preserve the saved 0/1 values. Bit 0 enables shadows and bit 1 reflections.
	_option(_ray, "RayShadows", "实验性光追。阴影缓存固定灯光的遮挡，反射逐帧追踪盔甲与湿路。两项可同时启用。")
	_ray.add_item("RT Off")
	_ray.add_item("RT 阴影")
	_ray.add_item("RT 反射")
	_ray.add_item("RT 两项")
	_option(_slime_ssr, "SlimeSSR", "原始和水形态反射周围景物，结合屏幕反射、折射和气泡透光。无需硬件光追。")
	_slime_ssr.add_item("胶体反射 关")
	_slime_ssr.add_item("胶体反射 开")
	_option(_wet_ssr, "WetSSR", "场景 SSR 反射可见建筑和路人。场景+胶体补充主角倒影。加探针还能在湿石上补充画面外的街景，更新时会增加开销。")
	_wet_ssr.add_item("SSR 关")
	_wet_ssr.add_item("场景+胶体")
	_wet_ssr.add_item("场景 SSR")
	_wet_ssr.add_item("场景+胶体+探针")
	_option(_grass, "GrassQuality", "Low grows grass in patches. Medium covers the meadow evenly. High keeps full density and moving grass shadows when shadows are enabled.")
	_grass.add_item("Grass  Low")
	_grass.add_item("Grass  Medium")
	_grass.add_item("Grass  High")
	if not preload("res://scripts/render/lamp_visibility.gd").supported():
		_ray.disabled = true
		_ray.tooltip_text = "当前设备或图形后端不支持硬件光追管线。"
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
	_restore(config, _sun_denoise, 0)
	_restore(config, _indirect, 0)
	if not _ray.disabled:
		_restore(config, _ray, 0)
	_restore(config, _slime_ssr, 0)
	_restore(config, _wet_ssr, 1)
	_restore(config, _grass, Rig.Grass.HIGH)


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


static func saved_slime_ssr(path := PROFILE) -> bool:
	var config := ConfigFile.new()
	if config.load(path) != OK:
		return false
	var value: Variant = config.get_value("graphics", "SlimeSSR", 0)
	return value is int and value == 1


func _restore(config: ConfigFile, button: OptionButton, fallback: int) -> void:
	var index: Variant = config.get_value("graphics", button.name, fallback)
	button.select(index if index is int and index >= 0 and index < button.item_count else fallback)
	_apply(button)


func _apply(button: OptionButton) -> void:
	if button == _scale:
		get_viewport().scaling_3d_scale = SCALES[button.selected]
	elif button == _msaa:
		get_viewport().msaa_3d = button.selected as Viewport.MSAA
	elif button == _indirect:
		_rig.set_indirect_light(button.selected == 1)
	elif button == _ray:
		_rig.set_ray_shadows(bool(button.selected & 1))
		_rig.set_ray_reflections(bool(button.selected & 2))
	elif button == _slime_ssr:
		_rig.set_slime_ssr(button.selected == 1)
	elif button == _wet_ssr:
		_rig.set_wet_surface_ssr(button.selected != 0, button.selected in [1, 3], button.selected == 3)
	elif button == _shadows:
		_rig.set_shadows(button.selected as Rig.Shadows)
	elif button == _grass:
		_rig.grass_quality = button.selected as Rig.Grass
	if button == _shadows or button == _sun_denoise:
		_sun_denoise.disabled = _sun_history == null or _shadows.selected == Rig.Shadows.OFF
		if _sun_history:
			var enabled := not _sun_denoise.disabled and _sun_denoise.selected == 1
			_sun_history.call(&"set_enabled", get_viewport().get_viewport_rid(), enabled)


func _change(_index: int, button: OptionButton) -> void:
	_apply(button)
	Sounds.play_ui(self, "ui_select")
	var config := ConfigFile.new()
	for option: OptionButton in [_scale, _msaa, _shadows, _sun_denoise, _indirect, _ray, _slime_ssr, _wet_ssr, _grass]:
		config.set_value("graphics", option.name, option.selected)
	if config.save(profile_path) != OK:
		push_warning("Could not save graphics settings. Changes apply to this session only.")


func _exit_tree() -> void:
	_sun_history = null
	# The shadow filter belongs to the rendering server, not the directional light.
	if _rig != null:
		RenderingServer.directional_soft_shadow_filter_set_quality(ProjectSettings.get_setting(FILTER_SETTING))
		get_viewport().scaling_3d_scale = _original_scale
		get_viewport().msaa_3d = _original_msaa
