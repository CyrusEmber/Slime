extends RefCounted
## Bind the existing island bed and incident waves to the 1.4.7 solver.
var solver := preload("res://scripts/environment/crest_shallow.gd").new()
# Direct level input, in metres above the renderer datum. Empty uses Beach.
var river_levels := PackedFloat32Array()
var incoming: RID
var _bed: RID
var _rd: RenderingDevice
var _reset := true
var _level := INF
var _enabled := false


func is_river() -> bool:
	return not river_levels.is_empty()


func _ocean_ground(pixels: PackedVector4Array) -> PackedByteArray:
	var heights := PackedVector2Array()
	heights.resize(pixels.size())
	for i in pixels.size():
		heights[i] = Vector2(pixels[i].x, 1.0 if is_river() else -1e5)
	return heights.to_byte_array()


func create_input(rd: RenderingDevice, pixels: PackedVector4Array, width: float) -> bool:
	_rd = rd
	var format := RDTextureFormat.new()
	format.width = roundi(sqrt(pixels.size())) if not pixels.is_empty() else 1
	format.height = format.width
	format.format = RenderingDevice.DATA_FORMAT_R32G32_SFLOAT
	format.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT
	if pixels.is_empty():
		_bed = rd.texture_create(format, RDTextureView.new())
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


func step(delta: float, display := true) -> void:
	if not _enabled and not _reset:
		return
	if _enabled:
		solver.step(incoming, delta, _level, _reset, display)
	_reset = false


func close() -> void:
	solver.close()
	for rid in [incoming, _bed]:
		if rid.is_valid():
			_rd.free_rid(rid)
