extends RefCounted

const CONFIG_PATH := "res://data/materials.json"
const WETNESS_ENDPOINTS := [
	["roughness_dry", "roughness_wet"],
	["albedo_scale_dry", "albedo_scale_wet"],
]

const RESPONSE_DEFAULTS := {
	"wet_darkening": 0.0, "roughness_wet": 1.0, "drying_rate": 0.075, "snow_retention": 0.0,
	"snow_slope": 90.0, "wind_response": 0.0, "wind_stiffness": 0.5,
	"absorption": 0.0, "film_strength": 0.0, "film_roughness": 1.0, "film_specular": 0.5,
	"puddle_retention": 0.0, "runoff_strength": 0.0, "droplet_retention": 0.0, "impact_strength": 0.0,
}
const FILM_KEYS := ["absorption", "film_strength", "film_roughness", "film_specular",
		"puddle_retention", "runoff_strength", "droplet_retention", "impact_strength"]

var _materials: Dictionary[String, ShaderMaterial] = {}
var _dry_shaders: Dictionary[Shader, Shader] = {}
var responses := {}


func load_config(path := CONFIG_PATH, material_ids: Array[String] = []) -> bool:
	return configure(JSON.parse_string(FileAccess.get_file_as_string(path)), material_ids)


func configure(entries: Variant, material_ids: Array[String] = []) -> bool:
	if not entries is Dictionary:
		return _invalid("<table>", "expected an object")
	var materials: Dictionary[String, ShaderMaterial] = {}
	var profiles := {}
	var ids: Array = entries.keys() if material_ids.is_empty() else material_ids
	for id: String in ids:
		if not entries.has(id):
			return _invalid(id, "required material is missing")
		var entry: Variant = entries[id]
		if not entry is Dictionary:
			return _invalid(id, "expected an object")
		var path: Variant = entry.get("shader")
		if not path is String or not path.begins_with("res://") or not ResourceLoader.exists(path):
			return _invalid(id, "shader: expected a res:// shader resource")
		var shader := load(path) as Shader
		if shader == null or shader.get_mode() != Shader.MODE_SPATIAL:
			return _invalid(id, "shader: expected a spatial shader")

		if not entry.get("uniforms", {}) is Dictionary:
			return _invalid(id, "uniforms: expected an object")
		if not entry.get("response", {}) is Dictionary:
			return _invalid(id, "response: expected an object")
		var uniforms: Dictionary = entry.get("uniforms", {}).duplicate()
		var response: Dictionary = entry.get("response", {}).duplicate()
		# Legacy float uniforms must take the same validation and CPU path as response.
		for key in RESPONSE_DEFAULTS:
			if not uniforms.has(key) or key == "roughness_wet":
				continue
			if key == "drying_rate":
				return _invalid(id, "uniforms.drying_rate: use response for simulation values")
			if response.has(key):
				return _invalid(id, "response.%s: duplicate response" % key)
			response[key] = uniforms[key]
			uniforms.erase(key)
		if response.has("roughness_wet"):
			if uniforms.has("roughness_wet"):
				return _invalid(id, "response.roughness_wet: duplicate wet response")
			uniforms.roughness_wet = response.roughness_wet
		var declared := {}
		for parameter: Dictionary in shader.get_shader_uniform_list():
			declared[String(parameter["name"])] = parameter["type"]
		var material := ShaderMaterial.new()
		material.shader = shader
		for name: String in uniforms:
			var value: Variant = uniforms[name]
			if declared.get(name) != TYPE_FLOAT:
				return _invalid(id, "uniforms.%s: expected a declared float uniform" % name)
			if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(value)):
				return _invalid(id, "uniforms.%s: expected a finite number" % name)
			material.set_shader_parameter(name, float(value))
		if not _validate_wetness(id, uniforms):
			return false
		var profile := RESPONSE_DEFAULTS.duplicate()
		# Resolve the existing endpoints without multiplying their colour loss into the shader twice.
		if uniforms.has("roughness_wet"):
			profile.roughness_wet = float(uniforms.roughness_wet)
		if uniforms.has("sand_darkening"):
			profile.wet_darkening = float(uniforms.sand_darkening)
		elif uniforms.has("albedo_scale_wet") and uniforms.albedo_scale_dry > 0:
			profile.wet_darkening = 1.0 - float(uniforms.albedo_scale_wet) / uniforms.albedo_scale_dry
		for key in response:
			if key == "roughness_wet":
				continue
			var value: Variant = response[key]
			var path_key := "response.%s" % key
			if not profile.has(key):
				return _invalid(id, path_key + ": unknown response")
			if uniforms.has(key) or (key == "wet_darkening" and (
					uniforms.has("sand_darkening") or uniforms.has("albedo_scale_wet"))):
				return _invalid(id, path_key + ": duplicate wet response")
			if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(value)):
				return _invalid(id, path_key + ": expected a finite number")
			var upper := 90.0 if key == "snow_slope" else 1.0
			if key == "drying_rate":
				upper = INF
			if value < 0.0 or value > upper or (key == "drying_rate" and value == 0):
				return _invalid(id, path_key + ": outside response range")
			if key != "drying_rate":
				var binding: String = key
				if key == "wet_darkening":
					if declared.has("sand_darkening"):
						binding = "sand_darkening"
					elif declared.has("albedo_scale_wet"):
						binding = "albedo_scale_wet"
				if declared.get(binding) != TYPE_FLOAT:
					return _invalid(id, path_key + ": expected a declared float uniform")
				material.set_shader_parameter(binding, 1.0 - value if binding == "albedo_scale_wet" else float(value))
			profile[key] = float(value)
		profiles[id] = profile
		materials[id] = material
	_materials = materials
	_dry_shaders.clear()
	responses = profiles
	return true


