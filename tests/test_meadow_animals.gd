extends "res://tests/test_phase_three.gd"

const Pose := preload("res://scripts/environment/meadow_pose.gd")
const ActivitySchedule := preload("res://scripts/activity/schedule.gd")


func _model(species: String, recipe: Dictionary, expected: int, count := 7) -> void:
	var first := Pose.new()
	var second := Pose.new()
	first.assemble(species, recipe, 0)
	second.assemble(species, recipe, int(recipe.variant_count))
	var triangles := 0
	var lowest := INF
	var shared := first.parts.size() == count
	var valid := true
	for id: String in first.parts:
		var piece := first.parts[id]
		var mesh := piece.mesh
		shared = shared and mesh == second.parts[id].mesh and piece.transform == second.parts[id].transform
		lowest = minf(lowest, piece.position.y + mesh.get_aabb().position.y)
		var arrays := mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		valid = valid and normals.size() == vertices.size() and colors.size() == vertices.size()
		for i in range(0, indices.size(), 3):
			var a := vertices[indices[i]]
			var b := vertices[indices[i + 1]]
			var c := vertices[indices[i + 2]]
			var face := (c - a).cross(b - a)
			valid = valid and face.is_finite() and face.length_squared() > 0.0
		triangles += indices.size() / 3
	_check(species + "_source_faces", valid and triangles == expected)
	_check(species + "_ground", absf(lowest) < 0.001)
	_check(species + "_repeat", shared and first.scale == second.scale)
	var variant := Pose.new()
	variant.assemble(species, recipe, 1)
	_check(species + "_variant", variant.scale != first.scale and variant.parts.body.mesh == first.parts.body.mesh)
	variant.free()
	if species == "rabbit":
		first.hop(0.25, 0.13, false)
		_check("rabbit_ears", first.parts.ear_l.get_parent() == first.parts.head
				and first.parts.ear_r.get_parent() == first.parts.head)
		_check("paired_hop", first.parts.back_l.rotation.x == first.parts.back_r.rotation.x
				and first.parts.back_l.rotation.x * first.parts.front_l.rotation.x < 0.0)
	else:
		first.advance(0.25, 0.13, recipe.rest)
	_check(species + "_private_pose", first.parts.head.rotation != second.parts.head.rotation)
	first.free()
	second.free()


func _tick_animal(animal: Node3D, center: Vector3, player: RID,
		nearby: Dictionary[String, Vector3] = {}) -> void:
	animal.sense(center, nearby)
	animal.step(1.0 / 60.0, player, nearby)


func _approach(animal: Node3D, player: RID, recipe: Dictionary) -> void:
	# Let a fleeing animal brake before measuring a stationary observation.
	animal._pause = 2.5
	for i in 35:
		_tick_animal(animal, Vector3.INF, player)
		if is_zero_approx(animal.locomotion.speed):
			break
	_check(animal.name + "_stopped", is_zero_approx(animal.locomotion.speed))
	var start: Vector3 = animal.position
	var beside := start + Vector3.RIGHT * lerpf(recipe.alert_m, recipe.safe_m, 0.5)
	animal._pause = 2.5
	for i in 36:
		_tick_animal(animal, beside, player)
	_check(animal.name + "_observe", animal.ai.current == &"observe" and animal.position == start
			and animal.basis.z.dot(Vector3.RIGHT) > 0.98)
	for i in 46:
		_tick_animal(animal, beside, player)
	_check(animal.name + "_resume", animal.ai.current == recipe.rest and animal.pose._rest == 1.0)
	var parts: Dictionary = animal.pose.parts
	if animal.name == &"hen":
		var lowest := INF
		for i in 42:
			_tick_animal(animal, beside, player)
			lowest = minf(lowest, (parts.head.transform * Vector3(0, 0.163, 0.286)).y)
		_check("beak_reaches_ground", lowest > 0.0 and lowest < 0.032)
	elif animal.name == &"raccoon":
		var cheeks := true
		for i in 36:
			_tick_animal(animal, beside, player)
			for paw in [parts.front_l, parts.front_r]:
				var tip: Vector3 = paw.transform * Vector3(0, -0.293, 0.128)
				var eye: Vector3 = parts.head.transform * Vector3(0, 0.091, 0.245)
				cheeks = cheeks and tip.y > parts.body.position.y + 0.31 and tip.y < eye.y and tip.z > eye.z
		_check("groom_below_eyes", cheeks)
	else:
		_check("browse", parts.head.rotation.x > 0.25)
	_tick_animal(animal, Vector3.INF, player)
	_tick_animal(animal, Vector3.INF, player, {"red_fox": beside})
	_check(animal.name + "_notice_again", animal.ai.current == &"observe")
	var fox := start - Vector3.RIGHT * 1.2
	var visitor := start + Vector3.RIGHT * 1.1
	for i in 18:
		_tick_animal(animal, visitor, player, {"red_fox": fox})
	_check(animal.name + "_interrupt", animal.ai.current == recipe.reaction and animal.pose._rest == 0.0)
	if animal.name == &"tortoise":
		_check("withdraw", animal.position == start and parts.head.position.z < 0.0
				and parts.front_l.position.y > 0.19 and parts.back_r.position.y > 0.19)
		_tick_animal(animal, beside, player)
		_check("stay_inside", animal.ai.current == &"withdraw")
	else:
		_check(animal.name + "_lateral", animal.position.distance_to(fox) > 1.2
				and animal.position.distance_to(visitor) > 1.1)
		if animal.name == &"hen":
			_check("wings", parts.wing_l.rotation.y > 1.0 and parts.wing_r.rotation.y < -1.0)
		else:
			_check("paws_lowered", absf(parts.front_l.rotation.x) < 0.35)
	for i in 48:
		_tick_animal(animal, Vector3.INF, player)
	_check(animal.name + "_safe", animal.ai.current != recipe.reaction
			and animal.pose._curl == 0.0 and animal.pose._flutter == 0.0)


