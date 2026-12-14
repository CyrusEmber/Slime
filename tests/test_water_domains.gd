extends SceneTree

const Domains := preload("res://scripts/environment/water_domains.gd")
const Data := preload("res://scripts/environment/crest_data.gd")
const Solver := preload("res://scripts/environment/crest_simulation.gd")
const SIDE := 64
const GATE := 32 * SIDE + 24
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failed = true


func _bed(open: bool, seed_value: int) -> Image:
	var image := Image.create_empty(SIDE, SIDE, false, Image.FORMAT_RF)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	image.fill(Color(rng.randf_range(-2.0, -1.5), 0, 0))
	image.fill_rect(Rect2i(24, 15, 28, 34), Color(0.25, 0, 0))
	image.fill_rect(Rect2i(25, 16, 26, 32), Color(-1, 0, 0))
	if open:
		image.set_pixel(24, 32, Color(-0.8, 0, 0))
	return image


func _run() -> void:
	var raster := Domains.new()
	var image := _bed(false, 2485)
	var sea := Vector2(-1.1875, 0.0625)
	var gate := Vector2(-0.9375, 0.0625)
	var lake := Vector2(-0.5625, 0.0625)
	_check(raster.build(image, 8, 0), "Closed bed")
	_check(raster.owner_at(sea) == 1 and raster.owner_at(gate) == 0 and raster.owner_at(lake) == 2, "Divide")
	_check(not raster.connected(sea, lake), "No support through divide")
	var old := raster.bed[0].x
	if DisplayServer.get_name() != "headless":
		_gpu(raster, false)
	var channel := _bed(true, 2486)
	var stream := {"name": "stream", "current": Vector2(-2, 0), "level_offset": 0.2, "weights": {GATE: 0.5}}
	var ocean := {"name": "ocean", "waves": 1.0, "weights": {GATE: 0.5}}
	for regions in [[stream, ocean], [ocean, stream]]:
		_check(raster.build(channel, 8, 0, regions), "Open outlet")
		_check(old != raster.bed[0].x and raster.lakes == 0, "Changed seed")
		_check(raster.connected(lake, sea) and raster.connected(sea, lake), "Bidirectional outlet")
		_check(raster.forcing[GATE].is_equal_approx(Vector4(-1, 0, 0.5, 1)), "Weighted flow")
		_check(absf(raster.bed[GATE].w - 0.1) < 0.001, "Weighted level")
	if DisplayServer.get_name() != "headless":
		_gpu(raster, true)
	stream.weights[GATE] = 1.0
	ocean.weights[GATE] = 1.0
	_check(not raster.build(channel, 8, 0, [stream, ocean]) and "stream" in raster.error and "ocean" in raster.error, "Conflict")
	_check(raster.build(image, 8, 0) and not raster.connected(lake, sea) and raster.owner_at(gate) == 0, "Restored barrier")
	print("PASS_water_domains=", not failed)
	quit(int(failed))


func _gpu(raster: Domains, open: bool) -> void:
	var data := Data.new()
	var profile: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Data.ISLAND_PATH))
	_check(data.configure_island(profile), "Island data")
	var sim := Solver.new()
	sim.has_domains = true
	sim.multiple_domains = true
	sim.maps.DepthLod = {"center": Vector2.ZERO, "width": 8, "pixels": raster.bed}
	if open:
		sim.maps.FlowLod = {"center": Vector2.ZERO, "width": 8, "pixels": raster.forcing}
	if not sim.start(data, SIDE * SIDE * 2):
		_check(false, "Domain GPU setup")
		sim.close()
		return
	var points := PackedVector4Array([Vector4(-1.1875, 0.0625, 0, 0), Vector4(-0.9375, 0.0625, 0, 0),
			Vector4(-0.5625, 0.0625, 0, 0)])
	var impact := [{"position": Vector3(-1.2, 0, 0), "velocity": Vector3(1, -1, 0), "radius": 0.36, "owner": 1}]
	for scale in [4.0, 8.0]:
		var peak := 0.0
		var residual := 0.0
		for frame in 6:
			if not sim.submit(1.0 / 60, Vector2.ZERO, scale, points, impact if frame < 2 else []):
				_check(false, "Domain submission")
				break
			var values := sim.fetch()
			if values.size() != 3:
				_check(false, "Domain sample count")
				break
			var gate := values[1]
			_check(values[0].DepthLod.y > 0 and (gate.DepthLod.y > 0) == open, "Shore sign")
			peak = maxf(peak, absf(values[0].AnimatedWavesLod.y))
			residual = maxf(residual, absf(values[2].AnimatedWavesLod.y))
			if open:
				_check(gate.ClipLod.x < 0.5 and absf(gate.FlowLod.x + 1) < 0.001, "Prescribed flow")
				_check(absf(gate.LevelLod.x - 0.1) < 0.001, "Outlet level")
			else:
				_check(gate.ClipLod.x >= 0.5 and gate.DepthLod.x < 0, "Dry ridge")
				_check(values[2].FlowLod.is_zero_approx(), "Still lake")
		print("DOMAIN_GPU open=", open, " scale=", scale, " sea=", peak, " lake=", residual)
		_check(peak > 0 and (open or residual < 0.001), "Lake isolation")
	sim.close()
