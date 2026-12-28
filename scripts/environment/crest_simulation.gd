extends RefCounted
## Independent RenderingDevice provider. Step and fetch are separate so an
## outstanding query remains associated with its original frame and positions.
const Shallows := preload("res://scripts/environment/island_shallows.gd")
const Data := preload("res://scripts/environment/crest_data.gd")
const FFT := preload("res://assets/shaders/environment/crest_fft.glsl")
const FIELDS := preload("res://assets/shaders/environment/crest_fields.glsl")
signal impacts(samples: PackedByteArray, origin: Vector2)

const IMPACT_SIDE := 32
const MAX_SPHERES := 64
const MAX_INPUTS := 64
const INPUT_STRIDE := 6
const MAX_QUERIES := 4096
const BEACH_INPUT := -5
const BEACH_BLEND := -6
const SURVEY_FETCH := -7

var config: Data
var buffer_bytes := 0
var fft_dispatches := 0
var profile_gpu := false
# Measure the whole submission without splitting compute lists at stage boundaries.
var profile_gpu_total := false
var schedule_foam := true
var _advanced_shallows := 0.0
var frame := 0
var time := 0.0
var level := 0.0
var constants := {}
var maps := {}
var _inputs: Array = []
var _rd: RenderingDevice
var _buffers: Array[RID] = []
var _programs: Array[Array] = []
var _field_pipelines: Dictionary[int, RID] = {}
var _before := PackedVector4Array()
var _wake_tiles := 0
var _scale := 0.0
var _pending := false
var _requests := PackedVector4Array()
var _map_capacity := 1
var _fetch_side := 0
var _reefs := {}
var _reef_dirty := false
var _impact_due := 0.0
var _impact_read := false
var _impact_pending := false
var _fetch_key := Vector3.INF
var _shared := false
var _textures: Array[RID] = []
var _static_maps_uploaded := false
var visibility_texture := RID()
var visibility_extent := 0.0
var _visibility_sampler := RID()
var _dummy := RID()
const NATIVE_BYTES := 192
var shallow := Shallows.new()
var _beach := false
var beach_center := Vector2.ZERO
var reach := {}
var beds: Array[Dictionary] = []
var _bed_offset := 0
var river: Shallows
var shallow_foam_gain := 1.0
var shallow_shore_share := 0.0
var lake := Vector4.ZERO
var _river_rect := Vector4.ZERO
var _shore_level := INF
var _shore_bindings: Array[RDUniform] = []
var _shore_scratch := RID()
var _shore_set := RID()
var _shore_bytes := 0
var _shore_last_use := 0.0


func _program(file: RDShaderFile, buffers: Array, images := []) -> bool:
	var spirv := file.get_spirv()
	if not spirv.compile_error_compute.is_empty():
		push_error(spirv.compile_error_compute)
		return false
	var shader := _rd.shader_create_from_spirv(spirv)
	var pipeline := _rd.compute_pipeline_create(shader)
	var bindings: Array[RDUniform] = []
	for slot in buffers.size():
		var binding := RDUniform.new()
		binding.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
		binding.binding = slot
		binding.add_id(_buffers[buffers[slot]])
		bindings.append(binding)
	for image in images:
		var binding := RDUniform.new()
		binding.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
		binding.binding = bindings.size()
		binding.add_id(image)
		bindings.append(binding)
	if file == FIELDS:
		var texture := RenderingServer.texture_get_rd_texture(visibility_texture) if visibility_texture.is_valid() else RID()
		if not texture.is_valid():
			if visibility_extent > 0:
				push_error("Crest light visibility target is missing.")
				return false
			var format := RDTextureFormat.new()
			format.width = 1
			format.height = 1
			format.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
			_dummy = _rd.texture_create(format, RDTextureView.new())
			texture = _dummy
		_visibility_sampler = _rd.sampler_create(RDSamplerState.new())
		var sampler := RDUniform.new()
		sampler.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
		sampler.binding = 7
		sampler.add_id(_visibility_sampler)
		sampler.add_id(texture)
		bindings.append(sampler)
		var incoming := RDUniform.new()
		incoming.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
		incoming.binding = 8
		incoming.add_id(shallow.incoming)
		bindings.append(incoming)
		var ground := RDUniform.new()
		ground.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
		ground.binding = 10
		ground.add_id(shallow._bed)
		bindings.append(ground)
		if _beach:
			var solver := shallow.solver
			bindings.append(solver.sample_binding(9, solver.state[2]))
			bindings.append(solver.sample_binding(11, solver.state[0]))
			bindings.append(solver.sample_binding(12, solver.flow))
		else:
			for slot in [9, 11, 12]:
				var fallback := RDUniform.new()
				fallback.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
				fallback.binding = slot
				fallback.add_id(_visibility_sampler)
				fallback.add_id(texture)
				bindings.append(fallback)
		if _river_rect.z > 0.0:
			var channel := river.solver
			bindings.append(channel.sample_binding(13, channel.state[0]))
			bindings.append(channel.sample_binding(14, channel.state[2]))
			bindings.append(channel.sample_binding(15, channel.flow))
			bindings.append(channel.sample_binding(16, river._bed))
		else:
			for slot in range(13, 17):
				var blank := RDUniform.new()
				blank.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
				blank.binding = slot
				blank.add_id(_visibility_sampler)
				blank.add_id(texture)
				bindings.append(blank)
	var uniforms := _rd.uniform_set_create(bindings, shader, 0)
	if file == FIELDS and _shore_bytes > 0:
		_shore_bindings = bindings
	_programs.append([shader, pipeline, uniforms])
	if file == FIELDS and pipeline.is_valid() and uniforms.is_valid():
		# FIELD_PASS in crest_fields.glsl. All variants share the same descriptor set.
		for key in [0, Data.DYNAMIC, Data.WAVES, BEACH_INPUT, BEACH_BLEND]:
			if key < 0:
				if not _beach or shallow.is_river():
					continue
			elif not config.layers[key]._Enabled:
				continue
			var variant := RDPipelineSpecializationConstant.new()
			variant.constant_id = 0
			variant.value = key
			var specialized := _rd.compute_pipeline_create(shader, [variant])
			if specialized.is_valid():
				_field_pipelines[key] = specialized
	return pipeline.is_valid() and uniforms.is_valid()


