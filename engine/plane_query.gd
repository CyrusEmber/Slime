extends "tet_probe.gd"

# Both dense grids end in a partial batch. A shallow, asymmetric ridge
# exercises triangle, edge and vertex contacts across the entire boundary.
func _shore() -> void:
	var faces := PackedVector3Array()
	for x in range(-40, 40):
		for z in range(-12, 12):
			var a := _point(x, z)
			var b := _point(x + 1, z)
			var c := _point(x + 1, z + 1)
			var d := _point(x, z + 1)
			faces.append_array(PackedVector3Array([a, b, c, a, c, d]))
	var floor_body := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	collision.shape = shape
	floor_body.add_child(collision)
	root.add_child(floor_body)


func _point(x: int, z: int) -> Vector3:
	return Vector3(x * 0.125, -0.92 + 0.015 * sin(x * 0.5) + 0.009 * cos(z), z * 0.125)


func run() -> void:
	_shore()
	var left := make(grid(Vector3i(4, 4, 4), false), -0.87)
	var right := make(grid(Vector3i(5, 4, 4), false), 0.87)
	var dense := make(grid(Vector3i(4, 4, 4), false), 3.1)
	var small := make(grid(Vector3i(3, 3, 3), false), 4.35)
	var group := [left, right, dense, small]
	var landed := [false, false, false, false]
	var coupled := false
	var mixed := false
	var trace := PackedByteArray()
	for tick in 120:
		await physics_frame
		if tick == 3:
			left.apply_central_impulse(Vector3.RIGHT * 1.4)
			right.apply_central_impulse(Vector3.LEFT * 1.4)
			# Exactly one native batch. This member stays with its group owner.
			small.apply_central_impulse(Vector3.LEFT * 1.5)
		if tick < 3:
			continue
		for i in group.size():
			var body: SoftBody3D = group[i]
			var m: Dictionary = body.call("get_metrics")
			check(m.particles == [125, 150, 125, 64][i], "unexpected cage size")
			check(m.min_volume > 0 and m.min_total_volume > 0, "inverted cell")
			landed[i] = landed[i] or m.supported
			coupled = coupled or (i < 2 and m.contacts > 0)
			mixed = mixed or (i == 3 and m.contacts > 0)
			var points := PackedVector3Array()
			for j in m.surface.size():
				var p := body.get_point_transform(j)
				check(p.is_finite() and p.y > -1.0, "missed shore")
				points.append(p)
			trace.append_array(points.to_byte_array())
			trace.append_array(PackedInt64Array([m.steps, m.contacts, int(m.supported)]).to_byte_array())
	check(coupled and mixed and not landed.has(false), "missing pair or triangle contacts")
	print("PLANE_QUERY valid ", valid, " workers ", left.call("get_metrics").workers,
			" support ", landed, " pair ", coupled, " mixed ", mixed)
	print("PLANE_TRACE ", Marshalls.raw_to_base64(trace))
	quit(0 if valid else 1)
