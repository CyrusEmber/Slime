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
	vec3 cam_w = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	// Above the surface the water shader already absorbs along its own path
	// length; running this pass too would count the same water twice.
	if (cam_w.y >= water_level) {
		discard;
	}

	float raw_depth = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw_depth, 1.0);
	view.xyz /= view.w;
	vec3 world = (INV_VIEW_MATRIX * vec4(view.xyz, 1.0)).xyz;

	float L = underwater_path_length(cam_w, world, water_level);
	vec3 k = absorption_ratio * (2.3 / clarity_m);
	vec3 T = exp(-k * L);
	vec3 scene = texture(screen_tex, SCREEN_UV).rgb;
	vec3 col = mix(scene * T, deep_tint.rgb, 1.0 - T);
	col = mix(col, fog_tint.rgb, 1.0 - exp(-underwater_fog_density * L));

	ALBEDO = col;
	ALPHA = 1.0;
}
