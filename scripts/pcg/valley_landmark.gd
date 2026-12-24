extends "res://scripts/pcg/valley_kit.gd"

var passage := PackedVector3Array()


func landmark(site: Dictionary, field: Field, physics: bool) -> void:
	_random.seed = site.seed
	playable = physics
	match site.kind:
		"mine":
			_mine(site, field)
		"harbour":
			_port(site, field)
		"ruins":
			_floodgate(site, field)


func _mine(site: Dictionary, field: Field) -> void:
	_lot(6.4, -5.2, 0, -6)
	_winding_house()
	_lot(6.25, 4.93, 0, 183)
	_forge()
	_figure(Vector3(0.92, 0, 0.21), -26, COOL, Pose.SMITH)
	_box(Vector3(0.71, 0.38, 0.89), Vector3(0.94, 0.74, 0.51), IRON)
	_hearth(Vector3(-1.39, 0, -0.65), 1.12)
	_barrel(Vector3(-1.79, 0, 0.56))
	_lot(0, 0, 0, 90)
	_signal(Vector3(2.53, 0, -2.3), WINE)
	_figure(Vector3(-2.53, 0, -2.09), 46, OAK, Pose.PORTER)
	# The field owns the cut. Rails follow the same profile down to the ore face.
	var gate := frame
	work_frame = gate.translated_local(Vector3(0, Field.adit_floor(6.6), -6.6))
	for i in 15:
		var run := 1.75 + i * 0.5
		var y := Field.adit_floor(run)
		_put("step", Vector3(0, y + 0.014, -run), Vector3(1.48, 0.056, 0.13), _tone(BEAM), TIMBER)
		for side: int in [-1, 1]:
			var next := Field.adit_floor(run + 0.5)
			var tilt := Basis(Vector3.RIGHT, atan2(next - y, 0.5))
			_put("step", Vector3(side * 0.48, 0.052 + (y + next) * 0.5, -run - 0.25),
					Vector3(0.065, 0.048, 0.53), IRON, TIMBER, tilt)
	for i in 4:
		var run := 3.0 + 1.96 * i
		frame = gate.translated_local(Vector3(0, Field.adit_floor(run), -run))
		for side: int in [-1, 1]:
			_wood(Vector3(side * 1.38, 1.41, 0), Vector3(0.264, 2.96, 0.32), EDGE)
			_rod(Vector3(side * 1.38, 1.86, 0), Vector3(side * 0.54, 2.77, 0), 0.178)
			_round(Vector3(side * 1.38, 0.16, 0), 0.52, 0.39, STONE)
		_wood(Vector3.UP * 2.87, Vector3(3.59, 0.32, 0.36), OAK)
		if i == 0:
			for side: int in [-1, 1]:
				for y in [0.56, 2.47, 2.86]:
					_box(Vector3(side * 1.38, y, 0), Vector3(0.34, 0.145, 0.41), IRON)
					_round(Vector3(side * 1.38, y, 0.211), 0.068, 0.072, BRONZE)
			_wood(Vector3(0, 3.28, 0.375), Vector3(2.23, 0.58, 0.28), BEAM)
			for side: int in [-1, 1]:
				var tilt := Basis(Vector3.BACK, side * 0.87)
				_wood(Vector3(side * 0.82, 3.03, 0.198), Vector3(0.121, 0.69, 0.21), BEAM)
				_wood(Vector3(0, 3.27, 0.54 + side * 0.009), Vector3(0.066, 0.78, 0.06), GOLD, tilt)
				_box(Vector3(0, 3.27, 0.56) + tilt.y * 0.31, Vector3(0.43, 0.095, 0.071), ASH, tilt)
		_lantern(Vector3(0.79 if i % 2 else -0.79, 2.18, 0.22))
		if i == 3:
			continue
		_box(Vector3(0, 3.1, -0.98), Vector3(3.82, 0.45, 2.03), STONE)
		weather_cover.append(frame * AABB(Vector3(-1.8, 2.9, -2.0), Vector3(3.6, 0.1, 2.0)))
		for side: int in [-1, 1]:
			_box(Vector3(side * 1.72, 1.36, -0.98), Vector3(0.54, 3.35, 2.03), COOL)
			for j in 4:
				_wood(Vector3(side * 1.46, 0.47 + j * 0.62, -0.98), Vector3(0.147, 0.21, 2.03))
			_rock(Vector3(side * 2.36, 2.38, -1.0), Vector3(2.01, 2.45, 2.47), STONE)
		var crest := Vector3(_random.randf_range(-0.47, 0.47), 3.35 + i * 0.36, -1.22)
		_rock(crest, Vector3(4.16, 1.29 + i * 0.44, 3.45), STONE)
		_rock(crest + Vector3.UP * (0.42 + i * 0.25), Vector3(3.53, 0.71, 2.88), MOSS)
	frame = gate
	_scree(site, field)
	for i in 12:
		var at := Vector3(_random.randf_range(-1.32, 1.32), _random.randf_range(-0.8, 1.19), -9.26)
		_rock(at, Vector3(0.57, 0.68, 0.51), BRONZE if i % 3 == 0 else COOL)
	_store("stone", Vector3(-0.4, -0.86, -8.23))
	_store("mushroom", Vector3(0.57, -0.86, -7.52))
	passage = frame * PackedVector3Array([Vector3(0, 0.85, -1.35), Vector3(0, -0.32, -7.32)])
	_lot(2.91, 5.17, 0, -8)
	_cart()
	_lot(3.07, -5.68, 0, -74)
	_stack(Vector3.ZERO)
	_stack(Vector3(1.15, 0, 0))
	_lot(8.64, -2.01, 0, -6)
	_barrel(Vector3.ZERO)
	_crate(Vector3(-1.16, 0, 0))


