extends Node

## Gameplay-only controls around the shared soft-body and jump editors.
const GMTheme := preload("res://scripts/ui/gm_theme.gd")
const LocalizedText := preload("res://scripts/ui/localized_text.gd")
const Sounds := preload("res://data/GameAudio.tres")
const IslandWeather := preload("res://scripts/environment/island_weather.gd")
const FORMS := {
	"primitive": "Primitive", "water": "Water form", "stone": "Armor", "rock": "Rock", "fire": "Fire", "resonance": "Resonance",
}

const ActorLOD := preload("res://scripts/ai/actor_lod.gd")
const Runtime := preload("res://scripts/activity/runtime.gd")


class ActivityStats extends Label:
	var service: Runtime

	func _get_tooltip(_at: Vector2) -> String:
		if not service or not service.audit:
			return tr(tooltip_text)
		var sample := service.audit
		var steps := maxi(1, Engine.get_physics_frames() - sample.start)
		var ai := sample.routine
		return "\n".join([
			tr("Sampled %d steps   ·   AI visits by level") % steps,
			"L0 %d    L1 %d    L2 %d    L3 %d    L4 %d" % Array(ai.levels),
			tr("Due %d    Selected %d (%d outside schedule)") % [ai.due, ai.delivered, ai.extra],
			tr("Urgent %d    Wakes %d    Longest gap %d steps    Poses due %d") % [
					ai.urgent, ai.wakes, ai.max_gap, sample.pose.due],
			tr("AI scheduling %.3f ms/step    Selection + action %.3f ms/step") % [
					ai.schedule_us * 0.001 / steps, ai.run_us * 0.001 / steps],
			tr("Crops %d/%d updates    Batches %d") % [
					sample.growth.delivered, sample.growth.due, sample.growth.batches],
			tr("Pickup candidates %d    Habitat visits %d") % [sample.pickups.visits, sample.habitats.visits],
		])

	func observe() -> void:
		if service:
			service.watch(&"gm", is_visible_in_tree())


var _culling: Button
var _proxies: Button
var _ai_stats := ActivityStats.new()
var _ai_tick := 0
const Graphics := preload("res://scripts/render/game_graphics.gd")
var _graphics: Graphics
var _performance := Label.new()
var _sample_start_usec := 0
var _cpu_ms := 0.0
var _gpu_ms := 0.0
var _vram := preload("res://scripts/render/vram_monitor.gd").new()
var _frames := 0
var _menu: CanvasLayer
var _player: Node3D
var _course: Node3D
var _island: Node3D
var _forms := HBoxContainer.new()
var _tools := HBoxContainer.new()
var _debug: Button
var _restart: Button
var _water_title := Label.new()
var _slider := HSlider.new()
var _burn := HSlider.new()
var _regions: Node
var _water_window: Window
var _tabs: TabContainer
var _editor_page: ScrollContainer
var _editor: Control
var _ocean: VBoxContainer
var _water_options: OptionButton
var _places: OptionButton
var _water_status: Label
var _island_shadows: CheckBox
var _helm_button: Button
var _weather_panel: PanelContainer
var _condition := Label.new()
var _auto_weather: Button
var _manual_weather: Button
var _hold_weather: Button
var _rain_clear: Button
var _day_label := Label.new()
var _day_time := HSlider.new()
var _day_pause: Button
var _day_speed := OptionButton.new()
var _audio_panel: Control


