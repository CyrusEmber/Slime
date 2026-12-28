extends Node3D
## Hero1 fractured sun. Character space is metres, +Z out of the cuirass.
## Call advance() after posing the wearer, once per physics tick.

# V2 has 57 closed loops per strand. Only those below the collar are free.
const LINKS := 57
const LOOP_VERTS := 200
const ANCHOR := 16
const COUNT := ANCHOR * 2 + 1
const EYE := Vector3(0.0, 0.858, 0.1176)
const DROP := Vector3(0.0, -0.04529, -0.01021)
const DOWN := Vector3(0.0, -9.81, 0.0)
const TwinFlame := preload("res://scripts/hero1/hero1_twin_flame.gd")
const FIRE_SURFACE := "H1 · Pendant | Twin flame"
# Rear contact points in the pendant's rest frame, including the bail and long rays.
const CONTACTS := [
	Vector3(0, 0.8502, 0.11393), Vector3(0, 0.835, 0.1118),
	Vector3(-0.014, 0.813, 0.10785), Vector3(0.014, 0.813, 0.10785),
	Vector3(-0.038, 0.812, 0.1088), Vector3(0.038, 0.812, 0.1088),
	Vector3(-0.0205, 0.7916, 0.1053), Vector3(0.0205, 0.7916, 0.1053),
	Vector3(0, 0.7986, 0.10535), Vector3(0, 0.7868, 0.1044),
]

## The inset and free flames share the wearer's clock and colour controls.
@export_group("Twin flame")
@export_range(0.0, 12.0, 0.05, "or_greater") var flame_energy := 1.6
@export_color_no_alpha var flame_color := Color("#913304")
@export_range(0.0, 1.0, 0.01) var flame_flicker := 0.14
@export_range(0.0, 4.0, 0.05) var flame_speed := 1.0
@export_range(0.0, 2.0, 0.05) var flame_spill := 1.0

var ring: Node3D
var skill_heat := 0.0
var pendant: Node3D
var bones: Skeleton3D
var rest := PackedVector3Array()
var points := PackedVector3Array()
var _previous := PackedVector3Array()
var _tip := EYE + DROP
var _last_tip := EYE + DROP
var _last := Transform3D.IDENTITY
var _older := Transform3D.IDENTITY
var _plume: TwinFlame
var _guard: TwinFlame
var _reflection: OmniLight3D
var _phase := 0.0


func fit(model: Node3D, fitted := PackedVector3Array()) -> bool:
	add_child(model)
	pendant = Node3D.new()
	add_child(pendant)
	bones = Skeleton3D.new()
	add_child(bones)
	if not fitted.is_empty() and fitted.size() != COUNT:
		return false
	rest = fitted.duplicate()
	rest.resize(COUNT)
	rest[ANCHOR] = EYE
	for i in COUNT:
		bones.add_bone("Loop%d" % i)
	var skin := bones.create_skin_from_rest_transforms()
	ring = model.get_node_or_null("Chain | Central ring")
	if not ring or not ring.position.is_equal_approx(EYE):
		return false
	for piece in model.get_children():
		if piece.name == &"Chain | L" or piece.name == &"Chain | R":
			if not fitted.is_empty():
				piece.skin = skin
				piece.skeleton = piece.get_path_to(bones)
			elif not _bind_strand(piece, skin, 1 if piece.name == &"Chain | L" else -1):
				return false
		elif piece != ring and piece.name != &"Chain | Nape ring":
			piece.reparent(pendant, false)
	for i in range(1, COUNT):
		if absf(rest[i].distance_to(rest[i - 1]) - 0.0055) > 0.0002:
			return false
	if not _fit_fire():
		return false
	reset()
	return true


