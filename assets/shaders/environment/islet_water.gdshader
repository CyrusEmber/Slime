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
uniform float caustic_overcast = 0.0;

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
varying vec3 surface_normal;

float entry_depth_weight(float depth) {
	return smoothstep(0.045, 0.25, depth);
}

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

	VERTEX += disp;
	xz = VERTEX.xz;
	sea_xz = xz;
	if (ripple_enabled) {
		vec2 ruv = (xz - ripple_rect.xy) / ripple_rect.zw;
		if (all(greaterThan(ruv, vec2(0.0))) && all(lessThan(ruv, vec2(1.0)))) {
			float entry_height = (textureLod(height_field, ruv, 0.0).g - 0.5) * 0.128;
			VERTEX.y += entry_height * entry_depth_weight(bed_h);
		}
	}

	vec3 n = vec3(0.0, 1.0, 0.0);
	if (wave_a.z > 0.0) {
		float depth_damp = smoothstep(0.05, 0.45, bed_h);
		vec3 nc = water_normal(xz, water_phase, wave_a, wave_a2, wave_b, wave_b2, wave_c, wave_c2);
		n = mix(vec3(0.0, 1.0, 0.0), nc, depth_damp);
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

vec3 caustic_cell_distances(vec2 p) {
	vec2 cell = floor(p);
	vec2 local = fract(p);
	vec3 nearest = vec3(8.0);
	for (int z = -1; z <= 1; z++) {
		for (int x = -1; x <= 1; x++) {
			vec2 offset = vec2(float(x), float(z));
			vec2 id = cell + offset;
			vec2 jitter = fract(sin(vec2(dot(id, vec2(127.1, 311.7)),
				dot(id, vec2(269.5, 183.3)))) * 43758.5453);
			vec2 site = offset + mix(vec2(0.17), vec2(0.83), jitter) - local;
			float d = dot(site, site);
			nearest = min(nearest, vec3(d, max(nearest.x, d), max(nearest.y, d)));
		}
	}
	return sqrt(nearest);
}

float seabed_caustics(vec3 receiver, float shore_depth) {
	float depth = water_level - receiver.y;
	if (depth <= 0.045 || depth >= 1.20) {
		return 0.0;
	}
	float shallow = smoothstep(0.045, 0.18, min(depth, shore_depth))
		* (1.0 - smoothstep(0.40, 1.20, depth));
	// A slowly evolving light field supplies the broad pools and their penumbra.
	vec2 p = receiver.xz + vec2(0.55, -0.33) * depth;
	vec2 drift = p + water_phase * vec2(0.12, -0.075);
	float swell = sin(dot(drift, vec2(2.15, 1.85)) + 0.8 * sin(dot(drift, vec2(-2.3, 0.68))));
	swell += 0.62 * sin(dot(drift, vec2(-1.75, 2.8)) - water_phase * 0.14);
	swell += 0.29 * sin(dot(drift, vec2(4.2, -0.8)) + water_phase * 0.17);
	float pools = smoothstep(-0.63 - 0.38 * caustic_overcast, 1.02 + 0.24 * caustic_overcast, swell);

	// The warped cells collect light along short edges and at their intersections.
	vec2 flow = sin(vec2(dot(drift, vec2(2.3, 4.1)), dot(drift, vec2(-3.2, 2.5)))
		+ water_phase * vec2(0.31, -0.26));
	vec3 cells = caustic_cell_distances(drift * 4.8 + 0.62 * flow);
	float breakup = swell + 0.68 * sin(dot(drift, vec2(7.4, 4.6)) + 0.65 * flow.x);
	float detail_weight = smoothstep(-0.29, 0.96, breakup);
	float edge_width = mix(0.12, 0.32, detail_weight) * mix(1.0, 1.55, caustic_overcast);
	float edge = 1.0 - smoothstep(0.0, edge_width, cells.y - cells.x);
	float junction = 1.0 - smoothstep(0.03, 0.28, cells.z - cells.x);
	float focus = 0.54 * pools - 0.174
		+ detail_weight * (0.125 * edge + 0.18 * junction) * (1.0 - 0.55 * caustic_overcast);
	float sunlight = exp(-2.2 * caustic_overcast);
	return shallow * focus * sunlight * caustic_strength;
}

void fragment() {
	vec2 xz = sea_xz;
	float h = max(0.0, water_level - textureLod(bed_height, xz / water_extent + 0.5, 0.0).r);

	vec3 view_n = normalize((VIEW_MATRIX * vec4(surface_normal, 0.0)).xyz);

	// Fine ripples and the displaced entry wave share the height field.
	float ripple_light = 0.0;
	float clear_contact = 0.0;
	if (ripple_enabled) {
		vec2 ruv = (xz - ripple_rect.xy) / ripple_rect.zw;
		vec2 texel = 1.0 / vec2(textureSize(height_field, 0));
		if (all(greaterThan(ruv, texel)) && all(lessThan(ruv, 1.0 - texel))) {
			vec2 texel_m = texel * ripple_rect.zw;
			vec2 dx = texture(height_field, ruv + vec2(texel.x, 0.0)).rg
				- texture(height_field, ruv - vec2(texel.x, 0.0)).rg;
			vec2 dz = texture(height_field, ruv + vec2(0.0, texel.y)).rg
				- texture(height_field, ruv - vec2(0.0, texel.y)).rg;
			float fine_weight = smoothstep(0.035, 0.22, h) * ripple_gain;
			vec2 slope = vec2(dx.r, dz.r) / (50.0 * texel_m) * fine_weight;
			vec2 entry_slope = vec2(dx.g, dz.g) * 0.064 / texel_m * entry_depth_weight(h);
			vec3 ripple_n = vec3(-slope.x - entry_slope.x, 0.0, -slope.y - entry_slope.y);
			view_n = normalize(view_n + (VIEW_MATRIX * vec4(ripple_n, 0.0)).xyz);
			vec3 ripple_sample = texture(height_field, ruv).rgb;
			float crest = (ripple_sample.r - 0.5) * 0.04 * fine_weight;
			clear_contact = ripple_sample.b;
			ripple_light = clamp(dot(slope, vec2(0.60, -0.80)) + max(0.0, crest) * 16.0,
				-0.09, 0.19);
		}
	}

	float scene_d = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec3 scene_v = position_from_depth(SCREEN_UV, scene_d, INV_PROJECTION_MATRIX);
	float L = max(0.0, length(scene_v - VERTEX));

	vec3 k = absorption_ratio * (2.3 / clarity_m);
	vec3 T = exp(-k * L);
	vec3 body = mix(lagoon.rgb, channel.rgb, smoothstep(0.15, 0.90, h));
	body = mix(body, offshore.rgb, smoothstep(0.90, 1.85, h));

	float refract_scale = refraction_m / (1.0 + 5.0 * h);
	vec2 refracted_uv = SCREEN_UV + view_n.xz * refract_scale;
	vec3 receiver_color = texture(screen_tex, refracted_uv).rgb;
	if (FRONT_FACING && caustic_strength > 0.0 && h > 0.045 && scene_d > 0.0
			&& all(greaterThanEqual(refracted_uv, vec2(0.0)))
			&& all(lessThanEqual(refracted_uv, vec2(1.0)))) {
		// Use the depth at the same UV as the refracted colour. Skip sky and foreground hits.
		float receiver_d = textureLod(depth_tex, refracted_uv, 0.0).r;
		if (receiver_d > 0.0 && receiver_d < FRAGCOORD.z) {
			vec3 receiver_v = position_from_depth(refracted_uv, receiver_d, INV_PROJECTION_MATRIX);
			vec3 receiver = (INV_VIEW_MATRIX * vec4(receiver_v, 1.0)).xyz;
			// Check the straight view as well so refraction cannot move caustics onto the beach.
			float visible_depth = water_level - (INV_VIEW_MATRIX * vec4(scene_v, 1.0)).y;
			float shore_depth = min(h, visible_depth);
			if (shore_depth > 0.045) {
				receiver_color *= 1.0 + seabed_caustics(receiver, shore_depth);
			}
		}
	}
	vec3 col = receiver_color * T + body * (1.0 - T) * scatter;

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
	col += sky_reflection.rgb * ripple_light;

	float shore_noise = 0.5 + 0.5 * sin(xz.x * 9.0 + sin(xz.y * 6.5)) * sin(xz.y * 7.5 + 1.7);
	float lip = 1.0 - smoothstep(0.0, foam_width_m * (0.28 + 0.28 * shore_noise), h);
	float lip_gain = smoothstep(0.06, 0.48, shore_noise);
	float arc_pos = foam_width_m * (1.7 + 0.7 * shore_noise);
	float arc = (1.0 - smoothstep(0.010, 0.024, abs(h - arc_pos)))
		* smoothstep(0.62, 0.88, shore_noise);
	float erosion = 0.62 + 0.38 * (0.5 + 0.5 * sin(xz.x * 21.0 + xz.y * 17.0)
		* sin(xz.y * 13.0 - 2.1));
	float contact_foam = (1.0 - smoothstep(0.02, 0.10, L)) * smoothstep(0.08, 0.12, h);
	contact_foam *= 1.0 - 0.86 * clear_contact;
	float foam = clamp(max(lip * lip_gain + arc * 0.45, contact_foam) * erosion, 0.0, 1.0) * foam_strength;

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
