extends "res://scripts/pcg/valley_kit.gd"

## Reserve the two through lanes first. Dwellings face the shared well,
## while the two western lots follow the local production chain.
const CLAY := Color("a45f45")
const STRAW := Color("e9b555")


func village(site: Dictionary, physics: bool) -> void:
	_random.seed = site.seed
	playable = physics
	var mill: bool = site.kind == "mill"
	var timber: bool = site.kind == "timber"
	var dye := GOLD if mill else (PINE if timber else WINE)
	var half: Vector2 = site.bounds.size / 2
	_homesteads(site.kind, half)
	_lot(0, 0)
	_signal(Vector3(2.55, 0, -2.55), dye)
	_signal(Vector3(-2.53, 0, 2.66), dye)
	_cypress(half.x - 0.7, -3.15, 4.78)
	_cypress(half.x - 0.74, 4.57, 4.07)
	_lot(8.45 if mill else 5.08, -3.22, 0, -5.5)
	_stall(dye, Goods.BREAD if mill else (Goods.PRODUCE if timber else Goods.CLOTH))
	weather_cover.append(frame * AABB(Vector3(-1.36, 1.98, -0.84), Vector3(2.72, 0, 1.68)))
	_lot(8.45, 3.5, 0, 179)
	if timber:
		_log_trough()
	elif mill:
		_commons()
	else:
		_glaze_cistern()
	_lot(3.95, 3.33, 0, 165)
	_cart(mill)
	_shade_tree(half.x - 2.46, -3.7, 1.14, 0.0)
	_lot(0, 0)
	_figure(Vector3(6.82, 0, -2.32), -70, dye, Pose.SHOP, 0.97)
	_figure(Vector3(-2.21, 0, -2.42), -40, COOL, Pose.PORTER, 0.93)
	match site.kind:
		"mill":
			_mill_farm()
		"timber":
			_sawmill()
		"pottery":
			_pottery()
	_boundaries(half, site.kind)


## Split the back fences at the central lanes. The industrial side admits
## carts, the cottage side carries small sheltered kitchen gardens.
func _boundaries(half: Vector2, kind: String) -> void:
	_lot(0, 0)
	for side: int in [-1, 1]:
		var back := side * (half.y - 0.37)
		var edge := half.x - 0.41
		_fence(Vector2(2.3, back), Vector2(6.85, back), 0.83)
		_fence(Vector2(7.96, back), Vector2(edge, back), 0.83)
		_fence(Vector2(edge, back - side * 0.19), Vector2(edge, back - side * 5.02), 0.83)
		for j in 4:
			var p := Vector3(3.5 + j * 2.31, 0, back + side * 0.19)
			_blooms(p, 1.29, PARCHMENT if side < 0 else GOLD)
		for j in 5:
			var p := Vector3(2.1 + _random.randf_range(-0.24, 0.24), 0, back - side * (0.31 + j * 0.89))
			_tuft(p)
		if kind == "mill" and side > 0:
			continue
		_fence(Vector2(-edge, back), Vector2(-edge + 5.37, back), 0.95)
		_fence(Vector2(-edge, back - side * 0.19), Vector2(-edge, back - side * 6.27), 0.95)
		for j in 7:
			_tuft(Vector3(-edge + 0.26, -0.01, back - side * (0.69 + j * 0.85)))
	_lot(2.98, -5.38, 0, -11)
	_tub(Vector3.ZERO, 0.68, true)
	_lot(half.x - 2.4, 1.97, 0, 13)
	_barrel(Vector3.ZERO, 0.63)
	_crate(Vector3(-0.73, 0, 0.06), 0.7)
	_lot(6.06, 3.9, 0, 12)
	_blooms(Vector3.ZERO, 1.14, GOLD)
	_lot(0, 0)


