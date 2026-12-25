extends "res://scripts/gen/kingdom_surface.gd"

## The city and its hinterland use the same masonry, timber, weather response
## and mechanical joints. Collision stays in small, independent spatial bins.
const Forest := preload("res://scripts/pcg/forest_hlod.gd")
const Field := preload("res://scripts/pcg/valley_field.gd")
const CELL := 3.5
const PLANK := 0.18

var pickups: Array[Dictionary] = []
var work_frame := Transform3D.IDENTITY
var _fixed := {}
var _camera_pass := {}
var _walkways: Array[CollisionShape3D] = []


func _put(shape: String, at: Vector3, size: Vector3, color: Color, family := MASONRY,
		rotation := Basis.IDENTITY) -> void:
	super(shape, at, size, color, family, rotation)
	if not playable or _moving or shape in ["step", "ironwork"] or family == LAMP:
		return
	# Keep full shape faces for structural pieces, including the conical
	# roofs and rocks. Small decorative joinery follows the city convention.
	var pose: Transform3D = _groups[family + "_" + shape].poses.back()
	var extent := pose.basis.get_scale().abs()
	if extent.length() < 1.0 or extent[extent.min_axis_index()] < 0.08:
		return
	var cell := Vector3i((pose.origin / CELL).floor())
	var key: Variant = cell if extent.length() <= CELL else _fixed.size()
	if not _fixed.has(key):
		_fixed[key] = PackedVector3Array()
	var mesh: Mesh = _shapes[shape]
	_fixed[key].append_array(pose * mesh.get_faces())


func finish(host: Node3D, library: RefCounted) -> void:
	attach(host)
	Forest.attach_town(host, trees, library, playable, preload("res://scripts/environment/island_props.gd").SHORE_MASK)
	# Crest's second view sees the same animated batches, clipped to the
	# viewer's side of the water. Leave the island's own materials alone.
	if library.has_material("valley_" + TIMBER):
		var mask := preload("res://scripts/environment/island_props.gd").SHORE_MASK
		bind(host, library, "valley_", mask)
		_bind_buildings(host, library, mask)
	else:
		bind(host, library)
	if motion.joints:
		motion.bind(host)
	var chunks := _fixed.values()
	if playable:
		chunks.append_array(buildings.solid_chunks())
	var fixed_count := chunks.size()
	chunks.append_array(_camera_pass.values())
	for i in chunks.size():
		var faces: PackedVector3Array = chunks[i]
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(faces)
		var collider := CollisionShape3D.new()
		collider.shape = shape
		_solid(host, collider, false, i >= fixed_count)
	for deck in _walkways:
		_solid(host, deck, true)


func _bind_buildings(host: Node3D, library: RefCounted, mask: int) -> void:
	if not buildings.pool or not library.has_material("valley_kit_" + TIMBER):
		return
	var finishes := {}
	for family in [TIMBER, MASONRY]:
		finishes[buildings.pool.materials.get_material(family)] = library.get_material("valley_kit_" + family)
	for mesh in host.get_node("Buildings").get_children():
		mesh.layers |= mask
		if mesh is MultiMeshInstance3D:
			mesh.material_override = finishes[mesh.material_override]
		elif mesh is MeshInstance3D:
			for i in mesh.mesh.get_surface_count():
				var mat: Material = mesh.mesh.surface_get_material(i)
				if finishes.has(mat):
					mesh.set_surface_override_material(i, finishes[mat])


static func _solid(host: Node3D, collider: CollisionShape3D, deck: bool, camera_pass := false) -> void:
	var body := StaticBody3D.new()
	if camera_pass:
		body.add_to_group(&"camera_pass")
	if deck:
		body.add_to_group("grip_ramps")
		body.set_meta(&"surface_material", &"wood")
	body.add_child(collider)
	host.add_child(body)


