extends SceneTree

const Data := preload("res://scripts/environment/crest_data.gd")
const Simulation := preload("res://scripts/environment/crest_simulation.gd")
const WAKES := "Samples~/Wakes/Prefabs/Wakes_Scene.prefab"
var failed := false


# Keep an unspecialized GPU reference for the wake and cascade replay.
class GenericFields extends Simulation:
	func _bind_field(list: int, _key: int) -> void:
		_bind(list, 1)


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failed = true


func _run() -> void:
	var island: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Data.ISLAND_PATH))
	if OS.get_cmdline_user_args().has("--missing-spectrum"):
		island.spectra.erase(island.selected)
		var refused := not Data.new().configure_island(island)
		print("MISSING_SPECTRUM_REFUSED ", refused)
		quit(int(not refused))
		return
	_check(Data.new().configure_island(island), "Island profile")
	_check_player_input(island)
	var actual := Data.new()
	_check(actual.configure_island(island), "Island defaults")
	var dynamic: Dictionary = actual.layers[Data.DYNAMIC].settings
	var foam: Dictionary = actual.layers[Data.FOAM].settings
	_check(dynamic._Damping == 0.05 and dynamic._CourantNumber == 0.7
			and dynamic._HorizontalDisplace == 3 and dynamic._DisplaceClamp == 0.3, "Default dynamic waves")
	_check(foam._Maximum == 10 and foam._FoamFadeRate == 0.8 and foam._WaveFoamStrength == 1
			and foam._WaveFoamCoverage == 0.55 and foam._FilterWaves == 2
			and actual.layers[Data.FOAM]._Prewarm, "Default foam")
	_check(actual.renderer._TeleportThreshold == 100 and not actual.renderer._MultipleViewpoints
			and actual.renderer._WindSpeed == 10 and not actual.shape._OverrideGlobalWindDirection
			and actual.spectrum._Chop == 1.6, "Default camera and wind waves")
	_check(island.wakes[island.player_interaction]._CompensateForWaveMotion == 0.45, "Wave compensation")
	for layer in Data.ORDER.size():
		_check(bool(actual.layers[layer]._Enabled) == (layer in [Data.DYNAMIC, Data.WAVES, Data.FOAM]),
				"Island layer " + Data.ORDER[layer])
	_check_sky_probe()
	_check_contact_bindings(island)
	_check_water_visibility()
	_check_queries()
	if DisplayServer.get_name() != "headless":
		_check_surface_storage(island)
		_check_island_spectrum(island)
		_check_quiet(island)
		_check_wake_tiles(island)
		_check_foam_schedule(island)
	if OS.get_cmdline_user_args().has("--island-only"):
		print("ISLAND_RUNTIME_PASS ", not failed)
		quit(int(failed))
		return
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
		print("Local package absent. Island and scheduling checks ran.")
		quit(int(failed))
		return
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var box_path := "Samples~/Examples/Prefabs/Examples_FloatingBox.prefab"
	var boxes: Array = source.components[source.paths.find_key(box_path)].filter(
			func(item): return item["class"] == "FloatingObject")
	var wakes: Array = source.components[source.paths.find_key(WAKES)].filter(
			func(item): return item["class"] == "SphereWaterInteraction" and item.name == "Wake 0.5m")
	_check(boxes.size() == 1 and island.floating_box == boxes[0].settings.merged({"_Layer": 1.0}, true),
			"Default FloatingObject support")
	_check(wakes.size() == 1 and island.wakes["Wake 0.5m"] == wakes[0].settings, "Original Wake 0.5m settings")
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
	for layer in Data.ORDER.size():
		var imported := data.layers[layer].duplicate()
		# The standalone profile embeds the resolved settings without Unity's asset reference.
		if imported.get("_Settings", {}).has("guid"):
			imported.erase("_Settings")
		if layer in [Data.DYNAMIC, Data.FOAM]:
			imported.settings = imported.settings.duplicate()
			if layer == Data.FOAM:
				imported._Prewarm = 1.0
				imported.settings.merge({"_Maximum": 10.0, "_FoamFadeRate": 0.8,
						"_WaveFoamStrength": 1.0, "_WaveFoamCoverage": 0.55, "_FilterWaves": 2.0}, true)
			else:
				imported.settings.merge({"_Damping": 0.05, "_CourantNumber": 0.7, "_HorizontalDisplace": 3.0}, true)
		if layer == Data.WAVES:
			_check(is_equal_approx(imported._AttenuationInShallows, 0.95), "Crest shallow attenuation")
			imported._AttenuationInShallows = 0.35
		_check(actual.layers[layer] == imported, "Island layer settings " + Data.ORDER[layer])
	# The runtime converts absorption from XYZ to RGB during configuration.
	var material: Dictionary = source.surface_defaults.duplicate()
	_check(is_equal_approx(material._Crest_CausticsStrength, 3.2), "Crest caustics strength")
	material._Crest_CausticsStrength = 0.35
	_check(island.material == material, "Island surface material")
	_check(actual.spectrum == source.default_spectrum, "Default spectrum")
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
		if name == "Examples_OverrideGlobalWaves":
			var inputs := preload("res://scripts/environment/crest_source_inputs.gd").collect(data, source)
			var patches := inputs.filter(func(item): return item.layer == "AnimatedWavesLod" and item.value.w == 7)
			_check(patches.size() == 1 and patches[0].value.x == data.fft_texels(), "Local FFT offset")
			if DisplayServer.get_name() != "headless":
				_smoke(data, inputs)
		var cameras := 0
		for row in source.objects.get(guid, []):
			if row["class"] == "Camera" and row.enabled and row.get("active", true):
				cameras += 1
		_check(cameras == 1, name + " camera")
	_check(source.get("animations", {}).size() == 3, "Example animator bindings")


