extends RefCounted

## World-anchored live preview of the Wakes configuration over the 64 m island.
const Data := preload("res://scripts/environment/crest_data.gd")
const Solver := preload("res://scripts/environment/crest_simulation.gd")
const WAKES := "Samples~/Wakes/Prefabs/Wakes_Scene.prefab"
const STORM := "Samples~/Storm/Prefabs/Storm_Scene.prefab"
const STORM_WAVES := "Storm (FFT + swell)"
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
var displacement := Texture2DArrayRD.new()
var absorption := Texture2DArrayRD.new()
var scattering := Texture2DArrayRD.new()
var flow := Texture2DArrayRD.new()
var albedo := Texture2DArrayRD.new()
var visibility: SubViewport
var slopes := Texture2DArrayRD.new()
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
var _texel := 0.0
var _max_slice := 0
var original: Dictionary
var tuning: Dictionary


func sample_fields(owner: Node3D, position: Vector2, radius: float, probe := -1) -> Dictionary:
	var id = owner.get_instance_id() if probe < 0 else Vector2i(owner.get_instance_id() & 0x7fffffff, probe)
	if _requests.size() < Solver.MAX_QUERIES / 3 or _requests.has(id):
		_requests[id] = Vector3(position.x, position.y, maxf(radius, 0.01))
	var sample: Dictionary = _samples.get(id, {})
	if sample.is_empty() or Engine.get_physics_frames() - sample.tick >= 18:
		return {}
	if position.distance_to(sample.position) > maxf(0.75, radius):
		return {}
	return sample


static func _rgba(value: Dictionary) -> Color:
	return Color(value.r, value.g, value.b, value.get("a", 1.0))


func init_tuning(data: Data, source: Dictionary) -> void:
	# Wakes overrides heading and turbulence on ShapeFFT, but inherits speed.
	for id in source.assets:
		var asset: Dictionary = source.assets[id]
		var path: String = source.paths[id]
		if asset["class"] == "WaveSpectrum" and not ("Gerstner" in path or "Trochoidal" in path):
			spectra[path.get_file().get_basename()] = asset.settings
	if not storm.configure(source, STORM) or storm.swell_waves.size() <= 14:
		push_error("Crest Storm wave sources are missing.")
	gravity = data.gravity
	has_fft = not data.shape.is_empty()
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
	for item in source.components[source.paths.find_key(WAKES)]:
		if item["class"] == "SphereWaterInteraction" and item.enabled and item.get("active", true):
			if not item.has("name"):
				push_error("Reimport Crest to resolve interaction transforms.")
				return
			wakes[item.name] = item.settings
	if wakes.is_empty():
		return
	original.interaction = wakes.values()[0].duplicate(true)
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


func reset_tuning() -> void:
	selected = STORM_WAVES if original.storm else _default_spectrum
	for key in original:
		if key in ["spectrum", "storm", "advanced", "speed", "heading", "turbulence", "alignment"] or not tuning.has(key):
			tuning[key] = original[key].duplicate(true) if original[key] is Dictionary else original[key]
	if ready:
		apply_tuning()


func apply_tuning() -> void:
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


func set_fields(data: Data, values: Dictionary) -> void:
	if values.storm:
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
	if not FileAccess.file_exists(Data.DEFAULT_PATH):
		push_error("Crest preview requires the local settings from tools/import_crest_data.py.")
		return
	var data := Data.new()
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Data.DEFAULT_PATH))
	package_hash = source.get("sha256", "")
	var layers := {}
	var path := WAKES
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--crest-sample="):
			sample_name = arg.get_slice("=", 1)
	if not example_guid.is_empty() and example_guid in source.get("examples", []):
		path = source.paths[example_guid]
		sample_name = path.get_file().get_basename()
	elif sample_name == "Island":
		for key in Data.ORDER:
			layers[key] = {"_Enabled": 1}
	else:
		path = ""
		for guid in source.get("scenes", {}):
			var scene: String = source.paths[guid]
			if scene.ends_with("/" + sample_name + ".unity"):
				path = scene
				break
	if path.is_empty() or not data.configure(source, path, layers):
		push_error("Could not load Crest renderer " + sample_name)
		return
	for i in Data.ORDER.size():
		if data.layers[i]._Enabled:
			enabled_layers.append(Data.ORDER[i])
	base_scale = data.renderer._ScaleRange.x
	surface.set_shader_parameter("crest_base_scale", base_scale)
	surface.set_shader_parameter("crest_last_pair", float(data.slices - 2))
	if not source.has("surface_defaults"):
		push_error("Reimport Crest to resolve Water.shadergraph defaults.")
		return
	reflection = data.renderer._Reflections.duplicate(true)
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
	_texel = 4.0 * base_scale / data.layers[Data.WAVES].size_px
	_max_slice = data.slices - 2
	if original.interaction.is_empty() or floating.is_empty() or floating_box.is_empty():
		push_error("Missing Wakes sphere or Boats probe source.")
		return
	set_fields(data, tuning.duplicate(true))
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
	for key in ["foam", "normals", "caustics"]:
		var image := Image.load_from_file(Data.DEFAULT_PATH.get_base_dir().path_join(key + ".png"))
		if not image:
			push_error("Reimport the Crest surface textures.")
			return
		image.generate_mipmaps()
		surface.set_shader_parameter("crest_" + key + "_pattern", ImageTexture.create_from_image(image))
	# Include reef heights written after the water mesh is created.
	await RenderingServer.frame_post_draw
	if _closed:
		return
	var texture: Texture2D = surface.get_shader_parameter("bed_height")
	var bed := texture.get_image()
	bed.convert(Image.FORMAT_RGBAF)
	var pixels := PackedVector4Array()
	pixels.resize(bed.get_width() * bed.get_height())
	var values := bed.get_data().to_float32_array()
	for i in pixels.size():
		pixels[i] = Vector4(values[i * 4], 0, 0, 0)
	var capacity := pixels.size()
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
	_publish.call_deferred(textures)


