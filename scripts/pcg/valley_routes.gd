extends RefCounted

## Trade paths follow a dry two-metre survey grid. A river can only be
## crossed at a tested bank pair, represented by one long edge in the graph.
const Field := preload("res://scripts/pcg/valley_field.gd")
const Surface := preload("res://scripts/gen/kingdom_surface.gd")
const STEP := 2
const SIDE := Field.WIDTH / STEP + 1
const LENGTH := 1.5 * STEP
const STRIDE := int(STEP / Field.PITCH)
const PREVIOUS := [Vector2i.LEFT, Vector2i.UP, Vector2i(-1, -1), Vector2i(1, -1)]
const LOT_MARGIN := 1.5
const LANE_RADIUS := 1.38
const FORK_LOOKAHEAD := 6.0

var roads: Array[PackedVector2Array] = []
var bridges: Array[Dictionary] = []
var access := {}
var landing := Vector2.INF
var spring := Vector2.INF
var jetty := Vector2.INF
var posts: Array[Dictionary] = []
var fork_guide := {}
var reservations: Array[Rect2] = []
var meadow_masks: Dictionary[Rect2, Dictionary] = {}
var _grid := AStar2D.new()
var _land: Field
var _used := {}


func build(land: Field, sites: Array[Dictionary], settlements: Array, height: Callable, exclusions: Array) -> void:
	_land = land
	_survey(sites, settlements)
	for z in [166, 222, 294, 332]:
		_span(Vector2(land.channel_x(z), z), Vector2.RIGHT)
	for x in [-330, -293]:
		_span(Vector2(x, land.west[roundi((x - Field.ORIGIN.x) / Field.PITCH)]), Vector2.DOWN)
	for x in [-138, -211]:
		_span(Vector2(x, land.east[roundi((x - Field.ORIGIN.x) / Field.PITCH)]), Vector2.DOWN)
	if _grid.get_point_count() == 0:
		return
	_keep_mainland()
	var gate := Vector2.INF
	for site: Dictionary in settlements:
		if site.get("full_size", false):
			gate = Vector2(site.center.x, site.center.z + Surface.BRIDGE_START + Surface.BRIDGE_RUN + 1.1)
			break
	var start := gate if gate.is_finite() else Vector2(-85, 55)
	var first := _grid.get_closest_point(start)
	landing = _grid.get_point_position(first)
	if gate.is_finite() and gate.distance_to(landing) > LENGTH:
		_bridge(gate, landing, height.call(gate.x, gate.y), land.height(landing), true)
	var connected: Array[int] = [first]
	var pending := {}
	for site in sites:
		var point: int = _grid.get_closest_point(site.at)
		var limit := 24.0 if site.kind == "ruins" else 2.0
		if _grid.get_point_position(point).distance_to(site.at) <= limit:
			pending[point] = site.id
	# Grow outwards from the quay. Shared stretches retain one surface.
	while not pending.is_empty():
		var a := -1
		var b := -1
		var best := INF
		for i in connected:
			for j: int in pending:
				var distance := _grid.get_point_position(i).distance_squared_to(_grid.get_point_position(j))
				if distance < best:
					best = distance
					a = i
					b = j
		if _link(a, b):
			access[pending[b]] = _grid.get_point_position(b)
			connected.append(b)
		pending.erase(b)
	# Favour alternate spans and banks for the return trip.
	if connected.size() >= 4:
		for edge: Vector2i in _used:
			_grid.set_point_weight_scale(edge.x, 6.0)
			_grid.set_point_weight_scale(edge.y, 6.0)
		_link(connected[1], connected.back())
		var source := _grid.get_closest_point(land.lakes[0] + Vector2.DOWN * 29)
		if not connected.has(source) and _link(connected[1], source):
			spring = _grid.get_point_position(source)
		for site in sites:
			if site.kind == "cave" and access.has(site.id):
				_fork(access[site.id], connected)
	_finish_roads(sites, settlements)
	_approaches(sites, settlements)
	# A flooded site has no dry workyard. Level the last metre of its
	# access road at the existing height, leaving adjacent survey points
	# (including bridge endpoints) and the waterline where they were.
	for site in sites:
		if site.kind == "ruins" and access.has(site.id):
			var at: Vector2 = access[site.id]
			var half := Field.PITCH
			land.grade_site(at, Vector2.ONE * half, land.height(at), STEP - half, 0.2)
	_grid.clear()
	_furnish(sites, settlements, exclusions, gate)


