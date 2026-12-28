extends RefCounted

## Both the island and the walk preview fit the same unskinned gauntlets.
const Files := preload("res://addons/hero1_export/files.gd")
const SHOULDER := Vector3(0.162, 0.91, -0.004)
const ELBOW := Vector3(0.218, 0.737, -0.020)
const WRIST := Vector3(0.274, 0.634, -0.002)
const PALM := Vector3(0.270, 0.566, 0.010)
const REST_AXIS := Vector3(0.505, 0.84, -0.15)
const REST_CENTER := Vector3(0.045, 0.843, 0.237)
const FINGERS := {
	"Index": [Vector2(295, 578), Vector2(300, 554), Vector2(296, 536)],
	"Middle": [Vector2(298, 573), Vector2(302, 548), Vector2(297, 529)],
	"Ring": [Vector2(297, 574), Vector2(300, 550), Vector2(294, 532)],
	"Little": [Vector2(294, 579), Vector2(296, 559), Vector2(289, 544)],
}


static func load_latest(imported := {}, offline := false) -> Node3D:
	var selected: Dictionary = Files.resolve("vespers") if imported.is_empty() else imported.selected
	if selected.is_empty():
		return null
	var path: String = selected.file
	var doc: GLTFDocument = GLTFDocument.new() if imported.is_empty() else imported.doc
	var state: GLTFState = GLTFState.new() if imported.is_empty() else imported.state
	if imported.is_empty() and doc.append_from_file(path, state) != OK:
		return null
	print_verbose("Vespers ", selected.source, " ", selected.digest, " batched=", selected.batched)
	# Warm the forged steel only. The crack strata and ember passes keep their own finishes.
	for material in state.get_materials():
		if not material is StandardMaterial3D:
			continue
		match material.resource_name.get_slice(" | ", 1).get_slice(".", 0):
			"Left plane", "Right plane", "Aged spine", "Cold fold", "Polished fold", "Dark fold", "Mill scale":
				material.albedo_color *= Color(0.86, 0.76, 0.68)
			"Honed", "Cutting edge", "Spine bevel", "Burnished", "Silver arris":
				material.albedo_color *= Color(0.95, 0.85, 0.73)
	var sword := doc.generate_scene(state) as Node3D
	if selected.batched:
		preload("res://scripts/hero1/hero1_shadow.gd").attach(state)
	if sword:
		sword.name = "Vespers"
		if sword.has_node("01b · Ash | 灰烬剑身"):
			var extras: Dictionary = state.json.get("asset", {}).get("extras", {})
			var energy := float(extras.get("vespers_emission_scale", 0.0))
			if offline:
				sword.set_meta("emission_scale", energy)
			else:
				bind_blade(sword, energy)
	return sword


static func bind_blade(sword: Node3D, energy: float) -> void:
	sword.set_script(preload("res://scripts/hero1/hero1_reconstruction.gd"))
	sword.bind_blade(energy)


static func equip(hero: Node3D, imported := {}) -> Node3D:
	var sword := load_latest(imported)
	if not sword:
		return null
	rest_pose(hero, sword)
	activate(hero, sword)
	return sword


static func rest_pose(hero: Node3D, sword: Node3D) -> void:
	var torso := hero.get_node("Torso") as Node3D
	torso.add_child(sword)
	for side in [1, -1]:
		grasp(hero, side)
	hold(torso, sword, REST_AXIS.normalized(), REST_CENTER, 0.0)


static func activate(hero: Node3D, sword: Node3D) -> void:
	add_ash(sword)
	if sword.has_method("set_reconstruction"):
		sword.set_reconstruction(0.0)
	light_guard(sword, hero.wearable)


static func light_guard(sword: Node3D, wearable: Node3D) -> void:
	var plume := preload("res://scripts/hero1/hero1_twin_flame.gd").new()
	plume.setup(true)
	for label in ["Fire | rising", "Fire | renewal"]:
		var tongue := sword.get_node(label) as MeshInstance3D
		plume.position = tongue.position
		for i in tongue.mesh.get_surface_count():
			var finish := tongue.get_active_material(i).resource_name.get_slice(" | ", 1)
			if finish in ["Heart", "Honey", "Amber", "Vermilion", "Banked", "Glaze"]:
				tongue.set_surface_override_material(i, plume.inset)
	sword.add_child(plume)
	wearable.link_guard(plume)


static func hold(torso: Node3D, sword: Node3D, axis: Vector3, center: Vector3, held: float) -> void:
	# Tip at local zero. Both palm targets follow the same rigid hilt.
	var edge := axis.cross(Vector3.BACK).normalized()
	var blade := Basis(edge, axis, edge.cross(axis))
	sword.transform = Transform3D(blade, center - axis * 0.931)
	for side: int in [1, -1]:
		var hand := torso.get_node("Hand" if side > 0 else "HandR") as Node3D
		var grip := center + axis * side * 0.038
		var roll := lerpf(-0.83 if side > 0 else 0.59, -0.78 * side, held)
		var palm := blade * Basis(Vector3.UP, roll) * Basis(Vector3.RIGHT, -PI / 2)
		hand.transform = Transform3D(palm, grip - palm * (PALM * Vector3(side, 1, 1)))
		fit_arm(torso, hand, side)


