extends RefCounted

## Shared Crest renderer for the game profile and explicit reference previews.
signal wind_changed

const Data := preload("res://scripts/environment/crest_data.gd")
const Floating := preload("res://scripts/environment/crest_floating.gd")
const Solver := preload("res://scripts/environment/crest_simulation.gd")
const WAKES := "Samples~/Wakes/Prefabs/Wakes_Scene.prefab"
const STORM := "Samples~/Storm/Prefabs/Storm_Scene.prefab"
const STORM_WAVES := "Storm (FFT + swell)"
const MAX_QUERY_OWNERS := 1024 # Query.cs k_MaximumGUIDs
const MAX_READBACKS := 7 # Query.cs k_MaximumRequests
const REGISTRATION_FRAMES := 10 # Query.cs SegmentRegistrarRingBuffer.AcquireNew
const Visibility := preload("res://scripts/environment/water_visibility.gd")
const MAX_IDLE_SECONDS := 1.0 / 15.0
const REMOTE_SECONDS := 1.0 / 30.0
const FAR_SECONDS := 0.2
const HIDDEN_SECONDS := 2.0
var base_scale := 4.0
var sample_name := "Island"
var wind_override := false
var _island_wind := Vector2(10, 0)
var package_hash := ""
var example_guid := ""
var region_offset := Vector3.ZERO
var regions: Node3D
const Emitter := preload("res://scripts/environment/crest_foam_emitter.gd")
var has_emitter := false
var view_center := Vector2.ZERO
var beach_center := Vector2.ZERO
var volume_absorption := Vector3.ZERO
var enable_island_shadows := false
var shadow_view := PackedVector4Array()
var area_inputs: Array = []
var source_inputs: Array = []
var enabled_layers: Array[String] = []
var _default_spectrum := "Wakes_Waves"
var has_fft := false
var waterline := preload("res://scripts/environment/crest_waterline.gd").new()
var displacement := Texture2DArrayRD.new()
var absorption := Texture2DArrayRD.new()
var scattering := Texture2DArrayRD.new()
var flow := Texture2DArrayRD.new()
var albedo := Texture2DArrayRD.new()
var visibility: SubViewport
var foam_map := Texture2DArrayRD.new()
var _shallow_state := Texture2DRD.new()
var swash_history := Texture2DArrayRD.new()
var renderer: Dictionary
var _height := 0.0
var _last_eye := Vector3.INF
var _teleport := 0.0
var _altitude := 0.0
var _far_normals := 1.0
var reported_displacement := Vector2.ZERO
var _wave_resolution := 0
var _foam_frequency := 0.0
var ready := false
var _sim := Solver.new()
var _requests := {}
var _water_query: RefCounted = _query_backend()
var _sound_points := {}
var floating: Dictionary = {}
var floating_box: Dictionary = {}
var wakes := {}
var hull_inputs := []
var align_inputs := []
var align: Dictionary = {}
var reflection: Dictionary
var volume: Dictionary
var meniscus: Dictionary
var properties: Dictionary
var spectra := {}
var storm := Data.new()
var gravity: float
var selected := "Wakes_Waves"
var _material: ShaderMaterial
var _closed := false
var _last_position := Vector3.ZERO
var _last_id := 0
var _samples := {}
var _probes := {}
var _generation := 0
var _readback_id := 0
var rejected := 0
var dropped := 0
var _time := 0.0
var _deferred_time := 0.0
var _since_publish := 0.0
var published_frames := 0
var simulation_frames := 0
var _local_bodies := {}
var _last_batch_time := 0.0
var local_batches := 0
var local_observations := 0
var _dry_player := 0
var _texel := 0.0
var _max_slice := 0
var original: Dictionary
var tuning: Dictionary


func forget_body(body: Node3D) -> void:
	var owner := body.get_instance_id()
	_local_bodies.erase(owner)
	for id in _probes.keys():
		if _probes[id].body == owner:
			_forget(id)
	if owner == _last_id:
		_last_id = 0


func _forget(id: Variant) -> void:
	_sound_points.erase(id)
	_probes.erase(id)
	_samples.erase(id)
	_requests.erase(id)


static func probe_key(owner: Node3D, probe: int) -> Vector2i:
	return Vector2i(owner.get_instance_id() & 0x7fffffff, probe)


func player_support_velocity(owner: Node3D, probe: int, result: Dictionary, incident: bool) -> Vector3:
	return support_velocity(result, _probes[probe_key(owner, probe)], incident)


static func support_velocity(result: Dictionary, state: Dictionary, incident := false) -> Vector3:
	# FloatingObject.cs 252–267. Advance only once per accepted sample.
	if state.get("support_time", -1.0) != result.time:
		var wave: Vector3 = result.incident_velocity if incident else result.wave_velocity
		var selected := wave
		var history: PackedVector3Array = state.get("velocities", PackedVector3Array([Vector3.ZERO, Vector3.ZERO]))
		for previous in history:
			if previous.length_squared() < selected.length_squared():
				selected = previous
		state.velocities = PackedVector3Array([wave, history[0]])
		state.support_time = result.time
		state.support_velocity = selected + result.flow_velocity
	return state.support_velocity


func sample_fields(owner: Node3D, position: Vector2, radius: float, probe := -1) -> Dictionary:
	var body := owner.get_instance_id()
	var id = body if probe < 0 else probe_key(owner, probe)
	# Batches copy requests before handing them to the render thread. Refresh
	# the registration in place for the same owner, including sleeping pickups.
	var current: Variant = _requests.get(id)
	if current != null and current.body == body:
		var request: Dictionary = current
		request.position = position
		request.width = radius
		request.frame = Engine.get_process_frames()
		return _samples.get(id, {})
	if current == null and _requests.size() >= MAX_QUERY_OWNERS:
		dropped += 1
		return {}
	if not _probes.has(id) or _probes[id].body != body:
		_forget(id)
		_generation += 1
		_probes[id] = {"body": body, "generation": _generation}
	_requests[id] = {"position": position, "width": radius, "body": body, "probe": probe,
			"frame": Engine.get_process_frames(), "generation": _probes[id].generation}
	return _samples.get(id, {})


## Passive mono sound sources need one height each, never a normal or urgent tick.
func sound_sample(owner: Node3D, at: Vector2) -> Dictionary:
	var id := owner.get_instance_id()
	if not at.is_finite():
		if _sound_points.has(id):
			_forget(id)
		return {}
	if not _sound_points.has(id) or _sound_points[id].position != at:
		_forget(id)
		_generation += 1
		_probes[id] = {"body": id, "generation": _generation}
		_sound_points[id] = {"position": at, "body": id, "width": 0.12, "probe": -1,
				"generation": _generation, "center_only": true}
	_sound_points[id].expires = _time + 0.35
	var sample: Dictionary = _samples.get(id, {})
	return sample if not sample.is_empty() and _time - sample.time <= 0.3 else {}


