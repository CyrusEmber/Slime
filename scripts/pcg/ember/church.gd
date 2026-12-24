extends "res://scripts/gen/kingdom_surface.gd"

const CROSSING := Vector3(0, 6.2, -1.25)
# Measured from the base course to the gold finial of _belfry.
const FINIAL := 3.95 + 3.74 + 0.49 + 0.188


static func lots() -> Dictionary:
	return {"chapel": {"half_xz": Vector2(4, 5), "height": 12.0, "door": Vector3(0, 0, 5)},
			"cathedral": {"half_xz": Vector2(9, 9), "height": 22.0, "door": Vector3(0, 0, 9)}}


static func skyline(origin: Vector3) -> PackedVector3Array:
	return PackedVector3Array([
		origin + Vector3(0, DAIS + 11.48 + 6.07 + 0.32, -14.84),
		origin + Vector3(ABBEY.x, TERRACE, ABBEY.y) + CROSSING + Vector3.UP * (2.6 + FINIAL),
		origin + Vector3(6.69, DAIS + 7.4 + 4.85 + 0.32, -10.3)])


func capital(origin: Vector3, detail: int) -> Dictionary:
	_random.seed = detail
	_roofline(origin)
	frame = Transform3D(Basis.IDENTITY, origin + Vector3(ABBEY.x, TERRACE, ABBEY.y))
	_tracery()
	return {"kind": "abbey", "seed": detail, "point": _lantern_tower(2.6)}


func _roofline(origin: Vector3) -> void:
	# All additions begin on the existing roofs. Keep streets and stairs untouched.
	var court := Transform3D(Basis.IDENTITY, origin + Vector3(13.6, TERRACE + 1.34 + 4.81, -14.74))
	frame = court
	_tower(3.05, 4.76, 4.45, true, PARCHMENT)
	for side: int in [-1, 1]:
		frame = court.translated_local(Vector3(side * 2.55, 0, 0))
		_tower(1.42, 3.13, 2.73, false, ASH)
		frame = Transform3D(Basis.IDENTITY, origin + Vector3(side * 3.26, DAIS + 9.15, -15.47))
		for i in 6:
			var turn := Basis(Vector3.UP, TAU * i / 6)
			var foot := turn.z * 1.79
			_round(foot + Vector3.UP * 0.52, 0.72, 1.24, LIME)
			_round(foot + Vector3.UP * 1.12, 0.84, 0.17, GOLD)
			_round(foot + Vector3.UP * 2.44, 0.95, 2.62, LEAD, "spire")
			_pinnacle(foot + Vector3.UP * 3.6, 0.6)
	# A gilded rib at each facet makes the keep legible against the halo.
	frame = Transform3D(Basis.IDENTITY, origin + Vector3(0, DAIS + 11.48, -14.84))
	for i in 8:
		var radial := Basis(Vector3.UP, TAU * i / 8).z
		_rod(radial * 2.19 + Vector3.UP * 0.39, radial * 0.05 + Vector3.UP * 6.36, 0.086, GOLD)
		_pinnacle(radial * 2.26 + Vector3.UP * 0.37, 1.71)
	for y in [1.8, 3.35, 4.91]:
		_round(Vector3.UP * y, (6.39 - y) * 0.74 + 0.17, 0.108, BRONZE)


func external(site: Dictionary) -> Dictionary:
	_random.seed = site.seed
	var grand: bool = site.kind == "cathedral"
	var size := 1.22 if grand else 0.74
	frame = site.frame.scaled_local(Vector3.ONE * size)
	var nave := frame
	_sanctuary(LEAD if grand else WINE.lerp(EDGE, 0.4), false)
	# Isolate the roof height from the number of stone and garden draws.
	var rise := _random.randf_range(1.9, 2.6) if grand else 0.6
	_tracery()
	_crest(Vector3(0, 8.32, 4.28), 1.02)
	# A level sill runs out to the road on the graded pad.
	var end: float = lots()[site.kind].door.z / size
	_box(Vector3(0, -0.09, end * 0.5), Vector3(1.92, 0.2, end), COBBLE)
	_path(Vector3(0, 0.011, (end + 4.1) * 0.5), 4.92, end - 4.1, 0.44)
	if grand:
		_cathedral()
	else:
		_chapel()
	frame = nave
	var point := _lantern_tower(rise)
	return {"id": site.id, "seed": site.seed, "kind": site.kind, "point": point}


