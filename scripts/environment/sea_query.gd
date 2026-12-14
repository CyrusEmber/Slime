extends RefCounted

## One small async batch per rendered frame. Samples expire on teleport or missed updates.
const KERNEL := preload("res://assets/shaders/environment/sea_query.glsl")
const LIMIT := 32
var _requests := {}
var _results := {}
var _rd: RenderingDevice
var _shader: RID
var _pipeline: RID
var _buffer: RID
var _sampler: RID
var _set: RID
var _textures := []
var _closed := false


func sample(body: Node3D, at: Vector2, radius: float, drift: Vector2) -> Dictionary:
	var id := body.get_instance_id()
	if _requests.size() < LIMIT or _requests.has(id):
		_requests[id] = Vector3(at.x, at.y, clampf(radius, 0.12, 1.5))
	var result: Dictionary = _results.get(id, {})
	if not result.is_empty() and at.distance_to(result.at) > maxf(radius, 0.75):
		_results.erase(id)
		result = {}
	if not result.is_empty() and at.distance_to(result.at) <= maxf(radius, 0.75):
		var age := Engine.get_physics_frames() - int(result.tick)
		if age < 18:
			var mix := 1.0 - smoothstep(6.0, 18.0, age)
			var slope: Vector2 = result.slope * mix
			return {"height": result.height * mix, "slope": slope,
				"normal": Vector3(-slope.x, 1, -slope.y).normalized(),
				"velocity": drift.lerp(result.velocity, mix), "depth": result.depth,
				"valid": true, "tick": result.tick}
	return {"height": 0.0, "slope": Vector2.ZERO, "normal": Vector3.UP, "velocity": drift,
		"valid": false, "depth": 0.0, "tick": -1}


func submit(material: ShaderMaterial, flow, drift: Vector2, tiles: Array) -> void:
	if _requests.is_empty() or not flow or not flow.ready:
		return
	var rect := Vector4(flow.tile_origin.x, flow.tile_origin.y, flow._size * flow._cell, flow._size * flow._cell)
	if material.get_shader_parameter("ripple_enabled") == true:
		rect = material.get_shader_parameter("ripple_rect")
	var constants := PackedFloat32Array([
		rect.x, rect.y, rect.z, rect.w, flow._level, flow._water_extent, flow._depth,
		float(material.get_shader_parameter("flow_active") == true), tiles[0], tiles[1],
		float(flow.incident.is_valid()), 0,
		drift.x, drift.y, _requests.size(), float(material.get_shader_parameter("ripple_enabled") == true)])
	var textures := [material.get_shader_parameter("displacements").texture_rd_rid,
		material.get_shader_parameter("height_field").get_rid(), flow.texture.texture_rd_rid,
		material.get_shader_parameter("bed_height").get_rid()]
	var batch := _requests
	_requests = {}
	RenderingServer.call_on_render_thread(_run.bind(textures, constants.to_byte_array(),
			batch, Engine.get_physics_frames()))


func _run(textures: Array, constants: PackedByteArray, batch: Dictionary, tick: int) -> void:
	if not _rd:
		_rd = RenderingServer.get_rendering_device()
		_shader = _rd.shader_create_from_spirv(KERNEL.get_spirv())
		_pipeline = _rd.compute_pipeline_create(_shader)
		_buffer = _rd.storage_buffer_create(LIMIT * 32)
		var sampler := RDSamplerState.new()
		sampler.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
		sampler.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
		_sampler = _rd.sampler_create(sampler)
	for index in [1, 3]:
		textures[index] = RenderingServer.texture_get_rd_texture(textures[index])
		if not textures[index].is_valid():
			return
	if _textures != textures or not _rd.uniform_set_is_valid(_set):
		if _rd.uniform_set_is_valid(_set):
			_rd.free_rid(_set)
		_textures = textures
		var bindings: Array[RDUniform] = []
		for index in 5:
			var binding := RDUniform.new()
			binding.binding = index
			if index < 4:
				binding.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
				binding.add_id(_sampler)
				binding.add_id(textures[index])
			else:
				binding.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
				binding.add_id(_buffer)
			bindings.append(binding)
		_set = _rd.uniform_set_create(bindings, _shader, 0)
	var data := PackedFloat32Array()
	for request: Vector3 in batch.values():
		data.append_array(PackedFloat32Array([request.x, request.y, request.z, 0, 0, 0, 0, 0]))
	var count := batch.size() * 32
	_rd.buffer_update(_buffer, 0, count, data.to_byte_array())
	var list := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, _pipeline)
	_rd.compute_list_bind_uniform_set(list, _set, 0)
	_rd.compute_list_set_push_constant(list, constants, constants.size())
	_rd.compute_list_dispatch(list, 1, 1, 1)
	_rd.compute_list_end()
	_rd.buffer_get_data_async(_buffer, _receive.bind(batch, tick), 0, count)


func _receive(bytes: PackedByteArray, batch: Dictionary, tick: int) -> void:
	_accept.call_deferred(bytes.to_float32_array(), batch, tick)


func _accept(data: PackedFloat32Array, batch: Dictionary, tick: int) -> void:
	if _closed or data.size() != batch.size() * 8:
		return
	var k := 0
	for id in batch:
		if _results.has(id) and _results[id].tick > tick:
			k += 8
			continue
		var pos: Vector3 = batch[id]
		var slope := Vector2(data[k+1], data[k+2])
		_results[id] = {"tick": tick, "at": Vector2(pos.x, pos.y), "height": data[k],
			"slope": slope.limit_length(0.65), "depth": data[k+3],
			"velocity": Vector2(data[k+4], data[k+5])}
		k += 8
	for id in _results.keys():
		if tick - _results[id].tick > 18:
			_results.erase(id)


func close() -> void:
	_closed = true
	RenderingServer.call_on_render_thread(_free)


func _free() -> void:
	if not _rd:
		return
	if _rd.uniform_set_is_valid(_set):
		_rd.free_rid(_set)
	for rid in [_sampler, _buffer, _pipeline, _shader]:
		_rd.free_rid(rid)
