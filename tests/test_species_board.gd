extends SceneTree

const Board := preload("res://addons/species_board/board.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var source: Board.Deer = load("res://data/species/animals/sika_deer.tres")
	board.bind_resource(source.duplicate())
	var ok := board.actor.kind == "fawn"
	ok = ok and not Board.Deer.chinese_editor("auto") and Board.Deer.chinese_editor("zh_CN")
	ok = ok and Board.Deer.chinese_editor("zh-Hant") and not Board.Deer.chinese_editor("en_US")
	ok = ok and not Board.Deer.chinese_editor("en") and board.actions.get_item_text(1) == "Walk"
	var localized := Board.new()
	localized.chinese = true
	root.add_child(localized)
	localized.bind_resource(source)
	ok = ok and localized.age.get_item_text(0) == "幼鹿" and localized.play.text == "暂停"
	ok = ok and localized.actions.get_item_text(1) == "行走"
	localized.free()
	board.age.select(1)
	board.age.item_selected.emit(1)
	ok = ok and board.actor.kind == "adult" and board.actor.pose.parts.head.get_child_count() > 0
	board.select_action(3)
	for i in 60:
		board._process(1.0 / 60)
	ok = ok and board.actor.pose.parts.neck.rotation.x > 1.8
	board.toggle_play()
	var frozen := board.actor.time
	board._process(0.05)
	ok = ok and board.actor.time == frozen
	board.replay()
	ok = ok and board.actor.time == 0.0
	board.rate.select(0)
	board._process(0.1)
	ok = ok and is_equal_approx(board.actor.time, 0.025)
	board.simulation.button_pressed = true
	board._process(0.1)
	ok = ok and board.simulated_steps == 1 and is_equal_approx(board.remainder, 1.0 / 120)
	board.toggle_play()
	board._process(0.1)
	board.step_once()
	ok = ok and board.simulated_steps == 2 and is_equal_approx(board.remainder, 1.0 / 120)
	board._translate_mode(true)
	ok = ok and board.simulation.text == "固定步模拟" and board.simulated_steps == 2
	board._translate_mode(false)
	ok = ok and board.simulation.text == "Fixed-step simulation" and not board.playing
	board.replay()
	ok = ok and board.simulated_steps == 0 and board.remainder == 0
	board.simulation.button_pressed = false
	for i in Board.ACTIONS.size():
		board.select_action(i)
		board._process(0.1)
		ok = ok and board.actor.action == Board.ACTIONS[i]
	board.animal.stride = 2.0
	board.refresh_delay = 0
	board._process(0.01)
	ok = ok and board.actor.kind == "adult" and board.action == 4
	ok = ok and board.actor.recipe.stride == 2.0 and source.stride == 1.29
	board.select_action(3)
	ok = ok and board.route.disabled
	board.select_action(1)
	board.rate.select(2)
	board.route.select(3)
	board.route.item_selected.emit(3)
	ok = ok and board.radius.visible and not board.route.disabled
	for index in 6:
		board.terrain.select(index)
		board.terrain.item_selected.emit(index)
		ok = ok and board.slope.visible == (index in [1, 2, 3])
		for frame in 90:
			board._process(1.0 / 60)
		var at := board.actor.position
		ok = ok and board.actor.rotation.y > 0.3 and at.z > 0.4
		ok = ok and is_equal_approx(at.y, board.course.sample(Vector2(at.x, at.z)))
		board.debug_menu.get_popup().index_pressed.emit(index)
	ok = ok and board.overlay.flags == 63 and not board.overlay.prints.is_empty()
	board.toggle_play()
	var before := board.actor.time
	board.step_once()
	ok = ok and not board.playing and is_equal_approx(board.actor.time - before, 1.0 / 60)
	var previews := 0
	var specimens := 0
	for entry in board.resources:
		if not entry:
			continue
		board.bind_resource(entry)
		if entry is Board.Animal:
			if not board.actor:
				push_error(entry.resource_path + " " + board.status.text)
				ok = false
				continue
			previews += 1
			for i in 5:
				board.select_action(i)
				board._process(0.1)
				ok = ok and board.actor.action == board.intents[i]
		elif entry == Board.Specimen.People:
			board.simulation.button_pressed = true
			board.select_action(1)
			for frame in 6:
				board._process(0.1)
			ok = ok and board.preview.resident.motion.workers[0].moving
			ok = ok and board.preview.bounds.size.y > 0 and board.simulated_steps > 0
		elif entry is Board.Specimen.Item:
			ok = ok and board.preview.rig != null and not board.menus.visible
			ok = ok and board.preview.bounds.size.length() > 0
		elif entry is Board.Species or entry is Board.Specimen.Form or entry is Board.Specimen.Preset:
			specimens += 1
			for variant in maxi(board.age.item_count, 1):
				if variant > 0:
					board.age.select(variant)
					board.age.item_selected.emit(variant)
				if not board.preview or not board.preview.rig or not board.preview.bounds.is_finite() or board.preview.bounds.size.is_zero_approx():
					push_error("No preview for " + entry.resource_path)
					ok = false
					continue
				for i in board.actions.item_count:
					board.select_action(i)
					board._process(0.1)
					for part in board.preview.find_children("*", "MeshInstance3D", true, false):
						if not part.global_transform.is_finite():
							push_error(entry.resource_path + " invalid transform: " + part.name)
							ok = false
			if board.simulation.visible:
				board.simulation.button_pressed = true
				for step in 120:
					board._advance(1.0 / 60)
				ok = ok and board.preview.tick == 120
		else:
			ok = ok and board.actor == null
	print("Preview counts ", previews, " + ", specimens)
	board.bind_resource(Board.Catalog.get_species(&"bounce_mushroom"))
	board.simulation.button_pressed = true
	var impulses := []
	var reference := Board.Specimen.Mushroom.new()
	for i in 180:
		var clear := i == 0 or i == 30
		var bottom := 1.41 if clear else reference.HEIGHT - reference.depth
		var launch := reference.sample(1, bottom, 0, -4.0 if clear else 0.0, 1.0, 1.0 / 60)
		board._advance(1.0 / 60)
		var shown := board.preview.rig as Board.Specimen.Mushroom
		if launch != board.preview.impulse or reference.action != shown.action \
				or reference.depth != shown.depth or reference._cool != shown._cool \
				or reference.body_lift != shown.body_lift:
			push_error("bounce_mushroom contact divergence at step %d" % i)
			ok = false
			break
		if board.preview.impulse > 0:
			impulses.append(board.preview.impulse)
	reference.free()
	ok = ok and impulses == [6.25, 8.1]
	board.bind_resource(Board.Catalog.get_species(&"snow_wolf"))
	board.simulation.button_pressed = true
	var wolf := Board.Specimen.Snow.new("snow_wolf", board.selected.row(), {})
	root.add_child(wolf)
	wolf.ground = board.course.sample
	wolf.query = func(_p, _actor): return {"supported": true, "surface": "snow"}
	var visitor := Node3D.new()
	root.add_child(visitor)
	for i in 90:
		visitor.position = wolf.position + board.course.direction(board.route.selected, board.radius.value) * 5
		wolf.track(visitor)
		wolf.advance(1.0 / 60)
		board._advance(1.0 / 60)
		var seen := board.preview.rig as Board.Specimen.Snow
		ok = _same("snow_wolf", i, wolf, seen, wolf.model.gait.legs, seen.model.gait.legs) and ok
	visitor.free()
	wolf.free()
	ok = ok and board.preview.rig.position.length() > 0.1 and board.preview.tick == 90
	board.bind_resource(source)
	ok = ok and board.preview == null and board.remainder == 0.0
	board.simulation.button_pressed = true
	board.select_action(1)
	var deer := Board.Actor.new()
	root.add_child(deer)
	deer.setup({"species": source.id, "id": "Reference", "variant": board.actor.kind,
			"transform": Transform3D.IDENTITY}, {}, board.course.sample, {}, source)
	for i in 90:
		var aim := board.course.direction(board.route.selected, board.radius.value)
		deer.drive(&"walk", deer.position + aim * 10, deer.recipe.speed, 1.0 / 60, deer.motion)
		board._advance(1.0 / 60)
		ok = _same("sika_deer", i, deer, board.actor, deer.pose.locomotion.legs,
				board.actor.pose.locomotion.legs) and ok
	deer.free()
	ok = ok and previews == 8 and specimens == 47
	ok = _resource_variants(board, source) and ok
	board.free()
	print("PASS_SPECIES_BOARD=", ok)
	quit(0 if ok else 1)


func _resource_variants(board: Board, source: Board.Deer) -> bool:
	const Objects := preload("res://scripts/world/world_object.gd")
	var tree := Board.Catalog.get_species(&"white_oak")
	var stone := preload("res://data/items/shared/stone.tres")
	var clay := preload("res://data/items/shared/clay.tres")
	var previous: Objects
	for definition in [source, tree, stone, clay]:
		var copy: Resource = definition.duplicate()
		if copy is Board.Species:
			copy.body_id = definition.id
		copy.id = "test_" + String(definition.id)
		if copy is Board.Deer:
			copy.stride *= 0.9
		elif copy is Board.Specimen.Item:
			copy.radius_m *= 1.1
		board.bind_resource(copy)
		if previous and is_instance_valid(previous._node):
			push_error("Previous preview survived resource switch")
			return false
		var node: Node3D = board.actor if board.actor else board.preview.rig
		previous = Objects.lookup(node)
		if not previous or previous.query(node.get_parent()).definition != StringName(copy.id):
			push_error("Unbound preview for " + str(copy.id))
			return false
	return true


func _same(id: String, step: int, live: Node3D, preview: Node3D, left: Array, right: Array) -> bool:
	for field in [&"action", &"transform", &"elapsed" if id == "snow_wolf" else &"time"]:
		if live.get(field) != preview.get(field):
			push_error("%s step %d %s" % [id, step, field])
			return false
	if left.size() != right.size():
		push_error("%s step %d legs" % [id, step])
		return false
	for i in left.size():
		if left[i].anchor != right[i].anchor or left[i].support != right[i].support:
			push_error("%s step %d contact %d" % [id, step, i])
			return false
	return true