## A clear walking surface continuous across individual plank courses.
## Each end matches the neighbouring section at exactly the same vertices.
func _deck(a: Vector3, b: Vector3, width: float, rails: bool) -> void:
	var forward := a.direction_to(b)
	var axis := Basis.looking_at(forward, Vector3.UP, true)
	var run := a.distance_to(b)
	var base := frame
	frame *= Transform3D(axis, a.lerp(b, 0.5))
	if playable:
		# One oriented solid is the exact union of the flush planks on this
		# pitch. It has no internal seams or diagonal through the walking face.
		var solid := BoxShape3D.new()
		solid.size = Vector3(width, PLANK, run)
		solid.margin = 0.0
		var deck := CollisionShape3D.new()
		deck.shape = solid
		deck.transform = frame.translated_local(Vector3.DOWN * PLANK * 0.5)
		_walkways.append(deck)
	var count := ceili(run / 0.29)
	for i in count:
		var z := run * ((i + 0.5) / count - 0.5)
		_put("step", Vector3(0, -PLANK * 0.5, z), Vector3(width, PLANK, run / count), _tone(EDGE), TIMBER)
		for sign_x in [-1, 1]:
			_put("shaft", Vector3(sign_x * (width * 0.5 - 0.25), 0.004, z), Vector3(0.047, 0.012, 0.047), IRON)
	for sign_x in [-1, 1]:
		var x: float = sign_x * (width * 0.5 - 0.12)
		_wood(Vector3(x, -0.3, 0), Vector3(0.22, 0.29, run + 0.02))
		if rails:
			_wood(Vector3(x, 0.88, 0), Vector3(0.13, 0.13, run + 0.02), EDGE)
			_wood(Vector3(x, 0.43, 0), Vector3(0.10, 0.096, run + 0.02), OAK)
	frame = base


func _signal(at: Vector3, color: Color) -> void:
	_wood(at + Vector3.UP * 1.55, Vector3(0.17, 3.15, 0.17), OAK)
	_wood(at + Vector3(0.11, 2.69, 0), Vector3(1.46, 0.12, 0.14), EDGE)
	_rod(at + Vector3.UP * 2.12, at + Vector3(0.54, 2.64, 0), 0.108)
	_lantern(at + Vector3(-0.45, 2.24, 0))
	_standard(at + Vector3(0.49, 2.54, 0), 0.54, color)
	_round(at + Vector3.UP * 0.21, 0.38, 0.5, STONE)


func _store(kind: String, at: Vector3) -> void:
	pickups.append({"kind": kind, "at": frame * at})


## Open workshops use the same roof footprint for rain and shelter.
func _cover(w: float, d: float, y: float) -> void:
	weather_cover.append(frame * AABB(Vector3(-w * 0.5, y, -d * 0.5), Vector3(w, 0, d)))


func _vent(at: Vector3, w: float, d: float, h: float, tint: Color) -> void:
	_box(at, Vector3(w, h, d), DARK)
	for i in 4:
		_wood(at + Vector3.UP * h * ((i - 1.5) / 4), Vector3(w + 0.11, 0.12, d + 0.12), tint)


func _shed(w: float, d: float, h: float, roof: Color) -> void:
	for side: int in [-1, 1]:
		for end: int in [-1, 1]:
			var foot := Vector3(side * w * 0.47, 0, end * d * 0.47)
			_wood(foot + Vector3.UP * h * 0.5, Vector3(0.22, h, 0.22))
			_round(foot + Vector3.UP * 0.18, 0.42, 0.39, STONE)
			_rod(foot + Vector3.UP * (h - 0.86), foot + Vector3(-side * 0.72, h, 0), 0.14)
		_wood(Vector3(side * w * 0.47, h - 0.12, 0), Vector3(0.21, 0.25, d + 0.22), OAK)
	_wood(Vector3(0, h - 0.12, d * 0.47), Vector3(w, 0.25, 0.22), OAK)
	_gable(w, d, h, w * 0.34, roof, EDGE)
	_lantern(Vector3(0, h - 0.5, d * 0.47))
