extends SceneTree
## Exercise the sand material's sampler on a moving oblique edge at 16 pixels per cell.
const CELLS := 32
const ZOOM := 16
const SIZE := CELLS * ZOOM


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(SIZE, SIZE)
	root.add_child(view)
	var patch := ColorRect.new()
	patch.size = view.size
	var material := ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = """shader_type canvas_item;
render_mode unshaded;
#include "res://assets/shaders/environment/swash.gdshaderinc"
void fragment() {
	COLOR = vec4(vec3(swash_trail(UV)), 1.0);
}"""
	patch.material = material
	view.add_child(patch)
	var ok := true
	for slope in [0.35, 0.68, -0.81]:
		for shift in [0.0, 0.25, 0.5, 0.75]:
			var mask := Image.create_empty(CELLS, CELLS, false, Image.FORMAT_RF)
			for y in CELLS:
				for x in CELLS:
					var depth: float = y + 0.5 - CELLS * 0.5 - slope * (x + 0.5 - CELLS * 0.5) - shift
					mask.set_pixel(x, y, Color(smoothstep(-0.25, 0.25, depth), 0, 0))
			var history := Texture2DArray.new()
			if history.create_from_images([Image.create_empty(CELLS, CELLS, false, Image.FORMAT_RF), mask]) != OK:
				quit(1)
				return
			material.set_shader_parameter("swash_history", history)
			view.render_target_update_mode = SubViewport.UPDATE_ONCE
			await RenderingServer.frame_post_draw
			if not _check_edge(view.get_texture().get_image(), slope, shift):
				ok = false
	print("PASS_wet_sand=", ok)
	quit(int(not ok))


func _crossing(image: Image, x: int, threshold: float) -> float:
	for y in range(1, SIZE):
		var high := image.get_pixel(x, y).r
		if high >= threshold:
			var low := image.get_pixel(x, y - 1).r
			return (y - 0.5 + inverse_lerp(low, high, threshold)) / ZOOM
	return INF


func _check_edge(image: Image, slope: float, shift: float) -> bool:
	var heights := PackedFloat32Array()
	var width := 0.0
	var bias := 0.0
	var curvature := 0.0
	var half_step := ZOOM / 2
	for x in range(4 * ZOOM, SIZE - 4 * ZOOM, half_step):
		if image.get_pixel(x, 0).r > 0.01 or image.get_pixel(x, SIZE - 1).r < 0.99:
			push_error("Dry or wet endpoint lost")
			return false
		var h := _crossing(image, x, 0.5)
		var span := _crossing(image, x, 0.9) - _crossing(image, x, 0.1)
		width = maxf(width, span / sqrt(1.0 + slope * slope))
		bias += h - (CELLS * 0.5 + slope * ((x + 0.5) / ZOOM - CELLS * 0.5) + shift)
		heights.append(h)
	for i in range(1, heights.size() - 1):
		curvature += pow(heights[i - 1] - 2.0 * heights[i] + heights[i + 1], 2)
	var rms := sqrt(curvature / (heights.size() - 2))
	bias /= heights.size()
	print("SWASH slope=", slope, " phase=", shift, " bend=", rms, " width=", width, " bias=", bias)
	if not is_finite(rms) or rms > 0.06 or width > 3.0 or absf(bias) > 0.15:
		push_error("Wet edge exceeds bend, width or position limits")
		return false
	return true