func setup(menu: CanvasLayer, player: Node3D) -> void:
	_menu = menu
	_player = player
	_course = player.get_parent()
	_island = _course.get_parent()
	var page := menu.get_node("Overlay/Center") as CenterContainer
	page.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	page.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	page.grow_vertical = Control.GROW_DIRECTION_END
	page.offset_left = -20
	page.offset_bottom = 20
	page.offset_right = -20
	page.offset_top = 20
	var content := page.get_node("Panel/Content") as VBoxContainer
	content.get_node("Header/Title").text = "Slime GM"
	menu.get_node("%Apply").theme_type_variation = "Primary"
	menu.get_node("%SaveJump").theme_type_variation = "Primary"
	content.get_node("Header/TestPreset").hide()
	content.get_node("Header/Defaults").text = "Defaults"
	menu.get_node("%ShowPhysics").text = "Slime GM"
	_performance.name = "Performance"
	_performance.position = Vector2(20, 20)
	_performance.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_performance.add_theme_color_override("font_color", GMTheme.MUTED)
	_performance.add_theme_stylebox_override("normal", GMTheme.box(GMTheme.INK, 10, 5, 4))
	LocalizedText.bind_text(_performance, "FPS  --     Frame  -- ms\nPhysics  -- ms\nCPU Render  -- ms\nGPU Render  -- ms\nXYZ  --  --  --\nView  --°  (0° = -Z)\nTime  --:--     Weather  --\nVRAM  --   Peak  -- MiB\nTex  --   Buf  -- MiB")
	_performance.visible = DisplayServer.get_name() != "headless"
	menu.add_child(_performance)
	_performance.visibility_changed.connect(_sync_diagnostics)
	_sync_diagnostics()
	_insert(content, _forms, 1)
	for id: String in FORMS:
		_button(_forms, id, FORMS[id], _select.bind(id))
	_insert(content, _tools, 2)
	_button(_tools, "Crawl", "Crawl", _course.toggle_crawl)
	_tools.get_node("Crawl").toggle_mode = true
	_button(content.get_node("Header"), "WeatherPanel", "Weather…", _toggle_weather)
	_button(content.get_node("Header"), "AudioPanel", "Audio…", _open_audio)
	if not player.volume_motion.is_empty():
		menu._motion_page = preload("res://scripts/debug/volume_motion_editor.gd").new()
		menu._overlay.add_child(menu._motion_page)
		menu._motion_page.setup(menu, player)
		_button(content.get_node("Header"), "MotionPanel", "Volume tuning", menu._motion_page.open)
	_regions = _island.get_node_or_null("OceanRegions")
	_button(_tools, "WaterPanel", "Water", _toggle_water).add_theme_color_override("font_color", GMTheme.BLUE)
	_button(_tools, "HUD", "HUD", _toggle_hud)
	_debug = _button(_tools, "Debug", "Debug", _sync_overhead_text)
	_debug.toggle_mode = true
	_debug.tooltip_text = "Show overhead text on characters and objects."
	var forces := preload("res://scripts/slime/slime_force_debug.gd").new()
	forces.name = "ForceDebug"
	forces.player = player
	forces.hide()
	menu.add_child(forces)
	menu.move_child(forces, menu.get_node("Overlay").get_index())
	var toggle := _button(_tools, "Forces", "Forces", func(): forces.visible = not forces.visible)
	toggle.toggle_mode = true
	toggle.tooltip_text = "显示软体受力、抓地上限和最近 5 秒曲线。关闭 {key.physics_menu} 后仍显示。"
	_button(_tools, "VSync", "VSync", _toggle_vsync).tooltip_text = "切换垂直同步，本次运行生效。"
	if _island.has_method("open_region_editor"):
		_button(_tools, "RegionEditor", "{key.region_editor}   区域编辑", _open_region_editor)
	if _island.has_method("toggle_chapel_trial") and not _island.is_pcg_entry():
		if _island.is_chapel_trial():
			_button(_tools, "ChapelTrial", "Leave chapel", _chapel_trial)
		else:
			_button(_tools, "ChapelTrial", "Chapel trial", _chapel_trial)
	_restart = _button(_tools, "Restart", "Restart", _confirm_restart)
	_restart.add_theme_color_override("font_color", Color("ffad9d"))
	_insert(content, HSeparator.new(), 3)
	_water_title.add_theme_color_override("font_color", GMTheme.MINT)
	_insert(content, _water_title, 4)
	var bar := HBoxContainer.new()
	_insert(content, bar, 5)
	_insert(content, _burn, 6)
	_burn.name = "BurnIntensity"
	_burn.max_value = 1.0
	_burn.step = 0.01
	_burn.value_changed.connect(_change_burn)
	_slider.name = "Pressure"
	_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slider.tooltip_text = menu.BODY_PARAMETERS.pressure_coefficient[5]
	bar.add_child(_slider)
	var field: SpinBox = menu._body_fields.pressure_coefficient
	field.share(_slider)
	_button(bar, "ResetPressure", "Reset", _reset_pressure).size_flags_horizontal = Control.SIZE_SHRINK_END
	for property in menu._body_fields:
		menu._body_fields[property].value_changed.connect(_preview.bind(property))
	_graphics = Graphics.new()
	_insert(content, _graphics, 3)
	_graphics.timing_changed.connect(_sync_diagnostics)
	player.spawned.connect(_graphics.cut)
	_graphics.setup(_island.get_node("WeatherRig"))
	var load_preset := _button(_graphics, "LoadActivity", "Load preset", _activity_preset.bind(false))
	load_preset.tooltip_text = "Preview user://activity_preview.json next physics step. Does not change saves."
	_button(_graphics, "UndoActivity", "Undo preset", _activity_preset.bind(true))
	var weather_row := HBoxContainer.new()
	_insert(content, weather_row, 3)
	_condition.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_condition.clip_text = true
	_condition.add_theme_color_override("font_color", GMTheme.BLUE)
	weather_row.add_child(_condition)
	_auto_weather = _button(weather_row, "AutoWeather", "Auto", _set_weather_mode.bind(true))
	_manual_weather = _button(weather_row, "ManualWeather", "Manual", _set_weather_mode.bind(false))
	_hold_weather = _button(weather_row, "HoldWeather", "Hold", _toggle_weather_hold)
	_rain_clear = _button(weather_row, "Weather", "Rain / Clear", _weather)
	for control in [_auto_weather, _manual_weather, _hold_weather, _rain_clear]:
		control.size_flags_horizontal = Control.SIZE_SHRINK_END
		control.toggle_mode = control != _rain_clear
	_hold_weather.tooltip_text = "暂停天气变化，昼夜继续。"
	_rain_clear.tooltip_text = "立即切换晴雨并进入手动模式。"
	_add_day_controls(content)
	_ai_stats.name = "AIStats"
	_ai_stats.tooltip_text = "Active actors, nearby actors and paused poses. Time covers selection and its action on decision steps."
	_ai_stats.mouse_filter = Control.MOUSE_FILTER_PASS
	_ai_stats.add_theme_color_override("font_color", GMTheme.MINT)
	var diagnostics := HBoxContainer.new()
	_insert(content, diagnostics, 3)
	_ai_stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	diagnostics.add_child(_ai_stats)
	_ai_stats.service = Runtime.find(_island) as Runtime
	_ai_stats.visibility_changed.connect(_ai_stats.observe)
	_ai_stats.observe()
	_culling = _button(diagnostics, "Occlusion", "Occlusion On", _toggle_occlusion)
	_proxies = _button(diagnostics, "Occluders", "Show occluders", _toggle_proxies)
	_proxies.tooltip_text = "Cyan terrain and orange structures. Hide the overlay before profiling."
	for button in [_culling, _proxies]:
		button.toggle_mode = true
		button.size_flags_horizontal = Control.SIZE_SHRINK_END
	_sync_occlusion()
	player.switch_blocked.connect(_blocked)
	get_viewport().size_changed.connect(_fit)
	_fit()


