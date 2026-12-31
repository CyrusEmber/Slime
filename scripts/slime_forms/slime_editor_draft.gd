extends RefCounted

## Values edited during one station session. Preview systems own their runtime state.
var body_instance_id := 0
var body_generation := -1
var entity := 0
var original_eye_offset := Vector2.ZERO
var eye_offset := Vector2.ZERO


func begin(body: Node3D, generation: int, player_entity: int, original: Vector2) -> void:
	body_instance_id = body.get_instance_id() if is_instance_valid(body) else 0
	body_generation = generation
	entity = player_entity
	original_eye_offset = original
	eye_offset = original


func reset() -> void:
	eye_offset = original_eye_offset


func is_dirty() -> bool:
	return eye_offset != original_eye_offset
