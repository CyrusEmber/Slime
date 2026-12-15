extends SceneTree

const Player := preload("res://scripts/slime_forms/player.gd")
const Bag := preload("res://scripts/slime_forms/resources.gd")
const Hud := preload("res://scripts/slime_forms/inventory_hud.gd")

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var player := Player.new()
	root.add_child(player)
	if not player.setup(["water", "ice", "fire", "stone"], {}, {"support_clearance_m": 0.01}):
		quit(1)
		return
	var start := Vector3.UP * 10.0
	player.spawn("water", start)
	var bag := Bag.new()
	root.add_child(bag)
	bag.setup(player, {})
	var hud := Hud.new()
	hud.setup(player, bag, null)
	root.add_child(hud)
	await physics_frame
	await physics_frame
	for i in 2:
		_check(bag.collect_item(bag.add_item("water", start)), "pickup")
	_check(is_equal_approx(player.body.loaded_buoyancy_density(), 1.08), "loaded_water")
	_check(bag.release_last() and bag.release_last(), "release")
	_check(is_equal_approx(player.body.loaded_buoyancy_density(), 0.9), "empty_water")
	for i in 7:
		_check(bag.collect_item(bag.add_item("water", start)), "fill")
	var ids: Array = bag.inventory_summary().ids
	player.spawn("ice", start)
	_check(bag.inventory_summary().ids == ids and bag.carry_slot_limit() == 6, "overflow_kept")
	_check(is_equal_approx(player.body.loaded_buoyancy_density(), 1.62), "loaded_ice")
	var extra := bag.add_item("water", start)
	_check(not bag.collect_item(extra) and not hud._slots[6]._locked, "overflow_accessible")
	_check(bag.consume_carried("water", 1) and not bag.collect_item(extra), "full")
	_check(bag.consume_carried("water", 1) and bag.collect_item(extra), "space_available")
	_check(hud._slots[6]._locked and hud._slots[7]._locked, "locked_slots")
	_check(bag.consume_carried("water", 6), "unload")
	_check(is_equal_approx(player.body.loaded_buoyancy_density(), 0.92), "empty_ice")
	for id: String in ["water", "stone", "fire", "ice"]:
		player.spawn(id, start)
		await physics_frame
		_check(hud._slots[0]._panel.bg_color == player.profiles[id].inventory_color, "color_" + id)
		if "--capture-bag" in OS.get_cmdline_user_args():
			hud._set_inventory_open(true)
			await RenderingServer.frame_post_draw
			var path := "res://screenshots/form_bag_" + id + ".png"
			_check(root.get_texture().get_image().save_png(path) == OK, "capture")
			hud._set_inventory_open(false)
	print("PASS_form_inventory=", not _failed)
	quit(1 if _failed else 0)


func _check(ok: bool, label: String) -> void:
	if not ok:
		print("PASS_", label, "=false")
		_failed = true
