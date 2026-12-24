extends Node3D

var hud := CanvasLayer.new()
var _summary := Label.new()
var _hint := Label.new()
var _help := Label.new()
var _performance := Label.new()
var _sample_start_usec := 0
var _cpu_ms := 0.0
var _gpu_ms := 0.0
var _frames := 0
var _nest := Node3D.new()
var _bowl := Node3D.new()
var _meal: MeshInstance3D
var _sign: Label3D
var _drips: CPUParticles3D
var _spread := 0.0


func setup(at: Vector3, bag: Node3D) -> void:
	_nest.position = at
	add_child(_nest)
	var base := CylinderMesh.new()
	base.top_radius = 0.4
	base.bottom_radius = 0.44
	base.height = 0.055
	_add_part(_nest, base, Vector3.DOWN * 0.095, Color("615349"))
	_nest.add_child(_bowl)
	var cup := CylinderMesh.new()
	cup.top_radius = 0.34
	cup.bottom_radius = 0.19
	cup.height = 0.17
	_add_part(_bowl, cup, Vector3.ZERO, Color("a48060"))
	var rim := MeshInstance3D.new()
	rim.mesh = bag.pickup_mesh("fired_shell")
	rim.position = Vector3.UP * 0.1
	rim.scale = Vector3(0.365, 0.17, 0.365) / float(bag.settings.types.fired_shell.radius_m)
	_bowl.add_child(rim)
	_meal = MeshInstance3D.new()
	_meal.position = Vector3.UP * 0.21
	_meal.mesh = bag.pickup_mesh("berry")
	_bowl.add_child(_meal)
	_sign = _marker(_nest, Vector3.UP * 0.68, "", 8.0)
	hud.layer = 1
	add_child(hud)
	var stack := VBoxContainer.new()
	stack.name = "TopLeft"
	stack.position = Vector2(20, 18)
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation", 8)
	hud.add_child(stack)
	if DisplayServer.get_name() != "headless":
		_performance.name = "Performance"
		_add_card(stack, _performance, 14)
		_performance.custom_minimum_size.x = 320
		_performance.text = "FPS  --     Frame  -- ms\nPhysics  -- ms\nCPU Render  -- ms\nGPU Render  -- ms"
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	else:
		_performance.free()
		set_process(false)
	_add_card(stack, _summary, 16)
	_help.name = "Controls"
	_add_card(stack, _help, 14)
	_help.text = "WASD  Move     Space  Jump\nE  Take     Q  Drop     C  Eat     G  Kiln\nX  Core     V  Bowl     B  Bag\nTab  Forms   ·   Water + Ctrl  Squeeze\nPrimitive   ·   RMB  Tap / hold to pounce\nMMB  Hold to guard, release on hit\nWater   ·   LMB  Whip     RMB  Marble"
	_card(_hint, Control.PRESET_CENTER_TOP, Vector2(0, 108), 17)


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	if _sample_start_usec == 0:
		_sample_start_usec = now
		return
	var viewport := get_viewport().get_viewport_rid()
	_cpu_ms += RenderingServer.viewport_get_measured_render_time_cpu(viewport)
	_gpu_ms += RenderingServer.viewport_get_measured_render_time_gpu(viewport)
	_frames += 1
	var elapsed_usec := now - _sample_start_usec
	if elapsed_usec < 250_000:
		return
	var frame_ms := elapsed_usec / 1000.0 / _frames
	_performance.text = tr(
		"FPS  %d     Frame  %.2f ms\nPhysics  %.2f ms\nCPU Render  %.2f ms\nGPU Render  %s ms"
	) % [
		roundi(1000.0 / frame_ms), frame_ms,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		_cpu_ms / _frames,
		"%.2f" % (_gpu_ms / _frames) if _gpu_ms > 0.0 else "--",
	]
	_sample_start_usec = now
	_cpu_ms = 0.0
	_gpu_ms = 0.0
	_frames = 0


func _card(label: Label, anchor: Control.LayoutPreset, offset: Vector2, size_px: int) -> void:
	_add_card(hud, label, size_px)
	label.set_anchors_and_offsets_preset(anchor)
	label.position += offset
	if anchor == Control.PRESET_CENTER_TOP:
		label.grow_horizontal = Control.GROW_DIRECTION_BOTH


func _add_card(parent: Node, label: Label, size_px: int) -> void:
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("172f39ed")
	bg.set_corner_radius_all(12)
	bg.set_content_margin_all(13)
	bg.border_color = Color("4c707d")
	bg.set_border_width_all(1)
	label.add_theme_stylebox_override("normal", bg)
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", Color("eef8fa"))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)


func show_meal(pool: bool, nutrition: int, food: Mesh) -> void:
	_meal.visible = not pool and nutrition > 0
	if _meal.visible:
		_meal.mesh = food
	if pool and _sign.text != "Fully grown":
		_sign.text = "Pool   ·   V  Pour"


