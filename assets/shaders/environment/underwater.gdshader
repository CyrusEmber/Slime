shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_test_disabled, depth_draw_never, fog_disabled;

#include "res://assets/shaders/environment/water_common.gdshaderinc"

uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;

uniform float water_level = 0.0;
uniform float clarity_m = 0.885;
uniform vec3  absorption_ratio = vec3(1.0, 0.33, 0.24);
uniform vec4  deep_tint : source_color = vec4(0.043, 0.18, 0.29, 1.0);
uniform vec4  fog_tint : source_color = vec4(0.05, 0.22, 0.30, 1.0);
uniform float underwater_fog_density = 0.35;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	vec3 cam_w = INV_VIEW_MATRIX[3].xyz;
	// The surface handles absorption for cameras above water.
	if (cam_w.y >= water_level) {
		discard;
	}

	float raw_depth = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec3 view_pos = position_from_depth(SCREEN_UV, raw_depth, INV_PROJECTION_MATRIX);
	vec3 world = (INV_VIEW_MATRIX * vec4(view_pos, 1.0)).xyz;

	float L = world.y < water_level ? distance(world, cam_w) : 0.0;
	vec3 k = absorption_ratio * (2.3 / clarity_m);
	vec3 T = exp(-k * L);
	vec3 scene = texture(screen_tex, SCREEN_UV).rgb;
	vec3 col = mix(scene * T, deep_tint.rgb, 1.0 - T);
	col = mix(col, fog_tint.rgb, 1.0 - exp(-underwater_fog_density * L));

	ALBEDO = col;
	ALPHA = 1.0;
}
