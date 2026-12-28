shader_type spatial;
render_mode unshaded, skip_vertex_transform, cull_disabled, depth_draw_never, fog_disabled;

uniform float pulse;
uniform bool reduced_flash = false;
uniform float water_level;
#include "res://assets/shaders/environment/crest_waterline.gdshaderinc"

void vertex() {
	// Coincident left and right edge vertices carry the channel tangent.
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 ray = world - INV_VIEW_MATRIX[3].xyz;
	vec3 side = normalize(cross(ray, NORMAL) + vec3(0.00001));
	float width = max(0.24, length(ray) * 0.017) * COLOR.r;
	world += side * (2.0 * UV.x - 1.0) * width;
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
}

void fragment() {
	if (CAMERA_VISIBLE_LAYERS != 524289u && CAMERA_VISIBLE_LAYERS != 2u && crest_underwater_enabled) {
		vec4 near_view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, 1.0, 1.0);
		if (crest_submerged(near_view, INV_VIEW_MATRIX)) { discard; }
	}
	float x = abs(UV.x * 2.0 - 1.0);
	float core = 1.0 - smoothstep(0.055, 0.19, x);
	float glow = exp(-2.3 * x) * (1.0 - x);
	// Lower the radiance too. Fading a white HDR core alone can still clip after tonemapping.
	vec3 channel = reduced_flash ? vec3(0.77, 0.90, 1.12) : vec3(3.6, 4.3, 5.0);
	ALBEDO = mix(vec3(0.13, 0.33, 0.91), channel, core);
	ALPHA = sqrt(max(pulse * COLOR.g, 0.0)) * min(1.0, core + 1.42 * glow);
}
