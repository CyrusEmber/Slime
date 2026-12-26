extends RefCounted

## Five overlapping layers per branch group, after riverfjs/stylized-tree.
var centers := PackedVector3Array()
var radii := PackedVector3Array()
var turns: Array[Basis] = []
var hidden := 0


func stack(mid: Vector3, radius: float, rng: RandomNumberGenerator) -> void:
	var center := mid - Vector3.UP * 0.36 * radius
	var angle := rng.randf_range(0, TAU)
	var stretch := rng.randf_range(1.0, 1.25)
	for i in 5:
		centers.append(center)
		radii.append(Vector3(stretch, 0.20, 1.0) * radius)
		turns.append(Basis(Vector3.UP, angle + deg_to_rad(17.0 * i)))
		center.y += 0.28 * radius
		radius *= 0.82


func _covered(p: Vector3, margin: float) -> bool:
	for i in centers.size():
		var delta := p - centers[i]
		if absf(delta.y) > radii[i].y * margin or (i % 5 != 0 and delta.y < 0.0):
			continue
		var local := (delta * turns[i]) / radii[i]
		if local.length_squared() < margin * margin:
			return true
	return false


# Sample an ellipsoid with the surface area Jacobian, rejecting buried
# samples before emitting any cards.
func scatter(rng: RandomNumberGenerator, emit: Callable, budget: int) -> int:
	var cumulative := PackedFloat64Array()
	var total := 0.0
	for i in centers.size():
		total += radii[i].x * radii[i].z * (2.0 if i % 5 == 0 else 1.0)
		cumulative.append(total)
	var count := 0
	for attempt in budget * 40:
		var i := mini(cumulative.bsearch(rng.randf() * total), centers.size() - 1)
		var h := rng.randf_range(-1.0 if i % 5 == 0 else 0.0, 1.0)
		var side := Vector3.RIGHT.rotated(Vector3.UP, rng.randf_range(0, TAU))
		var unit := Vector3.UP * h + side * sqrt(1.0 - h * h)
		var grad := unit / radii[i]
		if rng.randf() > grad.length() * radii[i].y:
			continue
		var p := centers[i] + turns[i] * (unit * radii[i])
		if _covered(p, 0.97):
			hidden += 1
			continue
		var base := i - i % 5
		var size := radii[base] * Vector3(1, 3, 1)
		emit.call(p, centers[base] + Vector3.UP * size.y * 0.6, size, turns[i] * grad.normalized())
		count += 1
		if count == budget:
			break
	return count
