extends Camera3D

@export var target_path: NodePath
@export var offset := Vector3(0, 3.2, 5.5)
@export var smooth := 8.0

var _target: Node3D

func _ready() -> void:
	_target = get_node_or_null(target_path) as Node3D

func _physics_process(delta: float) -> void:
	if _target == null:
		return
	var c: Vector3 = _target.body_center()
	var goal := c + offset
	global_position = global_position.lerp(goal, 1.0 - exp(-smooth * delta))
	look_at(c, Vector3.UP)