## Two rows open onto the existing paved lanes. The west workyard and
## east dwellings share the same construction methods in each settlement.
func _homesteads(kind: String, half: Vector2) -> void:
	var back := half.y - 3.52
	var end := half.x - 3.05
	var detail := _random.state
	match kind:
		"mill":
			_lot(5.13, -back)
			_granary(4.45, 3.73, 1)
			_lot(end - 0.65, -back)
			_granary(5.76, 4.29, -1)
			_drain()
			_lot(5.63, back, 0, 179)
			_croft(4.92, 3.75, 2.42)
			_lot(end - 0.33, back, 0, 183)
			_croft(4.28, 3.64, 2.95)
		"timber":
			for i in 2:
				_lot(5.04 if i == 0 else end, -back, 0, 0)
				_lodge(3.93, 4.17, 3.35 + i * 1.32)
			_lot(7.52, back, 0, 180)
			var origin := frame
			frame *= Transform3D(Basis(Vector3.UP, PI / 2), Vector3.ZERO)
			_lodge(4.13, 8.39, 3.79)
			frame = origin
			_door_at_front(2.17)
			_log_porch()
		"pottery":
			for i in 2:
				_lot(7.57, (-1 if i == 0 else 1) * back, 0, 180 * i)
				_courtyard(i)
	_random.state = detail


func _drain() -> void:
	_lot(Field.MILL_DRAIN.x, Field.MILL_DRAIN.y)
	for side in [-1, 1]:
		_box(Vector3(0, 0.14, side * 1.09), Vector3(3.26, 2.04, 0.24), COBBLE)
		for i in 5:
			_box(Vector3((i - 2) * 0.61, 1.2, side * 1.09), Vector3(0.59, 0.24, 0.36), LIME)
	for i in 10:
		_wood(Vector3((i - 4.5) * 0.31, 1.07, 0), Vector3(0.29, 0.16, 2.08), _tone(OAK))
	_cover(3.1, 2.16, 1.15)
	_store("mill_amber", Vector3(0, 0.22, 0.25))
	_bale(Vector3(0, 1.15, 0))
	_bale(Vector3(0, 1.15, 0.72))


func _granary(h: float, d: float, side: int) -> void:
	# Two missing facets per opening leave a continuous floor through both stores.
	_round(Vector3.UP * (h + 2.52) * 0.5, d, h - 2.52, PARCHMENT)
	for i in 12:
		var turn := Basis(Vector3.UP, (i + 0.5) * PI / 6)
		var p := turn.z * (d * 0.485)
		if turn.z.z < 0.9 and turn.z.x * side < 0.9:
			var width := d * 0.27
			_box(p + Vector3.UP * 1.33, Vector3(width, 2.54, 0.19), PARCHMENT, turn)
			_box(p, Vector3(width + 0.05, 0.88, 0.29), COBBLE, turn)
			_wood(p + turn.x * width * 0.5 + Vector3.UP * 1.31, Vector3(0.16, 2.62, 0.26), OAK, turn)
		_wood(p + Vector3.UP * (h + 2.52) * 0.5, Vector3(0.13, h - 2.52, 0.14), OAK, turn)
		_box(p + Vector3.UP * (h - 0.57), Vector3(0.29, 0.51, 0.18), DARK, turn)
	for y in [2.55, h - 0.96, h - 0.13]:
		_round(Vector3.UP * y, d + 0.21, 0.17, BEAM)
	_wood(Vector3(0, 2.44, d * 0.44), Vector3(d * 0.62, 0.23, 0.37), BEAM)
	_lantern(Vector3(-side * 0.75, 2.08, d * 0.49))
	_crate(Vector3(-side * 0.84, 0, -0.93))
	_bale(Vector3(0.14, 0, -1.27))
	# Overlaid thatch courses leave a dark lip below the next bundle.
	_round(Vector3.UP * h, d + 0.78, 0.21, OAK)
	for i in 3:
		_round(Vector3.UP * (h + 1.03 + 0.36 * i), d + 0.88 - i * 0.81, 2.05 - i * 0.32,
				_tone(STRAW, 0.1), "spire")
	_round(Vector3.UP * (h + 2.16), 0.34, 0.37, BRONZE, "cap")
	_pennant(Vector3.UP * (h + 2.26), 0.78)
	_cover(d, d, h)


