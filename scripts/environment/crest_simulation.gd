extends RefCounted
## Independent RenderingDevice provider. Step and fetch are separate so an
## outstanding query remains associated with its original frame and positions.
const Data := preload("res://scripts/environment/crest_data.gd")
const FFT := preload("res://assets/shaders/environment/crest_fft.glsl")
const FIELDS := preload("res://assets/shaders/environment/crest_fields.glsl")
const MAX_SPHERES := 64
const MAX_INPUTS := 64
const INPUT_STRIDE := 6
const MAX_QUERIES := 4096

var config: Data
var buffer_bytes := 0
var fft_dispatches := 0
var suppress_ambient := false
var has_domains := false
var multiple_domains := false
var frame := 0
var time := 0.0
var level := 0.0
var constants := {}
var maps := {}
var _inputs: Array = []
var _returns := 0
var _rd: RenderingDevice
var _buffers: Array[RID] = []
var _programs: Array[Array] = []
var _field_bindings: Array[RDUniform] = []
var _views := {}
var _before := PackedVector4Array()
var _scale := 0.0
var _pending := false
var _requests := PackedVector4Array()
var _map_capacity := 1
var _shared := false
var _textures: Array[RID] = []
var _static_maps_uploaded := false
var visibility_texture := RID()
var visibility_extent := 0.0
var _visibility_sampler := RID()
var _dummy := RID()
const Stream := preload("res://scripts/environment/island_stream.gd")
var stream: Stream
var shallow := preload("res://scripts/environment/island_shallows.gd").new()
# Keep native requests and their eleven field results contiguous.
# Island readback appends one transport vector per request after the native block.
const NATIVE_BYTES := 192
const TRANSPORT_BYTES := 16
var _beach := false
var _shore_level := INF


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
		if _beach:
			var solver := shallow.solver
			bindings.append(solver.sample_binding(9, solver.state[2]))
			bindings.append(solver.sample_binding(10, shallow.shore))
			bindings.append(solver.sample_binding(11, solver.state[0]))
			bindings.append(solver.sample_binding(12, solver.flow))
		else:
			for slot in [9, 10, 11, 12]:
				var fallback := RDUniform.new()
				fallback.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
				fallback.binding = slot
				fallback.add_id(_visibility_sampler)
				fallback.add_id(texture)
				bindings.append(fallback)
		if stream:
			bindings.append(stream.solver.sample_binding(13, stream.solver.state[0]))
			bindings.append(stream.solver.sample_binding(14, stream.solver.state[2]))
			bindings.append(stream.solver.sample_binding(15, stream.solver.flow))
		else:
			for slot in [13, 14, 15]:
				var unused := RDUniform.new()
				unused.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
				unused.binding = slot
				unused.add_id(_visibility_sampler)
				unused.add_id(texture)
				bindings.append(unused)
		_field_bindings = bindings
	var uniforms := _rd.uniform_set_create(bindings, shader, 0)
	_programs.append([shader, pipeline, uniforms])
	return pipeline.is_valid() and uniforms.is_valid()


func _separate_dynamic() -> bool:
	return config.source_path == Data.ISLAND_PATH and config.layers[Data.DYNAMIC]._Enabled


