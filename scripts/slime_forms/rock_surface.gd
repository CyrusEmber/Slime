@tool
extends RefCounted

const STONE_BODY := &"StoneBody"
const SUPPORT_VERTICES := &"_rock_support_vertices"


static func invalid_field(config: Dictionary) -> String:
	var model: Variant = config.get("model")
	if (not model is String or not model.begins_with("res://")
			or not ResourceLoader.exists(model, "PackedScene")):
		return "model"
	var state := (load(model) as PackedScene).get_state()
	var has_stone := false
	for index in state.get_node_count():
		if state.get_node_name(index) == STONE_BODY and state.get_node_type(index) == &"MeshInstance3D":
			has_stone = true
			break
	if not has_stone:
		return "model"
	if not config.get("material") is Dictionary:
		return "material"
	var material: Dictionary = config.material
	var color: Variant = material.get("tint")
	if not color is String or not Color.html_is_valid(color) or Color(color).a < 1.0:
		return "material.tint"
	var roughness: Variant = material.get("roughness")
	if (not (roughness is float or roughness is int) or not is_finite(roughness)
			or roughness < 0.0 or roughness > 1.0):
		return "material.roughness"
	return ""


static func build(config: Dictionary, radius_m: float) -> Surface:
	var rock := Surface.new()
	rock.name = "RockSurface"
	rock.scale = Vector3.ONE * radius_m
	var model := (load(config.model) as PackedScene).instantiate() as Node3D
	rock.add_child(model)
	rock.stone = model.find_child(STONE_BODY, true, false) as MeshInstance3D
	var mesh := rock.stone.mesh
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for index in part.mesh.get_surface_count():
			var material := part.mesh.surface_get_material(index).duplicate() as StandardMaterial3D
			# The scene importer preserves COLOR_0 but leaves vertex albedo disabled.
			material.vertex_color_use_as_albedo = true
			if part == rock.stone:
				material.albedo_color *= Color(config.material.tint)
				material.roughness = config.material.roughness
			part.set_surface_override_material(index, material)
	if not mesh.has_meta(SUPPORT_VERTICES):
		# Only convex hull vertices can contribute to support along a direction.
		mesh.set_meta(SUPPORT_VERTICES, mesh.create_convex_shape().points)
	var mesh_to_surface := Transform3D.IDENTITY
	var ancestor: Node3D = rock.stone
	while ancestor != rock:
		mesh_to_surface = ancestor.transform * mesh_to_surface
		ancestor = ancestor.get_parent_node_3d()
	var hull: PackedVector3Array = mesh.get_meta(SUPPORT_VERTICES)
	rock.support_vertices = mesh_to_surface * hull
	rock.align_to_support(Vector3.UP)
	return rock


class Surface extends Node3D:
	var stone: MeshInstance3D
	var support_vertices: PackedVector3Array


	func align_to_support(local_up: Vector3) -> void:
		var lowest := 0.0
		for vertex in support_vertices:
			lowest = minf(lowest, vertex.dot(local_up))
		# Put the sculpted sole on the tangent plane of the rolling collider.
		position = -local_up * (1.0 + lowest) * scale.x
