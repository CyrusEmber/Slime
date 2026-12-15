extends RefCounted

## Shared Crest renderer for the game profile and explicit reference previews.
const Data := preload("res://scripts/environment/crest_data.gd")
const Solver := preload("res://scripts/environment/crest_simulation.gd")
const WAKES := "Samples~/Wakes/Prefabs/Wakes_Scene.prefab"
const STORM := "Samples~/Storm/Prefabs/Storm_Scene.prefab"
const STORM_WAVES := "Storm (FFT + swell)"
const FRESH_TICKS := 4
const EXPIRY := 18
const MAX_TRAVEL := 0.75
var base_scale := 4.0
var sample_name := "Island"
var package_hash := ""
var example_guid := ""
const Emitter := preload("res://scripts/environment/crest_foam_emitter.gd")
var has_emitter := false
var view_center := Vector2.ZERO
var shadow_view := PackedVector4Array()
var area_inputs: Array = []
var source_inputs: Array = []
var enabled_layers: Array[String] = []
var _default_spectrum := "Wakes_Waves"
var has_fft := false
var calm_water := false
var displacement := Texture2DArrayRD.new()
var absorption := Texture2DArrayRD.new()
var scattering := Texture2DArrayRD.new()
var flow := Texture2DArrayRD.new()
var albedo := Texture2DArrayRD.new()
var visibility: SubViewport
var foam_map := Texture2DArrayRD.new()
var renderer: Dictionary
var _height := 0.0
var _last_eye := Vector3.INF
var _teleport := 0.0
var _altitude := 0.0
var _max_height := 0.0
var _wave_resolution := 0
var _foam_frequency := 0.0
var ready := false
var _sim := Solver.new()
var _requests := {}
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
const Domains := preload("res://scripts/environment/water_domains.gd")
var domains: Domains
var shore_history := Texture2DRD.new()
var _coverage: ImageTexture
var _regions := []
var _domain_level := 0.0
var revision := 0
var rejected := 0
var dropped := 0
var merged := 0
var overflow := {}
var _time := 0.0
var _texel := 0.0
var _max_slice := 0
var original: Dictionary
var tuning: Dictionary


func forget_body(body: Node3D) -> void:
	var owner := body.get_instance_id()
	for id in _probes.keys():
		if _probes[id].body == owner:
			_forget(id)
	if owner == _last_id:
		_last_id = 0


func _forget(id: Variant) -> void:
	_probes.erase(id)
	_samples.erase(id)
	_requests.erase(id)


func sample_fields(owner: Node, position: Vector2, radius: float, probe := -1, point_y := NAN) -> Dictionary:
	var body := owner.get_instance_id()
	var id = body if probe < 0 else Vector2i(body & 0x7fffffff, probe)
	var width := maxf(radius, 0.01)
	var tick := Engine.get_physics_frames()
	var domain := domains.owner_at(position) if domains else 1
	var state: Dictionary = _probes.get(id, {})
	if not state.is_empty() and (state.body != body or state.revision != revision or state.domain != domain \
			or not is_equal_approx(width, state.width) or position.distance_to(state.position) > MAX_TRAVEL):
		_forget(id)
		state = {}
	if state.is_empty():
		_generation += 1
		state = {"body": body, "probe": probe, "generation": _generation, "width": width,
				"domain": domain, "revision": revision}
		_probes[id] = state
	state.position = position
	state.requested = tick
	_requests[id] = {"position": position, "point_y": point_y, "width": width, "body": body, "probe": probe,
			"physical": sample_name == "Island" and enabled_layers.has("DynamicWavesLod")
					and (domain != 0 or (_sim.stream != null and _sim.stream.contains(position)))
					and (owner is SoftBody3D or owner is RigidBody3D),
			"generation": state.generation, "domain": state.domain, "revision": revision}
	var sample: Dictionary = _samples.get(id, {})
	if sample.is_empty() or tick - sample.tick >= EXPIRY or position.distance_to(sample.position) > MAX_TRAVEL:
		return {}
	if domains and not domains.connected(sample.position, position):
		return {}
	return sample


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
			floating = item.settings.duplicate(true)
		elif item["class"] == "SphereWaterInteraction" and item.enabled and item.active:
			hull_inputs.append(item)
	for item in source.components[source.paths.find_key("Samples~/Boats/Prefabs/Boats_AlignNormal.prefab")]:
		if item["class"] == "FloatingObject":
			align = item.settings.duplicate(true)
		elif item["class"] == "SphereWaterInteraction" and item.enabled and item.active:
			align_inputs.append(item)
	for item in source.components[source.paths.find_key("Samples~/Examples/Prefabs/Examples_FloatingBox.prefab")]:
		if item["class"] == "FloatingObject":
			floating_box = item.settings.duplicate(true)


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
		floating = source.floating
		align = source.align
		hull_inputs = source.hull_inputs
		align_inputs = source.align_inputs
		floating_box = source.floating_box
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
		original.interaction._Weight = source.player_weight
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
	if area_inputs != items:
		revision += 1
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