func start(data: Data, map_capacity := 1, shared := false) -> bool:
	if _rd != null or data.layers.size() != 11:
		return false
	config = data
	_shared = shared
	_rd = RenderingServer.get_rendering_device() if shared else RenderingServer.create_local_rendering_device()
	if not _rd:
		return false
	_map_capacity = maxi(1, map_capacity)
	var scratch := 1
	if (_shared or has_domains) and maps.has("DepthLod"):
		scratch = 2 * maps.DepthLod.pixels.size()
	# Crest's temporary DynamicWavesTarget has the Animated Waves layout.
	if _separate_dynamic():
		var side: int = config.layers[Data.WAVES].size_px
		scratch = maxi(scratch, config.slices * side * side)
	for layer in config.layers:
		if layer._Enabled and layer._Blur:
			scratch = maxi(scratch, mini(4, config.slices) * layer.size_px * layer.size_px)
	var extra_size: int = config.local_fft.fft_size if config.local_fft else 0
	var counts := [424 + 4 * MAX_SPHERES + INPUT_STRIDE * MAX_INPUTS + 14 + 2 * 1024, config.texels, config.history_texels,
			32 * (config.fft_size * config.fft_size + extra_size * extra_size), (13 if shared and has_domains else 12) * MAX_QUERIES, _map_capacity, scratch]
	for count in counts:
		var bytes := maxi(1, count) * 16
		var buffer := _rd.storage_buffer_create(bytes)
		if not buffer.is_valid():
			return false
		buffer_bytes += bytes
		_buffers.append(buffer)
		_rd.buffer_clear(buffer, 0, bytes)
	_beach = shared and has_domains and config.source_path == Data.ISLAND_PATH
	if stream:
		if not _beach or shallow.is_river() or not stream.attach(_rd, maps.DepthLod.pixels, maps.DepthLod.width):
			return false
		shallow.stream_liquid = stream.solver.state[0]
		shallow.stream_rect = Vector4(stream.center.x, stream.center.y, Stream.WIDTH, maps.DepthLod.width)
	if not shallow.create_input(_rd, maps.DepthLod.pixels if _beach else PackedVector4Array(),
			maps.DepthLod.width if _beach else 0.0):
		return false
	return _program(FFT, [0, 3]) and _program(FIELDS, [0, 1, 2, 3, 4, 5, 6])


func create_surface() -> Array[RID]:
	var format := RDTextureFormat.new()
	format.width = config.layers[Data.WAVES].size_px
	format.height = format.width
	format.texture_type = RenderingDevice.TEXTURE_TYPE_2D_ARRAY
	format.array_layers = config.slices
	format.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	format.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
	for i in 6:
		if i == 4:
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


func replace_domains(pixels: PackedVector4Array, forcing: PackedVector4Array, multiple: bool) -> void:
	if not has_domains or not _rd:
		return
	multiple_domains = multiple
	maps.DepthLod.pixels = pixels
	if _beach:
		shallow.replace_bed(pixels)
		if stream:
			stream.refresh(pixels, maps.DepthLod.width)
	if not forcing.is_empty():
		maps.FlowLod.pixels = forcing
	_static_maps_uploaded = false
	_shore_level = INF
	_retire_views({})
	# Retire waves and foam before a new bed can expose previously dry cells.
	if config.history_texels:
		_rd.buffer_clear(_buffers[2], 0, config.history_texels * 16)
	for i in Data.PERSISTENT:
		config.layers[i].fresh = true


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
		if has_domains and i == 0:
			params[363] = Vector4(-65504, 65504, 1, -2 if multiple_domains else -1)
		if multiple_domains and i == 2:
			params[365].z = -1.0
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
	_write(5, pixels)
	_static_maps_uploaded = _shared or has_domains
	params[363 + Data.DYNAMIC].w = float(_separate_dynamic())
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
		var shift: Vector2 = body.get("displacement_xz", Vector2.ZERO) * body.get("_CompensateForWaveMotion", 0.45)
		params.append(Vector4(position.x - shift.x, position.z - shift.y, 1.1 * radius, immersion))
		params.append(Vector4(v.x, v.y, v.z, 0.75 * sqrt(params[358].z) * body.get("_Weight", 1.0)))
		params.append(Vector4(body.get("_VelocityOffset", 0.04), body.get("_WeightVerticalMultiplier", 0.5),
				body.get("_InnerSphereOffset", 0.109), body.get("_InnerSphereMultiplier", 1.55)))
		params.append(Vector4(travel.x, travel.y, 2.0 if body.get("_BoostLargeWaves", false) else 1.0, body.get("owner", 0)))
	var inputs := _inputs
	if config.source_path == Data.ISLAND_PATH and config.layers[Data.FOAM]._Enabled:
		inputs = _inputs + contact_foam(spheres, MAX_INPUTS - _inputs.size())
	for i in Data.ORDER.size():
		params[389 + i].z = params.size()
		for item in inputs:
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
			params.append(Vector4(pose.origin.x, pose.origin.z, size[size.max_axis_index()],
					float(item.get("_Inverted", false))))
	if not suppress_ambient and not config.swell_waves.is_empty():
		# Animated Waves is always composed. Its fallback W stores the table offset.
		params[363 + Data.WAVES].w = params.size()
		params.append_array(config.swell_waves)
	return params