func _lantern_tower(rise: float) -> Vector3:
	frame = frame.translated_local(CROSSING)
	_box(Vector3.UP * rise * 0.5, Vector3(2.02, rise + 0.1, 2.25), ASH)
	_belfry(rise)
	return frame * (Vector3.UP * (rise + FINIAL))


func _tracery() -> void:
	# Layer stone and bronze around the rose without filling its glass.
	var hub := Vector3(0, 5.53, 4.03)
	for i in 24:
		var turn := Basis(Vector3.BACK, i * TAU / 24)
		_put("block", hub + turn.y * 1.47, Vector3(0.38, 0.24, 0.36),
				ASH if i % 3 else STONE, MASONRY, turn)
		if i % 3 == 0:
			_put("cap", hub + turn.y * 1.47 + Vector3.BACK * 0.2, Vector3(0.14, 0.1, 0.14),
					GOLD, MASONRY, Basis(Vector3.RIGHT, PI / 2))
	for side: int in [-1, 1]:
		_beam(Vector3(0, 8.94, 4.14), Vector3(side * 3.05, 5.36, 4.14), 0.13, 0.18, BRONZE)
		_box(Vector3(side * 2.65, 2.73, 4.02), Vector3(0.36, 5.46, 0.53), STONE)
		for y in [0.35, 1.24, 4.54, 5.38]:
			_box(Vector3(side * 2.65, y, 4.06), Vector3(0.52, 0.17, 0.66), LIME)
		_arch(Vector3(side * 1.93, 4.06, 4.01), 0.42, 0.13, 0.23, STONE)
		_box(Vector3(side * 1.93, 1.36, 4.0), Vector3(0.95, 0.14, 0.35), LIME)


func _crest(at: Vector3, half_width: float) -> void:
	# Standard A is traced from the cape's artwork, with its sun centered at (444, 404).
	if not _shapes.has("standard_crest"):
		_shapes.standard_crest = preload("res://data/ember/standard_crest.tres")
		var disc := CylinderMesh.new()
		disc.radial_segments = 64
		disc.rings = 0
		disc.height = 1.0
		disc.top_radius = 0.5
		disc.bottom_radius = 0.5
		_shapes.crest_field = disc
	var diameter := half_width * 2.0 * 132.0 / 400.0
	_put("crest_field", at, Vector3(diameter, 0.006, diameter), DARK, MASONRY, Basis(Vector3.RIGHT, PI / 2))
	_put("standard_crest", at + Vector3.BACK * 0.007, Vector3.ONE * half_width, GOLD)


func _chapel() -> void:
	var nave := frame
	for side: int in [-1, 1]:
		_wood(Vector3(side * 1.45, 1.32, 5.5), Vector3(0.21, 2.64, 0.21))
		_rod(Vector3(side * 1.45, 1.8, 5.5), Vector3(side * 0.64, 2.58, 5.5), 0.16)
		_planter(Vector3(side * 2.32, 0.22, 4.81), 1.31, WINE.lightened(0.2))
		for j in 4:
			var z := (j - 1.5) * 1.92
			_box(Vector3(side * 3.42, 0.17, z), Vector3(0.82, 0.34, 1.79), COBBLE)
			frame = nave * Transform3D(Basis(Vector3.UP, side * PI / 2), Vector3(side * 3.42, 0.34, z))
			_blooms(Vector3.ZERO, 1.42, GOLD if j % 2 else PARCHMENT)
			frame = nave
		_cypress(side * 4.2, -3.83, 4.6)
		_fence(Vector2(side * 4.48, -2.86), Vector2(side * 4.48, 4.79), 0.91)
	frame = nave.translated_local(Vector3(0, 0, 4.9))
	_gable(3.02, 1.21, 2.54, 1.17, WINE.lerp(EDGE, 0.4), OAK)
	_wood(Vector3.UP * 2.53, Vector3(3.34, 0.18, 1.61))
	_lantern(Vector3(0, 2.19, 0.85))
	frame = nave


