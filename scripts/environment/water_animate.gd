extends Node

@export var animate := false

var _elapsed := 0.0

func _process(delta: float) -> void:
	if not animate:
		return
	_elapsed += delta
	var host := get_parent() as MeshInstance3D
	if host == null:
		return
	var mat := host.material_override as ShaderMaterial
	if mat:
		mat.set_shader_parameter("water_phase", _elapsed)
