extends Node3D
## Bind the board's latest, unskinned assembly in character space (+Z forward).
const Fabric := preload("res://scripts/hero1/hero1_cloth.gd")
const FACE := preload("res://assets/shaders/hero1_hollow.gdshader")
const HALO := preload("res://assets/shaders/hero1_halo.gdshader")
const COIF_SURFACE := 3
const Necklace := preload("res://scripts/hero1/hero1_necklace.gd")
const CAPE_SHADER := preload("res://scripts/hero1/hero1_assembly_cloth.gdshader")
const Files := preload("res://addons/hero1_export/files.gd")
const PAULDRON_INLAY := preload("res://assets/textures/hero1/pauldron_inlay.res")
const LIMBS := ["Thigh", "Knee", "Shin", "Boot", "Upper", "Forearm"]
const FINISH_TRIAL := "res://production/.local/hero1/assembly/finish-v14/"

# The texture-free board GLB omits roughness driven by Blender node groups.
# These are the Principled input values in the assembly, before wear variation.
const STEEL_ROUGHNESS := {
	"Knee": 0.389, "Elbow": 0.391, "Shoulder": 0.400, "Forearm": 0.401,
	"Greave": 0.409, "Upper": 0.415, "Boot": 0.420, "Hand": 0.422,
	"Torso": 0.428, "Skirt": 0.430, "Thigh": 0.447,
}
const TRIM_ROUGHNESS := {
	"Bevel": 0.247, "Burnished studs": 0.285, "Inlay": 0.292, "Rolled gold": 0.319,
	"Scuff": 0.451, "Line cut": 0.49, "Underplate": 0.54,
}
const INLAY := Color("866841")
const GILT := {
	"Inlay": INLAY, "Rolled gold": Color("a88457"), "Bevel": Color("d9bb8d"),
	"Burnished studs": Color("b29368"), "Burnished joint": Color("99754c"),
	"Drawn gold": Color("ad8955"), "Antique gold": Color("997344"),
	"Burnished bevel": Color("d9b880"),
}
# Per-piece patina keeps shared upper and lower finishes on the same material.
const LOWER_PATINA := {
	"Thigh": 0.72, "Knee": 0.91, "Shin": 0.69, "Boot": 0.72,
}

var version: String
var digest: String
var wearable: Necklace
var has_baked_ao := false
var steel_finish: Texture2D
var prepared := {}