func _separate_dynamic() -> bool:
	return config.source_path == Data.ISLAND_PATH and config.layers[Data.DYNAMIC]._Enabled


func start(data: Data, map_capacity := 1, shared := false, use_wake_tiles := true) -> bool:
	if _rd != null or data.layers.size() != 11:
		return false
	config = data
	_shared = shared
	_rd = RenderingServer.get_rendering_device() if shared else RenderingServer.create_local_rendering_device()
	if not _rd:
		return false
	_beach = shared and maps.has("DepthLod") and (config.source_path == Data.ISLAND_PATH or not reach.is_empty())
	_river_rect.w = beds.size()
	if not reach.is_empty():
		_river_rect = Vector4(reach.center.x, reach.center.y, reach.width, beds.size())
		if not river.incoming.is_valid():
			river.river_levels = reach.levels
			if not river.create_input(_rd, reach.pixels, reach.width):
				return false
	if not shallow.create_input(_rd, maps.DepthLod.pixels if _beach else PackedVector4Array(),
			maps.DepthLod.width if _beach else 0.0):
		return false
	_map_capacity = maxi(1, map_capacity)
	# Reserve the tail after all current and future district beds. One sample
	# per 2 m, extending 64 m beyond the mainland on each side.
	if _beach and data.source_path == Data.ISLAND_PATH and not beds.is_empty() and beds[0].get("valley", false):
		_fetch_side = ceili(beds[0].width / 2.0) + 65
	var scratch := 1
	_wake_tiles = 0
	# Each cascade only reads its coarser neighbour before publishing its own sum.
	if _separate_dynamic():
		var side: int = config.layers[Data.WAVES].size_px
		scratch = maxi(scratch, 2 * side * side)
		# Only full 8x8 workgroups can synchronize during history publication.
		var dynamic_side: int = config.layers[Data.DYNAMIC].size_px
		if use_wake_tiles and dynamic_side % 8 == 0:
			_wake_tiles = config.slices * (dynamic_side >> 3) * (dynamic_side >> 3)
	for layer in config.layers:
		if layer._Enabled and layer._Blur:
			scratch = maxi(scratch, mini(4, config.slices) * layer.size_px * layer.size_px)
	if _shared and maps.has("DepthLod"):
		var shore_texels: int = 2 * maps.DepthLod.pixels.size()
		if shore_texels > scratch:
			_shore_bytes = shore_texels * 16
	var fft_texels := config.fft_texels()
	if config.local_fft:
		fft_texels += config.local_fft.fft_texels()
	var counts := [424 + 4 * MAX_SPHERES + INPUT_STRIDE * MAX_INPUTS + 14 + 2 * 1024, config.texels, config.history_texels + _wake_tiles,
			fft_texels, 12 * MAX_QUERIES, _map_capacity + _fetch_side * _fetch_side
			+ (2 * IMPACT_SIDE * IMPACT_SIDE if _beach else 0), scratch]
	for count in counts:
		var bytes := maxi(1, count) * 16
		var buffer := _rd.storage_buffer_create(bytes)
		if not buffer.is_valid():
			return false
		buffer_bytes += bytes
		_buffers.append(buffer)
		_rd.buffer_clear(buffer, 0, bytes)
	return _program(FFT, [0, 3]) and _program(FIELDS, [0, 1, 2, 3, 4, 5, 6])