## Session-only comparison. Leave the selected spectrum and contact history intact.
func set_calm_water(enabled: bool) -> void:
	if sample_name != "Island" or calm_water == enabled:
		return
	calm_water = enabled
	# Never differentiate heights across a change of the background surface.
	revision += 1
	RenderingServer.call_on_render_thread(_sim.set.bind("suppress_ambient", enabled))


func reset_tuning() -> void:
	set_calm_water(false)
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
	var terrain := bool(renderer.get("_SampleTerrainHeightForScale", true))
	if terrain and domains and enabled_layers.has("LevelLod"):
		var cell: int = domains.cell_at(at)
		if cell >= 0:
			var above: float = eye.y - domains.bed[cell].x
			if above >= 0.0 and above < absf(height):
				height = above
	_teleport -= delta
	if _last_eye.distance_to(eye) > renderer.get("_TeleportThreshold", 100.0):
		_teleport = 1.0
	_last_eye = eye
	var smooth: bool = renderer.get("_ForceScaleChangeSmoothing", false) or (enabled_layers.has("LevelLod") and not terrain)
	_height = lerpf(_height, height, 0.01 if smooth and _teleport <= 0.0 else 1.0)
	var maximum := 0.0 if calm_water else _max_height
	var distance := absf(_height + maximum * float(renderer.get("_DropDetailHeightBasedOnWaves", 0.2)))
	var upper := INF if str(renderer._ScaleRange.y) == "Infinity" else float(renderer._ScaleRange.y)
	var power := log(clampf(distance - 4.0, renderer._ScaleRange.x, 1.99 * upper)) / log(2.0)
	base_scale = pow(2.0, floorf(power))
	_altitude = power - floorf(power) if base_scale < upper * 0.99 else 0.0
	_texel = 4.0 * base_scale / _wave_resolution
	_material.set_shader_parameter("crest_center", view_center)
	_material.set_shader_parameter("crest_base_scale", base_scale)
	_material.set_shader_parameter("crest_mesh_alpha", _altitude)
	_material.set_shader_parameter("crest_far_normals", power - floorf(power) if base_scale > renderer._ScaleRange.x * 1.01 else 1.0)
	_material.set_shader_parameter("crest_max_height", maximum)
	_material.set_shader_parameter("crest_view_depth", surface - eye.y)
	return surface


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


func apply_tuning() -> void:
	_shoreline_foam()
	if domains and not is_equal_approx(_domain_level, tuning.fields.level):
		if not rebuild_domains(_regions):
			tuning.fields.level = _domain_level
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
		set_deferred("_max_height", _sim.config.reported_height())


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


func refresh_bed() -> bool:
	return rebuild_domains(_regions)


func rebuild_domains(regions: Array = []) -> bool:
	if sample_name != "Island":
		return false
	var texture: Texture2D = _material.get_shader_parameter("bed_height")
	var level: float = _material.get_shader_parameter("water_level")
	var width: float = _material.get_shader_parameter("water_extent")
	var raster := Domains.new()
	if not raster.build(texture.get_image(), width, level + tuning.fields.level, regions):
		push_error(raster.error)
		return false
	if ready and raster.forcing.is_empty() != domains.forcing.is_empty():
		push_error("Recreate the water provider to change regional map capacity.")
		return false
	if domains and (domains.side != raster.side or domains.extent != width):
		push_error("Recreate the water provider to resize its terrain raster.")
		return false
	_regions = regions.duplicate(true)
	_domain_level = tuning.fields.level
	if _coverage:
		_coverage.update(raster.coverage())
	else:
		_coverage = ImageTexture.create_from_image(raster.coverage())
		_material.set_shader_parameter("crest_coverage", _coverage)
		_material.set_shader_parameter("crest_domain_extent", width)
	domains = raster
	revision += 1
	if ready:
		RenderingServer.call_on_render_thread(_sim.replace_domains.bind(raster.bed, raster.forcing, raster.lakes > 0 or not regions.is_empty()))
	return true