## The closest dry sample can be a disconnected shoal, especially near the
## northern landing. Restrict all access queries to the same connected land.
func _keep_mainland() -> void:
	var seen := {}
	var biggest := PackedInt64Array()
	var all := _grid.get_point_ids()
	for start in all:
		if seen.has(start):
			continue
		var queue := PackedInt64Array([start])
		seen[start] = true
		var head := 0
		while head < queue.size():
			for neighbour in _grid.get_point_connections(queue[head]):
				if not seen.has(neighbour):
					queue.append(neighbour)
					seen[neighbour] = true
			head += 1
		if queue.size() > biggest.size():
			biggest = queue
	for id in biggest:
		seen.erase(id)
	for id: int in seen:
		_grid.remove_point(id)


func _survey(sites: Array[Dictionary], settlements: Array) -> void:
	_grid.reserve_space(SIDE * SIDE)
	# Both ends and the midpoint of every edge lie on terrain vertices.
	assert(STRIDE * Field.PITCH == STEP and STRIDE % 2 == 0)
	var heights := _land.heights
	for row in range(1, SIDE - 1):
		# Cull whole rows conservatively. _occupied still checks the exact
		# footprint, including the open lanes through a workyard.
		var start := Field.ORIGIN + Vector2.DOWN * row * STEP
		var strip := Rect2(start, Vector2(Field.WIDTH, 0)).grow(LOT_MARGIN)
		var lots: Array[Dictionary] = []
		var towns: Array[Dictionary] = []
		for site in sites:
			if strip.intersects(site.bounds, true) or (site.has("pier") and strip.intersects(site.pier, true)):
				lots.append(site)
		for town: Dictionary in settlements:
			if strip.intersects(town.bounds, true):
				towns.append(town)
		for col in range(1, SIDE - 1):
			var index := (row * Field.SIDE + col) * STRIDE
			var y := heights[index] - _land.water_level
			if y < 0.44 or y > 17.0:
				continue
			var at := start + Vector2.RIGHT * col * STEP
			var grade := _land.gradient_at_index(index).length()
			if grade > 0.4 or _occupied(at, lots, towns):
				continue
			var id := row * SIDE + col
			var cost := 1.0 + grade * 4.0 + maxf(0, 1.0 - y) + _land.vegetation[index] * 0.3
			_grid.add_point(id, at, cost)
			for offset: Vector2i in PREVIOUS:
				var adjacent := id + offset.y * SIDE + offset.x
				if not _grid.has_point(adjacent):
					continue
				var delta := (offset.y * Field.SIDE + offset.x) * STRIDE
				var rise := absf(heights[index + delta] - y - _land.water_level)
				if rise > 0.35 * (Vector2(offset) * STEP).length():
					continue
				if heights[index + delta / 2] > _land.water_level + 0.3:
					_grid.connect_points(id, adjacent)


static func _occupied(at: Vector2, sites: Array[Dictionary], settlements: Array) -> bool:
	for site: Dictionary in settlements:
		if site.bounds.grow(1.0).has_point(at):
			return true
	for site in sites:
		if site.has("pier") and site.pier.has_point(at) and at.y > site.bounds.end.y:
			return true
		if site.has("solid"):
			if site.solid.grow(1.25).has_point(at):
				return true
			continue
		if site.kind == "ruins" or not site.bounds.grow(LOT_MARGIN).has_point(at):
			continue
		var delta: Vector2 = at - site.at
		if absf(delta.x) > 1.1 and absf(delta.y) > 1.1:
			return true
		if site.kind == "mine" and delta.x < -1.1:
			return true
	return false


func _span(mid: Vector2, axis: Vector2) -> void:
	var center := ((mid - Field.ORIGIN) / STEP).round()
	var ends: Array[int] = []
	var exits: Array[int] = []
	for side: int in [-1, 1]:
		for step in range(1, 13):
			var cell := center + axis * step * side
			var id := int(cell.y) * SIDE + int(cell.x)
			var exit := id + (int(axis.x) + int(axis.y) * SIDE) * side
			if _grid.has_point(id) and _grid.has_point(exit) and _grid.are_points_connected(id, exit) \
					and _land.height(_grid.get_point_position(id)) > _land.water_level + 0.75:
				ends.append(id)
				exits.append(exit)
				break
	if ends.size() == 2:
		# Require a straight landing so no route turns through a parapet.
		for i in 2:
			for adjacent in _grid.get_point_connections(ends[i]):
				if adjacent != exits[i]:
					_grid.disconnect_points(ends[i], adjacent)
		_grid.connect_points(ends[0], ends[1])


