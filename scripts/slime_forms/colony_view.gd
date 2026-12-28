extends Node3D

const Overhead := preload("res://scripts/ui/overhead_text.gd")
const Budget := preload("res://scripts/activity/particles.gd")

const UI := preload("res://scripts/ui/gm_theme.gd")

var hud := CanvasLayer.new()
var _hint := Label.new()
var _nest := Node3D.new()
var _bowl := Node3D.new()
var _meal: MeshInstance3D
var _sign: Overhead
var _drips: CPUParticles3D
var _budget: Budget
var _drops: Budget.Claim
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
	preload("res://scripts/environment/survival_finish.gd").paint(rim, "outpost_masonry",
			Color(bag.settings.types.fired_shell.color))
	_bowl.add_child(rim)
	_meal = MeshInstance3D.new()
	_meal.position = Vector3.UP * 0.21
	preload("res://scripts/environment/survival_finish.gd").display(_meal, bag.pickup_mesh("berry"))
	_bowl.add_child(_meal)
	_sign = _marker(_nest, Vector3.UP * 0.68, "", 8.0)
	hud.layer = 1
	add_child(hud)
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud.add_child(_hint)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint.position.y = 74
	get_viewport().size_changed.connect(_fit_hud)
	_fit_hud()


func _fit_hud() -> void:
	var size := get_viewport().get_visible_rect().size
	var factor := clampf(minf(size.x / 1920.0, size.y / 1080.0), 0.93, 1.8)
	var px := roundi(17 * factor)
	_hint.add_theme_font_size_override("font_size", px)
	_hint.add_theme_stylebox_override("normal", UI.frame(px, roundi(px * 0.58), true))
	_hint.add_theme_constant_override("line_spacing", roundi(3 * factor))
	_hint.reset_size()


func show_meal(pool: bool, nutrition: int, food: Mesh) -> void:
	_meal.visible = not pool and nutrition > 0
	if _meal.visible and _meal.mesh != food:
		preload("res://scripts/environment/survival_finish.gd").display(_meal, food)
	if pool and _sign.text != "Fully grown":
		_sign.text = ""


func _marker(host: Node3D, at: Vector3, text: String, reach: float) -> Overhead:
	var label := Overhead.new()
	label.position = at
	label.text = text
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
	preload("res://scripts/environment/survival_finish.gd").paint(model, "outpost_masonry", color)
	host.add_child(model)
	return model


func draw_water(player: Node3D, immersed: bool) -> void:
	if _drips and (player.form_id != "primitive" or immersed or player.water_amount <= 0.0):
		_drips.emitting = false
		if _drops and _drops.demand:
			_budget.resize(_drops, 0)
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
		_drips.scale_amount_min = 0.36
		_drips.randomness = 0.65
		drop.radius = 0.019
		drop.height = 0.052
		drop.radial_segments = 12
		drop.rings = 6
		var wet := ShaderMaterial.new()
		wet.shader = preload("res://assets/shaders/environment/rock_droplet.gdshader")
		drop.material = wet
		_drips.mesh = drop
		add_child(_drips)
		var activity := preload("res://scripts/activity/runtime.gd").find(self)
		if activity:
			_budget = activity.particles
			_drops = _budget.register(_drips, Budget.Tier.LOCAL, 0)
	_drips.global_position = player.body.body_center() - player.body.body_velocity().normalized() * 0.4 - Vector3.UP * 0.18
	var count := 1 if digesting else 5
	if _drops:
		_budget.resize(_drops, count)
		count = _drops.granted
		if not count:
			_drips.emitting = false
			return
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
	if not _sign.label:
		return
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


func refresh(hint: String, preview: bool, ready_bowl: bool, full: bool, grown: bool) -> void:
	_hint.visible = not hint.is_empty()
	if _hint.text != hint:
		_hint.text = hint
		_hint.reset_size()
		_hint.offset_left = -_hint.size.x * 0.5
		_hint.offset_right = _hint.get_minimum_size().x * 0.5
		_hint.add_theme_color_override("font_color", UI.GOLD if preview else UI.TEXT)
	_bowl.visible = ready_bowl
	if grown:
		_sign.text = "Fully grown"
	else:
		_sign.text = "Bowl   ·   Full" if ready_bowl and full else ""
