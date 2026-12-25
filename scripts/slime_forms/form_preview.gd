extends TextureRect

## A separate world keeps the portrait out of gameplay physics and the follow camera.
const Armor := preload("res://scripts/slime_forms/stone_armor.gd")
const Core := preload("res://scripts/slime_forms/stone_core.gd")
const Rock := preload("res://scripts/slime_forms/rock_surface.gd")

var _viewport := SubViewport.new()
var _model := Node3D.new()


func _ready() -> void:
	size = Vector2(236, 200)
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_viewport.size = Vector2i(472, 400)
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)
	texture = _viewport.get_texture()
	var camera := Camera3D.new()
	camera.position = Vector3(0, 0.85, 4)
	camera.rotation.x = -0.21
	camera.fov = 36
	_viewport.add_child(camera)
	for angle in [-0.55, 1.8]:
		var light := DirectionalLight3D.new()
		light.rotation = Vector3(-0.65, angle, 0)
		light.light_energy = 1.6 if angle < 0 else 0.85
		_viewport.add_child(light)
	_viewport.add_child(_model)


func clear() -> void:
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	for child in _model.get_children():
		child.queue_free()


func display(id: String, profile: Dictionary) -> void:
	if DisplayServer.get_name() == "headless":
		return
	clear()
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	if id == "rock":
		_model.add_child(Rock.build(profile.visual.solid, 1.0))
	elif id in ["stone", "resonance"]:
		var visual: Dictionary = profile.visual
		_model.add_child(Armor.build(visual.armor, 1.0))
		var core := Core.new()
		core.setup(visual.core, visual.blink, visual.impact, 1.0)
		_model.add_child(core)
		if id == "resonance":
			var hoop := TorusMesh.new()
			hoop.inner_radius = 1.03
			hoop.outer_radius = 1.12
			_part(hoop, Color("ffdc9d")).rotation.z = 0.6
	else:
		# The live soft bodies require a running simulation. Use a compact gel likeness.
		var tint := Color("d0e7ed") if id == "primitive" else Color("78bfeb")
		_part(SphereMesh.new(), Color("ee8847") if id == "fire" else tint).scale = Vector3(2, 1.82, 2)
		for side in [-1, 1]:
			var eye := _part(SphereMesh.new(), Color("172f39"))
			eye.position = Vector3(side * 0.38, 0.1, 0.91)
			eye.scale = Vector3(0.16, 0.23, 0.1)
			var glint := _part(SphereMesh.new(), Color.WHITE)
			glint.position = eye.position + Vector3(-0.018, 0.04, 0.045)
			glint.scale = Vector3.ONE * 0.05


func _part(mesh: PrimitiveMesh, tint: Color) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.roughness = 0.24
	mesh.material = material
	part.mesh = mesh
	_model.add_child(part)
	return part
