extends SceneTree

## Evaluate the production blade function for grounded, lifted and clear samples.
func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var field := preload("res://scripts/environment/surface_contacts.gd").new()
	field.stamp(Vector3(1.0, 0.2, 1.0), 0.4, 0.0)
	field.stamp(Vector3(2.0, 0.0, 1.0), 0.4)
	field.stamp(Vector3(2.0, 0.8, 1.0), 0.4, 0.0)
	field.stamp(Vector3(3.0, 0.8, 1.0), 0.4, 0.0)
	var material := ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = """
shader_type canvas_item;
#include "res://assets/shaders/environment/grass_contact.gdshaderinc"
void fragment() {
	float x = 1.05 + floor(UV.x * 4.0);
	vec3 root = vec3(x, 0.0, 1.0);
	vec3 low = bend_grass(root, vec3(0.0, 0.1, 0.0));
	vec3 tip = bend_grass(root, vec3(0.0, 0.5, 0.0));
	COLOR = vec4(float(low.y < 0.099), float(tip.x > 0.01 && tip.y < 0.49),
			float(tip.y > 0.49 && abs(tip.x) < 0.001), 1.0);
}
"""
	material.set_shader_parameter("grass_feet", ImageTexture.create_from_image(field.field))
	material.set_shader_parameter("grass_feet_area", Vector3(0, 0, 1.0 / field.WIDTH))
	field.free()
	RenderingServer.global_shader_parameter_set("grass_contact", Vector4(4, 0.2, 1, 0.3))
	var probe := ColorRect.new()
	probe.material = material
	probe.size = Vector2(128, 32)
	root.add_child(probe)
	for i in 3:
		await RenderingServer.frame_post_draw
	var result := root.get_texture().get_image()
	var expected := [Color.GREEN, Color.YELLOW, Color.BLUE, Color.GREEN]
	var passed := true
	for i in expected.size():
		var sample := result.get_pixel(16 + i * 32, 16)
		var ok := sample.is_equal_approx(expected[i])
		print("PASS_grass_height_", i, "=", ok, " ", sample)
		passed = passed and ok
	quit(0 if passed else 1)