func create_surface() -> Array[RID]:
	var format := RDTextureFormat.new()
	format.width = config.layers[Data.WAVES].size_px
	format.height = format.width
	format.texture_type = RenderingDevice.TEXTURE_TYPE_2D_ARRAY
	format.array_layers = config.slices
	format.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	format.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
	# The two optical alpha channels carry shadow data. Paint alpha also
	# carries the clip mask. Keep all cascade layers even for uniform colours.
	var shadows: bool = config.layers[Data.SHADOW]._Enabled
	var layers := [Data.WAVES, Data.ABSORPTION, Data.SCATTERING, Data.ALBEDO, Data.FLOW, Data.FOAM]
	for i in layers.size():
		var layer := config.layers[layers[i]]
		var spatial: bool = layer._Enabled or (i in [1, 2] and shadows) or (i == 3 and config.layers[Data.CLIP]._Enabled)
		format.width = config.layers[Data.WAVES].size_px if spatial or i == 0 else 1
		format.height = format.width
		if i in [1, 2] and config.layers[Data.SHADOW]._Enabled:
			format.usage_bits |= RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
		else:
			format.usage_bits &= ~RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
		if i == 4:
			var flow := config.layers[Data.FLOW]
			format.width = flow.size_px if flow._Enabled else 1
			format.height = format.width
			format.format = RenderingDevice.DATA_FORMAT_R16G16_SFLOAT
		elif i == 5:
			var foam := config.layers[Data.FOAM]
			format.width = foam.size_px if foam._Enabled else 1
			format.height = format.width
			format.format = RenderingDevice.DATA_FORMAT_R16_SFLOAT
		var rid := _rd.texture_create(format, RDTextureView.new())
		if not rid.is_valid():
			return []
		_textures.append(rid)
	if not _program(preload("res://assets/shaders/environment/crest_publish.glsl"), [0, 1], _textures):
		return []
	return _textures.duplicate()


## Only the first optional bed belongs to the mainland. Keep all offsets
## and other maps intact. An edit queued before startup uses the initial upload.
func update_valley_bed(bed: Dictionary) -> void:
	if beds.is_empty() or not beds[0].get("valley", false) or bed.pixels.size() != beds[0].pixels.size():
		push_error("Crest valley bed layout changed during a regional edit")
		return
	beds[0] = bed
	_fetch_key = Vector3.INF
	if beach_center != Vector2.ZERO:
		shallow._reset = true
	if _static_maps_uploaded:
		var bytes: PackedByteArray = bed.pixels.to_byte_array()
		if _rd.buffer_update(_buffers[5], _bed_offset * 16, bytes.size(), bytes) != OK:
			push_error("Crest valley bed update failed")


## Keep the existing descriptors and layer maps in place. A pending preset
## may still be waiting for its first upload when the player travels.
func append_district_bed(bed: Dictionary) -> void:
	if _static_maps_uploaded:
		var offset := _bed_offset
		for prior in beds:
			offset += prior.pixels.size()
		var bytes: PackedByteArray = bed.pixels.to_byte_array()
		if offset + bed.pixels.size() > _map_capacity or _rd.buffer_update(_buffers[5], offset * 16, bytes.size(), bytes) != OK:
			push_error("Crest district depth upload failed")
			return
	beds.append(bed)
	_river_rect.w = beds.size()


func update_foam_map(pixels: PackedVector4Array) -> void:
	if not _rd or _before.is_empty() or not maps.has("FoamLod") or pixels.size() != maps.FoamLod.pixels.size():
		return
	var offset := int(_before[389 + Data.FOAM].x) * 16
	var bytes := pixels.to_byte_array()
	_rd.buffer_update(_buffers[5], offset, bytes.size(), bytes)


func _write(slot: int, data: PackedVector4Array) -> void:
	if not data.is_empty():
		var bytes := data.to_byte_array()
		_rd.buffer_update(_buffers[slot], 0, bytes.size(), bytes)


func _color(value: Dictionary, absorption := false) -> Vector4:
	if value.is_empty():
		return Vector4.ZERO
	if absorption:
		var k: float = -value.a * 32.0 / 5.0
		return Vector4(k * log(maxf(value.r, 0.0001)), k * log(maxf(value.g, 0.0001)),
				k * log(maxf(value.b, 0.0001)), 0.0)
	var c := Color(value.r, value.g, value.b).srgb_to_linear()
	return Vector4(c.r, c.g, c.b, 0.0)


func _precision(i: int, layer: Dictionary) -> float:
	var mode := int(layer._TextureFormatMode)
	if i in [6, 7, 8, 9, 10]:
		return 65535.0 if mode == 200 and i != 9 else 255.0
	if mode == 300 and i in [1, Data.DYNAMIC]:
		mode = int(config.layers[Data.WAVES]._TextureFormatMode)
	return 0.0 if mode == 200 else -1.0


func update_reefs(tiles: Dictionary) -> void:
	_reef_dirty = _reef_dirty or not tiles.is_empty() or not _reefs.is_empty()
	_reefs = tiles


func move_beach(origin: Vector2) -> void:
	if beach_center != origin:
		beach_center = origin
		_reef_dirty = _reef_dirty or not _reefs.is_empty()
		shallow.solver.set_mainland(origin != Vector2.ZERO)
		shallow._reset = true


## Upload the static reef patch independently of stepping the shallow solver.
func prepare_reef_bed() -> bool:
	if not _reef_dirty or not _beach or shallow.is_river():
		return true
	var side := int(sqrt(maps.DepthLod.pixels.size()))
	var image := preload("res://scripts/environment/reef_bed.gd").patch(_reefs, beach_center, side)
	if _rd.texture_update(shallow._bed, 0, image.get_data()) != OK:
		push_error("Crest reef upload failed")
		return false
	_reef_dirty = false
	shallow._reset = true
	return true