## Winding house. The rear legs take the pull of the cable, while the
## front stays open above the ore doors. The adit uses its original grade.
func _winding_house() -> void:
	_box(Vector3(0, 1.32, 0), Vector3(5.35, 2.76, 3.46), SLATE)
	_box(Vector3(0, 0.26, 0), Vector3(5.58, 0.61, 3.63), STONE)
	_box(Vector3(0, 2.76, 0), Vector3(5.92, 0.28, 3.94), LEAD)
	_cover(5.92, 3.94, 2.8)
	_loading_doors(1.76, 2.32, 2.12)
	for side: int in [-1, 1]:
		_vent(Vector3(side * 1.93, 1.63, 1.77), 0.87, 0.16, 0.85, EDGE)
		for end: int in [-1, 1]:
			var low := Vector3(side * 2.34, 2.88, end * 1.56)
			var high := Vector3(side * 1.24, 8.08, end * 0.84)
			_rod(low, high, 0.35, OAK)
			_box(low, Vector3(0.62, 0.47, 0.62), IRON)
			_rod(low, Vector3(-low.x * 0.74, 5.39, end * 1.22), 0.17, EDGE)
			_rod(low.lerp(high, 0.49), Vector3(-high.x, high.y, high.z), 0.18, EDGE)
			_rod(low, Vector3(high.x, high.y, -high.z), 0.17, BEAM)
		_wood(Vector3(0, 5.42, side * 1.25), Vector3(4.11, 0.29, 0.29), OAK)
		_wood(Vector3(side * 1.82, 5.42, 0), Vector3(0.29, 0.29, 2.69), OAK)
		_wood(Vector3(0, 8.12, side * 0.85), Vector3(3.33, 0.35, 0.36), OAK)
		_box(Vector3(0, 8.38, side * 0.85), Vector3(0.69, 0.35, 0.46), IRON)
		_rod(Vector3(1.24, 8.43, side * 1.24), Vector3(1.41, 3.02, side * 1.24), 0.063, IRON)
	var base := frame
	frame *= Transform3D(Basis(Vector3.UP, -PI / 2), Vector3.UP * 8.43)
	_rod(Vector3.LEFT * 1.61, Vector3.RIGHT * 1.61, 0.28, BRONZE)
	for side: int in [-1, 1]:
		_wheel(Vector3.RIGHT * side * 1.24, 1.24)
	frame = base
	_lantern(Vector3(1.46, 2.22, 2.03))


