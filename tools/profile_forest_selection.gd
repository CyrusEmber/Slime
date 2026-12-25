extends SceneTree

## Hidden play benchmark.
## The independent reference is outside the timed interval.
const Entry := preload("res://scenes/play_test.tscn")
const Forest := preload("res://scripts/pcg/forest_hlod.gd")
const STEPS := 60
var _active: Array[Forest] = []
var _camera: Camera3D
var _reference := {}
var _checked := 0
var _mismatch := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(2485)
	var entry := Entry.instantiate()
	var island := entry.get_node("Islet")
	island.weather_seed_override = 5821
	root.add_child(entry)
	current_scene = entry
	island.set_weather("sunset")
	island.weather.set_review_hour(14.0)
	_camera = Camera3D.new()
	root.add_child(_camera)
	_camera.make_current()
	var field = island.pcg_plan.valley.field
	var views := [
		["dense", Vector2(-106, 194), Vector2(-98, 191), Vector2(-89, 182), 2.2, 0.0],
		["edge", Vector2(-129, 171), Vector2(-121, 172), Vector2(-103, 178), 2.8, 0.1],
		["summit", Vector2(-375, 204), Vector2(-368, 205), Vector2(-273, 187), 4.5, -0.30],
		["road", Vector2(-178, 188), Vector2(-187, 188), Vector2(-198, 185), 2.1, 0.0],
	]
	var paths := []
	for view in views:
		var path: Array[Transform3D] = []
		for i in range(STEPS + 1):
			var t := float(i) / STEPS
			var p: Vector2 = view[1].lerp(view[2], t)
			var axis: Vector2 = p.direction_to(view[3]).rotated(0.34 * (t - 0.5))
			var eye := Vector3(p.x, field.height(p) + view[4], p.y)
			var direction := Vector3(axis.x, view[5], axis.y)
			path.append(Transform3D(Basis.looking_at(direction, Vector3.UP), eye))
		paths.append(path)
	_camera.transform = paths[0][0]
	var gate: Vector3 = island.course.player_state.body.body_center()
	var court: Vector3 = island.course.colony.kingdom.get_node("Surface/Courtyard").global_position
	for pair in [[gate + Vector3(5, 4, 11), gate + Vector3(0, 1, -8)], [court + Vector3(4, 6, 10), court + Vector3(0, 2, -5)]]:
		var route := []
		for i in range(STEPS + 1):
			var eye: Vector3 = pair[0].lerp(pair[1], 0.16 + 0.003 * i)
			route.append(Transform3D(Basis.looking_at(pair[1] - eye, Vector3.UP), eye))
		paths.append(route)
	var names := ["dense", "edge", "summit", "road", "gate", "court"]
	# Take control before the first process tick. Never seed the reference
	# from production levels, including during warm-up.
	for f in island.find_children("*", "Node3D", true, false):
		if f is Forest:
			if f._levels.count(-1) != f._centers.size():
				push_error("Forest already selected before cold-start check")
				quit(1)
				return
			f.set_process(false)
			_active.append(f)
			var initial := PackedInt32Array()
			initial.resize(f._centers.size())
			initial.fill(-1)
			_reference[f] = initial
	_update()
	print("FOREST controllers=", _active.size(), " initial=", _checked, " mismatches=", _mismatch)
	for n in 250:
		await process_frame
	paused = true
	for k in paths.size():
		var path: Array = paths[k]
		for cycle in 3:
			_camera.transform = path[0]
			_update()
			for n in 22:
				await process_frame
			var samples := PackedFloat64Array()
			for step in STEPS:
				_camera.transform = path[step + 1]
				samples.append(_update())
				await process_frame
			print("PROFILE ", names[k], " ", cycle, " ", JSON.stringify(samples))
	print("FOREST checked=", _checked, " mismatches=", _mismatch)
	_camera.queue_free()
	unload_current_scene()
	for n in 5:
		await process_frame
	quit(1 if _mismatch or not _checked else 0)


func _update() -> float:
	var start := Time.get_ticks_usec()
	for f in _active:
		f._process(0.0)
	var ms := (Time.get_ticks_usec() - start) * 0.001
	var view := _camera.get_camera_transform().affine_inverse()
	var proj := _camera.get_camera_projection()
	var scale := root.get_visible_rect().size.y * proj.y.y * 0.5
	var edge := 1.0 / sqrt(1.0 + 1.0 / (proj.x.x * proj.x.x) + 1.0 / (proj.y.y * proj.y.y))
	for f in _active:
		var mat := view * f.global_transform
		var vertical := mat.basis.y.length() * scale
		var prev: PackedInt32Array = _reference[f]
		for i in f._centers.size():
			var p := mat * f._centers[i]
			var pixels := f._heights[i] * vertical / maxf(maxf(p.length() * edge, -p.z), 0.01)
			var level := maxi(0, prev[i])
			while level < Forest.CUTS.size() and pixels < Forest.CUTS[level] * (1.0 - Forest.MARGIN):
				level += 1
			while level > 0 and pixels > Forest.CUTS[level - 1] * (1.0 + Forest.MARGIN):
				level -= 1
			prev[i] = level
			_checked += 1
			if level != f._levels[i]:
				_mismatch += 1
	return ms
