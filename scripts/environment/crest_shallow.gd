extends RefCounted
## Beach and River presets from Crest Shallow Water 1.4.7. The caller owns the device,
## bed and incident arrays. One complete step always returns to state[0].
const KERNEL := preload("res://assets/shaders/environment/crest_shallow.glsl")
const TILES := preload("res://assets/shaders/environment/crest_shallow_tiles.glsl")
const DT := 0.01
const MASK_BLURS := 10
const ADVECT := 2
const VELOCITY := 5
const TILE_WORDS := 5
const DISPLAY_COMMAND_OFFSET := 16
const STEP_NAMES := ["Advection", "Height", "Peak", "Velocity"]
const RIVER_MAX := 768
const RIVER_TEXEL := 0.0625
const RIVER_DT := 0.01666667
var _dt := DT
var _river := false
var state: Array[RID] = []
var track_balance := false
var profile_steps := false
var balance: RID
var _height_scratch: RID
var _activity: RID
var _commands: RID
var _tile_shader: RID
var _tile_pipeline: RID
var _tile_set: RID
var compact := true
var _planned := false
var _display_pending := false
var flow: RID
var _flow_views: Array[RID] = []
var _time_to_simulate := 0.0
var _rd: RenderingDevice
var _pipeline: RID
var _shader: RID
var _sampler: RID
var _groups: int
var _params: PackedByteArray
var _sets := {}
var _bed: RID


func _binding(slot: int, kind: RenderingDevice.UniformType, resources: Array) -> RDUniform:
	var u := RDUniform.new()
	u.binding = slot
	u.uniform_type = kind
	for rid in resources:
		u.add_id(rid)
	return u


static func river_resolution(width: float) -> int:
	return mini(RIVER_MAX, ceili(width / RIVER_TEXEL))


func start(rd: RenderingDevice, bed: RID, width: float, level: float, drain := -0.01, river := false) -> bool:
	_rd = rd
	var size := rd.texture_get_format(bed)
	if size.width != size.height or width <= 0.0:
		return false
	_river = river
	_dt = RIVER_DT if river else DT
	var side := river_resolution(width) if river else size.width
	_groups = ceili(side / 8.0)
	compact = compact and not river and side % 8 == 0 and _groups * _groups <= 65535
	_params = PackedFloat32Array([0, width / side, DT, 9.81, level, 2.0, 0.02, 0.5,
			0.25, drain, 0, 0.1, 0, 3.0, 0, 0]).to_byte_array()
	if river:
		# River_Scene.prefab 957-994. The last scalar selects Level injection.
		_params = PackedFloat32Array([0, width / side, _dt, 9.81, level, 1.0, 0.1, 0.475,
				0.25, 0, 0, 1.0, 0, 4.0, 0, 1]).to_byte_array()
	var code := KERNEL.get_spirv()
	if not code.compile_error_compute.is_empty():
		push_error(code.compile_error_compute)
		return false
	_shader = rd.shader_create_from_spirv(code)
	if not _shader.is_valid():
		return false
	var diagnostics := RDPipelineSpecializationConstant.new()
	diagnostics.constant_id = 0
	diagnostics.value = track_balance
	var sparse := RDPipelineSpecializationConstant.new()
	sparse.constant_id = 2
	sparse.value = compact
	_pipeline = rd.compute_pipeline_create(_shader, [diagnostics, sparse])
	var linear := RDSamplerState.new()
	linear.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	linear.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	linear.mip_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	_sampler = rd.sampler_create(linear)
	var format := RDTextureFormat.new()
	format.width = side
	format.height = side
	format.format = RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT
	format.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT \
			| RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
	for i in 2:
		state.append(rd.texture_create(format, RDTextureView.new()))
	balance = rd.storage_buffer_create(side * side * 16 if track_balance else 16)
	_height_scratch = rd.storage_buffer_create(side * side * 8)
	var bytes := _groups * _groups * 4 * (TILE_WORDS if compact else 2)
	_activity = rd.storage_buffer_create(bytes)
	if not _activity.is_valid():
		return false
	rd.buffer_clear(_activity, 0, bytes)
	if compact:
		_commands = rd.storage_buffer_create(32, PackedByteArray(), RenderingDevice.STORAGE_BUFFER_USAGE_DISPATCH_INDIRECT)
		var planner := TILES.get_spirv()
		if not planner.compile_error_compute.is_empty():
			push_error(planner.compile_error_compute)
			return false
		_tile_shader = rd.shader_create_from_spirv(planner)
		if not _commands.is_valid() or not _tile_shader.is_valid():
			return false
		_tile_pipeline = rd.compute_pipeline_create(_tile_shader)
		_tile_set = rd.uniform_set_create([
			_binding(0, RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, [_activity]),
			_binding(1, RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, [_commands])], _tile_shader, 0)
		if not _tile_pipeline.is_valid() or not _tile_set.is_valid():
			return false
	_bed = bed
	return _pipeline.is_valid() and _sampler.is_valid() and balance.is_valid() and _height_scratch.is_valid() \
			and state[0].is_valid() and state[1].is_valid()


func create_render_targets() -> bool:
	var format := _rd.texture_get_format(state[0])
	state.append(_rd.texture_create(format, RDTextureView.new()))
	format.mipmaps = 2
	flow = _rd.texture_create(format, RDTextureView.new())
	if not flow.is_valid() or not state[2].is_valid():
		return false
	for mip in 2:
		var slice := _rd.texture_create_shared_from_slice(RDTextureView.new(), flow, 0, mip, 1)
		if not slice.is_valid():
			return false
		_flow_views.append(slice)
	return true


func set_mainland(active: bool) -> void:
	if not _river:
		_params.encode_float(60, -1.0 if active else 0.0)


