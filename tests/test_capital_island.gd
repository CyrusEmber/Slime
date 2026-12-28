extends SceneTree

const Rules = preload("res://scripts/gen/poi_regions.gd")
const ISLAND = preload("res://scenes/pcg_test.tscn")
var _passed := true


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, condition: bool) -> void:
	if not condition:
		push_error("Capital island: " + label)
		_passed = false


func _run() -> void:
	await _play_current_plan()
	print("PASS_CAPITAL_ISLAND=", _passed)
	quit(0 if _passed else 1)


func _play_current_plan() -> void:
	change_scene_to_packed(ISLAND)
	await scene_changed
	var valley = current_scene.pcg_plan.valley
	_check("default laboratory", valley.mainland != null)
	if not valley.mainland:
		return
	var state = current_scene.course.player_state
	_check("no GM location trial", current_scene.course.get_node("SlimePhysics").find_child("ChapelTrial", true, false) == null)
	var frame: Transform3D = valley.mainland.cave.frame
	var local := frame.affine_inverse() * Vector3(state.checkpoint)
	_check("vessel checkpoint", Vector2(local.x, local.z - 7).length() < 0.01)
	var links: Array = valley.routes.bridges.filter(func(link): return link.causeway)
	_check("one capital sea bridge", links.size() == 1)
	var field: Rules.Valley.Field = valley.field
	for x in range(-145, -95):
		_check("dry valley approach at %s" % x, field.height(Vector2(x, 170)) > field.water_level)
	_check("six legacy destinations", valley.sites.size() == 6)
	for site in valley.sites:
		_check("connected valley " + site.kind, valley.routes.access.has(site.id)
				and current_scene.valley_region.places.has(site.id))
	for lot in valley.mainland.lots:
		_check("connected mainland " + lot.kind, valley.routes.access.has(lot.id))
	if links.size() == 1:
		var a: Vector3 = links[0].start
		var b: Vector3 = links[0].end
		_check("long bridge to the northern island", a.distance_to(b) > 80 and a.z < b.z)
		for step in range(3, 9):
			var p := a.lerp(b, step / 10.0)
			var index := field.nearest(Vector2(p.x, p.z))
			_check("open water below the span", current_scene.height_at(p.x, p.z) < field.water_level
					and field.beds[index].x == field.heights[index])
		var scene := current_scene
		var start_at := a + (a - b).normalized() * 1.5 + Vector3.UP * 0.82
		state.spawn("primitive", start_at)
		var body: Node3D = state.body
		await _cross(a, b)
		await _cross(b, a)
		_check("same world and body", scene == current_scene and is_instance_valid(body) and state.body == body)
		current_scene.course.resources.respawn(true)
		for tick in 15:
			await physics_frame
		_check("respawn faces the exit", current_scene.camera.movement_basis().z.dot(frame.basis.z) > 0.999)
		_check("return to vessel", state.body.body_center().distance_to(state.checkpoint) < 1.0)


func _cross(a: Vector3, b: Vector3) -> void:
	var direction := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
	var state = current_scene.course.player_state
	current_scene.camera.arrive(state.body.body_center(), b)
	var body: Node3D = state.body
	for tick in 30:
		await physics_frame
	Input.action_press("move_forward")
	var reached := false
	for tick in ceili(a.distance_to(b) * 57) + 180:
		await physics_frame
		if not is_instance_valid(body) or state.body != body:
			break
		var pos: Vector3 = body.body_center()
		if pos.y < current_scene.pcg_plan.valley.field.water_level:
			break
		if (pos - b).dot(direction) > 1.0:
			reached = pos.distance_to(b) < 2.0
			break
	Input.action_release("move_forward")
	print("CAPITAL BRIDGE ", a, " -> ", b, " stopped at ", state.body.body_center())
	_check("walk across %s to %s" % [a, b], reached)