func _add_day_controls(content: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	_insert(content, row, 4)
	_day_label.add_theme_color_override("font_color", GMTheme.BLUE)
	row.add_child(_day_label)
	_day_time.name = "DayTime"
	_day_time.max_value = 1439
	_day_time.step = 1
	_day_time.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_day_time.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_day_time.tooltip_text = "拖动调整岛屿时间，暂停时也可调整。"
	_day_time.value_changed.connect(func(value: float): _island.weather.set_day_minute(int(value)))
	row.add_child(_day_time)
	_day_pause = _button(row, "DayPause", "Pause", func(): _island.weather.toggle_day_pause())
	_day_pause.size_flags_horizontal = Control.SIZE_SHRINK_END
	_day_pause.toggle_mode = true
	_day_pause.tooltip_text = "只暂停昼夜循环，天气和游戏照常运行。"
	_day_speed.name = "DaySpeed"
	_day_speed.focus_mode = Control.FOCUS_NONE
	_day_speed.tooltip_text = "昼夜倍速，1× 为 24 分钟一天。"
	for speed in IslandWeather.DAY_SPEEDS:
		_day_speed.add_item("%d×" % speed, speed)
	_day_speed.item_selected.connect(func(index: int):
		_island.weather.set_day_speed(_day_speed.get_item_id(index)))
	row.add_child(_day_speed)


func _sync_diagnostics() -> void:
	if not is_inside_tree():
		return
	var needed := _performance.is_visible_in_tree() or (_graphics and _graphics.policy.automatic)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), needed)
	_sample_start_usec = 0
	_frames = 0
	_cpu_ms = 0.0
	_gpu_ms = 0.0