func load_latest(bare: bool, cloth: Fabric, dressed := true) -> bool:
	var imported: Dictionary = prepared.get("assembly", {})
	var selected: Dictionary = Files.resolve("assembly") if imported.is_empty() else imported.selected
	if selected.is_empty():
		return false
	version = selected.version
	digest = selected.digest
	var file: String = selected.file
	var args := OS.get_cmdline_user_args()
	var bake := OS.is_debug_build() and args.has("--hero1-finish")
	var trial := bake or (OS.is_debug_build() and args.has("--hero1-shoulders"))
	if trial:
		file = FINISH_TRIAL + ("armor.glb" if bake else "shoulders.glb")
	var doc: GLTFDocument = GLTFDocument.new() if imported.is_empty() else imported.doc
	var state: GLTFState = GLTFState.new() if imported.is_empty() else imported.state
	if imported.is_empty() and doc.append_from_file(file, state) != OK:
		return false
	var extras: Dictionary = state.json.asset.get("extras", {})
	has_baked_ao = extras.has("hero1_ao")
	var moving_caps: bool = extras.get("moving_caps", false)
	if trial:
		if not moving_caps or extras.get("source_sha256") != digest or bake != has_baked_ao:
			push_error("Incompatible local armor trial")
			return false
		selected.meshes = state.json.meshes.size()
		if bake:
			var pixels := FileAccess.get_file_as_bytes(FINISH_TRIAL + "steel.rgba")
			if pixels.size() != 960 * 960 * 4:
				return false
			var texture := Image.create_from_data(960, 960, false, Image.FORMAT_RGBA8, pixels)
			if texture.generate_mipmaps() != OK:
				return false
			steel_finish = ImageTexture.create_from_image(texture)
	if dressed:
		for material in state.get_materials():
			if material is StandardMaterial3D:
				if has_baked_ao:
					# The bake stores visibility in alpha. It is never paint or transparency.
					material.vertex_color_use_as_albedo = false
				_restore_polish(material)
				_dress_metal(material)
	var model := doc.generate_scene(state)
	if selected.batched:
		preload("res://scripts/hero1/hero1_shadow.gd").attach(state)
	add_child(model)
	for joint in ["Torso", "Visor"] + LIMBS:
		_joint(joint)
		if joint in LIMBS:
			_joint(joint + "R")
	var chain := Node3D.new()
	if moving_caps:
		for label in ["Shoulder", "ShoulderR"]:
			var cap := Node3D.new()
			cap.name = label
			get_node("Torso").add_child(cap)
	add_child(chain)
	var coif: MeshInstance3D
	var count := 0
	var fabrics := 0
	# Godot replaces the dots in Blender names with underscores.
	for node: Dictionary in state.json.nodes:
		if not node.has("mesh"):
			continue
		var label: String = node.name
		var part := model.get_node_or_null(label.validate_node_name()) as MeshInstance3D
		if not part:
			push_error("Missing assembly mesh " + label)
			return false
		count += 1
		if label.get_slice(" | ", 0) in ["Chain", "Bail", "Sun", "Flame", "Spear", "Seat"]:
			part.reparent(chain, false)
			continue
		if label == "11 | Upper arms | Rubs and nicks":
			_split_wear(part, "Upper")
			continue
		if moving_caps and label == "10 | Pauldrons | Rubs and nicks":
			_split_wear(part, "Torso/Shoulder")
			continue
		var joint := _group(label)
		if moving_caps and joint == "Torso" and label.get_slice(".", 0) in ["L", "R", "Filigree | Shoulder", "Pauldron"]:
			joint = "Torso/ShoulderR" if label.begins_with("R.") or label.ends_with(".R") else "Torso/Shoulder"
		if joint.is_empty():
			push_error("Unassigned assembly mesh: " + label)
			return false
		if dressed and LOWER_PATINA.has(joint):
			var shade: float = LOWER_PATINA[joint]
			part.set_instance_shader_parameter("weather_tint", Color(shade, shade, shade))
		if joint in LIMBS and (part.transform * part.get_aabb().get_center()).x < 0.0:
			joint += "R"
		part.reparent(get_node(joint), false)
		if dressed and label == "Pauldron.R":
			_apply_pauldron_inlay(part, has_baked_ao)
		if label == "Helm.Coif":
			coif = part
		if dressed and label == "Helm.Visor":
			shade_cheeks(part)
		if label == "Hood" or label.begins_with("Cape | "):
			fabrics += 1
			if dressed:
				_fabric(part, cloth, label)
	model.free()
	if count != selected.meshes or not coif or fabrics != 3:
		push_error("Incomplete Hero1 assembly " + version)
		return false
	for joint in LIMBS:
		for suffix in ["", "R"]:
			if not get_node(joint + suffix).get_child_count():
				push_error("Missing joint group " + joint + suffix)
				return false
	if dressed:
		light_visor(coif, 0)
	print_verbose("Hero1 assembly ", version, " ", digest, " batched=", selected.batched, " meshes=", count, " necklace=", chain.get_child_count())
	if bare:
		chain.free()
		return true
	if chain.get_child_count() != 42:
		push_error("Unexpected necklace in " + version)
		return false
	wearable = Necklace.new()
	get_node("Torso").add_child(wearable)
	remove_child(chain)
	return wearable.fit(chain)


static func _apply_pauldron_inlay(part: MeshInstance3D, baked_ao := false) -> void:
	var original := part.mesh.surface_get_arrays(0)
	if hash(original[Mesh.ARRAY_VERTEX]) != PAULDRON_INLAY.get_meta("source_positions") \
			or hash(original[Mesh.ARRAY_INDEX]) != PAULDRON_INLAY.get_meta("source_indices"):
		push_warning("Right shoulder geometry changed. Rebuild with tools/bake-hero1-inlay.ps1")
		return
	var fitted := PAULDRON_INLAY.duplicate() as ArrayMesh
	if baked_ao:
		# The offline UV split preserves triangle order, but duplicates seam vertices.
		var arrays := fitted.surface_get_arrays(0)
		var source: PackedColorArray = original[Mesh.ARRAY_COLOR]
		var before: PackedInt32Array = original[Mesh.ARRAY_INDEX]
		var after: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var colors := PackedColorArray()
		colors.resize(arrays[Mesh.ARRAY_VERTEX].size())
		for corner in before.size():
			colors[after[corner]] = source[before[corner]]
		arrays[Mesh.ARRAY_COLOR] = colors
		fitted.clear_surfaces()
		fitted.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var steel := part.get_active_material(0) as StandardMaterial3D
	fitted.surface_set_material(0, steel)
	for i in range(1, part.mesh.get_surface_count()):
		fitted.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, part.mesh.surface_get_arrays(i))
		fitted.surface_set_material(i, part.get_active_material(i))
	part.mesh = fitted
	var finish := ShaderMaterial.new()
	finish.shader = preload("res://assets/shaders/environment/hero1_inlay.gdshader")
	finish.set_shader_parameter("gold_mask", PAULDRON_INLAY.get_meta("gold_mask"))
	finish.set_shader_parameter("inlay_tint", INLAY)
	finish.set_shader_parameter("plate_polish", 1.0)
	finish.set_shader_parameter("base_tint", steel.albedo_color)
	finish.set_shader_parameter("roughness_dry", steel.roughness)
	finish.set_shader_parameter("metal", steel.metallic)
	finish.set_shader_parameter("wearer_weather", Vector4(0, 0, 1, 0))
	part.set_surface_override_material(0, finish)


