extends SceneTree

const Entry := preload("res://scenes/play_test.tscn")
const Rules := preload("res://scripts/gen/poi_regions.gd")
const Mainland := preload("res://scripts/pcg/mainland/plan.gd")

const SHOTS := {
	"front": [Vector3(6, 4.5, 15), Vector3(0, 3.1, 1)],
	"aisle": [Vector3(0, 1.5, 3.5), Vector3(0, 1.96, -4.6)],
	"altar": [Vector3(-1.15, 1.5, -1.75), Vector3(1.35, 1.7, -5.1)],
	"drain": [Vector3(7.8, 2.4, 2.6), Vector3(3.9, 0.68, -3.25)]
}

var follow_folder := ""
var island: Node3D
var chapel: Transform3D


func _initialize() -> void:
	_start.call_deferred()


func _toggle_trial(label: String) -> bool:
	var event := InputEventKey.new()
	event.keycode = KEY_F3
	event.physical_keycode = KEY_F3
	event.pressed = true
	Input.parse_input_event(event)
	for i in 3:
		await process_frame
	var release := event.duplicate() as InputEventKey
	release.pressed = false
	Input.parse_input_event(release)
	await process_frame
	var menu := get_first_node_in_group("open_game_menu")
	var button := menu.find_child("ChapelTrial", true, false) as Button if menu else null
	if not button or not button.is_visible_in_tree() or button.text != label:
		push_error("Missing GM button " + label)
		return false
	button.pressed.emit()
	if not island.restart_pending:
		return false
	await scene_changed
	island = current_scene.get_node("Islet")
	return not paused


func _start() -> void:
	seed(2485)
	var args := OS.get_cmdline_user_args()
	var entry := Entry.instantiate()
	island = entry.get_node("Islet")
	island.playable = true
	island.weather_seed_override = 2485
	# Match the original camera sweep without first rendering a different world.
	if args.size() == 3:
		var plan := Rules.new()
		if not plan.read_file(Rules.WORLD):
			quit(1)
			return
		var data := plan.draft()
		data.valley.mode = "mainland"
		if not plan.parse(data):
			quit(1)
			return
		island.pcg_plan = plan
		island.trial_region = Mainland.trial_id("chapel")
	root.add_child(entry)
	current_scene = entry
	var previous: Rules = island.pcg_plan
	var passed := true
	if args.size() != 3:
		if args.size() == 2 and args[0] == "--follow":
			follow_folder = args[1]
			RenderingServer.render_loop_enabled = false
		for i in 12:
			await process_frame
		passed = await _toggle_trial("Chapel trial")
	if not passed or not island.is_chapel_trial() or island.course.has_node("SurvivalJournal"):
		quit(1)
		return
	for site in island.pcg_plan.valley.mainland.lots:
		if site.kind == "chapel" and site.id == island.trial_region:
			chapel = site.frame
	print("Chapel frame ", chapel, " entry ", _local())
	if args.size() == 3:
		passed = await _capture(args)
	else:
		passed = await _trip()
		if passed:
			passed = await _toggle_trial("Leave chapel")
			passed = passed and island.pcg_plan == previous and island.trial_region == -1 \
					and not island.course.player_state.water_learned \
					and island.course.resources.select_items({"mill_amber": 1}).is_empty()
		RenderingServer.render_loop_enabled = true
	print("PASS_CHAPEL=", passed)
	unload_current_scene()
	for i in 5:
		await process_frame
	quit(0 if passed else 1)


func _local() -> Vector3:
	return chapel.affine_inverse() * island.course.player_state.body.body_center()


