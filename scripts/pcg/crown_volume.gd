extends RefCounted

## Cluster the source foliage once per recipe. Both levels use the original
## coordinate frame so the trunk, shadows and shore mirror stay registered.
static func build(source: ArrayMesh, pine: bool, small: bool) -> ArrayMesh:
	var key := &"crown_small" if small else &"crown_medium"
	if source.has_meta(key):
		return source.get_meta(key)
	var arrays := source.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var bounds := source.get_aabb()
	var size := bounds.size
	var count := (4 if small else 8) if pine else (5 if small else 10)
	var centers := PackedVector3Array()
	var groups: Array[PackedInt32Array] = []
	for i in count:
		var t := (i + 0.5) / count
		var axis := Vector3(cos(i * 2.4), 0, sin(i * 2.4))
		var offset := Vector3.UP * (t - 0.5)
		if not pine:
			offset += axis * sqrt(t * (1.0 - t)) * 0.72
		centers.append(bounds.get_center() + offset * size)
		groups.append(PackedInt32Array())
	# Horizontal bands retain the whorls of a conifer. For oaks refine the
	# spatial partitions using leaf positions instead of an idealized sphere.
	for iteration in (1 if pine else 3):
		var sums := PackedVector3Array()
		sums.resize(count)
		for group in groups:
			group.clear()
		for j in range(0, points.size(), 3):
			var point := points[j]
			var nearest := 0
			var best := INF
			for i in count:
				var d := point.distance_squared_to(centers[i])
				if d < best:
					best = d
					nearest = i
			sums[nearest] += point
			groups[nearest].append(j)
		for i in count:
			if not groups[i].is_empty():
				centers[i] = sums[i] / groups[i].size()
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	if not small:
		surface.set_uv2(Vector2.ZERO)
	var cluster := 0
	for group in groups:
		if group.is_empty():
			continue
		var box := AABB(points[group[0]], Vector3.ZERO)
		var pigment := Color(0, 0, 0, 0)
		for j in group:
			box = box.expand(points[j])
			pigment += colors[j]
		pigment /= group.size()
		# Oak uses white modulation over the leaf atlas.
		if not pine and arrays[Mesh.ARRAY_TEX_UV2] != null:
			pigment *= Color("637747").srgb_to_linear()
		pigment.a = 1.0
		var height := (box.get_center().y - bounds.position.y) / size.y
		var radius := box.size * Vector3(0.49, 0.76 if pine else 0.51, 0.49)
		# Keep the smallest level opaque. At medium size reserve part of the
		# same triangle budget for sparse sprays anchored inside the core.
		surface.set_uv(Vector2(-1, 0))
		if not small:
			surface.set_uv2(Vector2.ZERO)
			radius *= Vector3(0.90, 0.94, 0.90)
		var tint := pigment * lerpf(0.53, 0.87, height)
		_lobe(surface, box.get_center(), radius.max(Vector3.ONE * 0.01), tint, pine, small)
		if not small:
			_sprays(surface, box, bounds.get_center(), group, points, tint, pine, cluster)
		cluster += 1
	surface.index()
	var mesh := surface.commit()
	source.set_meta(key, mesh)
	return mesh


# The main oak spray atlas runs from twig (U=0) to tip (U=1). Pick
# exposed endpoints from the original branch cloud. Roll each card about
# its branch so neighbours do not vanish together when viewed edge-on.
static func _sprays(surface: SurfaceTool, box: AABB, origin: Vector3,
		group: PackedInt32Array, points: PackedVector3Array, tint: Color,
		pine: bool, cluster: int) -> void:
	var center := box.get_center()
	var radial := center - origin
	var phase := 2.4 * cluster if pine else atan2(-radial.z, radial.x)
	var count := 5 if pine else 2
	for i in count:
		var angle := phase + (TAU * i / count if pine else (i - 0.5) * 1.78)
		var axis := Vector3.RIGHT.rotated(Vector3.UP, angle)
		axis.y = -0.18 if pine else (0.48 if (cluster + i) % 2 else -0.21)
		var tip := center
		var best := 0.0
		for index in group:
			var score := (points[index] - center).dot(axis)
			if score > best:
				best = score
				tip = points[index]
		if best < 0.001:
			continue
		var reach := tip - center
		var direction := reach.normalized()
		var across := direction.cross(Vector3.UP)
		if across.length_squared() < 0.001:
			across = Vector3.RIGHT.cross(direction)
		var roll := 0.51 if (cluster + i) % 2 else -0.72
		across = across.normalized().rotated(direction, roll)
		var width := across * reach.length() * (0.21 if pine else 0.46)
		var start := center + reach * 0.32
		var end := center + reach * 1.13
		var taper := 0.18 if pine else 0.91
		var normal := (direction + Vector3.UP * 0.58).normalized()
		surface.set_normal(normal)
		if pine:
			# Needle fans taper to a point and do not use the oak cutout.
			surface.set_color(tint * 1.18)
		else:
			surface.set_color(Color.WHITE * (0.74 + 0.09 * (cluster % 3)))
			surface.set_uv2(Vector2(2.68, (cluster + i) % 2))
		for uv: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE,
				Vector2.ZERO, Vector2.ONE, Vector2.DOWN]:
			surface.set_uv(Vector2(-1, 0) if pine else uv)
			var half_width := width * lerpf(1.0, taper, uv.x)
			surface.add_vertex(start.lerp(end, uv.x) + half_width * (2.0 * uv.y - 1.0))


static func _lobe(surface: SurfaceTool, center: Vector3, radius: Vector3, color: Color,
		pine: bool, small: bool) -> void:
	var upper := PackedVector3Array()
	var lower := PackedVector3Array()
	var sides := 5 if small else (7 if pine else 4)
	for i in sides:
		var angle := TAU * i / sides + center.y
		var ripple := sin(3.0 * angle + center.x)
		var radial := Vector3(cos(angle), 0, sin(angle)) * (1.0 + ripple * 0.13)
		var edge := radial + Vector3.UP * (0.23 * ripple - (0.35 if pine else 0.0))
		lower.append(edge)
		if not small and not pine:
			lower[i].y -= 0.32
			upper.append(radial.rotated(Vector3.UP, -PI / sides) * 0.87
					+ Vector3.UP * (0.44 - 0.18 * ripple))
		else:
			upper.append(edge)
	for i in sides:
		var j := (i + 1) % sides
		var vertices := PackedVector3Array([Vector3.UP, upper[i], upper[j], Vector3.DOWN, lower[j], lower[i]])
		if not small and not pine:
			vertices.append_array(PackedVector3Array([upper[i], lower[i], upper[j], upper[j], lower[i], lower[j]]))
		for p in vertices:
			surface.set_color(color * (0.88 + 0.12 * p.y))
			surface.set_normal((p / radius + Vector3.UP * 0.12).normalized())
			surface.add_vertex(center + p * radius)
