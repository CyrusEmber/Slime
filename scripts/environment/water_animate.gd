extends Node

const SeaFFT := preload("res://scripts/environment/sea_fft.gd")
const SeaProfile := preload("res://scripts/environment/sea_profile.gd")
var config: Dictionary
var profile: SeaProfile
var _fft: SeaFFT
var crest_preview: RefCounted
var _queries: RefCounted
var _field: Node
var current := Vector2.ZERO
var underwater: ShaderMaterial
var _shore_trial := false # Deferred while the Crest port is active.
var _bound_layers := 0
var _last_phase := -1.0

# Migration control for matched comparisons.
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
	var comparison := OS.get_cmdline_user_args().has("--legacy-water") or OS.get_environment("SLIME_BASELINE_FFT") == "1"
	if not comparison:
		if config.is_empty():
			push_error("The native sea requires water.sea profiles.")
			return
		profile = SeaProfile.new(config, animate)
		_material.set_shader_parameter("native_sea", true)
		_fft = SeaFFT.new()
		_field = get_node_or_null("../../Ripples")
		if _field:
			_queries = preload("res://scripts/environment/sea_query.gd").new()
			_field.sea = self
		_fft.start()
		_update_sea(0.0)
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


func _update_sea(delta: float) -> void:
	var changed := profile.advance(delta)
	var state := profile.state
	var phase := _elapsed if animate else float(_material.get_shader_parameter("water_phase"))
	if changed or _last_phase < 0.0 or (animate and _elapsed >= _next_update) \
			or (not animate and phase != _last_phase):
		_fft.update(phase + 120.0, state)
		_material.set_shader_parameter("water_phase", phase)
		_material.set_shader_parameter("clarity_m", state.clarity)
		_material.set_shader_parameter("sea_whitecaps", state.whitecaps)
		_material.set_shader_parameter("sea_glow", state.glow)
		current = Vector2.RIGHT.rotated(deg_to_rad(state.direction)) * float(state.current)
		_last_phase = phase
		_next_update = _elapsed + UPDATE_INTERVAL
	if _fft.displacement.texture_rd_rid.is_valid() and _bound_layers != state.layers:
		var scales := PackedVector4Array()
		for i in SeaFFT.TILES.size():
			var uv: float = 1.0 / SeaFFT.TILES[i]
			var enabled := 1.0 if i < state.layers else 0.0
			scales.append(Vector4(uv, uv, enabled if i < 2 else 0.0, enabled))
		_material.set_shader_parameter("map_scales", scales)
		_material.set_shader_parameter("displacements", _fft.displacement)
		_material.set_shader_parameter("wave_normals", _fft.slopes)
		_material.set_shader_parameter("ocean_waves", true)
		_bound_layers = state.layers
	if _shore_trial and _bound_layers > 0 and is_instance_valid(_field) and _field._flow and _field._flow.ready:
		var flow = _field._flow
		flow.incident = _fft.displacement.texture_rd_rid
		_material.set_shader_parameter("shore_trial", true)
		_material.set_shader_parameter("shore_state", flow.texture)
		var sand := get_node_or_null("../../SandPoint") as MeshInstance3D
		if sand and sand.material_override:
			sand.material_override.set_shader_parameter("shore_history", flow.transport)
			sand.material_override.set_shader_parameter("shore_rect", _field.rect())
	if _bound_layers > 0 and underwater:
		for key in ["map_scales", "displacements", "bed_height", "water_extent", "ripple_enabled",
				"height_field", "ripple_rect", "clarity_m", "ocean_waves", "shore_trial", "shore_state"]:
			var value = _material.get_shader_parameter(key)
			if value != null and underwater.get_shader_parameter(key) != value:
				underwater.set_shader_parameter(key, value)
	if _bound_layers > 0 and _queries and is_instance_valid(_field):
		_queries.submit(_material, _field._flow, current, SeaFFT.TILES)
	_elapsed += delta


func sample(body: Node3D, at: Vector2, radius: float) -> Dictionary:
	return _queries.sample(body, at, radius, current)


func _process(delta: float) -> void:
	if _fft:
		_update_sea(delta)
		return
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
	if _queries:
		_queries.close()
	if _fft:
		_material.set_shader_parameter("ocean_waves", false)
		_fft.close()
	if _generator:
		_material.set_shader_parameter("ocean_waves", false)
		_displacements.texture_rd_rid = RID()
		_normals.texture_rd_rid = RID()