static func _rgba(value: Dictionary) -> Color:
	return Color(value.r, value.g, value.b, value.get("a", 1.0))


func _load_reference(data: Data, source: Dictionary) -> void:
	# Wakes overrides heading and turbulence on ShapeFFT, but inherits speed.
	for id in source.assets:
		var asset: Dictionary = source.assets[id]
		var path: String = source.paths[id]
		if asset["class"] == "WaveSpectrum" and not ("Gerstner" in path or "Trochoidal" in path):
			spectra[path.get_file().get_basename()] = asset.settings
	if not storm.configure(source, STORM) or storm.swell_waves.size() <= 14:
		push_error("Crest Storm wave sources are missing.")
	if has_fft:
		if data.shape._Spectrum.has("guid"):
			_default_spectrum = str(source.paths[data.shape._Spectrum.guid]).get_file().get_basename()
		else:
			_default_spectrum = "Wind Waves"
			spectra[_default_spectrum] = data.spectrum
	else:
		_default_spectrum = ""
	if sample_name != "Island":
		for item in data.records:
			if item["class"] == "SphereWaterInteraction" and item.enabled and item.get("active", true):
				wakes[item.name] = item.settings
	for item in source.components[source.paths.find_key(WAKES)]:
		if item["class"] == "SphereWaterInteraction" and item.enabled and item.get("active", true):
			if not item.has("name"):
				push_error("Reimport Crest to resolve interaction transforms.")
				return
			wakes[item.name] = item.settings
	if wakes.is_empty():
		return
	for item in source.components[source.paths.find_key("Samples~/Boats/Prefabs/Boats_Probes.prefab")]:
		if item["class"] == "FloatingObject":
			floating = Floating.settings(item.settings)
		elif item["class"] == "SphereWaterInteraction" and item.enabled and item.active:
			hull_inputs.append(item)
	for item in source.components[source.paths.find_key("Samples~/Boats/Prefabs/Boats_AlignNormal.prefab")]:
		if item["class"] == "FloatingObject":
			align = Floating.settings(item.settings)
		elif item["class"] == "SphereWaterInteraction" and item.enabled and item.active:
			align_inputs.append(item)
	for item in source.components[source.paths.find_key("Samples~/Examples/Prefabs/Examples_FloatingBox.prefab")]:
		if item["class"] == "FloatingObject":
			floating_box = Floating.settings(item.settings)


func init_tuning(data: Data, source: Dictionary) -> void:
	gravity = data.gravity
	has_fft = not data.shape.is_empty()
	if sample_name == "Island":
		_default_spectrum = source.selected
		spectra = source.spectra.duplicate(true)
		var preset: Dictionary = source.storm
		for key in [preset.selected, preset.swell_id]:
			if not spectra.has(key):
				push_error("Missing island spectrum " + str(key))
				return
		storm.renderer = preset.renderer
		storm.shape = preset.shape
		storm.spectrum = spectra[preset.selected]
		storm.swell = preset.swell
		storm.swell_spectrum = spectra[preset.swell_id]
		spectra.erase(preset.swell_id)
		wakes = source.wakes
		floating = Floating.settings(source.floating)
		align = Floating.settings(source.align)
		hull_inputs = source.hull_inputs
		align_inputs = source.align_inputs
		floating_box = Floating.settings(source.floating_box)
	else:
		_load_reference(data, source)
	original = {
		"storm": has_fft and not data.swell.is_empty() and data.swell._Mode == 5,
		"advanced": bool(data.shape.get("_ApplyAdvancedSpectrumControls", false)),
		"spectrum": data.spectrum.duplicate(true),
		"speed": data.shape._WindSpeed if data.shape.get("_OverrideGlobalWindSpeed", false) else data.renderer._WindSpeed,
		"heading": data.shape._WaveDirectionHeadingAngle if data.shape.get("_OverrideGlobalWindDirection", false) else data.renderer._WindDirection,
		"turbulence": data.shape._WindTurbulence if data.shape.get("_OverrideGlobalWindTurbulence", false) else data.renderer._WindTurbulence,
		"alignment": data.shape.get("_WindAlignment", 0.0),
		"camera": {"meniscus": float(meniscus.enabled), "radius": meniscus._Crest_Radius,
			"refraction": meniscus._Crest_RefractionStrength, "mirror": float(bool(reflection._Enabled) and bool(properties._Crest_PlanarReflectionsEnabled)), "side": float(reflection._Mode),
			"environment": float(data.renderer._Underwater.get("_EnvironmentalLightingEnable", 0)),
			"weight": float(data.renderer._Underwater.get("_EnvironmentalLightingWeight", 1)),
			"culling": float(data.renderer._Underwater.get("_EnableChunkCulling", 1)),
			"limit": float(data.renderer._Underwater.get("_CullLimit", 0.001)),
			"volume": float(volume.enabled), "glow": float(properties._Crest_FoamBioluminescenceEnabled)},
		"foam": data.layers[Data.FOAM].settings.duplicate(true),
		"dynamic": data.layers[Data.DYNAMIC].settings.duplicate(true),
		"interaction": {},
		"optics": {},
		"lift": {},
		"fields": {"level": 0.0, "flow_x": 0.0, "flow_z": 0.0, "clip": 0.0,
			"paint": Color(1, 1, 1, 0), "shore": data.layers[6]._ShorelineColorSource,
			"distance": data.layers[6]._ShorelineColorMaximumDistance,
			"falloff": data.layers[6]._ShorelineColorFalloff,
			"absorption": _rgba(properties._Crest_AbsorptionColor),
			"scattering": _rgba(properties._Crest_Scattering),
			"shore_absorption": _rgba(data.layers[6]._ShorelineColor),
			"shore_scattering": _rgba(data.layers[7]._ShorelineColor)},
		"shadow": {"_JitterDiameterSoft": data.layers[10]._JitterDiameterSoft,
			"_JitterDiameterHard": data.layers[10]._JitterDiameterHard,
			"_CurrentFrameWeightSoft": data.layers[10]._CurrentFrameWeightSoft,
			"_CurrentFrameWeightHard": data.layers[10]._CurrentFrameWeightHard,
			"_DynamicSoftShadows": data.layers[10]._DynamicSoftShadows},
	}
	if wakes.is_empty() or floating.is_empty() or align.is_empty() or floating_box.is_empty():
		push_error("Missing Crest contact settings for " + sample_name)
		return
	if sample_name == "Island":
		original.interaction = wakes[source.player_interaction].duplicate(true)
	else:
		original.interaction = wakes.values()[0].duplicate(true)
	original.lift = {"model": 0.0, "torque": align._BuoyancyTorqueStrength, "angular_drag": align._AngularDrag,
			"downhill": align._AccelerateDownhill, "normal_lift": align._BuoyancyForceStrength,
			"probes": floating._BuoyancyForceStrength, "box": floating_box._BuoyancyForceStrength,
			"drag_x": floating._Drag.x, "drag_y": floating._Drag.y, "drag_z": floating._Drag.z}
	for key in ["_Crest_NormalMapStrength", "_Crest_Smoothness", "_Crest_SmoothnessFar", "_Crest_Fresnel",
			"_Crest_Anisotropy", "_Crest_RefractiveIndexOfWater", "_Crest_RefractionStrength",
			"_Crest_TotalInternalReflectionIntensity", "_Crest_CausticsStrength", "_Crest_FoamScale",
			"_Crest_SSSEnabled", "_Crest_SSSPinchMinimum", "_Crest_SSSPinchMaximum", "_Crest_SSSIntensity",
			"_Crest_SSSPinchFalloff", "_Crest_SSSDirectionalFalloff", "_Crest_DirectTerm", "_Crest_AmbientTerm",
			"_Crest_FoamNormalStrength", "_Crest_Occlusion", "_Crest_OcclusionUnderwater",
			"_Crest_FoamFeather", "_Crest_FoamBioluminescenceIntensity"]:
		original.optics[key] = properties[key]
	reset_tuning()