## Transient additive FoamLod inputs. Do not invalidate the domain or
## persist these in a preset. The foam pass owns advection and decay.
static func contact_foam(spheres: Array, capacity: int) -> Array:
	var result := []
	for sphere in spheres:
		if result.size() >= capacity:
			break
		var speed: float = sphere.get("shear", 0.0)
		if speed <= 0.0 or sphere._Weight <= 0.0:
			continue
		var diameter: float = 2.0 * sphere.radius
		var pose := Transform3D(Basis.from_scale(Vector3.ONE * diameter), sphere.position)
		result.append({"layer": "FoamLod", "transform": pose, "_Blend": 1, "_FeatherWidth": 0.25,
				"value": Vector4(speed * sphere._Weight / diameter, 0, 0, 0)})
	return result


func set_inputs(items: Array) -> void:
	_inputs = items


func _bind(list: int, program: int) -> void:
	_rd.compute_list_bind_compute_pipeline(list, _programs[program][1])
	_rd.compute_list_bind_uniform_set(list, _programs[program][2], 0)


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


func _shore_distance(list: int, push: PackedByteArray, side: int) -> void:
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


# PersistentLod.LoadCameraData. The FFT, input maps and temporary fields are
# shared. Only the dynamic wave history survives between physics view updates.
func _retire_views(active: Dictionary) -> void:
	for id in _views.keys():
		if active.has(id):
			continue
		var state: Dictionary = _views[id]
		_rd.free_rid(state.bindings)
		_rd.free_rid(state.history)
		buffer_bytes -= state.bytes
		_views.erase(id)


func _create_view(id: int, center: Vector2) -> bool:
	var side: int = config.layers[Data.DYNAMIC].size_px
	var bytes := config.slices * side * side * 16
	var history := _rd.storage_buffer_create(bytes)
	if not history.is_valid():
		return false
	_rd.buffer_clear(history, 0, bytes)
	var bindings := _field_bindings.duplicate()
	var slot := RDUniform.new()
	slot.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	slot.binding = 2
	slot.add_id(history)
	bindings[2] = slot
	var uniforms := _rd.uniform_set_create(bindings, _programs[1][0], 0)
	if not uniforms.is_valid():
		_rd.free_rid(history)
		return false
	buffer_bytes += bytes
	_views[id] = {"history": history, "bindings": uniforms, "bytes": bytes, "center": center}
	return true


# GetClosestViewpoint: nearby bodies share the full-detail region of LOD 0.
# Keep prior hosts first so a change of request order cannot move their grids.
func _contact_views(owners: PackedInt64Array, queries: PackedVector4Array) -> Array:
	var anchors := {}
	for i in owners.size():
		var id := owners[i]
		if id != 0 and not anchors.has(id):
			anchors[id] = Vector2(_requests[i].x, _requests[i].y)
	var centers := {}
	var priority := _views.keys()
	for id in anchors:
		if not _views.has(id):
			priority.append(id)
	var radius: float = config.renderer._ScaleRange.x
	for id in priority:
		if not anchors.has(id):
			continue
		var at: Vector2 = anchors[id]
		var covered := false
		for pos: Vector2 in centers.values():
			var distance := (pos - at).abs()
			if maxf(distance.x, distance.y) <= radius:
				covered = true
				break
		if not covered:
			centers[id] = at
	_retire_views(centers)
	var views := []
	for id in centers:
		if not _views.has(id) and not _create_view(id, centers[id]):
			return []
		views.append({"state": _views[id], "position": centers[id]})
	var routes := {}
	for id in anchors:
		var nearest := INF
		for index in views.size():
			var offset: Vector2 = (anchors[id] - views[index].position).abs()
			var distance := offset.length_squared()
			if maxf(offset.x, offset.y) <= radius and distance < nearest:
				routes[id] = index + 1
				nearest = distance
	for i in owners.size():
		queries[i * 12 + 11].w = routes.get(owners[i], 0)
	return views