func set_river_levels(levels: PackedFloat32Array, stream = null) -> void:
	_sim.stream = stream
	_sim.shallow.river_levels = levels


func start(surface: ShaderMaterial, host: Node, regions: Array = []) -> void:
	_material = surface
	if surface.shader.get_shader_uniform_list().is_empty():
		push_error("Crest surface shader failed to compile.")
		return
	var data := Data.new()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--crest-sample="):
			sample_name = arg.get_slice("=", 1)
	var island := sample_name == "Island" and example_guid.is_empty()
	var settings := Data.ISLAND_PATH if island else Data.DEFAULT_PATH
	if not FileAccess.file_exists(settings):
		push_error("Missing Crest configuration " + settings)
		return
	var source = JSON.parse_string(FileAccess.get_file_as_string(settings))
	if not source is Dictionary:
		push_error("Invalid Crest configuration " + settings)
		return
	package_hash = source.get("sha256", "")
	var path := ""
	if island:
		if _sim.shallow.is_river():
			_sim.shallow.apply_river_profile(source)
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
	if not island:
		_sim.stream = null
	if not island and (path.is_empty() or not data.configure(source, path)):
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
	_max_height = data.reported_height()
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
	# Include reef heights written after the water mesh is created.
	await RenderingServer.frame_post_draw
	if _closed:
		return
	var pixels := PackedVector4Array()
	var capacity := 0
	if island:
		if not rebuild_domains(regions):
			return
		pixels = domains.bed
		_sim.has_domains = true
		_sim.multiple_domains = domains.lakes > 0 or not _regions.is_empty()
		# Reserve a second map only for explicitly authored regional forcing.
		if not domains.forcing.is_empty():
			_sim.maps.FlowLod = {"center": Vector2.ZERO, "width": domains.extent, "pixels": domains.forcing}
			capacity += pixels.size()
		print("WATER_DOMAINS cells=", pixels.size(), " lakes=", domains.lakes)
	else:
		var texture: Texture2D = surface.get_shader_parameter("bed_height")
		var bed := texture.get_image()
		bed.convert(Image.FORMAT_RGBAF)
		pixels = bed.get_data().to_vector4_array()
	capacity += pixels.size()
	if has_emitter:
		var foam_pixels := PackedVector4Array()
		foam_pixels.resize(Emitter.SIDE * Emitter.SIDE)
		_sim.maps.FoamLod = {"center": Vector2.ZERO, "width": Emitter.WIDTH, "pixels": foam_pixels}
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
	_sim.level = surface.get_shader_parameter("water_level")
	_sim.maps.DepthLod = {"center": Vector2.ZERO, "width": surface.get_shader_parameter("water_extent"),
			"pixels": pixels}
	visibility = preload("res://scripts/environment/crest_visibility.gd").new()
	host.add_child(visibility)
	visibility.world_3d = host.get_viewport().find_world_3d()
	visibility.setup(_sim.maps.DepthLod.width, _sim.level)
	# Resolve the viewport proxy after Godot creates the backing render target.
	await RenderingServer.frame_post_draw
	if _closed:
		return
	_sim.visibility_extent = _sim.maps.DepthLod.width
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
	_publish.call_deferred(textures, _sim.shallow.shore)


func _publish(textures: Array[RID], shore: RID) -> void:
	if _closed:
		return
	if shore.is_valid():
		shore_history.texture_rd_rid = shore
	displacement.texture_rd_rid = textures[0]
	absorption.texture_rd_rid = textures[1]
	scattering.texture_rd_rid = textures[2]
	albedo.texture_rd_rid = textures[3]
	flow.texture_rd_rid = textures[4]
	foam_map.texture_rd_rid = textures[5]
	ready = true
	print("CREST_LIVE ", sample_name, " ", enabled_layers)


