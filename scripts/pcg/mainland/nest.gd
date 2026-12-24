extends "res://scripts/pcg/valley_kit.gd"

## Local north is the exit. The low ridge over the floor is a separate
## closed shell, with the same rock faces used for rendering and collision.
func carve(site: Dictionary, field: Field, physics: bool) -> void:
	playable = physics
	_random.seed = site.seed
	var base := field.water_level + 0.26
	var center: Vector3 = site.frame.origin
	frame = Transform3D(site.frame.basis, Vector3.UP * (base - center.y))
	weather_cover.append(frame * AABB(Vector3(-11, -1, -13), Vector3(22, 6, 27)))
	_box(Vector3(0, 5.6, 0), Vector3(22, 1.6, 28), STONE)
	_box(Vector3(0, 2, 13), Vector3(22, 6, 2), COOL)
	for side: int in [-1, 1]:
		_box(Vector3(side * 10.6, 2, 0), Vector3(2, 6, 28), COOL)
		_box(Vector3(side * 6.6, 2, -11), Vector3(8.6, 6, 6), STONE)
		for i in 12:
			var z := i * 2.2 - 12.0
			_rock(Vector3(side * 10.4, 2.2, z), Vector3(3.1, 6.4, 3.2), COOL)
			_rock(Vector3(side * 7.0, 5.9, z), Vector3(7, 3.3, 5), MOSS)
			if z < -8:
				_rock(Vector3(side * 4.9, 2.2, z), Vector3(4.3, 6.0, 4.1), STONE)
	for i in 8:
		_rock(Vector3(0, 6.8, i * 3.1 - 11), Vector3(12, 4, 6), MOSS)
	# Keep a direct line through the hall and a second passage around the column.
	_round(Vector3(2.5, 2.4, 0), 2.1, 5.4, STONE)
	for i in 6:
		_rock(Vector3(2.5, 0.4 + i * 0.86, 0), Vector3(2.7, 2.1, 2.3), COOL)
	# A side room behind a 40 cm full-height fissure, matching the island slot.
	for side: int in [-1, 1]:
		_box(Vector3(6.3, 2.1, 5 + side * 2.1), Vector3(1.4, 6, 3.8), COOL)
		_box(Vector3(8.3, 2.1, 5 + side * 3.8), Vector3(4, 6, 1), STONE)
	_store("berry", Vector3(8.3, 0.35, 5))
	_lantern(Vector3(9, 1.1, 5))
	for z in [2, 5]:
		_store("berry", Vector3(-1.1, 0.35, z))
		_store("gel", Vector3(-1.7, 0.32, z))
	for i in 28:
		var angle := TAU * i / 28
		var at := Vector3(cos(angle) * 2.2, 0, 7 + sin(angle) * 1.6)
		if absf(at.x) > 1.1:
			_rock(at, Vector3(0.54, 0.19, 0.47), MOSS)
	_lantern(Vector3(-5.6, 1.7, 4))
	_lantern(Vector3(3, 2.8, -7))
	_strata()


func _strata() -> void:
	# Overlapping stone courses break up the inner shell. Keep the lowest
	# overhang clear of the orbit on both sides of the rising floor.
	for i in 13:
		var z := 11.5 - i * 1.95
		var neck := smoothstep(4, 9, -z)
		var height := 4.85 - 0.65 * neck
		_put("rock", Vector3(0, height, z), Vector3(8, 2.1, 4.6), _tone(COOL),
				MASONRY, Basis(Vector3.BACK, _random.randf_range(-0.08, 0.08)))
		for side: int in [-1, 1]:
			var edge := 8.9 if z > -7 else 3.5
			# Leave the whole discovery chamber clear, including the exit
			# sweep of a body expanding again after the narrow slot.
			if side > 0 and absf(z - 5.0) < 6.0:
				edge = 10.95
			var size := _random.randf_range(2.4, 3.6)
			_rock(Vector3(side * edge, 2.1, z), Vector3(size, 5.8, 3.6), STONE)
			_rock(Vector3(side * edge, 0.35, z), Vector3(3.6, 1.7, 3.2), MOSS)
			_rock(Vector3(side * 5, 4.8, z), Vector3(6.4, 3.6, 5), COOL)
	for i in 20:
		var z := _random.randf_range(-4, 6)
		var x := -5.5 + _random.randf_range(-0.4, 0.4)
		_rock(Vector3(x, 0, z), Vector3(0.8, 0.56, 0.9), MOSS if i % 3 else STONE)