func _parameters(center: Vector2, scale: float, spheres: Array) -> PackedVector4Array:
	var params := PackedVector4Array()
	params.resize(400)
	var pixels := PackedVector4Array()
	for i in config.layers.size():
		var layer := config.layers[i]
		params[i] = Vector4(layer.size_px, layer.base, layer.history, layer._Enabled)
		for s in config.slices:
			var index := 11 + i * Data.MAX_SLICES + s
			params[index] = config.cascade(i, s, center, scale)
			params[index + 165] = params[index] if _before.is_empty() else _before[index]
		var fallback := Vector4.ZERO
		if i == 0:
			fallback = Vector4(-65504.0, 65504.0, 0, 0)
		elif i == 6:
			var absorb: Dictionary = config.material.get("_Crest_Absorption", {})
			if not absorb.is_empty():
				fallback = Vector4(absorb.r, absorb.g, absorb.b, 0)
		elif i == 7:
			fallback = _color(config.material.get("_Crest_Scattering", {}))
		elif i == 8 and layer.get("_DefaultClippingState", 0):
			fallback = Vector4.ONE
		params[363 + i] = constants.get(Data.ORDER[i], fallback)
		if maps.has(Data.ORDER[i]):
			var map: Dictionary = maps[Data.ORDER[i]]
			var side := int(sqrt(map.pixels.size()))
			if side * side != map.pixels.size() or pixels.size() + side * side > _map_capacity or map.width <= 0:
				push_error("Invalid Crest layer map or insufficient map capacity")
				return PackedVector4Array()
			params[378 + i] = Vector4(map.center.x, map.center.y, map.width, side)
			params[389 + i] = Vector4(_before[389 + i].x if _static_maps_uploaded else pixels.size(), 0, 0, 0)
			if not _static_maps_uploaded:
				pixels.append_array(map.pixels)
		params[389 + i].y = _precision(i, layer)
	if not _static_maps_uploaded:
		_bed_offset = pixels.size()
		for bed in beds:
			pixels.append_array(bed.pixels)
	_write(5, pixels)
	_static_maps_uploaded = _shared
	params[363 + Data.DYNAMIC].z = config.history_texels if _wake_tiles else 0
	params[363 + Data.DYNAMIC].w = float(_separate_dynamic())
	# Foam input uses XY. Z scales solver injection and W retains depth-based shoreline foam.
	params[363 + Data.FOAM].z = shallow_foam_gain
	params[363 + Data.FOAM].w = shallow_shore_share
	var fft := config.fft_parameters()
	for i in fft.size():
		params[341 + i] = fft[i]
	var dyn := config.layers[Data.DYNAMIC]
	var d: Dictionary = dyn.settings
	params[358] = Vector4(d.get("_Damping", 0.05), d.get("_CourantNumber", 0.7),
			d.get("_GravityMultiplier", 1.0), dyn.get("_AttenuationInShallows", 1.0))
	params[359] = Vector4(d.get("_HorizontalDisplace", 3.0), d.get("_DisplaceClamp", 0.3), 0, 0)
	var foam: Dictionary = config.layers[Data.FOAM].settings
	var limit = foam.get("_Maximum", 10.0)
	params[360] = Vector4(foam.get("_FoamFadeRate", 0.8), foam.get("_WaveFoamStrength", 1.0),
			foam.get("_WaveFoamCoverage", 0.55), 1e20 if str(limit) == "Infinity" else float(limit))
	params[361] = Vector4(foam.get("_ShorelineFoamMaximumDepth", 0.65),
			foam.get("_ShorelineFoamStrength", 2), foam.get("_ShorelineFoamPriming", 5),
			foam.get("_ShorelineFoamEnabled", 1))
	var shadow := config.layers[Data.SHADOW]
	params[362] = Vector4(shadow._CurrentFrameWeightSoft, shadow._CurrentFrameWeightHard,
			shadow._JitterDiameterSoft, shadow._JitterDiameterHard)
	params[359].z = shadow._DynamicSoftShadows
	params[359].w = shadow._SoftJitterExtinctionFactor
	for i in 2:
		var layer := config.layers[6 + i]
		var c: Dictionary = layer._ShorelineColor
		params[374 + i * 2] = _color(c, i == 0)
		params[375 + i * 2] = Vector4(layer._ShorelineColorSource,
				layer._ShorelineColorMaximumDistance, layer._ShorelineColorFalloff, 0)
	for body in spheres:
		var position: Vector3 = body.position
		var v: Vector3 = body.velocity
		var radius: float = body.radius
		if radius <= 0.0:
			return PackedVector4Array()
		var ratio: float = (body.get("water_height", level) - position.y) / radius
		var immersion := exp(-0.25 * ratio * ratio) if ratio >= 0 else sqrt(maxf(0, 1.0 + ratio))
		if v.length() * 3.6 > body.get("_TeleportSpeed", 500.0):
			v = Vector3.ZERO
		var travel := Vector2(v.x, v.z)
		v = v.limit_length(body.get("_MaximumSpeed", 100.0) / 3.6)
		# SphereWaterInteraction samples flow at the sphere before wave compensation.
		v -= body.get("flow_velocity", Vector3.ZERO)
		var shift: Vector2 = body.get("displacement_xz", Vector2.ZERO) * body.get("_CompensateForWaveMotion", 0.45)
		params.append(Vector4(position.x - shift.x, position.z - shift.y, 1.1 * radius, immersion))
		params.append(Vector4(v.x, v.y, v.z, 0.75 * sqrt(params[358].z) * body.get("_Weight", 1.0)))
		params.append(Vector4(body.get("_VelocityOffset", 0.04), body.get("_WeightVerticalMultiplier", 0.5),
				body.get("_InnerSphereOffset", 0.109), body.get("_InnerSphereMultiplier", 1.55)))
		params.append(Vector4(travel.x, travel.y, 2.0 if body.get("_BoostLargeWaves", false) else 1.0, 0.0))
	# The region descriptor follows the variable-length array of sphere records.
	params.append(_river_rect)
	params.append(lake)
	var start := _bed_offset
	for bed in beds:
		params.append(Vector4(bed.center.x, bed.center.y, bed.width, bed.side))
		params.append(Vector4(start, float(bed.get("valley", false)), bed.get("bottom", 0.0), 0))
		start += bed.pixels.size()
	# Beach can move without shifting DepthLod or its distance transform.
	params.append(Vector4(beach_center.x, beach_center.y, _map_capacity, _fetch_side))
	for i in Data.ORDER.size():
		params[389 + i].z = params.size()
		for item in _inputs:
			if item.layer != Data.ORDER[i]:
				continue
			params[389 + i].w += 1
			var pose: Transform3D = item.transform
			var loc := pose.affine_inverse()
			var rows := loc.basis.transposed()
			for j in 3:
				var row := rows[j]
				params.append(Vector4(row.x, row.y, row.z, loc.origin[j]))
			params.append(item.get("value", Vector4.ZERO))
			params.append(Vector4(item.get("_Weight", 1.0), item.get("_FeatherWidth", 0),
					item.get("_Blend", 0), item.get("_Primitive", 3)))
			var size := pose.basis.get_scale().abs()
			# A source spanning the outer cascade leaves little empty water to skip.
			if i == Data.DYNAMIC and _wake_tiles:
				var outer := params[11 + Data.MAX_SLICES * i + config.slices - 1]
				if minf(size.x, size.z) >= outer.w:
					params[363 + Data.DYNAMIC].z = 0
			params.append(Vector4(pose.origin.x, pose.origin.z, size[size.max_axis_index()],
					float(item.get("_Inverted", false))))
	if not config.swell_waves.is_empty():
		# Animated Waves is always composed. Its fallback W stores the table offset.
		params[363 + Data.WAVES].w = params.size()
		params.append_array(config.swell_waves)
	return params


