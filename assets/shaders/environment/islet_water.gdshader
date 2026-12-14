shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_always, fog_disabled;

#include "res://assets/shaders/environment/water_common.gdshaderinc"
#include "res://assets/shaders/environment/water_surface_height.gdshaderinc"
#include "res://addons/godot_ocean_waves/assets/shaders/spatial/filter.gdshaderinc"
#include "res://assets/shaders/environment/splash_crest.gdshaderinc"

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D reflect_tex : filter_linear, repeat_disable;
uniform sampler2DArray wave_normals : filter_linear, repeat_enable;
uniform sampler2DArray crest_absorption : filter_linear, repeat_enable;
uniform sampler2DArray crest_scattering : filter_linear, repeat_enable;
uniform sampler2DArray crest_albedo : filter_linear, repeat_enable;

uniform float clarity_m = 6.0;
uniform bool native_sea = false;
uniform sampler2D crest_foam_pattern : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float sea_whitecaps = 0.0;
uniform float sea_glow = 0.0;
uniform vec3  absorption_ratio = vec3(1.0, 0.62, 0.50);
uniform float scatter = 0.55;
// WaterSpray copies this tint to the splash sheet material.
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
uniform float sun_radius_rad = 0.010472;
uniform vec3 sun_direction_world = vec3(0.0, 1.0, 0.0);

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
varying vec2 swell_xz;
varying float sun_visibility;
varying float slope_variance;
varying float clear_fraction;
varying float local_f0;
varying float sunset_weight;
varying float reflected_elevation;
uniform int sea_debug = 0;
uniform vec4 sea_body;
uniform vec3 sea_force;
uniform vec3 sea_stream;
varying float ambient_height;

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
		// The widest shoulder ends 0.113 m inside the crest.
		if (abs(gap) > 0.12) {
			continue;
		}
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

// Distance to a bubble centre and to the closest film between cells.
// Sample only within aerated water. The coordinates travel with the local current.
vec2 foam_cells(vec2 p) {
	vec2 base = floor(p);
	vec2 f = fract(p);
	vec2 nearest = vec2(8.0);
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 cell = vec2(float(i), float(j));
			float seed = wash_fleck_seed(base + cell);
			vec2 delta = cell + 0.18 + 0.64 * fract(vec2(seed, seed*317.0)) - f;
			float d = dot(delta, delta);
			nearest = vec2(min(nearest.x, d), min(nearest.y, max(nearest.x, d)));
		}
	}
	nearest = sqrt(nearest);
	return vec2(nearest.x, nearest.y - nearest.x);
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
		float pores = foam_noise(at * 85.0);
		foam *= 0.54 + 0.46 * smoothstep(0.24, 0.61, pores);
	}
	return foam;
}

void vertex() {
	vec2 xz = VERTEX.xz;
	swell_xz = xz;
	float bed_h = surface_bed_depth(xz);
	VERTEX += ambient_water_offset(xz, bed_h);
	ambient_height = VERTEX.y - water_level;
	xz = VERTEX.xz;
	sea_xz = xz;
	VERTEX.y += crossing_water_offset(xz, bed_h);
}

