extends SceneTree


func _initialize() -> void:
	_check.call_deferred()


func _check() -> void:
	var hull := RigidBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.26, 0.26, 0.58)
	collider.shape = box
	hull.add_child(collider)
	root.add_child(hull)
	var support := preload("res://scripts/environment/rigid_water_body.gd").new()
	support.configure(hull, collider, {"level": 0.0}, 0.55, 4.0, null)
	var ok := true
	var areas := PackedFloat32Array()
	# A plane through the centre bisects the box at any angle.
	for angle in [0.0, 45.0, 90.0]:
		hull.rotation_degrees.z = angle
		var wet := support.submerged_fraction()
		areas.append(support._surface_area(collider.global_basis))
		ok = ok and is_equal_approx(wet, 0.5)
	ok = ok and areas[0] > areas[1] and areas[1] > areas[2]
	print("PASS_equal_volume_projected_area=", ok, " areas_m2=", areas)
	var query := preload("res://scripts/environment/sea_query.gd").new()
	var id := hull.get_instance_id()
	var tick := Engine.get_physics_frames()
	var batch := {id: Vector3(0, 0, 0.4)}
	query._accept(PackedFloat32Array([0.10, 0.1, 0, 1, 0.5, 0, 0, 0]), batch, tick - 9)
	var delayed := query.sample(hull, Vector2.ZERO, 0.4, Vector2.ZERO)
	var jumped := query.sample(hull, Vector2(5, 0), 0.4, Vector2.ZERO)
	query._accept(PackedFloat32Array([0.10, 0.1, 0, 1, 0.5, 0, 0, 0]), batch, tick - 19)
	var expired := query.sample(hull, Vector2.ZERO, 0.4, Vector2.ZERO)
	var valid: bool = delayed.valid and delayed.height > 0 and delayed.height < 0.10
	valid = valid and not jumped.valid and not expired.valid and expired.normal == Vector3.UP
	print("PASS_query_expiry=", valid)
	hull.free()
	quit(0 if ok and valid else 1)