func _sample_performance(gpu_ms: float) -> void:
	_vram.sample()
	# The player HUD can join the tree before the weather rig during loading.
	if not _island.weather:
		return
	var now := Time.get_ticks_usec()
	if _sample_start_usec == 0:
		_sample_start_usec = now
		return
	var viewport := get_viewport().get_viewport_rid()
	_cpu_ms += RenderingServer.viewport_get_measured_render_time_cpu(viewport)
	_gpu_ms += gpu_ms
	_frames += 1
	var elapsed_usec := now - _sample_start_usec
	if elapsed_usec < 250_000:
		return
	var frame_ms := elapsed_usec / 1000.0 / _frames
	var center: Vector3 = _player.body.body_center()
	var camera := get_viewport().get_camera_3d()
	if not camera:
		camera = _island.camera
	var forward := -camera.global_basis.z
	var heading := posmod(roundi(rad_to_deg(atan2(forward.x, -forward.z))), 360)
	var weather: IslandWeather = _island.weather
	var minute := _day_minute(weather)
	LocalizedText.bind_text(_performance,
		"FPS  %d     Frame  %.2f ms\nPhysics  %.2f ms\nCPU Render  %.2f ms\nGPU Render  %s ms\nXYZ  %.2f  %.2f  %.2f\nView  %d°  (0° = -Z)\nTime  %02d:%02d     Weather  %s\nVRAM  %.1f   Peak  %.1f MiB\nTex  %.1f   Buf  %.1f MiB", [
		roundi(1000.0 / frame_ms), frame_ms,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		_cpu_ms / _frames,
		"%.2f" % (_gpu_ms / _frames) if _gpu_ms > 0.0 else "--",
		center.x, center.y, center.z, heading,
		floori(minute / 60.0), minute % 60, _weather_key(weather),
		_vram.texture_mib + _vram.buffer_mib, _vram.peak_mib, _vram.texture_mib, _vram.buffer_mib,
	])
	_sample_start_usec = now
	_cpu_ms = 0.0
	_gpu_ms = 0.0
	_frames = 0


func _fit() -> void:
	var size := get_viewport().get_visible_rect().size
	var overlay := _menu.get_node("Overlay") as Control
	# Rasterize text at its final size. Scaling the overlay blurs glyphs and fine borders.
	var px := clampi(roundi(minf(size.y / 90.0, size.x / 160.0)) + 7, 14, 26)
	overlay.theme = GMTheme.build(px)
	_ai_stats.add_theme_font_size_override("font_size", maxi(12, px - 3))
	_performance.add_theme_font_size_override("font_size", maxi(13, px - 2))
	GMTheme.panel(overlay.get_node("Center/Panel"), px)
	# Leave room for the water physics fields at 720p.
	if size.y < 800:
		overlay.get_node("Center/Panel/Content").add_theme_constant_override("separation", 4)
	_day_label.custom_minimum_size.x = px * 7
	_day_pause.custom_minimum_size.x = px * 6
	GMTheme.panel(_menu.get_node("%JumpPage"), px)
	if _menu._motion_page:
		_menu._motion_page.fit(px)
	_menu._engine.custom_minimum_size.x = px * 9
	_menu._engine.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var engine_label := _menu._engine.get_parent().get_node("Label") as Label
	engine_label.size_flags_horizontal = Control.SIZE_FILL
	var width := 0.0
	for field in _menu._fields.get_children():
		if field is Label:
			width = maxf(width, field.get_minimum_size().x)
	engine_label.custom_minimum_size.x = width
	GMTheme.heading(_water_title, px, GMTheme.MINT)
	for page in [_menu._physics_page, _menu._jump_page]:
		page.offset_left = -20 - page.get_combined_minimum_size().x
		page.offset_right = -20
		page.offset_bottom = 20


