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
	var roof := EDGE if mill else (SLATE if timber else CLAY)
	var half: Vector2 = site.bounds.size / 2
	var stoops: Array[Vector3] = []
	for i in 4:
		var side := -1 if i < 2 else 1
		var x := 5.08 if i % 2 == 0 else half.x - 2.91
		var z := side * (half.y - 3.55) + _random.randf_range(-0.48, 0.48)
		var front := 0.0 if side < 0 else 180.0
		var w := _random.randf_range(3.37, 4.18)
		var h := _random.randf_range(2.36, 3.24) + (1.62 if i == 1 else 0.0)
		var pitch := _random.randf_range(-4.0, 4.0)
		var depth := _random.randf_range(3.2, 4.12)
		stoops.append(_cottage(x, z, front + pitch, w, depth, h, _tone(roof if i != 2 else LEAD), i % 3 as Doorstep))
		# The city cottages normally sit on a raised street. Continue their
		# foundations through the apron down to the level village lot.
		_box(Vector3(0, -0.08, 0), Vector3(w + 0.17, 0.21, depth + 0.17), STONE)
		_box(Vector3(0, -0.081, depth / 2 + 0.27), Vector3(w, 0.122, 0.59), COBBLE)
	_lot(0, 0)
	for i in [0, 2]:
		_swag(stoops[i], stoops[i + 1], i == 2)
	_signal(Vector3(2.55, 0, -2.55), dye)
	_signal(Vector3(-2.53, 0, 2.66), dye)
	_cypress(half.x - 0.7, -3.15, 4.78)
	_cypress(half.x - 0.74, 4.57, 4.07)
	_lot(5.08, -3.22, 0, -5.5)
	_stall(dye, Goods.BREAD if mill else (Goods.PRODUCE if timber else Goods.CLOTH))
	weather_cover.append(frame * AABB(Vector3(-1.36, 1.98, -0.84), Vector3(2.72, 0, 1.68)))
	_lot(8.45, 3.5, 0, 179)
	_commons()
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


func _commons() -> void:
	_round(Vector3.UP * 0.22, 1.85, 0.46, STONE)
	_round(Vector3.UP * 0.48, 2.05, 0.14, ASH)
	_round(Vector3.UP * 0.554, 1.62, 0.022, WATER)
	for side in [-1, 1]:
		_wood(Vector3(side * 0.9, 1.13, 0), Vector3(0.15, 2.23, 0.142), OAK)
	_gable(1.95, 1.64, 2.21, 0.82, SLATE, EDGE)
	_rod(Vector3(-1.22, 1.67, 0), Vector3(1.22, 1.67, 0), 0.16)
	_rod(Vector3(0, 1.71, 0), Vector3(0, 0.88, 0), 0.04, GOLD)
	_tub(Vector3(0, 0.73, 0), 0.41)
	_blooms(Vector3(-0.78, 0, -0.82), 1.06, PARCHMENT)


func _mill_farm() -> void:
	_lot(-9.2, -7.22, 0.0, _random.randf_range(14.0, 22.0))
	_windmill()
	_lot(-4.25, -9.1, 0.0, -8)
	_shed(3.08, 4.21, 2.34, OAK)
	for i in 5:
		_bale(Vector3((i % 2 - 0.5) * 1.03, floorf(i / 2.0) * 0.65, -0.71))
	_figure(Vector3(-0.17, 0, 1.38), 41, PINE, Pose.PORTER)
	_lot(-4.4, -3.41, 0, 18)
	_crate(Vector3.ZERO)
	_barrel(Vector3(-1.01, 0, 0))
	_store("grain", Vector3(0, 0.99, 0))
	_store("flour", Vector3(1.06, 0.21, 0.21))
	for i in 2:
		_lot(-5.45 - i * 6.05, 7.7, 0, (1 - i * 2) * 2.5)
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


func _sawmill() -> void:
	_lot(-7.6, -7.4, 0, -4)
	_shed(7.63, 5.6, 3.52, PINE)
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
		_round(Vector3.UP * 3.57, 1.02, 1.21, CLAY, "cap")
		for h in [0.84, 2.39, 4.16]:
			_round(Vector3.UP * h, 3.91 if h < 1 else (2.51 if h < 3 else 0.94), 0.14, BEAM)
		_box(Vector3(0, 0.56, 1.82), Vector3(1.45, 1.14, 0.4), LEAD)
		_box(Vector3(0, 0.49, 2.04), Vector3(1.06, 0.77, 0.12), DARK)
		if i == 0:
			_hearth(Vector3(0, 0.11, 2.17), 0.75)
		for j in 9:
			var turn := Basis(Vector3.BACK, j * PI / 8)
			_box(Vector3(0, 0.76, 2.0) + turn.x * 0.67, Vector3(0.32, 0.22, 0.37), _tone(ASH), turn)
		_stack(Vector3(-1.73, 0, 1.9))
	_lot(-7.3, 7.79, 0, 180)
	_shed(7.55, 4.78, 2.73, CLAY)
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
