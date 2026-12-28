extends "res://tests/batch_case.gd"

const Preset := preload("res://scripts/gen/preset.gd")


# Check live property types after the script, mesh or shader installs its fields.
class CheckedPreset extends Preset:
	func _assign(target: Object, key: String, value: Variant) -> String:
		for field in target.get_property_list():
			if field.name != key:
				continue
			var expected: int = field.type
			if expected in [TYPE_FLOAT, TYPE_INT] and typeof(value) in [TYPE_INT, TYPE_FLOAT]:
				if expected == TYPE_INT and value != int(value):
					return "expected integer"
			elif expected != TYPE_NIL and typeof(value) != expected:
				return "expected " + type_string(expected)
			if expected == TYPE_OBJECT:
				var types := String(field.class_name).split(",", false)
				if not types.is_empty() and not Array(types).any(value.is_class):
					return "expected " + str(types)
			return super(target, key, value)
		return "unknown property"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var builder := CheckedPreset.new()
	var ok := true
	var slime := Preset.build("tunable_slime") as SoftBody3D
	if slime == null:
		ok = false
	else:
		var material := slime.get_surface_override_material(0) as ShaderMaterial
		ok = material != null and material.get_shader_parameter("base_color") is Color
		slime.free()
	for file in DirAccess.get_files_at("res://data/presets"):
		if file.get_extension() != "json":
			continue
		var instance := builder.assemble(file.get_basename())
		if instance == null:
			printerr(builder.error)
			ok = false
		else:
			instance.free()
	var fixtures := {
		"cycle": [{"name": "A", "preset": "nested"}],
		"nested": [{"name": "B", "preset": "cycle"}],
		"bad_key": [{"name": "A", "type": "Node", "properties": {"typo": 1}}],
		"broken_ref": [{"name": "A", "type": "Node", "properties": {"script": {"ref": "missing"}}}],
		"bad_parent": [{"name": "A", "type": "Node"}, {"name": "B", "parent": "X", "type": "Node"}],
		"bad_type": [{"name": "A", "type": "Node3D", "properties": {"position": "oops"}}],
	}
	for key in ["cycle", "bad_key", "broken_ref", "bad_parent", "bad_type"]:
		var invalid := builder.assemble(key, fixtures)
		if invalid != null or key not in builder.error:
			ok = false
			printerr(key, " ", builder.error)
			if invalid != null:
				invalid.free()
	print("PASS_presets=", ok)
	_case_done(0 if ok else 1)
