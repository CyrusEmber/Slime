extends RefCounted

const CONFIG_PATH := "res://data/materials.json"
const WETNESS_ENDPOINTS := [
	["roughness_dry", "roughness_wet"],
	["albedo_scale_dry", "albedo_scale_wet"],
]

var _materials: Dictionary[String, ShaderMaterial] = {}


func load_config(path := CONFIG_PATH, material_ids: Array[String] = []) -> bool:
	return configure(JSON.parse_string(FileAccess.get_file_as_string(path)), material_ids)


func configure(entries: Variant, material_ids: Array[String] = []) -> bool:
	if not entries is Dictionary:
		return _invalid("<table>", "expected an object")
	var materials: Dictionary[String, ShaderMaterial] = {}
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

		var uniforms: Variant = entry.get("uniforms", {})
		if not uniforms is Dictionary:
			return _invalid(id, "uniforms: expected an object")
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
		materials[id] = material
	_materials = materials
	return true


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
