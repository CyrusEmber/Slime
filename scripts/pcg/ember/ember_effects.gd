extends Node3D

const ASH := preload("res://assets/shaders/ember/ash.gdshader")
const RING := preload("res://data/ember/ember_halo.obj")
const DURATION := 1.2
const FLIGHT := 6.0
const ANGULAR_RADIUS := 5.9
const FILAMENT_PAIRS := 128

var shell := ShaderMaterial.new()
var halo := MeshInstance3D.new()
var bronze := ShaderMaterial.new()
var haze := ShaderMaterial.new()
var filaments := ShaderMaterial.new()
var _sun_materials := [shell, bronze, haze, filaments]
var sparks := MultiMesh.new()
var streams: Array[Dictionary] = []
var elapsed := 0.0
var _age := DURATION
var _body: Node3D
var _material: ShaderMaterial
var _base: Color
var _applied: Color
var orb := MeshInstance3D.new()
var _sky_direction := Vector3.ZERO


func build(profile: Dictionary, sources: Array[Dictionary]) -> void:
	process_priority = 100
	var sphere := SphereMesh.new()
	sphere.radius = profile.corona_radius
	sphere.height = 2.0 * sphere.radius
	# At 192 px across, the equatorial chord departs from the limb by 0.21 px.
	# The hot edge and crust are shaded per pixel.
	sphere.radial_segments = 48
	sphere.rings = 24
	shell.shader = ASH
	shell.set_shader_parameter("crust", preload("res://assets/shaders/ember/ash_crust.png"))
	sphere.material = shell
	orb.mesh = sphere
	orb.position = profile.corona_center
	orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(orb)
	var glow := MeshInstance3D.new()
	var plane := QuadMesh.new()
	plane.size = Vector2(15, 7)
	glow.mesh = plane
	glow.position.z = -0.35
	haze.shader = preload("res://assets/shaders/ember/aureole.gdshader")
	haze.set_shader_parameter("plasma_map", preload("res://assets/shaders/ember/plasma.png"))
	glow.material_override = haze
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	halo.add_child(glow)
	_add_filaments(glow)
	bronze.shader = preload("res://assets/shaders/ember/halo.gdshader")
	bronze.set_shader_parameter("patina", shell.get_shader_parameter("crust"))
	halo.mesh = RING
	halo.material_override = bronze
	halo.position = orb.position
	halo.scale = Vector3.ONE * sphere.radius
	halo.rotation.x = 0.18
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(halo)
	var bead := SphereMesh.new()
	bead.radial_segments = 8
	bead.rings = 4
	var hot := ShaderMaterial.new()
	hot.shader = preload("res://assets/shaders/ember/spark.gdshader")
	bead.material = hot
	sparks.mesh = bead
	sparks.transform_format = MultiMesh.TRANSFORM_3D
	var batch := MultiMeshInstance3D.new()
	batch.multimesh = sparks
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(batch)
	var total := 0
	for source in sources:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([source.seed, source.get("id"), source.kind])
		var start: Vector3 = source.point
		var direction := orb.position.direction_to(start)
		var side := direction.cross(Vector3.UP).normalized()
		var end := orb.position + direction * sphere.radius
		var bend := side * rng.randf_range(-6, 6) + Vector3.UP * minf(14, start.distance_to(end) * 0.34)
		var count := 3 if source.kind == "chapel" else 8
		streams.append({"start": start, "end": end, "bend": bend, "count": count,
				"lift": bend.y,
				"phase": rng.randf(), "side": side})
		total += count
	sparks.instance_count = total
	if total:
		if is_inside_tree():
			_register_sparks()
		else:
			ready.connect(_register_sparks, CONNECT_ONE_SHOT)
	_animate()


func _register_sparks() -> void:
	var activity := preload("res://scripts/activity/runtime.gd").find(self)
	if activity:
		const Budget := preload("res://scripts/activity/particles.gd")
		activity.particles.register(self, Budget.Tier.WORLD, sparks.instance_count,
				sparks.set_visible_instance_count)


func _add_filaments(glow: MeshInstance3D) -> void:
	# A stem and its offshoot share one seed. The shader grows both from UV.x.
	var strip := QuadMesh.new()
	strip.subdivide_width = 95
	filaments.shader = preload("res://assets/shaders/ember/filaments.gdshader")
	strip.material = filaments
	var ribbons := MultiMesh.new()
	ribbons.transform_format = MultiMesh.TRANSFORM_3D
	ribbons.mesh = strip
	ribbons.instance_count = FILAMENT_PAIRS * 2
	for i in ribbons.instance_count:
		ribbons.set_instance_transform(i, Transform3D.IDENTITY)
	# Include the full shader displacement beyond the undeformed unit quad.
	ribbons.custom_aabb = AABB(Vector3(-9, -6, -0.1), Vector3(18, 12, 0.2))
	var batch := MultiMeshInstance3D.new()
	batch.multimesh = ribbons
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.add_child(batch)


