extends RefCounted

## Called by Resources before sampling moving pickups. No independent clock.
static func step(bag: Node3D) -> void:
	var player: Node3D = bag.player
	var at_station: bool = player.station != null and player.station.menu.visible
	if player.controlled_resident:
		if player.control_tick != Engine.get_physics_frames() and Input.is_action_just_pressed("cargo_release"):
			bag.outing.unload()
	elif player.accepts_actions() and Input.is_action_just_pressed("cargo_collect"):
		if player.station and player.station.interact():
			at_station = true
		elif not bag.get_tree().has_group(&"open_game_menu"):
			if bag.colony and bag.colony.preview:
				bag.colony._use_core()
			elif _interact_nearby(bag):
				bag.pickup_hint.confirm()
	if not at_station and player.accepts_actions():
		if Input.is_action_just_pressed("cargo_release") and not bag.carried.is_empty():
			bag.release_last()
		if Input.is_action_just_pressed("cargo_eat"):
			bag.eat_resource()


static func _interact_nearby(bag: Node3D) -> bool:
	# Only pickups animate the pickup key.
	var item: RigidBody3D = bag.reachable_pickup()
	if item:
		return bag._collect(item)
	var center: Vector3 = bag.player.body.body_center()
	if bag.colony and bag.colony.first_fire and bag.colony.first_fire.use_nearby(center):
		return false
	if is_instance_valid(bag.resonance) and bag.resonance.interact():
		return false
	var nearest: Node3D
	var distance := INF
	for kiln in bag.kilns:
		var d: float = kiln.reach_distance(center)
		if d < distance:
			nearest = kiln
			distance = d
	if bag.colony and bag.colony.garden.interact(distance):
		return false
	if nearest:
		nearest._try_fire()
	return false