func set_inputs(items: Array) -> void:
	_inputs = items


func _bind(list: int, program: int) -> void:
	_rd.compute_list_bind_compute_pipeline(list, _programs[program][1])
	_rd.compute_list_bind_uniform_set(list, _programs[program][2], 0)


func _bind_field(list: int, key: int) -> void:
	_rd.compute_list_bind_compute_pipeline(list, _field_pipelines.get(key, _programs[1][1]))
	_rd.compute_list_bind_uniform_set(list, _programs[1][2], 0)


func _dispatch(list: int, push: PackedByteArray, x: int, y: int, z: int) -> void:
	_rd.compute_list_set_push_constant(list, push, push.size())
	_rd.compute_list_dispatch(list, x, y, z)
	_rd.compute_list_add_barrier(list)


# PersistentLod.cs measures the overlap in the outermost cascade's texels.
func _foam_prewarm(params: PackedVector4Array, push: PackedByteArray) -> int:
	var foam := config.layers[Data.FOAM]
	if not foam.get("_Prewarm", false) or not foam._Enabled:
		return 0
	if foam.fresh:
		return 2
	var index := 11 + Data.MAX_SLICES * Data.FOAM + config.slices - 1
	var grid := params[index]
	var old := params[index + 165]
	var side: int = foam.size_px
	var center := Vector2(grid.x, grid.y)
	var bounds := Rect2(center - Vector2.ONE * (grid.w * 0.5), Vector2.ONE * grid.w)
	var prior := Rect2(Vector2(old.x, old.y) - Vector2.ONE * (old.w * 0.5), Vector2.ONE * old.w)
	var overlap := bounds.intersection(prior)
	if not overlap.has_area():
		return 2
	var first := Vector2i(((overlap.position - bounds.position) / grid.z).round())
	var last := Vector2i(((overlap.end - bounds.position) / grid.z).round()) - Vector2i.ONE
	if first == Vector2i.ZERO and last == Vector2i.ONE * (side - 1):
		return 0
	if first.x >= side - 1 or first.y >= side - 1 or last.x <= 0 or last.y <= 0:
		return 2
	push.encode_s32(96, first.x)
	push.encode_s32(100, first.y)
	push.encode_s32(104, last.x)
	push.encode_s32(108, last.y)
	return 1


func _release_shore() -> void:
	if not _shore_scratch.is_valid():
		return
	_rd.free_rid(_shore_scratch) # Invalidates the dependent uniform set.
	_shore_scratch = RID()
	_shore_set = RID()
	buffer_bytes -= _shore_bytes