func _loading_doors(z: float, w: float, h: float) -> void:
	_box(Vector3(0, h * 0.5, z), Vector3(w + 0.21, h + 0.13, 0.17), DARK)
	for i in 10:
		_wood(Vector3((i - 4.5) * w / 10, h * 0.5, z + 0.09), Vector3(w * 0.094, h, 0.12), _tone(EDGE))
	for side: int in [-1, 1]:
		_rod(Vector3(0, 0.13, z + 0.19), Vector3(side * w * 0.48, h - 0.15, z + 0.19), 0.13, BEAM)
		for y in [0.25, h - 0.25]:
			_box(Vector3(side * w * 0.38, y, z + 0.24), Vector3(w * 0.24, 0.095, 0.066), IRON)
	_wood(Vector3(0, h, z + 0.17), Vector3(w + 0.55, 0.26, 0.29))


func _forge() -> void:
	_bay_posts(4.92, 3.42, 2.86)
	_cover(5.64, 4.15, 2.99)
	for i in 8:
		_box(Vector3(0, 3.42 - 0.135 * i, (i - 3.5) * 0.54), Vector3(5.64, 0.14, 0.64),
				_tone(LEAD), Basis(Vector3.RIGHT, 0.2))
	var p := Vector3(-1.39, 0, -0.65)
	for side: int in [-1, 1]:
		_box(p + Vector3(side * 0.73, 0.91, 0), Vector3(0.34, 1.88, 1.45), STONE)
	_box(p + Vector3(0, 1.18, -0.67), Vector3(1.73, 2.48, 0.3), COBBLE)
	_round(p + Vector3.UP * 2.33, 2.41, 1.23, IRON, "cap")
	_round(p + Vector3.UP * 4.52, 1.32, 3.54, STONE, "cap")
	for i in 4:
		_round(p + Vector3.UP * (3.74 + i * 0.85), 1.29 - i * 0.11, 0.18, IRON)
	_round(p + Vector3.UP * 6.41, 1.14, 0.24, COBBLE)
	_round(p + Vector3.UP * 6.54, 0.82, 0.04, DARK)


func _scree(site: Dictionary, field: Field) -> void:
	# Sink the outer talus into the cut shoulders, clear of the tracks.
	for side: int in [-1, 1]:
		for i in 9:
			var run := 3.43 + i * 0.85
			var x := side * _random.randf_range(2.86, 3.21)
			var d := _random.randf_range(2.12, 2.74)
			var h := _random.randf_range(2.13, 3.17)
			var foot := field.height(site.at + Vector2(-run, -x)) - float(site.origin.y)
			_rock(Vector3(x, foot + 0.34, -run), Vector3(d, h, d), STONE if i % 3 else COOL)
			for j in 3:
				var flank := side * _random.randf_range(4.2, 5.73)
				var z := -run + _random.randf_range(-0.53, 0.53)
				var ground := field.height(site.at + Vector2(z, -flank)) - float(site.origin.y)
				var at := Vector3(flank, ground, z)
				if j == 0:
					_rock(at, Vector3(1.43, 1.28, 1.41), _tone(MOSS if i % 2 else STONE))
				else:
					_tuft(at)


