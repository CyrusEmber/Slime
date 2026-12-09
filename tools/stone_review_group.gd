extends RefCounted

const PropMeshes = preload("res://scripts/gen/props.gd")

static func build() -> Array[MeshInstance3D]:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.95
	var rng := RandomNumberGenerator.new()
	rng.seed = 824
	var positions := [Vector3.ZERO, Vector3(0.64, 0, 0.15), Vector3(-0.53, 0, -0.38)]
	var sizes := [1.0, 0.67, 0.76]
	var stones: Array[MeshInstance3D] = []
	for i in positions.size():
		var stone := MeshInstance3D.new()
		stone.mesh = PropMeshes.make_shore_stone(rng)
		stone.material_override = material
		stone.position = positions[i]
		stone.scale *= float(sizes[i])
		stone.rotation.y = i * 1.07
		stones.append(stone)
	return stones