func _croft(w: float, d: float, h: float) -> void:
	_box(Vector3.UP * h * 0.5, Vector3(w, h, d), PARCHMENT)
	_box(Vector3.UP * 0.18, Vector3(w + 0.18, 0.43, d + 0.18), COBBLE)
	_gable(w, d, h, 1.79, STRAW, LIME)
	_door_at_front(d * 0.5)
	for side: int in [-1, 1]:
		var x := side * w * 0.5
		_wood(Vector3(x, h, 0), Vector3(0.56, 0.39, d + 0.65), GOLD)
		for z in [-d * 0.5, 0.0, d * 0.5]:
			_wood(Vector3(x, h * 0.5, z), Vector3(0.19, h, 0.19))
		_window(Vector3(x * 0.59, 1.29, d * 0.5 + 0.02), true)
		_planter(Vector3(x * 0.59, 0.78, d * 0.5 + 0.16), 1.06)
		_beam(Vector3(x, 0.41, -d * 0.5), Vector3(0, h, -d * 0.5), 0.13, 0.13)
	for i in 11:
		var p := Vector3(0, h + 1.8, d * (i / 10.0 - 0.5))
		_put("shaft", p, Vector3(0.38, 0.44, 0.38), _tone(GOLD), TIMBER, Basis(Vector3.RIGHT, PI / 2))
	_window(Vector3(0, h + 0.52, d * 0.5 + 0.02), false)


func _lodge(w: float, d: float, rise: float) -> void:
	_box(Vector3.UP * 0.24, Vector3(w + 0.21, 0.52, d + 0.21), STONE)
	var side_axis := Basis(Vector3.RIGHT, PI / 2)
	for side: int in [-1, 1]:
		for i in 8:
			var y := 0.52 + i * 0.23
			_sawlog(Vector3(0, y, side * d * 0.5), w + 0.49, 0.276)
			var p := Vector3(side * w * 0.5, y + 0.11, 0)
			_put("shaft", p, Vector3(0.27, d + 0.56, 0.27), _tone(OAK), TIMBER, side_axis)
			_put("shaft", p + Vector3.BACK * (d * 0.5 + 0.29), Vector3(0.205, 0.022, 0.205), LIME, TIMBER, side_axis)
	_gable(w, d, 2.29, rise, PINE, OAK)
	if d < 2.0 * w:
		_door_at_front(d * 0.5 + 0.13)
	for side: int in [-1, 1]:
		var z := side * (d * 0.5 + 0.39)
		_wood(Vector3(0, 2.32, z), Vector3(w + 0.85, 0.23, 0.21), EDGE)
		for sign_x: int in [-1, 1]:
			_beam(Vector3(sign_x * (w * 0.5 + 0.32), 2.28, z),
					Vector3(-sign_x * 0.33, 2.29 + rise * 1.15, z), 0.22, 0.22, LIME)

		var house := frame
		frame *= Transform3D(Basis(Vector3.UP, PI if side < 0 else 0), Vector3(0, 0, z - side * 0.37))
		for sign_x: int in [-1, 1]:
			_window(Vector3(sign_x * 1.13, 1.31, 0.13), true)
		_lancet(Vector3(0, 3.31, 0), 0.72, 1.17, true)
		frame = house
	for i in 3:
		_wood(Vector3(0, 2.45 + rise, (i - 1) * d * 0.41), Vector3(0.24, 0.71, 0.22), EDGE)


func _log_porch() -> void:
	for side: int in [-1, 1]:
		_rod(Vector3(side * 1.22, 1.31, 2.08), Vector3(side * 1.22, 1.98, 3.01), 0.17, OAK)
		_window(Vector3(side * 2.73, 1.29, 2.21), true)
	_wood(Vector3(0, 2.11, 2.56), Vector3(3.12, 0.21, 1.28), EDGE, Basis(Vector3.RIGHT, 0.21))
	_lantern(Vector3(0.92, 1.72, 2.92))