func _insert(content: VBoxContainer, control: Control, index: int) -> void:
	content.add_child(control)
	content.move_child(control, index)


func _button(row: Control, id: String, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = id
	button.text = title
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(Sounds.play_ui.bind(self, "ui_select"))
	button.pressed.connect(action)
	row.add_child(button)
	return button


func _activity_preset(undo: bool) -> void:
	var service := Runtime.find(_island) as Runtime
	if not service:
		return
	var accepted := service.undo() if undo else service.reload_file()
	if accepted:
		_menu._status.text = "Preset rollback queued." if undo else "Preset queued."
	elif undo:
		_menu._status.text = "No previous preset."
	else:
		_menu._status.text = "Check the preset file."
		push_warning("activity_preview.json · %s" % service.error_field)
	_menu._status.show()


func _sync_occlusion() -> void:
	var enabled := get_viewport().use_occlusion_culling
	_culling.set_pressed_no_signal(enabled)
	_culling.text = "Occlusion On" if enabled else "Occlusion Off"
	_proxies.text = "Hide occluders" if _proxies.button_pressed else "Show occluders"


func _toggle_occlusion() -> void:
	get_viewport().use_occlusion_culling = _culling.button_pressed
	_sync_occlusion()


func _toggle_proxies() -> void:
	preload("res://scripts/render/occlusion_debug.gd").show_proxies(_island, _proxies.button_pressed)
	_sync_occlusion()


func _toggle_vsync() -> void:
	var disabled := DisplayServer.window_get_vsync_mode() == DisplayServer.VSYNC_DISABLED
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if disabled else DisplayServer.VSYNC_DISABLED)
	_sync_vsync()


func _sync_vsync() -> void:
	var disabled := DisplayServer.window_get_vsync_mode() == DisplayServer.VSYNC_DISABLED
	_tools.get_node("VSync").text = "VSync Off" if disabled else "VSync On"


func refresh() -> void:
	if _ai_stats.text.is_empty():
		_refresh_ai()
	_sync_vsync()
	_sync_occlusion()
	_sync_weather()
	var water: bool = _player.form_id == "water"
	for id: String in FORMS:
		var button := _forms.get_node(id) as Button
		button.disabled = not _player.profiles.has(id) or id == _player.form_id
		button.theme_type_variation = "ActiveForm" if id == _player.form_id else &""
		button.text = FORMS[id]
		button.tooltip_text = "" if _player.profiles.has(id) else "Unlock this form at the den."
	_tools.get_node("Crawl").set_pressed_no_signal(_course.anchor_crawl)
	_tools.get_node("Crawl").disabled = not water
	_restart.text = "Restart"
	_water_title.text = "Water pressure   ·   Live" if water else "Select Water to tune physics"
	_burn.visible = _player.form_id == "fire"
	if _burn.visible:
		_burn.set_value_no_signal(_player.burn_intensity)
		_change_burn(_burn.value)
	_slider.get_parent().visible = water
	_menu._fields.visible = water
	_menu._engine.get_parent().visible = water
	_menu._apply_button.visible = water
	_menu.get_node("%ShowJump").visible = water
	_menu.get_node("%Defaults").visible = water
	_menu._status.hide()
	if not _player.evolution.is_empty() and not _player.water_learned:
		_forms.get_node("water").disabled = true
		_forms.get_node("water").text = "Water (locked)"