func step(incident: RID, delta: float, level: float, initialize: bool, display := true) -> void:
	_params.encode_float(16, level)
	if initialize:
		_time_to_simulate = 0.0
	_time_to_simulate += delta
	var steps := maxi(0, ceili(_time_to_simulate / _dt))
	_time_to_simulate -= steps * _dt
	advance(incident, steps, initialize, display)


func sample_binding(slot: int, texture: RID) -> RDUniform:
	return _binding(slot, RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, [_sampler, texture])


func bind_incident(incident: RID) -> bool:
	if _sets.has(incident):
		return true
	var pair: Array[RID] = []
	var routes := [[state[0], state[1]], [state[1], state[0]]]
	if flow.is_valid():
		routes.append_array([[state[1], state[2]],
				[state[0], _flow_views[0]], [_flow_views[0], _flow_views[1]]])
	for route in routes:
		var bindings: Array[RDUniform] = [
			_binding(0, RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, [_sampler, route[0]]),
			_binding(1, RenderingDevice.UNIFORM_TYPE_IMAGE, [route[1]]),
			_binding(2, RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, [_sampler, _bed]),
			_binding(3, RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, [_sampler, incident]),
			_binding(4, RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, [balance]),
			_binding(5, RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, [_height_scratch]),
			_binding(6, RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, [_activity]),
		]
		var rid := _rd.uniform_set_create(bindings, _shader, 0)
		if not rid.is_valid():
			for previous in pair:
				_rd.free_rid(previous)
			return false
		pair.append(rid)
	_sets[incident] = pair
	return true


func _dispatch(list: int, pair: Array, source: int, stage: int) -> void:
	_params.encode_s32(0, stage)
	_rd.compute_list_bind_uniform_set(list, pair[source], 0)
	_rd.compute_list_set_push_constant(list, _params, _params.size())
	var groups := ceili(_groups / 2.0) if stage == 11 else _groups
	if compact and stage >= ADVECT and stage != 11:
		_rd.compute_list_dispatch_indirect(list, _commands, 0 if stage <= VELOCITY else DISPLAY_COMMAND_OFFSET)
	else:
		_rd.compute_list_dispatch(list, groups, groups, 1)
	_rd.compute_list_add_barrier(list)


func prepare_flow(incident: RID) -> void:
	var list := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, _pipeline)
	if compact and (not _planned or _display_pending):
		list = _plan(true, true)
	_dispatch(list, _sets[incident], 3, 10)
	_dispatch(list, _sets[incident], 4, 11)
	_rd.compute_list_end()


func _mark_step(name: String) -> int:
	_rd.compute_list_end()
	_rd.capture_timestamp("Beach/" + name)
	var list := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, _pipeline)
	return list


func _plan(publish: bool, initialize: bool) -> int:
	_rd.compute_list_end()
	var list := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, _tile_pipeline)
	_rd.compute_list_bind_uniform_set(list, _tile_set, 0)
	var params := PackedInt32Array([_groups, 1, int(publish), int(initialize)]).to_byte_array()
	_rd.compute_list_set_push_constant(list, params, 16)
	_rd.compute_list_dispatch(list, 1, 1, 1)
	_rd.compute_list_add_barrier(list)
	params.encode_s32(4, 0)
	_rd.compute_list_set_push_constant(list, params, 16)
	var side := ceili(_groups / 8.0)
	_rd.compute_list_dispatch(list, side, side, 1)
	# End the write list before consuming the counters as indirect arguments.
	_rd.compute_list_end()
	list = _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, _pipeline)
	_planned = true
	return list


func advance(incident: RID, steps: int, initialize := false, display := true) -> void:
	var pair: Array = _sets[incident]
	var list := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, _pipeline)
	if initialize:
		_dispatch(list, pair, 1, 0)
		for i in (0 if _river else MASK_BLURS):
			_dispatch(list, pair, i % 2, 1)
	if compact and (initialize or not _planned or (_display_pending and display and steps == 0)):
		list = _plan(display and steps == 0, true)
	for step in steps:
		for stage in range(ADVECT, VELOCITY + 1):
			# Advection writes state[1]. Height and peak touch only the scalar
			# planes, so velocity still reads the advected faces from state[1].
			_dispatch(list, pair, 0 if stage == ADVECT else 1, stage)
			if compact and stage == VELOCITY:
				list = _plan(display and step == steps - 1, initialize)
			if profile_steps:
				list = _mark_step(STEP_NAMES[stage - ADVECT])
	if flow.is_valid() and display:
		_dispatch(list, pair, 0, 6) # BlurHeight
		if profile_steps:
			list = _mark_step("Display")
		_dispatch(list, pair, 2, 7) # MaskEdge
		if profile_steps:
			list = _mark_step("Mask")
		# Keep display metadata in state[1]. Only the last expansion publishes RGBA.
		var expansions := 8 if _river else 4
		for i in expansions - 1:
			_dispatch(list, pair, 2, 8 + i % 2)
		_dispatch(list, pair, 2, 12)
	_display_pending = not display
	_rd.compute_list_end()


func close() -> void:
	for pair in _sets.values():
		for rid in pair:
			if _rd.uniform_set_is_valid(rid):
				_rd.free_rid(rid)
	_sets.clear()
	if _tile_set.is_valid() and _rd.uniform_set_is_valid(_tile_set):
		_rd.free_rid(_tile_set)
	for rid in [_tile_pipeline, _tile_shader, _commands]:
		if rid.is_valid():
			_rd.free_rid(rid)
	for rid in _flow_views + state + [flow, balance, _height_scratch, _activity, _sampler, _pipeline, _shader]:
		if rid.is_valid():
			_rd.free_rid(rid)
	state.clear()