func _cathedral() -> void:
	var nave := frame
	for side: int in [-1, 1]:
		frame = nave.translated_local(Vector3(side * 4.35, 0, 2.7))
		_tower(2.46, 8.2, 4.65, false, LIME)
		for i in 8:
			var turn := Basis(Vector3.UP, i * PI / 4)
			var p := turn.z * 1.21
			_box(p + Vector3.UP * 3.15, Vector3(0.26, 6.3, 0.32), STONE, turn)
			_pinnacle(p + Vector3.UP * 8.25, 1.83)
		for h in [0.4, 1.6, 5.74, 6.11]:
			_round(Vector3.UP * h, 2.98, 0.19, ASH)
		_wood(Vector3(0, 5.36, 1.51), Vector3(1.94, 0.11, 0.14), BRONZE)
		_box(Vector3(0, 3.96, 1.49), Vector3(1.56, 2.8, 0.07), WINE)
		_put("gable", Vector3(0, 2.21, 1.49), Vector3(1.56, 0.72, 0.07), WINE,
				MASONRY, Basis(Vector3.BACK, PI))
		_crest(Vector3(0, 4.12, 1.531), 0.69)
		frame = nave.translated_local(Vector3(side * 4.32, 0, -1.57))
		_box(Vector3.UP * 1.73, Vector3(2.95, 3.46, 6.0), ASH)
		_gable(2.95, 6.1, 3.42, 1.63, COOL, LIME)
		var rotation := Basis(Vector3.UP, side * PI / 2)
		frame = nave * Transform3D(rotation, Vector3(side * 5.81, 0, -1.57))
		for j in 3:
			_lancet(Vector3(2 * (j - 1), 1.86, 0), 0.81, 1.89, true)
		for j in 4:
			var x := 2.0 * j - 3
			_box(Vector3(x, 2.25, 0.35), Vector3(0.44, 4.5, 0.86), STONE)
			_pinnacle(Vector3(x, 4.56, 0.35), 1.65)
			_rod(Vector3(x, 4.29, 0.35), Vector3(x, 6.26, -3.45), 0.33, ASH)
		frame = nave
		_round(Vector3(1.41 * side, 1.13, 5.03), 0.43, 2.26, LIME)
		_box(Vector3(1.41 * side, 0.31, 5.03), Vector3(0.72, 0.62, 0.72), STONE)
		_pinnacle(Vector3(1.41 * side, 2.35, 5.03), 1.71)
		_cypress(5.92 * side, 4.88, 4.31)
		_planter(Vector3(3.38 * side, 0.23, 5.52), 2.51, WINE.lightened(0.19))
		_lantern(Vector3(side * 1.41, 1.86, 5.4))
	for i in 3:
		_arch(Vector3(0, 1.92, 4.55 + 0.26 * i), 1.03 + 0.1 * i, 0.17, 0.33,
				BRONZE if i == 1 else ASH, 9)
	# Tangent to the rear wall. Leave the altar and its rose visible from the aisle.
	var apse := nave.translated_local(Vector3(0, 0, -5.17))
	frame = apse
	_round(Vector3.UP * 2.18, 2.93, 4.36, STONE)
	_round(Vector3.UP * 4.38, 3.24, 0.28, ASH)
	_round(Vector3.UP * 5.65, 3.23, 2.46, LEAD, "spire")
	for j in range(-2, 3):
		var turn := Basis(Vector3.UP, PI + j * PI / 6)
		frame = apse * Transform3D(turn, turn.z * 1.44)
		_lancet(Vector3.UP * 2.42, 0.38, 2.21, true)
	frame = nave
