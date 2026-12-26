extends "res://scripts/environment/canopy_tiers.gd"

## Reconstruct supports from connected wood outside the trunk cylinder.
## The raised MTree export has triangle connectivity but no branch IDs.
static func supports(points: PackedVector3Array, faces: PackedInt32Array) -> PackedVector3Array:
	var links := {}
	for i in range(0, faces.size(), 3):
		for k in 3:
			var a := faces[i + k]
			var b := faces[i + (k + 1) % 3]
			if not _outside(points[a]) or not _outside(points[b]):
				continue
			links.get_or_add(a, []).append(b)
			links.get_or_add(b, []).append(a)
	var result := PackedVector3Array()
	for start in links.keys():
		if not links.has(start):
			continue
		var queue := [start]
		var center := Vector3.ZERO
		var count := 0
		while not queue.is_empty():
			var index: int = queue.pop_back()
			if links.has(index):
				queue.append_array(links[index])
				links.erase(index)
				center += points[index]
				count += 1
		if count >= 300:
			result.append(center / count)
	return result


static func _outside(p: Vector3) -> bool:
	return p.y > 2.0 and Vector2(p.x, p.z).length_squared() > 0.95 * 0.95


func plan(arms: PackedVector3Array, tips: PackedVector3Array, rng: RandomNumberGenerator) -> void:
	var groups: Array[PackedVector3Array] = []
	for arm in arms:
		groups.append(PackedVector3Array())
	for p in tips:
		var closest := 0
		var best := INF
		for i in arms.size():
			var target := arms[i] * Vector3(1.21, 1.0, 1.21) + Vector3.UP * 0.94
			var distance := p.distance_squared_to(target)
			if distance < best:
				best = distance
				closest = i
		groups[closest].append(p)
	for group in groups:
		if group.is_empty():
			continue
		var center := Vector3.ZERO
		for p in group:
			center += p
		center /= group.size()
		stack(center, clampf(0.78 + group.size() * 0.03, 0.9, 1.32), rng)
	stack(tips[0] - Vector3.UP * 0.20, 0.96, rng)
	for p in tips:
		if not _covered(p, 1.32):
			stack(p, 0.54, rng)