func _check_meadow_brains(field: Node3D) -> void:
	var rabbit: BTPlayer = field.rabbit_brain
	var updates := []
	var record := func(status: int): updates.append(status)
	rabbit.updated.connect(record)
	await _check_brains("roaming", field.animals.values())
	rabbit.updated.disconnect(record)
	_check("rabbit_manual", rabbit.update_mode == BTPlayer.MANUAL and updates == [BTTask.SUCCESS]
			and rabbit.get_bt_instance().get_agent() == field._view._rabbit
			and rabbit.blackboard.get_var(&"system") == field)
	var selectors := [field.rabbit_ai]
	for animal: Node3D in field.animals.values():
		var task: BTTask = animal.brain.get_bt_instance().get_root_task()
		_check(animal.name + "_selector", task.ai == animal.ai and not selectors.has(animal.ai)
				and animal.brain.blackboard != rabbit.blackboard)
		selectors.append(animal.ai)
	_check("eight_brains", selectors.size() == 8)


func _check_preview(animal: Node3D) -> void:
	var task: BTTask = animal.brain.get_bt_instance().get_root_task()
	var before: Vector3 = animal.position
	var last: StringName = animal.ai.current
	var pause: float = animal._pause
	for i in task.get_child_count():
		var leaf := task.get_child(i)
		if leaf.action != &"roam":
			continue
		var score: float = leaf.score
		leaf.score = 110.0
		_check("roam_preview", animal.ai.evaluate() == &"roam" and animal.ai.current == last
				and animal.position == before and animal._pause == pause)
		leaf.score = score
		_check("restore_score", animal.ai.evaluate() == &"tuck")
		return
	_check("roam_leaf", false)