func _fit_fire() -> bool:
	_plume = TwinFlame.new()
	_plume.setup(false)
	_plume.position = EYE + DROP
	pendant.add_child(_plume)
	for label in ["Flame | High tongue", "Flame | Fracture"]:
		var tongue := pendant.get_node_or_null(label) as MeshInstance3D
		if not tongue:
			return false
		var found := false
		for surface in tongue.mesh.get_surface_count():
			# Leave the bevel, the crack and the common brass materials intact.
			var material := tongue.get_active_material(surface)
			if material and material.resource_name == FIRE_SURFACE:
				tongue.set_surface_override_material(surface, _plume.inset)
				found = true
		if not found:
			push_error("Missing Twin flame material on " + label)
			return false
	# Forward+ needs a short-range light for the reflection on the surrounding
	# metal. The tongues emit independently of this light.
	_reflection = OmniLight3D.new()
	_reflection.name = "EmberSpill"
	_reflection.position = EYE + DROP + Vector3.BACK * 0.008
	_reflection.omni_range = 0.036
	_reflection.omni_attenuation = 1.0
	_reflection.light_specular = 0.18
	pendant.add_child(_reflection)
	return true


func link_guard(guard: TwinFlame) -> void:
	_guard = guard
	advance_flame(0.0)


func advance_flame(delta: float) -> void:
	var speed := maxf(0.0, flame_speed)
	_phase += delta * speed
	var pulse := 0.58 * sin(_phase * 6.7) + 0.28 * sin(_phase * 10.1) + 0.14 * sin(_phase * 18.6)
	var flicker := clampf(flame_flicker, 0.0, 1.0)
	var energy := (maxf(flame_energy, 0.0) + 22.0 * skill_heat) * (1.0 + flicker * pulse)
	var tint := flame_color.lerp(Color("#ff7d1f"), skill_heat)
	_plume.advance(delta, _phase, speed, flicker, energy, tint, skill_heat)
	if is_instance_valid(_guard):
		_guard.advance(delta, _phase + 1.7, speed, flicker, energy, tint, skill_heat)
	_reflection.light_color = tint
	_reflection.omni_range = 0.036 + 0.125 * skill_heat
	_reflection.light_energy = 0.003 * energy * maxf(flame_spill, 0.0)
	_reflection.visible = _reflection.light_energy > 0.0


func _bind_strand(piece: MeshInstance3D, skin: Skin, side: int) -> bool:
	# The two strands wind in opposite directions. One rigid bone per closed
	# loop preserves the alternating twists and the open spaces between links.
	var arrays := piece.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if vertices.size() != LINKS * LOOP_VERTS:
		return false
	var indices := PackedInt32Array()
	var weights := PackedFloat32Array()
	indices.resize(4 * vertices.size())
	weights.resize(indices.size())
	for i in vertices.size():
		vertices[i] += piece.position
		@warning_ignore("integer_division")
		var link := i / LOOP_VERTS
		var offset := link + 1 if side == 1 else LINKS - link
		var id := ANCHOR + side * mini(offset, ANCHOR)
		if offset <= ANCHOR:
			rest[id] += vertices[i] / LOOP_VERTS
		indices[4 * i] = id
		weights[4 * i] = 1.0
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_BONES] = indices
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, piece.get_active_material(0))
	piece.position = Vector3.ZERO
	piece.mesh = mesh
	piece.skin = skin
	piece.skeleton = piece.get_path_to(bones)
	return true


func reset() -> void:
	_last = global_transform
	_older = _last
	points = rest.duplicate()
	_previous = rest.duplicate()
	_tip = EYE + DROP
	_last_tip = _tip
	pendant.transform = Transform3D.IDENTITY
	advance_flame(0.0)
	_pose_links()


func advance(delta: float) -> void:
	var pose := global_transform
	if delta <= 0.0 or delta > 0.05 or pose.origin.distance_to(_last.origin) > 0.35:
		reset()
		return
	# Inertial prediction in world space, constraints in the moving chest frame.
	var steps := ceili(delta * 240.0)
	var start := _last
	for i in range(1, steps + 1):
		_integrate(start.interpolate_with(pose, float(i) / steps), delta / steps)
	advance_flame(delta)
	_pose_links()


