extends "res://tests/test_phase_three.gd"


func _run() -> void:
	seed(732)
	var route: Node3D = _start_at_den().get_node("Islet").course
	var family: Node3D = route.colony
	await _ticks(45)
	_check("grown", route.player_state.resize(1.2))
	await _ticks(12)
	await _press(&"core_interact")
	_check("ready", route.player_state.resize(1.8))
	await _ticks(12)
	for i in 6:
		await _press(&"core_interact")
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.fov = 41
	camera.position = family._den + Vector3(-1.4, 2.0, 5.1)
	camera.look_at(family._den + Vector3(-1.25, 0.78, 0))
	camera.make_current()
	route.camera.process_mode = Node.PROCESS_MODE_DISABLED
	for layer in entry_layers(root):
		layer.hide()
	print("DEN ", family._den, " FIRE ", family.campfire.global_position, " KILN ", family.get_parent().get_node("Kiln").global_position)
	var folder := OS.get_cmdline_user_args()[0]
	var encore := "--encore" in OS.get_cmdline_user_args()
	var waking := "--wake" in OS.get_cmdline_user_args()
	var ride := encore or "--ride" in OS.get_cmdline_user_args()
	var visit := waking or ride or "--visit" in OS.get_cmdline_user_args()
	if ride or waking:
		camera.position = family._den + Vector3(-0.55, 1.35, 4.4)
		camera.look_at(family._den + Vector3(0, 1.23, 0))
		camera.fov = 36
	var frames := 288 if encore else (144 if visit else 240)
	if waking:
		frames = 240
		camera.fov = 27
		camera.look_at(family._den + Vector3(0.4, 1.05, 0))
	for i in frames:
		if (ride and i == 51) or (encore and i == 90):
			Input.action_press("jump")
		if (ride and i == 64) or (encore and i == 103):
			Input.action_release("jump")
		if visit and not encore and i == (84 if waking else (83 if ride else 66)):
			Input.action_press("move_right")
		if visit and not encore and i == (96 if waking or ride else 78):
			Input.action_release("move_right")
		if not visit and i == 138:
			var bag: Node3D = route.resources
			_check("shell", bag.collect_item(bag.add_item("fired_shell", family._den)))
			family._use_bowl()
			_check("berry", bag.collect_item(bag.add_item("berry", family._den)))
			family._use_bowl()
			_check("cold", bag.terrain.weather.change({"temperature": -8.0}))
			family.campfire.toggle()
		if not visit and i >= 138:
			var blend := smoothstep(138.0, 208.0, i)
			camera.position = family._den + Vector3(-1.4, 2.0, 5.1).lerp(Vector3(-3.9, 1.6, 4.7), blend)
			camera.look_at(family._den + Vector3(-1.25, 0.78, 0).lerp(Vector3(-0.55, 0.4, 1.95), blend))
		if i % 30 == 0:
			print("frame ", i, " game ", family.nursery.game, " time ", family.nursery.elapsed)
		if encore and i % 6 == 0 and family.nursery.visitor != null:
			var rider = family.nursery.minds[family.nursery.visitor].ride
			if rider:
				print("ride ", i, " style ", rider.temper, " catches ", rider.catches, " ask ", rider.asking, " hops ", rider._hops, " sleep ", rider.asleep, " quiet ", rider.quiet)
		await process_frame
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(folder.path_join("%03d.png" % i)) != OK:
			quit(1)
			return
	quit(0 if _passed else 1)


func entry_layers(node: Node) -> Array:
	return node.find_children("*", "CanvasLayer", true, false)
