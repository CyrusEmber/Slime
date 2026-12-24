shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/noise_2d.gdshaderinc"
#include "res://assets/shaders/environment/water_clip.gdshaderinc"
#include "res://assets/shaders/environment/weather_surface.gdshaderinc"
#include "res://assets/shaders/gel_focus.gdshaderinc"

uniform float water_clip_y = 0.0;
uniform float roughness_dry = 0.93;
uniform float roughness_wet = 0.24;
varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (outside_shore_mirror(CAMERA_VISIBLE_LAYERS, world_pos.y)) {
		discard;
	}
	vec3 plane = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	if (dot(plane, NORMAL) < 0.0) {
		plane = -plane;
	}
	// Use the shared surface normal for altitude bands. Facets still
	// catch the light without drawing a staircase across the scree.
	float up = abs((mat3(INV_VIEW_MATRIX) * normalize(mix(NORMAL, plane, 0.28))).y);
	vec2 p = world_pos.xz;
	float field = value_noise(p * 0.39, ISLET_HASH_SCALE);
	float clumps = value_noise(p * 2.7, ISLET_HASH_SCALE);
	float grain = value_noise(p * 17.0, ISLET_HASH_SCALE) * 0.6 + value_noise(p * 41.0, ISLET_HASH_SCALE) * 0.4;
	float height = world_pos.y - water_clip_y;
	float y = height + 0.12 * (clumps - 0.5) + 0.19 * (field - 0.5);
	// The four channels encode the path, canopy, fresh water and lane distance.
	float shade = smoothstep(0.24, 0.96, COLOR.g + (field - 0.5) * 0.25);
	vec3 meadow = mix(vec3(0.60, 0.65, 0.35), vec3(0.28, 0.40, 0.21), shade);
	meadow += 0.047 * (clumps - 0.5) + 0.087 * (field - 0.5);
	vec3 strand = mix(vec3(0.85, 0.70, 0.51), vec3(0.59, 0.55, 0.36), COLOR.b);
	vec3 bed = mix(vec3(0.32, 0.44, 0.46), vec3(0.54, 0.60, 0.56), smoothstep(-2.0, -0.43, y));
	vec3 base = mix(bed, strand, smoothstep(-0.49, 0.08, y));
	base = mix(base, meadow, smoothstep(0.19, 0.85, y + 0.22 * COLOR.b));

	float strata = y + 0.12 * p.x + 0.05 * p.y + field * 0.71 + 0.18 * clumps;
	float seam = value_noise(vec2((p.x + p.y * 0.63) * 0.58, strata * 1.21), ISLET_HASH_SCALE);
	float cliff = 1.0 - smoothstep(0.58, 0.93, up + 0.18 * (field - 0.5));
	float scree = max(smoothstep(12.0, 29.0, y + seam * 3.0), cliff);
	vec3 rock = mix(vec3(0.27, 0.29, 0.32), vec3(0.64, 0.63, 0.58), 0.14 * seam + 0.39 * field + 0.47 * up);
	rock *= 0.94 + 0.06 * smoothstep(0.28, 0.46, seam) + 0.06 * grain;
	base = mix(base, rock, scree * smoothstep(0.4, 1.8, y));
	float path = smoothstep(0.16, 0.83, COLOR.r + 0.41 * (clumps - 0.5) + 0.32 * (grain - 0.5) + 0.27 * (field - 0.5));
	float rut = 1.0 - smoothstep(0.05, 0.23, abs(COLOR.a - 0.55 + (clumps - 0.5) * 0.14));
	vec3 earth = mix(vec3(0.59, 0.44, 0.30), vec3(0.84, 0.71, 0.51), 0.34 * field + 0.31 * grain + 0.35 * COLOR.r);
	earth *= 0.97 + 0.11 * rut - 0.08 * (1.0 - smoothstep(0.25, 0.38, COLOR.a));
	earth = mix(earth, meadow, smoothstep(0.73, 0.96, COLOR.a) * (0.08 + 0.29 * field));
	if (UV.x > 0.005) {
		// Laid stone at shop fronts breaks into packed dirt at the edges.
		vec2 lane = p * vec2(2.36, 3.55) + (clumps - 0.5) * 0.18;
		lane.x += floor(lane.y) * 0.5;
		vec2 edge = abs(fract(lane) - 0.5);
		float face = max(edge.x, edge.y);
		float joint = smoothstep(0.40, 0.49, face);
		float variation = hash_2d(floor(lane), DETAIL_HASH_SCALE);
		vec3 cobble = mix(vec3(0.49, 0.41, 0.36), vec3(0.73, 0.66, 0.56), 0.5 * variation + 0.5 * field);
		cobble *= 1.03 - 0.19 * joint + 0.07 * grain;
		float setts = smoothstep(0.34, 0.82, UV.x * (0.54 + 0.64 * clumps) + 0.18 * (variation - 0.5));
		earth = mix(earth, cobble, setts * (1.0 - smoothstep(0.09, 0.48, max(fwidth(lane.x), fwidth(lane.y)))));
	}
	base = mix(base, earth, path * smoothstep(0.03, 0.39, height));

	vec2 surface = surface_history(world_pos, up, world_pos.xz);
	float wet = max(1.0 - smoothstep(0.02, 0.22, height), surface.x);
	NORMAL = normalize(mix(NORMAL, plane, mix(0.56, 0.71, scree) * (1.0 - wet)));
	vec3 albedo = pow(base, vec3(2.2)) * (0.93 + 0.14 * grain) * (1.0 - 0.32 * wet);
	ALBEDO = snowy_color(albedo, surface.y) * cloud_transmission(world_pos);
	ROUGHNESS = mix(mix(roughness_dry, roughness_wet, wet), 0.89, surface.y);
	SPECULAR = mix(0.22, 0.55, wet * (1.0 - surface.y));
	EMISSION = gel_focus(world_pos, up, ALBEDO) + vec3(0.39, 0.48, 0.56) * drop_splash(world_pos, up);
}
