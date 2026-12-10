extends SceneTree

## Place the review stones on the meadow seabed and toggle the scene water.
const MEADOW := preload("res://scenes/meadow.tscn")
const ReviewGroup = preload("res://tools/stone_review_group.gd")
const FRAME := Vector2i(1280, 720)

func _initialize() -> void:
	_capture.call_deferred()

func _capture() -> void:
	var viewport := SubViewport.new()
	viewport.size = FRAME
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var meadow := MEADOW.instantiate()
	viewport.add_child(meadow)
	var water := meadow.get_node("Terrain/Water") as MeshInstance3D
	var camera := meadow.get_node("Camera3D") as Camera3D
	await physics_frame
	await physics_frame
	var space := viewport.find_world_3d().direct_space_state
	var stones := ReviewGroup.build()
	var shallowest := INF
	for rock in stones:
		meadow.add_child(rock)
		var spot := rock.position + Vector3(0, 0, 11)
		var ray := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 3, spot + Vector3.DOWN * 3)
		var hit := space.intersect_ray(ray)
		if hit.is_empty():
			push_error("Could not sample the meadow seabed.")
			quit(1)
			return
		rock.position = hit.position
		var bounds: AABB = rock.global_transform * rock.get_aabb()
		shallowest = minf(shallowest, water.global_position.y - bounds.end.y)
	if shallowest <= 0.0:
		push_error("Review stones must be fully submerged.")
		quit(1)
		return
	var target := stones[0].global_position + Vector3.UP * 0.12
	camera.fov = 28
	var offset := Vector3(0, sin(deg_to_rad(50)), -cos(deg_to_rad(50))) * 9
	camera.look_at_from_position(target + offset, target)
	var directory := ProjectSettings.globalize_path("res://screenshots/stones")
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		push_error("Could not create " + directory)
		quit(1)
		return
	for state in ["off", "on"]:
		water.visible = state == "on"
		for frame in 30:
			await process_frame
		await RenderingServer.frame_post_draw
		var shot := viewport.get_texture().get_image()
		if shot.save_png(directory.path_join("meadow_water_" + state + ".png")) != OK:
			push_error("Could not save water " + state + " capture.")
			quit(1)
			return
	print("STONE_WATER center=", target, " crown_depth_m=", shallowest)
	quit()