## Replace the ordered set of uniform area inputs and clip primitives.
func set_inputs(items: Array) -> bool:
	if items.size() + source_inputs.size() > Solver.MAX_INPUTS:
		return false
	var ordered := items.duplicate(true)
	for item in ordered:
		if not item is Dictionary or not item.get("transform") is Transform3D:
			return false
		var pose: Transform3D = item.transform
		if not pose.is_finite() or is_zero_approx(pose.basis.determinant()):
			return false
		if item.get("layer") == "ClipLod":
			if item.get("_Primitive", 3) not in [0, 3, 5]:
				return false
		elif item.get("layer") not in ["FlowLod", "LevelLod", "FoamLod", "AbsorptionLod",
				"ScatteringLod", "ShadowLod", "AlbedoLod"] or not item.get("value") is Vector4:
			return false
		if not item.get("value", Vector4.ZERO) is Vector4 or not item.get("value", Vector4.ZERO).is_finite():
			return false
		for key in ["_Queue", "_Weight", "_FeatherWidth", "_Blend"]:
			var scalar = item.get(key, 0)
			if not (scalar is float or scalar is int) or not is_finite(scalar):
				return false
		if item.get("_Blend", 0) not in [0, 1, 2, 3, 4]:
			return false
	area_inputs = items.duplicate(true)
	_update_albedo()
	ordered.append_array(source_inputs.duplicate(true))
	ordered.sort_custom(func(a, b): return a.get("_Queue", 0) < b.get("_Queue", 0))
	RenderingServer.call_on_render_thread(_sim.set_inputs.bind(ordered))
	return true


func _update_albedo() -> void:
	var painted := (area_inputs + source_inputs).any(func(item: Dictionary): return item.layer == "AlbedoLod")
	_material.set_shader_parameter("_Crest_AlbedoEnabled",
			properties._Crest_AlbedoEnabled or tuning.fields.paint.a > 0 or painted)


func select_spectrum(id: String) -> void:
	if id != STORM_WAVES and not spectra.has(id):
		push_error("Missing Crest spectrum " + id)
		return
	selected = id
	tuning.storm = id == STORM_WAVES
	if tuning.storm:
		wind_override = true
		tuning.speed = storm.renderer._WindSpeed
		tuning.heading = storm.renderer._WindDirection
		tuning.turbulence = storm.shape._WindTurbulence
		tuning.alignment = storm.shape._WindAlignment
		tuning.advanced = bool(storm.shape._ApplyAdvancedSpectrumControls)
		tuning.spectrum = storm.spectrum.duplicate(true)
	else:
		tuning.spectrum = spectra[id].duplicate(true)
	apply_tuning()


func set_spectrum_model(model: int) -> void:
	var spectrum: Dictionary = tuning.spectrum
	spectrum._Model = model
	if model == 1 and gravity > 0:
		# WaveSpectrum.ApplyPiersonMoskowitzSpectrum. Wind is evaluated by FFTSpectrum.
		for i in 14:
			var wavelength := 0.0625 * (1 << i)
			var omega := sqrt(gravity * TAU / wavelength)
			var power := 0.0081 * gravity * gravity / pow(omega, 5)
			spectrum._PowerLogarithmicScales[i] = log(maxf(1e-8, power)) / log(10.0)
	apply_tuning()


func follows_weather() -> bool:
	return sample_name == "Island" and not wind_override


func receive_wind(speed_kmh: float, heading: float) -> void:
	_island_wind = Vector2(speed_kmh, wrapf(heading, -180, 180))
	if not follows_weather() or not ready or not has_fft:
		return
	if is_equal_approx(tuning.speed, _island_wind.x) and is_equal_approx(tuning.heading, _island_wind.y):
		return
	tuning.speed = _island_wind.x
	tuning.heading = _island_wind.y
	wind_changed.emit()
	# Update only the FFT inputs. Preserve authored swell, contacts and field history.
	RenderingServer.call_on_render_thread(_update_wind.bind(_island_wind))


func _update_wind(value: Vector2) -> void:
	if not _sim.config or _sim.config.shape.is_empty():
		return
	var data: Data = _sim.config
	data.renderer._WindSpeed = value.x
	data.renderer._WindDirection = value.y
	data.shape._WindSpeed = value.x
	data.shape._WaveDirectionHeadingAngle = value.y
	set_deferred("reported_displacement", data.reported_displacement())


func follow_weather() -> void:
	wind_override = false
	receive_wind(_island_wind.x, _island_wind.y)


func reset_tuning() -> void:
	wind_override = false
	selected = STORM_WAVES if original.storm else _default_spectrum
	for key in original:
		if key in ["spectrum", "storm", "advanced", "speed", "heading", "turbulence", "alignment"] or not tuning.has(key):
			tuning[key] = original[key].duplicate(true) if original[key] is Dictionary else original[key]
	if ready:
		apply_tuning()


