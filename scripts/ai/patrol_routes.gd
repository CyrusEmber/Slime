extends RefCounted

## One table per site and movement policy. Patrols pay extra for landings,
## chases do not. The graph is conservative: a disconnected sector pair
## cannot be routed, but the local grid always decides actual reachability.
const SIDE := 16
const CAPACITY := 96
var version := 0
var hits := 0
var searches := 0
var disconnected := 0
var builds := 0
var enabled := true
var _grid: AStarGrid2D
var _paths: Dictionary[Vector4i, Array] = {}
var _fifo: Array[Vector4i] = []
var _sectors: AStar2D
var _width := 0
var _wide := {}


func _init(grid: AStarGrid2D) -> void:
	_grid = grid


func _zone(cell: Vector2i) -> int:
	var sector := (cell - _grid.region.position) / SIDE
	return sector.y * _width + sector.x


func _linked(a: Vector2i, axis: Vector2i) -> bool:
	var across := Vector2i(axis.y, axis.x)
	for i in SIDE:
		var p := a + across * i
		if not _grid.is_in_boundsv(p):
			break
		if not _grid.is_point_solid(p) and not _grid.is_point_solid(p - axis):
			return true
	return false


func _build() -> void:
	_sectors = AStar2D.new()
	_width = ceili(float(_grid.region.size.x) / SIDE)
	var height := ceili(float(_grid.region.size.y) / SIDE)
	for y in height:
		for x in _width:
			var start := _grid.region.position + Vector2i(x, y) * SIDE
			var id := _zone(start)
			_sectors.add_point(id, Vector2(x, y))
			if x and _linked(start, Vector2i.RIGHT):
				_sectors.connect_points(id, id - 1)
			if y and _linked(start, Vector2i.DOWN):
				_sectors.connect_points(id, id - _width)
	builds += 1


## A different clearance requires a different grid, not just a new key.
## Zero means the agent footprint already baked into this site's obstacles.
func _profile(extra: int) -> RefCounted:
	if _wide.has(extra):
		return _wide[extra]
	var grid := AStarGrid2D.new()
	grid.region = _grid.region
	grid.cell_size = _grid.cell_size
	grid.diagonal_mode = _grid.diagonal_mode
	grid.update()
	for y in range(grid.region.position.y, grid.region.end.y):
		for x in range(grid.region.position.x, grid.region.end.x):
			var cell := Vector2i(x, y)
			if _grid.is_point_solid(cell):
				grid.fill_solid_region(Rect2i(cell, Vector2i.ONE).grow(extra).intersection(grid.region))
			else:
				grid.set_point_weight_scale(cell, _grid.get_point_weight_scale(cell))
	_wide[extra] = get_script().new(grid)
	return _wide[extra]


func path(start: Vector2i, goal: Vector2i, extra := 0) -> Array:
	if not _grid.is_in_boundsv(start) or not _grid.is_in_boundsv(goal):
		return []
	if extra > 0:
		return _profile(extra).path(start, goal)
	if not enabled:
		return _grid.get_id_path(start, goal, true)
	var key := Vector4i(start.x, start.y, goal.x, goal.y)
	if _paths.has(key):
		hits += 1
		# Each actor consumes its own copy of the same ordered steps.
		return _paths[key].duplicate()
	var result := _plan(start, goal)
	if _fifo.size() >= CAPACITY:
		_paths.erase(_fifo.pop_front())
	_fifo.append(key)
	_paths[key] = result.duplicate()
	return result


func _plan(start: Vector2i, goal: Vector2i) -> Array:
	# Stricter diagonals need a passable cardinal boundary. Never reject
	# partial approaches to blocked goals or actors recovering from recoil.
	var partial := _grid.is_point_solid(goal)
	if not partial and not _grid.is_point_solid(start) and _grid.diagonal_mode in [
			AStarGrid2D.DIAGONAL_MODE_NEVER, AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES]:
		if not _sectors:
			_build()
		var a := _zone(start)
		var b := _zone(goal)
		if a != b and _sectors.get_id_path(a, b).is_empty():
			disconnected += 1
			return []
	searches += 1
	var steps := _grid.get_id_path(start, goal, true)
	if not partial and (steps.is_empty() or steps.back() != goal):
		return []
	return steps


## Route all dynamic door, obstacle and weight edits through these methods.
## An opening or cheaper lane may improve a path that formerly went around
## it. A new blockage only affects steps and diagonals at that crossing.
func set_blocked(cell: Vector2i, blocked: bool) -> void:
	if not _grid.is_in_boundsv(cell) or _grid.is_point_solid(cell) == blocked:
		return
	_grid.set_point_solid(cell, blocked)
	_sectors = null
	_changed(cell, blocked)


func set_weight(cell: Vector2i, cost: float) -> void:
	if not _grid.is_in_boundsv(cell) or cost < 0 or not is_finite(cost):
		return
	var old := _grid.get_point_weight_scale(cell)
	if old != cost:
		_grid.set_point_weight_scale(cell, cost)
		_changed(cell, cost > old)


func _changed(cell: Vector2i, local: bool) -> void:
	version += 1
	_wide.clear()
	if not local:
		_paths.clear()
		_fifo.clear()
		return
	for key in _paths.keys():
		var steps := _paths[key]
		var affected: bool = steps.is_empty() or steps.back() != Vector2i(key.z, key.w)
		for step: Vector2i in steps:
			if affected or maxi(absi(step.x - cell.x), absi(step.y - cell.y)) <= 1:
				affected = true
				break
		if affected:
			_paths.erase(key)
			_fifo.erase(key)
