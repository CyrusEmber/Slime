extends "res://scripts/pcg/valley_kit.gd"

const LocalizedText := preload("res://scripts/localized_text.gd")

## Signs are read from either side. Local X follows increasing distance
## along the route, so the two pointed ends always name opposite termini.
const TITLES := {
	"kingdom": "Castle", "mill": "Mill", "timber": "Sawmill", "pottery": "Kilns",
	"mine": "Mine", "harbour": "Harbour", "ruins": "Old Lock", "spring": "Spring",
}
const BADGES := {
	"kingdom": WINE, "mill": GOLD, "timber": PINE, "pottery": WINE,
	"mine": LEAD, "harbour": COOL, "ruins": MOSS, "spring": WATER,
}

var _inscriptions: Array[Dictionary] = []


func signpost(post: Dictionary, physics: bool, seed_value: int) -> void:
	playable = physics
	_random.seed = seed_value
	frame = Transform3D(Basis(Vector3.UP, -post.dir.angle()), Vector3.ZERO)
	_round(Vector3.UP * 0.095, 0.59, 0.48, STONE)
	_round(Vector3.UP * 0.34, 0.52, 0.12, ASH, "cap")
	_wood(Vector3.UP * 1.47, Vector3(0.166, 2.75, 0.167), BEAM)
	for h in [0.62, 1.26, 2.32]:
		_box(Vector3.UP * h, Vector3(0.211, 0.104, 0.205), BRONZE)
	_wood(Vector3(0, 2.83, 0.12), Vector3(0.21, 0.12, 0.51), EDGE)
	_lantern(Vector3(0, 2.516, 0.322))
	_round(Vector3.UP * 3.03, 0.41, 0.4, LEAD, "spire")
	_pointer(post.from, -1, 1.57, post.back_m)
	_pointer(post.to, 1, 2.03, post.ahead_m)


func _pointer(kind: String, side: int, y: float, metres: int) -> void:
	var head := Vector3(side * 1.53, y, 0)
	var turn := Basis(Vector3.BACK, -side * PI / 2)
	_wood(Vector3(side * 0.59, y, 0), Vector3(1.62, 0.39, 0.142), OAK)
	_put("gable", head, Vector3(0.47, 0.32, 0.14), BADGES[kind], TIMBER, turn)
	for face: int in [-1, 1]:
		_wood(Vector3(side * 0.765, y, face * 0.075), Vector3(1.26, 0.323, 0.024), BEAM)
		_box(Vector3(0, y, face * 0.102), Vector3(0.092, 0.092, 0.048), BRONZE)
		_box(head + Vector3.BACK * face * 0.076, Vector3(0.085, 0.085, 0.027),
				PARCHMENT, Basis(Vector3.BACK, PI / 4))
		var pose := Transform3D(Basis(Vector3.UP, PI if face < 0 else 0.0), Vector3(side * 0.77, y, face * 0.092))
		_inscriptions.append({"pose": frame * pose, "destination": TITLES[kind], "metres": metres})


func finish(host: Node3D, library: RefCounted) -> void:
	super(host, library)
	for record in _inscriptions:
		var label := Label3D.new()
		label.transform = record.pose
		LocalizedText.bind_text(label, "%s  %d m", [StringName(record.destination), record.metres])
		label.font_size = 48
		label.pixel_size = 0.0034
		label.modulate = PARCHMENT
		label.outline_size = 0
		label.double_sided = false
		label.visibility_range_end = 18.0
		host.add_child(label)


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
	_wood(Vector3(-1.47, 0.42, 0), Vector3(0.56, 0.12, 2.49), EDGE)
	for side: int in [-1, 1]:
		_wood(Vector3(-1.48, 0.21, side * 0.88), Vector3(0.51, 0.47, 0.14), BEAM)
	_tub(Vector3(-1.18, 0, 1.42), 0.57)
	_barrel(Vector3(1.53, 0, -0.91))
	_figure(Vector3(1.37, 0, 1.21), -9, PINE, Pose.DRINK, 0.96)
	_rod(Vector3(1.75, 0.02, 1.1), Vector3(1.25, 2.16, 3.7), 0.046, OAK)
	_rod(Vector3(1.25, 2.16, 3.7), Vector3(1.25, -0.91, 3.7), 0.008, BEAM)
	_round(Vector3(1.25, -0.89, 3.7), 0.076, 0.139, WINE, "bell")


func _pile(origin: Vector3, field: Field, p: Vector3) -> void:
	var at := origin + frame * p
	var height := maxf(1.3, at.y - field.height(Vector2(at.x, at.z)) + 1.3)
	_wood(p + Vector3.UP * (1.016 - height / 2.0), Vector3(0.186, height, 0.186), OAK)
	_round(p + Vector3.UP * 0.98, 0.274, 0.13, BRONZE)
