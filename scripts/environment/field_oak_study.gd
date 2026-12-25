extends "res://scripts/environment/oak_parts.gd"

## Single, visual-only LOD0 study. Never substitute this for the collision recipe.
## Each row defines a scaffold in tree space: attachment along the leader,
## azimuth, fraction of crown radius, lift in tree heights, girth and lateral bend.
const SCAFFOLDS := [
	[0.38, 0.18, 0.88, 0.246, 0.65, -0.16],
	[0.42, 2.71, 0.89, 0.219, 0.59, 0.22],
	[0.46, 4.68, 0.76, 0.245, 0.50, -0.18],
	[0.53, 1.42, 0.72, 0.253, 0.49, 0.21],
	[0.61, 3.62, 0.69, 0.186, 0.42, -0.23],
	[0.69, 5.96, 0.55, 0.198, 0.33, 0.15],
	[0.78, 2.42, 0.41, 0.14, 0.25, -0.12],
	[0.90, 4.32, 0.26, 0.10, 0.18, 0.12],
	[0.97, 0.84, 0.18, 0.125, 0.12, -0.06],
]


func specimen(shape: Dictionary, seed_value: int) -> Array[ArrayMesh]:
	_rng.seed = seed_value
	_shoots.clear()
	_height = shape.height
	_radius = shape.radius
	_span = shape.span
	_saturation = shape.get("saturation", 1.0)
	_begin(1)
	var spine := PackedVector3Array([
		Vector3(0, -0.04, 0), Vector3.ZERO, Vector3(-0.028, 0.15, 0.018),
		Vector3(0.05, 0.31, 0.02), Vector3(0.083, 0.43, -0.045),
		Vector3(0.028, 0.56, -0.09), Vector3(-0.066, 0.67, -0.07),
		Vector3(-0.112, 0.78, 0.026), Vector3(-0.065, 0.89, 0.085)])
	for i in spine.size():
		spine[i] *= Vector3(_span, _height, _span)
	_sweep("bark", spine, [1.81, 1.52, 1.12, 1.0, 0.82, 0.66, 0.49, 0.32, 0.052], 0.51)
	_roots(spine)
	for row: Array in SCAFFOLDS:
		_scaffold(_along(spine, row[0]), row[1], row[2], row[3], row[4], row[5])
	var wood := _weather_bark(_commit(true)[0])
	_begin(1)
	var sprays: Array[Spray] = []
	for shoot in _shoots:
		_plan_sprays(shoot, shape.value, sprays, 0.96)
	_leaf_clusters(sprays)
	return [wood, _commit(true)[0]]


## Mottled shade and moss follow the root flare across all UV seams.
func _weather_bark(source: ArrayMesh) -> ArrayMesh:
	var arrays := source.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var moss := SHADE.lerp(MOSS, 0.39).srgb_to_linear()
	var noise := FastNoiseLite.new()
	noise.frequency = 2.8
	for i in vertices.size():
		var p := vertices[i]
		var fleck := noise.get_noise_3dv(p)
		var damp := 1.0 - smoothstep(0.04, 1.32, p.y - 0.47 * fleck)
		var alpha := colors[i].a
		var stain := damp * smoothstep(-0.38, 0.33, fleck + p.z - p.x * 0.36)
		colors[i] = colors[i].lerp(moss, 0.84 * stain) * (0.82 + 0.18 * fleck)
		colors[i].a = alpha
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.set_meta(&"part_ranges", source.get_meta(&"part_ranges"))
	return mesh


func _scaffold(start: Vector3, angle: float, reach: float, lift: float, girth: float, bend: float) -> void:
	var frame := Basis(Vector3.UP, angle)
	var run := frame.x * reach * _span
	var up := Vector3.UP * lift * _height
	var drift := frame.z * bend * reach * _span
	var path := PackedVector3Array([start, start + run * 0.16 + up * 0.44 + drift * 0.38,
			start + run * 0.38 + up * 0.72 + drift, start + run * 0.64 + up * 0.69 + drift * 0.76,
			start + run * 0.83 + up * 0.91 + drift * 0.16, start + run + up - drift * 0.34])
	_sweep("limb", path, [girth * 1.19, girth, girth * 0.79, girth * 0.54, girth * 0.32, 0.056], 0.47)
	# Leave the crotch open. Put a heavy ascending fork inside the bend
	# and carry shorter, increasingly pendulous branches out to the tip.
	var count := 6 if girth > 0.44 else 5
	for i in count:
		var t := float(i) / (count - 1)
		var origin := _along(path, 0.32 + t * 0.68)
		var side := (1.0 if bend > 0 else -1.0) * (1 if i % 2 else -1)
		var yaw := angle + side * _rng.randf_range(0.76, 1.34) * (1.0 - 0.44 * t)
		var length := _span * _rng.randf_range(0.22, 0.35) * (0.79 + girth * 0.55)
		var extension := Basis(Vector3.UP, yaw).x * length
		var rise := _height * (0.15 - 0.16 * t * reach + _rng.randf_range(-0.052, 0.032))
		var elbow := origin + extension * 0.48 + Vector3.UP * (rise * 0.71 + 0.11) + drift * 0.17
		var tip := origin + extension + Vector3.UP * rise
		_sprig([origin, elbow, tip], yaw, girth * lerpf(0.46, 0.12, t))


func _leaf_clusters(sprays: Array[Spray]) -> void:
	# Integrate neighbouring foliage above each socket. Side neighbours
	# reduce free space at the tip, but do not block the entire sky.
	for spray in sprays:
		var cover := 0.0
		var crowd := 0.0
		for other in sprays:
			if other.anchor == spray.anchor:
				continue
			var delta := other.center - spray.center
			if delta.y > 0.0:
				cover += maxf(0.0, 1.0 - delta.dot(delta * Vector3(1.65, 0.48, 1.65)))
			crowd += maxf(0.0, 1.0 - spray.tip.distance_squared_to(other.center) * 2.1)
		var sky := 1.0 / (1.0 + 0.17 * cover)
		spray.tint *= lerpf(0.84, 1.09, sky)
		if crowd < 0.66:
			_emit_fork(spray, sky, 0.18)
		else:
			_emit_spray(spray, sky, false)
			if crowd < 2.6:
				_emit_oak_leaf(spray, sky)