func _run() -> void:
	var entry := _start_at_den()
	await _ticks(12)
	var route: Node3D = entry.get_node("Islet").course
	var field: Node3D = route.colony.foraging
	await _check_meadow_brains(field)
	var recipes: Dictionary = preload("res://data/world/catalog.tres").meadow_recipes()
	_model("red_fox", recipes.red_fox, 24322)
	_model("hedgehog", recipes.hedgehog, 35144)
	_model("rabbit", recipes.rabbit, 22424, 9)
	_model("sika_deer", recipes.sika_deer, 55688, 8)
	_model("red_squirrel", recipes.red_squirrel, 27160)
	_model("hen", recipes.hen, 20796)
	_model("tortoise", recipes.tortoise, 27800)
	_model("raccoon", recipes.raccoon, 34008)
	var fox: Node3D = field.animals.red_fox
	var hedgehog: Node3D = field.animals.hedgehog
	var fawn: Node3D = field.animals.sika_deer
	var squirrel: Node3D = field.animals.red_squirrel
	_check("new_animals", fawn.visible and squirrel.visible and fawn.ai != squirrel.ai)
	_check("spawn", fox.visible and hedgehog.visible and fox.ai != hedgehog.ai)
	var player: RID = route.player_state.body.body_rid()
	for id in ["hen", "tortoise", "raccoon"]:
		_check(id + "_placed", field.animals[id].visible)
		_approach(field.animals[id], player, recipes[id])
	var fruit: Node3D = field.fruit
	# A low obstacle outside the chest probe still intersects the neck's grazing arc.
	var feet: Vector3 = fawn.position
	var reach: float = fawn.pose.grazing_reach()
	_check("grazing_space", reach > recipes.sika_deer.radius and fawn._clear(feet))
	var wall := route.add_box("GrazingClearance", feet + fawn.basis.z * (reach - 0.12)
			+ Vector3.UP * 0.11, Vector3(0.12, 0.22, 0.12), Color.WHITE) as StaticBody3D
	await _ticks(2)
	_check("low_wall_blocks_grazing", not fawn._clear(feet))
	wall.queue_free()
	await _ticks(2)
	_check("graze_after_removal", fawn._clear(feet))
	var original: Vector3 = fox.position
	var approach: Vector3 = original + (original - fox._home).normalized() * 0.95
	for i in 18:
		_tick_animal(fox, approach, player)
	_check("fox_retreat", fox.ai.current == &"flee" and fox.position.distance_to(approach) > 0.95)
	# Block the direct escape path with the other animal. The fox must turn or stop.
	var ahead: Vector3 = (fox.position - approach).normalized()
	var neighbor: Vector3 = fox.position + ahead * (recipes.red_fox.radius + recipes.hedgehog.radius)
	var gap: float = fox.position.distance_to(neighbor)
	_tick_animal(fox, approach, player, {"hedgehog": neighbor})
	_check("avoid_neighbor", fox.position.distance_to(neighbor) >= gap - 0.00001)
	var still: Vector3 = hedgehog.position
	for i in 24:
		_tick_animal(hedgehog, still + Vector3.RIGHT, player)
	_check("tuck", hedgehog.ai.current == &"tuck" and hedgehog.position == still
			and hedgehog.pose.parts.head.scale.x < 0.55)
	_check_preview(hedgehog)
	_tick_animal(hedgehog, still + 2.0 * Vector3.RIGHT, player)
	_check("safe_margin", hedgehog.ai.current == &"tuck")
	_tick_animal(hedgehog, Vector3.INF, player, {"red_fox": still + Vector3.RIGHT})
	_check("fox_scent", hedgehog.ai.current == &"tuck")
	for i in 22:
		_tick_animal(hedgehog, Vector3.INF, player)
	_check("unfold", hedgehog.ai.current == &"sniff" and hedgehog.pose.parts.head.scale.x > 0.9)
	for animal: Node3D in [fawn, squirrel]:
		animal._pause = 1.5
		for i in 60:
			_tick_animal(animal, Vector3.INF, player)
		if animal == fawn:
			_check("grazing", fawn.ai.current == &"graze" and fawn.pose.parts.neck.rotation.x > 1.8)
		else:
			_check("watching", squirrel.ai.current == &"watch" and squirrel.pose.parts.body.rotation.x < -0.8
					and squirrel.pose.parts.body.position.length() < 0.35)
		var threat: Vector3 = animal.position + Vector3.RIGHT * 1.5
		var view := ActivitySchedule.View.new()
		view.eye = animal.global_position + Vector3.RIGHT * 100
		view.draw = animal.lod._added_draw + 1
		view.visibility_known = true
		view.tick = animal.lod.last_tick + 1
		var remaining: float = animal._pause
		var nearby: Dictionary[String, Vector3] = {}
		animal.sense(Vector3.INF, nearby)
		animal.step(1.0 / 60.0, player, nearby, view)
		_check(animal.name + "_suspended", animal.lod.level == ActivitySchedule.Level.DORMANT
				and animal._pause == remaining)
		view.tick += 1
		nearby["red_fox"] = threat
		animal.sense(Vector3.INF, nearby)
		animal.step(1.0 / 60.0, player, nearby, view)
		_check(animal.name + "_wake", animal.ai.current == &"flee" and animal.lod.pose_due)
		for i in 17:
			_tick_animal(animal, Vector3.INF, player, {"red_fox": threat})
		_check(animal.name + "_escape", animal.ai.current == &"flee"
				and animal.pose._rest == 0.0 and animal.pose._attention == 0.0)
	for species: String in field.animals:
		var animal: Node3D = field.animals[species]
		var actions := {}
		for i in 480:
			_tick_animal(animal, Vector3.INF, player)
			actions[animal.ai.current] = true
		_check(species + "_routine", actions.has_all([&"roam", StringName(recipes[species].rest)]))
	_check("no_harvest", fruit == field.fruit and fruit in route.resources.loose and field.cargo == null)
	_case_done(0 if _passed else 1)
