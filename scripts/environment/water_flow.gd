extends RefCounted

## Render-thread tile. Only the crest and support samples cross back to the physics thread.
const KERNEL := preload("res://assets/shaders/environment/water_flow.glsl")
const SECTORS := 32
const STEP := 1.0 / 60.0
const GRAVITY := 9.81
const MAX_SPEED := 1.3
const MAX_RISE := 0.11

var texture := Texture2DRD.new()
var transport := Texture2DRD.new()
var crest := PackedFloat32Array()
var support := Vector3.ZERO
var ready := false
var tile_origin: Vector2
var contour := PackedFloat32Array()
var drift := Vector2.ZERO
var native_sea := false
var sphere_velocity := 0.0
var sphere_weight := 0.0
var hulls := {}
var incident: RID
var _source: RID
var _source_set: RID
var _empty: RID
var _contacts: RID

var _size: int
var _cell: float
var _depth: float
var _substeps: int
var _water_extent: float
var _level: float
var _bed: Texture2D
var _rd: RenderingDevice
var _shader: RID
var _pipeline: RID
var _states: Array[RID] = []
var _history: Array[RID] = []
var _sets: Array[RID] = []
var _sampler: RID
var _samples: RID
var _epoch := 0


func initialize(material: ShaderMaterial, size: int, extent: float, speed: float) -> void:
	_bed = material.get_shader_parameter("bed_height")
	_water_extent = material.get_shader_parameter("water_extent")
	_level = material.get_shader_parameter("water_level")
	_size = size
	_cell = extent / size
	# Limit the participating depth offshore to retain the configured wave speed.
	_depth = speed * speed / GRAVITY
	var max_signal := MAX_SPEED + sqrt(GRAVITY * (_depth + MAX_RISE))
	# Two spatial axes, CFL <= 0.85. An even number lands back on the display texture.
	_substeps = 2 * maxi(1, ceili(STEP * max_signal / (_cell * 0.85)))
	RenderingServer.call_on_render_thread(_create)


func _binding(index: int, type: RenderingDevice.UniformType, ids: Array[RID]) -> RDUniform:
	var uniform := RDUniform.new()
	uniform.binding = index
	uniform.uniform_type = type
	for id in ids:
		uniform.add_id(id)
	return uniform


func _create() -> void:
	_rd = RenderingServer.get_rendering_device()
	if _rd == null:
		return
	_allocate(RenderingServer.texture_get_rd_texture(_bed.get_rid()))
	if _sets.size() == 4:
		_publish.call_deferred(_states[0], _history[0])


func _allocate(bed_rid: RID) -> void:
	_shader = _rd.shader_create_from_spirv(KERNEL.get_spirv())
	if not _shader.is_valid():
		return
	_pipeline = _rd.compute_pipeline_create(_shader)
	if not _pipeline.is_valid():
		return
	var format := RDTextureFormat.new()
	format.width = _size
	format.height = _size
	format.format = RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT
	# The review probe samples discharge and transport outside gameplay.
	format.usage_bits = (RenderingDevice.TEXTURE_USAGE_STORAGE_BIT
			| RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT
			| RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT)
	for i in 3:
		var state := _rd.texture_create(format, RDTextureView.new())
		if not state.is_valid():
			return
		_states.append(state)
	# Only the completed RK step transports the surface pattern.
	format.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	for i in 2:
		var history := _rd.texture_create(format, RDTextureView.new())
		if not history.is_valid():
			return
		_history.append(history)
	_clear()
	var sampler := RDSamplerState.new()
	sampler.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	sampler.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	_sampler = _rd.sampler_create(sampler)
	format.texture_type = RenderingDevice.TEXTURE_TYPE_2D_ARRAY
	format.array_layers = 2
	format.width = 1
	format.height = 1
	_empty = _rd.texture_create(format, RDTextureView.new())
	_samples = _rd.storage_buffer_create((SECTORS + 1) * 16)
	_contacts = _rd.storage_buffer_create(16 * 4 + 16 + 8 * 64)
	if not (_sampler.is_valid() and bed_rid.is_valid() and _samples.is_valid()):
		return
	# A -> predictor -> B, B -> predictor -> A.
	for order in [[0, 0, 2], [2, 0, 1], [1, 1, 2], [2, 1, 0]]:
		var bindings: Array[RDUniform] = []
		for slot in 3:
			bindings.append(_binding(slot, RenderingDevice.UNIFORM_TYPE_IMAGE, [_states[order[slot]]]))
		bindings.append(_binding(3, RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, [_sampler, bed_rid]))
		bindings.append(_binding(4, RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, [_samples]))
		var previous: int = order[1]
		bindings.append(_binding(5, RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE,
				[_sampler, _history[previous]]))
		bindings.append(_binding(6, RenderingDevice.UNIFORM_TYPE_IMAGE, [_history[1 - previous]]))
		bindings.append(_binding(7, RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, [_contacts]))
		var uniforms := _rd.uniform_set_create(bindings, _shader, 0)
		if not uniforms.is_valid():
			return
		_sets.append(uniforms)


func _publish(rid: RID, history: RID) -> void:
	if texture != null:
		texture.texture_rd_rid = rid
		transport.texture_rd_rid = history
		ready = true


