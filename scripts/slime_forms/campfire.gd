extends Node3D

## One spark per cycle. The rendered point and contact sweep use the same world segment.
const HeatField := preload("res://scripts/slime_forms/heat_field.gd")
const Sounds := preload("res://data/GameAudio.tres")
const REACH := 2.15
const WARM_RADIUS := 1.55
const FLAME_RADIUS := 0.26
const SPARK_RADIUS := 0.055
const PERIOD := 2.0
const FLIGHT := 0.65

var lit := false
var built := false
var safe_edge: Vector3
var dinner: Vector3
var warming: Vector3
var escape: Vector3
var _family: Node3D
var _fire := Node3D.new()
var _logs := Node3D.new()
var _spark: MeshInstance3D
var _light := OmniLight3D.new()
var _crackle: AudioStreamPlayer3D
var _phase := 0.0
var _blocked := false
var _from := Vector3.INF
var _to := Vector3.INF


func setup(family: Node3D, site := Vector3.INF) -> void:
	_family = family
	add_to_group(HeatField.GROUP)
	add_to_group(&"weather_flames")
	process_physics_priority = 100
	global_position = site if site.is_finite() else family.settings.campfire_site
	safe_edge = global_position + Vector3.FORWARD * 1.85
	warming = global_position + Vector3.RIGHT * 1.18
	dinner = global_position + Vector3.RIGHT * 2.15
	escape = global_position + Vector3.RIGHT * 2.45
	_build_view(family.settings.campfire_palette)
	_crackle = Sounds.voice(self, "Crackle", "campfire")
	_crackle.position.y = 0.35
	_crackle.max_distance = Sounds.campfire_range


func set_weather_wind(velocity: Vector3) -> void:
	var air := velocity.limit_length(12.0)
	_fire.rotation = Vector3(air.z, 0, -air.x) * 0.045


func in_reach(center: Vector3) -> bool:
	return center.distance_to(global_position) <= REACH


func warm_at(center: Vector3) -> bool:
	return lit and center.distance_to(global_position) <= WARM_RADIUS


func toggle() -> void:
	restore(true, not lit)
	Sounds.play_at(self, "ignite" if lit else "snuff", _crackle.global_position)


func restore(constructed: bool, burning: bool) -> void:
	built = constructed
	_logs.visible = built
	lit = burning
	_fire.visible = lit
	_spark.hide()
	_phase = 0.0
	_blocked = false
	_from = Vector3.INF
	_to = Vector3.INF


func _physics_process(delta: float) -> void:
	if lit or _crackle.playing:
		Sounds.fade_loop(_crackle, float(lit), delta / 0.18)
	if _family._body_frame == Engine.get_physics_frames():
		return
	var body: Node3D = _family.player.body
	var rid: RID = body.body_rid()
	if lit:
		_advance(delta, rid)


func emit_heat(field: RefCounted) -> void:
	if not lit:
		return
	var base := global_position + Vector3.UP * 0.35
	field.add_flame(base, base + Vector3.UP * 0.18, FLAME_RADIUS, field.settings.campfire_heat)
	if _from.is_finite():
		field.add_segment(_from, _to, SPARK_RADIUS, field.settings.spark_heat, null, true)


func contact_local(center: Vector3, radius: float, extent := Callable()) -> Vector3:
	var field := HeatField.new(_family.catalog.oil_reaction)
	emit_heat(field)
	field.sample(self, center, radius, extent)
	return field.point


func _trajectory(t: float) -> Vector3:
	return global_position + Vector3(1.38 * t, 0.58 + 0.72 * t - 1.03 * t * t, 0)


func _advance(delta: float, rid: RID) -> void:
	var previous := _phase
	_phase = fmod(_phase + delta, PERIOD)
	if _phase < previous or delta >= PERIOD:
		previous = 0.0
		_blocked = false
	_fire.scale.y = 1.0 + 0.08 * sin(_phase * TAU * 3.0)
	_light.light_energy = 1.3 + 0.18 * sin(_phase * TAU * 4.0)
	_from = Vector3.INF
	_spark.hide()
	if _blocked or previous >= FLIGHT:
		return
	_from = _trajectory(previous / FLIGHT)
	_to = _trajectory(minf(1.0, _phase / FLIGHT))
	var query := PhysicsRayQueryParameters3D.create(_from, _to)
	query.exclude = [rid]
	query.hit_from_inside = true
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		_to = hit.position
		_blocked = true
	_spark.global_position = _to
	_spark.show()


func _build_view(palette: Dictionary) -> void:
	add_child(_logs)
	add_child(_fire)
	_logs.hide()
	_fire.hide()
	var stone := _material(palette.stone_tint)
	var wood := _material("392a25")
	var outer := _material(palette.fire_outer, true)
	var inner := _material(palette.fire_inner, true)
	for index in 10:
		var angle := index * TAU / 10.0
		var rock := _ball(self, Vector3(0.44, 0.06, 0).rotated(Vector3.UP, angle), 0.14, stone)
		rock.scale = Vector3(0.86, 0.75, 1.05)
		rock.rotation.y = angle
	for side: float in [-1.0, 1.0]:
		var log_mesh := CylinderMesh.new()
		log_mesh.top_radius = 0.075
		log_mesh.bottom_radius = 0.075
		log_mesh.height = 0.7
		log_mesh.radial_segments = 8
		log_mesh.material = wood
		var timber := MeshInstance3D.new()
		timber.mesh = log_mesh
		timber.position.y = 0.13 + side * 0.05
		timber.rotation = Vector3(PI / 2, side * 0.8, 0)
		_logs.add_child(timber)
		var tongue := _ball(_fire, Vector3(side * 0.11, 0.39, 0), 0.16, outer)
		tongue.scale.y = 1.78
		tongue.rotation.z = side * 0.26
	_ball(_fire, Vector3.UP * 0.45, 0.18, outer).scale.y = 1.95
	_ball(_fire, Vector3(0, 0.32, 0), 0.205, inner).scale = Vector3(0.85, 1.2, 1.1)
	_light.position.y = 0.62
	_light.light_color = Color(palette.fire_inner)
	_light.omni_range = 2.6
	_fire.add_child(_light)
	preload("res://scripts/environment/weather_wind.gd").add_smoke(_fire, Vector3.UP * 0.62)
	_spark = _ball(self, Vector3.ZERO, SPARK_RADIUS, inner)
	_spark.hide()


func _material(tint: String, glow := false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(tint)
	if glow:
		material.emission_enabled = true
		material.emission = material.albedo_color
		material.emission_energy_multiplier = 1.4
	return material


func _ball(host: Node3D, at: Vector3, radius: float, material: Material) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 12
	mesh.rings = 8
	mesh.material = material
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	host.add_child(part)
	return part
