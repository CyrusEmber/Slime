extends SceneTree

const Snow := preload("res://scripts/render/snow_tracks.gd")
var passed := true


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	print("PASS_", label, "=", ok)
	passed = passed and ok


func _run() -> void:
	var snow := Snow.new()
	var ground := ShaderMaterial.new()
	ground.shader = preload("res://assets/shaders/environment/valley_ground.gdshader")
	var probe := ShaderMaterial.new()
	probe.shader = Shader.new()
	probe.shader.code = """
shader_type canvas_item;
#include "res://assets/shaders/environment/weather_snow.gdshaderinc"
uniform vec3 weather_history;
const float snow_slope = 56.0;
const float snow_retention = 1.0;
#include "res://assets/shaders/environment/snow_tracks.gdshaderinc"
void fragment() {
	vec3 p = vec3(UV.x < 0.5 ? 1.0 : 3.5, 3.0, -2.0);
	vec3 n = vec3(0.0, 1.0, 0.0);
	vec3 color = vec3(1.0);
	float rough = 0.89;
	snow_imprint(p, 1.0, 1.0, mat3(1.0), n, color, rough);
	COLOR = vec4(color, 1.0);
}
"""
	var materials: Array[ShaderMaterial] = [ground, probe]
	ground.set_shader_parameter("weather_history", Vector3(0, 1, 0))
	probe.set_shader_parameter("weather_history", Vector3.ZERO)
	snow.advance(0.1, snow.sample_materials(materials), 0.0)
	var point := Vector3(1, 3, -2)
	snow.record(point, Vector3.DOWN * 4, 0.35, Snow.Action.LAND, true, Snow.Shape.SLIME)
	probe.set_shader_parameter("weather_history", Vector3(0, 1, 0))
	snow.sample_materials(materials)
	var rect := ColorRect.new()
	rect.size = Vector2(128, 32)
	rect.material = probe
	root.add_child(rect)
	snow.record(point + Vector3.RIGHT * 3, Vector3.RIGHT * 6, 0.35, Snow.Action.POUNCE, true, Snow.Shape.SLIME)
	snow.record(point + Vector3.BACK, Vector3.BACK, 0.16, Snow.Action.STEP, false, Snow.Shape.BOOT)
	snow.record(point + Vector3.FORWARD, Vector3.FORWARD, 0.12, Snow.Action.STEP, false, Snow.Shape.HOOF)
	snow.record(point + Vector3.LEFT, Vector3.RIGHT, 0.12, Snow.Action.STEP, false, Snow.Shape.PAW)
	snow.record(point + Vector3.LEFT * 2, Vector3.RIGHT, 0.12, Snow.Action.STEP, false, Snow.Shape.TALON)
	var crossing := point + Vector3.BACK * 2
	snow.record(crossing, Vector3.DOWN * 4, 0.35, Snow.Action.LAND, true, Snow.Shape.SLIME)
	snow.record(crossing, Vector3.RIGHT, 0.16, Snow.Action.STEP, false, Snow.Shape.BOOT)
	for eye in [Vector3.ZERO, Vector3(4, 6, 2)]:
		snow.publish(root, eye, materials)
		for i in 4:
			await RenderingServer.frame_post_draw
		var area: Vector4 = ground.get_shader_parameter("snow_track_area")
		var map: Image = ground.get_shader_parameter("snow_tracks").get_image()
		var center := Vector2i((Vector2(point.x, point.z) - Vector2(area.x, area.y)) * Snow.SCALE)
		var hit := map.get_pixelv(center)
		print("MASK ", hit, " ", area, " ", map.get_used_rect())
		_check("height", absf(hit.b + area.z - point.y) < 0.04 and hit.r > 0.7)
		_check("rim", map.get_pixelv(center + Vector2i(16, 0)).g > 0.35)
		_check("dash", map.get_pixelv(center + Vector2i(90, 0)).r > 0.45)
		_check("gap", map.get_pixelv(center + Vector2i(30, 0)).a == 0.0)
		_check("boot", map.get_pixelv(center + Vector2i(0, 40)).r > 0.2)
		_check("hoof", map.get_pixelv(center - Vector2i(0, 40)).r > 0.2)
		_check("paw", map.get_pixelv(center - Vector2i(41, 0)).r > 0.2)
		_check("talon", map.get_pixelv(center - Vector2i(80, 0)).r > 0.2)
		var latest := map.get_pixelv(center + Vector2i(0, 80))
		_check("latest_boot", roundi(latest.a * 1024) == 8 and latest.r < hit.r)
		var image := root.get_texture().get_image()
		_check("no_late_print", image.get_pixel(32, 16).r > 0.99 and image.get_pixel(96, 16).r < 0.9)
	snow.advance(0.1, false, 0.0)
	snow.publish(root, Vector3.ZERO, materials)
	_check("thaw", ground.get_shader_parameter("snow_track_area") == Vector4.ZERO)
	quit(0 if passed else 1)
