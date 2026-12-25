extends "res://scripts/pcg/valley_kit.gd"

## Follow the surveyed endpoints, with a clear water passage under the span.
## Larger sea crossings use paired masonry piers and roofed guard stations.
func span(link: Dictionary, height: Callable, seed_value: int, physics: bool) -> void:
	playable = physics
	_random.seed = seed_value
	var delta: Vector3 = link.end - link.start
	var length := delta.length()
	var count := maxi(2, ceili(length / 3.0))
	var width := 3.72 if link.causeway else 3.14
	var rail_layer := PhysicsLayers.WORLD if link.causeway else PhysicsLayers.SOLID_WORLD
	var crest := minf(2.1 if link.causeway else 0.94, length * 0.063)
	var bearing := Basis.looking_at(Vector3(delta.x, 0, delta.z).normalized(), Vector3.UP, true)
	var prev := Vector3.ZERO
	for i in count + 1:
		var t := float(i) / count
		var p := delta * t + Vector3.UP * (crest * sin(PI * t) - 0.028)
		frame = Transform3D.IDENTITY
		if i > 0:
			_deck(prev, p, width, true, rail_layer)
		prev = p
		frame = Transform3D(bearing, p)
		if i > 0 and i < count and i % 2 == 1 and (count > 10 or absf(t - 0.5) > 0.16):
			_pier_link(link.start, width, height, link.causeway)
		for sign_x in [-1, 1]:
			var base := Vector3(sign_x * (width / 2 - 0.12), 0, 0)
			_bridge_beam(base + Vector3.UP * 0.31, Vector3(0.19, 1.49, 0.19), BEAM, rail_layer)
			_box(base + Vector3.UP * 1.04, Vector3(0.23, 0.096, 0.23), BRONZE)
		if i == 1 or i == count - 1:
			_signal(Vector3(-width / 2 + 0.13, 0, 0), WINE if link.causeway else COOL, rail_layer)
		elif link.causeway and i in [roundi(count / 3.0), roundi(2.0 * count / 3.0)]:
			_shed(width - 0.01, 2.22, 3.2, SLATE)
			_pennant(Vector3(0, 4.59, 0), 1.16)
		elif link.causeway and i % 4 == 0:
			_signal(Vector3(width / 2 - 0.13, 0, 0), WINE, rail_layer)


func _pier_link(origin: Vector3, width: float, height: Callable, stone: bool) -> void:
	var center := frame.origin + origin
	for sign_x in [-1, 1]:
		var x: float = sign_x * (width * 0.5 - 0.32)
		var pos := center + frame.basis.x * x
		water_piles.append(Vector2(pos.x, pos.z))
		var depth := maxf(0.67, pos.y - height.call(pos.x, pos.z) + 0.3)
		var count := ceili(depth / 3.0)
		for i in count:
			var foot := Vector3(x, -(i + 0.5) * depth / count - 0.2, 0)
			if stone:
				_box(foot, Vector3(0.59, depth / count, 0.82), _tone(STONE))
			else:
				_wood(foot, Vector3(0.28, depth / count, 0.32))
		_rod(Vector3(x, -1.45, 0), Vector3(x, -0.39, 1.19), 0.16)
		_rod(Vector3(x, -1.45, 0), Vector3(x, -0.39, -1.19), 0.16)
	_box(Vector3(0, -0.44, 0), Vector3(width, 0.29, 0.48), ASH if stone else OAK)