# WaterRenderer.LateUpdatePosition, LateUpdateViewerHeight and LateUpdateScale.
func follow_view(camera: Camera3D, delta: float, level: float) -> float:
	var eye := camera.global_position
	var at := Vector2(eye.x, eye.z)
	var sample := sample_fields(camera, at, 0.04, 0)
	var surface: float = level + tuning.fields.level
	if not sample.is_empty() and sample.ClipLod.x < 0.5:
		surface = level + sample.AnimatedWavesLod.y
	view_center = at
	if renderer.get("_CenterOfDetailDisplacementCorrection", true):
		var shift := sample_fields(camera, at, 0.5, 1)
		if not shift.is_empty() and shift.ClipLod.x < 0.5:
			view_center -= Vector2(shift.AnimatedWavesLod.x, shift.AnimatedWavesLod.z)
	var period: float = 4.0 * base_scale / renderer._Resolution
	var offset := view_center - (view_center / period).round() * period
	for axis in 2:
		if absf(offset[axis]) < 0.1 * period:
			view_center[axis] += 0.002 if offset[axis] >= 0.0 else -0.002

	var height := eye.y - surface
	var terrain: bool = renderer.get("_SampleTerrainHeightForScale", true)
	_teleport -= delta
	if _last_eye.distance_to(eye) > renderer._TeleportThreshold:
		_teleport = 1.0
	_last_eye = eye
	var smooth: bool = renderer.get("_ForceScaleChangeSmoothing", false) or (enabled_layers.has("LevelLod") and not terrain)
	_height = lerpf(_height, height, 0.01 if smooth and _teleport <= 0.0 else 1.0)
	_update_scale(_height)
	_material.set_shader_parameter("crest_view_depth", surface - eye.y)
	return surface


## A wet landing already has submitted cascades centred on the support probe.
## A dry landing can position the display without registering any probes.
func prepare_grid(eye: Vector3, surface: float) -> void:
	if simulation_frames == 0:
		view_center = Vector2(eye.x, eye.z)
		_update_scale(eye.y - surface)
	_material.set_shader_parameter("crest_view_depth", surface - eye.y)
	publish_grid()


func _update_scale(height: float) -> void:
	var maximum := reported_displacement.y
	var distance := absf(height + maximum * float(renderer.get("_DropDetailHeightBasedOnWaves", 0.2)))
	var upper := INF if str(renderer._ScaleRange.y) == "Infinity" else float(renderer._ScaleRange.y)
	var power := log(clampf(distance - 4.0, renderer._ScaleRange.x, 1.99 * upper)) / log(2.0)
	base_scale = pow(2.0, floorf(power))
	_altitude = power - floorf(power) if base_scale < upper * 0.99 else 0.0
	_texel = 4.0 * base_scale / _wave_resolution
	_far_normals = power - floorf(power) if base_scale > renderer._ScaleRange.x * 1.01 else 1.0


# Sampling and physics track the live eye. Only move the display grid when
# its matching cascades are submitted to the shared textures.
func publish_grid() -> void:
	_material.set_shader_parameter("crest_center", view_center)
	_material.set_shader_parameter("crest_base_scale", base_scale)
	_material.set_shader_parameter("crest_mesh_alpha", _altitude)
	_material.set_shader_parameter("crest_far_normals", _far_normals)


func set_shallow_foam_gain(value: float) -> void:
	RenderingServer.call_on_render_thread(_sim.set.bind("shallow_foam_gain", value))


func set_shallow_shore_share(value: float) -> void:
	_material.set_shader_parameter("shallow_shore_share", value)
	RenderingServer.call_on_render_thread(_sim.set.bind("shallow_shore_share", value))


func _shoreline_foam() -> void:
	# FoamLod.SetMaterialRenderingParameters supplies the outer transition.
	var settings: Dictionary = tuning.foam
	var blend: bool = enabled_layers.has("FoamLod") and settings.get("_ShorelineFoamEnabled", true) \
			and not properties.get("_Crest_ShorelineFoam", false)
	_material.set_shader_parameter("_Crest_ShorelineFoamBlend", blend)
	_material.set_shader_parameter("_Crest_ShorelineFoam", blend or properties.get("_Crest_ShorelineFoam", false))
	if blend:
		var duration := maxf(1.0 / _foam_frequency, 1.0 / maxf(settings._FoamFadeRate, 0.000001))
		_material.set_shader_parameter("_Crest_ShorelineFoamMaxDepth", settings._ShorelineFoamMaximumDepth)
		_material.set_shader_parameter("_Crest_ShorelineFoamStrength", settings._ShorelineFoamStrength * duration)
	else:
		for key in ["_Crest_ShorelineFoamMaxDepth", "_Crest_ShorelineFoamStrength"]:
			_material.set_shader_parameter(key, properties.get(key))


# UnderwaterRenderer.cs computes one extinction sphere per material.
func _update_extinction_length() -> void:
	var color: Color = tuning.fields.absorption
	var absorption: Vector4
	if color == original.fields.absorption and properties.has("_Crest_Absorption"):
		var a: Dictionary = properties._Crest_Absorption
		absorption = Vector4(a.r, a.g, a.b, 0.0)
	else:
		absorption = _sim._color({"r": color.r, "g": color.g, "b": color.b, "a": color.a}, true)
	var scatter: Color = tuning.fields.scattering.srgb_to_linear()
	volume_absorption = Vector3(absorption.x, absorption.y, absorption.z) * float(volume._Crest_ExtinctionMultiplier)
	var density := minf(absorption.x + scatter.r, minf(absorption.y + scatter.g, absorption.z + scatter.b))
	var length_m := -log(0.000001) / maxf(0.0001, density * float(volume._Crest_ExtinctionMultiplier))
	_material.set_shader_parameter("crest_extinction_length", length_m)


func apply_tuning() -> void:
	_update_extinction_length()
	_shoreline_foam()
	align._BuoyancyTorqueStrength = tuning.lift.torque
	align._AngularDrag = tuning.lift.angular_drag
	align._AccelerateDownhill = tuning.lift.downhill
	align._BuoyancyForceStrength = tuning.lift.normal_lift
	_update_albedo()
	floating._BuoyancyForceStrength = tuning.lift.probes
	floating_box._BuoyancyForceStrength = tuning.lift.box
	floating._Drag = {"x": tuning.lift.drag_x, "y": tuning.lift.drag_y, "z": tuning.lift.drag_z}
	for key in tuning.optics:
		var value = tuning.optics[key]
		_material.set_shader_parameter(key, bool(value) if key == "_Crest_SSSEnabled" else value)
	RenderingServer.call_on_render_thread(_update_fields.bind(tuning.duplicate(true)))


func _update_fields(values: Dictionary) -> void:
	if _sim.config:
		set_fields(_sim.config, values)
		set_deferred("reported_displacement", _sim.config.reported_displacement())


