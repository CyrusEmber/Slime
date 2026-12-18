extends "res://tests/test_phase_three.gd"

## Matched oil cues in the play entry. Inject meals and contacts to isolate presentation.
func _run() -> void:
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	root.add_child(entry)
	current_scene = entry
	await _ticks(45)
	var route: Node3D = entry.get_node("Islet").course
	var family: Node3D = route.colony
	var state: Node3D = route.player_state
	var camera: Camera3D = route.camera
	for layer in entry.find_children("*", "CanvasLayer", true, false):
		layer.visible = false
	_check("grow", state.resize(family.settings.initial_limit))
	await _ticks(12)
	for i in 3:
		await _press(&"core_interact")
	await _ticks(85)
	var home: Node3D = family.home
	if not home:
		quit(1)
		return
	home.grow(0.65 - home.volume)
	camera.set_process(false)
	camera.set_physics_process(false)
	var oils := [route.resources.oil_reaction, home.oil_reaction]
	for stage in ["clean", "drops", "film", "contact", "spread", "spent", "resize"]:
		match stage:
			"drops":
				for oil in oils:
					_check("meal", oil.start_meal())
				await _ticks(65)
			"film":
				await _ticks(135)
			"contact":
				for oil in oils:
					_check("contact", oil.ignite(Vector3(-0.35, 0.19, 0.18)))
			"spread":
				Input.action_press("move_right")
				await _ticks(38)
			"spent":
				Input.action_release("move_right")
				await _ticks(218)
				_check("burnout", oils.all(func(oil): return oil.scorched and not oil.burning))
				_check("loss", is_equal_approx(home.volume, 0.57) and is_equal_approx(state.volume_ratio, 0.77))
			"resize":
				_check("resize", state.resize(1.0))
				home.grow(0.22)
				await _ticks(28)
		for actor in ["player", "home"]:
			for i in 3:
				var center: Vector3 = home._body.global_position if actor == "home" else state.body.body_center()
				camera.look_at_from_position(center + (Vector3(-1.7, 2.15, 2.65) if actor == "home" else Vector3(0.18, 1.35, 3.55)), center)
				await physics_frame
			await _shot(actor + "_" + stage)
		print(stage, " elapsed ", oils[0].elapsed, " burn ", oils[0].burn_elapsed, " volume ", state.volume_ratio, " ", home.volume)
	quit(0 if _passed else 1)
