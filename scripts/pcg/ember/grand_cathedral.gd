extends "res://scripts/pcg/ember/church.gd"

## Survey geometry, in metres. The crossing lies on the city axis. +Z is the portal.
const LENGTH := 250.0
const HEIGHT := 250.0
const APSE := 30.0


func cathedral(grade: float) -> void:
	var base := Transform3D(Basis.IDENTITY, Vector3.UP * grade)
	frame = base
	var choir := APSE - LENGTH / 2
	var front := LENGTH / 2 - 5.0
	var nave := front - choir
	_hall(Vector3(0, 0, choir + nave / 2), Vector2(46, nave), 65, 28, LIME, LEAD)
	_round(Vector3(0, 28, choir), APSE * 2, 56, LIME)
	_round(Vector3(0, 55, choir), 60, 3, ASH)
	_round(Vector3(0, 69, choir), 60, 25, LEAD, "spire")
	for side: int in [-1, 1]:
		_hall(Vector3(side * 29, 0, 9), Vector2(19, 196), 32, 13, ASH, COOL)
		for i in 11:
			var z := (i - 5) * 18.0 + 8
			if absf(z) < 26:
				continue
			frame = base.translated_local(Vector3(0, 0, z))
			_box(Vector3(side * 42, 21, 0), Vector3(6, 42, 5), LIME)
			_beam(Vector3(side * 42, 37, 0), Vector3(side * 22, 58, 0), 4, 4, ASH, MASONRY)
			_needle(Vector3(side * 42, 42, 0), 8, 16)
			frame = frame.rotated_local(Vector3.UP, side * PI / 2)
			_lancet(Vector3(0, 52, 23.1), 6, 13, false)
			_lancet(Vector3(7, 17, 38.6), 4, 17, false)
		frame = base.rotated_local(Vector3.UP, side * PI / 2)
		_hall(Vector3(0, 0, 44), Vector2(45, 78), 58, 27, LIME, COOL)
		_rose(Vector3(0, 43, 83.2), 10)
		for j in 5:
			_lancet(Vector3((j - 2) * 6, 15, 83.15), 4, 19, false)
		for edge: int in [-1, 1]:
			_steeple(Vector3(edge * 21, 0, 79), 10, 62, 94)
		frame = base
		_steeple(Vector3(side * 33, 0, front - 15), 30, 92, 163)
		for j in 3:
			_lancet(Vector3(side * 33, 16 + j * 18, front + 0.12), 5, 12, false)
		for edge: int in [-1, 1]:
			_steeple(Vector3(side * 33 + edge * 12, 0, front - 5), 7, 83, 113)
		_steeple(Vector3(side * 21, 0, -78), 17, 75, 126)
		_box(Vector3(side * 17, 33, front + 1), Vector3(4, 66, 6), ASH)
		_needle(Vector3(side * 17, 66, front + 1), 6, 19)
	_rose(Vector3(0, 49, front + 0.3), 11)
	# Receding pointed portal, from the outer moulding to the dark inner reveal.
	for i in 4:
		var w := 28.0 - 3 * i
		var tint: Color = [ASH, STONE, BRONZE, DARK][i]
		var d := 4.04 + i * 0.32
		var z := front + d / 2
		_box(Vector3(0, 10, z), Vector3(w, 20, d), tint)
		_put("gable", Vector3(0, 20 + w * 0.28, z), Vector3(w, w * 0.56, d), tint)
	_crest(Vector3(0, 73, front + 0.3), 12)
	_steeple(Vector3.ZERO, 46, 126, HEIGHT)
	for i in 8:
		var spoke := Basis(Vector3.UP, i * TAU / 8).z
		_steeple(spoke * 24, 10, 115, 164 if i % 2 else 151)


func _hall(foot: Vector3, size: Vector2, height: float, pitch: float, wall: Color, roof: Color) -> void:
	_box(foot + Vector3.UP * height / 2, Vector3(size.x, height, size.y), wall)
	_box(foot + Vector3.UP * (height - 0.6), Vector3(size.x + 0.8, 1.3, size.y), ASH)
	_put("gable", foot + Vector3.UP * (height + pitch / 2), Vector3(size.x + 1, pitch, size.y), roof)


func _needle(foot: Vector3, d: float, h: float) -> void:
	_round(foot + Vector3.UP * h * 0.46, d, h * 0.92, LEAD, "spire")
	_round(foot + Vector3.UP * h * 0.96, d * 0.108, h * 0.08, GOLD, "spire")


func _steeple(foot: Vector3, d: float, h: float, tip: float) -> void:
	_round(foot + Vector3.UP * h / 2, d, h, LIME)
	for band in [0.62, 0.78, 0.98]:
		_round(foot + Vector3.UP * h * band, d * 1.09, d * 0.09, ASH)
	_needle(foot + Vector3.UP * h, d * 1.06, tip - h)
	if d < 14:
		return
	var base := frame
	for i in 8:
		var turn := Basis(Vector3.UP, TAU * i / 8.0)
		frame = base * Transform3D(turn, foot)
		_lancet(Vector3(0, h * 0.86, d * 0.49), d * 0.14, h * 0.115, false)
		_box(Vector3(d * 0.172, h * 0.5, d * 0.45), Vector3(d * 0.07, h, d * 0.09), ASH)
		_rod(Vector3(0, h, d * 0.536), Vector3(0, h + (tip - h) * 0.92, d * 0.013), d * 0.023, GOLD)
	frame = base
