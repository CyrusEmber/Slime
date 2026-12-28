extends SceneTree
## Run with tools/capture.py --fixed-fps 60 --script res://tools/check_rock_spray.gd
signal sampled(bed_height: float)

const ROCK := Vector2(-415.1674, 183.1213)
var failed := false
var strikes := 0
var east_hits: Array[Vector2] = []


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		failed = true


func _strike(point: Vector3, normal: Vector3, speed: float) -> void:
	var offset := Vector2(point.x, point.z) - ROCK
	if offset.length() < 1.55 and offset.x < -0.25 and normal.x > 0.0 and speed >= 0.55:
		strikes += 1


func _sample(texture: RID, cell: Vector2i) -> void:
	var rd := RenderingServer.get_rendering_device()
	var side := rd.texture_get_format(texture).width
	var data := rd.texture_get_data(texture, 0)
	sampled.emit.call_deferred(data.decode_float((cell.y * side + cell.x) * 16 + 4))


func _east_strike(point: Vector3, _normal: Vector3, _speed: float) -> void:
	east_hits.append(Vector2(point.x, point.z))


func _run() -> void:
	seed(2485)
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	var island := entry.get_node("Islet")
	island.weather_seed_override = 2485
	var plan := preload("res://scripts/gen/poi_regions.gd").new()
	if not plan.read_file(plan.WORLD):
		quit(1)
		return
	var draft := plan.draft()
	draft.valley.mode = "mainland"
	if not plan.parse(draft):
		quit(1)
		return
	island.pcg_plan = plan
	root.add_child(entry)
	current_scene = entry
	var preview = island.get_node("Water/Sea").crest_preview
	for frame in 120:
		await physics_frame
		if frame >= 44 and preview.ready:
			break
	if not preview.ready or preview._sim._fetch_side == 0:
		quit(1)
		return
	var camera: Camera3D = island.camera
	camera.set_physics_process(false)
	camera.set_process(false)
	var spray = island.get_node("Water/Sea")._spray
	if not spray:
		push_error("Missing mainland spray")
		quit(1)
		return
	var sea := island.get_node("Water/Sea")
	var tiles: Dictionary = island.valley_region.cover.reef_tiles
	# Retain the original terrain-only control at both cameras.
	sea.sync_reefs(true, {})
	for west in [true, false]:
		var center := Vector3(-413.5 if west else -50.5, 0, 222)
		camera.look_at_from_position(center + Vector3(-4 if west else 4, 3, 2), center)
		island.adjust_weather({"wind_speed": 6.0, "heading": 0.0 if west else 180.0, "gust": 0.0})
		var wet := 0
		var audible := 0
		for frame in 180:
			await RenderingServer.frame_post_draw
			if frame >= 30:
				if not spray._held.is_empty():
					wet += 1
				if spray._voice.playing:
					audible += 1
		var wind: Vector3 = spray._motion.get_shader_parameter("wind")
		print("West=", west, " impact frames=", wet, " audio=", audible, " wind=", wind)
		_check(wind.is_equal_approx(Vector3(6 if west else -6, 0, 0)), "Wind vector mismatch")
		_check((wet > 0 and audible > 0) if west else (wet == 0 and audible == 0), "Wrong shore response")
	# The same gentle east beach now contains isolated PCG rocks.
	sea.sync_reefs(true, tiles)
	spray.struck.connect(_east_strike)
	for frame in 180:
		await RenderingServer.frame_post_draw
	spray.struck.disconnect(_east_strike)
	const Reef := preload("res://scripts/environment/reef_bed.gd")
	var east := Reef.patch(tiles, preview.beach_center, 1024)
	print("Reef east contacts=", east_hits.size(), " first=", east_hits.front() if east_hits else Vector2.INF)
	_check(not east_hits.is_empty(), "No east rock contacts")
	for hit in east_hits:
		var pixel := Vector2i(((hit - preview.beach_center) * 8).floor()) + Vector2i(512, 512)
		var found := false
		for offset in [Vector2i.ZERO, Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2)]:
			if east.get_pixelv(pixel + offset).g > Reef.EMPTY:
				found = true
		_check(found, "Spray on bare sand at %s" % hit)
	# Return across patch boundaries to an already generated west-coast outcrop.
	var target := Vector3(ROCK.x, 0.2, ROCK.y)
	camera.look_at_from_position(target + Vector3(-3, 1, -1), target)
	island.adjust_weather({"wind_speed": 6.0, "heading": 0.0, "gust": 0.0})
	spray.struck.connect(_strike)
	for frame in 240:
		await RenderingServer.frame_post_draw
	var patch := Reef.patch(tiles, preview.beach_center, 1024)
	var cell := Vector2i(((ROCK - preview.beach_center) * 8.0).floor()) + Vector2i(512, 512)
	var cap := patch.get_pixelv(cell).g
	RenderingServer.call_on_render_thread(_sample.bind(preview._sim.shallow.solver.state[2], cell))
	var height: float = await sampled
	var level: float = island.pcg_plan.valley.field.water_level
	print("Reef cap=", cap, " solver=", height + level - 2.0, " strikes=", strikes)
	_check(cap > level and absf(height + level - 2.0 - cap) < 0.002, "Reef missing from solver")
	_check(strikes > 0, "No splash on the seaward rock face")
	# The island uses a separate collision proxy batch and the fixed Beach origin.
	var island_rock: Vector2 = island.scale_point(island.REEFS[0])
	target = Vector3(island_rock.x, level, island_rock.y)
	camera.look_at_from_position(target + Vector3(2, 2, 0), target)
	for frame in 40:
		await RenderingServer.frame_post_draw
	patch = Reef.patch(sea._island_reefs, preview.beach_center, 1024)
	var start := Vector2i(((island_rock - preview.beach_center) * 8).floor()) + Vector2i(512, 512)
	cap = Reef.EMPTY
	for y in range(-8, 9):
		for x in range(-8, 9):
			var probe := start + Vector2i(x, y)
			if patch.get_pixelv(probe).g > cap:
				cell = probe
				cap = patch.get_pixelv(cell).g
	RenderingServer.call_on_render_thread(_sample.bind(preview._sim.shallow.solver.state[2], cell))
	height = await sampled
	print("Reef island cap=", cap, " solver=", height + level - 2.0)
	_check(cap > Reef.EMPTY and absf(height + level - 2.0 - cap) < 0.002, "Island reef missing")
	for speed in [0.0, 3.0, 6.0]:
		spray.follow(Vector2.ZERO, Vector2.ZERO, {"heading": 90.0, "speed": speed * 3.6})
		var wind: Vector3 = spray._motion.get_shader_parameter("wind")
		_check(wind.distance_to(Vector3(0, 0, speed)) < 0.001, "Crosswind magnitude mismatch")
	quit(1 if failed else 0)
