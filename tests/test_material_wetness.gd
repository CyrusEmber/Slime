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
	ok = library.get_material("missing") == null and ok
	ok = not _accepts(library, {"typo": 0.5}) and ok
	ok = not _accepts(library, {"rim_lift": 0.5}) and ok
	ok = not _accepts(library, {"roughness_dry": "0.5"}) and ok
	ok = not _accepts(library, {"roughness_dry": 0.5, "roughness_wet": 0.6}) and ok
	ok = grass == library.get_material("beach_sedge") and ok
	ok = _check_selected_materials() and ok
	ok = is_equal_approx(grass.get_shader_parameter("roughness_dry"), 0.86) and ok
	ok = _response_is_monotonic(grass) and _response_is_monotonic(rock) and ok
	ok = _roughness_fraction(rock) < _roughness_fraction(grass) and ok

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
	print("PASS_MATERIAL_WETNESS=", ok)
	quit(0 if ok else 1)


func _accepts(library: MaterialLibrary, uniforms: Dictionary) -> bool:
	return library.configure({"test": {"shader": GRASS_SHADER, "uniforms": uniforms}})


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
		for step in range(1, 10):
			var current := lerpf(dry, wet, step / 9.0)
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
