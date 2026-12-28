extends GridContainer

## Gameplay viewport only. Keep the HUD and the window at their native size.
signal timing_changed

const Quality := preload("res://scripts/render/frame_quality.gd")

const Rig := preload("res://scripts/render/islet_sunset.gd")
const Sounds := preload("res://data/GameAudio.tres")
const SCALES := [1.0, 0.75, 2.0 / 3.0, 0.5]
# Higher Godot values reduce the FSR sharpening strength on transparent edges.
const TEMPORAL_SHARPNESS := 1.25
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
var _original_mode: Viewport.Scaling3DMode
var _original_sharpness: float
var _quality := OptionButton.new()
var _quality_hint: String
var _history: RefCounted
var _loaded_temporal := false
var _fixed := true
var _measurable := false
var policy := Quality.new()


func setup(rig: Rig) -> void:
	name = "Graphics"
	columns = 4
	_rig = rig
	var view := get_viewport()
	_original_scale = view.scaling_3d_scale
	_original_msaa = view.msaa_3d
	_original_mode = view.scaling_3d_mode
	_original_sharpness = view.fsr_sharpness
	_measurable = RenderingServer.get_rendering_device() != null
	_fixed = _fixed_quality()
	_option(_scale, "RenderScale", "内部渲染分辨率。仅缩放 3D 画面，界面保持清晰。")
	_option(_msaa, "MSAA", "多重采样抗锯齿。降低采样数可以减轻显卡负担。")
	_option(_shadows, "Shadows", "Balanced and High keep sun shadows to 30 m and up to 2 or 4 local shadows. Low keeps sun shadows to 18 m and one indoor shadow.")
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
	_option(_quality, "QualityMode", "Auto targets 60 FPS using 3D scale or MSAA. Changing either manually locks both. FSR 2.2 starts on the next world load at up to 75% scale.")
	_quality_hint = _quality.tooltip_text
	_quality.add_item("Fixed quality")
	_quality.add_item("Dynamic resolution")
	_quality.add_item("Auto anti-aliasing")
	_quality.add_item("Auto quality")
	_quality.add_item("FSR 2.2  Fixed")
	_quality.add_item("FSR 2.2 + Auto")
	_quality.disabled = _fixed or not _measurable
	_quality.set_item_disabled(Quality.Mode.TEMPORAL, not _supports_temporal())
	_quality.set_item_disabled(Quality.Mode.TEMPORAL_AUTO, not _supports_temporal())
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
	var saved: Variant = config.get_value("graphics", "QualityMode", Quality.Mode.MANUAL)
	var choice := Quality.Mode.MANUAL
	if saved is int and saved >= 0 and saved < _quality.item_count:
		choice = saved as Quality.Mode
	if choice in [Quality.Mode.TEMPORAL, Quality.Mode.TEMPORAL_AUTO]:
		if not _supports_temporal():
			_scale.select(0)
			choice = Quality.Mode.MANUAL
		elif not _fixed:
			_loaded_temporal = true
	_quality.select(Quality.Mode.MANUAL if _quality.disabled else choice)
	_set_policy()


func _fixed_quality() -> bool:
	# Captures and scripted benchmarks always honor the reference settings.
	# A dedicated graphics test may opt in using its own disposable profile.
	var test_profile := OS.is_debug_build() and profile_path != PROFILE \
			and "--test-quality" in OS.get_cmdline_user_args()
	return not Engine.get_write_movie_path().is_empty() or "--fixed-quality" in OS.get_cmdline_user_args() \
			or (not test_profile and (get_tree().get_script() != null or OS.get_environment("SLIME_AUTOMATION") == "1"))


func _supports_temporal() -> bool:
	return _measurable and ClassDB.class_exists(&"SlimeTemporal") \
			and RenderingServer.get_current_rendering_method() == "forward_plus"


func _set_policy() -> void:
	var choice := _quality.selected
	# The first FSR2 draw can compile pipelines for several seconds. Only opt
	# in before the loading curtain lifts, never on an in-game pressure spike.
	var pending := choice in [Quality.Mode.TEMPORAL, Quality.Mode.TEMPORAL_AUTO] and not _loaded_temporal
	_quality.tooltip_text = "FSR 2.2 will start on the next world load." if pending else _quality_hint
	if pending:
		choice = Quality.Mode.MANUAL
	var view := get_viewport()
	policy.configure(choice, SCALES[_scale.selected], _msaa.selected, int(view.get_visible_rect().size.y),
			_supports_temporal(), _fixed or not _measurable)
	if policy.temporal:
		if not _history:
			_history = ClassDB.instantiate(&"SlimeTemporal")
			_history.attach(view.get_viewport_rid())
		view.fsr_sharpness = TEMPORAL_SHARPNESS
		view.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
	else:
		_history = null
		view.scaling_3d_mode = _original_mode
		view.fsr_sharpness = _original_sharpness
	_present()
	timing_changed.emit()


func _present() -> void:
	var view := get_viewport()
	view.scaling_3d_scale = policy.scale()
	view.msaa_3d = policy.samples()
	if _history:
		_history.invalidate()


func advance(gpu_ms: float) -> void:
	if policy.sample(gpu_ms):
		_present()
		if not policy.automatic:
			timing_changed.emit()


func cut(_center: Vector3) -> void:
	if _history:
		_history.invalidate()
	if policy.automatic:
		policy.forget_load()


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
	if policy.mode != Quality.Mode.MANUAL:
		_set_policy()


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
	if button == _msaa or button == _scale:
		_quality.select(Quality.Mode.MANUAL)
		_set_policy()
	elif button == _quality:
		_set_policy()
	else:
		_apply(button)
	Sounds.play_ui(self, "ui_select")
	var config := ConfigFile.new()
	for option: OptionButton in [_scale, _msaa, _shadows, _sun_denoise, _indirect, _ray, _slime_ssr, _wet_ssr, _grass, _quality]:
		config.set_value("graphics", option.name, option.selected)
	if config.save(profile_path) != OK:
		push_warning("Could not save graphics settings. Changes apply to this session only.")


func _exit_tree() -> void:
	_sun_history = null
	_history = null
	# The shadow filter belongs to the rendering server, not the directional light.
	if _rig != null:
		RenderingServer.directional_soft_shadow_filter_set_quality(ProjectSettings.get_setting(FILTER_SETTING))
		get_viewport().scaling_3d_mode = _original_mode
		get_viewport().fsr_sharpness = _original_sharpness
		get_viewport().scaling_3d_scale = _original_scale
		get_viewport().msaa_3d = _original_msaa