func _prepare_shore() -> bool:
	_shore_last_use = time
	if not _shore_bytes or _shore_set.is_valid():
		return true
	_shore_scratch = _rd.storage_buffer_create(_shore_bytes)
	if not _shore_scratch.is_valid():
		return false
	buffer_bytes += _shore_bytes
	# The ordinary field set still points to the smaller wake/blur buffer.
	_shore_bindings[6].clear_ids()
	_shore_bindings[6].add_id(_shore_scratch)
	_shore_set = _rd.uniform_set_create(_shore_bindings, _programs[1][0], 0)
	if not _shore_set.is_valid():
		_release_shore()
		return false
	return true


func _shore_distance(list: int, push: PackedByteArray, side: int) -> void:
	if _shore_set.is_valid():
		_rd.compute_list_bind_uniform_set(list, _shore_set, 0)
	var groups := ceili(side / 8.0)
	push.encode_s32(8, 5)
	_dispatch(list, push, groups, groups, 1)
	var source := 0
	var jump := side >> 1
	var steps := []
	while jump > 0:
		steps.append(jump)
		jump >>= 1
	for i in 7:
		steps.append(1 << i)
	for size in steps:
		push.encode_s32(4, size)
		push.encode_s32(8, 6)
		push.encode_s32(12, source)
		_dispatch(list, push, groups, groups, 1)
		source = 1 - source
	push.encode_s32(8, 7)
	push.encode_s32(12, source)
	_dispatch(list, push, groups, groups, 1)
	if _shore_set.is_valid():
		_rd.compute_list_bind_uniform_set(list, _programs[1][2], 0)


# Godot requires timestamps outside active compute lists. Only split lists
# for explicit profiling runs, keeping the normal dispatch graph intact.
func _profile_boundary(stage: String) -> int:
	_rd.compute_list_end()
	_rd.capture_timestamp("Water/" + stage)
	var list := _rd.compute_list_begin()
	_bind(list, 1)
	return list


func advance_background(delta: float) -> void:
	# Integrate fixed steps against the most recent incident waves. Skip both
	# display passes until the next query batch, avoiding a catch-up spike.
	if profile_gpu:
		_rd.capture_timestamp("Water/Begin")
	if _river_rect.z > 0.0:
		river.step(delta, false)
	# A relocated bed is uploaded with the next full incident pass.
	if _beach and not shallow._reset:
		shallow.step(delta, false)
	_advanced_shallows += delta
	if profile_gpu:
		_rd.capture_timestamp("Water/Background")
		_rd.capture_timestamp("Water/Publish")


func _receive_impacts(bytes: PackedByteArray, origin: Vector2) -> void:
	_impact_pending = false
	if origin == beach_center:
		impacts.emit(bytes, origin)