func _courtyard(row: int) -> void:
	var base := frame
	for i in 2:
		var x := (i - 0.5) * 4.51
		var h := 2.63 + 0.49 * i
		frame = base.translated_local(Vector3(x, 0, 0))
		_terrace(4.45, 3.91, h, CLAY if i == 0 else PARCHMENT)
		_door_at_front(1.96)
		for side: int in [-1, 1]:
			_window(Vector3(1.32 * side, 1.33, 1.98), side < 0)
		for j in 4:
			_jug(Vector3(-1.5 + j * 0.89, h + 0.13, 1.43), _random.randf_range(0.52, 0.86))
		if i == row:
			frame = frame.translated_local(Vector3(-0.34, h, -0.51))
			_terrace(2.91, 2.42, 1.97, PARCHMENT if i == 0 else CLAY)
			_window(Vector3(0, 0.94, 1.24), true)
			_round(Vector3.UP * 2.59, 2.57, 1.16, CLAY, "bell")
			_round(Vector3.UP * 3.34, 1.03, 0.43, EDGE, "cap")
		else:
			for j in 4:
				_wood(Vector3((j % 2 - 0.5) * 3.57, h + 0.9, (j / 2 - 0.5) * 2.85), Vector3(0.12, 1.96, 0.12))
			for j in 10:
				_wood(Vector3((j - 4.5) * 0.4, h + 1.91, 0), Vector3(0.31, 0.11, 3.33), EDGE)
	frame = base


func _terrace(w: float, d: float, h: float, tint: Color) -> void:
	_put("block", Vector3.UP * (h * 0.5 - 0.05), Vector3(w, h + 0.1, d), tint)
	_box(Vector3.UP * h, Vector3(w + 0.14, 0.24, d + 0.14), ASH)
	_cover(w, d, h)
	for side: int in [-1, 1]:
		_box(Vector3(0, h + 0.23, side * (d * 0.5 - 0.06)), Vector3(w, 0.24, 0.19), CLAY)
		for i in 6:
			_wood(Vector3((i - 2.5) * w / 6, h - 0.22, side * d * 0.5), Vector3(0.15, 0.17, 0.54), OAK)
		for end: int in [-1, 1]:
			_box(Vector3(side * (w * 0.5 - 0.15), h - 0.07, end * (d * 0.5 - 0.15)), Vector3(0.37, 1.17, 0.37), EDGE)


func _log_trough() -> void:
	for side: int in [-1, 1]:
		_sawlog(Vector3(0, 0.48, side * 0.39), 2.92, 0.31)
		_wood(Vector3(side * 1.23, 0.32, 0), Vector3(0.22, 0.7, 1.07), EDGE)
		_wood(Vector3(side * 0.91, 0.15, 0), Vector3(0.28, 0.29, 1.27), OAK)
	_wood(Vector3(0, 0.27, 0), Vector3(2.49, 0.14, 0.84), BEAM)
	_box(Vector3(0, 0.46, 0), Vector3(2.19, 0.08, 0.62), WATER)
	_round(Vector3(0.85, 0.86, -0.72), 0.37, 1.76, OAK)
	_wood(Vector3(0.85, 1.48, -0.42), Vector3(0.19, 0.19, 0.92), EDGE)
	_tub(Vector3(-0.71, 0, 0.88), 0.58)


func _glaze_cistern() -> void:
	_round(Vector3.UP * 0.21, 2.28, 0.51, ASH)
	_round(Vector3.UP * 0.54, 2.06, 0.26, CLAY)
	_round(Vector3.UP * 0.67, 1.86, 0.05, WATER)
	_round(Vector3.UP * 1.11, 0.75, 0.91, PARCHMENT, "cap")
	_jug(Vector3.UP * 1.52, 1.25)
	for i in 12:
		var turn := Basis(Vector3.UP, i * PI / 6)
		_box(turn * Vector3(0, 0.57, 1.05), Vector3(0.51, 0.29, 0.18), COOL if i % 2 else PARCHMENT, turn)