## Prefer a different heading from the first path, at the same graded lip.
## Reuse the weighted graph so the return trip can take a different bank.
func _fork(start: Vector2, connected: Array[int]) -> void:
	var first := Vector2.ZERO
	for line in roads:
		if line[-1] == start:
			first = start.direction_to(line[0])
			break
	var best := INF
	var target := -1
	for id in connected:
		var at := _grid.get_point_position(id)
		if at == start or first.dot(start.direction_to(at)) > 0.98:
			continue
		var cost := start.distance_to(at) * (1.5 + first.dot(start.direction_to(at)))
		if cost < best:
			best = cost
			target = id
	if target >= 0:
		_link(_grid.get_closest_point(start), target)


func _link(a: int, b: int) -> bool:
	var ids := _grid.get_id_path(a, b)
	if ids.is_empty():
		return false
	var line := PackedVector2Array()
	for id in ids:
		line.append(_grid.get_point_position(id))
	roads.append(line)
	for i in range(1, line.size()):
		var key := Vector2i(mini(ids[i-1], ids[i]), maxi(ids[i-1], ids[i]))
		if _used.has(key):
			continue
		_used[key] = true
		var p := line[i-1]
		var q := line[i]
		if p.distance_to(q) > LENGTH:
			_bridge(p, q, _land.height(p), _land.height(q), false)
	return true


## Relax the shared graph, not separate paths. A common section has exactly
## one centreline even when two journeys traverse it in opposite directions.
## Pin junctions, site entries and the last straight before every parapet.
func _finish_roads(sites: Array[Dictionary], settlements: Array) -> void:
	var neighbours := {}
	var pinned := {}
	var points := {}
	for line in roads:
		pinned[line[0]] = true
		pinned[line[-1]] = true
		for i in line.size():
			var p := line[i]
			if not points.has(p):
				points[p] = p
				neighbours[p] = {}
			if i == 0:
				continue
			var prev := line[i - 1]
			if prev.distance_to(p) > LENGTH:
				for k in range(maxi(i - 2, 0), mini(i + 2, line.size())):
					pinned[line[k]] = true
			else:
				neighbours[p][prev] = true
				neighbours[prev][p] = true
	var bends := {}
	for at: Vector2 in points:
		if not pinned.has(at) and neighbours[at].size() == 2:
			bends[at] = neighbours[at].keys()
	for iteration in 12:
		var next := points.duplicate()
		for at: Vector2 in bends:
			var a: Vector2 = points[bends[at][0]]
			var b: Vector2 = points[bends[at][1]]
			var mid: Vector2 = points[at]
			var candidate := mid.lerp(a.lerp(b, 0.5), 0.62)
			if candidate.distance_squared_to(mid) < 0.00001 or candidate.distance_to(at) > 3.0:
				continue
			if _land.height(candidate) < _land.water_level + 0.44 or _land.grade(candidate) > 0.4:
				continue
			if _occupied(candidate, sites, settlements):
				continue
			if _lane_clear(a, candidate) and _lane_clear(candidate, b):
				next[at] = candidate
		points = next
	for index in roads.size():
		var raw := roads[index]
		var line := PackedVector2Array([raw[0]])
		for i in range(1, raw.size()):
			var a: Vector2 = points[raw[i - 1]]
			var b: Vector2 = points[raw[i]]
			if raw[i - 1].distance_to(raw[i]) <= LENGTH:
				_land.mark_road(a, b, LANE_RADIUS)
				if a.distance_to(b) > LENGTH:
					line.append(a.lerp(b, 0.5))
			line.append(b)
		roads[index] = line


