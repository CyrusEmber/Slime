extends "res://tests/test_kingdom_depths.gd"

## Use only movement input from the gate. The parent checks body identity.
func _trip() -> bool:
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