func set_fields(data: Data, values: Dictionary) -> void:
	if values.storm and data.source_path == Data.ISLAND_PATH:
		if data.swell_waves.is_empty():
			data.swell = storm.swell
			data.swell_spectrum = storm.swell_spectrum
			data.generate_swell(storm.renderer._WindSpeed, storm.renderer._WindDirection)
	elif values.storm:
		if data.swell_waves.is_empty() or data.renderer._WindSpeed != values.speed \
				or data.shape._WaveDirectionHeadingAngle != values.heading:
			data.swell = storm.swell
			data.swell_spectrum = storm.swell_spectrum
			data.generate_swell(values.speed, values.heading)
	elif data.swell.get("_Mode") != 3 and not data.shape.is_empty():
		data.swell_waves.clear()
	if not data.shape.is_empty():
		data.spectrum = values.spectrum
		data.shape._ApplyAdvancedSpectrumControls = values.advanced
		data.renderer._WindSpeed = values.speed
		data.renderer._WindDirection = values.heading
		data.renderer._WindTurbulence = values.turbulence
		data.shape._WindSpeed = values.speed
		data.shape._WaveDirectionHeadingAngle = values.heading
		data.shape._WindTurbulence = values.turbulence
		data.shape._WindAlignment = values.alignment
	data.layers[Data.FOAM].settings = values.foam
	data.layers[Data.DYNAMIC].settings = values.dynamic
	data.layers[Data.SHADOW].merge(values.shadow, true)
	var fields: Dictionary = values.fields
	_sim.constants.FlowLod = Vector4(fields.flow_x, fields.flow_z, 0, 0)
	_sim.constants.LevelLod = Vector4(fields.level, 0, 0, 0)
	_sim.constants.ClipLod = Vector4(fields.clip, 0, 0, 0)
	var paint: Color = fields.paint.srgb_to_linear()
	_sim.constants.AlbedoLod = Vector4(paint.r, paint.g, paint.b, paint.a)
	for i in [6, 7]:
		var key := "absorption" if i == 6 else "scattering"
		var water: Color = fields[key]
		var shore: Color = fields["shore_" + key]
		var layer: String = Data.ORDER[i]
		if water == original.fields[key]:
			_sim.constants.erase(layer)
		else:
			_sim.constants[layer] = _sim._color({"r": water.r, "g": water.g, "b": water.b, "a": water.a}, i == 6)
		data.layers[i]._ShorelineColor = {"r": shore.r, "g": shore.g, "b": shore.b, "a": shore.a}
		data.layers[i]._ShorelineColorSource = int(fields.shore)
		data.layers[i]._ShorelineColorMaximumDistance = fields.distance
		data.layers[i]._ShorelineColorFalloff = fields.falloff