## Blender numbers duplicated finishes independently of left/right region names.
static func finish_name(material: StandardMaterial3D) -> String:
	return material.resource_name.get_slice(" | ", 1).get_slice(".", 0)


static func plate_polish(material: StandardMaterial3D) -> float:
	if finish_name(material) != "Steel" or material.roughness >= 1.0:
		return 0.0
	var region := material.resource_name.trim_prefix("H1 · ").get_slice(" | ", 0).get_slice(".", 0)
	match region:
		"Shoulder", "Torso": return 1.0
		"Knee", "Upper": return 0.56
		_: return 0.25


static func _dress_metal(material: StandardMaterial3D) -> void:
	var finish := finish_name(material)
	if GILT.has(finish):
		material.albedo_color = GILT[finish]
		if finish == "Inlay":
			material.roughness = 0.37
	elif finish in ["Steel", "Fluted steel and gold"] and material.roughness < 1.0:
		# Keep the relative values of the different plates and the dark visor lining.
		material.albedo_color *= Color(0.91, 0.81, 0.72)


static func _restore_polish(material: StandardMaterial3D) -> void:
	# Never override a supplied finish, the cheek shadow or the dark visor lining.
	var label := material.resource_name
	if material.roughness < 1.0 or not label.begins_with("H1 · "):
		return
	var region := label.trim_prefix("H1 · ").get_slice(" | ", 0).get_slice(".", 0)
	var finish := finish_name(material)
	if not STEEL_ROUGHNESS.has(region) and not (region == "Helmet" and finish == "Rolled gold"):
		return
	if finish == "Steel":
		material.roughness = STEEL_ROUGHNESS[region]
	elif finish == "Fluted steel and gold":
		material.roughness = 0.38
		material.metallic = 0.72
	elif TRIM_ROUGHNESS.has(finish):
		material.roughness = TRIM_ROUGHNESS[finish]


func _joint(label: String) -> void:
	var joint := Node3D.new()
	joint.name = label
	add_child(joint)


# The board exports a flat mesh list. Assign trim and wear to their plates too.
func _group(label: String) -> String:
	var stem := label.get_slice(".", 0)
	if label.begins_with("L.Arm.") or label.begins_with("R.Arm.") \
			or label.begins_with("L.Lame.") or label.begins_with("R.Lame."):
		return "Upper"
	if label.begins_with("02 | "):
		return "Knee"
	if label.begins_with("Shin | ") or label.begins_with("Calf | ") or label.begins_with("Palm | "):
		return "Shin"
	match stem:
		"Knee", "Hairline scuffs":
			return "Knee"
		"04 | Greave", "Greave", "Greave | engraved wear and pins", "Collar":
			return "Shin"
		"05 | Boot", "Boot", "Gilt stud", "Heel", "Lining", "Sabatons", "Sole", "Toe", "Vine":
			return "Boot"
		"06 | Cuisse", "Cuisse", "Filigree | Thigh":
			return "Thigh"
		"Filigree | Upper":
			return "Upper"
		"12 | Vambrace", "Couter", "Elbow", "Underlap", "Vambrace", "13 | Gauntlet", \
		"Filigree | Hand", "Flute", "Glove", "Index", "Little", "Metacarpal", "Middle", \
		"Palm", "Ring", "Rivet", "Thumb":
			return "Forearm"
		"Helm", "Hood", "13 | Helmet | Rubs and nicks":
			return "Visor"
		"Front", "Rear", "Left", "Right", "Hip", "Waist", "Filigree | Skirt", "07 | Fauld | Rubs and nicks", \
		"Breast", "Back", "Cuirass", "Gorget", "Lumbar", "Filigree | Torso", "Breast | Gorget leaf", \
		"09 | Cuirass | Rubs and nicks", "Pauldron", "L", "R", "Filigree | Shoulder", \
		"10 | Pauldrons | Rubs and nicks", "Cape | Ashen Pilgrim", "Cape | Folded mantle":
			return "Torso"
	return ""