func _smoke(profile: Data, inputs := []) -> void:
	var sim := Simulation.new()
	sim.set_inputs(inputs)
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


func _check_player_input(profile: Dictionary) -> void:
	var preview := preload("res://scripts/environment/crest_preview.gd").new()
	var contacts := preload("res://scripts/environment/crest_contacts.gd").new()
	var player := preload("res://scripts/slime/slime_controller.gd").new()
	preview.tuning = {"interaction": profile.wakes[profile.player_interaction]}
	contacts.target = player
	contacts.radius = preview.tuning.interaction._Radius
	player._sample_frame = Engine.get_physics_frames()
	player._center = Vector3(-0.05, 0.1, 0)
	_check(preview._collect_spheres(0.05, contacts).is_empty(), "No wake before the first sample")
	preview._samples[player.get_instance_id()] = {"position": Vector2.ZERO,
			"tick": player._sample_frame, "ClipLod": Vector4.ZERO,
			"DepthLod": Vector4(2, 0, 0, 0), "AnimatedWavesLod": Vector4.ZERO, "flow_velocity": Vector3.RIGHT}
	player._center = Vector3.ZERO
	var spheres := preview._collect_spheres(0.05, contacts)
	_check(spheres.size() == 1, "One player sphere")
	if spheres.size() == 1:
		var sim := Simulation.new()
		sim.config = Data.new()
		_check(sim.config.configure_island(profile), "Player solver setup")
		var params := sim._parameters(Vector2.ZERO, 4.0, spheres)
		_check(params[400].is_equal_approx(Vector4(0, 0, 1.1, 1)), "Default sphere radius and immersion")
		_check(params[401].is_equal_approx(Vector4(0, -2, 0, 0.75)), "Relative velocity and weight 1")
		_check(params[402].is_equal_approx(Vector4(0.04, 0.5, 0.109, 1.55)), "Sphere interaction settings")
		_check(is_equal_approx(params[403].x, 1.0), "Substep travel uses world velocity")
	player.free()
	contacts.free()