func _port(site: Dictionary, field: Field) -> void:
	_lot(-6.87, -4.38, 0, 3.6)
	_warehouse()
	_standard(Vector3(0, 2.01, 2.61), 0.81, COOL)
	_lot(6.28, -4.93, 0, -3)
	_sail_loft()
	for i in 5:
		_crate(Vector3(1.15 - i % 3, floorf(i / 3.0) * 0.97, -0.82), 0.97)
	_figure(Vector3(0.52, 0, 1.53), -20, COOL, Pose.PORTER)
	_lot(-5.03, 4.43, 0, 152)
	_stall(COOL, Goods.PRODUCE)
	weather_cover.append(frame * AABB(Vector3(-1.36, 1.98, -0.84), Vector3(2.72, 0, 1.68)))
	_lot(-8.02, 3.48, 0, -6)
	_cart()
	_lot(-9.27, -1.73, 0, 4)
	for i in 3:
		_barrel(Vector3(i * 0.93, 0, 0))
	_lot(9.76, -1.91, 0, -4)
	_crate(Vector3.ZERO)
	_crate(Vector3(-0.91, 0, 0))
	_crate(Vector3(-0.49, 0.87, 0))
	_lot(6.7, 4.6, 0, 48)
	_beacon()
	_lot(0, 0)
	_signal(Vector3(2.1, 0, 6.08), COOL)
	_signal(Vector3(-2.1, 0, 6.08), COOL)
	# Graded apron, a short descent and a T pier on piles.
	var sea: float = field.water_level - site.origin.y
	var end := Vector3(0, sea + 0.93, Field.pier_length(site.extra))
	work_frame = Transform3D(Basis.IDENTITY, end + Vector3.RIGHT * 2.24)
	var prev := Vector3(0, -0.022, 6.54)
	var sections: int = Field.PIER_SECTIONS + site.extra
	for i in sections:
		var t := (i + 1) / float(sections)
		var p := Vector3(0, end.y * smoothstep(0.22, 0.75, t), lerpf(6.54, end.z - 1.52, t))
		_deck(prev, p, 3.14, i < sections - 1)
		for sign_x in [-1, 1]:
			_pile(site, field, p + Vector3.RIGHT * sign_x * 1.42)
		prev = p
	for i in 4:
		var a := end + Vector3.RIGHT * (i - 2) * 3.12
		_deck(a, a + Vector3.RIGHT * 3.12, 3.04, false)
		for side: int in [-1, 1]:
			if i != 2:
				_pile(site, field, a + Vector3.BACK * side * 1.32)
			if i == 3:
				_pile(site, field, a + Vector3(3.12, 0, side * 1.32))
	_barrel(end + Vector3(-5.35, 0, 0.78))
	_crate(end + Vector3(-4.42, 0, 0.65))
	_figure(end + Vector3(3.72, 0, 0.44), 35, OAK, Pose.DRINK)
	_store("grain", end + Vector3(-2.46, 0.19, -0.54))
	_store("clay", end + Vector3(-3.21, 0.2, 0.17))
	_lot(5.12, end.z, end.y, -19)
	_derrick()
	_lot(-1.13, end.z + 3.55, sea, 86)
	_barge()
	var berth := frame
	_lot(0, 0)
	for side: int in [-1, 1]:
		# Fix both hawsers to the actual pile caps and the raised gunwale.
		var post := end + Vector3(side * 3.12, 0.82, 1.32)
		var cleat := berth * Vector3(0.794, 1.33, side * 3.02)
		_hawser(post, cleat, 0.3)
		_round(post, 0.308, 0.11, OAK)
		_round(cleat, 0.132, 0.225, IRON)


## Narrow stepped gables mark the separate bays of the bonded warehouse.
func _warehouse() -> void:
	var base := frame
	for side: int in [-1, 1]:
		frame = base.translated_local(Vector3(side * 1.92, 0, 0))
		var h := 4.08 if side < 0 else 3.48
		_box(Vector3.UP * h * 0.5, Vector3(3.79, h, 4.62), PARCHMENT if side < 0 else LIME)
		_box(Vector3.UP * 0.27, Vector3(3.83, 0.64, 4.71), STONE)
		_gable(3.18, 4.09, h, 2.13, COOL, ASH)
		for end: int in [-1, 1]:
			for i in 4:
				var w := 3.90 - i * 1.04
				var y := h + i * 0.63
				_box(Vector3(0, y + 0.31, end * 2.31), Vector3(w, 0.66, 0.29), ASH)
				_box(Vector3(0, y + 0.64, end * 2.31), Vector3(w + 0.08, 0.14, 0.41), LEAD)
			_wood(Vector3(0, 2.12, end * 2.34), Vector3(3.81, 0.16, 0.23), COOL)
			_wood(Vector3(end * 1.84, h * 0.5, 2.31), Vector3(0.18, h, 0.18), EDGE)
		_loading_doors(2.34, 2.25, 1.97)
		for j in 3:
			_window(Vector3((j - 1) * 1.12, 2.79, 2.35), j != 1)
		_vent(Vector3(0, h + 0.42, 2.5), 0.73, 0.16, 0.82, COOL)
		_wood(Vector3(0, h + 1.16, 2.83), Vector3(0.21, 0.24, 1.73), BEAM)
		_rod(Vector3(0, h + 0.62, 2.55), Vector3(0, h + 1.09, 3.31), 0.12)
		_rod(Vector3(0, h + 1.01, 3.55), Vector3(0, h - 0.46, 3.55), 0.035)
		_round(Vector3(0, h - 0.48, 3.55), 0.24, 0.31, BRONZE)
	frame = base


