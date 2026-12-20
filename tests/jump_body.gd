extends RefCounted

## Exercise the same XPBD water form as the game on the fixture's existing floor.
static func spawn(room: Node, at: Vector3) -> SoftBody3D:
	var water := preload("res://scripts/slime_forms/water.gd").new()
	var profile := preload("res://scripts/slime_forms/profile.gd").load_form("water")
	water.setup(profile, at, Vector3.ZERO, 1.0, {})
	room.add_child(water)
	return water.get_node("Slime")
