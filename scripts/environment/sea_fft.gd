extends RefCounted

const KERNEL := preload("res://assets/shaders/environment/sea_fft.glsl")
const SIZE := 256
const TILES := [64.0, 8.0, 2.0]

var displacement := Texture2DArrayRD.new()
var slopes := Texture2DArrayRD.new()
var _rd: RenderingDevice
var _shader: RID
var _pipeline: RID
var _set: RID
var _maps: Array[RID] = []
var _bands: RID
var _closed := false


func start() -> void:
	RenderingServer.call_on_render_thread(_allocate)


func _allocate() -> void:
	_rd = RenderingServer.get_rendering_device()
	_shader = _rd.shader_create_from_spirv(KERNEL.get_spirv())
	if not _shader.is_valid():
		return
	_pipeline = _rd.compute_pipeline_create(_shader)
	var format := RDTextureFormat.new()
	format.width = SIZE
	format.height = SIZE
	format.texture_type = RenderingDevice.TEXTURE_TYPE_2D_ARRAY
	format.array_layers = TILES.size()
	format.usage_bits = (RenderingDevice.TEXTURE_USAGE_STORAGE_BIT
			| RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT)
	var bindings: Array[RDUniform] = []
	for i in 4:
		var binding := RDUniform.new()
		binding.binding = i
		if i == 3:
			_bands = _rd.storage_buffer_create(14 * 16)
			binding.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
			binding.add_id(_bands)
		else:
			format.format = (RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT if i == 0
					else RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT)
			var rid := _rd.texture_create(format, RDTextureView.new())
			_maps.append(rid)
			binding.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
			binding.add_id(rid)
		bindings.append(binding)
	_set = _rd.uniform_set_create(bindings, _shader, 0)
	_publish.call_deferred(_maps[1], _maps[2])


func _publish(surface: RID, normal: RID) -> void:
	if not _closed:
		displacement.texture_rd_rid = surface
		slopes.texture_rd_rid = normal


func update(time: float, state: Dictionary) -> void:
	var heading := Vector2.RIGHT.rotated(deg_to_rad(state.direction))
	var controls := PackedFloat32Array([
		0.0, time, state.seed, state.layers,
		heading.x, heading.y, state.wind, 1.0 - state.spread,
		TILES[0], TILES[1], TILES[2], state.spread])
	var bands := PackedFloat32Array()
	for i in 14:
		var gain := 0.0 if state.mute[i] else db_to_linear(state.gain[i])
		var swell: float = state.swell if i >= 6 else 1.0
		# Convert the existing preset octave RMS to linear spectral density
		# over its deep-water angular frequency interval.
		var omega := sqrt(9.81 * TAU / pow(2.0, i - 4))
		var bandwidth := omega * (1.0 - 1.0 / sqrt(2.0))
		var power := pow(state.rms[i] * gain * swell, 2.0) / bandwidth
		bands.append_array(PackedFloat32Array([power, state.chop[i], 0.0, 0.0]))
	RenderingServer.call_on_render_thread(_dispatch.bind(controls, bands.to_byte_array()))


func _dispatch(controls: PackedFloat32Array, bands: PackedByteArray) -> void:
	if not _set.is_valid():
		return
	_rd.buffer_update(_bands, 0, bands.size(), bands)
	var list := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, _pipeline)
	_rd.compute_list_bind_uniform_set(list, _set, 0)
	for stage in 3:
		if stage > 0:
			_rd.compute_list_add_barrier(list)
		controls[0] = stage
		_rd.compute_list_set_push_constant(list, controls.to_byte_array(), 48)
		_rd.compute_list_dispatch(list, SIZE, int(controls[3]), 1)
	_rd.compute_list_end()


func close() -> void:
	_closed = true
	displacement.texture_rd_rid = RID()
	slopes.texture_rd_rid = RID()
	RenderingServer.call_on_render_thread(_free)


func _free() -> void:
	if _set.is_valid():
		_rd.free_rid(_set)
	for rid in _maps:
		_rd.free_rid(rid)
	for rid in [_bands, _pipeline, _shader]:
		if rid.is_valid():
			_rd.free_rid(rid)