func upload_foam(pixels: PackedVector4Array) -> void:
	if ready and has_emitter:
		RenderingServer.call_on_render_thread(_sim.update_foam_map.bind(pixels))


func limit_queries(batch: Dictionary) -> Dictionary:
	if batch.size() <= Solver.MAX_QUERIES / 4:
		return batch
	var ids := batch.keys()
	for id in ids:
		var request: Dictionary = batch[id]
		var priority: int = 0 if request.body == _last_id else (1 if request.physical else 3)
		if priority == 1 and request.probe >= 0:
			priority = 2
		request.rank = Vector4(priority, request.position.distance_squared_to(Vector2(_last_position.x, _last_position.z)),
				-request.width, request.probe)
	ids.sort_custom(func(a, b):
		if batch[a].rank == batch[b].rank:
			return batch[a].body < batch[b].body
		return batch[a].rank < batch[b].rank)
	var retained := {}
	for id in ids.slice(0, Solver.MAX_QUERIES / 4):
		retained[id] = batch[id]
	overflow.queries = ids.slice(retained.size())
	dropped += batch.size() - retained.size()
	return retained


func limit_contacts(items: Array) -> Array:
	if items.size() <= Solver.MAX_SPHERES:
		return items
	# Order by player, proximity and footprint. Give each body a socket
	# before filling extra sockets. Only merge within a body and domain.
	var groups := {}
	for item in items:
		var key := Vector2i(item.query_id.x, item.get("owner", 0))
		if item.get("secondary", false):
			key = item.query_id
		if not groups.has(key):
			groups[key] = []
		groups[key].append(item)
	var ranked := []
	for group in groups.values():
		group.sort_custom(func(a, b): return a.query_id < b.query_id)
		for i in group.size():
			var item: Dictionary = group[i]
			item.rank = Vector4(0 if item.get("player", false) else (3 if item.get("secondary", false) else 1 + mini(i, 1)),
					item.position.distance_squared_to(_last_position), -item.radius, 0)
			ranked.append(item)
	ranked.sort_custom(func(a, b): return a.query_id < b.query_id if a.rank == b.rank else a.rank < b.rank)
	var kept := ranked.slice(0, Solver.MAX_SPHERES, 1, true)
	overflow.accepted = kept.map(func(item): return item.query_id)
	overflow.merged = []
	overflow.omitted = []
	for item in ranked.slice(Solver.MAX_SPHERES):
		var closest := {}
		var distance := INF
		for other in kept:
			if item.get("secondary", false) or other.query_id.x != item.query_id.x or other.owner != item.owner:
				continue
			var d: float = other.position.distance_squared_to(item.position)
			if d < distance:
				closest = other
				distance = d
		if closest.is_empty():
			overflow.omitted.append(item.query_id)
			dropped += 1
			continue
		var weight: float = closest._Weight + item._Weight
		var share: float = item._Weight / weight if weight > 0.0 else 0.5
		closest.position = closest.position.lerp(item.position, share)
		closest.velocity = closest.velocity.lerp(item.velocity, share)
		closest.radius = sqrt(lerpf(closest.radius ** 2, item.radius ** 2, share))
		closest._Weight = weight
		overflow.merged.append(item.query_id)
		merged += 1
	return kept