func start(surface: ShaderMaterial, host: Node) -> void:
	_material = surface
	if surface.shader.get_shader_uniform_list().is_empty():
		push_error("Crest surface shader failed to compile.")
		return
	var data := Data.new()
	regions = host.get_node_or_null("../../OceanRegions")
	if "shallow_shore_share" in host:
		set_shallow_shore_share(host.shallow_shore_share)
		set_shallow_foam_gain(host.shallow_foam_gain)
	if regions:
		var river: Node3D = regions.river
		_sim.river = host.river
		var center := Vector2(river.global_position.x, river.global_position.z)
		_sim.reach = {"center": center, "width": river.WIDTH, "pixels": river.pixels, "levels": river.levels}
		_sim.beds.assign(regions.beds)
	if "valley_bed" in host and not host.valley_bed.is_empty():
		# First descriptor is the continuous watershed, including in F7 with
		# no independent river simulation or sample districts.
		_sim.beds.push_front(host.valley_bed)
	var island := sample_name == "Island" and example_guid.is_empty()
	var settings := Data.ISLAND_PATH if island else Data.DEFAULT_PATH
	if not FileAccess.file_exists(settings):
		push_error("Missing Crest configuration " + settings)
		return
	var source = regions.source if regions and not island else JSON.parse_string(FileAccess.get_file_as_string(settings))
	if not source is Dictionary:
		push_error("Invalid Crest configuration " + settings)
		return
	package_hash = source.get("sha256", "")
	var path := ""
	if island:
		# Beach uses the existing depth map and publishes velocity to FlowLod.
		source.renderer._DepthLod._Enabled = 1
		source.renderer._FlowLod._Enabled = 1
		if enable_island_shadows:
			source.renderer._ShadowLod._Enabled = 1
		if not data.configure_island(source):
			push_error("Could not load " + settings)
			return
	elif not example_guid.is_empty() and example_guid in source.get("examples", []):
		path = source.paths[example_guid]
		sample_name = path.get_file().get_basename()
	else:
		for guid in source.get("scenes", {}):
			var scene: String = source.paths[guid]
			if scene.ends_with("/" + sample_name + ".unity"):
				path = scene
				break
	var overrides := {"DepthLod": {"_Enabled": 1}, "FlowLod": {"_Enabled": 1}} if regions else {}
	if not island and (path.is_empty() or not data.configure(source, path, overrides)):
		push_error("Could not load Crest renderer " + sample_name)
		return
	for i in Data.ORDER.size():
		if data.layers[i]._Enabled:
			enabled_layers.append(Data.ORDER[i])
	renderer = data.renderer.duplicate(true)
	base_scale = data.renderer._ScaleRange.x
	surface.set_shader_parameter("crest_base_scale", base_scale)
	surface.set_shader_parameter("crest_last_pair", float(data.slices - 2))
	var mesh_density: float = data.renderer._Resolution * 0.25 / data.renderer._GeometryDownSampleFactor
	surface.set_shader_parameter("crest_lod_black_point", 0.4 / (mesh_density / 8.0))
	if not island and not source.has("surface_defaults"):
		push_error("Reimport Crest to resolve Water.shadergraph defaults.")
		return
	reflection = data.renderer._Reflections.duplicate(true)
	if island:
		# Map the imported default scene layer to the island's clipped shore pass.
		if int(reflection._Layers.m_Bits) == 1:
			reflection._Layers.m_Bits = preload("res://scripts/environment/island_props.gd").SHORE_MASK
		volume = data.renderer._Underwater.material
		meniscus = data.renderer._Meniscus.material
	else:
		volume = source.materials[data.renderer._Underwater._Material.guid].duplicate(true)
		meniscus = source.materials[data.renderer._Meniscus._Material.guid].duplicate(true)
	meniscus.enabled = data.renderer._Meniscus._Enabled
	volume.enabled = data.renderer._Underwater._Enabled
	properties = data.material
	init_tuning(data, source)
	if sample_name != "Island" and source.has("material_shaders"):
		source_inputs = preload("res://scripts/environment/crest_source_inputs.gd").collect(data, source)
		for item in source_inputs:
			item.transform.origin += region_offset
		if not set_inputs([]):
			push_error("Crest sample inputs exceed the available buffer.")
			return
	_wave_resolution = data.layers[Data.WAVES].size_px
	_material.set_shader_parameter("crest_mesh_density", mesh_density)
	_foam_frequency = data.layers[Data.FOAM]._SimulationFrequency
	_texel = 4.0 * base_scale / data.layers[Data.WAVES].size_px
	_max_slice = data.slices - 2
	if original.get("interaction", {}).is_empty():
		return
	set_fields(data, tuning.duplicate(true))
	_update_extinction_length()
	reported_displacement = data.reported_displacement()
	for parameter in surface.shader.get_shader_uniform_list():
		var key: String = parameter.name
		if not properties.has(key):
			continue
		var value = properties[key]
		if value is Dictionary and value.has("r"):
			value = Vector3(value.r, value.g, value.b)
		if str(value) == "Infinity":
			value = 1e20
		if value is float or value is bool or value is int or value is Vector3:
			surface.set_shader_parameter(key, value)
	_shoreline_foam()
	for key in ["foam", "normals", "caustics"]:
		var image := Image.new()
		var texture_path := settings.get_base_dir().path_join(key + ".png")
		if image.load_png_from_buffer(FileAccess.get_file_as_bytes(texture_path)) != OK:
			push_error("Missing " + key + ".png beside " + settings)
			return
		image.generate_mipmaps()
		surface.set_shader_parameter("crest_" + key + "_pattern", ImageTexture.create_from_image(image))
	_sim.level = surface.get_shader_parameter("water_level")
	var lake = surface.get_shader_parameter("crest_lake")
	if lake is Vector4:
		_sim.lake = lake
	var width: float = surface.get_shader_parameter("water_extent")
	var capacity := 0
	for bed_map in _sim.beds:
		capacity += bed_map.pixels.size()
	if regions:
		capacity += regions.reserved_pixels
	if enabled_layers.has("DepthLod"):
		if regions and not surface.get_shader_parameter("bed_height"):
			await regions.get_parent().water_load.bed_ready
			if _closed:
				return
		var texture: Texture2D = surface.get_shader_parameter("bed_height")
		var bed := texture.get_image()
		bed.convert(Image.FORMAT_RGBAF)
		var pixels := bed.get_data().to_vector4_array()
		var center: Vector2 = surface.get_shader_parameter("crest_bed_center")
		_sim.maps.DepthLod = {"center": center, "width": width, "pixels": pixels}
		capacity += pixels.size()
	if has_emitter:
		var foam_pixels := PackedVector4Array()
		foam_pixels.resize(Emitter.SIDE * Emitter.SIDE)
		_sim.maps.FoamLod = {"center": Vector2(region_offset.x, region_offset.z), "width": Emitter.WIDTH, "pixels": foam_pixels}
		capacity += foam_pixels.size()
	if source_inputs.any(func(item): return item.get("_Primitive") == 10):
		var logo := Image.load_from_file(Data.DEFAULT_PATH.get_base_dir().path_join("Logomark.png"))
		if not logo:
			push_error("Reimport the Crest Albedo example texture.")
			return
		logo.convert(Image.FORMAT_RGBAF)
		var colors := PackedVector4Array()
		colors.resize(logo.get_width() * logo.get_height())
		var rgba := logo.get_data().to_float32_array()
		for i in colors.size():
			colors[i] = Vector4(rgba[i*4], rgba[i*4+1], rgba[i*4+2], rgba[i*4+3])
		_sim.maps.AlbedoLod = {"center": Vector2.ZERO, "width": 1.0, "pixels": colors}
		capacity += colors.size()
	if enabled_layers.has("ShadowLod"):
		visibility = preload("res://scripts/environment/crest_visibility.gd").new()
		host.add_child(visibility)
		visibility.world_3d = host.get_viewport().find_world_3d()
		visibility.setup(width, _sim.level)
		await RenderingServer.frame_post_draw
		if _closed:
			return
		_sim.visibility_extent = width
		_sim.visibility_texture = visibility.get_texture().get_rid()
	RenderingServer.call_on_render_thread(_start.bind(data, capacity))


func _start(data: Data, capacity: int) -> void:
	if not _sim.start(data, capacity, true):
		push_error("Crest shared GPU setup failed")
		return
	var textures := _sim.create_surface()
	if textures.size() != 6 or not _sim.submit(0.0, Vector2.ZERO, base_scale, PackedVector4Array()):
		push_error("Crest texture publication failed")
		return
	var density := roundi(data.renderer._Resolution * 0.25 / data.renderer._GeometryDownSampleFactor)
	if not waterline.setup(textures[0], density):
		push_error("Crest waterline setup failed")
		return
	_publish.call_deferred(textures)


func _publish(textures: Array[RID]) -> void:
	if _closed:
		return
	displacement.texture_rd_rid = textures[0]
	absorption.texture_rd_rid = textures[1]
	scattering.texture_rd_rid = textures[2]
	albedo.texture_rd_rid = textures[3]
	flow.texture_rd_rid = textures[4]
	foam_map.texture_rd_rid = textures[5]
	if not _sim.shallow.solver.state.is_empty():
		_shallow_state.texture_rd_rid = _sim.shallow.solver.state[0]
		swash_history.texture_rd_rid = _sim.shallow.incoming
		_material.set_shader_parameter("swash_scroll", swash_history)
		_material.set_shader_parameter("shallow_state", _shallow_state)
		_material.set_shader_parameter("shallow_width", _sim.maps.DepthLod.width)
	if not _sim.reach.is_empty():
		var reach := _sim.reach
		_material.set_shader_parameter("shallow_reach", Vector3(reach.center.x, reach.center.y, reach.width))
	ready = true
	print_verbose("CREST_LIVE ", sample_name, " ", enabled_layers)


func append_district_bed(bed: Dictionary) -> void:
	if not _closed:
		RenderingServer.call_on_render_thread(_sim.append_district_bed.bind(bed))


func upload_valley_bed(bed: Dictionary) -> void:
	if not _closed:
		RenderingServer.call_on_render_thread(_sim.update_valley_bed.bind(bed))


func upload_foam(pixels: PackedVector4Array) -> void:
	if ready and has_emitter:
		RenderingServer.call_on_render_thread(_sim.update_foam_map.bind(pixels))