func submit(delta: float, center: Vector2, scale: float, requests: PackedVector4Array,
		spheres := [], blend := 0.0, view := PackedVector4Array(),
		owners := PackedInt64Array()) -> bool:
	if not _rd or _pending or delta < 0 or scale <= 0 or spheres.size() > MAX_SPHERES or requests.size() > MAX_QUERIES:
		return false
	if not is_finite(delta) or not center.is_finite() or not is_finite(scale):
		return false
	if not owners.is_empty() and (owners.size() != requests.size() or not _separate_dynamic()):
		return false
	for request in requests:
		if not request.is_finite() or request.z < 0:
			return false
	# A delayed frame can run several wave steps. Keep ballistic impacts
	# at the end of the buffer so only the first step in each view sees them.
	_returns = 0
	if config.source_path == Data.ISLAND_PATH and spheres.any(func(item): return item.get("secondary", false)):
		var hits := spheres.filter(func(item): return item.get("secondary", false))
		_returns = hits.size()
		spheres = spheres.filter(func(item): return not item.get("secondary", false)) + hits
	var params := _parameters(center, scale, spheres)
	if params.is_empty():
		return false
	var view_index := 0
	if view.size() == 6:
		view_index = params.size()
		params.append_array(view)
	var extra_index := params.size()
	if config.local_fft:
		params.append_array(config.local_fft.fft_parameters())
	# Rotate the ocean spectrum without restarting its phase clock or changing swell.
	if config.source_path == Data.ISLAND_PATH and config.fft_size and not _before.is_empty():
		var previous := _before[341]
		var wind := params[341]
		var blend_wind := 1.0 - exp(-delta * 4.0)
		var angle := lerp_angle(atan2(previous.y, previous.x), atan2(wind.y, wind.x), blend_wind)
		params[341] = Vector4(cos(angle), sin(angle), lerpf(previous.z, wind.z, blend_wind),
				lerpf(previous.w, wind.w, blend_wind))
	params[375].w = 2.0 if _beach and shallow.is_river() else float(_beach and not suppress_ambient)
	if _beach:
		params[377].w = float(shallow.prepare(level + params[364].x, params[375].w > 0.0, delta))
	var stream_index := 0
	if stream and not suppress_ambient:
		stream.prepare(level + params[364].x, true, delta)
		stream_index = params.size()
		params.append(shallow.stream_rect)
	elif stream:
		stream.prepare(level + params[364].x, false, delta)
		stream.step(0)
	_write(0, params)
	_requests = requests.duplicate()
	var queries := PackedVector4Array()
	queries.resize(requests.size() * 12)
	for i in requests.size():
		queries[i * 12] = requests[i]
	var contacts := _contact_views(owners, queries)
	if contacts.is_empty() and owners.count(0) != owners.size():
		return false
	_write(4, queries)
	frame += 1
	time += delta
	var list := _rd.compute_list_begin()
	var n := 0 if suppress_ambient else config.fft_size
	if n or config.local_fft:
		_bind(list, 0)
		for index in (2 if config.local_fft else 1):
			var side: int = n if index == 0 else config.local_fft.fft_size
			if not side:
				continue
			var start := 0 if index == 0 else 32 * n * n
			for stage in 2:
				var fft := PackedInt32Array([side, stage]).to_byte_array()
				fft.append_array(PackedFloat32Array([time, config.gravity]).to_byte_array())
				fft.append_array(PackedInt32Array([341 if index == 0 else extra_index, start, 0, 0]).to_byte_array())
				fft_dispatches += 1
				_dispatch(list, fft, side, 16, 1)
	_bind(list, 1)
	var shift := 0 if _scale == 0.0 else roundi(log(scale / _scale) / log(2.0))
	var foam := config.layers[Data.FOAM]
	var filter := mini(config.slices - 2, int(foam.settings.get("_FilterWaves", 2)))
	var push := PackedInt32Array([0, -1, 0, 0, config.slices, n, spheres.size(), requests.size()]).to_byte_array()
	push.append_array(PackedFloat32Array([delta, time, config.gravity, level, center.x, center.y,
			scale, blend, 0, 0, filter, config.layers[Data.WAVES]._ShallowsMaximumDepth,
			0, visibility_extent, view_index, float(config.swell.get("_Mode") == 3)]).to_byte_array())
	push.resize(128)
	push.encode_float(124, stream_index)
	var prewarm := _foam_prewarm(params, push)
	if (_shared or has_domains) and params[378].w > 0 and _shore_level != level + params[364].x:
		_shore_level = level + params[364].x
		_shore_distance(list, push.duplicate(), int(params[378].w))
	var counts := PackedInt32Array()
	for i in config.layers.size():
		counts.append(config.steps(i, delta) if i in Data.PERSISTENT and config.layers[i]._Enabled else 1)
	list = _dispatch_layers(list, push, params, counts, scale, delta, shift, prewarm, false)
	if _shared:
		_bind(list, 2)
		var side: int = config.layers[Data.WAVES].size_px
		var groups := ceili(maxi(side, foam.size_px if foam._Enabled else 1) / 8.0)
		_rd.compute_list_dispatch(list, groups, groups, config.slices)
	_rd.compute_list_end()
	# The published camera arrays are independent of the scratch fields below.
	for index in contacts.size():
		var state: Dictionary = contacts[index].state
		var at: Vector2 = contacts[index].position
		var base: float = config.renderer._ScaleRange.x
		list = _rd.compute_list_begin()
		_rd.compute_list_bind_compute_pipeline(list, _programs[1][1])
		_rd.compute_list_bind_uniform_set(list, state.bindings, 0)
		push.encode_float(48, at.x)
		push.encode_float(52, at.y)
		push.encode_float(56, base)
		push.encode_float(60, 0.0)
		push.encode_float(112, state.center.x)
		push.encode_float(116, state.center.y)
		push.encode_float(120, index + 1)
		list = _dispatch_layers(list, push, params, counts, base, delta, 0, 0, true)
		_rd.compute_list_end()
		state.center = at
	if not _shared:
		_rd.submit()
	_before = params
	_scale = scale
	_pending = not _shared
	return true