static func add_ash(sword: Node3D) -> void:
	var ash := GPUParticles3D.new()
	ash.name = "Ash"
	ash.amount = 320
	ash.use_fixed_seed = true
	ash.seed = 7721
	ash.lifetime = 1.65
	ash.preprocess = ash.lifetime
	ash.local_coords = false
	ash.visibility_aabb = AABB(Vector3(-0.4, -0.25, -0.4), Vector3(0.8, 1.8, 0.8))
	ash.draw_order = GPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	ash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var motion := ShaderMaterial.new()
	motion.shader = preload("res://assets/shaders/hero1_ash_motion.gdshader")
	ash.process_material = motion
	var surface := ShaderMaterial.new()
	surface.shader = preload("res://assets/shaders/hero1_ash.gdshader")
	var flake := QuadMesh.new()
	flake.material = surface
	ash.draw_pass_1 = flake
	sword.add_child(ash)

	# Keep the haze on the steel while the chips drift away in world space.
	var mist := ash.duplicate() as GPUParticles3D
	mist.name = "BladeMist"
	mist.local_coords = true
	mist.amount = 28
	mist.process_material = motion.duplicate()
	mist.process_material.set_shader_parameter("mist", true)
	var haze := surface.duplicate() as ShaderMaterial
	haze.set_shader_parameter("fire_noise", preload("res://scripts/slime_forms/flames.gd").fire_noise())
	mist.material_override = haze
	sword.add_child(mist)
	if sword.has_method("bind_ash"):
		sword.bind_ash(ash, mist)


static func fit_arm(torso: Node3D, hand: Node3D, side: int,
		elbow_hint := Vector3(0.86, -1, -0.10)) -> float:
	var mirror := Vector3(side, 1, 1)
	var shoulder := SHOULDER * mirror
	var rest := ELBOW * mirror
	var cuff := WRIST * mirror
	var wrist := hand.transform * cuff
	var axis := (wrist - shoulder).normalized()
	var d := shoulder.distance_to(wrist)
	var a := shoulder.distance_to(rest)
	var b := rest.distance_to(cuff)
	var x := (a * a + d * d - b * b) / (2.0 * d)
	var pole := (elbow_hint * mirror).slide(axis).normalized()
	var elbow := shoulder + axis * x + pole * sqrt(maxf(0.0, a * a - x * x))
	var arm := Basis(Quaternion((rest - shoulder).normalized(), (elbow - shoulder).normalized()))
	var palm := hand.basis
	var lower := Basis(Quaternion((palm * (cuff - rest)).normalized(), (wrist - elbow).normalized())) * palm
	var suffix := "" if side == 1 else "R"
	torso.get_node("Upper" + suffix).transform = Transform3D(arm, shoulder - arm * shoulder)
	var cap := torso.get_node_or_null("Shoulder" + suffix) as Node3D
	if cap:
		# The collar carries the cap. The lower lames follow the full arm rotation.
		var hinge := shoulder + Vector3(-0.034 * side, 0.038, 0.0)
		var tilt := Basis.IDENTITY.slerp(arm, 0.31)
		cap.transform = Transform3D(tilt, hinge - tilt * hinge)
	var forearm := torso.get_node("Forearm" + suffix) as Node3D
	forearm.transform = Transform3D(lower, elbow - lower * rest)
	return (forearm.transform * cuff).distance_to(wrist)


static func _curl(finger: String, joints: int, side: int) -> Transform3D:
	var turn := Transform3D.IDENTITY
	for segment in joints:
		var p: Vector2 = FINGERS[finger][segment] * 0.001
		var pivot := Vector3(p.x * side, p.y, 0)
		var rotation := Basis(Vector3.BACK, side * [-0.53, -0.58, -0.64][segment])
		turn *= Transform3D(rotation, pivot - rotation * pivot)
	return turn


# These two overlays each span the whole glove. Bind their marks to the
# same finger segments as the plates, leaving thumb and palm marks alone.
static func _curl_marks(piece: MeshInstance3D, side: int) -> void:
	var mesh := ArrayMesh.new()
	var local := piece.transform.affine_inverse()
	for surface in piece.mesh.get_surface_count():
		var data := piece.mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
		for i in vertices.size():
			var p := piece.transform * vertices[i]
			if p.y > 0.578 or (p.z > 0.03 and p.x * side < 0.278):
				continue
			var finger := "Index" if p.z > 0.027 else "Middle"
			if p.z < 0.009:
				finger = "Ring" if p.z > -0.011 else "Little"
			var joints := 0
			for start: Vector2 in FINGERS[finger]:
				if p.y <= start.y * 0.001:
					joints += 1
			var turn := local * _curl(finger, joints, side) * piece.transform
			vertices[i] = turn * vertices[i]
			normals[i] = turn.basis * normals[i]
		data[Mesh.ARRAY_VERTEX] = vertices
		data[Mesh.ARRAY_NORMAL] = normals
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
		mesh.surface_set_material(surface, piece.get_active_material(surface))
	piece.mesh = mesh


static func grasp(hero: Node3D, side: int) -> Node3D:
	# Segment starts in hero1_hands.py are in millimetres.
	var torso := hero.get_node("Torso")
	var suffix := "" if side == 1 else "R"
	var hand := Node3D.new()
	hand.name = "Hand" + suffix
	torso.add_child(hand)
	for joint in ["Upper", "Forearm"]:
		hero.get_node(joint + suffix).reparent(torso, false)
	for piece in torso.get_node("Forearm" + suffix).get_children():
		var label := String(piece.name).replace("_", ".")
		var finger := label.get_slice(".", 0)
		if not FINGERS.has(finger) and finger not in [
			"Glove", "Metacarpal", "Palm", "Rivet", "Thumb", "Flute", "Filigree | Hand", "13 | Gauntlet",
		]:
			continue
		piece.reparent(hand, false)
		if FINGERS.has(finger):
			piece.transform = _curl(finger, label.get_slice(".", 1).to_int(), side) * piece.transform
		elif finger in ["Filigree | Hand", "13 | Gauntlet"]:
			_curl_marks(piece, side)
	return hand