func step(delta: float, field: Node) -> void:
	if not ready:
		return
	var spheres := []
	if field and is_instance_valid(field.target) and field.radius > 0:
		var body: SoftBody3D = field.target
		var pos: Vector3 = field.target.body_center()
		if sample_name == "Island":
			spheres.append_array(body.water_skin.sources)
		elif _last_id == body.get_instance_id() and delta > 0.0:
			var velocity := (pos - _last_position) / delta
			spheres.append({"position": pos, "radius": field.radius, "velocity": velocity,
					"water_height": field.level + field.lift})
		_last_id = body.get_instance_id()
		_last_position = pos
	if field:
		spheres.append_array(field.hulls.values())
		field.hulls.clear()
	var active := []
	for sphere in spheres:
		var sample: Dictionary = _samples.get(sphere.get("sample_id", sphere.get("query_id", _last_id)), {})
		var point: Vector3 = sphere.position
		var usable: bool = not sample.is_empty() and sample.revision == revision \
				and Engine.get_physics_frames() - sample.tick <= FRESH_TICKS
		if usable:
			usable = sample.position.distance_to(Vector2(point.x, point.z)) <= MAX_TRAVEL
		if sample_name == "Island" and (not usable or sample.ClipLod.x >= 0.5 \
				or sample.DepthLod.x + sample.AnimatedWavesLod.y <= 0.0):
			continue
		if domains:
			var at := Vector2(point.x, point.z)
			# The PCG bed above sea level is marked dry at rest. The fresh
			# coverage/depth check above admits an actively flooded reach.
			var stream_wet: bool = _sim.stream != null and _sim.stream.contains(at) and sample.shallow_depth > 0.0
			if not domains.connected(sample.position, at) or (domains.owner_at(at) == 0 and not stream_wet):
				continue
			sphere.owner = sample.domain
		if usable:
			var disp: Vector4 = sample.AnimatedWavesLod
			sphere.displacement_xz = Vector2(disp.x, disp.z)
			sphere.water_height = field.level + disp.y
			if sphere.get("player", false):
				sphere.shear = Vector2(sphere.velocity.x - sample.flow_velocity.x, sphere.velocity.z - sample.flow_velocity.z).length()
		if not sphere.has("_Weight"):
			sphere.merge(tuning.interaction, true)
		active.append(sphere)
	if sample_name == "Island":
		active = limit_contacts(active)
	var batch := limit_queries(_requests)
	_requests = {}
	var requests := PackedVector4Array()
	var owners := PackedInt64Array()
	var tick := Engine.get_physics_frames()
	_time += delta
	for id in _probes.keys():
		if tick - _probes[id].requested >= EXPIRY:
			_forget(id)
	for id in batch:
		var request: Dictionary = batch[id]
		var at: Vector2 = request.position
		request.time = _time
		var pitch: float = 4.0 * renderer._ScaleRange.x / _wave_resolution if request.physical else _texel
		var minimum := clampi(floori(log(maxf(1.0, request.width * 0.5 / pitch)) / log(2.0)), 0, _max_slice)
		for i in 4:
			owners.append(request.body if request.physical else 0)
		for offset in [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN]:
			var point: Vector2 = at + offset * 0.1
			requests.append(Vector4(point.x, point.y, minimum, request.width))
		# Revisit the previous world point so motion along a slope does not become wave speed.
		var previous: Dictionary = _samples.get(id, {})
		var anchor := at
		if not previous.is_empty() and tick - previous.tick <= FRESH_TICKS \
				and at.distance_to(previous.position) <= MAX_TRAVEL \
				and (not domains or domains.connected(previous.position, at)):
			anchor = previous.position
			request.anchor_wave = previous.AnimatedWavesLod
			request.anchor_incident = previous.after_animated
			request.anchor_time = previous.time
		requests.append(Vector4(anchor.x, anchor.y, minimum, request.width))
	dropped += maxi(0, active.size() - Solver.MAX_SPHERES)
	RenderingServer.call_on_render_thread(_step.bind(view_center, base_scale, _altitude, shadow_view, delta,
			active.slice(0, Solver.MAX_SPHERES), requests, batch, tick, owners if owners.count(0) < owners.size() else PackedInt64Array()))


func _step(center: Vector2, scale: float, altitude: float, view: PackedVector4Array, delta: float,
		spheres: Array, requests: PackedVector4Array, batch: Dictionary, tick: int, owners: PackedInt64Array) -> void:
	if not _sim.submit(delta, center, scale, requests, spheres, altitude, view, owners):
		push_error("Crest live dispatch failed")
		return
	if not requests.is_empty():
		_sim.request_readback(_receive.bind(batch, tick, _sim.has_transport()))


