extends SceneTree
## Matched contact pulses use the game solver with no camera-dependent gameplay inputs.
const Data := preload("res://scripts/environment/crest_data.gd")
const Solver := preload("res://scripts/environment/crest_simulation.gd")
const N := 49
const DX := 1.0 / 24.0
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failed = true


func _run() -> void:
	var profile: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Data.ISLAND_PATH))
	var data := Data.new()
	_check(data.configure_island(profile, true), "Island")
	var grid := data.cascade(Data.DYNAMIC, 0, Vector2.ZERO, 4.0)
	_check(is_equal_approx(grid.z, DX) and grid.w == 16.0, "Finest dynamic cascade")
	for slice in data.slices:
		var shifted := data.cascade(Data.DYNAMIC, slice, Vector2(20, 0), 8.0)
		_check(shifted == data.cascade(Data.WAVES, slice, Vector2(20, 0), 8.0), "Cascade alignment")
		_check(shifted.w == 32.0 * (1 << slice), "Cascade scale")
	_check(data.layers[Data.WAVES].size_px == 384 and data.slices == 9, "Ocean cascades")
	if DisplayServer.get_name() != "headless":
		_replay(data)
		if OS.get_cmdline_user_args().has("--packets"):
			_packets(data)
	print("PASS_water_surface=", not failed)
	quit(int(failed))


func _replay(data: Data) -> void:
	var sim := Solver.new()
	if not sim.start(data):
		_check(false, "GPU startup")
		sim.close()
		return
	sim.constants.DepthLod = Vector4(-2, 0, 0, 0)
	var points := PackedVector4Array()
	var owners := PackedInt64Array()
	var pulse := []
	for x in [0.0, 20.0]:
		pulse.append({"position": Vector3(x, 0, 0), "velocity": Vector3.DOWN * 2, "radius": 0.36})
		for i in N:
			owners.append(pulse.size())
			points.append(Vector4(x + i * DX, 0, 0, 0))
	for tick in range(1, 61):
		var center := Vector2(20, 0) if tick >= 17 and tick < 42 else Vector2.ZERO
		var scale := 8.0 if tick >= 17 and tick < 42 else 4.0
		if not sim.submit(1.0 / 60, center, scale, points, pulse if tick <= 3 else [], 0.0, PackedVector4Array(), owners):
			_check(false, "Contact submission")
			break
		var results := sim.fetch()
		if results.size() != N * 2:
			_check(false, "Readback")
			break
		if tick in [12, 17, 30, 42, 60]:
			var combined := false
			for result in results:
				_check(is_zero_approx(result.after_animated.y), "Contact leaked into incident water")
				if not is_equal_approx(result.AnimatedWavesLod.y, result.DynamicWavesLod.x):
					combined = true
			_check(combined, "Missing coarser dynamic displacement")
			var near := _metrics(results, 0)
			var far := _metrics(results, N)
			print("CONTACT tick=", tick, " near=", near, " far=", far)
			_check(near.x > 0.00001 and absf(far.x - near.x) <= 0.1 * near.x, "Peak mismatch")
			_check(absf(near.y - far.y) <= 2 * DX and absf(near.z - far.z) <= 2 * DX, "Footprint mismatch")
	sim.close()


func _packets(data: Data) -> void:
	var sim := Solver.new()
	if not sim.start(data):
		_check(false, "Packet startup")
		sim.close()
		return
	sim.constants.DepthLod = Vector4(-2, 0, 0, 0)
	var points := PackedVector4Array()
	for slice in [0, 2]:
		for i in range(13, 97):
			points.append(Vector4(i * DX, 0, slice, 0))
	var pulse := [{"position": Vector3.ZERO, "velocity": Vector3.DOWN * 2, "radius": 0.5}]
	for tick in range(1, 91):
		if not sim.submit(1.0 / 60, Vector2.ZERO, 4.0, points, pulse if tick <= 3 else []):
			_check(false, "Packet submission")
			break
		var values := sim.fetch()
		if values.size() != points.size():
			_check(false, "Packet readback")
			break
		if tick not in [60, 90]:
			continue
		var peaks := [Vector2.ZERO, Vector2.ZERO]
		for item in values:
			var k := int(item.request.z) >> 1
			var height := absf(item.DynamicWavesLod.x)
			if height > peaks[k].y:
				peaks[k] = Vector2(item.request.x, height)
		print("PACKETS tick=", tick, " short/long (m,m)=", peaks)
		if tick == 90:
			_check(peaks[0].y > 0 and peaks[1].y > 0 and peaks[1].x - peaks[0].x > 5 * DX, "Packet separation")
	sim.close()


func _metrics(values: Array, start: int) -> Vector3:
	var peak := 0.0
	for i in N:
		peak = maxf(peak, absf(values[start + i].AnimatedWavesLod.y))
	var width := 0.0
	var distance := 0.0
	for i in N:
		var height := absf(values[start + i].AnimatedWavesLod.y)
		if height >= peak * 0.5:
			width += DX
		if height >= peak * 0.1:
			distance = i * DX
	return Vector3(peak, width, distance)
