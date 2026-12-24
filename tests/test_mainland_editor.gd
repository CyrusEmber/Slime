extends SceneTree

const Entry := preload("res://scenes/pcg_test.tscn")
const Rules := preload("res://scripts/gen/poi_regions.gd")
const Provider := preload("res://tests/mainland_provider.gd")
var passed := true


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		passed = false
		push_error(label)


func _landmarks(scene: Node3D, plan: Rules, playable: bool) -> void:
	var layer: Node3D = scene.opening.layer
	if layer is Provider:
		return
	var world := plan.valley
	_check(layer.get_script().resource_path == Rules.Valley.Mainland.PROVIDER, "real generator")
	_check(layer.get_child_count() == 1 and layer.sources.size() == 3, "one batch and three roof sources")
	var effects: Node3D = layer._effects
	_check(effects.streams.size() == 3 and effects.halo.is_inside_tree(), "one active halo and all emitters")
	_check(effects.halo.global_position.is_equal_approx(effects.orb.global_position)
			and scene._weather_rig._ember == effects, "one celestial halo after rebuild")
	_check(layer.find_children("*", "StaticBody3D", true, false).is_empty() != playable, "collision ownership")
	for site in world.mainland.churches:
		var probe: Vector3 = site.frame * Vector3.UP
		_check(not scene.weather.surfaces.exposure.exposed(probe), "interior rain cover %s play=%s" % [site.kind, playable])


func _run() -> void:
	seed(2485)
	var plan := Rules.new()
	_check(plan.read_file(Rules.WORLD), "load kingdom")
	var draft := plan.draft()
	draft.valley.mode = "mainland"
	_check(plan.parse(draft), "explicit mainland")
	if "--real" not in OS.get_cmdline_user_args():
		plan.valley.mainland.provider = Provider
	var entry := Entry.instantiate()
	entry.pcg_plan = plan
	change_scene_to_node(entry)
	await scene_changed
	var ui = current_scene._poi_editor
	var layer: Node3D = current_scene.opening.layer
	_check(layer != null and not current_scene.opening.responded, "preview layer")
	_check(current_scene.valley_region.find_children("*", "CollisionShape3D", true, false).is_empty(), "preview without physics")
	_landmarks(current_scene, plan, false)
	var previous := layer.get_child(0) if not layer is Provider else null
	ui._select(6)
	var before := plan.valley
	ui._reroll()
	_check(before != plan.valley and layer == current_scene.opening.layer, "single layer across edits")
	_landmarks(current_scene, plan, false)
	_check(not is_instance_valid(previous), "retire previous emitters")
	var accepted := plan.draft()
	if layer is Provider:
		layer.refuse = true
		ui._reroll()
		_check(plan.draft() == accepted and layer.builds == 2 and "rejected" in ui._status.text, "restore after refusal")
		layer.refuse = false
	var trial: int = plan.regions[6].id
	var target: Vector2 = plan.valley.routes.access[trial]
	ui._trial()
	await scene_changed
	for i in 2:
		_landmarks(current_scene, current_scene.pcg_plan, true)
		var start: Vector3 = current_scene.course.player_state.checkpoint
		_check(current_scene.trial_region == trial and Vector2(start.x, start.z).distance_to(target) < 0.1, "trial takes precedence")
		_check(not current_scene.opening.responded and current_scene.pcg_plan.draft() == accepted, "trial state")
		if i == 0:
			current_scene._restart()
			await scene_changed
	var key := InputEventKey.new()
	key.keycode = KEY_F7
	key.pressed = true
	current_scene._unhandled_input(key)
	await scene_changed
	ui = current_scene._poi_editor
	_check(ui.selected == 6 and ui.plan.draft() == accepted, "F7 restores unsaved edit")
	_landmarks(current_scene, ui.plan, false)
	ui._toggle_mainland()
	await scene_changed
	_check(not current_scene.pcg_plan.valley.mainland and not current_scene.opening.layer, "leave mainland")
	if not ResourceLoader.exists(Rules.Valley.Mainland.PROVIDER):
		ui = current_scene._poi_editor
		ui._toggle_mainland()
		_check(not current_scene.restart_pending and "missing v1 provider" in ui._status.text, "missing provider preserves legacy")
	unload_current_scene()
	for i in 4:
		await process_frame
	print("PASS_MAINLAND_EDITOR=", passed)
	quit(0 if passed else 1)
