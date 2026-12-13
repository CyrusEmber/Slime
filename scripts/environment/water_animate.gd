extends Node

# GodotOceanWaves water.gd scheduling and map bindings, scoped to this island.
const WaveGenerator := preload("res://addons/godot_ocean_waves/assets/water/wave_generator.gd")
const WaveCascadeParameters := preload("res://addons/godot_ocean_waves/assets/water/wave_cascade_parameters.gd")
const UPDATE_INTERVAL := 1.0 / 50.0
const MAP_SIZE := 256

@export var animate := false

var _elapsed := 0.0
var _next_update := 0.0
var _review_phase := 1.75
var _material: ShaderMaterial
var _generator: WaveGenerator
var _parameters: Array[WaveCascadeParameters] = []
var _displacements := Texture2DArrayRD.new()
var _normals := Texture2DArrayRD.new()


func _ready() -> void:
	_material = (get_parent() as MeshInstance3D).material_override
	_material.set_shader_parameter("water_phase", _review_phase)
	if not RenderingServer.get_rendering_device() or OS.get_environment("SLIME_ANALYTIC_WATER") == "1":
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	# Tile length (m), wind (m/s), heading, fetch (km), spread, displacement and normal gains.
	_add_cascade(rng, 32.0, 3.0, 20.0, 7.0, 0.2, 0.225, 0.26)
	_add_cascade(rng, 8.0, 2.0, 15.0, 2.0, 0.4, 0.16, 0.18)
	_add_cascade(rng, 1.6, 4.0, 20.0, 10.0, 0.4, 0.0, 0.085)
	var scales := PackedVector4Array()
	for p in _parameters:
		var uv := Vector2.ONE / p.tile_length
		scales.append(Vector4(uv.x, uv.y, p.displacement_scale, p.normal_scale))

	_generator = WaveGenerator.new()
	_generator.map_size = MAP_SIZE
	add_child(_generator)
	_generator.update(0.0, _parameters)
	_displacements.texture_rd_rid = _generator.descriptors.displacement_map.rid
	_normals.texture_rd_rid = _generator.descriptors.normal_map.rid
	_material.set_shader_parameter("map_scales", scales)
	_material.set_shader_parameter("displacements", _displacements)
	_material.set_shader_parameter("wave_normals", _normals)
	_material.set_shader_parameter("ocean_waves", true)


func _add_cascade(rng: RandomNumberGenerator, tile: float, wind: float, heading: float,
		fetch: float, spread: float, displacement: float, normal: float) -> void:
	var p := WaveCascadeParameters.new()
	p.tile_length = Vector2.ONE * tile
	p.wind_speed = wind
	p.wind_direction = heading
	p.fetch_length = fetch
	p.spread = spread
	p.displacement_scale = displacement
	p.normal_scale = normal
	p.spectrum_seed = Vector2i(rng.randi_range(-10000, 10000), rng.randi_range(-10000, 10000))
	p.time = 120.0 + PI * _parameters.size() + _review_phase
	_parameters.append(p)


func _process(delta: float) -> void:
	if not animate:
		# Frozen reviews can step the water independently of the scene clock.
		if not _generator:
			return
		var phase := float(_material.get_shader_parameter("water_phase"))
		if not is_equal_approx(phase, _review_phase):
			for i in _parameters.size():
				_parameters[i].time = 120.0 + PI * i + phase
			_generator.update(0.0, _parameters)
			_review_phase = phase
		return
	if _generator and _elapsed >= _next_update:
		_generator.update(UPDATE_INTERVAL + _elapsed - _next_update, _parameters)
		_next_update = _elapsed + UPDATE_INTERVAL
	_elapsed += delta
	_material.set_shader_parameter("water_phase", _elapsed)


func _exit_tree() -> void:
	if _generator:
		_material.set_shader_parameter("ocean_waves", false)
		_displacements.texture_rd_rid = RID()
		_normals.texture_rd_rid = RID()
