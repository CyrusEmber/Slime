extends "res://scripts/gen/kingdom_parts.gd"

## Lifted section beneath the city. A continuous channel divides the prison and
## stores below the merchants from a much older sanctuary below the upper ward.
const BASALT := Color("464558")
const SHALE := Color("666176")
const DARK_WATER := Color("215054")
const JADE := Color("61efcd")
const INLAY := "inlay"
const FLOOR_Y := 0.83
const VAULT_SCALE := 0.56
const DAIS_STEPS := 4
const DAIS_RISE := 0.33
const DAIS_COURSE := 0.38
const DAIS_TOP := 0.18 + (DAIS_STEPS - 1) * DAIS_RISE + DAIS_COURSE / 2
var lamps: Array[Vector3] = []
var pickups: Array[Dictionary] = []
var encounters := {}
var _playable := false


func build(seed_value: int, playable := false) -> void:
	_playable = playable
	_random.seed = seed_value
	_bedrock()
	_drain()
	_cellar()
	_prison()
	_sanctuary()
	if playable:
		# Two aisles, with a clear route from the ramp across the channel.
		_lot(0, 0)
		for side in [-1, 1]:
			_box(Vector3(side * 12.1, 2.91, 15.64), Vector3(15.9, 5.8, 0.42), BASALT)
			_box(Vector3(side * 19.94, 2.91, 11.5), Vector3(0.56, 5.8, 8.4), BASALT)
			_box(Vector3(side * 3.32, FLOOR_Y - 0.06, 15.92), Vector3(1.74, 0.12, 1.65), SHALE)
			for z in [-9, 0, 9]:
				lamps.append(Vector3(side * 3.4, 3.3, z))


func furnish(host: Node3D) -> void:
	attach(host)
	# The cut is indoors. Give stone and water their own tint without the island's
	# snow and wetness, and keep the torch and rune lights under the section node.
	var shade := StandardMaterial3D.new()
	shade.vertex_color_use_as_albedo = true
	shade.albedo_color = Color("b6c3de")
	shade.roughness = 0.91
	var rune := StandardMaterial3D.new()
	rune.albedo_color = JADE
	rune.emission_enabled = true
	rune.emission = JADE
	rune.emission_energy_multiplier = 2.15
	for batch in host.get_children():
		var family: String = batch.get_meta("surface")
		if family == INLAY:
			batch.material_override = rune
			batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif family != LAMP:
			batch.material_override = shade
	for point in lamps:
		_light(host, point, EMBER, 2.1, 4.7 if _playable else 2.2)
	_light(host, Vector3(10.64, 4.45, -2.92), JADE, 3.9, 3.35)
	_light(host, Vector3(0, 2.7, -9.66), Color("78c7cc"), 1.6, 3.15)