## Grade the mainland ends after the network has been solved. Follow the
## actual turn off the causeway, keeping the island and all lots untouched.
func _approaches(sites: Array[Dictionary], settlements: Array) -> void:
	var occupied: Array[Rect2] = []
	for lot: Dictionary in sites + settlements:
		occupied.append(lot.bounds.grow(7))
	for link in bridges:
		var a := Vector2(link.start.x, link.start.z)
		var b := Vector2(link.end.x, link.end.z)
		var axis := a.direction_to(b)
		if link.causeway:
			if roads.is_empty() or roads[0].size() < 2:
				continue
			axis = b.direction_to(roads[0][mini(2, roads[0].size() - 1)])
		elif not occupied.any(func(rect: Rect2): return rect.has_point(a)):
			link.start.y = _land.grade_approach(a, -axis)
		if not occupied.any(func(rect: Rect2): return rect.has_point(b)):
			link.end.y = _land.grade_approach(b, axis)


func _lane_clear(a: Vector2, b: Vector2) -> bool:
	if absf(_land.height(a) - _land.height(b)) > a.distance_to(b) * 0.35:
		return false
	for t in [0.25, 0.5, 0.75]:
		if _land.height(a.lerp(b, t)) < _land.water_level + 0.3:
			return false
	return true


func _bridge(a: Vector2, b: Vector2, y0: float, y1: float, causeway: bool) -> void:
	bridges.append({"start": Vector3(a.x, y0, a.y), "end": Vector3(b.x, y1, b.y), "causeway": causeway})
	_land.mark_road(a, b, 1.85)


## Follow the actual paths, including any shared approaches. A second
## sign at the far end of long trips reminds a returning player of the fork.
func _furnish(sites: Array[Dictionary], towns: Array, exclusions: Array, gate: Vector2) -> void:
	var ends := {}
	var lots: Array[Rect2] = []
	for town: Dictionary in towns:
		lots.append(town.bounds)
	for site in sites:
		if access.has(site.id) and not site.has("solid"):
			ends[access[site.id]] = site.kind
		lots.append(site.bounds)
		if site.has("pier"):
			lots.append(site.pier)
			reservations.append(site.pier)
			# Only the head of the pier needs the full barge clearance.
			var length := Field.pier_length(site.extra)
			meadow_masks[site.pier] = {
				"meadow": site.pier.grow_individual(0, 2.2 - length, 0, 0),
				"deck": PackedVector2Array([site.at, site.at + Vector2.DOWN * length]),
				"half_width": 2.2,
			}
	for zone: Dictionary in exclusions:
		if zone.kind == "all":
			var half := Vector2(zone.rx, zone.rz)
			lots.append(Rect2(Vector2(zone.x, zone.z) - half, half * 2))
	if gate.is_finite():
		ends[landing] = "kingdom"
	if spring.is_finite():
		ends[spring] = "spring"
		_spring_pier(lots)
	for line in roads:
		if not ends.has(line[0]) or not ends.has(line[-1]):
			continue
		var distance := PackedFloat32Array([0.0])
		for i in range(1, line.size()):
			distance.append(distance[-1] + line[i - 1].distance_to(line[i]))
		var total := distance[-1]
		var front: float = landing.distance_to(gate) if line[0] == landing and gate.is_finite() else 0.0
		var tail := spring.distance_to(jetty) if line[-1] == spring and jetty.is_finite() else 0.0
		for target in [total * 0.5] if total < 72 else [24.0, total - 24.0]:
			var best := {}
			var score := INF
			for i in range(1, line.size() - 1):
				var p := line[i]
				var cost := absf(distance[i] - target)
				if cost >= score or distance[i] < 7 or total - distance[i] < 7:
					continue
				if p.distance_to(line[i - 1]) > LENGTH or p.distance_to(line[i + 1]) > LENGTH:
					continue
				var dir := line[i - 1].direction_to(line[i + 1])
				for side: int in [1, -1]:
					var at := p + dir.orthogonal() * side * 2.48
					if not _post_clear(at, lots):
						continue
					best = {"at": at, "dir": dir, "from": ends[line[0]], "to": ends[line[-1]],
							"back_m": roundi(front + distance[i]), "ahead_m": roundi(tail + total - distance[i]), "road": p}
					score = cost
					break
			if not best.is_empty():
				posts.append(best)
				var base := Rect2(best.at, Vector2.ZERO)
				var pad := base.grow(1.42)
				reservations.append(pad)
				meadow_masks[pad] = {"meadow": base.grow(0.52)}
	# Only the cave guide names the sacred lots. The ordinary two-ended
	# distance posts have already been placed outside their approaches.
	var cave := {}
	for site in sites:
		if site.kind == "cave":
			cave = site
		elif site.has("solid") and access.has(site.id):
			ends[access[site.id]] = site.kind
	if not cave.is_empty() and access.has(cave.id):
		lots.erase(cave.bounds)
		lots.append(cave.solid)
		_place_guide(access[cave.id], cave.frame.basis, ends, lots)