func _collect_spheres(delta: float, field: Node) -> Array:
	var spheres := []
	if field and is_instance_valid(field.target) and field.radius > 0:
		var body: SoftBody3D = field.target
		var pos: Vector3 = field.target.body_center()
		# SphereWaterInteraction samples displacement and flow at the sphere
		# diameter, independently of FloatingObject's support width.
		if regions or sample_name == "Island":
			sample_fields(body, Vector2(pos.x, pos.z), field.radius)
		if _last_id == body.get_instance_id():
			var velocity := (pos - _last_position) / delta if delta >= 0.0001 else Vector3.ZERO
			spheres.append({"position": pos, "radius": field.radius, "velocity": velocity,
					"water_height": field.level + field.lift})
		_last_id = body.get_instance_id()
		_last_position = pos
	if field:
		spheres.append_array(field.hulls.values())
		field.hulls.clear()
		for bubble in field.boiling:
			if spheres.size() >= Solver.MAX_SPHERES:
				break
			spheres.append(bubble.duplicate())
	for sphere in spheres:
		var sample: Dictionary = _samples.get(sphere.get("query_id", _last_id), {})
		if not sample.is_empty():
			var disp: Vector4 = sample.AnimatedWavesLod
			sphere.displacement_xz = Vector2(disp.x, disp.z)
			sphere.flow_velocity = sample.flow_velocity
			sphere.water_height = field.level + disp.y
		if not sphere.has("_Weight"):
			sphere.merge(tuning.interaction, true)
	return spheres


func mark_local(body: RigidBody3D, period := REMOTE_SECONDS) -> void:
	var id := body.get_instance_id()
	_local_bodies[id] = {"tick": Engine.get_physics_frames(), "period": period}


static func batch_due(previous: float, now: float, period: float) -> bool:
	return floori((now + 1e-8) / period) > floori((previous + 1e-8) / period)


static func _query_backend() -> RefCounted:
	if Solver.NATIVE_BYTES != 192 or OS.get_environment("SLIME_NATIVE_WATER_QUERIES") == "0":
		return null
	if ClassDB.class_exists(&"SlimeWaterQuery"):
		return ClassDB.instantiate(&"SlimeWaterQuery")
	return null


func _query_batch() -> Dictionary:
	# Advance shared time only on an actual submission. A deadline crossed
	# during background integration remains due for every owner in that tier.
	var due := {}
	for period in [REMOTE_SECONDS, FAR_SECONDS, HIDDEN_SECONDS]:
		due[period] = batch_due(_last_batch_time, _time, period)
	var batch := {}
	var local_count := 0
	var sound_due := not _sound_points.is_empty() and batch_due(_last_batch_time, _time, 0.1)
	if _water_query:
		var assembled: Array = _water_query.assemble(_requests, _local_bodies, _samples, due,
				_sound_points, sound_due, _time, MAX_QUERY_OWNERS)
		batch = assembled[0]
		local_count = assembled[1]
		for id in assembled[2]:
			_forget(id)
	else:
		for id in _requests:
			var request: Dictionary = _requests[id]
			var center_only := _local_bodies.has(request.body)
			if center_only:
				var period: float = _local_bodies[request.body].period
				if request.probe >= 0 or (not due[period] and _samples.has(id)):
					continue
				local_count += 1
			batch[id] = request.duplicate()
			batch[id].center_only = center_only
		if sound_due:
			for id in _sound_points.keys():
				if _time > _sound_points[id].expires:
					_forget(id)
				elif batch.size() < MAX_QUERY_OWNERS:
					batch[id] = _sound_points[id].duplicate()
	_last_batch_time = _time
	if local_count > 0:
		local_batches += 1
		local_observations += local_count
	return batch


func _live_probes(camera: Camera3D) -> bool:
	if not camera:
		return true
	var clearance := reported_displacement.y + 0.5
	for id in _requests:
		var request: Dictionary = _requests[id]
		if request.body == camera.get_instance_id() or request.body == _dry_player:
			continue
		var last: Dictionary = _samples.get(id, {})
		if not last.is_empty() and _local_bodies.has(request.body) \
				and _local_bodies[request.body].tick == Engine.get_physics_frames():
			continue
		if not last.is_empty() and last.DepthLod.x < -0.1 and last.position.distance_to(request.position) <= 0.1:
			var owner := instance_from_id(request.body) as RigidBody3D
			if owner and owner.linear_velocity.length_squared() < 1.0 \
					and owner.global_position.y > _sim.level + reported_displacement.y + request.width + 0.15:
				continue
		if last.is_empty() or last.DepthLod.x >= -clearance or last.AnimatedWavesLod.y + last.DepthLod.x >= 0 \
				or last.position.distance_to(request.position) > _texel:
			return true
	return false


func _can_defer(interval: int, interacting: bool, camera: Camera3D) -> bool:
	# The display can sleep longer than physics. Bound deferred substeps
	# independently. Urgent contacts bypass the distant and hidden rates.
	if interval == 1 or interacting:
		return false
	var deadline := MAX_IDLE_SECONDS if interval == Visibility.HIDDEN_INTERVAL else REMOTE_SECONDS
	for owner in _local_bodies:
		deadline = minf(deadline, _local_bodies[owner].period)
	return _deferred_time + 1e-8 < deadline and not _live_probes(camera)


func follow_beach(bed: Dictionary) -> void:
	if bed.is_empty() or not _sim._beach or _sim.shallow.is_river():
		return
	var width: float = _sim.maps.DepthLod.width
	var half_size: Vector2 = Vector2.ONE * bed.width * 0.5
	var mainland := Rect2(bed.center - half_size, half_size * 2.0)
	var origin := Vector2.ZERO
	var island_center: Vector2 = _sim.maps.DepthLod.center
	var island := Rect2(island_center - Vector2.ONE * width * 0.5, Vector2.ONE * width)
	if mainland.has_point(view_center) or (island.has_point(view_center) and view_center.x < -width * 0.25):
		# Snap on whole cells. Keep a broad overlap before moving the patch again.
		origin = beach_center
		var offset := (view_center - origin).abs()
		if origin == Vector2.ZERO or maxf(offset.x, offset.y) > width * 0.3125:
			origin = view_center.snapped(Vector2.ONE * width * 0.25)
	if origin != beach_center:
		beach_center = origin
		_material.set_shader_parameter("shallow_center", origin)
		RenderingServer.call_on_render_thread(_sim.move_beach.bind(origin))


