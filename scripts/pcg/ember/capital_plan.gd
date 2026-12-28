extends RefCounted

## Local survey only. Each sector starts on an avenue. Lot +Z points out of town.
const DISTRICTS := ["clergy", "crown", "commerce", "commoners", "industry"]
const WIDTHS := [72.0, 88.0, 80.0, 92.0, 84.0]
const FRONTAGES := [44.0, 48.0, 32.0, 38.0, 42.0]
const PLAZA := 164.0
const HALF_AVENUE := 20.0
const STREET := 14.0
const STEP := 20.0
const RUN := 46.0

var rings: Array[Dictionary] = []
var avenues := 0
var rise := 0.0
var grade := 0.0
var radius := 0.0


func layout(detail: int, gates := 8, widths := WIDTHS, step := STEP) -> bool:
	rings.clear()
	if gates not in [4, 8] or widths.size() != DISTRICTS.size() or not is_finite(step) or step <= 0.65:
		return false
	for width: float in widths:
		if not is_finite(width) or width < RUN + STREET + 6:
			return false
	avenues = gates
	rise = step
	grade = rise * widths.size()
	radius = PLAZA
	for i in widths.size():
		var inner := radius
		radius += widths[i]
		var ring := {"district": DISTRICTS[i], "inner": inner, "outer": radius,
				"y": grade - (i + 1) * rise, "lots": [], "stairs": []}
		for sector in avenues:
			var turn := Basis(Vector3.UP, TAU * sector / avenues)
			var crest: Vector3 = turn.z * inner + Vector3.UP * ring.y
			ring.stairs.append(Transform3D(turn, crest))
			_subdivide(ring, i, sector, detail)
		rings.append(ring)
	return true


func _subdivide(ring: Dictionary, i: int, sector: int, detail: int) -> void:
	var start: float = ring.inner + 6.0
	var stop: float = ring.outer - STREET
	var span := TAU / avenues
	var margin := asin(HALF_AVENUE / start)
	var arc := span - 2.0 * margin
	var count := maxi(1, floori(start * arc / FRONTAGES[i]))
	var palace := i == 1 and sector == avenues / 2
	var rows := 2 if i >= 2 and stop - start >= 56 else 1
	# An imperial court occupies the middle of a sector, never the avenue itself.
	if palace and count % 2 == 0:
		count -= 1
	var angle := arc / count
	var half := minf(start * tan(angle / 2.0) - 1.5, FRONTAGES[i] * 0.67)
	var end := sqrt(stop * stop - half * half)
	var pitch := (end - start) / rows
	for col in count:
		var turn := Basis(Vector3.UP, span * sector + margin + (col + 0.5) * angle)
		for row in rows:
			var rng := RandomNumberGenerator.new()
			var key := hash([detail, i, sector, col, row])
			rng.seed = key
			var r := start + pitch * (row + 0.5) + rng.randf_range(-0.9, 0.9)
			var size := Vector2(2 * half, pitch - 3.0)
			if i == 3:
				size = size.min(Vector2(36, 30))
			var royal := palace and col == count / 2
			ring.lots.append({"kind": "palace" if royal else ring.district,
					"frame": Transform3D(turn, turn.z * r + Vector3.UP * ring.y),
					"size": size, "seed": key, "sector": sector})
