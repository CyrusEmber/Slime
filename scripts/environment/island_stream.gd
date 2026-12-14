extends "res://scripts/environment/island_shallows.gd"
## PCG inputs for one River Level domain. Coordinates follow the island,
## independently of the camera and ocean cascades.
const WIDTH := 16.0
const AXIS := Vector2(0.8, 0.6)
var center: Vector2
var _head: Vector2
var _length: float
var _source_level: float


func configure(origin: Vector2, reach: float, head_height: float) -> void:
	_head = origin + AXIS * (reach * 0.24)
	_length = reach * 0.76
	center = (_head + AXIS * (_length * 0.5)).snapped(Vector2.ONE * 0.125)
	_source_level = head_height - 0.08
	var side := solver.river_resolution(WIDTH)
	river_levels.resize(side * side)
	for row in side:
		for col in side:
			var point := center + ((Vector2(col, row) + Vector2.ONE * 0.5) / side - Vector2.ONE * 0.5) * WIDTH
			if point.distance_squared_to(_head) < 0.38 * 0.38:
				river_levels[row * side + col] = _source_level


func contains(point: Vector2) -> bool:
	var offset := (point - center).abs()
	return maxf(offset.x, offset.y) <= WIDTH * 0.5 - 2.0


func carve(point: Vector2, ground: float) -> float:
	var offset := point - _head
	var along := offset.dot(AXIS)
	if along < -1.1 or along > _length + 1.1:
		return ground
	var t := clampf(along / _length, 0.0, 1.0)
	var across := offset.dot(AXIS.orthogonal()) - 0.32 * sin(t * TAU)
	var distance := Vector2(along - t * _length, across).length()
	var width := 0.42 + 0.13 * cos(t * TAU)
	var floor_y := lerpf(_source_level - 0.24, -0.10, t)
	return lerpf(minf(floor_y, ground), ground, smoothstep(width, width + 0.48, distance))


func _probe(pixels: PackedVector4Array, extent: float) -> PackedVector4Array:
	var source := int(sqrt(pixels.size()))
	var pitch := extent / source
	var size := roundi(WIDTH / pitch)
	var start := Vector2i(((center - Vector2.ONE * (WIDTH * 0.5)) / pitch + Vector2.ONE * (source * 0.5)).round())
	var probe := PackedVector4Array()
	for row in size:
		var index := (start.y + row) * source + start.x
		probe.append_array(pixels.slice(index, index + size))
	return probe


func attach(device: RenderingDevice, pixels: PackedVector4Array, extent: float) -> bool:
	return create_input(device, _probe(pixels, extent), WIDTH)


func refresh(pixels: PackedVector4Array, extent: float) -> void:
	replace_bed(_probe(pixels, extent))