func _refresh_ai() -> void:
	var now := Engine.get_physics_frames()
	var steps := maxi(1, now - _ai_tick)
	var active := 0
	var nearby := 0
	var sleeping := 0
	var decisions := 0
	var usec := 0
	var actors := _ai_stats.service.schedulers() if _ai_stats.service else get_tree().get_nodes_in_group(ActorLOD.GROUP)
	for actor: ActorLOD in actors:
		if not _island.is_ancestor_of(actor):
			continue
		if actor.last_tick >= now - 1 and actor.last_tick >= 0:
			active += 1
			nearby += int(actor.near)
			sleeping += int(actor.sleeping)
		decisions += actor.decisions
		usec += actor.decision_usec
		actor.decisions = 0
		actor.decision_usec = 0
	_ai_tick = now
	LocalizedText.bind_text(_ai_stats,
			"AI  %d    Near  %d    Poses off  %d    %d decisions/s    %.2f ms/step",
			[active, nearby, sleeping, roundi(float(decisions) * Engine.physics_ticks_per_second / steps),
			0.001 * usec / steps])


func _process(_delta: float) -> void:
	if _menu.get_node("Overlay").visible:
		if Engine.get_physics_frames() - _ai_tick >= 15:
			_refresh_ai()
		_sync_weather()
	var visible := _performance.is_visible_in_tree()
	var automatic := _graphics and _graphics.policy.automatic and not get_tree().paused
	if visible or automatic:
		var gpu_ms := RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
		if automatic:
			_graphics.advance(gpu_ms)
		if visible:
			_sample_performance(gpu_ms)


func _change_burn(value: float) -> void:
	_player.burn_intensity = value
	var state := "Weak" if value < 0.25 else "Normal" if value < 0.55 else "Strong" if value < 0.85 else "Overload"
	_water_title.text = tr("Fire   ·   %s   %d%%") % [tr(state), roundi(value * 100.0)]


func _select(id: String) -> void:
	if _player.profiles.has(id):
		_player.pending_form = id


func _blocked(_id: String) -> void:
	Sounds.play_ui(self, "ui_deny")
	_menu._status.text = "Not enough space to change form."
	_menu._status.show()


func _toggle_water() -> void:
	if _water_window and _water_window.visible:
		_water_window.hide()
		return
	var sea = _island.get_node_or_null("Water/Sea")
	if not sea or not sea.crest_preview.ready:
		_menu._status.text = "Water is still loading."
		_menu._status.show()
		return
	if not _water_window:
		_water_window = Window.new()
		_water_window.name = "WaterWindow"
		_water_window.title = "Slime GM  /  Water"
		_water_window.visible = false
		_water_window.force_native = true
		_water_window.transient = true
		_water_window.min_size = Vector2i(460, 360)
		var screen := DisplayServer.screen_get_usable_rect(get_window().current_screen)
		_water_window.size = Vector2i(660, mini(910, screen.size.y - 90))
		_water_window.position = screen.position + Vector2i(36, 48)
		_water_window.close_requested.connect(_water_window.hide)
		add_child(_water_window)
		var backdrop := ColorRect.new()
		backdrop.color = GMTheme.INK
		_water_window.add_child(backdrop)
		backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_tabs = TabContainer.new()
		_tabs.theme = GMTheme.build(18)
		_water_window.add_child(_tabs)
		_tabs.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		if _regions:
			_build_ocean(_water_page("Overview"))
		_editor_page = _water_page("Crest")
		_build_editor(sea)
	_water_window.show()
	_water_window.grab_focus()


func _water_page(title: String) -> ScrollContainer:
	var page := ScrollContainer.new()
	page.name = title
	page.follow_focus = true
	_tabs.add_child(page)
	return page


func _build_editor(sea: Node) -> void:
	if _editor:
		_editor_page.remove_child(_editor)
		_editor.queue_free()
	_editor = preload("res://scripts/debug/crest_panel.gd").new()
	_editor.setup_crest(sea.crest_preview)
	_editor.add_theme_stylebox_override("panel", GMTheme.frame(4, 4))
	_editor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_editor.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_editor_page.add_child(_editor)