func _light(host: Node3D, p: Vector3, tint: Color, energy: float, reach: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = p
	lamp.light_color = tint
	lamp.light_energy = energy
	lamp.omni_range = reach
	host.add_child(lamp)


func _brazier(at: Vector3) -> void:
	_round(at + Vector3.UP * 0.64, 0.62, 1.33, SHALE, "cap")
	_round(at + Vector3.UP * 0.22, 0.89, 0.36, BASALT)
	_fire(at + Vector3.UP * 1.22, 1.04)
	lamps.append(frame * (at + Vector3.UP * 2.21))


func _bedrock() -> void:
	_box(Vector3(0, -1.77, 0), Vector3(43.6, 3.61, 33.41), BASALT)
	for side: int in [-1, 1]:
		_lot(0, 0)
		_box(Vector3(11.56 * side, 0.44, 0), Vector3(19.3, 0.7, 31.3), BASALT)
		_path(Vector3(11.56 * side, FLOOR_Y - 0.02, 0), 19.3, 31.3, 1.53, SHALE)
		for i in range(0 if _playable else 20):
			var x := side * (21.49 + _random.randf_range(-0.47, 0.47))
			var h := 3.6 + i * 0.29 + _random.randf_range(-0.61, 0.64)
			_rock(Vector3(x, h * 0.33 - 1.27, (9.5 - i) * 1.72), Vector3(4.19, h, 3.56), BASALT)
		for i in range(0 if _playable else 23):
			var p := Vector3((i - 11) * 1.92, 0.03, side * 16.79)
			if side == 1 and absf(p.x) < 3.2:
				continue
			var h := 3.48 if side == 1 else 12.1 + 1.9 * sin(i * 0.92)
			_rock(p, Vector3(4.31, h + _random.randf_range(-0.7, 1.76), 4.07), BASALT)
			if side < 0:
				# Stagger the upper seam so the section reads as broken strata.
				var ledge := Vector3(0.41 * cos(i), h * 0.36, 0.45)
				_put("block", p + ledge, Vector3(2.6, 3.21, 3.71), _tone(BASALT),
						MASONRY, Basis(Vector3(0.5, 0.8, 0.3).normalized(), sin(i * 4.2) * 0.27))
		_lot(11.76 * side, -14.38, FLOOR_Y)
		_wall(Vector3(0, 2.34, 0), 17.7, 4.69, 0.96, 6, BASALT)
		_box(Vector3.UP * 4.64, Vector3(17.9, 0.37, 1.25), SHALE)
		_lot(20.08 * side, -3.08, FLOOR_Y, -90.0 * side)
		_wall(Vector3.UP * 1.83, 21.62, 3.7, 0.67, 5, BASALT)
		_box(Vector3.UP * 3.74, Vector3(21.8, 0.37, 1.04), SHALE)
		for j in 7:
			var x := (j - 3) * 3.42
			_box(Vector3(x, 1.91, 0.33), Vector3(0.66, 4.19, 0.79), SHALE)
	_lot(0, 0)


func _grating(h: float, width: float, count: int) -> void:
	for j in count:
		var x := ((j + 0.5) / count - 0.5) * width
		_box(Vector3(x, h * 0.5, 0), Vector3(0.098, h, 0.126), IRON)
	for y in [0.12, 0.65, 0.94]:
		_box(Vector3(0, y * h, 0), Vector3(width, 0.126, 0.157), IRON)


func _drain() -> void:
	if _playable:
		encounters.drain = Vector3(-3.6, FLOOR_Y, 10.4)
	_box(Vector3(0, 0.125, 1.5), Vector3(4.16, 0.14, 33.91), DARK_WATER)
	for i in 122:
		var p := Vector3(_random.randf_range(-1.61, 1.6), 0.199, _random.randf_range(-14.15, 18.12))
		_box(p, Vector3(_random.randf_range(0.14, 0.81), 0.009, 0.084), _tone(WATER, 0.32))
	for side: int in [-1, 1]:
		for j in 22:
			var z := j * 1.52 - 14.35
			_put("block", Vector3(side * 2.1, 0.49, z), Vector3(0.69, 1.12, 1.51), _tone(SHALE))
		# Leave a body-width lane between the bridge rails and the braziers.
		var verge := 4.94 if _playable else 3.68
		_brazier(Vector3(side * verge, FLOOR_Y, 12.86))
		_brazier(Vector3(side * verge, FLOOR_Y, -5.22))
	for z in [-13.2, -8.62, -4.08, 13.6]:
		if _playable and z > 0:
			continue
		_lot(0, z, 0)
		_arch(Vector3.UP * 2.31, 2.48, 0.57, 0.92, SHALE, 10)
		for side: int in [-1, 1]:
			_box(Vector3(side * 2.48, 1.59, 0), Vector3(0.82, 1.71, 1.1), BASALT)
			_box(Vector3(side * 2.48, 2.24, 0), Vector3(1.05, 0.38, 1.23), SHALE)
	_lot(0, -13.53)
	_box(Vector3.UP * 3.04, Vector3(5.88, 6.1, 0.14), Color("121425"))
	frame.origin.z += 0.25
	_grating(5.7, 4.51, 13)
	for z in [-6.4, 4.63]:
		_lot(0, z, FLOOR_Y)
		if _playable:
			pickups.append({"kind": "clay", "at": frame * Vector3(3.6, 0.24, 0)})
		for i in 7:
			_wood(Vector3(0, 0.167, (i - 3) * 0.34), Vector3(6.27, 0.176, 0.321), _tone(EDGE))
		for side: int in [-1, 1]:
			_fence(Vector2(-2.76, 1.12 * side), Vector2(2.76, 1.12 * side))
	_lot(0, 0)


func _cellar() -> void:
	_lot(-11.89, 1.28, FLOOR_Y)
	_wall(Vector3.UP * 1.49, 15.23, 2.97, 0.78, 4, BASALT)
	_box(Vector3.UP * 3.03, Vector3(15.39, 0.26, 0.9), SHALE)
	frame.origin.z += 0.92
	_colonnade(14.43, 5, 1.67, SHALE)
	# Hooped tuns on wooden racks. End grain and taps face the aisle.
	for row in 2:
		_lot(-12.15, 3.3 + 5.32 * row, FLOOR_Y)
		if _playable and row == 1:
			encounters.cellar = frame.origin
		for x in [-5.81, -3.15, 3.15, 5.81]:
			_wood(Vector3(x, 0.8, 0), Vector3(0.21, 1.64, 1.55))
			_wood(Vector3(x, 1.57, 0), Vector3(2.7, 0.16, 1.82), OAK)
		for i in 10:
			if i in [4, 5]:
				continue
			var p := Vector3((i - 4.5) * 1.47, 0.82, 0)
			var turn := Basis(Vector3.RIGHT, PI / 2)
			_put("shaft", p, Vector3(1.38, 1.73, 1.38), _tone(EDGE), TIMBER, turn)
			for z in [-0.76, 0, 0.76]:
				_put("shaft", p + Vector3.BACK * z, Vector3(1.435, 0.11, 1.435), IRON, MASONRY, turn)
			_put("shaft", p + Vector3.BACK * 0.88, Vector3(1.06, 0.04, 1.06), OAK, TIMBER, turn)
			_put("shaft", p + Vector3(0, -0.11, 1.04), Vector3(0.15, 0.39, 0.15), GOLD, MASONRY, turn)
			if i % 3 == 0:
				_barrel(Vector3(p.x, 1.67, 0), 1.1)
	_lot(-11.9, 5.97, FLOOR_Y)
	pickups.append({"kind": "grain", "at": frame * Vector3(1.3, 0.36, 0)})
	_brazier(Vector3(-4.94, 0, 0))
	_brazier(Vector3(4.4, 0, 0))
	_lot(-15.7, 12.23, FLOOR_Y)
	for i in 9:
		_crate(Vector3((i % 3) * 1.16, floorf(i / 6.0) * 1.15, floorf((i % 6) / 3.0) * 1.21), 1.13)
	for i in 5:
		_barrel(Vector3(5.93 + (i % 3) * 1.21, 0, floorf(i / 3.0) * 1.35), 1.09)
	# Bottling table between the two cask aisles.
	_lot(-11.42, 11.73, FLOOR_Y, -16)
	_wood(Vector3.UP * 1.05, Vector3(3.39, 0.27, 1.23), EDGE)
	for x in [-1.33, 1.33]:
		_wood(Vector3(x, 0.52, 0), Vector3(0.26, 1.04, 1.04))
	for i in 7:
		var p := Vector3(0.41 * (i - 3), 1.19, 0.26 * sin(i * 2.31))
		var glass := WINE if i % 2 else MOSS
		_round(p + Vector3.UP * 0.21, 0.32, 0.42, glass)
		_round(p + Vector3.UP * 0.48, 0.32, 0.15, glass, "bell")
		_round(p + Vector3.UP * 0.61, 0.12, 0.21, glass)
		_round(p + Vector3.UP * 0.73, 0.16, 0.08, GOLD)


func _prison() -> void:
	_lot(-11.92, -9.76, FLOOR_Y)
	for j in 4:
		var x := (j - 1.5) * 4.91
		_box(Vector3(x, 1.89, -2.03), Vector3(0.67, 3.82, 4.42), BASALT)
		_box(Vector3(x, 2.04, 0), Vector3(0.85, 4.07, 1.03), SHALE)
		_box(Vector3(x, 4.07, 0), Vector3(1.08, 0.47, 1.28), BASALT)
		if j == 3:
			continue
		var base := frame
		frame = frame.translated_local(Vector3(x + 2.455, 0, 0))
		var breakable := _playable and j == 2
		if breakable:
			encounters.prison = frame.origin
		else:
			_grating(3.73, 4.52, 13)
		_wood(Vector3(0, 0.54, -2.75), Vector3(3.38, 0.252, 1.28))
		_box(Vector3(0, 0.74, -2.75), Vector3(2.71, 0.24, 1.17), EDGE)
		_box(Vector3(0, 3.91, -1.88), Vector3(5.01, 0.42, 5.1), BASALT)
		_box(Vector3(0, 4.21, 0), Vector3(4.68, 0.25, 0.51), SHALE)
		if breakable:
			frame = base
			continue
		for side: int in [-1, 1]:
			_box(Vector3(side * 0.97, 1.46, 0.13), Vector3(0.14, 2.97, 0.18), LEAD)
		_box(Vector3(0, 2.88, 0.13), Vector3(2.08, 0.2, 0.18), LEAD)
		_box(Vector3(0.57, 1.24, 0.19), Vector3(0.52, 0.61, 0.19), BRONZE)
		_box(Vector3(0.57, 1.24, 0.3), Vector3(0.11, 0.27, 0.05), IRON)
		for y in [0.53, 2.33]:
			_box(Vector3(-0.86, y, 0.22), Vector3(0.83, 0.16, 0.12), BRONZE)
		for i in 5:
			_box(Vector3((i - 2) * 0.41, 3.4, 0.13), Vector3(0.23, 0.09, 0.08),
					BRONZE if i <= j else LEAD, Basis(Vector3.BACK, 0.64))
		frame = base
	for side: int in [-1, 1]:
		_brazier(Vector3((3.48 if _playable and side > 0 else 5.12) * side, 0, 2))
		_wood(Vector3(1.59 * side, 1.06, 4.29), Vector3(0.26, 2.36, 0.35), OAK)
	for y in [1.02, 1.76]:
		_wood(Vector3(0, y, 4.29), Vector3(3.77, 0.58, 0.32), EDGE)
	for x in [0, -0.96, 0.96]:
		var d := 0.57 if x == 0 else 0.35
		_put("shaft", Vector3(x, 1.4, 4.29), Vector3(d, 0.35, d), DARK, MASONRY, Basis(Vector3.RIGHT, PI / 2))
	_lot(-11.92, -3.15, FLOOR_Y)
	pickups.append({"kind": "mushroom", "at": frame * Vector3(2, 0.36, 0)})
	for i in 26:
		_rock(Vector3(_random.randf_range(-6.5, 6.5), 0.09, _random.randf_range(0.14, 2.23)),
				Vector3(0.51, 0.31, 0.51), BASALT)


func _sanctuary() -> void:
	_lot(10.64, -2.92, FLOOR_Y)
	pickups.append({"kind": "oil_fruit", "at": frame * Vector3(0, 1.86, 2.4)})
	for i in DAIS_STEPS:
		_round(Vector3.UP * (0.18 + i * DAIS_RISE), 10.1 - i * 1.31, DAIS_COURSE, SHALE if i % 2 else BASALT)
	var base := frame
	for i in 12:
		var turn := Basis(Vector3.UP, (i + 0.5) * TAU / 12)
		frame = base * Transform3D(turn, Vector3.ZERO)
		var p := Vector3.BACK * 6.47
		var h := 5.34 if i in [3, 4, 5, 6, 7, 10] else 1.15 + 0.73 * (i % 3)
		_put("block", p + Vector3.UP * 0.46, Vector3(1.65, 0.92, 1.65), BASALT)
		_round(p + Vector3.UP * ((h + 0.83) * 0.5), 1.054, h - 0.83, SHALE)
		for y in [0.96, h - 0.16]:
			_round(p + Vector3.UP * y, 1.37, 0.25, BASALT)
		if h > 5:
			_box(p + Vector3.UP * h, Vector3(1.65, 0.48, 1.65), SHALE)
			if i < 7:
				var arc := Basis(Vector3.UP, PI / 12)
				_box(arc * Vector3(0, h + 0.59, 6.25), Vector3(3.46, 0.74, 1.15), BASALT, arc)
				_box(arc * Vector3(0, h + 0.99, 6.25), Vector3(3.42, 0.19, 1.31), SHALE, arc)
		_box(Vector3(0, 1.366, 2.56), Vector3(1.31, 0.045, 0.14), BRONZE)
		_put("box", Vector3(0, 1.398, 2.56), Vector3(0.31, 0.065, 0.31), JADE, INLAY, Basis(Vector3.UP, PI / 4))
		_rock(Vector3(0.87, 0.16, 6.46), Vector3(1.12, 0.76, 0.85), MOSS)
	frame = base
	# A fractured ring surrounds the floating lozenge. Its lower edge stands on a plinth.
	if _playable:
		frame = frame.translated_local(Vector3.UP * 0.9)
		frame.basis = frame.basis.scaled_local(Vector3.ONE * 0.61)
	var pivot := Vector3.UP * 4.91
	for i in 32:
		if i in [4, 5, 18]:
			continue
		var turn := Basis(Vector3.BACK, i * TAU / 32)
		_put("block", pivot + turn * Vector3.UP * 3.04, Vector3(0.592, 0.77, 0.78), _tone(SHALE), MASONRY, turn)
		_put("box", pivot + turn * Vector3(0, 3.04, 0.413), Vector3(0.074, 0.41, 0.053), JADE, INLAY, turn)
	for direction: int in [-1, 1]:
		var turn := Basis.IDENTITY if direction > 0 else Basis(Vector3.RIGHT, PI)
		_put("spire", pivot + Vector3.UP * direction * 0.88, Vector3(1.73, 1.78, 1.73), JADE, INLAY, turn)
	_round(pivot, 1.84, 0.17, GOLD)
	frame = base
	_round(Vector3.UP * 1.68, 2.71, 0.69, BASALT)
	for side: int in [-1, 1]:
		_brazier(Vector3(side * 4.01, 0, 5.85))
		_box(Vector3(side * 4.18, 0.63, 10.34), Vector3(1.31, 1.26, 6.21), BASALT)
		for i in 8:
			_rock(Vector3(side * _random.randf_range(3.65, 4.87), 1.29, 7.3 + i * 0.86),
					Vector3(1.19, 0.77, 1.4), PINE)
	# In play the abbey descent replaces the cutaway's blind stair.
	for i in range(0 if _playable else 10):
		var h := (i + 1) * 0.31
		_box(Vector3(0, h * 0.5, 11.67 + i * 0.534), Vector3(6.89, h, 0.55), _tone(SHALE))
	# The cut ends on the stair landing, with a pair of damaged stone rails.
	for side: int in [-1, 1]:
		for i in 10:
			var h := (i + 1) * 0.31
			_put("block", Vector3(side * 3.66, h * 0.5 + 0.15, 11.67 + i * 0.534),
					Vector3(0.61, h + 0.31, 0.56), _tone(BASALT))
		var end := Vector3(side * 3.66, 3.55, 16.39)
		_put("block", end, Vector3(1.02, 0.65, 1.02), SHALE)
		_round(end + Vector3.UP * 0.78, 0.78, 1.18, BASALT, "cap")
		_put("spire", end + Vector3.UP * 1.83, Vector3(0.32, 0.94, 0.32), JADE, INLAY)
	for i in 29:
		var p := Vector3(_random.randf_range(-1.89, 7.88), 0.21, _random.randf_range(-9.86, -7.79))
		_rock(p, Vector3(1.21, 0.85, 0.76), BASALT)
