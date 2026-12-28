extends "res://scripts/pcg/valley_kit.gd"


func milepost(post: Dictionary, physics: bool, seed_value: int) -> void:
	playable = physics
	frame = Transform3D(Basis(Vector3.UP, -post.dir.angle()), Vector3.ZERO)
	var model := WaypostMesh.new()
	model.build_milepost(post, seed_value)
	_mount_waypost(model)


func guide(post: Dictionary, physics: bool, seed_value: int) -> void:
	playable = physics
	frame = Transform3D(post.basis, Vector3.ZERO)
	var model := WaypostMesh.new()
	model.build(post.rows, seed_value)
	_mount_waypost(model)


## The spring trail ends on a roofed fishing platform. Depth, gangway
## slope and pile heights are all measured in the local lake coordinates.
func spring(origin: Vector3, tip: Vector2, field: Field, physics: bool, seed_value: int) -> void:
	playable = physics
	_random.seed = seed_value
	var delta := tip - Vector2(origin.x, origin.z)
	var turn := Basis.looking_at(Vector3(delta.x, 0, delta.y), Vector3.UP, true)
	var shore := Transform3D(turn, Vector3.ZERO)
	frame = shore
	var depth := delta.length()
	var deck := Vector3(0, field.water_level + 0.91 - origin.y, depth)
	var base := deck + Vector3.FORWARD * 2.0
	var start := Vector3.DOWN * 0.029
	var count := ceili((depth - 2.0) / 2.6)
	var prev := start
	for i in count:
		var p := start.lerp(base, float(i + 1) / count)
		_deck(prev, p, 2.51, true)
		for side: int in [-1, 1]:
			_pile(origin, field, p + Vector3.RIGHT * side * 1.13)
		prev = p
	_deck(base, deck + Vector3.BACK * 2.0, 4.86, false)
	for side: int in [-1, 1]:
		for end: int in [-1, 1]:
			_pile(origin, field, deck + Vector3(side * 2.28, 0, end * 1.81))
		_wood(deck + Vector3(side * 2.28, 0.91, 0), Vector3(0.13, 0.13, 3.68), EDGE)
		_wood(deck + Vector3(side * 2.28, 0.41, 0), Vector3(0.11, 0.11, 3.68), BEAM)
	frame = shore.translated_local(deck)
	_shed(4.25, 3.27, 2.72, COOL)
	_pennant(Vector3.UP * 4.24, 1.27)
	_standard(Vector3(-1.52, 1.93, -1.66), 0.58, WATER)
	_standard(Vector3(1.52, 1.93, -1.66), 0.58, WATER)
	var platform := frame
	frame = platform.translated_local(Vector3.LEFT * 1.13).rotated_local(Vector3.UP, PI / 2)
	var berth := sleeping_room(true)
	frame = platform
	pool = buildings.library()
	samples.append(pool.place("bed", 0, berth.origin, berth.basis))
	_barrel(Vector3(1.53, 0, -0.91))
	_figure(Vector3(1.37, 0, 1.21), -9, PINE, Pose.DRINK, 0.96)
	_rod(Vector3(1.75, 0.02, 1.1), Vector3(1.25, 2.16, 3.7), 0.046, OAK)
	_rod(Vector3(1.25, 2.16, 3.7), Vector3(1.25, -0.91, 3.7), 0.008, BEAM)
	_round(Vector3(1.25, -0.89, 3.7), 0.076, 0.139, WINE, "bell")


func _pile(origin: Vector3, field: Field, p: Vector3) -> void:
	var at := origin + frame * p
	water_piles.append(Vector2(at.x, at.z))
	var height := maxf(1.3, at.y - field.height(Vector2(at.x, at.z)) + 1.3)
	_wood(p + Vector3.UP * (1.016 - height / 2.0), Vector3(0.186, height, 0.186), OAK)
	_round(p + Vector3.UP * 0.98, 0.274, 0.13, BRONZE)
