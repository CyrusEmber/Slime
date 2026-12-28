extends SceneTree

const MaterialLibrary = preload("res://scripts/materials/material_library.gd")
const GRASS_SHADER := "res://assets/shaders/environment/islet_grass.gdshader"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var library := MaterialLibrary.new()
	if not library.load_config():
		quit(1)
		return
	var grass := library.get_material("beach_sedge")
	var rock := library.get_material("beach_stone")
	var ok := grass != null and rock != null and grass == library.get_material("beach_sedge")
	for id in library.responses:
		if id in ["slime_gel", "slime_rock"]:
			continue
		var material := library.get_material(id)
		for key in MaterialLibrary.FILM_KEYS:
			var bound: Variant = material.get_shader_parameter(key)
			ok = bound is float and is_equal_approx(bound, library.responses[id][key]) and ok
	for key in MaterialLibrary.FILM_KEYS:
		ok = not _accepts(library, {key: 1.1}) and ok
		ok = not _accepts(library, {key: -0.1}) and ok
	ok = library.get_material("missing") == null and ok
	ok = not _accepts(library, {"typo": 0.5}) and ok
	ok = not _accepts(library, {"rim_lift": 0.5}) and ok
	ok = not _accepts(library, {"roughness_dry": "0.5"}) and ok
	ok = not _accepts(library, {"roughness_dry": 0.5, "roughness_wet": 0.6}) and ok
	for key in ["snow_retention", "snow_slope", "wind_response", "wind_stiffness", "wet_darkening"]:
		ok = not _accepts(library, {key: 999.0}) and ok
	ok = not _accepts(library, {"wet_darkening": -0.5}) and ok
	ok = not _accepts(library, {"drying_rate": 0.8}) and ok
	var legacy := MaterialLibrary.new()
	var floats := {"snow_retention": 0.76, "snow_slope": 54.0, "wind_response": 0.4, "wind_stiffness": 0.2}
	ok = _accepts(legacy, floats) and ok
	for key in floats:
		ok = is_equal_approx(legacy.responses.test[key], floats[key]) and ok
		ok = is_equal_approx(legacy.get_material("test").get_shader_parameter(key), floats[key]) and ok
	ok = not legacy.configure({"test": {"shader": GRASS_SHADER, "uniforms": floats,
			"response": {"snow_retention": 0.2}}}) and ok
	ok = grass == library.get_material("beach_sedge") and ok
	ok = _check_selected_materials() and ok
	ok = is_equal_approx(grass.get_shader_parameter("roughness_dry"), 0.86) and ok
	ok = _response_is_monotonic(grass) and _response_is_monotonic(rock) and ok
	ok = _roughness_fraction(rock) < _roughness_fraction(grass) and ok
	ok = _profiles(library) and ok
	ok = _vegetation_lighting() and ok
	ok = _structure_shadows() and ok
	ok = _shader_domains() and ok

	var state := root.get_node("WetnessState")
	state.set_wetness(1.4)
	state.set_wetness(1.4)
	ok = state.get_wetness() == 1.0 and state.get_error_count() == 2 and ok
	state.set_wetness(NAN)
	ok = state.get_wetness() == 1.0 and state.get_error_count() == 3 and ok
	state.set_wetness(0.7)
	var previous_id := grass.get_instance_id()
	grass = null
	library = MaterialLibrary.new()
	ok = library.load_config() and ok
	ok = state.get_wetness() == 0.7 and ok
	ok = library.get_material("beach_sedge").get_instance_id() != previous_id and ok
	state.apply_initial({})
	ok = state.get_wetness() == 0.7 and ok
	state.apply_initial({"wetness": 0.0})
	ok = state.get_wetness() == 0.0 and state.get_error_count() == 3 and ok
	print("PASS_MATERIAL_WETNESS=", ok)
	quit(0 if ok else 1)


func _shader_domains() -> bool:
	# MSAA edge samples can extrapolate UVs and colours outside the triangle.
	# Rounded dot products can also exceed one before the rim power.
	var guards := {
		preload("res://assets/shaders/grass.gdshader"): "pow(clamp(UV.y, 0.0, 1.0),",
		preload("res://scripts/hero1/hero1_wool.gdshader"): "upper ? clamp(COLOR.r, 0.0, 1.0)",
		preload("res://assets/shaders/environment/weather_bolt.gdshader"): "sqrt(max(pulse * COLOR.g, 0.0))",
		preload("res://assets/shaders/slime_stone_core.gdshader"): "clamp(dot(normal, VIEW), 0.0, 1.0)",
		preload("res://assets/shaders/flower.gdshader"): "clamp(dot(NORMAL, normalize(VIEW)), 0.0, 1.0)",
	}
	var ok := true
	for shader: Shader in guards:
		if guards[shader] not in shader.code:
			push_error("Missing shader input guard in " + shader.resource_path)
			ok = false
	return ok


func _structure_shadows() -> bool:
	var source := preload("res://assets/shaders/environment/weather_solid.gdshaderinc").code
	var structure := source.find("#ifdef SHORE_STRUCTURE", source.find("void fragment()"))
	var cut := source.find("discard;", structure)
	var guard := source.find("if (!IN_SHADOW_PASS) {", structure)
	return structure >= 0 and cut > structure and guard > cut and guard < source.find("#endif", structure) \
			and guard < source.find("rain_film(") and source.count("discard;") == 1


