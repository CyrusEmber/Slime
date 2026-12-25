extends "res://scripts/gen/kingdom_surface.gd"

const CROSSING := Vector3(0, 6.2, -1.25)
# Measured from the base course to the gold finial of _belfry.
const FINIAL := 3.95 + 3.74 + 0.49 + 0.188
const SLIT_Z := -3.0
const SLIT_WIDTH := 0.4
const ALTAR_TOP := 0.85
const ALTAR_Z := -4.94
const OFFERING := Vector3(0, ALTAR_TOP + 0.065, ALTAR_Z + 0.39)


static func lots() -> Dictionary:
	return {"chapel": {"half_xz": Vector2(6.5, 8), "height": 12.0, "door": Vector3(0, 0, 8)},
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
	if site.kind == "chapel":
		frame = site.frame
		return {"id": site.id, "seed": site.seed, "kind": site.kind, "point": _chapel()}
	var size := 1.22
	frame = site.frame.scaled_local(Vector3.ONE * size)
	var nave := frame
	_sanctuary(LEAD, false)
	# Isolate the roof height from the number of stone and garden draws.
	var rise := _random.randf_range(1.9, 2.6)
	_tracery()
	_crest(Vector3(0, 8.32, 4.28), 1.02)
	# A level sill runs out to the road on the graded pad.
	var end: float = lots()[site.kind].door.z / size
	_box(Vector3(0, -0.09, end * 0.5), Vector3(1.92, 0.2, end), COBBLE)
	_path(Vector3(0, 0.011, (end + 4.1) * 0.5), 4.92, end - 4.1, 0.44)
	_cathedral()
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


## A level footprint keeps the visible joint pattern independent of the walking face.
func _chapel() -> Vector3:
	var home := frame
	_shapes.chapel_block = _shapes.block
	# Draw structural choices before generating individual stone courses.
	var eave := _random.randf_range(5.32, 5.88)
	var rise := _random.randf_range(2.8, 4.1)
	var bay := _random.randf_range(3.42, 4.12)
	var window := _random.randf_range(0.64, 0.91)
	var bell_scale := minf(0.72, (11.94 - eave) / FINIAL)
	_box(Vector3(1, -0.095, 1), Vector3(11, 0.27, 14), STONE)
	_path(Vector3(1, 0.035, 1), 11, 14, 0.53, COBBLE)
	var rear := buildings.shell(home, "altar_window")
	for side: int in [-1, 1]:
		_panel(side * 2.79, -5.8, 2.42, 0, eave)
	_panel(0, -5.8, 3.16, 0, 1.95)
	_panel(0, -5.8, 3.16, 5.11, eave)
	rear.add("rose_light", Vector3(0, 3.53, -6), Vector3(3.16, 3.16, 1), ASH, Basis(Vector3.UP, PI))
	for side: int in [-1, 1]:
		_panel(side * 2.6, 5.8, 2.8, 0, eave)
		var turn := Basis(Vector3.UP, side * PI / 2)
		frame = home * Transform3D(turn, turn.z * 3.8)
		if side == 1:
			# Local +X points toward the altar. Split both the backing and the facing.
			var near := -SLIT_Z - SLIT_WIDTH / 2
			var far := near + SLIT_WIDTH
			_panel((near - 5.6) / 2, 0, 5.6 + near, 0, 1.84)
			_panel((far + 5.6) / 2, 0, 5.6 - far, 0, 1.84)
			_panel(-SLIT_Z, 0, SLIT_WIDTH, 1.65, 1.84)
			# The same 1.4 m throat as the cave keeps Water between opposing
			# faces when the controller hands off from lead to centre to tail.
			for jamb in [near - 0.22, far + 0.22]:
				_box(Vector3(jamb, 0.81, 0.46), Vector3(0.44, 1.62, 1.4), STONE)
			_box(Vector3(-SLIT_Z, 1.67, 0.46), Vector3(1.38, 0.19, 1.48), ASH)
		else:
			_panel(0, 0, 11.2, 0, 1.84)
		var left := -5.6
		for x: float in [-bay, 0.0, bay]:
			var edge := x - window/2
			_panel((left + edge)/2, 0, edge - left, 1.84, 3.76)
			# Split the three distant reveals so Jolt can reject each bay separately.
			var joinery := buildings.shell(home * Transform3D(turn, turn.z * 4.0), "chapel_window")
			joinery.add("arched_light", Vector3(x, 2.8, 0), Vector3(window / House.LIGHT.x, 2, 1))
			left = x + window/2
		_panel((left + 5.6)/2, 0, 5.6 - left, 1.84, 3.76)
		_panel(0, 0, 11.2, 3.76, eave)
		var wall := frame
		for face: int in [-1, 1]:
			frame = wall.rotated_local(Vector3.UP, PI if face < 0 else 0)
			for x in [-bay, 0, bay]:
				_arch(Vector3(x, 3.54, 0.32), window * 0.5 + 0.15, 0.13, 0.16, ASH)
		frame = home
	_panel(0, 5.8, 2.4, 4.12, eave - 0.86)
	for side: int in [-1, 1]:
		_panel(side * 1.09, 5.8, 0.22, eave - 0.86, eave)
	_gable(8, 12, eave - 0.02, rise, LEAD, STONE, Vector2(eave + 0.12, 1.96))
	_chapel_entry()
	_chapel_interior(eave, bay, buildings.shell(home, "chapel_pews"))
	_channel()
	# An offset bell cote keeps both the central window and right-hand drain clear.
	frame = home.translated_local(Vector3(3.58, eave - 0.02, -4.93))
	frame.basis = frame.basis.scaled_local(Vector3.ONE * bell_scale)
	_belfry(0, true)
	var source := frame * (Vector3.UP * FINIAL)
	frame = home
	return source


func _panel(x: float, z: float, width: float, bottom: float, top: float) -> void:
	var h := top - bottom
	var center := Vector3(x, bottom + h / 2, z)
	_wall(center, width, h, 0.42, maxi(1, roundi(h / 0.38)), ASH, "chapel_block")


func _chapel_entry() -> void:
	var home := frame
	for side: int in [-1, 1]:
		_box(Vector3(side * 1.28, 1.2, 6.02), Vector3(0.32, 2.4, 0.54), STONE)
		_lantern(Vector3(side * 1.72, 1.93, 6.36))
		# Two open leaves splay out from the jambs, clear of the approach.
		frame = home * Transform3D(Basis(Vector3.UP, side * 0.42), Vector3(side * 1.21, 0, 6.07))
		_wood(Vector3(0, 1.14, 0.58), Vector3(0.13, 2.16, 1.16), BEAM)
		for i in 6:
			_wood(Vector3(0, 1.14, (i + 0.5) * 0.192), Vector3(0.15, 2.12, 0.18), _tone(OAK))
		for y in [0.39, 1.82]:
			_box(Vector3(0, y, 0.53), Vector3(0.17, 0.1, 1.03), IRON)
		frame = home
		_planter(Vector3(side * 2.8, 0.23, 6.36), 1.32, WINE)
	_arch(Vector3(0, 2.16, 6.1), 1.3, 0.27, 0.48, LIME)
	_arch(Vector3(0, 2.16, 6.24), 1.14, 0.1, 0.34, BRONZE)
	_cypress(-5.1, 3.8, 6.3)


func _chapel_interior(eave: float, bay: float, joinery: Buildings.House) -> void:
	for z in [-5.28, -bay / 2, bay / 2, 5.28]:
		_wood(Vector3(0, eave - 0.17, z), Vector3(7.4, 0.23, 0.23))
		for side: int in [-1, 1]:
			_wood(Vector3(side * 3.51, eave / 2, z), Vector3(0.19, eave, 0.23), OAK)
			_beam(Vector3(side * 3.51, eave - 1.59, z), Vector3(side * 2.18, eave - 0.22, z), 0.19, 0.22)
	for side: int in [-1, 1]:
		for z in [-0.62, 1.82]:
			joinery.add("pew", Vector3(side * 1.88, 0.058, z), Vector3(1.153, 1.242, 1.105), OAK)
		_box(Vector3(side * 2.53, 3.21, -5.5), Vector3(0.84, 2.46, 0.042), WINE)
		_rod(Vector3(side * 2.53 - 0.61, 4.44, -5.5), Vector3(side * 2.53 + 0.61, 4.44, -5.5), 0.085, GOLD)
	var top := Vector3(0, ALTAR_TOP, ALTAR_Z)
	_box(top - Vector3.UP * 0.47, Vector3(2.44, 0.68, 0.91), STONE)
	_box(top - Vector3.UP * 0.085, Vector3(2.73, 0.17, 1.1), LIME)
	# An empty paten remains when the actual inventory item is taken.
	_box(top + Vector3(0, 0.007, 0), Vector3(0.74, 0.014, 1.12), WINE)
	_box(top + Vector3(0, -0.32, 0.56), Vector3(0.74, 0.64, 0.018), WINE)
	_box(top + Vector3(0, -0.59, 0.574), Vector3(0.74, 0.035, 0.014), GOLD)
	_round(OFFERING - Vector3.UP * 0.03, 0.48, 0.04, BRONZE)
	_round(OFFERING - Vector3.UP * 0.009, 0.56, 0.018, GOLD)
	hearths.append(frame * (top + Vector3.UP * 0.24))
	for side: int in [-1, 1]:
		for j in 3:
			var p := top + Vector3(side * (0.78 + j * 0.15), 0, 0.11 * (1 - j % 2))
			var h: float = [0.18, 0.35, 0.24][j]
			_round(p + Vector3.UP * h / 2, 0.104, h, PARCHMENT)
			_put("spire", p + Vector3.UP * (h + 0.06), Vector3(0.064, 0.14, 0.064), EMBER, LAMP)
	_sun_window(Vector3(0, 3.53, -5.48))


func _sun_window(center: Vector3) -> void:
	_arch(Vector3(0, 2.92, -5.5), 1.56, 0.15, 0.26, LIME)
	# Keep the interior gold tracery in front of the recessed glass.
	var hub := center + Vector3.BACK * 0.134
	for i in 24:
		var ray := Basis(Vector3.BACK, (i + 0.5) * TAU / 24).y
		var next := Basis(Vector3.BACK, (i + 1.5) * TAU / 24).y
		_beam(hub + ray * 0.57, hub + ray * 1.4, 0.032, 0.028, IRON, MASONRY)
		for radius in [0.57, 1.18, 1.39]:
			_beam(hub + ray * radius, hub + next * radius, 0.044, 0.029, BRONZE, MASONRY)
		var edge := hub + (ray + next).normalized() * 1.36
		for v: Vector3 in [ray, next]:
			_beam(hub + v * 1.18, edge, 0.032, 0.03, IRON, MASONRY)
	_crest(center + Vector3.BACK * 0.18, 1.29)


func _channel() -> void:
	# Thin water inlays leave a single smooth floor from the slot to the porch.
	var x := 5.36
	var end := 7.48
	var points: Array[Vector3] = [Vector3(2.06, 0.061, SLIT_Z), Vector3(x, 0.061, SLIT_Z),
			Vector3(x, 0.061, end), Vector3(0.94, 0.061, end)]
	for i in points.size() - 1:
		var a: Vector3 = points[i]
		var b: Vector3 = points[i + 1]
		var turn := Basis.looking_at(b - a)
		var length := a.distance_to(b)
		var mid := a.lerp(b, 0.5)
		_box(mid, Vector3(0.26, 0.017, length), WATER.lightened(0.19), turn)
		for side: int in [-1, 1]:
			_box(mid + turn.x * side * 0.16, Vector3(0.06, 0.024, length - 0.22), STONE, turn)
		for j in ceili(length / 0.35):
			var at := a.lerp(b, _random.randf()) + turn.x * _random.randf_range(-0.1, 0.1)
			_box(at + Vector3.UP * 0.01, Vector3(0.03, 0.004, 0.13), WATER.lightened(0.59), turn)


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
		var aisle := buildings.shell(frame, "choir")
		aisle.render = ASH
		aisle.light = "arched_light"
		var outer := Basis(Vector3.UP, side * PI/2)
		aisle.frame = Transform3D(outer, outer.z * 1.475)
		aisle._strip(-3.0, 3.0, 0, 3.42, [-2.0, 0.0, 2.0], 1.86, Vector2(0.81, 1.89))
		for end: int in [-1, 1]:
			aisle.frame = Transform3D(Basis(Vector3.UP, PI if end < 0 else 0.0), Vector3.BACK * end * 3)
			aisle._panel(-1.475, 1.475, 0, 3.42)
		_gable(2.95, 6.1, 3.42, 1.63, COOL, LIME)
		var rotation := Basis(Vector3.UP, side * PI / 2)
		frame = nave * Transform3D(rotation, Vector3(side * 5.81, 0, -1.57))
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
	var screen := buildings.shell(apse, "apse")
	screen.render = STONE
	screen.light = "arched_light"
	_round(Vector3.UP * 4.38, 3.24, 0.28, ASH)
	_round(Vector3.UP * 5.65, 3.23, 2.46, LEAD, "spire")
	for j in range(-3, 4):
		var turn := Basis(Vector3.UP, PI + j * PI / 6)
		screen.frame = Transform3D(turn, turn.z * 1.44)
		screen._strip(-0.388, 0.388, 0, 4.36, [0.0], 2.42, Vector2(0.42, 2.21))
	for side: int in [-1, 1]:
		_box(Vector3(side * 1.34, 2.18, 0.84), Vector3(0.2, 4.36, 1.0), STONE)
	frame = nave