func _check_sky_probe() -> void:
	var camera := preload("res://scripts/environment/crest_camera.gd")
	var sky := Image.create_empty(32, 16, false, Image.FORMAT_RGBF)
	sky.fill(Color(0.5, 1.0, 1.5))
	_check(camera.probe_at_zero(sky).is_equal_approx(Vector3(0.5, 1.0, 1.5)), "Uniform HDR sky")
	# Equal solid angles at the equator. Y20 weights the Z and X directions differently.
	sky.fill(Color.BLACK)
	sky.set_pixel(0, 8, Color.RED)
	sky.set_pixel(8, 8, Color.GREEN)
	var probe: Vector3 = camera.probe_at_zero(sky)
	_check(probe.y > probe.x and probe.x > 0.0 and probe.z == 0.0, "Zero-direction SH projection")
	var rotated: Vector3 = camera.probe_at_zero(sky, Basis(Vector3.UP, PI * 0.5))
	_check(rotated.x > rotated.y, "Rotated sky changes projected SH")
	var density := Vector3(0.7, 0.2, 0.1)
	_check(is_equal_approx(camera.environmental_multiplier(density, -6.0, 0.2, 1.0),
			exp(-0.1)), "Environmental light uses mean absorption and quarter depth")
	_check(camera.environmental_multiplier(density, 2.0, 0.2, 1.0) == 1.0
			and camera.environmental_multiplier(density, -6.0, 0.2, 0.0) == 1.0, "Dry or disabled lighting")
	var tiles := preload("res://scripts/environment/crest_mesh.gd").new()
	var all := tiles.build({"_Slices": 3, "_Resolution": 64, "_GeometryDownSampleFactor": 1})
	var eye := Vector3(0, -6, 0)
	var near := tiles.visible_mesh(eye, 4, Vector3.ZERO, 10)
	_check(tiles.culled > 0 and near != null and near.surface_get_array_index_len(0) > 6 * 32 * 32
			and near.surface_get_array_index_len(0) < all.surface_get_array_index_len(0), "Cull by closest tile point")
	_check(tiles.visible_mesh(eye, 4, Vector3.ZERO, INF) == all and tiles.culled == 0, "Restore water tiles")


func _check_contact_bindings(island: Dictionary) -> void:
	const Contacts := preload("res://scripts/environment/crest_contacts.gd")
	const Floating := preload("res://scripts/environment/crest_floating.gd")
	const Preview := preload("res://scripts/environment/crest_preview.gd")
	for source in [island.floating, island.align]:
		var settings := Floating.settings(source)
		_check(settings._MaximumBuoyancyForce == INF and source._MaximumBuoyancyForce == "Infinity",
				"Unbounded lift is numeric without changing imported data")
	var box := Floating.settings(island.floating_box)
	var layout := Floating.settings(island.floating).probe_layout as Floating.ProbeLayout
	var weight := 0.0
	for probe in island.floating._Probes:
		weight += probe._Weight
	var exact: bool = layout.weight == weight and layout.offsets.size() == island.floating._Probes.size()
	for i in island.floating._Probes.size():
		var probe: Dictionary = island.floating._Probes[i]
		var p: Dictionary = probe._Position
		exact = exact and layout.offsets[i] == Vector3(p.x / 5.0, p.y, -p.z / 12.0) \
				and layout.shares[i] == probe._Weight / weight
	_check(exact, "Precomputed probe positions and weights equal the original calculation")
	_check(box._MaximumBuoyancyForce == 100.0, "Preserve finite lift limits")
	var hull := RigidBody3D.new()
	var keys := {Preview.probe_key(hull, Floating.LENGTH_PROBE): true}
	for i in island.floating._Probes.size():
		keys[Preview.probe_key(hull, i)] = true
	for i in island.hull_inputs.size():
		keys[Contacts.hull_key(hull, i)] = true
	_check(keys.size() == 1 + island.floating._Probes.size() + island.hull_inputs.size(),
			"Independent length, buoyancy and interaction queries")
	hull.free()
	var contacts := Contacts.new()
	var slime := preload("res://scripts/slime/slime_controller.gd").new()
	contacts.track_player(slime, 0.0)
	slime.tree_exiting.disconnect(contacts._release_player)
	contacts.track_player(slime, 1.0)
	contacts.track_player(slime, 2.0)
	_check(slime.tree_exiting.get_connections().size() == 1 and contacts.level == 2.0,
			"Rebinding restores exactly one exit connection")
	slime.tree_exiting.emit()
	_check(contacts.target == null and not slime.tree_exiting.is_connected(contacts._release_player),
			"Exit releases the player")
	contacts.free()
	slime.free()


