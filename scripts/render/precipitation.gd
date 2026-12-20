extends Node3D

## A world-space particle field. One draw covers both the near and distant bands.
const OpticalLayers := preload("res://scripts/environment/optical_layers.gd")
const Contacts := preload("res://scripts/environment/crest_contacts.gd")
const RING_TICKS := 48
const PARTICLES := 11200

var _water: MeshInstance3D
var _surface: ShaderMaterial
var _river_bank: ShaderMaterial
var _exposure: RefCounted
var _rain: MultiMeshInstance3D
var _snow: MultiMeshInstance3D
var _camera: Camera3D
var _level := 0.0
var _rainfall := PackedFloat32Array()
var _tick := -1
var _tail := 0
var _seed := 0.0


func setup(island: Node3D, exposure: RefCounted, weather_seed: int) -> void:
	_level = island._environment_settings.water.level
	_water = island.get_node("Water")
	if island.has_node("OceanRegions/River"):
		_river_bank = island._material_library.get_material("river_bank")
	_camera = island.camera
	_seed = float(weather_seed % 997) + 0.5
	_rainfall.resize(RING_TICKS)
	process_priority = 150
	_rain = _field("Rain")
	_snow = _field("Snow")
	set_exposure(exposure)
	set_process(false)


func set_exposure(exposure: RefCounted) -> void:
	_exposure = exposure
	_exposure.bind(_rain.material_override)
	_exposure.bind(_snow.material_override)
	if _surface:
		_exposure.bind(_surface)


func _field(label: String) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	node.name = label
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = QuadMesh.new()
	multi.instance_count = PARTICLES
	multi.custom_aabb = AABB(Vector3.ONE * -2100, Vector3.ONE * 4200)
	node.multimesh = multi
	var material := ShaderMaterial.new()
	material.shader = preload("res://assets/shaders/environment/precipitation.gdshader")
	material.set_shader_parameter("particle_seed", _seed + (31.25 if label == "Snow" else 0.0))
	material.set_shader_parameter("frozen", label == "Snow")
	node.material_override = material
	add_child(node)
	OpticalLayers.register_air(node)
	return node


func advance(state: RefCounted) -> void:
	# Keep the intensity at each birth tick. Existing water rings survive a stop.
	var tick := floori(state.time * 60.0 + 1e-7)
	if tick == _tick:
		return
	for i in range(maxi(_tick + 1, tick - RING_TICKS + 1), tick + 1):
		_rainfall[i % RING_TICKS] = state.air.rain
		_tail = RING_TICKS if state.air.rain > 0 else maxi(0, _tail - 1)
	_tick = tick


func snapshot() -> Dictionary:
	return {"rain": _rainfall.duplicate(), "tick": _tick, "tail": _tail}


func restore(data: Dictionary) -> void:
	_rainfall = data.rain.duplicate()
	_tick = data.tick
	_tail = data.tail


func publish(state: RefCounted, streak_speed: float) -> void:
	var intensity := float(state.air.rain)
	RenderingServer.global_shader_parameter_set(&"weather_precipitation",
			Vector4(intensity, state.air.snow, state.time, _level))
	if _surface != _water.material_override:
		_surface = _water.material_override
		_exposure.bind(_surface)
	_surface.set_shader_parameter("rain_tail", _tail > 0)
	if _tail > 0:
		_surface.set_shader_parameter("rain_history", _rainfall)
		_surface.set_shader_parameter("rain_tick", _tick)
	_update_field(_rain, intensity, state.rain_time, state, streak_speed)
	_update_field(_snow, state.air.snow, state.time, state)
	# Retained snow still needs the local water height once precipitation stops.
	set_process(_rain.visible or _snow.visible or (_river_bank and state.cover > 0.0))


func _update_field(node: MultiMeshInstance3D, amount: float, phase: float, state: RefCounted, rate := 1.0) -> void:
	node.visible = amount > 0.0
	if not node.visible:
		return
	node.global_position = _camera.global_position
	var material: ShaderMaterial = node.material_override
	material.set_shader_parameter("amount", amount)
	material.set_shader_parameter("drift", state.drift)
	material.set_shader_parameter("wind", state.wind())
	material.set_shader_parameter("fall_phase", phase * rate)
	material.set_shader_parameter("fall_rate", rate)


func _process(_delta: float) -> void:
	# Crest's shared cascade textures can change on Water editor switches.
	var active := []
	if _rain.visible:
		active.append(_rain.material_override)
	if _snow.visible:
		active.append(_snow.material_override)
	if _river_bank:
		active.append(_river_bank)
	var ready := Contacts.bind_view(_surface, active)
	for material in active:
		material.set_shader_parameter("has_waves", ready)


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set(&"weather_precipitation", Vector4.ZERO)