# This single overlay spans both arms. Divide the index buffers, preserving
# vertices, normals and materials in the authored coordinate system.
func _split_wear(part: MeshInstance3D, joint: String) -> void:
	for right in [false, true]:
		var split := ArrayMesh.new()
		for surface in part.mesh.get_surface_count():
			var data := part.mesh.surface_get_arrays(surface)
			var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
			var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
			var keep := PackedInt32Array()
			for i in range(0, indices.size(), 3):
				if ((part.transform * vertices[indices[i]]).x < 0) == right:
					keep.append_array(indices.slice(i, i + 3))
			if not keep.is_empty():
				data[Mesh.ARRAY_INDEX] = keep
				split.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
				split.surface_set_material(split.get_surface_count() - 1, part.get_active_material(surface))
		var marks := MeshInstance3D.new()
		marks.mesh = split
		marks.transform = part.transform
		get_node(joint + ("R" if right else "")).add_child(marks)


func _fabric(part: MeshInstance3D, cloth: Fabric, label: String) -> void:
	# Use the submitted assembly, generating wool coordinates on its own surfaces.
	var upper := label != "Cape | Ashen Pilgrim"
	var hood := label == "Hood"
	if upper:
		var mesh := ArrayMesh.new()
		for surface in part.mesh.get_surface_count():
			var data := part.mesh.surface_get_arrays(surface)
			var uv := PackedVector2Array()
			for v: Vector3 in data[Mesh.ARRAY_VERTEX]:
				uv.append(Vector2(0.5 + atan2(v.x, v.z) / TAU, (1.19 - v.y) / 0.31))
			data[Mesh.ARRAY_TEX_UV] = uv
			var colors := PackedColorArray()
			colors.resize(uv.size())
			colors.fill(Color.WHITE)
			data[Mesh.ARRAY_COLOR] = colors
			var fitted := Fabric.fit_wool(data, hood, true)
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, fitted.surface_get_arrays(0))
			mesh.surface_set_material(surface, part.get_active_material(surface))
		if not hood and mesh.get_aabb().end.z < 0.080:
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, Fabric.front_wrap())
			mesh.surface_set_material(mesh.get_surface_count() - 1, mesh.surface_get_material(0))
		part.mesh = mesh
	for surface in part.mesh.get_surface_count():
		var original := part.get_active_material(surface) as StandardMaterial3D
		var fabric: ShaderMaterial
		if not upper or finish_name(original) != "Hollow":
			fabric = Fabric.linen_material(hood, upper)
		else:
			fabric = ShaderMaterial.new()
			fabric.shader = CAPE_SHADER
			fabric.set_shader_parameter("dye", original.albedo_color)
			fabric.set_shader_parameter("roughness", original.roughness)
			fabric.set_shader_parameter("metallic", original.metallic)
			fabric.set_shader_parameter("upper", upper)
		if cloth:
			cloth.bind_motion(part, fabric)
		part.set_surface_override_material(surface, fabric)


static func light_visor(visor: MeshInstance3D, surface := COIF_SURFACE) -> void:
	# The inner steel shares the coif's source material. Only override the coif.
	if surface == COIF_SURFACE:
		shade_cheeks(visor)
	var hollow := ShaderMaterial.new()
	hollow.shader = FACE
	visor.set_surface_override_material(surface, hollow)

	var halo := MeshInstance3D.new()
	halo.name = "BrokenSun"
	var ribbon := QuadMesh.new()
	ribbon.size = Vector2(0.32, 0.32)
	ribbon.subdivide_width = 224
	halo.mesh = ribbon
	halo.position = Vector3(0.0, 1.108, -0.104)
	halo.rotation.y = 0.12
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var light := ShaderMaterial.new()
	light.shader = HALO
	halo.material_override = light
	visor.add_child(halo)


# The broad cheek plates sit in the hood's shadow. Keep the raised gold rim lit
# and retain the material type so the island can still apply rain and snow.
static func shade_cheeks(visor: MeshInstance3D) -> void:
	var plate := visor.get_active_material(0).duplicate() as StandardMaterial3D
	plate.albedo_color *= Color(0.46, 0.40, 0.37)
	plate.roughness = maxf(plate.roughness, 0.55)
	visor.set_surface_override_material(0, plate)
