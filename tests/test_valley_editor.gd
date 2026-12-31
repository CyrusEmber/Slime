extends SceneTree

signal bed_checked(matches: bool)

const Entry := preload("res://scenes/play_test.tscn")
const Plan := preload("res://scripts/pcg/valley_plan.gd")
const Ground := preload("res://scripts/pcg/valley_ground.gd")
const Rules := preload("res://scripts/gen/poi_regions.gd")

var _passed := true


func _world() -> Node3D:
	return current_scene.get_node("Islet")


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error("Valley editor: " + label)
		_passed = false


func _run() -> void:
	seed(2485)
	root.size = Vector2i(1280, 720)
	change_scene_to_packed(Entry)
	await scene_changed
	var key := InputEventKey.new()
	key.keycode = KEY_F7
	key.pressed = true
	_world()._unhandled_input(key)
	await scene_changed
	var island := _world()
	var ui = island._poi_editor
	var plan: Rules = ui.plan
	var world := plan.valley
	var region = island.valley_region
	print("VALLEY cover=", region.cover.counts, " habitats=", region.cover.habitats)
	_check(ui.visible and ui._map.visible and region != null, "full atlas on entry")
	var toggle := ui.find_child("WildlifeToggle", true, false) as CheckButton
	var ranges: Array = region.wildlife.survey.groups
	_check(not toggle.button_pressed and not region.wildlife.is_physics_processing(), "static preview")
	toggle.button_pressed = true
	_check(ui._animal_list.get_child_count() == ranges.size() and not ranges.is_empty(), "wildlife rows")
	var language := TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	await process_frame
	_check("Hen" in ui._animal_list.get_child(0).text, "animal names in English")
	TranslationServer.set_locale("zh_CN")
	await process_frame
	_check("花母鸡" in ui._animal_list.get_child(0).text, "animal names in Chinese")
	ui._animal_list.get_child(0).pressed.emit()
	_check(ui._map.center == ranges[0].at and not ui._map.visible, "focus habitat")
	toggle.button_pressed = false
	_check(not ui._animal_list.visible, "hide wildlife layer")
	TranslationServer.set_locale(language)
	ui._view(Plan.BOUNDS.get_center(), ui._map.FIT)
	var roofs: Array[AABB] = region.weather_cover.duplicate()
	_check(not region._bridge_cover.is_empty() and roofs.size() > region._bridge_cover.size(),
			"bridge shelters and villages both cast rain shadows")
	for roof in roofs:
		_check(not island.weather.surfaces.exposure.exposed(roof.get_center() - Vector3.UP), "remote roof shadow")
	_check(region.cover.habitats.size() == Plan.Field.HABITATS.size(), "all habitats dressed")
	_check(region.places[7].has_node("Trees"), "shared village trees")
	_grove(island, plan)
	_check(region.find_children("Waypost_*", "Node3D", false, false).size() == world.routes.posts.size(),
			"one sign per planned stop")
	_check(region.find_children("*", "CollisionShape3D", true, false).is_empty(), "inspection has no new rigid bodies")
	var original := Plan.BOUNDS.get_center()
	for resolution in [Vector2i(1280, 720), Vector2i(3840, 2160), Vector2i(1920, 1080)]:
		root.size = resolution
		await process_frame
		ui._layout()
		_check(Vector2i(ui.size) == resolution, "editor size %s" % resolution)
		_check(ui._panel.get_global_rect().end.x <= resolution.x - 18,
				"editor retains the right margin %s" % resolution)
		_check(ui._world(ui._pixel(original)).distance_to(original) < 0.001, "atlas projection %s" % resolution)
		var corner: Vector2 = ui._pixel(Plan.BOUNDS.end)
		_check(corner.x <= ui._panel.position.x and corner.y <= ui.size.y, "map fits beside controls %s" % resolution)
	await _road_edit(island, ui)
	ui._select(6)
	var focus: Vector2 = world.sites[0].at
	var cursor: Vector2 = ui._pixel(focus)
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	wheel.position = cursor
	for i in 7:
		ui._navigate(wheel)
	_check(ui._world(cursor).distance_to(focus) < 0.003 and not ui._map.visible, "zoom around pointer into 3D")
	var summit := Vector2(-175, 104)
	ui._view(summit, 22)
	var eye: Camera3D = island.camera
	var top := Vector3(summit.x, world.field.height(summit), summit.y)
	_check(eye.position.y > top.y + 12 and eye.unproject_position(top).distance_to(ui._pixel(summit)) < 0.01,
			"summit remains under the cursor at maximum zoom")
	ui.toggle()
	_check(eye.projection == Camera3D.PROJECTION_PERSPECTIVE, "restore the inspection lens")
	ui.toggle()
	ui._view(focus, 82)
	var ground := region.find_children("Ground_*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var mill_id: int = region.places[7].get_instance_id()
	var kiln_id: int = region.places[9].get_instance_id()
	ui.handle_key(KEY_N)
	_check(region.places[7].get_instance_id() != mill_id and region.places[9].get_instance_id() == kiln_id,
			"only the active detail batch is rebuilt")
	_check(is_instance_valid(ground), "detail change keeps the ground mesh")
	var mill := plan.regions[6]
	plan.lock(mill)
	var roll: int = plan.results[7].seed
	plan.world_seed += 1
	ui._refresh()
	ui.handle_key(KEY_N)
	_check(plan.results[7].seed == roll, "locked work survives a seed change")
	plan.lock(mill)
	ui._reshape = true
	var zone := Rect2(-171, 151, 71, 75)
	var distant: Node = region.get_node("Cell_1_3/Ground_64_96")
	var woodlot: Node = region.get_node("Cell_1_3/Cover")
	var unchanged: int = region.places[9].get_instance_id()
	var started := Time.get_ticks_usec()
	ui._finish(ui._pixel(zone.position), ui._pixel(zone.end))
	print("VALLEY redraw_ms=", (Time.get_ticks_usec() - started) * 0.001)
	_check(ui.selected == 6 and Rules.center_of(mill).distance_to(zone.get_center()) < 0.001,
			"redraw a remote region")
	_check(region.places.size() == 6 and world.routes.access.has(7), "changed site still served")
	_check(is_instance_valid(distant) and is_instance_valid(woodlot) and region.places[9].get_instance_id() == unchanged,
			"a new road does not rebuild distant ground, woodland and unchanged villages")
	_check(region.places[7].position == world.sites[0].origin, "relocate the selected site")
	_check(region.find_children("Waypost_*", "Node3D", false, false).size() == world.routes.posts.size()
			and region.find_children("Spring", "Node3D", false, false).size() == 1,
			"replace guideposts and pier with the new roads")
	mill.mode = "chance"
	mill.chance = 100
	ui._refresh()
	var slider: HSlider = ui._fields.find_children("*", "HSlider", true, false)[0]
	slider.grab_focus()
	for chance in [0, 100]:
		slider.value = chance
		await process_frame
		var trial_visible := false
		for button in ui._fields.find_children("*", "Button", true, false):
			if button.text == "在此试玩":
				trial_visible = button.is_visible_in_tree()
		_check(world.routes.access.has(7) == (chance == 100) and trial_visible == (chance == 100),
				"trial follows the selected site's roll at %d percent" % chance)
		_check(is_instance_valid(slider) and slider.has_focus(), "keep the live slider focused")
	ui._select(8)
	var trial: Vector2 = world.routes.access[9]
	var trial_center := trial + Vector2(2.5, -3.75)
	ui._view(trial_center, 79.0)
	var game := plan.draft()
	print("VALLEY trial")
	ui._trial()
	await scene_changed
	_check(_world().playable and _world().trial_region == 9, "trial starts at pottery")
	var point: Vector3 = _world().course.player_state.checkpoint
	_check(Vector2(point.x, point.z).distance_to(trial) < 0.01, "trial starts on the dry entrance")
	print("VALLEY restart")
	_world()._restart()
	await scene_changed
	_check(_world().trial_region == 9 and _world().course.player_state.checkpoint == point,
			"restart keeps the trial location")
	var menu := _world().course.get_node("SlimePhysics") as CanvasLayer
	var regions := menu.find_child("RegionEditor", true, false) as Button
	if not regions:
		push_error("Missing region editor in GM")
		quit(1)
		return
	_check(not regions.is_visible_in_tree(), "GM entry hidden during play")
	for button: Button in _world().find_children("*", "Button", true, false):
		_check(button.text != "{key.region_editor}   区域编辑" or button == regions, "no standalone region editor button")
	var gm_key := InputEventKey.new()
	gm_key.keycode = KEY_F3
	gm_key.pressed = true
	menu._input(gm_key)
	await process_frame
	_check(regions.is_visible_in_tree(), "region editor visible in GM")
	print("VALLEY return to editor")
	regions.pressed.emit()
	_check(not regions.is_visible_in_tree() and not paused, "GM closes before returning to editor")
	await scene_changed
	var editor = _world()._poi_editor
	_check(editor.visible and editor.plan.draft() == game and editor.plan == plan, "return with edits")
	_check(editor.selected == 8 and editor._map.center == trial_center and editor._map.span == 79.0
			and not editor._map.visible, "return to the local view after trial and restart")
	editor._select(10)
	var port_center := Vector2(-278, 322)
	editor._view(port_center, 185)
	print("VALLEY gate play")
	_world()._unhandled_input(key)
	await scene_changed
	_check(_world().playable and _world().trial_region == -1
			and _world().course.player_state.checkpoint.distance_to(point) > 100.0,
			"ordinary play still uses the gate after a local trial")
	_world()._unhandled_input(key)
	await scene_changed
	editor = _world()._poi_editor
	_check(editor.visible and editor.selected == 10 and editor._map.center == port_center
			and editor._map.span == 185.0 and editor._map.visible and editor.plan.draft() == game,
			"restore atlas, zoom and selection after ordinary F7 play without changing the draft")
	var reload_bed := _world().has_node("Water/Sea")
	print("VALLEY reload legacy and default")
	editor._load_plan("res://tests/poi_regions.json", "")
	if reload_bed:
		_check(editor.plan == plan and plan.draft() == game, "keep outgoing rolls until the scene switch")
		await scene_changed
		editor = _world()._poi_editor
	_check(not _world().has_node("Valley") and not editor._map.visible, "legacy draft removes the overlay and valley")
	_check(not editor.find_child("TerrainSeed", true, false), "legacy draft keeps the original seed controls")
	_check(_world().weather.surfaces.exposure._pages.is_empty(), "remove all remote rain shadows")
	if reload_bed:
		_check(_world().get_node("Water/Sea").valley_bed.is_empty(), "drop the old river bed")
	editor._load_plan(Rules.WORLD, "")
	if reload_bed:
		_check(editor.plan.valley == null, "finish drawing the old island before the valley load")
		await scene_changed
		editor = _world()._poi_editor
		_check(_world().get_node("Water/Sea").valley_bed.side == Plan.Field.SIDE, "restore the valley bed")
	_check(_world().has_node("Valley") and editor._map.visible and _world().valley_region.places.size() == 6,
			"restore default without duplicate nodes")
	print("VALLEY terrain")
	await _terrain(editor)
	print("VALLEY lock")
	await _lock_trial(_world()._poi_editor)
	unload_current_scene()
	for tick in 6:
		await process_frame
	print("PASS_VALLEY_EDITOR=", _passed)
	quit(0 if _passed else 1)


## Enter through the same F7 control as a player. The lock was the only
## site where the road stopped on a downhill bank instead of a flat yard.
func _grove(island: Node3D, plan: Rules) -> void:
	var field := plan.valley.field
	var at := Vector2.ZERO
	for i in field.heights.size():
		var point := Plan.Field.ORIGIN + Vector2(i % Plan.Field.SIDE, i / Plan.Field.SIDE) * Plan.Field.PITCH
		if field.height(point) > field.water_level + 1.0 and not plan.masked(point):
			at = point
			break
	var zone := Rules.region(47, Rect2(at - Vector2.ONE * 3.0, Vector2.ONE * 6.0))
	plan.regions.append(zone)
	island.inspection_props.preview_regions(plan)
	var count := 0
	for sample in plan.samples:
		if sample.zone == zone.id:
			_check(sample.asset != "palm", "dry mainland grove species")
			if sample.asset in ["oak", "pine"]:
				count += 1
	_check(count > 0 and island.has_node("RegionPOI/NaturalPOI/Trees"), "F7 grove renders recipe trees")
	plan.regions.pop_back()
	island.inspection_props.preview_regions(plan)


func _lock_trial(editor: Control) -> void:
	if not editor.plan.valley.routes.access.has(12):
		_check(false, "missing lock trial")
		return
	editor._select(11)
	var at: Vector2 = editor.plan.valley.routes.access[12]
	editor._trial()
	await scene_changed
	var state: Node3D = _world().course.player_state
	var body: Node3D = state.body
	var checkpoint: Vector3 = state.checkpoint
	_check(_world().trial_region == 12 and Vector2(checkpoint.x, checkpoint.z).distance_to(at) < 0.01,
			"start on the lock road")
	for tick in 180:
		await physics_frame
	var p: Vector3 = state.body.body_center()
	var drift := at.distance_to(Vector2(p.x, p.z))
	print("VALLEY lock_drift_m=", drift)
	_check(is_instance_valid(body) and body == state.body and drift < 0.03
			and p.y > _world().height_at(p.x, p.z) and p.y < checkpoint.y,
			"settle on the dry lock bank without sliding or respawning")


## Removing the old lock changes roads far beyond its building lot, including
## flat tiles whose height and normals never change.
func _road_edit(island: Node3D, ui: Control) -> void:
	var field: Plan.Field = ui.plan.valley.field
	var lock: Dictionary = ui.plan.regions[11]
	var at: Vector2 = ui.plan.valley.routes.access[lock.id]
	var edge := Plan.Field.nearest(at + Vector2.DOWN * Plan.Field.PITCH)
	var pad := field.heights[edge]
	_check(pad != field.natural[edge], "graded lock arrival")
	var track := field.track.duplicate()
	var ground := {}
	for tile: MeshInstance3D in island.valley_region.find_children("Ground_*", "MeshInstance3D", true, false):
		var start := Vector2(tile.global_position.x, tile.global_position.z) - Vector2.ONE * (Ground.SIZE * 0.5)
		ground[Plan.Field.nearest(start)] = tile
	var mode: String = lock.mode
	var chance: int = lock.chance
	lock.mode = "chance"
	lock.chance = 0
	ui._refresh()
	var changed := 0
	var stale := 0
	for start: int in ground:
		for row in Ground.ROW:
			var i := start + row * Plan.Field.SIDE
			if track.slice(i, i + Ground.ROW) != field.track.slice(i, i + Ground.ROW):
				changed += 1
				if is_instance_valid(ground[start]):
					stale += 1
				break
	print("VALLEY road_tiles=", changed, " stale=", stale)
	_check(changed > 0 and stale == 0, "refresh every tile with a changed road")
	_check(field.heights[edge] == field.natural[edge] and field.beds[edge].x == field.natural[edge],
			"restore natural bank and bed without the lock")
	await _bed(island, field)
	lock.mode = mode
	lock.chance = chance
	ui._refresh()
	_check(track == field.track, "restore original roads")
	_check(field.heights[edge] == pad and field.beds[edge].x == pad, "restore the dry landing with the lock")
	await _bed(island, field)


func _bed(island: Node3D, field: Plan.Field) -> void:
	if not RenderingServer.get_rendering_device():
		return
	var sim: RefCounted = island.get_node("Water/Sea").crest_preview._sim
	await RenderingServer.frame_post_draw
	var expected := field.beds.to_byte_array()
	RenderingServer.call_on_render_thread(func():
		var rd := RenderingServer.get_rendering_device()
		var actual := rd.buffer_get_data(sim._buffers[5], sim._bed_offset * 16, expected.size())
		bed_checked.emit.call_deferred(actual == expected))
	var matches: bool = await bed_checked
	_check(matches, "live Crest storage matches the edited terrain")


func _terrain(editor: Control) -> void:
	var old: Rules = editor.plan
	old.lock(old.regions[10])
	old.reroll(old.regions[6])
	editor._refresh()
	editor._select(10)
	var center := Vector2(-278, 365)
	editor._view(center, 72)
	await process_frame
	var field := editor.find_child("TerrainSeed", true, false) as LineEdit
	_check(field and field.text == str(old.valley.terrain_seed), "display independent terrain seed")
	if not field:
		return
	var apply: Button
	var roll: Button
	for button: Button in editor._fields.find_children("*", "Button", true, false):
		if button.text == "重建地形":
			apply = button
		elif button.text == "换种子":
			roll = button
	if not apply or not roll:
		_check(false, "separate controls for geography and regional rolls")
		return
	_check(editor._panel.get_global_rect().encloses(apply.get_global_rect()), "seed controls fit in the panel")
	var before := old.draft()
	for invalid in ["", "-1", "12.5", "2147483648", "234567890123", field.text]:
		field.text = invalid
		apply.pressed.emit()
		_check(not _world().restart_pending and editor.plan == old and old.draft() == before,
				"invalid or unchanged seed leaves the draft alone")
	field.grab_focus()
	field.select_all()
	for digit in "76":
		var stroke := InputEventKey.new()
		stroke.pressed = true
		stroke.keycode = digit.unicode_at(0)
		stroke.unicode = stroke.keycode
		root.push_input(stroke)
		stroke.pressed = false
		root.push_input(stroke)
	_check(field.text == "76" and editor.visible, "typing replaces the selected seed without moving the camera")
	apply.pressed.emit()
	_check(_world().restart_pending and editor.plan == old and old.draft() == before,
			"keep the old seed and bed together while changing terrain")
	if not _world().restart_pending:
		return
	await scene_changed
	editor = _world()._poi_editor
	var next: Rules = editor.plan
	var expected := before.duplicate(true)
	expected.valley.terrain_seed = 76
	_check(next.draft() == expected and next.valley.field != old.valley.field
			and next.valley.field.natural != old.valley.field.natural, "new land under unchanged authored regions")
	_check(editor.visible and editor.selected == 10 and editor._map.center == center and editor._map.span == 72.0,
			"keep the selected port and camera extent")
	if _world().has_node("Water/Sea"):
		_check(_world().get_node("Water/Sea").valley_bed.pixels == next.valley.field.beds,
				"simulation references the new harbour bed")
	var geography := next.valley.field
	var locked: int = next.results[11].seed
	for button: Button in editor._fields.find_children("*", "Button", true, false):
		if button.text == "换种子":
			button.pressed.emit()
			break
	_check(next.world_seed == old.world_seed + 1 and next.results[11].seed == locked
			and next.valley.field == geography and not _world().restart_pending,
			"regional rolls preserve terrain and locks")
