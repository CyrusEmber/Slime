shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_always, fog_disabled;

#include "res://assets/shaders/environment/water_surface_height.gdshaderinc"
#include "res://assets/shaders/environment/splash_crest.gdshaderinc"

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D reflect_tex : filter_linear, repeat_disable;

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
uniform float ripple_gain = 1.0;
uniform bool flow_active = false;
uniform sampler2D flow_field : filter_linear, repeat_disable;
uniform sampler2D flow_transport : filter_linear, repeat_disable;
uniform vec2 flow_origin;
uniform float active_depth;
uniform int splash_foam_count = 0;
uniform vec4 splash_foam_sites[4]; // center XZ, age, contact radius
uniform vec4 splash_foam_motion[4]; // expansion speed, directional bias XZ

varying vec2 sea_xz;
varying float bed_h;

vec2 splash_crest_surface(vec2 at) {
	// The texture localizes foam patches. Evaluate the narrow edge in world space
	// so the individual foam streaks are finer than the ripple texture's texels.
	float grain = sin(at.x * 65.0 + at.y * 46.0) * sin(at.y * 91.0 - at.x * 18.0);
	float specks = sin(at.x * 174.0 - at.y * 108.0) * sin(at.y * 187.0 + at.x * 114.0);
	float coverage = 0.0;
	float sheen = 0.0;
	for (int i = 0; i < splash_foam_count; i++) {
		vec4 site = splash_foam_sites[i];
		vec4 motion = splash_foam_motion[i];
		vec2 offset = at - site.xy;
		float along = dot(offset, motion.yz) / max(length(offset), site.w * 0.65);
		float gap = splash_crest_gap(offset, site.z, site.w, motion.x, along) + 0.014;
		float age = smoothstep(0.142, 0.236, site.z) * (1.0 - smoothstep(0.38, 0.65, site.z));
		float angle = atan(offset.y, offset.x + 0.00001);
		float flash = sin(6.0 * angle - site.z * 1.6) + 0.28 * sin(13.0 * angle + 0.9);
		float head = 1.0 - smoothstep(0.002, 0.021, abs(gap - 0.013 + 0.003 * grain));
		float shoulder = 1.0 - smoothstep(0.012, 0.079, abs(gap + 0.034));
		float aspect = 0.42 + 0.58 * smoothstep(-0.55, 0.70,
			dot(normalize(offset + vec2(0.00001)), vec2(0.66, 0.75)));
		float gloss = 0.26 + 0.74 * smoothstep(-0.56, 0.87, flash);
		sheen = max(sheen, (0.91 * head * gloss + 0.28 * shoulder) * age * aspect);
		float ribbon = 1.0 - smoothstep(0.007, 0.035, abs(gap + 0.013 * grain));
		float broken_edge = smoothstep(-0.62, 0.32, grain + specks * 0.38);
		coverage = max(coverage, ribbon * (0.33 + 0.67 * broken_edge));
	}
	return vec2(coverage * 0.68, sheen);
}

float wash_fleck_seed(vec2 cell) {
	// Shared corners must hash identically from all four neighbouring cells.
	uvec2 key = uvec2(ivec2(cell));
	uint h = (key.x * 2376512323u) ^ (key.y * 3625334849u);
	h ^= h >> 16u;
	h *= 2146121005u;
	h ^= h >> 15u;
	return float(h & 16777215u) / 16777216.0;
}

float foam_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	float a = mix(wash_fleck_seed(cell), wash_fleck_seed(cell + vec2(1,0)), f.x);
	float b = mix(wash_fleck_seed(cell + vec2(0,1)), wash_fleck_seed(cell + vec2(1,1)), f.x);
	return mix(a,b,f.y);
}

// Evaluate fine bubbles in the coordinates carried by the surface current.
vec3 wake_detail(vec2 p, vec2 fresh) {
	float large = foam_noise(p * 6.7);
	vec2 position = p + 0.085 * vec2(large,foam_noise(p * 9.4 + vec2(5.6)));
	float small = foam_noise(position * 16.0);
	float grain = foam_noise(fresh * 55.0 + vec2(1.36 * small, large));
	return vec3(large, small, grain);
}

