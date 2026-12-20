shader_type spatial;
render_mode unshaded, skip_vertex_transform, cull_disabled, depth_draw_never;

#include "res://assets/shaders/noise_2d.gdshaderinc"
#include "res://assets/shaders/environment/weather_wind.gdshaderinc"
#include "res://assets/shaders/environment/crest_cascade.gdshaderinc"
uniform sampler2DArray crest_displacement : filter_linear, repeat_disable;
uniform float water_level;
#include "res://assets/shaders/environment/crest_waterline.gdshaderinc"
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform float density;
uniform float pulse;
uniform bool has_waves;
varying vec3 world;
varying flat float alpha;

void vertex() {
	vec3 center = MODEL_MATRIX[3].xyz;
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	float distance_m = length(eye - center);
	vec2 right = INV_VIEW_MATRIX[0].xz;
	right /= max(0.001, length(right));
	// A broad, flattened bank. Give it visible depth at the follow-camera pitch.
	vec3 across = vec3(right.x, 0.0, right.y);
	vec3 axis = normalize(mix(vec3(0,1,0), INV_VIEW_MATRIX[1].xyz, 0.65));
	float pitch = abs(INV_VIEW_MATRIX[2].y);
	world = center + VERTEX.x * across * INSTANCE_CUSTOM.x
			+ VERTEX.y * axis * (INSTANCE_CUSTOM.y + pitch * 1.85);
	// A bank spans several metres. Let overlapping banks fade in beyond the player.
	alpha = INSTANCE_CUSTOM.z * smoothstep(2.5, 10.0, distance_m)
			* (1.0 - smoothstep(18.0, 34.0, distance_m));
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
}

void fragment() {
	if (alpha < 0.001) { discard; }
	if (CAMERA_VISIBLE_LAYERS != 524289u && CAMERA_VISIBLE_LAYERS != 2u && crest_underwater_enabled) {
		vec4 near_view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, 1.0, 1.0);
		if (crest_submerged(near_view, INV_VIEW_MATRIX)) { discard; }
	}
	vec2 xy = UV * 2.0 - 1.0;
	float fade = 1.0 - smoothstep(0.05, 1.0, dot(xy, xy));
	if (fade <= 0.0) { discard; }
	float level = water_level;
	if (has_waves && world.y < level + 1.35) {
		level += sample_lod(crest_displacement, world.xz, cascade(world.xz)).y;
	}
	fade *= smoothstep(0.0, 0.22, world.y - level);
	float depth = textureLod(scene_depth, SCREEN_UV, 0.0).r;
	vec4 opaque = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	fade *= smoothstep(0.0, 0.65, VERTEX.z - opaque.z / max(opaque.w, 0.00001));
	vec2 uv = world.xz - weather_travel * 0.14 + world.y * vec2(1.7, 1.2);
	float patchiness = value_noise(uv * 0.69, DETAIL_HASH_SCALE)
			+ 0.31 * value_noise(uv * 2.31 - weather_travel * 0.1, DETAIL_HASH_SCALE);
	float wisp = smoothstep(0.21, 1.06, patchiness);
	ALBEDO = vec3(0.52, 0.60, 0.66) * (0.86 + wisp * 0.21 + 1.7 * pulse);
	ALPHA = density * alpha * fade * (0.05 + 0.32 * wisp);
}
