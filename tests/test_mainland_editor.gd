extends SceneTree

const Entry := preload("res://scenes/pcg_test.tscn")
const Rules := preload("res://scripts/gen/poi_regions.gd")
const Provider := preload("res://tests/mainland_provider.gd")
const WaypostMesh := preload("res://scripts/pcg/waypost_mesh.gd")
var passed := true


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		passed = false
		push_error(label)


func _landmarks(scene: Node3D, plan: Rules, playable: bool) -> void:
	_mileposts(scene.valley_region, plan.valley.routes.posts, playable)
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


func _mileposts(region: Node3D, posts: Array[Dictionary], playable: bool) -> void:
	_check(not region.has_node("ForkGuide"), "no sign at the cave exit")
	var hosts := region.find_children("Waypost_*", "Node3D", false, false)
	_check(not posts.is_empty() and hosts.size() == posts.size(), "one milepost per surveyed site")
	for i in mini(posts.size(), hosts.size()):
		var host: Node = hosts[i]
		_check(host.has_node("outpost_wood_carving") and host.has_node("lamp_panes"), "carved roadside lantern")
		_check(host.find_children("*", "StaticBody3D", false, false).size() == int(playable), "milepost physics")
		var labels := host.find_children("*", "Label3D", false, false)
		_check(labels.size() == 4, "two inscriptions per side")
		if labels.size() != 4:
			continue
		var post := posts[i]
		for j in 2:
			var kind: String = post.from if j == 0 else post.to
			var metres: int = post.back_m if j == 0 else post.ahead_m
			var title := tr(WaypostMesh.TITLES[kind])
			var expected := tr("%s  %d m") % [title, metres]
			var back: Label3D = labels[j * 2]
			var front: Label3D = labels[j * 2 + 1]
			_check(back.text == expected and front.text == expected, "same route and distance on both faces")
			_check(back.basis.z.is_equal_approx(-front.basis.z) and back.basis.z.dot(back.position) > 0 \
					and front.basis.z.dot(front.position) > 0, "inscriptions face outwards")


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
	var language := root.get_node("Language")
	var original := TranslationServer.get_locale()
	language.set_language("en" if original == "zh_CN" else "zh_CN", false)
	_mileposts(current_scene.valley_region, plan.valley.routes.posts, false)
	language.set_language(original, false)
	var previous := layer.get_child(0) if not layer is Provider else null
	ui._select(6)
	var before := plan.valley.revision
	var field := plan.valley.field
	ui._reroll()
	_check(plan.valley.revision == before + 1 and plan.valley.field == field
			and layer == current_scene.opening.layer, "publish one survey on the existing terrain and layer")
	_landmarks(current_scene, plan, false)
	_check(not is_instance_valid(previous), "retire previous emitters")
	var accepted := plan.draft()
	if layer is Provider:
		layer.refuse = true
		ui._reroll()
		_check(plan.draft() == accepted and layer.builds == 2 and "rejected" in ui._status.text, "restore after refusal")
		layer.refuse = false
	_check(ui._trial_button == null, "no selected-site trial in PCG")
	var target: Vector3 = plan.valley.mainland.cave.frame * current_scene.Laboratory.VESSEL
	ui.start_play()
	await scene_changed
	for i in 2:
		_landmarks(current_scene, current_scene.pcg_plan, true)
		var start: Vector3 = current_scene.course.player_state.checkpoint
		_check(current_scene.trial_region == -1 and Vector2(start.x - target.x, start.z - target.z).length() < 0.1, "selected region keeps vessel start")
		_check(not current_scene.opening.responded and current_scene.pcg_plan.draft() == accepted, "opening state")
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
	for button: Button in ui.find_children("*", "Button", true, false):
		_check(not button.pressed.is_connected(ui._toggle_mainland), "no world switch in PCG")
	_check(current_scene.valley_region.places.size() == 6 and current_scene.opening.layer != null,
			"mainland and old valley in the same preview")
	_mileposts(current_scene.valley_region, current_scene.pcg_plan.valley.routes.posts, false)
	unload_current_scene()
	for i in 4:
		await process_frame
	print("PASS_MAINLAND_EDITOR=", passed)
	quit(0 if passed else 1)
