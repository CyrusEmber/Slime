shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_always, fog_disabled;

#include "res://assets/shaders/environment/water_common.gdshaderinc"

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D bed_height : hint_default_black, filter_linear, repeat_disable;
uniform sampler2D reflect_tex : filter_linear, repeat_disable;
uniform sampler2D height_field : filter_linear, repeat_disable;

uniform float water_extent = 64.0;
uniform float water_level = 0.0;
uniform float water_phase = 1.75;

uniform float clarity_m = 6.0;
uniform vec3  absorption_ratio = vec3(1.0, 0.62, 0.50);
uniform float scatter = 0.55;
uniform vec4  tint : source_color = vec4(0.12, 0.44, 0.42, 1.0);
uniform vec4  deep_tint : source_color = vec4(0.043, 0.18, 0.29, 1.0);
uniform vec4  lagoon : source_color = vec4(0.25, 0.73, 0.68, 1.0);
uniform vec4  channel : source_color = vec4(0.075, 0.46, 0.58, 1.0);
uniform vec4  offshore : source_color = vec4(0.045, 0.22, 0.40, 1.0);
uniform vec4  horizon_haze : source_color = vec4(0.62, 0.70, 0.72, 1.0);
uniform vec4  foam_color : source_color = vec4(0.99, 0.95, 0.88, 1.0);
uniform vec4  sky_reflection : source_color = vec4(0.62, 0.70, 0.72, 1.0);
uniform float reflection_strength = 1.0;
uniform float refraction_m = 0.012;
uniform float foam_width_m = 0.05;
uniform float foam_strength = 1.0;
uniform float caustic_strength = 0.55;

uniform bool  planar_enabled = false;
uniform bool  ripple_enabled = false;
uniform vec4  ripple_rect = vec4(-8.0, -8.0, 16.0, 16.0);
uniform float ripple_gain = 1.0;

uniform vec3  wave_a  = vec3(0.0);
uniform vec3  wave_a2 = vec3(0.0);
uniform vec3  wave_b  = vec3(0.0);
uniform vec3  wave_b2 = vec3(0.0);
uniform vec3  wave_c  = vec3(0.0);
uniform vec3  wave_c2 = vec3(0.0);

varying vec2 sea_xz;
varying float bed_h;
varying float wave_h;
varying vec3 surface_normal;

void vertex() {
	vec2 xz = VERTEX.xz;
	vec2 bed_uv = xz / water_extent + 0.5;
	float bed_y = textureLod(bed_height, bed_uv, 0.0).r;
	bed_h = max(0.0, water_level - bed_y);

	vec3 disp = vec3(0.0);
	if (wave_a.z > 0.0) {
		float depth_damp = smoothstep(0.05, 0.45, bed_h);
		vec3 da = gerstner_offset(wave_a, wave_a2, xz, water_phase);
		vec3 db = gerstner_offset(wave_b, wave_b2, xz, water_phase);
		vec3 dc = gerstner_offset(wave_c, wave_c2, xz, water_phase);
		disp = (da + db + dc) * depth_damp;
		float amp = length(disp);
		if (amp > 0.06) disp *= 0.06 / amp;
	}

	float ripple_disp = 0.0;
	if (ripple_enabled) {
		vec2 ruv = (xz - ripple_rect.xy) / ripple_rect.zw;
		if (ruv.x >= 0.0 && ruv.x <= 1.0 && ruv.y >= 0.0 && ruv.y <= 1.0) {
			float hr = textureLod(height_field, ruv, 0.0).r * 2.0 - 1.0;
			ripple_disp = hr * 0.15 * smoothstep(0.05, 0.45, bed_h);
		}
	}

	wave_h = disp.y + ripple_disp;
	VERTEX += disp + vec3(0.0, ripple_disp, 0.0);
	xz = VERTEX.xz;
	sea_xz = xz;

	vec3 n = vec3(0.0, 1.0, 0.0);
	if (wave_a.z > 0.0) {
		float depth_damp = smoothstep(0.05, 0.45, bed_h);
		vec3 nc = water_normal(xz, water_phase, wave_a, wave_a2, wave_b, wave_b2, wave_c, wave_c2);
		n = mix(vec3(0.0, 1.0, 0.0), nc, depth_damp);
	}
	if (ripple_enabled) {
		vec2 ruv = (xz - ripple_rect.xy) / ripple_rect.zw;
		if (ruv.x >= 0.0 && ruv.x <= 1.0 && ruv.y >= 0.0 && ruv.y <= 1.0) {
			float hr = textureLod(height_field, ruv, 0.0).r * 2.0 - 1.0;
			float rdx = (textureLod(height_field, ruv + vec2(1.0 / 256.0, 0.0), 0.0).r * 2.0 - 1.0) - hr;
			float rdz = (textureLod(height_field, ruv + vec2(0.0, 1.0 / 256.0), 0.0).r * 2.0 - 1.0) - hr;
			n = normalize(n + vec3(-rdx, 0.0, -rdz) * 2.0);
		}
	}
	surface_normal = n;
	NORMAL = n;
}