func _publish(textures: Array[RID]) -> void:
	if _closed:
		return
	displacement.texture_rd_rid = textures[0]
	slopes.texture_rd_rid = textures[1]
	absorption.texture_rd_rid = textures[2]
	scattering.texture_rd_rid = textures[3]
	albedo.texture_rd_rid = textures[4]
	flow.texture_rd_rid = textures[5]
	ready = true
	print("CREST_LIVE ", sample_name, " ", enabled_layers)


func upload_foam(pixels: PackedVector4Array) -> void:
	if ready and has_emitter:
		RenderingServer.call_on_render_thread(_sim.update_foam_map.bind(pixels))


func step(delta: float, field: Node) -> void:
	if not ready:
		return
	var spheres := []
	if field and is_instance_valid(field.target) and field.radius > 0:
		var body: SoftBody3D = field.target
		var pos: Vector3 = field.target.body_center()
		if _last_id == body.get_instance_id() and delta > 0.0:
			var velocity := (pos - _last_position) / delta
			spheres.append({"position": pos, "radius": field.radius, "velocity": velocity,
					"water_height": field.level + field.lift})
		_last_id = body.get_instance_id()
		_last_position = pos
	if field:
		spheres.append_array(field.hulls.values())
		field.hulls.clear()
	for sphere in spheres:
		var sample: Dictionary = _samples.get(sphere.get("query_id", _last_id), {})
		if not sample.is_empty() and Engine.get_physics_frames() - sample.tick < 18:
			var disp: Vector4 = sample.AnimatedWavesLod
			sphere.displacement_xz = Vector2(disp.x, disp.z)
			sphere.water_height = field.level + disp.y
		if not sphere.has("_Weight"):
			sphere.merge(tuning.interaction, true)
	var batch: Dictionary = _requests
	_requests = {}
	var requests := PackedVector4Array()
	for request: Vector3 in batch.values():
		var at := Vector2(request.x, request.y)
		var minimum := clampi(floori(log(maxf(1.0, request.z * 0.5 / _texel)) / log(2.0)), 0, _max_slice)
		for offset in [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN]:
			var point: Vector2 = at + offset * 0.1
			requests.append(Vector4(point.x, point.y, minimum, 0))
	RenderingServer.call_on_render_thread(_step.bind(view_center, shadow_view, minf(delta, 0.1), spheres.slice(0, Solver.MAX_SPHERES),
			requests, batch, Engine.get_physics_frames()))


func _step(center: Vector2, view: PackedVector4Array, delta: float, spheres: Array, requests: PackedVector4Array, batch: Dictionary, tick: int) -> void:
	if not _sim.submit(delta, center, base_scale, requests, spheres, 0.0, view):
		push_error("Crest live dispatch failed")
		return
	if not requests.is_empty():
		_sim.request_readback(_receive.bind(batch, tick))


func _receive(bytes: PackedByteArray, batch: Dictionary, tick: int) -> void:
	if bytes.size() != 3 * 192 * batch.size():
		return
	var values := bytes.to_float32_array()
	var offset := 0
	var fields := {}
	for id in batch:
		var pos: Vector3 = batch[id]
		var result := {"tick": tick, "position": Vector2(pos.x, pos.y)}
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
		offset += 144
	_accept.call_deferred(tick, fields)


func _accept(tick: int, fields: Dictionary) -> void:
	if _closed:
		return

	for id in fields:
		if not _samples.has(id) or _samples[id].tick <= tick:
			var result: Dictionary = fields[id]
			var previous: Dictionary = _samples.get(id, {})
			var moving := Vector3.ZERO
			var history: Array = previous.get("history", [])
			if not previous.is_empty() and tick > previous.tick and tick - previous.tick < 18:
				var diff: Vector4 = result.AnimatedWavesLod - previous.AnimatedWavesLod
				moving = Vector3(diff.x, diff.y, diff.z) * Engine.physics_ticks_per_second / (tick - previous.tick)
			history.push_front(moving)
			history.resize(mini(3, history.size()))
			for velocity: Vector3 in history:
				if velocity.length_squared() < moving.length_squared():
					moving = velocity
			result.history = history
			result.surface_velocity = moving + Vector3(result.FlowLod.x, 0, result.FlowLod.y)
			_samples[id] = result
	for id in _samples.keys():
		if tick - _samples[id].tick >= 18:
			_samples.erase(id)


func close() -> void:
	_closed = true
	displacement.texture_rd_rid = RID()
	slopes.texture_rd_rid = RID()
	absorption.texture_rd_rid = RID()
	scattering.texture_rd_rid = RID()
	albedo.texture_rd_rid = RID()
	flow.texture_rd_rid = RID()
	RenderingServer.call_on_render_thread(_sim.close)