func advance(
		origin: Vector2, body: Vector4, motion: Vector2, hits: PackedVector4Array,
		rotation: Vector3, following: Vector2) -> void:
	# Three signed 10-bit rim speeds at 1/128 m/s leave all four return
	# impulses available in the 128-byte push constant.
	var packed := (1 << 30) if native_sea else 0
	for i in 3:
		packed |= (roundi(rotation[i] * 128.0) & 1023) << (10 * i)
	var shift := Vector2i(((origin - tile_origin) / _cell).round()).clampi(-_size, _size)
	tile_origin = origin
	var params := PackedFloat32Array([
		origin.x, origin.y, _cell, STEP / (2 if native_sea else _substeps), _water_extent, _level, _depth, 0.0,
		body.x, body.y, body.z, body.w, motion.x, motion.y, 0.0, 0.0,
	])
	params.resize(32)
	for i in mini(4, hits.size()):
		for j in 4:
			params[16 + 4 * i + j] = hits[i][j]
	var contacts := contour.duplicate()
	contacts.resize(16)
	if native_sea:
		contacts[0] = sphere_velocity
		contacts[1] = sphere_weight
	contacts.append_array(PackedFloat32Array([drift.x, drift.y, mini(hulls.size(), 8), float(incident.is_valid())]))
	for id in hulls.keys().slice(0, 8):
		contacts.append_array(hulls[id])
	RenderingServer.call_on_render_thread(_dispatch.bind(params, shift, packed, following, _epoch,
			contacts.to_byte_array(), incident))


func _dispatch(
		params: PackedFloat32Array, shift: Vector2i, packed: int, following: Vector2,
		epoch: int, contacts: PackedByteArray, source: RID) -> void:
	if not source.is_valid():
		source = _empty
	if source != _source:
		if _rd.uniform_set_is_valid(_source_set):
			_rd.free_rid(_source_set)
		var binding := _binding(0, RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, [_sampler, source])
		_source_set = _rd.uniform_set_create([binding], _shader, 1)
		_source = source
	var groups := ceili(_size / 8.0)
	var sample_rim := params[10] > 0.0
	var data := params.to_byte_array()
	data.encode_half(28, following.x)
	data.encode_half(30, following.y)
	data.encode_s16(56, shift.x)
	data.encode_s16(58, shift.y)
	data.encode_u32(60, packed)
	_rd.buffer_update(_contacts, 0, contacts.size(), contacts)
	var list := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, _pipeline)
	_rd.compute_list_bind_uniform_set(list, _source_set, 1)
	# Two Dynamic Waves steps return the ping-pong pair to the published RID.
	var passes := 4 if (packed & (1 << 30)) != 0 else _substeps * 2
	for i in passes:
		# Signed step distinguishes predictor and corrector. Zero gathers samples.
		data.encode_float(12, -params[3] if i % 2 == 0 else params[3])
		if i == 2:
			data.encode_u32(56, 0)
		if i > 0:
			_rd.compute_list_add_barrier(list)
		_rd.compute_list_bind_uniform_set(list, _sets[i % 4], 0)
		_rd.compute_list_set_push_constant(list, data, 128)
		_rd.compute_list_dispatch(list, groups, groups, 1)
	if sample_rim:
		data.encode_float(12, 0.0)
		data.encode_u32(56, 0)
		_rd.compute_list_add_barrier(list)
		_rd.compute_list_bind_uniform_set(list, _sets[0], 0)
		_rd.compute_list_set_push_constant(list, data, 128)
		_rd.compute_list_dispatch(list, 4, 1, 1)
	_rd.compute_list_end()
	if sample_rim:
		# At rest only read the final vector. Old bow data cannot drive a restart.
		var offset := 0 if params[11] > 0.0 else SECTORS * 16
		_rd.buffer_get_data_async(_samples, _receive.bind(epoch), offset, (SECTORS + 1) * 16 - offset)


func _receive(bytes: PackedByteArray, epoch: int) -> void:
	_accept.call_deferred(bytes.to_float32_array(), epoch)


func _accept(values: PackedFloat32Array, epoch: int) -> void:
	if not ready or epoch != _epoch or values.size() < 4:
		return
	support = Vector3(values[-4], values[-3], values[-2])
	if values.size() == 4 * (SECTORS + 1):
		values.resize(4 * SECTORS)
		crest = values


func forget_crest() -> void:
	_epoch += 1
	crest.clear()
	support = Vector3.ZERO


func reset() -> void:
	forget_crest()
	RenderingServer.call_on_render_thread(_clear)


func _clear() -> void:
	for rid in _states + _history:
		_rd.texture_clear(rid, Color(0, 0, 0, 0), 0, 1, 0, 1)


func close() -> void:
	ready = false
	texture.texture_rd_rid = RID()
	texture = null
	transport.texture_rd_rid = RID()
	transport = null
	RenderingServer.call_on_render_thread(_free)


func _free() -> void:
	if _rd == null:
		return
	for rid in _sets + [_source_set]:
		if _rd.uniform_set_is_valid(rid):
			_rd.free_rid(rid)
	for rid in _states + _history:
		_rd.free_rid(rid)
	for rid in [_empty, _contacts, _samples, _sampler, _pipeline, _shader]:
		if rid.is_valid():
			_rd.free_rid(rid)
