shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

#include "res://assets/shaders/fire_contact.gdshaderinc"
uniform sampler3D mist_noise : repeat_enable, filter_linear;
varying float age;
varying vec3 seed;

void vertex() {
	age = INSTANCE_CUSTOM.y;
	vec3 center = MODEL_MATRIX[3].xyz;
	seed = center * 0.7;
	center.y = mix(slime_surface(center.xz), center.y, smoothstep(0.0, 0.54, age));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], vec4(center, 1.0));
}

void fragment() {
	if (!air_capture(CAMERA_VISIBLE_LAYERS) && submerged_view(SCREEN_UV, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX)) { discard; }
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float noise = textureLod(mist_noise, vec3(p * 0.32, age * 0.37) + seed, 0.0).r;
	float steam = smoothstep(0.06, 0.23, age) * (1.0 - smoothstep(0.28, 1.0, age));
	float wisp = 1.0 - smoothstep(0.12, 1.0, r / (0.23 + age * 0.85) + (noise - 0.5) * 0.82);
	// A small bright bubble opens at the waterline before the vapour expands.
	float bubble = (1.0 - smoothstep(0.06, 0.12, age)) * exp(-abs(r - 0.052 - age * 0.32) * 54.0);
	ALBEDO = vec3(1.12, 1.04, 0.93) + bubble * 0.75;
	ALPHA = 0.15 * steam * wisp + 0.58 * bubble;
}
