extends SceneTree

const Data := preload("res://scripts/environment/crest_data.gd")
const Simulation := preload("res://scripts/environment/crest_simulation.gd")
const WAKES := "Samples~/Wakes/Prefabs/Wakes_Scene.prefab"
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failed = true


func _run() -> void:
	var path := Data.DEFAULT_PATH
	# A clean checkout has no proprietary package. Exercise the scheduling
	# contract there as well, without manufacturing sample assets.
	var fixture := Data.new()
	fixture.layers.append({"size_px": 256, "_SimulationFrequency": 30, "elapsed": 0.0})
	_check(fixture.steps(0, 1.0 / 60) == 0, "Early substep")
	_check(fixture.steps(0, 1.0 / 60) == 1, "Missed substep")
	_check(fixture.steps(0, 0.1) == 3, "Catch-up substeps")
	_check(fixture.cascade(0, 2, Vector2(-0.1, 0.4), 4) == Vector4(-0.25, 0.25, 0.25, 64), "Cascade")
	if not FileAccess.file_exists(path):
		print("Local package absent. Only scheduling and cascade checks ran.")
		quit(int(failed))
		return
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	_check_examples(source)
	var count := 0
	for id in source.components:
		for component in source.components[id]:
			if component["class"] == "WaterRenderer":
				count += 1
				var profile := Data.new()
				_check(profile.configure(source, source.paths[id]), source.paths[id])
				if not failed and DisplayServer.get_name() != "headless":
					_smoke(profile)
	_check(count == 9, "Renderer inventory")
	var data := Data.new()
	if not data.configure(source, WAKES):
		quit(1)
		return
	_check(data.layers[3].size_px == 384 and data.layers[3].settings._Damping == 0, "Wakes overrides")
	_check(data.layers[5]._SimulationFrequency == 30 and not data.layers[2]._Enabled, "Wakes flags")
	_check(data.cascade(3, 0, Vector2(-0.01, 0), 4).x < 0, "Negative grid snapping")
	_check(data.fft_parameters()[16].x == 0, "Muted octave")
	print("CREST_CONFIGS ", count, " WAKES ", data.slices, " slices, FFT ", data.fft_size)
	if DisplayServer.get_name() != "headless":
		_exercise(data, false)
		var overrides := {}
		for layer in Data.ORDER:
			overrides[layer] = {"_Enabled": 1, "_OverrideResolution": 1, "_Resolution": 64}
		overrides.AbsorptionLod._ShorelineColorSource = 1
		overrides.AbsorptionLod._ShorelineColor = {"r": 0.4, "g": 0.7, "b": 0.8, "a": 0.1}
		overrides.ScatteringLod._ShorelineColorSource = 2
		var all := Data.new()
		_check(all.configure(source, WAKES, overrides), "Layer fixture")
		_exercise(all, true)
	print("PASS_crest_data=", not failed)
	quit(int(failed))


func _check_examples(source: Dictionary) -> void:
	var examples: Array = source.get("examples", [])
	_check(examples.size() == 22, "Reimport Crest to load ExamplesController and sample overrides")
	var expected := {"Examples_Wake": "DynamicWavesLod", "Examples_Albedo": "AlbedoLod",
			"Examples_Color": "AbsorptionLod", "Examples_VaryingWaterLevel": "LevelLod"}
	for guid in examples:
		var data := Data.new()
		var path: String = source.paths[guid]
		var name := path.get_file().get_basename()
		if not data.configure(source, path):
			_check(false, path)
			continue
		if expected.has(name):
			var layer := Data.ORDER.find(expected[name])
			_check(bool(data.layers[layer]._Enabled), name + " managed reference")
		if name == "Examples_Color":
			_check(bool(data.layers[7]._Enabled), "Scattering override")
		if name == "Examples_WavePatch":
			_check(data.spectrum._PowerDisabled.size() == 14 and data.spectrum._Chop == 1.6, "Wind default")
		var cameras := 0
		for row in source.objects.get(guid, []):
			if row["class"] == "Camera" and row.enabled and row.get("active", true):
				cameras += 1
		_check(cameras == 1, name + " camera")
	_check(source.get("animations", {}).size() == 3, "Example animator bindings")


func _smoke(profile: Data) -> void:
	var sim := Simulation.new()
	if not sim.start(profile):
		_check(false, profile.source_path)
		sim.close()
		return
	var point := PackedVector4Array([Vector4(0.5, 0.5, 0, 0)])
	var scale: float = profile.renderer._ScaleRange.x
	_check(sim.submit(1.0 / 30.0, Vector2.ZERO, scale, point), "Sample frame")
	var values := sim.fetch()
	_check(values.size() == 1, "Missing sample")
	if not values.is_empty():
		for layer in Data.ORDER:
			_check(values[0][layer].is_finite(), profile.source_path + " " + layer)
		print("CREST_SAMPLE ", profile.source_path, " ", values[0].AnimatedWavesLod)
	sim.close()


func _exercise(data: Data, all: bool) -> void:
	var sim := Simulation.new()
	if not sim.start(data, 4):
		_check(false, "GPU setup failed")
		sim.close()
		return
	sim.constants = {"DepthLod": Vector4(-0.2, 2, 0, 0), "LevelLod": Vector4(0.15, 0, 0, 0),
		"FlowLod": Vector4(0.25, -0.2, 0, 0), "ClipLod": Vector4(1, 0, 0, 0),
		"ShadowLod": Vector4(0.25, 0.5, 0, 1)}
	sim.maps.AlbedoLod = {"center": Vector2.ZERO, "width": 4, "pixels": PackedVector4Array([
		Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4(0.1, 0.3, 0.4, 1)])}
	var requests := PackedVector4Array([Vector4(0.52, 0.1, 0, 0), Vector4(-0.52, -0.1, 0, 0)])
	var input := [{"position": Vector3.ZERO, "radius": 0.36, "velocity": Vector3(1, -1, 0)}]
	var peak := 0.0
	for step in 6:
		var center := Vector2.ZERO if step < 4 else Vector2(0.5, -0.25)
		if not sim.submit(1.0 / 60, center, 4.0, requests, input if step < 3 else []):
			_check(false, "Submission")
			break
		var result := sim.fetch()
		_check(result.size() == 2, "Query batch")
		if result.size() != 2:
			break
		var q := result[0]
		_check(q.request == requests[0] and q.frame == step + 1, "Query identity")
		for layer in Data.ORDER:
			_check(q[layer].is_finite(), "Invalid " + layer)
		peak = maxf(peak, absf(q.DynamicWavesLod.x))
		if step == 5:
			print("CREST_FIELDS all=", all, " peak=", peak, " ", q)
			_check(peak > 0 and absf(q.AnimatedWavesLod.y) > 0, "No wave propagation")
			if all:
				_check(q.FlowLod.x > 0 and q.FlowLod.y < 0 and q.ClipLod.x > 0, "Flow and clip")
				_check(q.AlbedoLod.w > 0 and result[1].AlbedoLod.w == 0, "Spatial input")
				_check(q.FoamLod.x > 0 and q.ShadowLod.y > q.ShadowLod.x, "Foam and shadow history")
				_check(q.AbsorptionLod.x > 0 and q.ScatteringLod.y > 0, "Shore colors")
				_check(q.DepthLod.x > 0 and q.AnimatedWavesLod.w > 0, "Depth and level")
			else:
				_check(q.FlowLod.is_zero_approx() and q.ShadowLod.is_zero_approx(), "Disabled input")
	sim.close()
