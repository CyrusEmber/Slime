extends RefCounted

const River := preload("res://scripts/gen/river_reach.gd")
var source := "Island"
var _sea: Node
var _water: MeshInstance3D
var _knight: Node3D
var _surface: ShaderMaterial
var _island: Node3D
var _drift := Vector2.ZERO
var _time := 0.0


static func add_smoke(parent: Node3D, origin: Vector3) -> void:
	var puffs := MultiMesh.new()
	puffs.transform_format = MultiMesh.TRANSFORM_3D
	puffs.mesh = QuadMesh.new()
	puffs.instance_count = 12
	for i in puffs.instance_count:
		puffs.set_instance_transform(i, Transform3D.IDENTITY)
	puffs.custom_aabb = AABB(Vector3(-3.0, -0.2, -3.0), Vector3(6.0, 2.25, 6.0))
	var smoke := MultiMeshInstance3D.new()
	smoke.name = "Smoke"
	smoke.multimesh = puffs
	smoke.position = origin
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var soot := ShaderMaterial.new()
	soot.shader = preload("res://assets/shaders/environment/weather_smoke.gdshader")
	smoke.material_override = soot
	parent.add_child(smoke)


func setup(island: Node3D) -> void:
	_island = island
	_water = island.get_node("Water")
	_sea = island.get_node_or_null("Water/Sea")
	_knight = island.get_node_or_null("WestTerrace/Hero1")
	if _knight and not "wind_receiver" in _knight:
		_knight = null


func publish(state: RefCounted) -> void:
	var velocity: Vector2 = state.wind()
	RenderingServer.global_shader_parameter_set(&"weather_wind",
			Vector4(velocity.x, velocity.y, state.air.gust, state.time))
	RenderingServer.global_shader_parameter_set(&"weather_bend",
			Vector4(state.quick_wind.x, state.quick_wind.y, state.slow_wind.x, state.slow_wind.y))
	RenderingServer.global_shader_parameter_set(&"weather_travel", state.drift)
	if _knight and _knight.wind_receiver:
		_knight.wind_receiver.wind(state.local_wind(_knight.global_position).limit_length(14.0) * 0.29)
	for receiver: Node3D in _island.get_tree().get_nodes_in_group(&"weather_flames"):
		if _island.is_ancestor_of(receiver):
			receiver.set_weather_wind(state.local_wind(receiver.global_position))
	if not _sea:
		return
	var preview: RefCounted = _sea.crest_preview
	preview.receive_wind(state.air.wind_speed * 3.6, state.air.heading)
	if _surface != _water.material_override:
		_surface = _water.material_override
		if _island.has_node("OceanRegions"):
			_surface.set_shader_parameter("river_reach", Vector3(River.CENTER.x, River.CENTER.y, River.WIDTH * 0.5))
	source = "Island" if preview.follows_weather() else "Water"
	if preview.sample_name != "Island":
		source = preview.sample_name
	if preview.follows_weather():
		_drift = state.drift
	elif preview.tuning.has("speed"):
		velocity = Vector2.from_angle(deg_to_rad(preview.tuning.heading)) * float(preview.tuning.speed) / 3.6
		_drift += velocity * maxf(0, state.time - _time)
	else:
		velocity = Vector2.ZERO
	_time = state.time
	_surface.set_shader_parameter("inland_wind", velocity)
	_surface.set_shader_parameter("inland_travel", _drift)


func close() -> void:
	RenderingServer.global_shader_parameter_set(&"weather_bend", Vector4.ZERO)
	RenderingServer.global_shader_parameter_set(&"weather_wind", Vector4.ZERO)
	RenderingServer.global_shader_parameter_set(&"weather_travel", Vector2.ZERO)