func _commons() -> void:
	_round(Vector3.UP * 0.22, 1.85, 0.46, STONE)
	_round(Vector3.UP * 0.48, 2.05, 0.14, ASH)
	_round(Vector3.UP * 0.554, 1.62, 0.022, WATER)
	for side in [-1, 1]:
		_wood(Vector3(side * 0.9, 1.13, 0), Vector3(0.15, 2.23, 0.142), OAK)
	_gable(1.95, 1.64, 2.21, 0.82, STRAW, EDGE)
	_rod(Vector3(-1.22, 1.67, 0), Vector3(1.22, 1.67, 0), 0.16)
	_rod(Vector3(0, 1.71, 0), Vector3(0, 0.88, 0), 0.04, GOLD)
	_tub(Vector3(0, 0.73, 0), 0.41)
	_blooms(Vector3(-0.78, 0, -0.82), 1.06, PARCHMENT)


func _mill_farm() -> void:
	_lot(-9.2, -7.22, 0.0, _random.randf_range(14.0, 22.0))
	_windmill()
	_lot(-4.25, -9.1, 0.0, -8)
	_bay_posts(2.75, 3.86, 2.37)
	_gable(2.91, 4.11, 2.4, 1.42, STRAW, EDGE)
	_cover(2.9, 4.1, 2.4)
	_round(Vector3(0, 0.26, 0), 1.51, 0.57, COBBLE)
	_round(Vector3(0, 0.68, 0), 1.39, 0.26, LIME)
	_round(Vector3(0, 1.49, 0), 0.16, 1.48, OAK)
	_wood(Vector3(0, 1.89, 0), Vector3(2.61, 0.16, 0.2), EDGE)
	_lantern(Vector3(-0.91, 1.57, 0))
	for i in 3:
		_bale(Vector3((i - 1) * 0.85, 0, -1.31))
	_lot(-4.4, -3.41, 0, 18)
	_crate(Vector3.ZERO)
	_barrel(Vector3(-1.01, 0, 0))
	_store("grain", Vector3(0, 0.99, 0))
	_store("flour", Vector3(1.06, 0.21, 0.21))
	for i in 2:
		_lot(-5.13 - i * 6.7, 7.7, 0, (1 - i * 2) * 2.5)
		_furrows(9, 15, i == 1)
	_lot(-12.93, -4.15, 0, 28)
	_cart(true)
	_lot(-11.59, -10.21, 0, 8)
	for i in 6:
		_bale(Vector3((i % 3 - 1) * 1.04, (i / 3) * 0.68, 0))
	_lot(-13.52, 0, 0, 90)
	_fence(Vector2(-11.74, -0.79), Vector2(-5.28, -0.79), 0.78)
	_fence(Vector2(-4.81, -0.79), Vector2(-2.84, -0.79), 0.78)
	_lot(-3.5, 1.99, 0, -12)
	_bale(Vector3.ZERO)
	_bale(Vector3(-1.04, 0, 0))
	_bale(Vector3(-0.45, 0.66, 0))


func _furrows(cols: int, rows: int, ripe: bool) -> void:
	var d := rows * 0.53
	var w := cols * 0.53
	_box(Vector3.ZERO, Vector3(w, 0.1, d), OAK)
	for x in cols:
		var u := (x - (cols - 1) * 0.5) * 0.53
		_box(Vector3(u, 0.059, 0), Vector3(0.36, 0.122, d), _tone(EDGE))
		for z in rows:
			var p := Vector3(u, 0.12, (z - (rows - 1) * 0.5) * 0.53)
			p.z += _random.randf_range(-0.052, 0.052)
			if not ripe:
				_rock(p + Vector3.UP * 0.16, Vector3(0.47, 0.37, 0.45), MOSS)
				_rock(p + Vector3.UP * 0.28, Vector3(0.31, 0.27, 0.32), Color("95a354"))
				continue
			for k in 3:
				var foot := p + Vector3((k - 1) * 0.142, 0, (k % 2 - 0.5) * 0.17)
				var tilt := Basis(Vector3.BACK, (1 - k) * 0.17 + 0.08 * sin(z + x))
				var h := _random.randf_range(0.59, 0.88)
				_box(foot + tilt.y * h * 0.5, Vector3(0.055, h, 0.057), _tone(GOLD), tilt)
				_put("rock", foot + tilt.y * h, Vector3(0.145, 0.32, 0.144), _tone(STRAW), MASONRY, tilt)
	for side: int in [-1, 1]:
		_fence(Vector2(-w * 0.5, d * 0.52 * side), Vector2(w * 0.5, d * 0.52 * side), 0.71)


