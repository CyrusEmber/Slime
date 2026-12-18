extends "probe.gd"


func _run() -> void:
	var valid := true
	for round_index in 3:
		var viewport := SubViewport.new()
		viewport.world_3d = World3D.new()
		root.add_child(viewport)
		PhysicsServer3D.area_set_param(viewport.world_3d.space, PhysicsServer3D.AREA_PARAM_GRAVITY, 0.0)
		var pair := []
		for side in [-1, 1]:
			var body := _make_body(side, viewport)
			pair.append(body)
			var initial: Dictionary = body.call("get_metrics")
			valid = valid and initial.contacts == 0 and initial.steps == 0
		for i in 4:
			await physics_frame
		for i in 2:
			pair[i].apply_central_impulse(Vector3.RIGHT * SPEED * (1 - 2*i))
		for i in 30:
			await physics_frame
		for body in pair:
			valid = valid and body.call("get_metrics").contacts > 0
		viewport.queue_free()
		await process_frame
		await physics_frame
		valid = valid and not is_instance_valid(pair.front())
	print("LIFETIME valid ", valid)
	quit(0 if valid else 1)
