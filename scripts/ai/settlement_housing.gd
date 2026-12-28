extends RefCounted

## Each site has an isolated map in its own local coordinates. Only unmatched
## workers and guards need a query. Authored lanes take precedence.
const Navigation := preload("res://scripts/pcg/resident_navigation.gd")
const Route := preload("res://scripts/ai/night_route.gd")
var navigation := Navigation.new()
var queries := 0
var _actors: Array[Node3D] = []
var _starts := PackedVector3Array()
var _beds: Array[Transform3D] = []
var _aisles := PackedVector3Array()
var _penalties := PackedFloat32Array()
var _paths := []
var _taken := {}
var _map := RID()
var _region := RID()
var _task := -1
var _label: String


func setup(site: Node3D, folder: String) -> void:
	var host := site.get_parent()
	_label = str(host.get_path())
	for worker in site.workers:
		if not worker.night:
			_actors.append(worker)
			_starts.append(worker.home)
	if site.guard and not site.guard.night:
		_actors.append(site.guard)
		_starts.append(site.guard.people[0].path[0])
	var source: Dictionary = host.get_meta(&"resident_floor", {})
	if host.has_meta(&"resident_floor"):
		host.remove_meta(&"resident_floor")
	if _actors.is_empty():
		return
	var slots: Dictionary = host.get_meta(&"indoor_bunks", {})
	_beds.assign(host.get_meta(&"resident_beds", []))
	for bed in _beds:
		var lift: float = slots.get(bed, 0.0)
		_aisles.append(bed.origin - Vector3.UP * (0.235 + lift) - bed.basis.x * 0.90)
		_penalties.append((4.0 if slots.has(bed) else 0.0) + lift)
	if source.is_empty() or _beds.size() < _actors.size():
		push_error("Missing PCG housing inputs at " + _label)
		return
	# Give the workers furthest from the dormitory first choice of beds.
	var center := Vector3.ZERO
	for point in _aisles:
		center += point
	center /= _aisles.size()
	var order := range(_actors.size())
	order.sort_custom(func(a, b):
		return _starts[a].distance_squared_to(center) > _starts[b].distance_squared_to(center))
	var actors := _actors.duplicate()
	var starts := _starts.duplicate()
	for i in order.size():
		_actors[i] = actors[order[i]]
		_starts[i] = starts[order[i]]
	# Bunk penalties affect bed choice even when two aisles coincide.
	source["penalties"] = _penalties
	_task = WorkerThreadPool.add_task(navigation.prepare.bind(folder, source, _starts, _aisles, _beds),
			false, "Resident navigation")


func poll() -> bool:
	if _actors.is_empty():
		return true
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return false
		_join()
		if navigation.hit:
			_assign(navigation.routes)
			return true
		if navigation.polygons.is_empty():
			push_error("Empty resident NavMesh at " + _label)
			return false
		_map = NavigationServer3D.map_create()
		NavigationServer3D.map_set_cell_size(_map, Navigation.STEP)
		NavigationServer3D.map_set_use_edge_connections(_map, false)
		_region = NavigationServer3D.region_create()
		NavigationServer3D.region_set_navigation_mesh(_region, navigation.mesh())
		NavigationServer3D.region_set_map(_region, _map)
		NavigationServer3D.map_set_active(_map, true)
		return false
	if not _map.is_valid() or NavigationServer3D.map_get_iteration_id(_map) == 0:
		return false
	# An empty map iteration may arrive before the worker-built region.
	if NavigationServer3D.map_get_closest_point_owner(_map, _starts[0]) != _region:
		return false
	var i := _paths.size()
	if not _plan(i):
		push_error("No reachable indoor bed for %s at %s from %s" % [_actors[i].name, _label, _starts[i]])
		close()
		return false
	if _paths.size() < _actors.size():
		return false
	navigation.store(_paths)
	_assign(_paths)
	close()
	return true


func _plan(i: int) -> bool:
	var start := _starts[i]
	var candidates := []
	for j in _beds.size():
		if not _taken.has(j) and absf(_aisles[j].y - start.y) <= 1.0:
			candidates.append(j)
	candidates.sort_custom(func(a, b):
		return start.distance_to(_aisles[a]) + _penalties[a] < start.distance_to(_aisles[b]) + _penalties[b])
	for j: int in candidates:
		var target := NavigationServer3D.map_get_closest_point(_map, _aisles[j])
		if target.distance_to(_aisles[j]) >= 0.68:
			continue
		queries += 1
		var request := NavigationPathQueryParameters3D.new()
		request.map = _map
		request.start_position = start
		request.target_position = target
		request.path_search_max_polygons = navigation.polygons.size()
		request.simplify_path = true
		request.simplify_epsilon = 0.001
		var result := NavigationPathQueryResult3D.new()
		NavigationServer3D.query_path(request, result)
		var path := result.path
		# A disconnected component can return a partial path.
		if path.size() < 2 or path[0].distance_to(start) > 0.68 or path[-1].distance_to(target) > 0.01:
			continue
		if start.distance_to(path[-1]) <= 1.0:
			continue
		path[0] = start
		_taken[j] = true
		_paths.append([j, path])
		return true
	return false


func _assign(paths: Array) -> void:
	for i in _actors.size():
		var record: Array = paths[i]
		_actors[i].night = Route.new(Transform3D.IDENTITY, Array(record[1]), Route.sleeping_pose(_beds[record[0]]))
	_actors.clear()


func _join() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func close() -> void:
	_join()
	if _region.is_valid():
		NavigationServer3D.free_rid(_region)
		_region = RID()
	if _map.is_valid():
		NavigationServer3D.free_rid(_map)
		_map = RID()