func place_sun(camera: Camera3D, direction: Vector3, daylight: bool, cover: float) -> void:
	# Only the celestial instance belongs in the HDR sky before water refraction.
	if haze.render_priority != Material.RENDER_PRIORITY_MIN:
		haze.render_priority = Material.RENDER_PRIORITY_MIN
		filaments.render_priority = Material.RENDER_PRIORITY_MIN
	orb.visible = daylight
	halo.visible = daylight
	_sky_direction = direction if daylight else Vector3.UP
	if not daylight:
		return
	# Keep the sphere and frame inside the far plane at a fixed angular size.
	var distance := camera.far * 0.80
	var radius := distance * sin(deg_to_rad(ANGULAR_RADIUS))
	orb.global_position = camera.global_position + direction * distance
	orb.scale = Vector3.ONE * (radius / orb.mesh.radius)
	halo.global_transform = Transform3D(Basis.looking_at(direction).scaled(Vector3.ONE * radius), orb.global_position)
	var fade := smoothstep(-0.15, 0.02, direction.y)
	haze.set_shader_parameter("horizon_fade", fade)
	filaments.set_shader_parameter("horizon_fade", fade)
	for material in _sun_materials:
		material.set_shader_parameter("cover", cover)
		material.set_shader_parameter("celestial", true)


func _animate() -> void:
	for material in _sun_materials:
		material.set_shader_parameter("elapsed", elapsed)
	var index := 0
	var demand := 0
	var grant := sparks.visible_instance_count
	for stream in streams:
		# Leave the trajectories on the same clock. A reduced allocation
		# thins every stream instead of dropping all the final sources.
		demand += int(stream.count)
		var take: int = stream.count if grant < 0 else demand * grant / sparks.instance_count - index
		if take == 0:
			continue
		if _sky_direction != Vector3.ZERO:
			# Keep particles at human scale. Fade along the solar bearing, rising at night.
			stream.end = stream.start + _sky_direction * 68.0 + Vector3.UP * 12.0
			stream.bend = Vector3.UP * stream.lift + stream.side * 3.0
		for j in take:
			var t := fposmod(elapsed / FLIGHT + stream.phase + float(j) / stream.count, 1.0)
			var arc := 4 * t * (1 - t)
			var wind: Vector3 = stream.bend + stream.side * sin(t * TAU + j)
			var p: Vector3 = stream.start.lerp(stream.end, t) + wind * arc
			# Align the short ember tail to the derivative of its own flight.
			var velocity: Vector3 = stream.end - stream.start + wind * (4 - 8 * t)
			velocity += stream.side * (arc * TAU * cos(t * TAU + j))
			var size := 0.42 * smoothstep(0, 0.045, t) * smoothstep(0, 0.06, 1 - t)
			var axis := Basis(Quaternion(Vector3.UP, velocity.normalized()))
			var length := 1.0 + minf(1.6, velocity.length() / 46.0)
			sparks.set_instance_transform(index, Transform3D(axis.scaled_local(Vector3(1, length, 1) * size), p))
			index += 1


func pulse(body: Node3D) -> void:
	_finish()
	if not is_instance_valid(body) or not body.has_method("body_surface_material"):
		return
	var material: ShaderMaterial = body.body_surface_material()
	if not material or not material.get_shader_parameter("cargo_color") is Color:
		return
	_body = body
	_material = material
	_base = material.get_shader_parameter("cargo_color")
	_body.tree_exiting.connect(_finish)
	_age = 0.0
	_flash()


func _flash() -> void:
	var value := (0.32 + 0.68 * smoothstep(0, 0.18, _age)) * (1 - smoothstep(0.18, DURATION, _age))
	for material in _sun_materials:
		material.set_shader_parameter("pulse", value)
	_applied = _base.lerp(Color(2.8, 1.8, 0.92), value)
	_material.set_shader_parameter("cargo_color", _applied)


func _finish() -> void:
	if is_instance_valid(_body) and _body.tree_exiting.is_connected(_finish):
		_body.tree_exiting.disconnect(_finish)
	if _material and _material.get_shader_parameter("cargo_color") == _applied:
		_material.set_shader_parameter("cargo_color", _base)
	_body = null
	_material = null
	_age = DURATION
	for material in _sun_materials:
		material.set_shader_parameter("pulse", 0.0)


func _process(delta: float) -> void:
	elapsed += delta
	_animate()
	if _material:
		_age += delta
		if _age >= DURATION or not is_instance_valid(_body) or _body.body_surface_material() != _material:
			_finish()
		else:
			_flash()


func _exit_tree() -> void:
	_finish()