func _build_ocean(page: ScrollContainer) -> void:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", GMTheme.frame(4, 4))
	page.add_child(panel)
	var margin := MarginContainer.new()
	for edge in ["top", "bottom", "left", "right"]:
		margin.add_theme_constant_override("margin_" + edge, 14)
	panel.add_child(margin)
	_ocean = VBoxContainer.new()
	_water_options = OptionButton.new()
	_places = OptionButton.new()
	_water_status = Label.new()
	margin.add_child(_ocean)
	_ocean.add_theme_constant_override("separation", 12)
	var title := Label.new()
	title.text = "Travel"
	GMTheme.title(title, 22)
	_ocean.add_child(title)
	for id in _regions.destinations:
		_places.add_item(id.trim_prefix("Examples_"))
		_places.set_item_metadata(_places.item_count - 1, id)
	_ocean.add_child(_places)
	var actions := HBoxContainer.new()
	_ocean.add_child(actions)
	_button(actions, "Travel", "Go", _travel).theme_type_variation = "Primary"
	_helm_button = _button(actions, "Helm", "Drive boat · {key.movement}", _helm)
	_helm_button.disabled = not _regions.presets.has("Boat")
	_ocean.add_child(HSeparator.new())
	var caption := Label.new()
	caption.text = "Global water preset"
	GMTheme.title(caption, 22)
	_ocean.add_child(caption)
	for id in _regions.presets:
		_water_options.add_item(id.trim_prefix("Examples_"))
		_water_options.set_item_metadata(_water_options.item_count - 1, id)
	_ocean.add_child(_water_options)
	_island_shadows = CheckBox.new()
	_island_shadows.text = "Island · ShadowLod"
	_island_shadows.button_pressed = _regions.sea.island_shadows
	_ocean.add_child(_island_shadows)
	_button(_ocean, "ApplyWater", "Apply to ocean", _apply_water).theme_type_variation = "Primary"
	_water_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ocean.add_child(_water_status)
	_water_status.add_theme_color_override("font_color", GMTheme.MINT)
	_ocean.add_child(HSeparator.new())
	var foam := Label.new()
	foam.text = "Shallow water"
	GMTheme.title(foam, 22)
	_ocean.add_child(foam)
	_foam_slider("ShallowShoreFoam", "Shoreline foam", "shallow_shore_share", 100.0,
			"Share of Crest > Foam > Shore strength retained in shallow water.")
	_foam_slider("ShallowFoamGain", "Simulation foam", "shallow_foam_gain", 300.0,
			"100% uses Beach strength 0.5 and River strength 0.3. Does not affect shoreline foam.")
	_water_status.text = "Active   ·   Island"
	var note := Label.new()
	note.text = "Travel keeps your water settings.\nBeach and River run with every preset."
	note.add_theme_color_override("font_color", GMTheme.MUTED)
	_ocean.add_child(note)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _foam_slider(id: String, title: String, property: String, maximum: float, hint: String) -> void:
	var label := Label.new()
	label.text = title
	_ocean.add_child(label)
	var row := HBoxContainer.new()
	_ocean.add_child(row)
	var slider := HSlider.new()
	slider.name = id
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.max_value = maximum
	slider.step = 0.1
	slider.value = _regions.sea.get(property) * 100.0
	slider.tooltip_text = hint
	row.add_child(slider)
	var percent := SpinBox.new()
	percent.suffix = "%"
	percent.custom_minimum_size.x = 110
	row.add_child(percent)
	slider.share(percent)
	slider.value_changed.connect(func(value: float) -> void:
		_regions.sea.set(property, value / 100.0))


func _resume_game() -> void:
	if _menu.get_node("Overlay").visible:
		_menu._close()
	get_window().grab_focus()


func _open_region_editor() -> void:
	_resume_game()
	_island.open_region_editor()


func _chapel_trial() -> void:
	_resume_game()
	_island.toggle_chapel_trial()


func _travel() -> void:
	_resume_game()
	_regions.travel(_places.get_item_metadata(_places.selected))
	_helm_button.text = "Drive boat · {key.movement}"


func _helm() -> void:
	_resume_game()
	_regions.drive(not _regions.driving)
	_helm_button.text = "Leave helm" if _regions.driving else "Drive boat · {key.movement}"