func _dispatch_layers(list: int, push: PackedByteArray, params: PackedVector4Array, counts: PackedInt32Array,
		scale: float, delta: float, shift: int, prewarm: int, physics: bool) -> int:
	for i in config.layers.size():
		var layer := config.layers[i]
		if not layer._Enabled or (physics and i > Data.WAVES):
			continue
		var persistent := i in Data.PERSISTENT
		var count := counts[i]
		var groups := ceili(layer.size_px / 8.0)
		var sphere_count := push.decode_s32(24)
		for step in maxi(1, count):
			if i == Data.DYNAMIC and _returns:
				push.encode_s32(24, sphere_count if step == 0 else sphere_count - _returns)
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
				for slice in range(config.slices - 1, -1, -1):
					push.encode_s32(4, slice)
					_dispatch(list, push, groups, groups, 1)
				if params[389 + Data.WAVES].w > 0:
					push.encode_s32(4, -1)
					push.encode_s32(8, -1)
					_dispatch(list, push, groups, groups, config.slices)
				if _beach and not shallow.is_river():
					# Gather only the camera's incident waves. All views reuse the same beach.
					push.encode_s32(4, -1)
					if not physics:
						var tiles := ceili(params[378].w / 8.0)
						if not suppress_ambient:
							push.encode_s32(8, -5)
							_dispatch(list, push, tiles, tiles, 1)
						_rd.compute_list_end()
						shallow.step(delta)
						list = _rd.compute_list_begin()
						_bind(list, 1)
					if not suppress_ambient:
						push.encode_s32(8, -6)
						_dispatch(list, push, groups, groups, config.slices)
				if _separate_dynamic():
					# AnimatedWavesLod: query AfterAnimatedWaves before adding wakes.
					if not _requests.is_empty():
						push.encode_s32(8, -2)
						_dispatch(list, push, ceili(_requests.size() / 8.0), 1, 1)
					push.encode_s32(8, -3)
					for slice in range(config.slices - 1, -1, -1):
						push.encode_s32(4, slice)
						_dispatch(list, push, groups, groups, 1)
					push.encode_s32(4, -1)
					push.encode_s32(8, -4)
					_dispatch(list, push, groups, groups, config.slices)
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
		push.encode_s32(24, sphere_count)
		layer.fresh = false
	if not _requests.is_empty():
		push.encode_s32(8, 2)
		_dispatch(list, push, ceili(_requests.size() / 8.0), 1, 1)
	return list


func has_transport() -> bool:
	return _beach and (shallow.is_river() or not suppress_ambient)


func request_readback(callback: Callable) -> void:
	if not _requests.is_empty():
		var stride := NATIVE_BYTES + (TRANSPORT_BYTES if has_transport() else 0)
		_rd.buffer_get_data_async(_buffers[4], callback, 0, _requests.size() * stride)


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
	_retire_views({})
	_field_bindings.clear()
	for program in _programs:
		for i in [2, 1, 0]:
			if i != 2 or _rd.uniform_set_is_valid(program[i]):
				_rd.free_rid(program[i])
	shallow.close()
	if stream:
		stream.close()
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