func step(delta: float, field: Node, interval := 1) -> bool:
	if not ready:
		return false
	# Collecting the bodies consumes the hull queue. Check it first so even a
	# new offscreen contact forces a submission before the first reply arrives.
	var interacting: bool = field != null and (not field.hulls.is_empty() or not field.boiling.is_empty())
	var active := _collect_spheres(delta, field)
	_dry_player = 0
	if interval > 1 and field and is_instance_valid(field.target) and not field.wet \
			and _last_position.y > field.level + tuning.fields.level + reported_displacement.y + field.radius + 0.5:
		_dry_player = field.target.get_instance_id()
	var tick := Engine.get_physics_frames()
	for owner in _local_bodies.keys():
		if _local_bodies[owner].tick != tick:
			_local_bodies.erase(owner)
	# Keep registrations across render frames without a physics tick.
	var frame := Engine.get_process_frames()
	for id in _requests.keys():
		var request: Dictionary = _requests[id]
		if frame - request.frame >= REGISTRATION_FRAMES \
				or (request.probe >= 0 and _local_bodies.has(request.body)):
			_forget(id)
	_since_publish += delta
	_deferred_time += delta
	_time += delta
	var publish := interval <= 1 or _since_publish + 1e-8 >= interval / 60.0
	if not publish and field and _can_defer(interval, interacting, field.get_viewport().get_camera_3d()):
		RenderingServer.call_on_render_thread(_sim.advance_background.bind(delta))
		return false
	if publish:
		_since_publish = 0.0
		published_frames += 1
	simulation_frames += 1
	var batch := _query_batch()
	var requests := _query_positions(batch)
	dropped += maxi(0, active.size() - Solver.MAX_SPHERES)
	RenderingServer.call_on_render_thread(_step.bind(view_center, base_scale, _altitude, shadow_view, _deferred_time,
			active.slice(0, Solver.MAX_SPHERES), requests, batch, tick, publish))
	_deferred_time = 0.0
	return publish


func _query_positions(batch: Dictionary) -> PackedVector4Array:
	if _water_query:
		return _water_query.pack(batch, _time, _texel, _max_slice)
	var requests := PackedVector4Array()
	for id in batch:
		var request: Dictionary = batch[id]
		var at: Vector2 = request.position
		request.time = _time
		var minimum := clampi(floori(log(maxf(1.0, request.width * 0.5 / _texel)) / log(2.0)), 0, _max_slice)
		requests.append(Vector4(at.x, at.y, minimum, request.width))
		if not request.center_only:
			requests.append(Vector4(at.x + 0.1, at.y, minimum, request.width))
			requests.append(Vector4(at.x, at.y + 0.1, minimum, request.width))
	return requests


func _step(center: Vector2, scale: float, altitude: float, view: PackedVector4Array, delta: float,
		spheres: Array, requests: PackedVector4Array, batch: Dictionary, tick: int, publish: bool) -> void:
	if not _sim.submit(delta, center, scale, requests, spheres, altitude, view, publish):
		push_error("Crest live dispatch failed")
		return
	if not requests.is_empty():
		_readback_id += 1
		_sim.request_readback(_receive.bind(batch, tick, _readback_id, requests.size()))


func _receive(bytes: PackedByteArray, batch: Dictionary, tick: int, serial: int, positions: int) -> void:
	if _readback_id - serial >= MAX_READBACKS or bytes.size() != positions * Solver.NATIVE_BYTES:
		return
	var fields := _decode_queries(bytes, batch, tick)
	if not fields.is_empty():
		_accept.call_deferred(fields)


func _decode_queries(bytes: PackedByteArray, batch: Dictionary, tick: int) -> Dictionary:
	if _water_query:
		return _water_query.decode(bytes, batch, tick, Data.ORDER, Data.WAVES)
	var values := bytes.to_float32_array()
	var offset := 0
	var fields := {}
	for id in batch:
		var result: Dictionary = batch[id]
		result.tick = tick
		result.after_animated = Vector4(values[offset], values[offset+1], values[offset+2], values[offset+3])
		for layer in Data.ORDER.size():
			var j := offset + (layer + 1) * 4
			result[Data.ORDER[layer]] = Vector4(values[j], values[j+1], values[j+2], values[j+3])
		fields[id] = result
		if result.center_only:
			result.normal = Vector3.UP
			result.slope = Vector2.ZERO
			offset += Solver.NATIVE_BYTES >> 2
			continue
		var k := offset + (Data.WAVES + 1) * 4
		var p := Vector3(values[k], values[k+1], values[k+2])
		var px := Vector3(values[k+48] - 0.1, values[k+49], values[k+50])
		var pz := Vector3(values[k+96], values[k+97], values[k+98] - 0.1)
		var normal := (p - px).cross(p - pz).normalized()
		normal.y *= -1.0
		result.normal = normal
		result.slope = -Vector2(normal.x, normal.z) / maxf(0.00001, absf(normal.y))
		offset += 3 * (Solver.NATIVE_BYTES >> 2)
	return fields


# Query.cs compares consecutive displacement results for the same query segment.
func _accept(fields: Dictionary) -> void:
	if _closed:
		return
	if _water_query:
		rejected += _water_query.accept(fields, _probes, _samples, _time)
		return
	for id in fields:
		var result: Dictionary = fields[id]
		var previous: Dictionary = _samples.get(id, {})
		if _probes.get(id, {}).get("generation") != result.generation or result.time <= previous.get("time", -1.0):
			rejected += 1
			continue
		var dt: float = result.time - previous.get("time", result.time)
		result.received_at = _time
		result.wave_velocity = Vector3.ZERO
		result.incident_velocity = Vector3.ZERO
		if dt >= 0.0001:
			var wave: Vector4 = result.AnimatedWavesLod - previous.AnimatedWavesLod
			var incident: Vector4 = result.after_animated - previous.after_animated
			result.wave_velocity = Vector3(wave.x, wave.y, wave.z) / dt
			result.incident_velocity = Vector3(incident.x, incident.y, incident.z) / dt
		result.flow_velocity = Vector3(result.FlowLod.x, 0, result.FlowLod.y)
		result.surface_velocity = result.wave_velocity + result.flow_velocity
		_samples[id] = result


func close() -> void:
	_closed = true
	ready = false
	if is_instance_valid(visibility):
		visibility.queue_free()
	displacement.texture_rd_rid = RID()
	absorption.texture_rd_rid = RID()
	scattering.texture_rd_rid = RID()
	albedo.texture_rd_rid = RID()
	flow.texture_rd_rid = RID()
	foam_map.texture_rd_rid = RID()
	_shallow_state.texture_rd_rid = RID()
	swash_history.texture_rd_rid = RID()
	RenderingServer.call_on_render_thread(waterline.close)
	RenderingServer.call_on_render_thread(_sim.close)
