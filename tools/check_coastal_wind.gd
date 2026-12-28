extends SceneTree
## Run with tools/capture.py --fixed-fps 60 --script res://tools/check_coastal_wind.gd
signal surveyed(values: PackedVector4Array)

const WEST := Vector2(-424, 222)
const EAST := Vector2(-40, 222)
const CAPE := Vector2(-372, 26)
const BAY := Vector2(-278, 64)

var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		failed = true


func _read_fetch(sim: RefCounted) -> void:
	var rd := RenderingServer.get_rendering_device()
	var bytes := rd.buffer_get_data(sim._buffers[5], sim._map_capacity * 16, sim._fetch_side ** 2 * 16)
	surveyed.emit.call_deferred(bytes.to_vector4_array())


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
	var levels := {}
	for point: Vector2 in [WEST, EAST]:
		var center := Vector3(point.x, 0.0, point.y)
		camera.look_at_from_position(center + Vector3(0, 6, 5), center)
		var rms := PackedFloat32Array()
		for setting: Vector2 in [Vector2(0, 4), Vector2(180, 4), Vector2(0, 2)]:
			island.adjust_weather({"wind_speed": setting.y, "heading": setting.x, "gust": 0.0})
			var energy := 0.0
			var count := 0
			for frame in 180:
				await RenderingServer.frame_post_draw
				for j in 17:
					var at := point + Vector2(0, j - 8)
					var q: Dictionary = preview.sample_fields(island, at, 0.125, 660 + j)
					if frame >= 40 and not q.is_empty():
						energy += q.AnimatedWavesLod.y ** 2
						count += 1
			_check(count > 0, "Missing sea probes at %s" % point)
			rms.append(sqrt(energy / maxi(1, count)))
			if point == WEST:
				await _check_fetch(preview._sim, setting)
		print("COAST_RMS ", point, " eastward, westward, light eastward ", rms)
		levels[point] = rms
	_check(levels[WEST][0] > levels[EAST][0], "Westerly exposes west coast")
	_check(levels[EAST][1] > levels[WEST][1], "Easterly exposes east coast")
	_check(levels[WEST][0] > levels[WEST][2], "Faster wind drives stronger incident waves")
	print("PASS_COASTAL_WIND=", not failed)
	quit(int(failed))


func _check_fetch(sim: RefCounted, setting: Vector2) -> void:
	RenderingServer.call_on_render_thread(_read_fetch.bind(sim))
	var grid: PackedVector4Array = await surveyed
	var n: int = sim._fetch_side
	var center: Vector2 = sim.beds[0].center
	var fetch := {}
	for at: Vector2 in [WEST, EAST, CAPE, BAY]:
		var cell := Vector2i((at - center) / 2.0) + Vector2i.ONE * (n / 2)
		fetch[at] = grid[cell.y * n + cell.x].y
	print("FETCH ", setting, " ", fetch)
	if setting.x == 0.0:
		_check(fetch[WEST] > fetch[EAST], "Upwind mainland blocks easterly shore")
		_check(fetch[CAPE] > fetch[BAY], "Bay sheltered by its headland")
	else:
		_check(fetch[WEST] < fetch[EAST], "Fetch follows wind reversal")