func _saw_hall() -> void:
	_bay_posts(7.24, 5.26, 3.43)
	_cover(8.28, 6.16, 3.54)
	# Two lower roofs feed into an open clerestory above the saw frame.
	for side: int in [-1, 1]:
		var tilt := Basis(Vector3.BACK, -side * 0.41)
		for i in 6:
			var p := Vector3(side * (1.29 + i * 0.51), 4.63 - i * 0.22, 0)
			_wood(p, Vector3(0.62, 0.19, 6.16), _tone(PINE), tilt)
		for end: int in [-1, 1]:
			_rod(Vector3(side * 4.11, 3.34, end * 3.04), Vector3(side * 0.94, 4.73, end * 3.04), 0.22, LIME)
			_wood(Vector3(side * 1.12, 4.42, end * 2.63), Vector3(0.22, 2.12, 0.22), EDGE)
		_vent(Vector3(side * 1.11, 5.12, 0), 0.14, 5.7, 0.72, EDGE)
	_gable(2.18, 5.73, 5.51, 1.58, PINE, EDGE)
	_lantern(Vector3(2.95, 2.82, 2.76))


func _drying_house() -> void:
	_bay_posts(7.34, 4.48, 2.79)
	_cover(7.98, 5.11, 2.91)
	for side: int in [-1, 1]:
		var x := side * 1.92
		var base := frame
		frame = base.translated_local(Vector3(x, 0, 0))
		_gable(3.29, 4.46, 2.86, 0.83, CLAY, PARCHMENT)
		_vent(Vector3(0, 3.15, 2.27), 0.79, 0.12, 0.43, OAK)
		frame = base
		for j in 3:
			var p := Vector3(x, 2.34, (j - 1) * 2.1)
			_wood(p, Vector3(3.61, 0.1, 0.38), EDGE)
			for hanger: int in [-1, 1]:
				_wood(p + Vector3(hanger * 1.65, 0.28, 0), Vector3(0.09, 0.62, 0.09))
			for k in 4:
				_jug(p + Vector3((k - 1.5) * 0.72, 0.07, 0), 0.37)
	_wood(Vector3(0, 2.80, 0), Vector3(0.24, 0.33, 5.12))
	_lantern(Vector3(0, 2.26, 2.37))