## Cache by source so the low and full meadow contact periods stay distinct.
## Keep the material itself (textures, instance bindings and live uniforms).
func vegetation_shader(source: Shader, dry: bool) -> Shader:
	var original: Shader = _dry_shaders.find_key(source)
	if not dry:
		return original if original else source
	if original:
		return source
	if not _dry_shaders.has(source):
		var variant := Shader.new()
		variant.code = "#define DRY_VEGETATION\n" + source.code
		_dry_shaders[source] = variant
	return _dry_shaders[source]


## A separate shader can share a finish without changing the shader on
## existing users. Register before weather captures the fixed surfaces.
func add_variant(id: String, source: String, shader: Shader) -> ShaderMaterial:
	var variant := get_material(source).duplicate() as ShaderMaterial
	variant.shader = shader
	_materials[id] = variant
	responses[id] = responses[source].duplicate()
	return variant


## Custom optical passes keep their own shader and dry appearance.
func apply_response(material: ShaderMaterial, id: String) -> void:
	var profile: Dictionary = responses[id]
	for key in ["wet_darkening", "roughness_wet", "snow_retention", "snow_slope"]:
		material.set_shader_parameter(key, profile[key])
	if not id.begins_with("slime_"):
		for key in FILM_KEYS:
			material.set_shader_parameter(key, profile[key])
	elif id == "slime_rock":
		material.set_shader_parameter("legacy_splash", true)


func has_material(id: String) -> bool:
	return _materials.has(id)


func get_material(id: String) -> ShaderMaterial:
	if not has_material(id):
		push_error("Unknown material id '%s'" % id)
		return null
	return _materials[id]


func _validate_wetness(id: String, uniforms: Dictionary) -> bool:
	var darkening := float(uniforms.get("sand_darkening", 0.0))
	if darkening < 0.0 or darkening > 1.0:
		return _invalid(id, "uniforms.sand_darkening: expected 0..1")
	for pair: Array in WETNESS_ENDPOINTS:
		if not uniforms.has(pair[0]) and not uniforms.has(pair[1]):
			continue
		var dry := float(uniforms.get(pair[0], -1.0))
		var wet := float(uniforms.get(pair[1], -1.0))
		if dry < 0.0 or dry > 1.0:
			return _invalid(id, "uniforms.%s: expected 0..1" % pair[0])
		if wet < 0.0 or wet > dry:
			return _invalid(id, "uniforms.%s: expected 0..%s" % [pair[1], dry])
	return true


func _invalid(id: String, reason: String) -> bool:
	push_error("Material '%s': %s" % [id, reason])
	return false