func _capture(args: PackedStringArray) -> bool:
	island.set_weather("sunset")
	island.weather.set_review_hour(16.5)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.fov = 65
	camera.make_current()
	for i in range(-6, 72 + SHOTS.size()):
		var file := args[1].path_join("%03d.png" % i)
		var at := Vector3(0, 1.5, lerpf(11.5, 0.0, smoothstep(0, 71, i)))
		var focus := Vector3(0, 1.95, -4.9)
		if i >= 72:
			var key: String = SHOTS.keys()[i - 72]
			at = SHOTS[key][0]
			focus = SHOTS[key][1]
			file = args[2].path_join(key + ".png")
		camera.global_position = chapel * at
		camera.look_at(chapel * focus)
		await RenderingServer.frame_post_draw
		if i >= 0 and root.get_texture().get_image().save_png(file) != OK:
			return false
	camera.free()
	return true


func _press(action: String) -> void:
	Input.action_press(action)
	await physics_frame
	Input.action_release(action)
	for i in 6:
		await physics_frame


func _observe(label: String) -> bool:
	if follow_folder.is_empty():
		return true
	RenderingServer.render_loop_enabled = true
	for frame in 2:
		await RenderingServer.frame_post_draw
	var saved := root.get_texture().get_image().save_png(follow_folder.path_join(label + ".png"))
	RenderingServer.render_loop_enabled = false
	await physics_frame
	return saved == OK


func _move(direction: Vector2) -> void:
	var d: Vector3 = island.camera.movement_basis().inverse() * chapel.basis * Vector3(
			direction.x, 0, direction.y)
	for pair in [["move_right", d.x], ["move_left", -d.x], ["move_forward", -d.z], ["move_back", d.z]]:
		if pair[1] > 0.01:
			Input.action_press(pair[0], pair[1])
		else:
			Input.action_release(pair[0])


func _walk(goal: Vector2) -> bool:
	for tick in 1300:
		await physics_frame
		var point := _local()
		var delta := goal - Vector2(point.x, point.z)
		if delta.length() < 0.2:
			_move(Vector2.ZERO)
			print("Chapel ", point, " ticks=", tick)
			return true
		_move(delta.normalized())
	_move(Vector2.ZERO)
	push_error("Chapel blocked at %s heading to %s" % [_local(), goal])
	return false


func _trip() -> bool:
	var player = island.course.player_state
	var bag = island.course.resources
	for i in 24:
		await physics_frame
	if player.form_id != "primitive" or _local().z < 6.0:
		return false
	var family = island.course.colony
	if not player.water_learned or family._view._hint.visible or family.hud.has_node("TopLeft/Controls"):
		push_error("Unexpected guidance in the chapel trial")
		return false
	if not await _observe("approach"):
		return false
	# Walk both ways through the doorway before continuing up the aisle.
	for point in [Vector2(0, 4.4), Vector2(0, 7.4), Vector2(0, -3.9)]:
		if not await _walk(point):
			return false
	if family._view._hint.visible or not await _observe("pickup"):
		return false
	var offering = bag.reachable_pickup()
	if not offering or offering.kind != "mill_amber" or not offering.freeze:
		push_error("No altar amber within reach at %s" % _local())
		return false
	await _press("cargo_collect")
	var amber: Array = bag.select_items({"mill_amber": 1})
	if amber != [offering]:
		push_error("Altar amber missing at %s" % _local())
		return false
	if not await _walk(Vector2(0, -3)) or not await _walk(Vector2(2.04, -3)):
		return false
	_move(Vector2.RIGHT)
	Input.action_press("crawl")
	for tick in 175:
		await physics_frame
	Input.action_release("crawl")
	_move(Vector2.ZERO)
	print("Primitive at slit ", _local())
	if _local().x >= 4 or _local().x < 2.8 or not await _walk(Vector2(2.05, -3)):
		return false
	await _press("switch_form")
	if player.form_id != "water":
		push_error("Water switch failed at %s" % _local())
		return false
	if family._view._hint.visible or not await _observe("slot"):
		return false
	Input.action_press("crawl")
	var crossed := await _walk(Vector2(5.86, -3))
	Input.action_release("crawl")
	if not crossed or not await _observe("outside"):
		return false
	for point in [Vector2(5.86, 7.65), Vector2(0, 7.65)]:
		if not await _walk(point):
			return false
	return bag.owns_items(amber) and player.form_id == "water"