func _sail_loft() -> void:
	_bay_posts(5.84, 4.15, 3.24)
	_cover(6.47, 4.86, 3.37)
	# Taut cloth panels span the rafters of the open waterfront store.
	for i in 12:
		for side: int in [-1, 1]:
			var turn := Basis(Vector3.BACK, -side * 0.51)
			var center := Vector3(side * 1.62, 4.17, (i - 5.5) * 0.404)
			_wood(center, Vector3(3.74, 0.116, 0.411), PARCHMENT if i % 3 == 0 else COOL, turn)
	for side: int in [-1, 1]:
		for end: int in [-1, 1]:
			_rod(Vector3(side * 3.28, 3.22, end * 2.46), Vector3(0, 5.14, end * 2.46), 0.19, EDGE)
		_wood(Vector3(0, 4.16, side * 2.14), Vector3(0.18, 1.89, 0.18), OAK)
	_wood(Vector3(0, 5.14, 0), Vector3(0.25, 0.24, 5.13), EDGE)
	_lantern(Vector3(-2.38, 2.67, 2.22))


func _hawser(a: Vector3, b: Vector3, sag: float) -> void:
	var prev := a
	for i in 8:
		var t := float(i + 1) / 8
		var p := a.lerp(b, t) + Vector3.DOWN * (4.0 * t * (1.0 - t) * sag)
		_rod(prev, p, 0.051, EDGE)
		prev = p


func _derrick() -> void:
	# A hand winch takes the load over a sheave at the end of the jib.
	_round(Vector3.UP * 0.14, 1.47, 0.28, STONE)
	_round(Vector3.UP * 0.38, 1.13, 0.23, IRON)
	_wood(Vector3.UP * 2.31, Vector3(0.41, 4.18, 0.41), BEAM)
	for h in [0.59, 1.73, 3.81, 4.26]:
		_box(Vector3.UP * h, Vector3(0.48, 0.141, 0.48), BRONZE)
	var pivot := Vector3(0, 3.98, 0)
	var tip := Vector3(0, 3.98, 3.36)
	_wood((pivot + tip) * 0.5, Vector3(0.31, 0.26, 3.98), OAK)
	_rod(Vector3.UP * 1.55, tip + Vector3.FORWARD * 0.56, 0.221, EDGE)
	for side: int in [-1, 1]:
		_rod(Vector3(side * 0.63, 0.18, 0), Vector3(0, 1.57, 0), 0.135, EDGE)
		_wood(Vector3(side * 0.36, 1.36, -0.33), Vector3(0.102, 0.16, 0.93), BEAM)
	var axle := Basis(Vector3.BACK, PI / 2)
	var crank := Vector3(0, 1.45, -0.61)
	_put("shaft", crank, Vector3(0.37, 1.09, 0.37), OAK, TIMBER, axle)
	_wheel(crank + Vector3.LEFT * 0.54, 0.63)
	_wood(crank + Vector3(-0.66, 0, 0.45), Vector3(0.32, 0.07, 0.074), BRONZE)
	for j in 7:
		_put("shaft", crank + Vector3.RIGHT * (j - 3) * 0.074, Vector3(0.47, 0.063, 0.47), EDGE, TIMBER, axle)
	var top := pivot + Vector3(0, 0.29, -0.29)
	var block := tip + Vector3.UP * 0.29
	_rod(crank + Vector3.FORWARD * 0.23, top, 0.058)
	_rod(top, block, 0.058)
	for p in [top, block]:
		_put("shaft", p + Vector3.DOWN * 0.17, Vector3(0.36, 0.36, 0.36), BRONZE, TIMBER, axle)
	var hook := tip + Vector3(0, -1.28, 0.18)
	_rod(block + Vector3.BACK * 0.18, hook, 0.061, BEAM)
	_round(hook, 0.21, 0.22, IRON)
	var load := hook + Vector3.DOWN * 1.63
	_crate(load, 0.96)
	for side: int in [-1, 1]:
		for end: int in [-1, 1]:
			_rod(load + Vector3(side * 0.43, 0.97, end * 0.39), hook, 0.051)