func submit(delta: float, center: Vector2, scale: float, requests: PackedVector4Array,
		spheres := [], blend := 0.0, view := PackedVector4Array(), publish := true) -> bool:
	if not _rd or _pending or delta < 0 or scale <= 0 or spheres.size() > MAX_SPHERES or requests.size() > MAX_QUERIES:
		return false
	if not is_finite(delta) or not center.is_finite() or not is_finite(scale):
		return false
	for request in requests:
		if not request.is_finite() or request.z < 0:
			return false
	var params := _parameters(center, scale, spheres)
	if params.is_empty():
		return false
	var rebuild_shore := _shared and params[378].w > 0 and _shore_level != level + params[364].x
	if rebuild_shore:
		if not _prepare_shore():
			return false
	elif _shore_scratch.is_valid() and time - _shore_last_use >= 0.5:
		# Keep the jump-flood storage through a continuous water-level edit.
		_release_shore()
	var view_index := 0
	if view.size() == 7:
		view_index = params.size()
		params.append_array(view)
	var extra_index := params.size()
	if config.local_fft:
		params.append_array(config.local_fft.fft_parameters())
	if profile_gpu or profile_gpu_total:
		_rd.capture_timestamp("Water/Begin")
	var shallow_delta := maxf(0.0, delta - _advanced_shallows)
	if _river_rect.z > 0.0:
		river.prepare(level + params[364].x, true, shallow_delta)
	if profile_gpu:
		_rd.capture_timestamp("Water/River")
	params[375].w = 2.0 if _beach and shallow.is_river() else float(_beach)
	if _beach:
		if not prepare_reef_bed():
			return false
		params[377].w = float(shallow.prepare(level + params[364].x, true, shallow_delta))
	_write(0, params)
	_requests = requests.duplicate()
	var queries := PackedVector4Array()
	queries.resize(requests.size() * 12)
	for i in requests.size():
		queries[i * 12] = requests[i]
	_write(4, queries)
	frame += 1
	time += delta
	if profile_gpu:
		_rd.capture_timestamp("Water/FlowAndUpload")
	var list := _rd.compute_list_begin()
	var n := config.fft_size
	if n or config.local_fft:
		_bind(list, 0)
		for index in (2 if config.local_fft else 1):
			var side: int = n if index == 0 else config.local_fft.fft_size
			if not side:
				continue
			var start := 0 if index == 0 else config.fft_texels()
			for stage in 2:
				var fft := PackedInt32Array([side, stage]).to_byte_array()
				fft.append_array(PackedFloat32Array([time, config.gravity]).to_byte_array())
				var table := 341 if index == 0 else extra_index
				fft.append_array(PackedInt32Array([table, start, Data.FFT_ROWS, 0]).to_byte_array())
				fft_dispatches += 1
				_dispatch(list, fft, Data.FFT_ROWS if stage == 0 else side, Data.FFT_BANDS, 1)
	if profile_gpu:
		list = _profile_boundary("FFT")
	else:
		_bind(list, 1)
	var shift := 0 if _scale == 0.0 else roundi(log(scale / _scale) / log(2.0))
	var foam := config.layers[Data.FOAM]
	var filter := mini(config.slices - 2, int(foam.settings.get("_FilterWaves", 2)))
	var push := PackedInt32Array([0, -1, 0, 0, config.slices, n, spheres.size(), requests.size()]).to_byte_array()
	push.append_array(PackedFloat32Array([delta, time, config.gravity, level, center.x, center.y,
			scale, blend, 0, 0, filter, config.layers[Data.WAVES]._ShallowsMaximumDepth,
			0, visibility_extent, view_index, float(config.swell.get("_Mode") == 3)]).to_byte_array())
	push.resize(112)
	var prewarm := _foam_prewarm(params, push)
	if rebuild_shore:
		_shore_level = level + params[364].x
		_shore_distance(list, push.duplicate(), int(params[378].w))
	# Speed selects between cached fetch lengths in the wave pass.
	var fetch_key := Vector3(params[341].x, params[341].y, level + params[364].x)
	if _fetch_side > 0 and fetch_key != _fetch_key:
		var survey := push.duplicate()
		survey.encode_s32(8, SURVEY_FETCH)
		var groups := ceili(_fetch_side / 8.0)
		_dispatch(list, survey, groups, groups, 1)
		_fetch_key = fetch_key
	var counts := PackedInt32Array()
	for i in config.layers.size():
		counts.append(config.steps(i, delta) if i in Data.PERSISTENT and config.layers[i]._Enabled else 1)
	list = _dispatch_layers(list, push, params, counts, scale, delta, shift, prewarm, publish)
	_advanced_shallows = 0.0
	if _shared and publish:
		_bind(list, 2)
		var side: int = config.layers[Data.WAVES].size_px
		var flow := config.layers[Data.FLOW]
		if flow._Enabled:
			side = maxi(side, flow.size_px)
		var groups := ceili(maxi(side, foam.size_px if foam._Enabled else 1) / 8.0)
		_rd.compute_list_dispatch(list, groups, groups, config.slices)
	_rd.compute_list_end()
	if _impact_read:
		_impact_read = false
		var offset := (_map_capacity + _fetch_side * _fetch_side) * 16
		_impact_pending = _rd.buffer_get_data_async(_buffers[5], _receive_impacts.bind(beach_center),
				offset, IMPACT_SIDE * IMPACT_SIDE * 32) == OK
	if profile_gpu or profile_gpu_total:
		_rd.capture_timestamp("Water/Publish")
	if not _shared:
		_rd.submit()
	_before = params
	_scale = scale
	_pending = not _shared
	return true