func _apply_water() -> void:
	var id: String = _water_options.get_item_metadata(_water_options.selected)
	var apply := _ocean.get_node("ApplyWater") as Button
	apply.disabled = true
	var place := StringName(id.trim_prefix("Examples_"))
	LocalizedText.bind_text(_water_status, "Loading   ·   %s", [place])
	_regions.sea.island_shadows = _island_shadows.button_pressed
	if await _regions.select_water(id):
		_build_editor(_regions.sea)
		LocalizedText.bind_text(_water_status, "Active   ·   %s", [place])
	else:
		LocalizedText.bind_text(_water_status, "Could not load %s", [place])
	apply.disabled = false


func _day_minute(weather: IslandWeather) -> int:
	return floori(weather.hour() * 60.0 + 1e-8) % 1440


func _weather_key(weather: IslandWeather) -> StringName:
	var phase: String = weather.schedule.phase if weather.schedule.automatic else weather.state.preset
	return &"Clear" if phase == "sunset" else StringName(phase.capitalize())


func _sync_weather() -> void:
	var weather: IslandWeather = _island.weather
	if not weather:
		return
	var minute := _day_minute(weather)
	_day_label.text = tr("Time  ·  %02d:%02d") % [floori(minute / 60.0), minute % 60]
	_day_time.set_value_no_signal(minute)
	_day_time.editable = weather.can_edit_day()
	_day_pause.disabled = not _day_time.editable
	_day_speed.disabled = not _day_time.editable
	_day_pause.text = "Resume" if weather.day_paused else "Pause"
	_day_pause.set_pressed_no_signal(weather.day_paused)
	_day_speed.select(_day_speed.get_item_index(weather.day_speed))
	var automatic: bool = weather.schedule.automatic
	_condition.text = tr("Weather  ·  ") + tr(_weather_key(weather))
	_auto_weather.set_pressed_no_signal(automatic)
	_manual_weather.set_pressed_no_signal(not automatic)
	_hold_weather.set_pressed_no_signal(weather.state.held)
	for control in [_auto_weather, _manual_weather, _hold_weather, _rain_clear]:
		control.disabled = weather.replaying


func _set_weather_mode(automatic: bool) -> void:
	_island.weather.set_automatic(automatic)
	_sync_weather()


func _toggle_weather_hold() -> void:
	_island.weather.inspect("held", float(not _island.weather.state.held))
	_sync_weather()


func _weather() -> void:
	_island.set_weather("sunset" if _island.weather.state.air.rain > 0.0 else "rainy")
	_sync_weather()


func _open_audio() -> void:
	if not _audio_panel:
		_audio_panel = preload("res://scripts/audio/audio_editor.gd").new()
		_menu.get_node("Overlay").add_child(_audio_panel)
	if _weather_panel:
		_weather_panel.hide()
	_audio_panel.open()


func _toggle_weather() -> void:
	if _weather_panel == null:
		_weather_panel = preload("res://scripts/debug/weather_panel.gd").new()
		_menu.get_node("Overlay").add_child(_weather_panel)
		_weather_panel.setup(_island.weather)
	_weather_panel.visible = not _weather_panel.visible


func _sync_overhead_text() -> void:
	const Overhead := preload("res://scripts/ui/overhead_text.gd")
	if _debug.button_pressed:
		_island.set_meta(Overhead.ENABLED, true)
	else:
		_island.remove_meta(Overhead.ENABLED)
	for anchor in get_tree().get_nodes_in_group(Overhead.GROUP):
		if _island.is_ancestor_of(anchor):
			anchor.request_debug(_island)


func _toggle_hud() -> void:
	var hud: CanvasLayer = _course.colony.hud
	hud.visible = not hud.visible


func _confirm_restart() -> void:
	if _restart.text == "Restart":
		_restart.text = "Confirm?"
	else:
		_menu._close()
		_island._restart()


func _reset_pressure() -> void:
	_slider.value = _menu._body_defaults.pressure_coefficient


func _preview(value: float, property: String) -> void:
	if _player.form_id != "water":
		return
	_menu._status.hide()
	if property == "pressure_coefficient":
		_player.profiles.water.body.pressure = value
		_menu._slime.set_configured_pressure(value)
	elif property == "damping_coefficient":
		_player.profiles.water.body.damping = value
		_menu._slime.damping_coefficient = value
	_menu._update_apply_button(_menu._engine.selected)