func _pile(site: Dictionary, field: Field, p: Vector3) -> void:
	var h: float = maxf(1.2, site.origin.y + p.y + 1.30 - field.height(site.at + Vector2(p.x, p.z)))
	_wood(p + Vector3.UP * (1.02 - h / 2), Vector3(0.239, h, 0.239), OAK)
	_round(p + Vector3.UP * 0.92, 0.34, 0.16, BRONZE)


func _beacon() -> void:
	_round(Vector3.UP * 0.32, 4.26, 0.74, STONE)
	_round(Vector3.UP * 3.57, 4.01, 6.14, LIME, "cap")
	_round(Vector3.UP * 3.81, 3.27, 0.89, WINE, "cap")
	_door_at_front(1.97)
	_round(Vector3.UP * 6.56, 3.43, 0.35, LEAD)
	_round(Vector3.UP * 7.49, 1.96, 1.59, DARK)
	_put("shaft", Vector3.UP * 7.56, Vector3(2.13, 1.26, 2.13), EMBER, LAMP)
	for i in 8:
		var turn := Basis(Vector3.UP, PI * i / 4)
		_wood(turn * Vector3(0, 7.44, 1.11), Vector3(0.14, 1.6, 0.14), BEAM, turn)
		_wood(turn * Vector3(0, 7.13, 1.58), Vector3(1.33, 0.11, 0.11), BEAM, turn)
		_wood(turn * Vector3(0.61, 6.89, 1.58), Vector3(0.07, 0.74, 0.07), IRON, turn)
	_round(Vector3.UP * 8.76, 3.18, 1.55, LEAD, "spire")
	_pennant(Vector3.UP * 9.37, 1.16)


func _barge() -> void:
	# Moored cargo vessel with rising strakes, a mast, furled sail and stays.
	for i in 6:
		var z := (i - 2.5) * 1.21
		var w := 2.59 - 0.109 * z * z
		var lift := z * z * 0.042
		_wood(Vector3(0, 0.03 + lift, z), Vector3(w, 0.86, 1.23), OAK)
		_wood(Vector3(0, 0.472 + lift, z), Vector3(w, 0.12, 1.22), EDGE)
		for side: int in [-1, 1]:
			_wood(Vector3(side * w * 0.5, 0.68 + lift, z), Vector3(0.15, 0.51, 1.26), BEAM)
			_wood(Vector3(side * w * 0.5, 0.94 + lift, z), Vector3(0.17, 0.07, 1.27), BRONZE)
	var mast := Vector3(0, 6.67, 0.23)
	_rod(Vector3(0, 0.52, 0.23), mast, 0.164, BEAM)
	_rod(mast, Vector3(0, 0.95, -3.47), 0.04, OAK)
	_rod(mast, Vector3(0, 0.95, 3.47), 0.04, OAK)
	var yard := Vector3(0, 4.4, 0.26)
	_wood(yard, Vector3(3.51, 0.14, 0.15), EDGE)
	for i in 9:
		var x := (i - 4) * 0.362
		_rock(yard + Vector3(x, -0.193 - 0.094 * cos(4 * x), 0.03), Vector3(0.77, 0.53, 0.39), PARCHMENT)
	_pennant(mast, 1.22)
	_crate(Vector3(0.39, 0.64, -1.74))
	_barrel(Vector3(-0.44, 0.65, -1.73))
	_barrel(Vector3(0.5, 0.63, 1.52))


