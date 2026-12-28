extends RefCounted
## Native mesh data and local transforms only. Never serialize a live wearer.
const Vespers := preload("res://scripts/hero1/hero1_vespers.gd")
const Necklace := preload("res://scripts/hero1/hero1_necklace.gd")


static func mount(hero: Node3D, resource: Resource, cloth: Node) -> Node3D:
	hero.version = resource.get_meta("version")
	hero.digest = resource.get_meta("digest")
	hero.has_baked_ao = resource.get_meta("ao")
	for row in resource.get_meta("body"):
		_attach(hero, row, cloth)
	var chain := Node3D.new()
	for row in resource.get_meta("chain"):
		_attach(chain, row, null)
	hero.wearable = Necklace.new()
	hero.get_node("Torso").add_child(hero.wearable)
	if not hero.wearable.fit(chain, resource.get_meta("rest")):
		return null
	var sword := hero.get_node("Torso/Vespers") as Node3D
	if sword.has_node("01b · Ash | 灰烬剑身"):
		Vespers.bind_blade(sword, resource.get_meta("emission_scale"))
	Vespers.activate(hero, sword)
	return sword


static func _attach(parent: Node3D, row: Dictionary, cloth: Node) -> void:
	var node: Node3D
	if row.has("mesh"):
		var part := MeshInstance3D.new()
		part.mesh = row.mesh
		part.cast_shadow = row.shadow
		part.material_override = row.material
		for i in row.overrides:
			var material: Material = row.overrides[i]
			# Weather and cloth uniforms are mutable per wearer.
			if material is ShaderMaterial:
				material = material.duplicate()
				if cloth and row.fabric:
					cloth.bind_motion(part, material)
			part.set_surface_override_material(i, material)
		if row.has("tint"):
			part.set_instance_shader_parameter("weather_tint", row.tint)
		node = part
	else:
		node = Node3D.new()
	node.name = row.label
	node.transform = row.pose
	node.visible = row.visible
	parent.add_child(node)
	for child in row.children:
		_attach(node, child, cloth)
