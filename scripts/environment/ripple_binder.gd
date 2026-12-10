extends Node

## Keeps the ripple field centred on the water plane and feeds its texture to
## the water shader. A separate node because the field and the material live on
## different parents.

var field: Node
var water: MeshInstance3D
var material: ShaderMaterial
# Whatever the field should stay centred on. Without it the rect never moves
# and `add_source` maps world XZ against a stale origin.
var target: Node3D

func _process(_delta: float) -> void:
	if field == null or material == null:
		return
	if target != null:
		field.call("follow", Vector2(target.global_position.x, target.global_position.z))
	var texture: Texture2D = field.call("current_texture")
	if texture == null:
		return
	material.set_shader_parameter("height_field", texture)
	var field_rect: Vector4 = field.call("rect")
	material.set_shader_parameter("ripple_rect", field_rect)