func _floodgate(site: Dictionary, field: Field) -> void:
	# Orient the old lock from the bank into the deepest part of the lake.
	var score := -INF
	var best := Basis.IDENTITY
	for i in 24:
		var turn := Basis(Vector3.UP, i * TAU / 24.0)
		var dir := Vector2(turn.z.x, turn.z.z)
		var bank := field.height(site.at - dir * 5.0)
		var deep := field.height(site.at + dir * 3.3)
		var fall := minf(0.4, bank - field.water_level) - deep
		if fall > score:
			best = turn
			score = fall
	var y: float = field.water_level - site.origin.y
	var base := Transform3D(best, Vector3.UP * y)
	work_frame = base.translated_local(Vector3(3.49, 0.455, -1.88))
	frame = base
	# A roofed submerged lane between two parallel retaining walls. Open at
	# both ends and below the waterline, with a dry ledge on the eastern side.
	for side: int in [-1, 1]:
		_box(Vector3(side * 1.65, -2.08, 3.9), Vector3(0.62, 4.72, 3.93), COOL)
		for j in 4:
			_box(Vector3(side * 1.65, 0.33, 2.44 + j * 0.971), Vector3(0.75, 0.17, 0.948), _tone(ASH))
	for i in 5:
		_box(Vector3(0, -0.11, 2.52 + i * 0.613), Vector3(2.73, 0.29, 0.624), _tone(STONE))
	passage = frame * PackedVector3Array([Vector3(0, -0.8, 1.58), Vector3(0, -1.04, 6.34)])
	for i in 3:
		frame = base.translated_local(Vector3(0, 0, -3.04 + i * 2.67))
		for side: int in [-1, 1]:
			var x := side * 2.46
			var height := 3.22 if i == 0 or (i == 1 and side == 1) else _random.randf_range(0.56, 2.68)
			_round(Vector3(x, height / 2.0 - 2.2, 0), 0.92, height + 4.4, _tone(STONE))
			for level in [height, 0.32]:
				_box(Vector3(x, level, 0), Vector3(1.24, 0.34, 1.32), ASH)
			_round(Vector3(x, 0.08, 0), 1.12, 0.26, MOSS)
			for k in floori((height - 0.37) / 0.68):
				_round(Vector3(x, 0.76 + k * 0.68, 0), 0.953, 0.064, _tone(COOL))
			if height < 3:
				_rock(Vector3(x, height + 0.22, 0), Vector3(1.12, 0.62, 0.94), MOSS)
		if i == 0:
			_sluice()
		for j in 13:
			if i == 2 or (i == 1 and j >= 4):
				break
			var arch := Basis(Vector3.BACK, (j + 0.5) * PI / 13.0)
			var p := Vector3.UP * 3.34 + arch.x * 2.48
			_box(p, Vector3(0.79, 0.605, 0.97), _tone(ASH if j % 3 else STONE), arch)
			if j == 6:
				for side: int in [-1, 1]:
					var crest := p + Vector3.BACK * side * 0.45
					_box(crest, Vector3(0.86, 0.89, 0.31), BRONZE, arch)
					_box(crest + Vector3.BACK * side * 0.17, Vector3(0.43, 0.43, 0.08),
							GOLD, Basis(Vector3.BACK, PI / 4))
	frame = base
	for i in 6:
		var z := -3.57 + i * 1.27
		_box(Vector3(3.54, -2.02, z), Vector3(1.81, 4.77, 1.27), _tone(STONE))
		_box(Vector3(3.54, 0.37, z), Vector3(1.85, 0.17, 1.24), _tone(ASH))
		if i < 3 or i == 5:
			_box(Vector3(4.35, 0.79, z), Vector3(0.32, 0.74, 0.35), STONE)
		if i < 2:
			_box(Vector3(4.35, 1.16, z + 0.635), Vector3(0.28, 0.16, 1.29), ASH)
	for i in 9:
		var p := Vector3(-4.35 + _random.randf_range(-0.65, 0.66), -0.25, -2.4 + i * 0.72)
		_rock(p, Vector3(1.44, 2.18, 1.13), _tone(STONE))
		if i % 2 == 0:
			_rock(p + Vector3.UP * 0.84, Vector3(1.16, 0.47, 0.95), MOSS)
			_tuft(p + Vector3.UP * 1.02)
	_wood(Vector3(-3.42, 0.53, 1.58), Vector3(0.28, 0.28, 4.55), BEAM, Basis(Vector3.RIGHT, 0.25))
	_aqueduct()
	_store("fired_shell", Vector3(3.41, 0.63, 1.38))
	_store("stone", Vector3(0, -0.9, 4.76))