func _check_water_visibility() -> void:
	const Visibility := preload("res://scripts/environment/water_visibility.gd")
	var probe := Visibility.new()
	var frame := Engine.get_process_frames()
	probe._accept(Visibility.FAR_CM, 0)
	probe._accept(Visibility.FAR_CM, 0)
	_check(probe._cadence(frame) == Visibility.DISTANT_INTERVAL, "Two distant samples allow 30 Hz")
	probe._accept(Visibility.HIDDEN, 0)
	_check(probe._cadence(frame) == Visibility.DISTANT_INTERVAL, "Distance cannot confirm occlusion")
	probe._accept(Visibility.FAR_CM, 0)
	probe._accept(Visibility.HIDDEN, 0)
	_check(probe._cadence(frame) == Visibility.DISTANT_INTERVAL, "Interrupted occlusion restarts confirmation")
	probe._accept(Visibility.HIDDEN, 0)
	_check(probe._cadence(frame) == Visibility.HIDDEN_INTERVAL, "Consecutive hidden samples allow 1 Hz")
	probe._accept(Visibility.FAR_CM, 0)
	_check(probe._cadence(frame) == 1, "First distant sighting after occlusion publishes immediately")
	probe._accept(Visibility.HIDDEN, 0)
	probe._received = frame - 16
	probe._accept(Visibility.HIDDEN, 0)
	_check(probe._cadence(frame) == 1, "Expired depth sample cannot confirm occlusion")
	probe._accept(Visibility.HIDDEN, -1)
	_check(probe._cadence(frame) == 1, "Previous camera cannot confirm occlusion")


func _check_query_parity() -> void:
	const Preview := preload("res://scripts/environment/crest_preview.gd")
	var native := Preview.new()
	if not native._water_query:
		_check(OS.get_environment("SLIME_REQUIRE_NATIVE_WATER_QUERIES") != "1", "Native water queries available")
		return
	var reference := Preview.new()
	reference._water_query = null
	var near := Node3D.new()
	var far := RigidBody3D.new()
	var sound := Node3D.new()
	for preview in [reference, native]:
		preview._texel = 0.03125
		preview._max_slice = 6
		preview.sample_fields(near, Vector2(-3.7, 1.2), 0.25)
		preview.sample_fields(far, Vector2.LEFT, 0.01)
		preview.sample_fields(far, Vector2.ZERO, 0.1, 0)
		preview.mark_local(far, Preview.FAR_SECONDS)
		preview.sample_fields(near, Vector2.ONE, 8.0, 1)
		preview.sound_sample(sound, Vector2.RIGHT)
	var tick := 0
	for now in [0.11, 0.11001, 0.21, 0.43]:
		tick += 1
		native._time = now
		reference._time = now
		var a := reference._query_batch()
		var b := native._query_batch()
		var positions := reference._query_positions(a)
		_check(a.keys() == b.keys() and positions == native._query_positions(b) and a == b,
				"Native submission preserves probe order, slices and snapshots")
		var values := PackedFloat32Array()
		values.resize(positions.size() * (Simulation.NATIVE_BYTES >> 2))
		for i in values.size():
			values[i] = sin(i * 0.37 + tick) * 0.2
		var bytes := values.to_byte_array()
		native._readback_id = Preview.MAX_READBACKS
		native._receive(bytes, b, tick, 0, positions.size())
		_check(a == b, "Expired readback leaves the snapshot untouched")
		_check(native._decode_queries(bytes.slice(1), b, tick).is_empty()
				and native._decode_queries(bytes.slice(Simulation.NATIVE_BYTES), b, tick).is_empty()
				and a == b, "Reject partial or missing GPU records before decoding")
		var slow := reference._decode_queries(bytes, a, tick)
		var fast := native._decode_queries(bytes, b, tick)
		_check(slow == fast, "Native layers, normals and slopes match script")
		if tick == 4:
			reference._forget(near.get_instance_id())
			native._forget(near.get_instance_id())
		reference._accept(slow)
		native._accept(fast)
		_check(reference._samples == native._samples and reference.rejected == native.rejected,
				"Native velocities and stale result filtering match script")
	_check(native.rejected > 0 and native.local_observations == reference.local_observations,
			"Stale probe and remote cadence exercised")
	near.free()
	far.free()
	sound.free()


