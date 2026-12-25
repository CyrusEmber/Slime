extends Label3D

const Resources := preload("res://scripts/slime_forms/resources.gd")
const Mill := preload("res://scripts/pcg/valley_mill.gd")
const Craft := preload("res://scripts/pcg/valley_craft.gd")

var bag: Resources


func _ready() -> void:
	billboard = BaseMaterial3D.BILLBOARD_ENABLED
	font_size = 48
	outline_size = 13
	pixel_size = 0.0035
	hide()


func _exit_tree() -> void:
	if is_instance_valid(bag):
		bag.in_settlement = false


func _physics_process(_delta: float) -> void:
	hide()
	bag.in_settlement = false
	if not is_instance_valid(bag.player.body):
		return
	var at: Vector3 = bag.player.body.body_center()
	var point := Vector2(at.x, at.z)
	var region := get_parent()
	for site in region.world.sites:
		if site.bounds.has_point(point) or (site.has("pier") and site.pier.has_point(point)):
			bag.in_settlement = true
			bag.visited["valley/%s" % site.id] = true
			_check_site(region.places[site.id], at)
			return


func _key(action: StringName, at: Vector3) -> void:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			var code: Key = event.physical_keycode if event.physical_keycode else event.keycode
			text = "Space" if code == KEY_SPACE else OS.get_keycode_string(code)
			global_position = at
			show()
			return


func _check_site(host: Node3D, at: Vector3) -> void:
	var item := bag.reachable_pickup()
	if item:
		_key(&"cargo_collect", item.global_position + Vector3.UP * (item.radius + 0.24))
		return
	var mill := host.get_node_or_null("Threshing") as Mill
	var craft := host.get_node_or_null("Workshop") as Craft
	if mill or (craft and craft.kind == "pottery"):
		var ingredient := "oats" if mill else "clay"
		if bag.carried.is_empty() or bag.carried.back().kind != ingredient:
			return
		var point := mill.to_global(Mill.STONE) if mill else craft.global_position
		if point.distance_squared_to(at) > 6.25:
			return
		var shot := bag.release_preview()
		if shot.is_empty():
			return
		if mill and mill.accepts_oats(shot.at, shot.velocity):
			_key(&"cargo_release", point + Vector3.UP * 0.72)
		elif craft and craft.accepts_clay(shot.at, shot.velocity):
			_key(&"cargo_release", craft.to_global(Vector3(0, 1.05, 0.43)))
		return
	if not craft or craft.spent or not bag.player.body.body_is_grounded():
		return
	var p := craft.to_local(at)
	if craft.kind == "mine" and craft.progress == 0 and Vector2(p.x, p.z).length() <= 0.73 and absf(p.y) < 1:
		_key(&"jump", craft.global_position + Vector3.UP * 1.34)
	elif craft.kind == "harbour" and craft.progress > 0 and absf(p.x) < 0.35:
		var camera := get_viewport().get_camera_3d()
		if camera and -camera.global_basis.z.dot(craft.global_basis.x) > 0.85:
			_key(&"move_back", craft.global_position + Vector3.UP * 1.34)
