shader_type spatial;
render_mode cull_disabled, unshaded;

#include "res://assets/shaders/environment/plant_surface.gdshaderinc"
uniform sampler2D sprays : filter_linear_mipmap, repeat_disable;
varying vec2 patch_uv;

void vertex() {
	// Continuous across proxy faces. Offset opposing surfaces so the
	// shadow has gaps without tracing every card or its leaf flutter.
	patch_uv = VERTEX.xz * 1.55 + VERTEX.y * vec2(0.72, -0.38);
	VERTEX += wind_offset(MODEL_MATRIX, VERTEX, bark_weight(VERTEX.y), 0.18, 0.92);
	VERTEX += wind_offset(MODEL_MATRIX, VERTEX, 0.09, 0.85, 0.62);
}

void fragment() {
	vec2 atlas = fract(patch_uv) * vec2(0.5, 2.0 / 3.0);
	if (textureLod(sprays, atlas, 3.0).a < 0.48) { discard; }
}