func _guide_rows(fork: Vector2, right: Vector2, ends: Dictionary) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var named := {}
	for line in roads:
		if line[0] != fork and line[-1] != fork:
			continue
		var reverse := line[-1] == fork
		var end := line[0] if reverse else line[-1]
		if not ends.has(end) or named.has(ends[end]):
			continue
		# The first link is the primary route. Follow it out of the paved
		# junction before taking a bearing, even for an inbound road.
		var point := fork
		for i in range(1, line.size()):
			point = line[-1 - i] if reverse else line[i]
			if fork.distance_to(point) >= FORK_LOOKAHEAD:
				break
		var direction := fork.direction_to(point)
		var arrow := Vector2(direction.dot(right), direction.dot(right.orthogonal()))
		named[ends[end]] = true
		# Overlapping lanes at the lookahead distance share one arrow.
		var row := rows.find_custom(func(item):
			return arrow.distance_to(item.arrow) * FORK_LOOKAHEAD < LANE_RADIUS * 2)
		if row < 0:
			rows.append({"arrow": arrow, "names": [ends[end]]})
		else:
			rows[row].names.append(ends[end])
	rows.sort_custom(func(a, b): return a.arrow.y > b.arrow.y)
	return rows


func _place_guide(fork: Vector2, facing: Basis, ends: Dictionary, lots: Array[Rect2]) -> void:
	var right := Vector2(facing.x.x, facing.x.z)
	var forward := right.orthogonal()
	var rows := _guide_rows(fork, right, ends)
	if rows.is_empty():
		return
	# Face the cave, leaving the central skyline and the walking surface clear.
	for side: int in [1, -1]:
		for depth: float in [3.2, 4.2, 2.2, 5.2]:
			for offset: float in [3.3, 3.9, 4.5, 5.1]:
				var at := fork + forward * depth + right * offset * side
				if not _post_clear(at, lots) or not _post_clear(at - right * 1.2, lots) \
						or not _post_clear(at + right * 1.2, lots):
					continue
				fork_guide = {"at": at, "basis": facing, "rows": rows}
				reservations.append(Rect2(at - Vector2.ONE * 1.5, Vector2.ONE * 3))
				return


func _post_clear(at: Vector2, lots: Array[Rect2]) -> bool:
	if _land.height(at) < _land.water_level + 0.57 or _land.grade(at) > 0.24:
		return false
	if _land.track[Field.nearest(at)] > 0.01:
		return false
	for lot in lots:
		if lot.grow(2.2).has_point(at):
			return false
	for post in posts:
		if at.distance_to(post.at) < 15.0:
			return false
	for bridge in bridges:
		for end: Vector3 in [bridge.start, bridge.end]:
			if at.distance_to(Vector2(end.x, end.z)) < 4.5:
				return false
	return true


func _spring_pier(lots: Array[Rect2]) -> void:
	var dir := spring.direction_to(_land.lakes[0])
	var y := _land.height(spring)
	for i in range(6, 23):
		var end := spring + dir * i
		if _land.height(end) - _land.water_level > -1.25:
			continue
		var rise := _land.water_level + 0.91 - y
		if absf(rise) / (i - 2.0) > 0.28:
			continue
		var rect := Rect2(spring, Vector2.ZERO).expand(end).grow(3.51)
		if lots.any(func(lot: Rect2): return lot.intersects(rect)):
			return
		jetty = end
		_land.mark_road(spring, end, 1.25)
		reservations.append(rect)
		meadow_masks[rect] = {
			"meadow": Rect2(jetty, Vector2.ZERO).grow(3.51),
			"deck": PackedVector2Array([spring, jetty]),
			"half_width": 1.88,
		}
		lots.append(rect)
		return


func reserved(at: Vector2) -> bool:
	for bound in reservations:
		if bound.has_point(at):
			return true
	return false