func _receive(bytes: PackedByteArray, batch: Dictionary, tick: int, transport: bool) -> void:
	var count := 4 * batch.size()
	if bytes.size() != count * (Solver.NATIVE_BYTES + (Solver.TRANSPORT_BYTES if transport else 0)):
		return
	var values := bytes.to_float32_array()
	var offset := 0
	var tail := count * (Solver.NATIVE_BYTES >> 2)
	var fields := {}
	for id in batch:
		var result: Dictionary = batch[id].duplicate()
		result.tick = tick
		result.shallow_discharge = Vector2(values[tail], values[tail+1]) if transport else Vector2.ZERO
		result.shallow_depth = values[tail+2] if transport else 0.0
		result.shallow_weight = values[tail+3] if transport else 0.0
		tail += 16 # Four probes per request, only the centre carries gameplay data.
		result.after_animated = _collision_layer(values, offset)
		var dx: Vector4 = (_collision_layer(values, offset + 48) - result.after_animated) * 10.0
		var dz: Vector4 = (_collision_layer(values, offset + 96) - result.after_animated) * 10.0
		result.compression = (1.0 + dx.x) * (1.0 + dz.z) - dx.z * dz.x
		var elapsed: float = result.time - result.get("anchor_time", result.time)
		result.incident_velocity = Vector3.ZERO
		if elapsed > 0.000001:
			var change: Vector4 = _collision_layer(values, offset + 144) - result.anchor_incident
			result.incident_velocity = Vector3(change.x, change.y, change.z) / elapsed
		result.erase("anchor_incident")
		for layer in Data.ORDER.size():
			var j := offset + (layer + 1) * 4
			result[Data.ORDER[layer]] = Vector4(values[j], values[j+1], values[j+2], values[j+3])
		fields[id] = result
		var k := offset + (Data.WAVES + 1) * 4
		var p := Vector3(values[k], values[k+1], values[k+2])
		var px := Vector3(values[k+48] - 0.1, values[k+49], values[k+50])
		var pz := Vector3(values[k+96], values[k+97], values[k+98] - 0.1)
		var normal := (p - px).cross(p - pz).normalized()
		normal.y *= -1.0
		result.normal = normal
		result.slope = -Vector2(normal.x, normal.z) / maxf(0.00001, absf(normal.y))
		var j := k + 144
		set_motion(result, Vector4(values[j], values[j+1], values[j+2], values[j+3]))
		offset += 192
	_accept.call_deferred(tick, fields)


static func _collision_layer(values: PackedFloat32Array, offset: int) -> Vector4:
	return Vector4(values[offset], values[offset+1], values[offset+2], values[offset+3])


static func set_motion(result: Dictionary, anchor: Vector4) -> void:
	var elapsed: float = result.time - result.get("anchor_time", result.time)
	var wave := Vector3.ZERO
	if elapsed > 0.000001:
		var diff: Vector4 = anchor - result.anchor_wave
		wave = Vector3(diff.x, diff.y, diff.z) / elapsed
	result.erase("anchor_time")
	result.erase("anchor_wave")
	result.wave_velocity = wave
	result.flow_velocity = Vector3(result.FlowLod.x, 0, result.FlowLod.y)
	result.surface_velocity = wave + result.flow_velocity


func _accept(tick: int, fields: Dictionary) -> void:
	if _closed:
		return
	for id in fields:
		var result: Dictionary = fields[id]
		var state: Dictionary = _probes.get(id, {})
		if state.get("generation") != result.generation or result.revision != revision \
				or not result.get("shallow_discharge", Vector2.ZERO).is_finite() or not is_finite(result.get("shallow_depth", 0.0)) \
				or not is_finite(result.get("shallow_weight", 0.0)) \
				or not result.after_animated.is_finite() or not result.incident_velocity.is_finite() \
				or not result.AnimatedWavesLod.is_finite() or not result.FlowLod.is_finite() \
				or not result.DepthLod.is_finite() or not result.surface_velocity.is_finite() \
				or state.position.distance_to(result.position) > MAX_TRAVEL \
				or (domains and not domains.connected(state.position, result.position)) \
				or Engine.get_physics_frames() - tick >= EXPIRY \
				or result.time <= _samples.get(id, {}).get("time", -1.0):
			rejected += 1
			continue
		_samples[id] = result


func close() -> void:
	_closed = true
	shore_history.texture_rd_rid = RID()
	displacement.texture_rd_rid = RID()
	absorption.texture_rd_rid = RID()
	scattering.texture_rd_rid = RID()
	albedo.texture_rd_rid = RID()
	flow.texture_rd_rid = RID()
	foam_map.texture_rd_rid = RID()
	RenderingServer.call_on_render_thread(_sim.close)
