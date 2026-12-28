extends RefCounted
## Two passive listeners on the actual Crest surface. No independent wave clock.

const Sounds := preload("res://data/GameAudio.tres")
const Field := preload("res://scripts/pcg/valley_field.gd")
const Preview := preload("res://scripts/environment/crest_preview.gd")
const REACH := 9.0

var pile := Source.new()
var sand := Source.new()
var _preview: Preview
var _sea: Node
var _last := Vector2.INF
var _search := 0.0
var _origin := Vector2.INF


class Source:
	var voice: AudioStreamPlayer3D
	var point := Vector2.INF
	var time := -INF
	var previous := 0.0
	var low := INF
	var high := -INF
	var rising := false
	var falling := false

	func move(at: Vector2) -> void:
		if point != at:
			point = at
			time = -INF

	func event(now: float, depth: float, impact: bool) -> float:
		if now <= time:
			return 0.0
		var dt := now - time
		time = now
		var speed := (depth - previous) / dt
		previous = depth
		if dt > 0.35:
			low = depth
			high = depth
			rising = false
			falling = false
			return 0.0
		low = minf(low, depth)
		high = maxf(high, depth)
		# Require displacement as well as speed so jitter cannot rearm a hit.
		if not rising and depth - low > 0.012 and speed > 0.04:
			rising = true
			falling = false
			high = depth
			if impact and depth > 0.01:
				return 0.45 + 0.55 * smoothstep(0.04, 0.55, speed)
		elif not falling and high - depth > 0.012 and speed < -0.04:
			falling = true
			rising = false
			low = depth
			if not impact and high > 0.025:
				return 0.5 + 0.5 * smoothstep(0.04, 0.32, -speed)
		return 0.0


func setup(parent: Node) -> void:
	pile.voice = Sounds.voice(parent, "PileSlap", "pile_slap")
	sand.voice = Sounds.voice(parent, "SandWash", "sand_wash")
	for source in [pile, sand]:
		source.voice.top_level = true
		source.voice.max_distance = 16.0


func _beach(field: Field, at: Vector2, level: float, island: Node3D = null) -> Vector2:
	var height := func(p: Vector2) -> float:
		return island.height_at(p.x, p.y) if island else field.height(p)
	# Intersect short radial transects with the wet edge. Sample just below
	# still water so both the advancing front and drainage are measurable.
	var target := level - 0.055
	var dry: bool = height.call(at) > target
	var best := Vector2.INF
	var distance := REACH
	for i in 12:
		var direction := Vector2.from_angle(i * TAU / 12.0)
		for step in range(1, ceili(distance) + 1):
			var b := at + direction * step
			if (height.call(b) > target) == dry:
				continue
			var a := b - direction
			if absf(height.call(b) - height.call(a)) > 0.65:
				break
			for j in 5:
				var mid := (a + b) * 0.5
				if (height.call(mid) > target) == dry:
					a = mid
				else:
					b = mid
			var edge := (a + b) * 0.5
			# Reject the island's inner lake and the valley's inland lakes.
			var outer: bool = island.coast_radius_ratio(edge.x, edge.y) >= 1.0 if island \
					else absf(field.ocean_margin(edge)) < 2.0
			if at.distance_to(edge) < distance and outer:
				distance = at.distance_to(edge)
				best = edge
			break
	return best


func _locate(region: Node3D, at: Vector2, level: float, island: Node3D = null) -> void:
	var field: Field = region.world.field
	var nearest := Vector2.INF
	var best := REACH * REACH
	for p: Vector2 in region.water_piles:
		var d := at.distance_squared_to(p)
		if d < best and field.height(p) < level + 0.1:
			nearest = p
			best = d
	pile.move(nearest)
	var edge := Vector2.INF
	if Field.RECT.has_point(at) and absf(field.ocean_margin(at)) < REACH + 3.0:
		edge = _beach(field, at, level)
	if island:
		var beach := _beach(field, at, level, island)
		if beach.is_finite() and (not edge.is_finite() or at.distance_to(beach) < at.distance_to(edge)):
			edge = beach
	sand.move(edge)


func _listen(source: Source, level: float) -> void:
	var sample := _preview.sound_sample(source.voice, source.point)
	if sample.is_empty() or sample.time <= source.time:
		return
	if sample.ClipLod.x >= 0.5:
		source.time = -INF
		return
	var height: float = sample.AnimatedWavesLod.y
	var depth := maxf(0.0, sample.DepthLod.x + height)
	var strength := source.event(sample.time, depth, source == pile)
	if strength == 0.0 or source.voice.playing:
		return
	source.voice.global_position = Vector3(source.point.x, level + height, source.point.y)
	source.voice.volume_linear = db_to_linear(source.voice.get_meta(&"mix_db")) * strength
	source.voice.play()


func _release() -> void:
	if not _preview:
		return
	for source in [pile, sand]:
		_preview.sound_sample(source.voice, Vector2.INF)
		source.voice.stop()
		source.move(Vector2.INF)
	_preview = null
	_last = Vector2.INF


func advance(terrain: Node3D, at: Vector3, level: float, delta: float, coast_distance: float) -> void:
	var point := Vector2(at.x, at.z)
	var near_island := coast_distance < REACH + 3.0
	if (not near_island and not Field.RECT.has_point(point)) or absf(at.y - level) > REACH or not terrain.valley_region:
		_release()
		return
	if not is_instance_valid(_sea):
		_sea = terrain.get_node_or_null("Water/Sea")
		if not _sea:
			return
	var preview: Preview = _sea.crest_preview
	# Teleports can move the listener before the camera publishes its new bed.
	var offset := (point - preview.beach_center).abs()
	if not preview.ready or maxf(offset.x, offset.y) + REACH > 64.0:
		_release()
		return
	if _preview != preview or _origin != preview.beach_center or point.distance_squared_to(_last) > REACH * REACH:
		_release()
		_preview = preview
		_origin = preview.beach_center
		_search = 0.0
	_search -= delta
	if _search <= 0.0 and point.distance_squared_to(_last) > 2.25:
		_last = point
		_search = 0.2
		_locate(terrain.valley_region, point, level, terrain if near_island else null)
	_listen(pile, level)
	_listen(sand, level)