func _check_center_schedule() -> void:
	const Preview := preload("res://scripts/environment/crest_preview.gd")
	var preview := Preview.new()
	var first := RigidBody3D.new()
	var second := RigidBody3D.new()
	var near := Node3D.new()
	var a := first.get_instance_id()
	var b := second.get_instance_id()
	var n := near.get_instance_id()
	preview.sample_fields(first, Vector2.ZERO, 0.1)
	preview.sample_fields(first, Vector2.LEFT, 0.1, 0)
	preview.sample_fields(first, Vector2.RIGHT, 0.1, Preview.Floating.HULL_PROBE_BASE)
	preview.mark_local(first, Preview.FAR_SECONDS)
	preview._time = 0.05
	var initial := preview._query_batch()
	_check(initial.size() == 1 and initial[a].center_only, "Uncached remote gets one centre immediately")
	preview._samples[a] = initial[a]
	preview.sample_fields(second, Vector2.RIGHT, 0.1)
	preview.mark_local(second, Preview.FAR_SECONDS)
	preview._time = 0.15
	var next := preview._query_batch()
	_check(next.size() == 1 and next[b].center_only, "New owner does not refresh the cohort early")
	preview._samples[b] = next[b]
	preview.sample_fields(near, Vector2.ZERO, 0.1)
	preview._time = 0.23
	var mixed := preview._query_batch()
	_check(mixed.size() == 3 and mixed[a].center_only and mixed[b].center_only and not mixed[n].center_only,
			"Deferred deadline refreshes both centres alongside the detailed query")
	# Real readback order can interleave one-position and three-position owners.
	var batch := {a: mixed[a], n: mixed[n], b: mixed[b]}
	for key in batch:
		batch[key].time = preview._time
	var values := PackedFloat32Array()
	var stride := Simulation.NATIVE_BYTES >> 2
	values.resize(5 * stride)
	values[stride] = 2.0
	values[stride * 4] = 5.0
	preview._receive(values.to_byte_array(), batch, 1, 0, 5)
	_check(batch[a].normal == Vector3.UP and batch[a].slope == Vector2.ZERO
			and batch[n].after_animated.x == 2.0 and batch[n].normal == Vector3.UP
			and batch[b].after_animated.x == 5.0, "Mixed readback retains offsets and detailed normals")
	preview.mark_local(first, Preview.HIDDEN_SECONDS)
	preview._time = 1.99
	_check(not preview._query_batch().has(a), "Slow hidden centre waits two seconds")
	preview._time = 2.01
	_check(preview._query_batch().has(a), "Hidden centre refreshes at 0.5 Hz")
	var sound := Node3D.new()
	var listener := sound.get_instance_id()
	preview.sound_sample(sound, Vector2.ONE)
	_check(not preview._requests.has(listener), "Ambient probes never force a full simulation tick")
	preview._time = 2.11
	var ambient := preview._query_batch()
	_check(ambient[listener].center_only and ambient.has(n), "Sound adds one position after physical queries")
	preview._time = 2.14
	_check(not preview._query_batch().has(listener), "Sound waits for its next 100 ms sample")
	preview._samples[listener] = ambient[listener]
	_check(preview.sound_sample(sound, Vector2.RIGHT).is_empty(), "Relocation rejects previous point")
	preview._time = 2.6
	_check(not preview._query_batch().has(listener) and not preview._probes.has(listener),
			"Stopped sounds release observations")
	var full := Preview.new()
	full.sound_sample(sound, Vector2.ONE)
	for index in Preview.MAX_QUERY_OWNERS:
		full.sample_fields(near, Vector2.ZERO, 0.1, index)
	full._time = 0.1
	var busy := full._query_batch()
	_check(busy.size() == Preview.MAX_QUERY_OWNERS and not busy.has(listener),
			"Physical requests retain every slot in a full batch")
	sound.free()
	first.free()
	second.free()
	near.free()