func _dispatch_layers(list: int, push: PackedByteArray, params: PackedVector4Array, counts: PackedInt32Array,
		scale: float, delta: float, shift: int, prewarm: int, publish: bool) -> int:
	for i in config.layers.size():
		var layer := config.layers[i]
		if not layer._Enabled:
			continue
		var persistent := i in Data.PERSISTENT
		var count := counts[i]
		# A held foam grid has no transport or injection. Preserve the existing
		# fetch refresh on publication. surveyFetch addresses XY only, not cascades.
		if i == Data.FOAM and count == 0 and prewarm == 0 and not layer._Blur \
				and not maps.has("FoamLod") and _inputs.is_empty() and shift == 0 \
				and (not publish or (schedule_foam and not layer.fresh and config.source_path == Data.ISLAND_PATH \
				and params[363 + i].y <= 0.0)):
			var same_grid := true
			for s in config.slices:
				var index := 11 + Data.MAX_SLICES * i + s
				if params[index] != params[index + 165]:
					same_grid = false
					break
			if same_grid:
				if publish and _fetch_side > 0:
					push.encode_s32(0, i)
					push.encode_s32(4, -1)
					push.encode_s32(8, SURVEY_FETCH)
					var side := ceili(layer.size_px / 8.0)
					_dispatch(list, push, side, side, 1)
				if profile_gpu:
					list = _profile_boundary(Data.ORDER[i])
				continue
		var groups := ceili(layer.size_px / 8.0)
		if i == Data.DYNAMIC and params[363 + i].z > 0 \
				and not _before.is_empty() and _before[363 + i].z == 0:
			# Rebuild activity from the last dense result before reading its history.
			push.encode_s32(0, i)
			push.encode_s32(4, -1)
			push.encode_s32(8, 1)
			_dispatch(list, push, groups, groups, config.slices)
		for step in maxi(1, count):
			push.encode_s32(0, i)
			push.encode_s32(4, -1)
			push.encode_s32(8, 0)
			push.encode_s32(12, int(step == 0))
			var dt := delta
			if persistent:
				dt = 1.0 / layer._SimulationFrequency if count else 0.0
			push.encode_float(32, dt)
			push.encode_float(64, shift if step == 0 else 0)
			push.encode_float(68, prewarm if i == Data.FOAM and step == 0 else 0)
			push.encode_float(80, layer.elapsed + maxf(0, count - step - 1) * dt)
			if i == Data.WAVES:
				_bind_field(list, i)
				for slice in range(config.slices - 1, -1, -1):
					push.encode_s32(4, slice)
					_dispatch(list, push, groups, groups, 1)
				_bind(list, 1)
				if params[389 + Data.WAVES].w > 0:
					push.encode_s32(4, -1)
					push.encode_s32(8, -1)
					_dispatch(list, push, groups, groups, config.slices)
				if _beach and not shallow.is_river():
					if profile_gpu:
						list = _profile_boundary("IncidentWaves")
					# Beach consumes incident waves before the separate Wakes contribution.
					var tiles := ceili(params[378].w / 8.0)
					push.encode_s32(4, -1)
					push.encode_s32(8, BEACH_INPUT)
					_bind_field(list, BEACH_INPUT)
					_dispatch(list, push, tiles, tiles, 1)
					_rd.compute_list_end()
					if profile_gpu:
						_rd.capture_timestamp("Water/BeachInput")
					shallow.step(maxf(0.0, delta - _advanced_shallows))
					if profile_gpu:
						_rd.capture_timestamp("Water/Beach")
					list = _rd.compute_list_begin()
					_bind(list, 1)
					if _shared and (_fetch_side and beach_center != Vector2.ZERO or not _reefs.is_empty()) and not _impact_pending \
							and time >= _impact_due and impacts.has_connections() and params[377].w > 0.0:
						_impact_due = time + 1.0 / 15.0
						_impact_read = true
						push.encode_s32(8, -8)
						_dispatch(list, push, IMPACT_SIDE / 8, IMPACT_SIDE / 8, 1)
					push.encode_s32(8, BEACH_BLEND)
					_bind_field(list, BEACH_BLEND)
					_dispatch(list, push, groups, groups, config.slices)
					_bind(list, 1)
					if profile_gpu:
						list = _profile_boundary("BeachBlend")
				if _separate_dynamic():
					# AnimatedWavesLod: query AfterAnimatedWaves before adding wakes.
					if not _requests.is_empty():
						push.encode_s32(8, -2)
						_dispatch(list, push, ceili(_requests.size() / 8.0), 1, 1)
					push.encode_s32(8, -3)
					for slice in range(config.slices - 1, -1, -1):
						push.encode_s32(4, slice)
						_dispatch(list, push, groups, groups, 1)
			elif i == 0 or i == Data.DYNAMIC:
				_bind_field(list, i)
				_dispatch(list, push, groups, groups, config.slices)
				_bind(list, 1)
			else:
				_dispatch(list, push, groups, groups, config.slices)
			if layer._Blur and scale < 32.0 and step + 1 == maxi(1, count):
				push.encode_s32(4, -1)
				for iteration in int(layer._BlurIterations):
					var depth := maxi(1, mini(config.slices, 4) - iteration)
					for mode in [3, 4]:
						push.encode_s32(8, mode)
						_dispatch(list, push, groups, groups, depth)
			if persistent:
				push.encode_s32(8, 1)
				_dispatch(list, push, groups, groups, config.slices)
			layer.fresh = false
		if profile_gpu:
			list = _profile_boundary("WakeCombine" if i == Data.WAVES else Data.ORDER[i])
	if not _requests.is_empty():
		push.encode_s32(8, 2)
		_dispatch(list, push, ceili(_requests.size() / 8.0), 1, 1)
		if profile_gpu:
			list = _profile_boundary("Queries")
	return list


func request_readback(callback: Callable) -> void:
	if not _requests.is_empty():
		_rd.buffer_get_data_async(_buffers[4], callback, 0, _requests.size() * NATIVE_BYTES)


func fetch() -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	if not _pending:
		return results
	_rd.sync()
	_pending = false
	if _requests.is_empty():
		return results
	var raw := _rd.buffer_get_data(_buffers[4], 0, _requests.size() * 192).to_float32_array()
	for i in _requests.size():
		var item := {"frame": frame, "request": _requests[i]}
		var base := i * 48
		item.after_animated = Vector4(raw[base], raw[base+1], raw[base+2], raw[base+3])
		for j in Data.ORDER.size():
			var k := (12 * i + j + 1) * 4
			item[Data.ORDER[j]] = Vector4(raw[k], raw[k + 1], raw[k + 2], raw[k + 3])
		results.append(item)
	return results


func close() -> void:
	if not _rd:
		return
	if _pending:
		fetch()
	_release_shore()
	_shore_bindings.clear()
	_shore_bytes = 0
	_shore_level = INF
	for pipeline in _field_pipelines.values():
		_rd.free_rid(pipeline)
	_field_pipelines.clear()
	for program in _programs:
		for i in [2, 1, 0]:
			if i != 2 or _rd.uniform_set_is_valid(program[i]):
				_rd.free_rid(program[i])
	shallow.close()
	for rid in [_dummy, _visibility_sampler]:
		if rid.is_valid():
			_rd.free_rid(rid)
	for rid in _textures:
		_rd.free_rid(rid)
	_textures.clear()
	for buffer in _buffers:
		_rd.free_rid(buffer)
	_programs.clear()
	_buffers.clear()
	buffer_bytes = 0
	if not _shared:
		_rd.free()
	_rd = null