func _sawmill() -> void:
	_lot(-7.6, -7.4, 0, -4)
	_saw_hall()
	work_frame = Transform3D(Basis.IDENTITY, Vector3(-6.06, 0, -4.55))
	for side: int in [-1, 1]:
		var p := Vector3(side * 1.53, 0.8, 0.14)
		_wood(p, Vector3(0.23, 0.22, 1.56), EDGE)
		for end: int in [-1, 1]:
			_rod(p + Vector3(0, 0.21, -end * 0.33), p + Vector3(0, -0.82, end * 0.64), 0.156)
	_sawlog(Vector3(0, 1.17, 0.14), 4.88, 0.51)
	# The blade sits in a two-handled frame, perpendicular to the log.
	for z in [-0.75, 1.04]:
		_wood(Vector3(-0.43, 1.57, z), Vector3(0.095, 0.96, 0.085), OAK)
	_wood(Vector3(-0.43, 1.86, 0.14), Vector3(0.077, 0.104, 2.15), EDGE)
	_box(Vector3(-0.43, 1.32, 0.14), Vector3(0.042, 0.126, 1.85), LEAD)
	_figure(Vector3(-0.52, 0, 1.52), 180, MOSS, Pose.SMITH)
	_figure(Vector3(-0.34, 0, -1.31), 0, WINE, Pose.SMITH)
	_lot(-7.78, 8.16, 0, 5)
	for k in 3:
		for j in 5 - k:
			var p := Vector3(_random.randf_range(-0.18, 0.18), 0.28 + 0.47 * k, (j - 2 + k * 0.5) * 0.56)
			_sawlog(p, _random.randf_range(5.8, 6.54), 0.54)
	for i in 3:
		_stack(Vector3((i - 1) * 1.04, 0, 2.42))
	_lot(-9.28, 3.63, 0, -4)
	for i in 5:
		for j in 4:
			_wood(Vector3(0, i * 0.18 + 0.086, (j - 1.5) * 0.37), Vector3(4.1, 0.158, 0.344), _tone(LIME))
	_lot(-4.3, 4.89, 0, 68)
	_cart()
	_lot(-3.62, -3.56)
	_crate(Vector3.ZERO, 0.74)
	_store("mushroom", Vector3(0, 0.91, 0))
	_store("oil_fruit", Vector3(0.74, 0.19, 0.54))
	_lot(-4.12, -7.2, 0, -29)
	_chopping_block()
	_lot(-9.38, -3.28, 0, 11)
	for i in 2:
		_stack(Vector3(i * 1.1, 0, 0))
	_lot(-6.21, -7.38)
	for i in 28:
		var chip := Vector3(_random.randf_range(-2.89, 0.8), 0.016, _random.randf_range(-1.12, 1.12))
		_wood(chip, Vector3(_random.randf_range(0.09, 0.38), 0.032, 0.057), _tone(LIME),
				Basis(Vector3.UP, _random.randf_range(0, PI)))
	_lot(0, 0)
	_cypress(-11.65, -11.47, 5.8)
	_cypress(-9.76, -11.74, 4.6)


func _chopping_block() -> void:
	_round(Vector3.UP * 0.36, 0.83, 0.74, BEAM)
	_round(Vector3.UP * 0.74, 0.74, 0.03, LIME)
	_round(Vector3.UP * 0.76, 0.46, 0.019, EDGE)
	var tilt := Basis(Vector3.BACK, -0.51)
	_wood(Vector3(0.19, 1.24, 0), Vector3(0.064, 1.14, 0.072), OAK, tilt)
	_box(Vector3(-0.13, 0.86, 0), Vector3(0.43, 0.24, 0.072), LEAD, tilt)
	_box(Vector3(-0.33, 0.97, 0), Vector3(0.065, 0.28, 0.076), ASH, tilt)
	_stack(Vector3(-0.24, 0, -1.04))


func _sawlog(at: Vector3, length: float, d: float) -> void:
	var tilt := Basis(Vector3.BACK, PI * 0.5)
	_put("shaft", at, Vector3(d, length, d), _tone(OAK), TIMBER, tilt)
	for side: int in [-1, 1]:
		var tip := at + Vector3.RIGHT * side * length * 0.5
		for i in 3:
			var diameter := d * (0.88 - 0.29 * i)
			_put("shaft", tip, Vector3(diameter, 0.014 + 0.009 * i, diameter), LIME if i != 1 else EDGE, TIMBER, tilt)