func _check_queries() -> void:
	const Preview := preload("res://scripts/environment/crest_preview.gd")
	var preview := Preview.new()
	var owner := Node3D.new()
	var id := owner.get_instance_id()
	preview.sample_fields(owner, Vector2.ZERO, 0.2)
	var camera := Camera3D.new()
	_check(preview._live_probes(camera), "Unresolved remote probes require an immediate update")
	preview._samples[id] = {"DepthLod": Vector4(-3, 0, 0, 0), "AnimatedWavesLod": Vector4.ZERO,
			"position": Vector2.ZERO}
	_check(not preview._live_probes(camera), "Stationary dry probe may defer")
	var hidden := Preview.Visibility.HIDDEN_INTERVAL
	preview._deferred_time = 3.0 / 60
	_check(preview._can_defer(hidden, false, camera), "Hidden idle water can batch three frames")
	_check(not preview._can_defer(hidden, true, camera), "New hull wakes before its first readback")
	_check(not preview._can_defer(Preview.Visibility.DISTANT_INTERVAL, false, camera), "Distant physics deadline")
	preview._deferred_time = 1.0 / 60
	_check(preview._can_defer(Preview.Visibility.DISTANT_INTERVAL, false, camera), "Distant water batches two ticks")
	preview._deferred_time = 4.0 / 60
	_check(not preview._can_defer(hidden, false, camera), "Publish interval cannot extend the physics batch")
	preview._deferred_time = 0.0
	preview.sample_fields(owner, Vector2.RIGHT, 0.2)
	_check(preview._live_probes(camera), "A moving probe wakes immediately")
	preview.sample_fields(owner, Vector2.ZERO, 0.2)
	preview._samples[id].DepthLod.x = 0.25
	_check(preview._live_probes(camera), "An offscreen wet probe stays live")
	_check(not preview._can_defer(hidden, false, camera), "Occluded wet probe never waits for publication")
	var remote := RigidBody3D.new()
	preview.mark_local(remote)
	_check(not preview._can_defer(hidden, false, camera), "A second active owner keeps full rate")
	preview._requests[id].body = remote.get_instance_id()
	preview._deferred_time = 1.0 / 60
	_check(preview._can_defer(hidden, false, camera), "Passive remote water can use cached observations")
	preview._deferred_time = 2.0 / 60
	_check(not preview._can_defer(hidden, false, camera), "Refresh passive water after two ticks")
	_check(not preview._can_defer(1, false, camera), "Near water always refreshes")
	_check_center_schedule()
	_check_query_parity()
	preview._requests[id].body = id
	preview._time = 0.0
	preview._deferred_time = 0.0
	remote.free()
	preview._samples.erase(id)
	camera.free()
	var result: Dictionary = preview._requests[id].duplicate()
	result.merge({"time": 1.0, "FlowLod": Vector4.ZERO, "AnimatedWavesLod": Vector4(0, 0.2, 0, 0),
			"after_animated": Vector4.ZERO})
	preview._accept({id: result})
	_check(result.wave_velocity.is_zero_approx(), "First displacement has no prior velocity")
	var probe := {}
	var motion := {"time": 0.0, "flow_velocity": Vector3.RIGHT, "wave_velocity": Vector3.UP}
	for speed in [2.0, 1.0, 8.0]:
		motion.time += 1.0
		motion.wave_velocity = Vector3.UP * speed
		Preview.support_velocity(motion, probe)
	_check(Preview.support_velocity(motion, probe) == Vector3(1, 1, 0), "Filter before flow")
	_check(probe.velocities[1] == Vector3.UP, "Repeated sample advanced drag history")
	const Floating := preload("res://scripts/environment/crest_floating.gd")
	var box := {"_CenterToBottomOffset": -1.0, "_MaximumBuoyancyForce": 100.0,
			"_BuoyancyForceStrength": 10.0, "_Drag": {"x": 2.0, "y": 3.0, "z": 1.0}}
	var water := {"valid": true, "height": 0.4, "surface_velocity": Vector3.UP * 9,
			"support_height": 0.1, "support_velocity": Vector3.RIGHT}
	var force := Floating.slime_acceleration(box, water, Vector3.ZERO, 0.0, Vector3.ZERO)
	_check(force.is_equal_approx(Vector3(2, 13.31, 0)), "FloatingObject lift at 1.1 m depth with filtered flow")
	_check(Floating.slime_acceleration(box, water, Vector3.UP * 1.2, 0.0, Vector3.ZERO) == Vector3.ZERO,
			"No force above FloatingObject bottom offset")
	_check(Floating.slime_acceleration(box, water, Vector3.DOWN * 3.0, 0.0, Vector3.RIGHT) == Vector3.UP * 100,
			"Imported buoyancy cap and co-drift")
	var dive := Floating.slime_acceleration(box, water, Vector3.DOWN * 3.0, 0.0, Vector3.DOWN, 9.8)
	_check(dive.is_equal_approx(Vector3(2, 12.8, 0)), "Dive limits lift while retaining drag and current")
	result = result.duplicate()
	result.FlowLod.x = 2.0
	result.position = Vector2.RIGHT
	result.time += 0.1
	result.AnimatedWavesLod.y += 0.1
	var fields := {id: result}
	preview._accept(fields)
	_check(result.wave_velocity.is_equal_approx(Vector3.UP), "Consecutive displacement velocity")
	_check(result.surface_velocity.is_equal_approx(Vector3(2, 1, 0)), "Include flow once")
	var earlier := result.duplicate()
	earlier.time -= 0.1
	fields[id] = earlier
	preview._accept(fields)
	_check(preview.rejected == 1 and preview._samples[id].time == result.time, "Out of order")
	fields[id] = result
	preview.forget_body(owner)
	preview.sample_fields(owner, Vector2.ZERO, 0.2)
	preview._accept(fields)
	_check(preview._samples.is_empty() and preview.rejected == 2, "Delayed generation")
	owner.free()