## A broken watercourse runs at right angles to the surviving lock.
## The lost end exposes the masonry channel and its mineral tide marks.
func _aqueduct() -> void:
	var base := frame
	frame = base * Transform3D(Basis(Vector3.UP, PI / 2), Vector3(-2.46, 0, -0.37))
	for i in 3:
		var x := (i - 1) * 2.67
		var h := 5.58 if i != 0 else 2.09
		_box(Vector3(x, -2.09, 0), Vector3(1.28, 4.24, 1.53), COOL)
		for j in ceili(h / 0.71):
			var p := Vector3(x, 0.36 + 0.71 * j, 0)
			_put("block", p, Vector3(1.22 if j % 3 == 0 else 1.05, 0.72, 1.48), _tone(COBBLE))
		if i == 0:
			_rock(Vector3(x, h + 0.12, 0), Vector3(1.44, 0.57, 1.41), MOSS)
			continue
		_box(Vector3(x, 5.64, 0), Vector3(1.42, 0.29, 1.82), ASH)
		for side: int in [-1, 1]:
			_rod(Vector3(x, 1.3, side * 0.57), Vector3(x, 0.3, side * 1.17), 0.36, STONE)
	for bay in 2:
		for j in range(4 if bay == 0 else 11):
			var turn := Basis(Vector3.BACK, (j + 0.5) * PI / 11)
			var p := Vector3((bay - 0.5) * 2.67, 5.78, 0) + turn.x * 1.33
			_box(p, Vector3(0.71, 0.49, 1.39), _tone(ASH), turn)
	for x in [0.0, 2.67]:
		_box(Vector3(x, 6.57, 0), Vector3(0.89, 1.62, 1.42), COBBLE)
		_box(Vector3(x, 7.17, 0), Vector3(1.58, 0.47, 1.41), STONE)
	for i in 7:
		var p := Vector3(-0.56 + i * 0.64, 7.53, 0)
		_put("block", p, Vector3(0.66, 0.38, 1.91), _tone(STONE))
		for side: int in [-1, 1]:
			if i == 0 or (side == 1 and i < 3):
				continue
			var lip := p + Vector3(0, 0.43, side * 0.7)
			_box(lip, Vector3(0.64, 0.49, 0.36), _tone(ASH))
			if (i + side) % 3 == 0:
				_rock(lip + Vector3.UP * 0.27, Vector3(0.86, 0.29, 0.65), MOSS)
				_tuft(lip + Vector3.UP * 0.32)
	frame = base


func _sluice() -> void:
	# Surviving lift machinery on the bankward arch, with one broken leaf.
	var axle := Basis(Vector3.BACK, PI * 0.5)
	var center := Vector3(0, 3.47, 0.68)
	_put("shaft", center, Vector3(0.32, 5.72, 0.32), OAK, TIMBER, axle)
	_wheel(center + Vector3.LEFT * 2.89, 0.67)
	for side: int in [-1, 1]:
		var socket := center + Vector3.RIGHT * side * 2.46
		_box(socket, Vector3(0.37, 0.56, 0.59), BRONZE)
		_wood(Vector3(side * 1.92, 1.69, 0.64), Vector3(0.17, 3.61, 0.18), BEAM)
		var spool := center + Vector3.RIGHT * side * 1.42
		_put("shaft", spool, Vector3(0.49, 0.51, 0.49), IRON, TIMBER, axle)
		var drop := 1.11 if side < 0 else 0.54
		_rod(spool, spool + Vector3.DOWN * drop, 0.059, BRONZE)
		for i in 4 if side < 0 else 2:
			var width := _random.randf_range(0.59, 1.23)
			var p := Vector3(side * (1.91 - width * 0.5), 3.06 - i * 0.3, 0.64)
			_wood(p, Vector3(width, 0.28, 0.125), _tone(OAK))
		_wood(Vector3(side * 1.62, 2.75, 0.72), Vector3(0.16, 1.24, 0.13), BEAM)