func _pottery() -> void:
	for i in 2:
		_lot(-5.06 - i * 5.23, -7.12, 0, i * 23 - 5)
		_round(Vector3.UP * 0.45, 3.86, 0.97, STONE)
		_round(Vector3.UP * 1.47, 3.78, 1.84, CLAY, "cap")
		_round(Vector3.UP * 2.66, 2.47, 0.81, EDGE, "bell")
		var neck := 2.13 + i * 1.63
		_round(Vector3.UP * (3.0 + neck * 0.5), 1.28, neck, CLAY, "cap")
		for j in 3:
			_round(Vector3.UP * (3.16 + (neck - 0.22) * j / 2), 1.37 - j * 0.22, 0.13, IRON)
		_round(Vector3.UP * (3.1 + neck), 1.07, 0.25, ASH)
		_round(Vector3.UP * (3.24 + neck), 0.79, 0.04, DARK)
		for h in [0.84, 2.39, 4.16]:
			_round(Vector3.UP * h, 3.91 if h < 1 else (2.51 if h < 3 else 0.94), 0.14, BEAM)
		_box(Vector3(0, 0.56, 1.82), Vector3(1.45, 1.14, 0.4), LEAD)
		_box(Vector3(0, 0.49, 2.04), Vector3(1.06, 0.77, 0.12), DARK)
		if i == 0:
			_hearth(Vector3(0, 0.11, 2.17), 0.75)
			work_frame = frame.translated_local(Vector3(0, 0, 2.25))
		for j in 9:
			var turn := Basis(Vector3.BACK, j * PI / 8)
			_box(Vector3(0, 0.76, 2.0) + turn.x * 0.67, Vector3(0.32, 0.22, 0.37), _tone(ASH), turn)
		_stack(Vector3(-1.73, 0, 1.9))
	_lot(-7.3, 7.79, 0, 180)
	_drying_house()
	for i in 3:
		var at := Vector3(0, 0.23 + i * 0.64, -1.17)
		_wood(at, Vector3(5.92, 0.113, 0.8), EDGE)
		for j in 8:
			_jug(at + Vector3((j - 3.5) * 0.71, 0.057, 0), _random.randf_range(0.39, 0.57))
	for x in [-2.84, 2.84]:
		_wood(Vector3(x, 0.87, -1.17), Vector3(0.13, 1.81, 0.18))
	_round(Vector3(-1.2, 0.35, 1.14), 0.32, 0.72, OAK)
	_round(Vector3(-1.2, 0.74, 1.14), 0.9, 0.09, LIME)
	_jug(Vector3(-1.2, 0.8, 1.14), 0.46)
	_figure(Vector3(-1.24, 0, 0.42), -5, COOL, Pose.SMITH)
	_lot(-3.53, 4.22)
	_basin(Vector3.ZERO, 1.47, CLAY)
	_store("clay", Vector3(0.71, 0.24, -1.12))
	_store("fired_shell", Vector3(0.19, 0.24, -1.06))
	_lot(-9.32, -2.62, 0, -7)
	for i in 3:
		_stack(Vector3((i - 1) * 1.17, 0, 0))
	_lot(-3.44, -8.95, 0, 11)
	_barrel(Vector3.ZERO)
	_barrel(Vector3(-0.81, 0, 0.19))
	_lot(-10.79, 3.45, 0, 93)
	_cart()
	_lot(7.88, -3.37, 0, 7)
	_wood(Vector3(0, 0.75, 0), Vector3(2.32, 0.14, 0.89), EDGE)
	for side: int in [-1, 1]:
		_wood(Vector3(side * 0.9, 0.35, 0), Vector3(0.16, 0.78, 0.68), OAK)
	for i in 4:
		_jug(Vector3((i - 1.5) * 0.53, 0.82, 0), 0.57 if i % 2 else 0.42)


func _jug(at: Vector3, h: float) -> void:
	var tint := _tone(CLAY)
	_round(at + Vector3.UP * (h * 0.16), 0.62 * h, 0.34 * h, tint)
	_rock(at + Vector3.UP * h * 0.43, Vector3(0.92, 0.8, 0.92) * h, tint)
	_round(at + Vector3.UP * (h * 0.81), 0.4 * h, 0.34 * h, tint)
	_round(at + Vector3.UP * (h * 0.97), 0.56 * h, 0.09 * h, GOLD)
	_round(at + Vector3.UP * h * 1.02, 0.36 * h, 0.01 * h, DARK)