float return_wash_foam(vec2 at) {
	float foam = 0.0;
	for (int i = 0; i < splash_foam_count; i++) {
		vec4 site = splash_foam_sites[i];
		vec2 offset = at - site.xy;
		float reach = site.w * 1.75 + 0.78;
		if (site.z <= 0.196 || site.z >= 0.72 || dot(offset, offset) >= reach * reach) {
			continue;
		}
		vec4 motion = splash_foam_motion[i];
		vec2 wash = splash_wash_gaps(offset, site.z, site.w, motion.yz);
		float along = dot(offset, motion.yz) / max(length(offset), site.w * 0.65);
		float main_gap = splash_crest_gap(offset, site.z, site.w, motion.x, along);
		float angle = atan(offset.y, offset.x + 0.00001);
		float patch = 0.57 * sin(angle * 3.0 + 1.1) + 0.37 * sin(angle * 7.0 - site.z * 2.2);
		float lace = sin(angle * 17.0 + sin(angle * 6.0) + site.z * 7.0);
		float curl = sin(angle * 29.0 + site.z * 12.0);
		vec2 uneven = abs(wash + vec2(0.010 * lace, -0.009 * curl));
		vec2 edge = vec2(0.027 + 0.009 * lace, 0.026 + 0.008 * curl);
		vec2 lines = 1.0 - smoothstep(vec2(0.006), edge, uneven);
		vec2 film = 1.0 - smoothstep(vec2(0.012), vec2(0.052, 0.059), uneven);
		float inner = (0.64 * lines.x + 0.11 * film.x) * smoothstep(-0.50, 0.46, patch + 0.18 * curl);
		float outer = (0.52 * lines.y + 0.09 * film.y) * smoothstep(-0.34, 0.55, -patch + 0.18 * lace);
		float strength = splash_wash_strength(site.z) * splash_wash_room(main_gap);
		foam = max(foam, max(inner, outer) * strength);
	}
	if (foam > 0.001) {
		// Feather irregular holes across each foam fragment instead of stamping dots.
		vec2 field = at * 85.0;
		vec2 cell = floor(field);
		vec2 blend = smoothstep(vec2(0.0), vec2(1.0), fract(field));
		float row_a = mix(wash_fleck_seed(cell), wash_fleck_seed(cell + vec2(1.0, 0.0)), blend.x);
		float row_b = mix(wash_fleck_seed(cell + vec2(0.0, 1.0)),
			wash_fleck_seed(cell + vec2(1.0)), blend.x);
		float pores = mix(row_a, row_b, blend.y);
		foam *= 0.54 + 0.46 * smoothstep(0.24, 0.61, pores);
	}
	return foam;
}