func _vegetation_lighting() -> bool:
	var cover := preload("res://assets/shaders/environment/valley_cover.gdshader").code
	var foliage := preload("res://assets/shaders/environment/beach_foliage.gdshaderinc").code
	# The profiling variant assumes every vertex is on a positive-width card.
	# Never apply it to the shared material used by mixed and distant crowns.
	var mixed := preload("res://assets/shaders/environment/tree_foliage.gdshader").code
	var cards := preload("res://assets/shaders/environment/tree_cards.gdshader").code
	if "CANOPY_CARDS_ONLY" in mixed or "#define CANOPY_CARDS_ONLY" not in cards \
			or cards.replace("\r", "").replace("#define CANOPY_CARDS_ONLY\n", "").strip_edges() != mixed.replace("\r", "").strip_edges():
		return false
	var harvest := preload("res://assets/shaders/environment/harvest.gdshader").code
	var clip := cover.find("discard;", cover.find("void fragment()"))
	var shading := cover.find("if (!IN_SHADOW_PASS) {")
	if clip < 0 or shading <= clip or shading >= cover.find("surface_history(world_pos,") \
			or cover.find("wind_offset(") < 0 or cover.find("wind_offset(") >= clip:
		return false
	# Both atlas paths and the shrinking burn silhouette must still write
	# exactly the same coverage before skipping surface weather in shadows.
	var card := foliage.find("if (!IN_SHADOW_PASS)", foliage.find("void fragment()"))
	var leaf := foliage.find("if (!IN_SHADOW_PASS)", card + 1)
	var cut := foliage.find("if (mask < (willow ? 0.34 : 0.50)")
	var atlas := foliage.find("if (spray.a < 0.4) { discard; }")
	var rim := foliage.find("if (burn_back > 0.0 && rim < 0.0) { discard; }")
	if cut < 0 or card <= cut or card >= foliage.find("surface_history(pos,") \
			or atlas <= card or rim <= atlas or leaf <= rim or leaf >= foliage.find("surface_history(p,"):
		return false
	# Backlighting must work under local lights after sunset, even at MSAA edges.
	if "BACKLIGHT" not in foliage or "BACKLIGHT" not in cover:
		return false
	if "island_sun" in cover or "max(COLOR.rgb, vec3(0.0))" not in cover:
		return false
	for line in cover.split("\n"):
		var statement := line.strip_edges()
		if statement.begins_with("EMISSION") and statement != "EMISSION = gel_focus(world_pos, up, ALBEDO);":
			return false
	for line in foliage.split("\n"):
		if line.strip_edges().begins_with("EMISSION") and "ember" not in line:
			return false
	return "uniform float extra_glow = 0.0;" in harvest and "EMISSION = ALBEDO * extra_glow;" in harvest


func _accepts(library: MaterialLibrary, uniforms: Dictionary) -> bool:
	return library.configure({"test": {"shader": GRASS_SHADER, "uniforms": uniforms}})


func _profiles(library: MaterialLibrary) -> bool:
	for id in library.responses:
		var material := library.get_material(id)
		var profile: Dictionary = library.responses[id]
		var wet: float = material.get_shader_parameter("roughness_wet")
		var dry: float = material.get_shader_parameter("roughness_dry")
		if wet != profile.roughness_wet or wet > dry or profile.size() != MaterialLibrary.RESPONSE_DEFAULTS.size():
			return false
	if not is_equal_approx(library.responses.beach_stone.wet_darkening, 0.57):
		return false
	if not is_equal_approx(library.responses.islet_sand.wet_darkening, 0.28):
		return false
	var copy := MaterialLibrary.new()
	var input := {"shader": GRASS_SHADER, "uniforms": {"roughness_dry": 0.85},
			"response": {"roughness_wet": 0.48, "wet_darkening": 0.21}}
	if not copy.configure({"test": input}) or input.uniforms.has("roughness_wet"):
		return false
	if not is_equal_approx(copy.get_material("test").get_shader_parameter("albedo_scale_wet"), 0.79):
		return false
	input.response.roughness_wet = 0.88
	return not copy.configure({"test": input}) and copy.responses.test.roughness_wet == 0.48


func _check_selected_materials() -> bool:
	var library := MaterialLibrary.new()
	var entries := {
		"islet_grass": {"shader": GRASS_SHADER},
		"pcg_grass": {"shader": GRASS_SHADER, "uniforms": {"typo": 0.5}},
	}
	if not library.configure(entries, ["islet_grass"]):
		return false
	var grass := library.get_material("islet_grass")
	return (grass != null and not library.has_material("pcg_grass")
			and not library.configure(entries)
			and not library.configure(entries, ["islet_sand"])
			and grass == library.get_material("islet_grass"))


func _response_is_monotonic(material: ShaderMaterial) -> bool:
	for name: String in ["roughness", "albedo_scale"]:
		var dry: float = material.get_shader_parameter(name + "_dry")
		var wet: float = material.get_shader_parameter(name + "_wet")
		var previous := dry
		for step in range(1, 11):
			var current := lerpf(dry, wet, step / 10.0)
			if current > previous:
				return false
			previous = current
		if name == "roughness" and wet >= dry:
			return false
	return true


func _roughness_fraction(material: ShaderMaterial) -> float:
	var dry: float = material.get_shader_parameter("roughness_dry")
	var wet: float = material.get_shader_parameter("roughness_wet")
	return lerpf(dry, wet, 0.5) / dry