vec3 screen_space_reflect(vec2 uv, vec3 view_n, vec3 view_pos, mat4 proj, mat4 inv_proj) {
	vec3 view_dir = normalize(view_pos);
	vec3 refl_dir = reflect(view_dir, view_n);
	vec3 ray = view_pos;
	for (int i = 0; i < 12; i++) {
		ray += refl_dir * 0.25;
		vec4 clip = proj * vec4(ray, 1.0);
		vec2 suv = (clip.xy / clip.w) * 0.5 + 0.5;
		if (suv.x < 0.0 || suv.x > 1.0 || suv.y < 0.0 || suv.y > 1.0) break;
		float sd = textureLod(depth_tex, suv, 0.0).r;
		vec4 sv = inv_proj * vec4(suv * 2.0 - 1.0, sd, 1.0);
		float scene_z = sv.z / sv.w;
		if (ray.z < scene_z - 0.05) {
			return texture(screen_tex, suv).rgb;
		}
	}
	return vec3(1.0 / 0.0);
}

void fragment() {
	vec2 xz = sea_xz;
	float h = max(0.0, water_level - textureLod(bed_height, xz / water_extent + 0.5, 0.0).r);

	vec3 view_n = normalize((VIEW_MATRIX * vec4(surface_normal, 0.0)).xyz);

	// The mesh is 1 m per quad, so a sub-metre ring only shows if the normal is
	// perturbed per fragment rather than per vertex.
	if (ripple_enabled) {
		vec2 ruv = (xz - ripple_rect.xy) / ripple_rect.zw;
		if (ruv.x >= 0.0 && ruv.x <= 1.0 && ruv.y >= 0.0 && ruv.y <= 1.0) {
			float hr = textureLod(height_field, ruv, 0.0).r * 2.0 - 1.0;
			float hx = textureLod(height_field, ruv + vec2(1.0 / 256.0, 0.0), 0.0).r * 2.0 - 1.0;
			float hz = textureLod(height_field, ruv + vec2(0.0, 1.0 / 256.0), 0.0).r * 2.0 - 1.0;
			float texel_m = ripple_rect.z / 256.0;
			float damp = smoothstep(0.05, 0.45, h) * ripple_gain;
			vec3 ripple_n = vec3(-(hx - hr) / texel_m, 0.0, -(hz - hr) / texel_m) * 0.15 * damp;
			view_n = normalize(view_n + (VIEW_MATRIX * vec4(ripple_n, 0.0)).xyz);
		}
	}

	float scene_d = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 scene_view4 = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, scene_d, 1.0);
	vec3 scene_v = scene_view4.xyz / scene_view4.w;
	float L = max(0.0, length(scene_v - VERTEX));

	vec3 k = absorption_ratio * (2.3 / clarity_m);
	vec3 T = exp(-k * L);
	vec3 body = mix(lagoon.rgb, channel.rgb, smoothstep(0.15, 0.90, h));
	body = mix(body, offshore.rgb, smoothstep(0.90, 1.85, h));

	float refract_scale = refraction_m / (1.0 + 5.0 * h);
	vec2 refracted_uv = SCREEN_UV + view_n.xz * refract_scale;
	vec3 col = texture(screen_tex, refracted_uv).rgb * T
	         + body * (1.0 - T) * scatter;

	float NdotV = clamp(dot(view_n, -normalize(VERTEX)), 0.0, 1.0);
	float F = 0.02 + 0.98 * pow(1.0 - NdotV, 5.0);

	vec3 refl = sky_reflection.rgb;
	if (planar_enabled) {
		vec2 ruv = vec2(1.0 - SCREEN_UV.x, SCREEN_UV.y) + view_n.xz * 0.02 * refraction_m / 0.012;
		refl = texture(reflect_tex, ruv).rgb;
	} else {
		vec3 ssr = screen_space_reflect(SCREEN_UV, view_n, VERTEX, PROJECTION_MATRIX, INV_PROJECTION_MATRIX);
		if (!isinf(ssr.r)) {
			refl = mix(sky_reflection.rgb, ssr, 0.85);
		}
	}

	col = mix(col, refl, F * reflection_strength);

	float shore_noise = 0.5 + 0.5 * sin(xz.x * 9.0 + sin(xz.y * 6.5)) * sin(xz.y * 7.5 + 1.7);
	float lip = 1.0 - smoothstep(0.0, foam_width_m * (0.28 + 0.28 * shore_noise), h);
	float lip_gain = smoothstep(0.06, 0.48, shore_noise);
	float arc_pos = foam_width_m * (1.7 + 0.7 * shore_noise);
	float arc = (1.0 - smoothstep(0.010, 0.024, abs(h - arc_pos)))
		* smoothstep(0.62, 0.88, shore_noise);
	float erosion = 0.62 + 0.38 * (0.5 + 0.5 * sin(xz.x * 21.0 + xz.y * 17.0)
		* sin(xz.y * 13.0 - 2.1));
	float contact_foam = (1.0 - smoothstep(0.02, 0.10, L)) * smoothstep(0.08, 0.12, h);
	float foam = clamp(max(lip * lip_gain + arc * 0.45, contact_foam) * erosion, 0.0, 1.0) * foam_strength;

	float caus_band = smoothstep(0.05, 0.25, h) * (1.0 - smoothstep(0.4, 1.2, h));
	float cx = sin(xz.x * 7.0 + water_phase * 0.9) + sin(xz.x * 11.3 - xz.y * 4.1 + water_phase * 1.1);
	float cz = sin(xz.y * 7.0 + water_phase * 0.8) + sin(xz.x * 4.1 + xz.y * 11.3 - water_phase * 0.9);
	float caustics = clamp((cx + cz) * 0.25 + 0.5, 0.0, 1.0) * caus_band * caustic_strength;

	col += col * caustics * 0.5;

	float vista = smoothstep(14.0, 62.0, length(VERTEX));
	col = mix(col, horizon_haze.rgb, vista * 0.42);
	vec3 front_col = mix(col, foam_color.rgb, foam);

	float cos_theta = clamp(dot(view_n, normalize(VERTEX)), 0.0, 1.0);
	float edge_noise = 0.5 + 0.5 * sin(xz.x * 3.1 + 1.7) * sin(xz.y * 2.7 - 0.4);
	float win = smoothstep(0.640 + edge_noise * 0.012, 0.694 + edge_noise * 0.012, cos_theta);
	vec3 under_col = mix(deep_tint.rgb, sky_reflection.rgb, win);

	ALBEDO = FRONT_FACING ? front_col : under_col;
	NORMAL = view_n;
	ROUGHNESS = FRONT_FACING ? mix(0.14, 0.55, foam) : mix(0.05, 0.3, win);
	SPECULAR = FRONT_FACING ? mix(0.14, 0.18, foam) : 0.0;
	METALLIC = 0.0;
	ALPHA = 1.0;
}