func _check_surface_storage(profile: Dictionary) -> void:
	for spatial in [false, true]:
		var data := Data.new()
		_check(data.configure_island(profile), "Surface profile")
		data.layers[Data.SHADOW]._Enabled = int(spatial)
		data.layers[Data.CLIP]._Enabled = int(spatial)
		var sim := Simulation.new()
		# Exercise temporary bindings on the local device without sharing a live viewport.
		sim._shore_bytes = 65536
		if not sim.start(data):
			_check(false, "Surface setup")
			sim.close()
			return
		var textures := sim.create_surface()
		_check(textures.size() == 6, "Surface textures")
		for i in [1, 2, 3]:
			var format := sim._rd.texture_get_format(textures[i])
			var side: int = data.layers[Data.WAVES].size_px if spatial else 1
			_check(format.width == side and format.height == side and format.array_layers == data.slices,
					"Material storage %d" % i)
		var base := sim.buffer_bytes
		for cycle in 2:
			_check(sim._prepare_shore() and sim._prepare_shore(), "Acquire shoreline scratch")
			_check(sim.buffer_bytes == base + sim._shore_bytes, "Reuse shoreline scratch")
			var binding := sim._shore_set
			sim._release_shore()
			_check(sim.buffer_bytes == base and not sim._rd.uniform_set_is_valid(binding), "Release shoreline scratch")
		sim.close()


func _check_island_spectrum(profile: Dictionary) -> void:
	var settings := profile.duplicate(true)
	var points := PackedVector4Array([Vector4.ZERO, Vector4(1.25, 2.75, 0, 0)])
	for side in [32, 64, 128, 256, 512]:
		settings.shape._Resolution = side
		var data := Data.new()
		var sim := Simulation.new()
		if not data.configure_island(settings) or not sim.start(data):
			_check(false, "Island FFT setup %d" % side)
			sim.close()
			return
		_check(data.fft_texels() == 16 * side * (side + 15), "Packed FFT rows")
		_check(sim.submit(1.0 / 60, Vector2.ZERO, 4.0, points), "Island FFT submit")
		var fields := sim.fetch()
		_check(fields.size() == points.size() and sim.fft_dispatches == 2, "Island FFT readback")
		for sample in fields:
			var incident: Vector4 = sample.after_animated
			_check(incident.is_finite() and not incident.is_zero_approx(), "Missing wind waves %d" % side)
			_check(incident.is_equal_approx(sample.AnimatedWavesLod), "Wake pass repeated incident waves")
		sim.close()


func _check_wake_tiles(profile: Dictionary) -> void:
	var settings := profile.duplicate(true)
	settings.renderer._FlowLod._Enabled = 1
	settings.renderer._DepthLod._Enabled = 1
	var dense := GenericFields.new()
	var tiled := Simulation.new()
	for sim in [dense, tiled]:
		var data := Data.new()
		if not data.configure_island(settings) or not sim.start(data, 1, false, sim == tiled):
			_check(false, "Wake replay setup")
			dense.close()
			tiled.close()
			return
		sim.constants.DepthLod = Vector4(-2, 0, 0, 0)
		sim.constants.FlowLod = Vector4(1.25, -0.25, 0, 0)
	_check(dense._wake_tiles == 0 and tiled._wake_tiles == 9 * 48 * 48, "Wake tile layout")
	for key in [0, Data.DYNAMIC, Data.WAVES]:
		_check(tiled._field_pipelines.has(key), "Missing field pipeline %d" % key)
	var points := PackedVector4Array()
	for x in [-0.34, 0.0, 0.32, 0.35, 0.66, 0.68, 1.0, 20.0]:
		points.append(Vector4(x, 0, 0, 0))
	var pulse := [{"position": Vector3(0.32, 0, 0), "velocity": Vector3.DOWN * 2, "radius": 0.36}]
	var area := [{"layer": "DynamicWavesLod", "transform": Transform3D(Basis.IDENTITY, Vector3(20, 0, 0)),
			"value": Vector4(1, 0, 0, 0)}]
	var broad := [{"layer": "DynamicWavesLod", "transform": Transform3D.IDENTITY.scaled(Vector3.ONE * 8192),
			"value": Vector4(0.02, 0, 0, 0)}]
	for tick in 40:
		var zoomed := tick >= 12 and tick < 22
		var center := Vector2(4.25, -0.5) if zoomed else Vector2.ZERO
		var sources := pulse if tick in [1, 2, 32] else []
		for sim in [dense, tiled]:
			sim.set_inputs(area if tick == 5 else (broad if tick == 21 else []))
			_check(sim.submit(1.0 / 30 if tick == 12 else 1.0 / 60, center,
					8.0 if zoomed else 4.0, points, sources), "Wake replay submit")
		var reference := dense.fetch()
		var actual := tiled.fetch()
		if reference.size() != points.size() or actual.size() != points.size():
			_check(false, "Wake replay readback")
			break
		for i in points.size():
			for key in ["DepthLod", "DynamicWavesLod", "AnimatedWavesLod", "after_animated", "FoamLod"]:
				var value: Vector4 = actual[i][key]
				_check(value.is_equal_approx(reference[i][key]), "%s at tick %d point %d" % [key, tick, i])
		if tick == 5:
			_check(absf(actual.back().DynamicWavesLod.y) > 0, "Distant input wakes a quiet tile")
		if tick == 10:
			_check(absf(actual[4].DynamicWavesLod.x) > 0, "Propagation beyond the source tile")
		if tick in [21, 22]:
			_check((tiled._before[363 + Data.DYNAMIC].z == 0) == (tick == 21), "Dense source transition")
	dense.close()
	tiled.close()


