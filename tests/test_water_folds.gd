extends SceneTree

const Water := preload("res://scripts/slime_forms/water.gd")
const Profiles := preload("res://scripts/slime_forms/profile.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = PhysicsLayers.SOLID_WORLD
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(80, 1, 80)
	collision.shape = shape
	floor_body.position.y = -0.5
	floor_body.add_child(collision)
	root.add_child(floor_body)
	var profile := Profiles.load_form("water")
	var water := Water.new()
	water.setup(profile, Vector3(0, 0.65, 0), Vector3.ZERO, 1.0, {})
	var arrays := water.body_surface_mesh().surface_get_arrays(0)
	var faces: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	root.add_child(water)
	var rest_height := 0.0
	var rise := 0.0
	var start_z := 0.0
	var travel := 0.0
	var passed := _check_response(water._slime, arrays[Mesh.ARRAY_VERTEX])
	for phase in ["settle", "idle", "charge", "landing", "squeeze", "recover"]:
		match phase:
			"charge":
				rest_height = water.body_center().y
				Input.action_press("jump")
			"landing":
				Input.action_release("jump")
			"squeeze":
				start_z = water.body_center().z
				Input.action_press("crawl")
				Input.action_press("move_forward")
			"recover":
				travel = start_z - water.body_center().z
				Input.action_release("crawl")
				Input.action_release("move_forward")
		var peak := 0
		var tail := 0
		var frames := 45 if phase == "charge" else 120
		for tick in frames:
			await physics_frame
			if tick < 2:
				continue
			var center := water.body_center()
			if phase == "landing":
				rise = maxf(rise, center.y - rest_height)
			var folds := _inward_faces(water.body_surface_points(), faces, center)
			peak = maxi(peak, folds)
			if tick >= frames - 30:
				tail = maxi(tail, folds)
		print(phase, " peak=", peak, " last_30=", tail)
		if phase in ["idle", "charge", "landing", "squeeze", "recover"]:
			passed = passed and tail == 0
	print("jump_m=%.3f travel_m=%.3f" % [rise, travel])
	passed = passed and rise > 0.35 and travel > 1.0
	print("PASS_water_folds=", passed)
	quit(0 if passed else 1)


func _check_response(slime: SoftBody3D, vertices: PackedVector3Array) -> bool:
	# Exercise the impulse calculation before the first physics tick.
	var smooth := vertices.duplicate()
	for i in smooth.size():
		smooth[i].y *= 0.65
		smooth[i] += Vector3(1, 2, 3)
	slime._prev_points = vertices
	slime._points = smooth
	slime._compute_bend_impulses(1.0 / 60.0)
	var quiet := true
	for impulse in slime._bend_impulses:
		if impulse != Vector3.ZERO:
			quiet = false
	var index: int = slime._crawl_vertices[0]
	var outward := vertices[index].normalized()
	var dent := smooth.duplicate()
	dent[index] -= outward * 0.05
	slime._prev_points = smooth
	slime._points = dent
	slime._compute_bend_impulses(1.0 / 60.0)
	var total := Vector3.ZERO
	for impulse in slime._bend_impulses:
		total += impulse
	var restored: bool = slime._bend_impulses[index].dot(outward) > 0.0
	var one_sided := _check_hinge(slime)
	slime._points = PackedVector3Array()
	slime._prev_points = PackedVector3Array()
	print("smooth_quiet=", quiet, " dent_restored=", restored, " net_impulse=", total.length())
	return quiet and restored and one_sided and total.length() < 0.000001


func _check_hinge(slime: SoftBody3D) -> bool:
	# Isolate one hinge and mirror the same 90-degree bend across its edge.
	var hinges: Array[Vector4i] = slime._hinges
	var h := hinges[0]
	slime._hinges = [h] as Array[Vector4i]
	var pts: PackedVector3Array = slime._points.duplicate()
	pts[h.x] = Vector3(-0.04, 0, 0)
	pts[h.y] = Vector3(0.04, 0, 0)
	pts[h.z] = Vector3(0, 0.05, 0.05)
	pts[h.w] = Vector3(0, 0.05, -0.05)
	slime._points = pts
	slime._prev_points = pts
	slime._compute_bend_impulses(1.0 / 60.0)
	var inward: bool = slime._bend_impulses[h.x].y > 0.0
	pts[h.z].y = -0.05
	pts[h.w].y = -0.05
	slime._points = pts
	slime._prev_points = pts
	slime._compute_bend_impulses(1.0 / 60.0)
	var outward: bool = slime._bend_impulses[h.x] == Vector3.ZERO
	slime._hinges = hinges
	print("inward_resisted=", inward, " outward_free=", outward)
	return inward and outward


func _inward_faces(points: PackedVector3Array, faces: PackedInt32Array, center: Vector3) -> int:
	var folds := 0
	for i in range(0, faces.size(), 3):
		var a := points[faces[i]] - center
		var b := points[faces[i + 1]] - center
		var c := points[faces[i + 2]] - center
		if a.dot(b.cross(c)) > 0.0:
			folds += 1
	return folds