vec3 screen_space_reflect(vec3 view_pos, vec3 refl_dir, mat4 proj, mat4 inv_proj, vec3 fallback) {
	vec3 ray = view_pos;
	for (int i = 0; i < 12; i++) {
		ray += refl_dir * 0.25;
		vec4 clip = proj * vec4(ray, 1.0);
		if (clip.w <= 0.0) break;
		vec2 suv = (clip.xy / clip.w) * 0.5 + 0.5;
		if (suv.x < 0.0 || suv.x > 1.0 || suv.y < 0.0 || suv.y > 1.0) break;
		float sd = textureLod(depth_tex, suv, 0.0).r;
		float scene_z = position_from_depth(suv, sd, inv_proj).z;
		if (ray.z < scene_z - 0.05) {
			return mix(fallback, texture(screen_tex, suv).rgb, 0.85);
		}
	}
	return fallback;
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

// Average the two Fresnel polarizations at the air-water interface.
float water_fresnel(float cosine) {
	const float eta2 = 1.333 * 1.333;
	float transmitted = sqrt(eta2 - 1.0 + cosine * cosine);
	vec2 incident = cosine * vec2(1.0, eta2);
	vec2 ratio = (incident - transmitted) / (incident + transmitted);
	return 0.5 * dot(ratio, ratio);
}

void fragment() {
	vec2 xz = sea_xz;
	float h = surface_bed_depth(xz);
	vec4 extinction = vec4(0.0);
	vec4 scatter_field = vec4(0.0);
	vec4 paint = vec4(0.0);
	if (crest_live) {
		h += crest_sample(displacements, swell_xz).w;
		extinction = crest_sample(crest_absorption, swell_xz);
		scatter_field = crest_sample(crest_scattering, swell_xz);
		paint = crest_sample(crest_albedo, swell_xz);
		if (paint.a < -0.5) { discard; }
	}

	// Filter each band against the pixel footprint. Subpixel slopes broaden
	// the specular lobe instead of producing stripes at grazing angles.
	vec2 ambient_slope = vec2(0.0);
	// Estimate the local horizon one mesh interval towards the sun.
	// Compare the rise of the swell with the rise of the light ray.
	const float reach = 0.20;
	vec2 toward_sun = reach * sun_direction_world.xz;
	float rise = 0.0;
	float unresolved = 0.0;
	vec2 du = dFdx(xz);
	vec2 dv = dFdy(xz);
	float distant = smoothstep(0.025, 0.12, max(length(du), length(dv)));
	float breaking_foam = 0.0;
	if (crest_live) {
		vec4 detail = crest_sample(wave_normals, swell_xz);
		ambient_slope = detail.xy;
		breaking_foam = detail.w;
		rise = crest_sample(displacements, swell_xz + toward_sun).y - crest_sample(displacements, swell_xz).y;
	} else if (native_sea && ocean_waves) {
		// Filter each octave at its own projected footprint. Carry the energy
		// lost at grazing angles into the specular lobe instead of flattening all waves.
		float footprint = max(length(du), length(dv));
		for (int i = 0; i < 3; i++) {
			vec4 scales = map_scales[i];
			if (scales.w <= 0.0) continue;
			vec3 uv = vec3(swell_xz * scales.xy, float(i));
			vec4 wave = texture(wave_normals, uv);
			float shortest = i == 0 ? 1.0 : (i == 1 ? 0.25 : 0.0625);
			float resolved = 1.0 - smoothstep(0.17, 0.68, footprint / shortest);
			ambient_slope += wave.xy * resolved;
			unresolved += 0.18 * dot(wave.xy, wave.xy) * (1.0 - resolved * resolved);
			if (scales.z > 0.0) {
				breaking_foam = max(breaking_foam, wave.a * resolved);
				float elevation = texture(displacements, uv).y;
				vec3 ahead = uv + vec3(toward_sun * scales.xy, 0.0);
				rise += texture(displacements, ahead).y - elevation;
			}
		}
	} else if (ocean_waves) {
		// GodotOceanWaves normal maps contain horizontal-displacement-corrected gradients.
		float map_size = float(textureSize(wave_normals, 0).x);
		for (int i = 0; i < 3; i++) {
			vec4 scales = map_scales[i];
			vec3 uvw = vec3(swell_xz * scales.xy, float(i));
			float ppm = map_size * min(scales.x, scales.y);
			if (scales.w == 0.0) { continue; }
			vec4 wave_sample = texture(wave_normals, uvw);
			vec2 gradient = wave_sample.xy;
			breaking_foam = max(breaking_foam, wave_sample.a * scales.z);
			if (ppm < 10.0) {
				gradient = mix(texture_bicubic(wave_normals, uvw).xy, gradient, ppm * 0.1);
			}
			ambient_slope += gradient * scales.w;
			if (scales.z > 0.0) {
				vec3 ahead = uvw + vec3(toward_sun * scales.xy, 0.0);
				rise += (texture(displacements, ahead).y - texture(displacements, uvw).y) * scales.z;
			}
		}
		ambient_slope *= mix(0.015, 1.0, exp(-length(VERTEX.xz) * 0.0175));
	} else {
		// Bend only the short crests so similar headings don't draw parallel
		// lines across the whole surface. Filter in the warped coordinates too.
		vec2 gust = (xz + vec2(-0.08, 0.06) * water_phase) * 2.6;
		vec2 eddy = (xz + vec2(-0.04, 0.09) * water_phase) * 21.0;
		vec2 drift = vec2(foam_noise(gust), foam_noise(gust + vec2(7.3, 4.8))) - 0.5;
		vec2 curl = vec2(foam_noise(eddy), foam_noise(eddy + vec2(3.6, 9.1))) - 0.5;
		vec2 short_xz = xz + 0.14 * drift + 0.035 * curl;
		vec2 short_du = dFdx(short_xz);
		vec2 short_dv = dFdy(short_xz);
		vec2 gust_strength = (drift + 0.6 * curl) * (1.0 - distant);
		// The longest short wave follows the wind. Carry patches across the
		// surface in that direction, leaving quieter water between gusts.
		vec2 wind = wave_shape[12].xy;
		vec2 fetch = vec2(dot(xz, wind) - 0.38 * water_phase, dot(xz, vec2(-wind.y, wind.x)));
		float breeze = foam_noise(fetch * vec2(1.65, 0.96) + 0.35 * drift);
		float strength = mix(0.24, 1.14, smoothstep(0.25, 0.68, breeze));
		strength = mix(strength, 1.0, distant);
		float curvature = 0.0;
		float ridge_gain = 1.0;
		for (int i = 0; i < 24; i++) {
			vec4 w = wave_band[i];
			bool fine = i >= 12;
			float phase = dot(w.xy, fine ? short_xz : swell_xz) - w.w * water_phase + wave_shape[i].z;
			float footprint = abs(dot(w.xy, fine ? short_du : du)) + abs(dot(w.xy, fine ? short_dv : dv));
			float weight = 1.0 - smoothstep(0.55, 2.8, footprint);
			// Let crossing wave trains trade strength across the moving gusts.
			float envelope = fine ? strength * max(0.0, 1.0 + dot(gust_strength, wave_shape[i].xy)) : 1.0;
			vec2 slope = w.z * w.xy * envelope;
			if (!fine) {
				float s = sin(phase);
				float crest = wave_shape[i].w;
				slope *= 1.0 + 2.0 * crest * s;
				curvature += weight * w.z * dot(w.xy, w.xy) * (s + 2.0 * crest * (2.0 * s * s - 1.0));
				float ahead = sin(phase + dot(w.xy, toward_sun));
				rise += w.z * (swell_profile(ahead, crest) - swell_profile(s, crest));
			} else if (i < 15) {
				// The longest short-wave band folds the swell into smaller ridges.
				curvature += weight * dot(slope, w.xy) * sin(phase);
			} else {
				// Concentrate capillary detail on convex ridges. Use the same
				// multiplier for resolved and filtered slopes as the camera moves.
				if (i == 15) {
					float ridge = smoothstep(-0.35, 0.72, curvature);
					ridge_gain = mix(mix(0.62, 1.64, ridge), 1.0, distant);
				}
				slope *= ridge_gain;
				// Keep a steep shoulder on resolved ripples. Its second harmonic
				// reaches the pixel limit twice as soon as the base frequency.
				float shoulder = 0.34 * (1.0 - smoothstep(0.55, 2.8, 2.0 * footprint));
				slope *= (1.0 + 2.0 * shoulder * sin(phase)) * inversesqrt(1.0 + shoulder * shoulder);
			}
			ambient_slope += weight * slope * cos(phase);
			unresolved += 0.5 * (1.0 - weight * weight) * dot(slope, slope);
		}
	}
	float depth_weight = smoothstep(0.05, 0.45, h);
	float clearance = sun_direction_world.y - depth_weight * rise / reach;
	float penumbra = max(0.001, sun_radius_rad + sqrt(unresolved));
	sun_visibility = smoothstep(-penumbra, penumbra, clearance);
	if (crest_live) { sun_visibility *= 1.0 - scatter_field.a; }
	vec3 n = normalize(vec3(-ambient_slope.x, 1.0, -ambient_slope.y));
	n = normalize(mix(vec3(0.0, 1.0, 0.0), n, depth_weight));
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
			float depth_weight = entry_depth_weight(h);
			vec2 entry_slope = vec2(dx.g, dz.g) * 0.128 / texel_m * depth_weight;
			if (splash_foam_count > 0) {
				entry_focus = smoothstep(0.024, 0.135, length(entry_slope));
			}
			vec3 ripple_n = vec3(-slope.x - entry_slope.x, 0.0, -slope.y - entry_slope.y);
			view_n = normalize(view_n + (VIEW_MATRIX * vec4(ripple_n, 0.0)).xyz);
			vec4 ripple_sample = texture(height_field, ruv);
			float crest = (ripple_sample.r - 0.5) * 0.04 * fine_weight;
			transient_foam = (ripple_sample.b - 0.5) * 2.0;
			float breaking = (1.0 - ripple_sample.a) * 2.0 * depth_weight;
			if (native_sea && flow_active) {
				vec2 uv = (xz - flow_origin) / ripple_rect.zw;
				vec4 q = texture(flow_field, uv);
				vec4 transport = texture(flow_transport, uv);
				float water = max(0.025, min(h, active_depth) + q.x);
				float air = clamp(q.a / water, 0.0, 1.0) * depth_weight;
				vec2 velocity = q.yz / water;
				float steep = smoothstep(0.06, 0.36, length(entry_slope));
				float fold = smoothstep(0.24, 2.6, transport.w);
				float shear = smoothstep(0.4, 3.5, abs(transport.z));
				contact_load = smoothstep(0.008, 0.08, air);
				if (air > 0.003) {
					vec2 advected = xz - transport.xy;
					vec2 warp = vec2(foam_noise(advected * 5.5), foam_noise(advected * 5.5 + 9.7)) - 0.5;
					vec2 cells = foam_cells((advected + 0.052 * warp) * 11.0);
					float film = 1.0 - smoothstep(0.028, 0.17, cells.y);
					float pores = foam_noise((advected + 0.011 * warp) * 64.0);
					float mask = foam_noise(advected * 8.5 + warp + 0.1 * velocity);
					// Separate the two aerated side streams from the clear return flow.
					float pocket = foam_noise(advected * 3.8 + 0.62 * warp);
					float density = air * (0.5 + 0.85 * shear + 0.65 * fold);
					float breakup = smoothstep(0.39, 0.63, 0.57 * pocket + 0.43 * mask + 0.12 * shear);
					float coverage = smoothstep(0.03, 0.35, density) * breakup;
					float fresh = smoothstep(0.27, 0.62, air) * (0.48 + 0.52 * fold);
					float edges = film * (0.28 + 0.54 * shear);
					float froth = smoothstep(0.54, 0.79, pores + 0.24 * steep);
					wake_fleck = coverage * (0.32 + edges + 0.77 * froth) + fresh * (0.09 + 0.54 * breakup);
					vec2 capillary = 0.12 * coverage * warp;
					view_n = normalize(view_n + VIEW_MATRIX[0].xyz * capillary.x + VIEW_MATRIX[2].xyz * capillary.y);
					wake_sheen = 0.07 * coverage * (shear + fold);
					entry_focus = max(entry_focus, coverage * steep);
				}
			} else if (flow_active) {
				float face = dot(entry_slope, vec2(-0.54,0.84));
				float crest_edge = smoothstep(0.03,0.19,length(entry_slope));
				float raised = smoothstep(0.48,0.59,ripple_sample.g);
				wake_sheen = clamp(face * 0.86, -0.18, 0.17) + 0.062 * raised * crest_edge;
			}
			if (!native_sea && breaking > 0.005) {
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
			ripple_light = native_sea ? 0.0 : clamp(dot(slope, vec2(0.60, -0.80)) + max(0.0, crest) * 16.0,
				-0.09, 0.19);
		}
	}

	vec3 view_dir = normalize(VERTEX);
	float cos_theta = dot(view_n, view_dir);
	NORMAL = view_n;
	METALLIC = 0.0;
	ALPHA = 1.0;
	// Integrate the resolved normal variation across one pixel as well.
	vec3 nx = dFdx(view_n);
	vec3 ny = dFdy(view_n);
	slope_variance = unresolved + (dot(nx, nx) + dot(ny, ny)) / 12.0;
	clear_fraction = 0.0;
	local_f0 = 0.0;
	sunset_weight = 0.0;
	reflected_elevation = 0.0;
	if (!FRONT_FACING) {
		float critical = sqrt(1.0 - 1.0 / (1.333 * 1.333));
		float width = max(0.003, fwidth(cos_theta));
		float win = smoothstep(critical - width, critical + width, cos_theta);
		vec3 internal = deep_tint.rgb;
		if (win < 1.0) {
			internal = screen_space_reflect(VERTEX, reflect(view_dir, view_n),
					PROJECTION_MATRIX, INV_PROJECTION_MATRIX, deep_tint.rgb);
		}
		// Trace the ray leaving water. Use the sky when the refracted
		// direction leaves the captured image or intersects a submerged object.
		vec3 transmitted = sky_reflection.rgb;
		if (win > 0.0) {
			vec3 ray = refract(view_dir, -view_n, 1.333);
			vec4 clip = PROJECTION_MATRIX * vec4(VERTEX + 12.0 * ray, 1.0);
			vec2 uv = 0.5 + 0.5 * clip.xy / max(0.001, clip.w);
			vec2 edge = min(uv, 1.0 - uv);
			float blend = smoothstep(0.0, 0.08, min(edge.x, edge.y));
			if (blend > 0.0) {
				float depth = textureLod(depth_tex, uv, 0.0).r;
				vec3 scene = position_from_depth(uv, depth, INV_PROJECTION_MATRIX);
				float y = (INV_VIEW_MATRIX * vec4(scene, 1.0)).y;
				transmitted = mix(transmitted, texture(screen_tex, uv).rgb, blend * step(water_level, y));
			}
		}
		ALBEDO = vec3(0.0);
		EMISSION = mix(internal, transmitted, win);
		ROUGHNESS = mix(0.05, 0.3, win);
		SPECULAR = 0.0;
	} else {
		float scene_d = textureLod(depth_tex, SCREEN_UV, 0.0).r;
		vec3 scene_v = position_from_depth(SCREEN_UV, scene_d, INV_PROJECTION_MATRIX);
		float L = length(scene_v - VERTEX);

		vec3 k = absorption_ratio * (2.3 / clarity_m);
		if (crest_live) { k = extinction.rgb + scatter_field.rgb; }
		vec3 T = exp(-k * L);
		vec3 body = mix(lagoon.rgb, channel.rgb, smoothstep(0.15, 0.90, h));
		body = mix(body, offshore.rgb, smoothstep(0.90, 1.85, h));
		if (crest_live) {
			body = mix(body, scatter_field.rgb / max(k, vec3(0.0001)), 0.5) * (1.0 - extinction.a);
			body = mix(body, paint.rgb, max(0.0, paint.a));
		}

		vec3 flat_normal = VIEW_MATRIX[1].xyz;
		vec2 screen_tilt = (view_n.xy - flat_normal.xy) * vec2(1.0, -1.0);
		float refract_scale = refraction_m * min(4.0, 8.0 * L) / max(1.0, -VERTEX.z * 0.23);
		vec2 refracted_uv = clamp(SCREEN_UV - screen_tilt * refract_scale, vec2(0.0), vec2(1.0));
		// Keep the colour and caustic receiver on the same side of foreground silhouettes.
		float receiver_d = textureLod(depth_tex, refracted_uv, 0.0).r;
		if (receiver_d > FRAGCOORD.z) {
			refracted_uv = SCREEN_UV;
			receiver_d = scene_d;
		}
		vec3 receiver_color = texture(screen_tex, refracted_uv).rgb;
		if (caustic_strength > 0.0 && h > 0.045 && scene_d > 0.0
				&& receiver_d > 0.0 && receiver_d < FRAGCOORD.z) {
			// Check the straight view as well so refraction cannot move caustics onto the beach.
			float visible_depth = water_level - (INV_VIEW_MATRIX * vec4(scene_v, 1.0)).y;
			float shore_depth = min(h, visible_depth);
			if (shore_depth > 0.045) {
				vec3 receiver_v = position_from_depth(refracted_uv, receiver_d, INV_PROJECTION_MATRIX);
				vec3 receiver = (INV_VIEW_MATRIX * vec4(receiver_v, 1.0)).xyz;
				float caustic = seabed_caustics(receiver, shore_depth);
				receiver_color *= 1.0 + caustic + max(0.0, caustic) * (1.65 * entry_focus);
			}
		}
		// Against a low sun, separate the darker sky fill from the bright
		// radiance around the sun. Keep the refracted scene and foam intact.
		vec3 look = (INV_VIEW_MATRIX * vec4(view_dir, 0.0)).xyz;
		float low_sun = 1.0 - smoothstep(0.27, 0.58, sun_direction_world.y);
		float backlit = smoothstep(0.40, 0.80, dot(look.xz, sun_direction_world.xz));
		sunset_weight = low_sun * backlit * (1.0 - caustic_overcast)
				* (1.0 - smoothstep(0.38, 0.76, -look.y));
		float open_water = sunset_weight * smoothstep(0.20, 0.95, h);
		vec3 fill = mix(vec3(1.0), vec3(0.18, 0.22, 0.30), open_water);
		vec3 col = receiver_color * T + body * (1.0 - T) * scatter * fill;

		float NdotV = clamp(-cos_theta, 0.0, 1.0);
		float F = water_fresnel(NdotV);

		vec3 reflected = reflect(view_dir, view_n);
		reflected_elevation = dot(reflected, flat_normal);
		vec3 refl;
		if (planar_enabled) {
			// Project the reflected sightline back into the flat mirror camera.
			// Keep the horizon and shore from smearing off the viewport edges.
			vec3 ray = reflect(reflected, flat_normal);
			vec4 projected = PROJECTION_MATRIX * vec4(ray, 0.0);
			vec2 plane_uv = projected.xy / max(0.05, projected.w) * 0.5 + 0.5;
			vec2 bend = (plane_uv - SCREEN_UV) * vec2(-1.0, 1.0);
			float grazing = 1.0 - smoothstep(0.10, 0.64, abs(dot(flat_normal, view_dir)));
			bend *= mix(0.22, 0.62, grazing);
			bend /= 1.0 + length(bend) * 3.0;
			vec2 ruv = vec2(1.0 - SCREEN_UV.x, SCREEN_UV.y) + bend;
			// Keep resolved edges narrow. Widen the filter as slopes become subpixel.
			float blur = 0.001 + grazing * (0.010 * distant + 0.50 * sqrt(unresolved));
			vec2 a = vec2(0.57, 0.84) * blur;
			vec2 b = vec2(-0.70, 0.48) * blur;
			refl = 0.28 * texture(reflect_tex, ruv).rgb
					+ 0.18 * (texture(reflect_tex, ruv+a).rgb + texture(reflect_tex, ruv-a).rgb
							+ texture(reflect_tex, ruv+b).rgb + texture(reflect_tex, ruv-b).rgb);
		} else {
			refl = screen_space_reflect(VERTEX, reflected, PROJECTION_MATRIX, INV_PROJECTION_MATRIX, sky_reflection.rgb);
		}

		col = mix(col, refl * fill, clamp(F * reflection_strength, 0.0, 1.0));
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
		if (native_sea && flow_active) {
			contact_foam *= mix(0.24, 0.86, contact_load);
		} else if (flow_active && contact_load > 0.0 && contact_foam > 0.0) {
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
		foam = max(foam, breaking_foam * sea_whitecaps);
		foam = clamp(foam * erosion, 0.0, 1.0) * foam_strength;
		if (crest_live) {
			// Crest WhiteFoamTexture with the Water shader graph's scale and feather.
			float lod = clamp(log2(max(1.0, max(abs(swell_xz.x), abs(swell_xz.y)) / 4.0)), 0.0, 7.0);
			float scale = 2.0 * exp2(floor(lod));
			float blend = clamp((fract(lod) - 0.15) / 0.7, 0.0, 1.0);
			float black = clamp(1.0 - breaking_foam, 0.0, 1.0);
			float near_tex = texture(crest_foam_pattern, swell_xz / scale).r;
			float far_tex = texture(crest_foam_pattern, swell_xz / (2.0 * scale)).r;
			foam = smoothstep(black, black + 0.75, mix(near_tex, far_tex, blend)) * foam_strength;
		}

		float vista = smoothstep(14.0, 62.0, length(VERTEX));
		col = mix(col, horizon_haze.rgb, vista * 0.42);
		vec3 front_col = mix(col, foam_color.rgb, foam);
		vec3 wash_color = mix(foam_color.rgb, lagoon.rgb, 0.22);
		front_col = mix(front_col, wash_color, min(1.0, wash_foam) * (1.0 - clamp(foam, 0.0, 1.0)));
		float foam_amount = clamp(max(foam, wash_foam), 0.0, 1.0);
		// The mirror or screen-space fallback already supplies reflected sky.
		// Only foam still needs the engine's environment reflection.
		RADIANCE = vec4(0.0, 0.0, 0.0, 1.0 - foam_amount);
		clear_fraction = 1.0 - foam_amount;
		ALBEDO = front_col;
		EMISSION = vec3(0.04, 0.85, 1.0) * sea_glow * max(crest_foam, wash_foam);
		ROUGHNESS = mix(0.14 + min(0.18, 2.6 * sqrt(unresolved)), 0.55, foam_amount);
		SPECULAR = mix(0.14, 0.18, foam_amount);
		local_f0 = 0.16 * SPECULAR * SPECULAR;
		if (sea_debug > 0) {
			vec2 uv = (xz - flow_origin) / ripple_rect.zw;
			vec4 q = vec4(0.0);
			if (flow_active && all(greaterThanEqual(uv, vec2(0))) && all(lessThan(uv, vec2(1)))) {
				q = texture(flow_field, uv);
			}
			float signal = sea_debug == 1 ? ambient_height * 5.0 : q.x * 12.0;
			vec3 debug_color = vec3(max(0.0, -signal), 0.08, max(0.0, signal));
			if (sea_debug == 3) {
				vec2 v = q.yz / max(0.025, min(h, sea_stream.z) + q.x);
				debug_color = vec3(0.25 + v * 0.25, length(v));
			} else if (sea_debug == 4) {
				debug_color = vec3(sea_body.w, contact_load, 0.0) *
					(1.0 - smoothstep(0.0, 0.1, abs(length(xz - sea_body.xy) - sea_body.z)));
			} else if (sea_debug == 5) {
				debug_color = abs(sea_force) * (1.0 - smoothstep(sea_body.z, sea_body.z + 0.1, length(xz - sea_body.xy)));
			} else if (sea_debug == 6) {
				debug_color = vec3(foam_amount);
			}
			ALBEDO = vec3(0.0);
			EMISSION = debug_color;
			SPECULAR = 0.0;
			clear_fraction = 0.0;
		}
	}
}

// Approximate the solar disc in half-vector space. A uniform disc has
// variance r²/4 per axis. Reflection halves the angle in the incidence
// plane, while the transverse axis also stretches at grazing incidence.
float sun_glint(vec3 n, vec3 h, vec3 axis, float vh, float variance) {
	// Include the soft halo around the sun and a floor for finer capillary waves.
	float disc = sun_radius_rad * sun_radius_rad / 16.0;
	float resolved = 1.0 - smoothstep(0.00002, 0.0007, variance);
	vec2 core = vec2(mix(0.00025, 0.000022, resolved))
			+ (disc + mix(0.000055, 0.000012, resolved)) * vec2(1.0, 1.0 / max(vh * vh, 0.001));
	vec2 spread = core + (0.5 * variance + 0.0015 * caustic_overcast);
	float nh = max(dot(n, h), 0.0);
	float along = dot(n, axis);
	float in_plane = along * along / max(dot(axis, axis), 0.00001);
	float across = max(0.0, 1.0 - nh * nh - in_plane);
	vec2 slope2 = vec2(in_plane, across) / max(0.001, nh * nh);
	float radius2 = 0.5 * dot(slope2, 1.0 / spread);
	float profile = mix(exp(-radius2), 1.0 / (1.0 + radius2 * radius2 * radius2), resolved);
	float peak = sqrt((core.x * core.y) / (spread.x * spread.y));
	return 7.0 * water_fresnel(vh) * peak * profile;
}

void light() {
	// Custom lighting replaces both direct terms. Keep Lambert diffuse on
	// the water and foam, and use the engine's per-light shadow attenuation.
	float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float nv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 sum = LIGHT + VIEW;
	vec3 h = sum * inversesqrt(max(0.000001, dot(sum, sum)));
	float vh = clamp(dot(VIEW, h), 0.0, 1.0);
	vec3 incident = LIGHT_COLOR * (ATTENUATION / PI);
	DIFFUSE_LIGHT += incident * nl;
	if (LIGHT_IS_DIRECTIONAL) {
		float glint = sun_glint(NORMAL, h, VIEW - LIGHT, vh, slope_variance);
		// Extend the key into the surrounding warm sky in reflection space.
		// The same shadow and foam coverage apply to the whole profile.
		vec3 offset = reflect(-VIEW, NORMAL) - LIGHT;
		float separation = dot(offset, offset);
		// The bright strip of sky spans a wider angle along the horizon.
		float altitude = reflected_elevation - sun_direction_world.y;
		float band = 185.0 * separation + 1950.0 * altitude * altitude;
		float rim = 1.0 / (1.0 + band * band * band);
		float soft = smoothstep(0.00005, 0.00065, slope_variance) + caustic_overcast;
		float halo = 0.12 * exp(-86.0 * separation) + 0.60 * mix(rim, exp(-band), min(soft, 1.0));
		glint = mix(glint, glint + halo, sunset_weight);
		vec3 hue = incident / max(0.0001, max(incident.r, max(incident.g, incident.b)));
		incident *= mix(vec3(1.0), mix(hue, sqrt(hue), 0.45), sunset_weight);
		SPECULAR_LIGHT += incident * SPECULAR_AMOUNT * clear_fraction * sun_visibility * glint
				* smoothstep(0.0, 0.05, min(nl, nv));
	} else if (local_f0 > 0.0) {
		// Local lights retain a GGX response independent of the solar disc.
		float alpha = ROUGHNESS * ROUGHNESS;
		float nh = clamp(dot(NORMAL, h), 0.0, 1.0);
		float d = alpha / (1.0 + (alpha * alpha - 1.0) * nh * nh);
		float visibility = 0.5 / max(0.001, mix(2.0 * nl * nv, nl + nv, alpha));
		float f = mix(local_f0, min(1.0, 50.0 * local_f0), pow(1.0 - vh, 5.0));
		SPECULAR_LIGHT += incident * SPECULAR_AMOUNT * nl * d * d * visibility * f;
	}
}