func _marker(host: Node3D, at: Vector3, text: String, reach: float) -> Label3D:
	var label := Label3D.new()
	label.position = at
	label.text = text
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 34
	label.pixel_size = 0.003
	label.visibility_range_end = reach
	host.add_child(label)
	return label


func _add_part(host: Node3D, shape: PrimitiveMesh, at: Vector3, color: Color) -> MeshInstance3D:
	var model := MeshInstance3D.new()
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	shape.material = material
	model.mesh = shape
	model.position = at
	host.add_child(model)
	return model


func draw_water(player: Node3D, immersed: bool) -> void:
	if _drips and (player.form_id != "primitive" or immersed or player.water_amount <= 0.0):
		_drips.emitting = false
	if player.form_id not in ["primitive", "water"]:
		return
	var fill: float = player.water_amount / player.evolution.capacity
	var primitive: bool = player.form_id == "primitive"
	var digesting: bool = player.gel_time_left > 0.0
	var squeeze := float(Input.is_action_pressed("crawl")) * (0.45 if primitive else 1.0)
	_spread = move_toward(_spread, maxf(player.water_pulse, squeeze), get_physics_process_delta_time() * 4.0)
	var material: ShaderMaterial = player.body.body_surface_material()
	material.set_shader_parameter("retained_water", Vector3(fill if primitive else 0.0,
			fill if digesting or not primitive else 0.0, _spread))
	if not primitive or immersed or fill <= 0.0:
		return
	if not _drips:
		_drips = CPUParticles3D.new()
		_drips.local_coords = false
		_drips.lifetime = 0.28
		_drips.gravity = Vector3.DOWN * 9.81
		_drips.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		_drips.emission_sphere_radius = 0.16
		var drop := SphereMesh.new()
		drop.radius = 0.032
		drop.height = 0.085
		var wet := StandardMaterial3D.new()
		wet.albedo_color = Color("78bfeb")
		wet.roughness = 0.1
		drop.material = wet
		_drips.mesh = drop
		add_child(_drips)
	_drips.global_position = player.body.body_center() - player.body.body_velocity().normalized() * 0.4 - Vector3.UP * 0.18
	var count := 1 if digesting else 5
	if _drips.amount != count:
		_drips.amount = count
	_drips.emitting = true


func draw_core(material: ShaderMaterial, center: Vector3, volume: float, mature: bool, pulse := 0.0) -> void:
	var scale_factor := pow(volume, 1.0 / 3.0)
	var radius := (0.13 if mature else 0.105) * scale_factor * (1.0 + 0.55 * sin(PI * pulse))
	material.set_shader_parameter("cargo_color", Color("ffb36a"))
	var right := get_viewport().get_camera_3d().global_basis.x
	var point := center + (right * 0.235 + Vector3.UP * 0.16) * scale_factor
	material.set_shader_parameter("cargo_sphere", Vector4(point.x, point.y, point.z, radius))


## Hide the world label only when a nearer companion covers its text.
func clear_faces(residents: Array) -> void:
	var alpha := 1.0 if _label_clear(residents) else 0.0
	if _sign.modulate.a != alpha:
		_sign.modulate.a = alpha
		_sign.outline_modulate.a = alpha


func _label_clear(residents: Array) -> bool:
	var camera := get_viewport().get_camera_3d()
	if residents.is_empty() or camera == null:
		return true
	var label := camera.to_local(_sign.global_position)
	for child in residents:
		var face := camera.to_local(child.global_position)
		if face.z >= -0.01 or face.z <= label.z:
			continue
		var delta := face - label * (face.z / label.z)
		if absf(delta.x) < 0.95 and absf(delta.y) < child._body.scale.y + 0.08:
			return false
	return true


func refresh(hint: String, preview: bool, mature: bool, home: int, capacity: int,
		ready_bowl: bool, full: bool, grown: bool, counts: Dictionary) -> void:
	_summary.text = tr("Core %s    ·    Home %d/%d\nSunberry  %d     Clay  %d     Shell  %d") % [
			"II" if mature else "I", home, capacity,
			counts.get("berry", 0), counts.get("clay", 0), counts.get("fired_shell", 0)]
	_hint.visible = not hint.is_empty()
	if _hint.text != hint:
		_hint.text = hint
		_hint.reset_size()
		_hint.offset_left = -_hint.size.x * 0.5
		_hint.offset_right = _hint.get_minimum_size().x * 0.5
		_hint.add_theme_color_override("font_color", Color("ffcf97") if preview else Color("eef8fa"))
	_bowl.visible = ready_bowl
	_meal.visible = full
	if grown:
		_sign.text = "Fully grown"
	elif ready_bowl:
		_sign.text = "Bowl   ·   Full" if full else "Bowl   ·   V  Feed"
	else:
		_sign.text = "Nest   ·   V  Place shell"