func _check_foam_schedule(profile: Dictionary) -> void:
	# Identical wake tiling. Seed a nonzero field, then alternate held and
	# advancing frames, including a grid move and an explicit override.
	var reference := Simulation.new()
	var scheduled := Simulation.new()
	reference.schedule_foam = false
	var points := PackedVector4Array([Vector4.ZERO, Vector4(1, 0, 0, 0), Vector4(20, 0, 0, 0)])
	for sim in [reference, scheduled]:
		var data := Data.new()
		if not data.configure_island(profile) or not sim.start(data):
			_check(false, "Foam schedule setup")
			reference.close()
			scheduled.close()
			return
	for tick in 12:
		var center := Vector2.ZERO if tick < 6 else Vector2(4, 0)
		for sim in [reference, scheduled]:
			sim.constants.FoamLod = Vector4(0, 0.75, 0, 0) if tick in [0, 8] else Vector4.ZERO
			_check(sim.submit(1.0 / 60, center, 4.0, points), "Foam schedule submit")
		var expected := reference.fetch()
		var actual := scheduled.fetch()
		if expected.size() != points.size() or actual.size() != points.size():
			_check(false, "Foam schedule readback")
			break
		_check(expected[0].FoamLod.x > 0.0, "Foam replay must exercise nonzero history")
		for i in points.size():
			var foam: Vector4 = actual[i].FoamLod
			_check(foam.is_equal_approx(expected[i].FoamLod), "Foam schedule tick %d point %d" % [tick, i])
	reference.close()
	scheduled.close()


func _check_quiet(profile: Dictionary) -> void:
	for cycle in 3:
		var data := Data.new()
		_check(data.configure_island(profile, true), "Quiet setup")
		_check(data.history_texels == 9 * 384 * 384, "Dynamic wave history")
		var sim := Simulation.new()
		if not sim.start(data):
			_check(false, "Quiet GPU setup")
			sim.close()
			return
		sim.constants.DepthLod = Vector4(-2, 2, 0, 0)
		var query := PackedVector4Array([Vector4(0.25, 0, 0, 0)])
		var sphere := [{"position": Vector3.ZERO, "radius": 0.36, "velocity": Vector3(1, -1, 0)}]
		var peak := 0.0
		for frame in 8:
			_check(sim.submit(1.0 / 60, Vector2.ZERO, 4.0, query, sphere if frame in [1, 2] else []), "Quiet submit")
			var fields := sim.fetch()
			if fields.size() != 1:
				_check(false, "Quiet readback")
				break
			var height: float = fields[0].AnimatedWavesLod.y
			if frame == 0:
				_check(is_zero_approx(height), "Quiet at rest")
			peak = maxf(peak, absf(height))
		print("QUIET peak=", peak, " fft=", sim.fft_dispatches, " buffer_bytes=", sim.buffer_bytes)
		_check(peak > 0 and sim.fft_dispatches == 0, "Quiet interaction")
		sim.close()
		_check(sim.buffer_bytes == 0 and sim._buffers.is_empty(), "Buffer retirement")