void vertex() {
	vec2 xz = VERTEX.xz;
	bed_h = surface_bed_depth(xz);
	VERTEX += ambient_water_offset(xz, bed_h);
	xz = VERTEX.xz;
	sea_xz = xz;
	VERTEX.y += crossing_water_offset(xz, bed_h);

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
	float h = surface_bed_depth(xz);

	vec3 flat_normal = VIEW_MATRIX[1].xyz;
	// Filter each band against the pixel footprint. Subpixel slopes broaden
	// the specular lobe instead of producing stripes at grazing angles.
	vec2 ambient_slope = vec2(0.0);
	float unresolved = 0.0;
	vec2 du = dFdx(xz);
	vec2 dv = dFdy(xz);
	for (int i = 0; i < 24; i++) {
		vec4 w = wave_band[i];
		float phase = dot(w.xy, xz) - w.w * water_phase + wave_shape[i].z;
		float footprint = abs(dot(w.xy,du)) + abs(dot(w.xy,dv));
		float weight = 1.0 - smoothstep(0.55, 2.8, footprint);
		vec2 slope = w.z * w.xy;
		ambient_slope += weight * slope * cos(phase);
		unresolved += 0.5 * (1.0 - weight * weight) * dot(slope, slope);
	}
	vec3 n = normalize(vec3(-ambient_slope.x, 1.0, -ambient_slope.y));
	n = normalize(mix(vec3(0.0, 1.0, 0.0), n, smoothstep(0.05, 0.45, h)));
	vec3 view_n = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);

	// Fine ripples and the displaced entry wave share the height field.
	float ripple_light = 0.0;
	float entry_focus = 0.0;
	float transient_foam = 0.0;
	float wake_fleck = 0.0;
	float wake_sheen = 0.0;
	float contact_load = 0.0;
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
			if (splash_foam_count > 0) {
				entry_focus = smoothstep(0.024, 0.135, length(entry_slope));
			}
			vec3 ripple_n = vec3(-slope.x - entry_slope.x, 0.0, -slope.y - entry_slope.y);
			view_n = normalize(view_n + (VIEW_MATRIX * vec4(ripple_n, 0.0)).xyz);
			vec4 ripple_sample = texture(height_field, ruv);
			float crest = (ripple_sample.r - 0.5) * 0.04 * fine_weight;
			transient_foam = (ripple_sample.b - 0.5) * 2.0;
			float breaking = (1.0 - ripple_sample.a) * 2.0 * entry_depth_weight(h);
			if (flow_active) {
				float face = dot(entry_slope, vec2(-0.54,0.84));
				float crest_edge = smoothstep(0.03,0.19,length(entry_slope));
				float raised = smoothstep(0.46,0.68,ripple_sample.g);
				wake_sheen = clamp(face * 0.86, -0.18, 0.17) + 0.062 * raised * crest_edge;
			}
			if (breaking > 0.005) {
				vec2 uv = (xz - flow_origin) / ripple_rect.zw;
				vec4 drift = flow_active ? texture(flow_transport, uv) : vec4(0.0);
				vec3 q = flow_active ? texture(flow_field, uv).xyz : vec3(0.0);
				vec2 velocity = q.yz / max(0.025, min(h, active_depth) + q.x);
				// Large folds stretch with the flow. Fresh bubbles follow the
				// recent current and break up streaks in regions of high shear.
				contact_load = smoothstep(0.015, 0.32, breaking);
				vec2 source = xz - drift.xy;
				vec2 fresh = xz - 0.17 * drift.xy - 0.045 * velocity;
				vec3 detail = wake_detail(source, fresh);
				float curl = smoothstep(0.28, 2.9, abs(drift.z));
				float convergence = smoothstep(0.08, 0.87, drift.w);
				float steep = smoothstep(0.03, 0.22, length(entry_slope + slope));
				float cap = smoothstep(0.48, 0.71, dot(detail,vec3(0.50,0.37,0.13)));
				float bubbles = smoothstep(0.46, 0.79, detail.z);
				float fold = smoothstep(0.48, 0.97, curl * 0.61 + convergence * 0.51 + detail.x * 0.33);
				float lace = 1.0 - smoothstep(0.01, 0.13, abs(detail.y - 0.50));
				float air = smoothstep(0.24, 0.64, foam_noise(fresh * 14.7));
				// A narrow lip catches light at the boundary between rolling
				// water and the faster stream, even after the body turns away.
				float edge_dist = abs(abs(drift.z) - (1.95 + 0.78 * (detail.x - 0.5)));
				float edge = 1.0 - smoothstep(0.08, 0.82, edge_dist);
				float flash = edge * smoothstep(0.29, 0.80, detail.x + 0.18 * detail.z);
				float trapped = fold * (0.24 * lace + 0.32 * bubbles) + 0.38 * flash;
				wake_fleck = breaking * (cap * (0.12 + 0.27 * steep + 0.45 * bubbles)
						+ trapped) * (0.34 + 0.66 * air);
				wake_sheen += breaking * (0.01 + 0.11 * steep + 0.12 * cap + 0.09 * fold) * air;
				wake_sheen += breaking * flash * (0.19 + 0.22 * bubbles);
				vec2 tilt = (detail.xy - 0.5) * breaking * (0.24 + 0.23 * steep + 0.22 * fold);
				view_n = normalize(view_n + (VIEW_MATRIX * vec4(tilt.x, 0.0, tilt.y, 0.0)).xyz);
				entry_focus = max(entry_focus, breaking * steep);
			}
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

	vec2 screen_tilt = (view_n.xy - flat_normal.xy) * vec2(1.0, -1.0);
	float refract_scale = refraction_m * min(4.0, 8.0 * L) / max(1.0, -VERTEX.z * 0.23);
	vec2 refracted_uv = clamp(SCREEN_UV - screen_tilt * refract_scale, vec2(0.0), vec2(1.0));
	if (textureLod(depth_tex, refracted_uv, 0.0).r > FRAGCOORD.z) {
		refracted_uv = SCREEN_UV;
	}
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
				float caustic = seabed_caustics(receiver, shore_depth);
				receiver_color *= 1.0 + caustic + max(0.0, caustic) * (1.65 * entry_focus);
			}
		}
	}
	vec3 col = receiver_color * T + body * (1.0 - T) * scatter;

	float NdotV = clamp(dot(view_n, -normalize(VERTEX)), 0.0, 1.0);
	float F = 0.02 + 0.98 * pow(1.0 - NdotV, 5.0);

	vec3 refl = sky_reflection.rgb;
	if (planar_enabled) {
		// Project the reflected sightline back into the flat mirror camera.
		// Keep the horizon and shore from smearing off the viewport edges.
		vec3 ray = reflect(reflect(normalize(VERTEX), view_n), flat_normal);
		vec4 projected = PROJECTION_MATRIX * vec4(ray, 0.0);
		vec2 plane_uv = projected.xy / max(0.05, projected.w) * 0.5 + 0.5;
		vec2 bend = (plane_uv - SCREEN_UV) * vec2(-1.0, 1.0);
		float grazing = 1.0 - smoothstep(0.10, 0.64, abs(dot(flat_normal, normalize(VERTEX))));
		bend *= mix(0.22, 0.62, grazing);
		bend /= 1.0 + length(bend) * 3.0;
		vec2 ruv = vec2(1.0 - SCREEN_UV.x, SCREEN_UV.y) + bend;
		// Unresolved directions spread the reflected sky over a small footprint.
		float blur = 0.001 + grazing * (0.010 + 0.50 * sqrt(unresolved));
		vec2 a = vec2(0.57, 0.84) * blur;
		vec2 b = vec2(-0.70, 0.48) * blur;
		refl = 0.28 * texture(reflect_tex, ruv).rgb
				+ 0.18 * (texture(reflect_tex, ruv+a).rgb + texture(reflect_tex, ruv-a).rgb
						+ texture(reflect_tex, ruv+b).rgb + texture(reflect_tex, ruv-b).rgb);
	} else {
		vec3 ssr = screen_space_reflect(SCREEN_UV, view_n, VERTEX, PROJECTION_MATRIX, INV_PROJECTION_MATRIX);
		if (!isinf(ssr.r)) {
			refl = mix(sky_reflection.rgb, ssr, 0.85);
		}
	}

	col = mix(col, refl, F * reflection_strength);
	col += sky_reflection.rgb * ripple_light;
	col += sky_reflection.rgb * max(0.0, wake_sheen);
	col *= 1.0 + min(0.0, wake_sheen);

	float shore_noise = 0.5 + 0.5 * sin(xz.x * 9.0 + sin(xz.y * 6.5)) * sin(xz.y * 7.5 + 1.7);
	float lip = 1.0 - smoothstep(0.0, foam_width_m * (0.28 + 0.28 * shore_noise), h);
	float lip_gain = smoothstep(0.06, 0.48, shore_noise);
	float arc_pos = foam_width_m * (1.7 + 0.7 * shore_noise);
	float arc = (1.0 - smoothstep(0.010, 0.024, abs(h - arc_pos)))
		* smoothstep(0.62, 0.88, shore_noise);
	float erosion = 0.62 + 0.38 * (0.5 + 0.5 * sin(xz.x * 21.0 + xz.y * 17.0)
		* sin(xz.y * 13.0 - 2.1));
	float contact_foam = (1.0 - smoothstep(0.02, 0.10, L)) * smoothstep(0.08, 0.12, h);
	if (flow_active && contact_load > 0.0 && contact_foam > 0.0) {
		// A thin wetted edge remains between the thicker fragments of foam.
		float patches = foam_noise(xz * 10.8);
		float wet = 1.0 - smoothstep(0.005, 0.042, L);
		float coverage = 0.08 + 0.31 * wet + 0.46 * smoothstep(0.41, 0.83, patches);
		contact_foam *= mix(1.0, coverage, contact_load);
	}
	contact_foam *= 1.0 + 0.86 * min(0.0, transient_foam);
	vec2 crest_surface = vec2(0.0);
	if (splash_foam_count > 0 && h > 0.08) {
		crest_surface = splash_crest_surface(xz) * smoothstep(0.08, 0.24, h);
	}
	float crest_foam = max(0.0, transient_foam) * crest_surface.x;
	crest_foam = max(crest_foam, wake_fleck);
	col += mix(sky_reflection.rgb, foam_color.rgb, 0.61) * (0.19 * crest_surface.y);
	float wash_foam = 0.0;
	if (ripple_enabled && splash_foam_count > 0 && h > 0.06) {
		wash_foam = return_wash_foam(xz) * smoothstep(0.06, 0.23, h) * foam_strength;
	}
	float foam = max(max(lip * lip_gain + arc * 0.45, contact_foam), crest_foam);
	foam = clamp(foam * erosion, 0.0, 1.0) * foam_strength;

	float vista = smoothstep(14.0, 62.0, length(VERTEX));
	col = mix(col, horizon_haze.rgb, vista * 0.42);
	vec3 front_col = mix(col, foam_color.rgb, foam);
	vec3 wash_color = mix(foam_color.rgb, lagoon.rgb, 0.22);
	front_col = mix(front_col, wash_color, min(1.0, wash_foam) * (1.0 - clamp(foam, 0.0, 1.0)));

	float cos_theta = clamp(dot(view_n, normalize(VERTEX)), 0.0, 1.0);
	float edge_noise = 0.5 + 0.5 * sin(xz.x * 3.1 + 1.7) * sin(xz.y * 2.7 - 0.4);
	float win = smoothstep(0.640 + edge_noise * 0.012, 0.694 + edge_noise * 0.012, cos_theta);
	vec3 under_col = mix(deep_tint.rgb, sky_reflection.rgb, win);

	ALBEDO = FRONT_FACING ? front_col : under_col;
	NORMAL = view_n;
	ROUGHNESS = FRONT_FACING ? mix(0.14 + min(0.18, 2.6 * sqrt(unresolved)), 0.55, max(foam, wash_foam)) : mix(0.05, 0.3, win);
	SPECULAR = FRONT_FACING ? mix(0.14, 0.18, max(foam, wash_foam)) : 0.0;
	METALLIC = 0.0;
	ALPHA = 1.0;
}