func _integrate(pose: Transform3D, delta: float) -> void:
	var inv := pose.affine_inverse()
	var last := inv * _last
	var older := inv * _older
	var gravity := inv.basis * DOWN
	var dt2 := delta * delta
	var drag := exp(-35.0 * delta)
	for i in range(1, COUNT - 1):
		var p := points[i]
		var inertia := 2.0 * (last * p) - older * _previous[i] - p
		var travel := p - _previous[i]
		_previous[i] = p
		# Authored catenary already includes the hanging weight at rest.
		var free := 1.0 - absf(i - ANCHOR) / ANCHOR
		var drive := (inertia - travel) + (gravity - DOWN) * dt2
		points[i] += travel * drag + drive * free * 0.55 + 950.0 * (rest[i] - p) * dt2
	for iteration in 18:
		# Alternate the sweep so neither shoulder takes up slack preferentially.
		for j in COUNT - 1:
			var i := j if iteration % 2 == 0 else COUNT - 2 - j
			var edge := points[i + 1] - points[i]
			var correction := edge - edge.normalized() * rest[i + 1].distance_to(rest[i])
			if i > 0:
				points[i] += correction * (1.0 if i == COUNT - 2 else 0.5)
			if i < COUNT - 2:
				points[i + 1] -= correction * (1.0 if i == 0 else 0.5)
		for i in range(1, COUNT - 1):
			# Keep each loop clear of the raised ribs beneath its fitted path.
			var travel := points[i] - rest[i]
			points[i].z = maxf(points[i].z, rest[i].z + 0.2 * absf(travel.x) + 0.15 * maxf(0.0, travel.y))
	ring.position = points[ANCHOR]
	var velocity := 2.0 * (last * _tip) - older * _last_tip - _tip
	_last_tip = _tip
	# The bail holds the face at its fitted rake while hanging at rest.
	var load_direction := gravity - DOWN + DROP.normalized() * 9.81
	var predicted := _tip + velocity * exp(-11.5 * delta) + load_direction * dt2
	_swing(predicted - ring.position)
	_older = _last
	_last = pose


static func chest_depth(point: Vector3) -> float:
	# Conservative envelope of the centre ridge and its falloff to either side.
	return minf(0.1143, 0.1069 + 0.166 * (point.y - 0.813)) - 0.14 * absf(point.x)


func _swing(axis: Vector3) -> void:
	# Rotate about the central eye. Project rear contacts out of the curved
	# breastplate by changing pitch, never by detaching the pendant from its pin.
	var roll := clampf(atan2(axis.x, -axis.y), -0.73, 0.73)
	var pitch := clampf(atan2(DROP.z, -DROP.y) - atan2(axis.z, Vector2(axis.x, axis.y).length()), -0.9, 0.32)
	var spin := Basis(Vector3.BACK, roll)
	var rotation := spin * Basis(Vector3.RIGHT, pitch)
	var correction := 0.0
	for contact: Vector3 in CONTACTS:
		var offset := rotation * (contact - EYE)
		var p := ring.position + offset
		correction = maxf(correction, (chest_depth(p) + 0.00045 - p.z) / maxf(0.005, -offset.y))
	rotation = spin * Basis(Vector3.RIGHT, pitch - correction)
	pendant.transform = Transform3D(rotation, ring.position - rotation * EYE)
	_tip = pendant.transform * (EYE + DROP)


func _pose_links() -> void:
	ring.position = points[ANCHOR]
	for i in range(1, COUNT - 1):
		var a := (rest[i + 1] - rest[i - 1]).normalized()
		var b := (points[i + 1] - points[i - 1]).normalized()
		var rotation := Quaternion(a, b)
		bones.set_bone_pose_rotation(i, rotation)
		bones.set_bone_pose_position(i, points[i] - rotation * rest[i])
