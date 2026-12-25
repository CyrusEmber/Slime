extends "res://tests/test_kingdom_depths.gd"

const Surface := preload("res://scripts/gen/kingdom_surface.gd")


## Use only movement input from the gate. The parent checks body identity.
func _trip() -> bool:
	if not _ramp_clear(Vector3(-2.24, 0.065, 2.64), Vector3(-2.24, 2.456, -4.36), "West"):
		return false
	if not _ramp_clear(Surface.CRYPT_BASE, Surface.CRYPT_KNEE, "Crystal landing") \
			or not _ramp_clear(Surface.CRYPT_KNEE, Surface.CRYPT_CREST, "Abbey descent"):
		return false
	for p in [Vector2(0, 3.4), Vector2(-2.24, 3.4), Vector2(-2.24, -6.65),
			Vector2(-12.88, -6.65), Vector2(-12.88, -15), Vector2(-11.26, -15)]:
		if not await _walk(p, 900):
			return false
	if _position().y < 2.45:
		return false
	if not await _walk(Vector2(-11.26, 0.91), 900) or _position().y > -2.0:
		return false
	for p in [Vector2(-11.26, -15), Vector2(-12.88, -15), Vector2(-12.88, -6.65)]:
		if not await _walk(p, 1100):
			return false
	return _position().y > 2.45


## Check the full approach, including the stall posts and the forecourt lip.
func _ramp_clear(low: Vector3, high: Vector3, label: String) -> bool:
	var foot := city.to_global(low)
	var crest := city.to_global(high)
	var frame := Basis.looking_at(crest - foot)
	var box := BoxShape3D.new()
	box.size = Vector3(1.0, 0.9, foot.distance_to(crest))
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.transform = Transform3D(frame, foot.lerp(crest, 0.5) + frame.y * 0.55)
	query.collision_mask = PhysicsLayers.WORLD
	if not city.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
		push_error(label + " ramp has an obstruction above its walking surface")
		return false
	return true
