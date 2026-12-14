extends RefCounted
## Slime boundary adapter. The solver only receives ground heights,
## incident elevation and time. PCG ownership and wet history stay here.
const WET_GROUND := preload("res://assets/shaders/environment/island_wet_ground.glsl")
var _shader: RID
var _pipeline: RID
var _bindings: RID
var _groups: int
var solver := preload("res://scripts/environment/crest_shallow.gd").new()
# Direct level input, in metres above the renderer datum. Empty uses Beach.
var river_levels := PackedFloat32Array()
var incoming: RID
var shore: RID
var stream_liquid: RID
var stream_rect := Vector4.ZERO
var _bed: RID
var _rd: RenderingDevice
var _reset := true
var _level := INF
var _enabled := false


# River_Scene.prefab WaterRenderer, Level/Flow/Foam LODs and River_Lod_Foam.asset.
func apply_river_profile(source: Dictionary) -> void:
	var renderer: Dictionary = source.renderer
	renderer._Slices = 7
	renderer._Resolution = 512
	renderer._GeometryDownSampleFactor = 2
	renderer._ScaleRange = {"x": 4.0, "y": 256.0}
	renderer._DynamicWavesLod._Enabled = 0
	renderer._LevelLod._OverrideResolution = 0
	renderer._LevelLod._Blur = 0
	renderer._AnimatedWavesLod._OverrideResolution = 0
	renderer._AnimatedWavesLod._ShallowsMaximumDepth = 3.0
	for name in ["_DepthLod", "_FlowLod", "_FoamLod"]:
		var layer: Dictionary = renderer[name]
		layer._OverrideResolution = 1
		layer._Resolution = 128 if name == "_FlowLod" else 256
		layer._Blur = 0
	renderer._FoamLod._SimulationFrequency = 30
	renderer._FoamLod._Prewarm = 1
	renderer._FoamLod.settings = {"_Maximum": "Infinity", "_FoamFadeRate": 0.25,
			"_WaveFoamStrength": 1.0, "_WaveFoamCoverage": 0.0, "_FilterWaves": 2,
			"_ShorelineFoamMaximumDepth": 0.644, "_ShorelineFoamStrength": 0.0,
			"_ShorelineFoamPriming": 5.0}
	source.material._Crest_FoamFeather = 1.0
	source.material._Crest_FoamScale = 2.0


func is_river() -> bool:
	return not river_levels.is_empty()


func _ocean_ground(pixels: PackedVector4Array) -> PackedByteArray:
	# Close inland basins in the ocean depth probe. Use the highest terrain
	# elevation so the ocean sees a bank in place of a second water column.
	var top := 0.0
	var heights := PackedVector2Array()
	heights.resize(pixels.size())
	for i in pixels.size():
		heights[i] = Vector2(pixels[i].x if is_river() else pixels[i].x - pixels[i].w, 1.0)
		top = maxf(top, heights[i].x)
	for i in pixels.size():
		if not is_river() and pixels[i].z >= 2.0:
			heights[i] = Vector2(top, 0.0)
	return heights.to_byte_array()


func create_input(rd: RenderingDevice, pixels: PackedVector4Array, width: float) -> bool:
	_rd = rd
	var format := RDTextureFormat.new()
	format.width = roundi(sqrt(pixels.size())) if not pixels.is_empty() else 1
	format.height = format.width
	format.format = RenderingDevice.DATA_FORMAT_R32G32_SFLOAT
	format.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT
	if not pixels.is_empty():
		_bed = rd.texture_create(format, RDTextureView.new(), [_ocean_ground(pixels)])
		if not _bed.is_valid() or not solver.start(rd, _bed, width, 0.0, -0.01, is_river()) or not solver.create_render_targets():
			return false
	if is_river():
		format.width = solver.river_resolution(width)
		format.height = format.width
		if river_levels.size() != format.width * format.height:
			push_error("River level raster must match the Crest simulation resolution.")
			return false
	format.format = RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT
	format.usage_bits |= RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
	if not pixels.is_empty():
		_groups = ceili(format.width / 8.0)
		shore = rd.texture_create(format, RDTextureView.new())
		if not shore.is_valid() or not _create_wet_pass():
			return false
	format.texture_type = RenderingDevice.TEXTURE_TYPE_2D_ARRAY
	format.array_layers = 2
	incoming = rd.texture_create(format, RDTextureView.new())
	if incoming.is_valid() and is_river():
		var source := PackedVector4Array()
		source.resize(river_levels.size())
		for i in river_levels.size():
			source[i] = Vector4(0, river_levels[i], 0, 0)
		rd.texture_update(incoming, 0, source.to_byte_array())
	return incoming.is_valid() and (pixels.is_empty() or solver.bind_incident(incoming))


func _create_wet_pass() -> bool:
	_shader = _rd.shader_create_from_spirv(WET_GROUND.get_spirv())
	if not _shader.is_valid():
		return false
	_pipeline = _rd.compute_pipeline_create(_shader)
	var output := RDUniform.new()
	output.binding = 2
	output.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	output.add_id(shore)
	_bindings = _rd.uniform_set_create([solver.sample_binding(0, solver.state[0]),
			solver.sample_binding(1, _bed), output,
			solver.sample_binding(3, stream_liquid if stream_liquid.is_valid() else solver.state[0])], _shader, 0)
	return _pipeline.is_valid() and _bindings.is_valid()


func replace_bed(pixels: PackedVector4Array) -> void:
	_rd.texture_update(_bed, 0, _ocean_ground(pixels))
	_reset = true


func prepare(level: float, enabled: bool, delta: float) -> bool:
	_reset = _reset or _enabled != enabled or _level != level
	_level = level
	_enabled = enabled
	if enabled and is_river():
		# LevelLod runs before FlowLod, so the velocity is already current.
		step(delta)
		solver.prepare_flow(incoming)
		return true
	if enabled and not _reset:
		solver.prepare_flow(incoming)
		return true
	return false


func step(delta: float) -> void:
	if not _enabled and not _reset:
		return
	if _enabled:
		solver.step(incoming, delta, _level, _reset)
	var params := PackedFloat32Array([delta, float(_reset), float(_enabled), float(is_river()),
			stream_rect.x, stream_rect.y, stream_rect.z, stream_rect.w]).to_byte_array()
	var list := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, _pipeline)
	_rd.compute_list_bind_uniform_set(list, _bindings, 0)
	_rd.compute_list_set_push_constant(list, params, params.size())
	_rd.compute_list_dispatch(list, _groups, _groups, 1)
	_rd.compute_list_end()
	_reset = false


func close() -> void:
	if _bindings.is_valid() and _rd.uniform_set_is_valid(_bindings):
		_rd.free_rid(_bindings)
	solver.close()
	for rid in [_pipeline, _shader, incoming, shore, _bed]:
		if rid.is_valid():
			_rd.free_rid(rid)
