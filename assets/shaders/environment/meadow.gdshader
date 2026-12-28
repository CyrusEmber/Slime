// Adapted from 2Retr0/GodotGrass 3785bec8, assets/shaders/spatial/grass.gdshader.
// Copyright (c) 2024 Ethan Truong. See GodotGrass.LICENSE.txt.
shader_type spatial;
render_mode cull_disabled, ensure_correct_normals;

instance uniform int terrain_layer : instance_index(0) = 0;
uniform sampler2DArray ground_grid : filter_nearest, repeat_disable;
uniform sampler2D clump_noise : filter_linear_mipmap, repeat_enable;
#ifdef GODOTGRASS_REFERENCE
uniform float blade_scale = 1.0;
#else
#include "res://assets/shaders/environment/weather_surface.gdshaderinc"
#include "res://assets/shaders/environment/weather_wind.gdshaderinc"
#include "res://assets/shaders/environment/grass_contact.gdshaderinc"
#include "res://assets/shaders/environment/water_clip.gdshaderinc"
uniform float blade_scale = 0.80;
#ifndef MEADOW_ROOT_PERIOD
#define MEADOW_ROOT_PERIOD 16.0
#endif
uniform sampler2D root_shadow : filter_linear_mipmap, repeat_enable;
varying flat float shelter;
uniform sampler2D rock_distance : filter_linear, repeat_disable, hint_default_white;
uniform vec4 rock_bounds = vec4(-448.0, -96.0, 512.0, 1.6);
varying vec3 tuft_normal;
#endif
varying flat float patch_light;

#ifdef GODOTGRASS_REFERENCE
uniform vec3 base_color : source_color = vec3(0.05,0.2,0.01);
uniform vec3 tip_color : source_color = vec3(0.5,0.5,0.1);
uniform vec3 subsurface_scattering_color : source_color = vec3(1.0,0.75,0.1);

#endif

// Source: https://www.shadertoy.com/view/Xt3cDn
float hash12(vec2 x) {
	uvec2 p = floatBitsToUint(x);
    p = 1103515245U * ((p >> 1U) ^ (p.yx));
    uint h32 = 1103515245U*((p.x) ^ (p.y >> 3U));
    uint n = h32 ^ (h32 >> 16U);
    return float(n) * (1.0 / float(0xffffffffU));
}

mat3 rotate_x(float angle) {
  float s = sin(angle), c = cos(angle);
  return mat3(vec3(1, 0, 0), vec3(0, c, s), vec3(0, -s, c));
}

mat3 rotate_y(float angle) {
  float s = sin(angle), c = cos(angle);
  return mat3(vec3(c, 0, -s), vec3(0, 1, 0), vec3(s, 0, c));
}


float ease_in_quartic(float x) {
	float a = x*x;
	return a*a;
}

float ease_out_quartic(float x) {
	float a = 1.0 - x;
	float b = a*a;
	return 1.0 - b*b;
}


#ifndef GODOTGRASS_REFERENCE
// Near a rock, subtract the actual root-to-sample distance from each
// clearance bound. Even the largest of these bounds is safe at the root.
float rock_room(vec2 root, out float shrub) {
	vec2 uv = (root - rock_bounds.xy) / rock_bounds.z;
	vec2 field = textureLod(rock_distance, uv, 0.0).rg;
	float clearance = field.r * rock_bounds.w;
	shrub = field.g;
	// Away from the edge the half-diagonal allowance already leaves full growth.
	float room = max(0.0, clearance - 0.16);
	if (clearance > 0.0 && clearance < 0.85) {
		ivec2 size = textureSize(rock_distance, 0);
		vec2 pixel = uv * vec2(size) - 0.5;
		float pitch = rock_bounds.z / float(size.x);
		for (int y = 0; y < 2; y++) {
			for (int x = 0; x < 2; x++) {
				ivec2 cell = clamp(ivec2(floor(pixel)) + ivec2(x, y), ivec2(0), size - ivec2(1));
				float bound = texelFetch(rock_distance, cell, 0).r * rock_bounds.w;
				room = max(room, bound - length(pixel - vec2(cell)) * pitch - 0.01);
			}
		}
	}
	return room;
}

// Terrain slices are stored in row-major order. Cross tile boundaries when
// checking the edge of a meadow so internal seams stay at full height.
float neighbor_cover(ivec2 cell, int layer) {
	ivec3 grid = textureSize(ground_grid, 0);
	if (all(greaterThanEqual(cell, ivec2(0))) && all(lessThan(cell, grid.xy))) {
		return step(0.5, texelFetch(ground_grid, ivec3(cell, layer), 0).w);
	}
	int side = int(sqrt(float(grid.z)));
	ivec2 tile = ivec2(layer % side, layer / side);
	ivec2 global_cell = tile * grid.xy + cell;
	if (any(lessThan(global_cell, ivec2(0))) || any(greaterThanEqual(global_cell, grid.xy * side))) {
		return 0.0;
	}
	ivec2 neighbor = global_cell / grid.xy;
	return step(0.5, texelFetch(ground_grid, ivec3(global_cell % grid.xy, neighbor.y * side + neighbor.x), 0).w);
}

// Return the radial offset and seed of the closest tuft. World-space roots
// keep the fans continuous across terrain tiles and independent of the camera.
vec3 meadow_tuft(vec2 root) {
	vec2 p = root / 0.82;
	vec2 cell = floor(p);
	vec3 best = vec3(2.0);
	for (int z = -1; z <= 1; z++) {
		for (int x = -1; x <= 1; x++) {
			vec2 id = cell + vec2(ivec2(x, z));
			float seed = hash12(id + vec2(183.7, 91.3));
			vec2 jitter = fract(seed * vec2(103.1, 271.7)) - 0.5;
			vec2 delta = p - (id + 0.5 + jitter * 0.64);
			if (dot(delta, delta) < dot(best.xy, best.xy)) {
				best = vec3(delta, seed);
			}
		}
	}
	return best;
}
#endif

void vertex() {
	// Each texel describes the tangent plane of one 0.8 m ground sample.
	ivec2 local = ivec2(INSTANCE_CUSTOM.zw);
	vec4 ground = texelFetch(ground_grid, ivec3(local, terrain_layer), 0);
	vec3 root = MODEL_MATRIX[3].xyz;
	root.y += ground.x + dot(INSTANCE_CUSTOM.xy, ground.yz);
	vec3 offset = root - (IN_SHADOW_PASS ? MAIN_CAM_INV_VIEW_MATRIX[3].xyz : CAMERA_POSITION_WORLD);
	float d = length(offset);
	// Cull whole blades before the tuft search, wind and rock lookups. Keep a
	// conservative radius for rotation, view widening and perspective divide.
	vec4 clip = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(root, 1.0));
	vec2 extent = abs(vec2(PROJECTION_MATRIX[0][0], PROJECTION_MATRIX[1][1]));
	vec2 margin = (1.1 * blade_scale + 0.12) * (extent + abs(PROJECTION_MATRIX[2][3]));
	bool outside = any(greaterThan(abs(clip.xy), vec2(clip.w) + margin));
	#ifndef GODOTGRASS_REFERENCE
	// Dry meadow roots clear the shore plane. Reject the whole blade here
	// so ordinary opaque fragments remain eligible for early depth testing.
	outside = outside || (!IN_SHADOW_PASS && outside_shore_mirror(CAMERA_VISIBLE_LAYERS, root.y));
#endif
	if (ground.w < 0.5 || d >= (IN_SHADOW_PASS ? 11.0 : 22.0) || outside) {
		VERTEX = vec3(0.0);
	} else {
		float hash0 = hash12(root.xz);
		float hash1 = hash12(-root.zx);
		float clump0 = textureLod(clump_noise, root.zx * 0.075, 0.0).r;
		float clump2 = textureLod(clump_noise, -root.zx * 0.035, 0.0).r;
#ifdef GODOTGRASS_REFERENCE
		float height = mix(0.4, 2.0, mix(hash0, clump0, 0.8));
		VERTEX.x *= mix(0.6, 1.0, hash1) * (1.0 + min(ease_in_quartic(0.033*d), 75.0));
		VERTEX.y *= height * blade_scale;
		mat3 turn = rotate_y((mix(-0.15, 0.15, hash0) + clump2 * 0.5) * TAU);
		mat3 bend = rotate_x(mix(0.12, 0.25, hash1 + height * 0.1) * PI * (1.0 - UV.y));
#else
		vec3 tuft = meadow_tuft(root.xz);
		float crown = 1.0 - smoothstep(0.05, 0.64, length(tuft.xy));
		// Broad changes in lay continue across tuft and terrain boundaries.
		float h = 1.0 - UV.y;
		float sweep = sin(dot(root.xz, vec2(0.91, 1.45)) + 4.0 * clump2);
		float growth = 0.64 * clump0 + 0.24 * crown + 0.12 * tuft.z;
		// Use the same stable root selection for visible blades and their shadows.
		float vigor = clamp(2.0 - ground.w, 0.0, 1.0);
		float woods = min(1.0, (1.0 - vigor) / 0.30);
		float density_limit = smoothstep(0.0, 0.78, vigor);
		float keep = smoothstep(hash0 - 0.09, hash0, density_limit);
		float lush = smoothstep(0.35, 0.76, growth + 0.16 * (clump2 - 0.5));
		float height = (0.84 + 0.32 * lush + 0.12 * crown + 0.12 * (hash0 - 0.5)) * vigor;
		float shrub;
		float room = rock_room(root.xz, shrub);
		// Shorten the outer half-cell at sand and path edges without moving roots.
		vec2 delta = INSTANCE_CUSTOM.xy;
		ivec2 toward = ivec2(sign(delta));
		vec2 open_edge = vec2(1.0 - neighbor_cover(local + ivec2(toward.x, 0), terrain_layer),
				1.0 - neighbor_cover(local + ivec2(0, toward.y), terrain_layer));
		vec2 reach = open_edge * abs(delta);
		float edge = smoothstep(0.0, 0.40, max(reach.x, reach.y));
		float scale = keep * min(mix(1.0, 0.29 + 0.15 * hash0, edge), 1.0 - shrub);
		// The 12.5 cm mip measures nearby root coverage. Short blades near
		// a path or stone have more open sky than the centre of a tall tuft.
		float density = textureLod(root_shadow, root.xz / MEADOW_ROOT_PERIOD, 2.0).r;
		float packed_roots = smoothstep(0.22, 0.56, density);
		shelter = scale * smoothstep(0.0, 0.32, room)
				* (0.20 + 0.32 * crown + 0.32 * packed_roots + 0.16 * lush);
		VERTEX.y *= height * blade_scale * scale;
		VERTEX.x *= sqrt(scale) * mix(0.39, 0.56, hash1) * (0.88 + 0.12 * sin(PI * h));
		// A thin leaf transmits light along its edges. Cast just the central
		// strip so overlapping blades leave gaps for the filtered sunlight.
		if (IN_SHADOW_PASS) {
			VERTEX.x *= 0.80 * (1.0 - smoothstep(6.0, 11.0, d));
		}
		float heading = -1.90 + 1.45 * (clump2 - 0.5) + 0.70 * sweep;
		vec2 axis = vec2(sin(heading), cos(heading));
		float spread = dot(tuft.xy, vec2(axis.y, -axis.x));
		mat3 turn = rotate_y(heading + 0.48 * spread + (hash0 - 0.5) * 0.44);
		float arc = 0.41 + 0.21 * growth + 0.13 * sweep + 0.12 * (hash1 - 0.5);
		mat3 bend = rotate_x(arc * h * (0.60 + 0.40 * h));
		// The rolling surface catches light over many blades at once.
		vec2 slope = -ground.yz + axis * (0.23 + 0.16 * sweep) + tuft.xy * 0.16;
		tuft_normal = normalize(vec3(slope.x, 1.0, slope.y));
		patch_light = 0.14 + 0.34 * growth + 0.24 * lush + 0.16 * sweep + 0.12 * clump2
				+ 0.05 * (hash1 - 0.5) - 0.15 * woods - 0.09 * edge;
#endif
		float side = sign(round((turn * VERTEX).x * 1e6));
		float width = abs(VERTEX.x);
		VERTEX = turn * bend * VERTEX;
		NORMAL = turn * bend * NORMAL;
#ifndef GODOTGRASS_REFERENCE
		// GodotGrass offsets turbulence by squared blade height. Sampling
		// the passing gust at an earlier phase keeps the tree gust clock intact.
		if (h > 0.0 && weather_submerged < 0.5) {
			float lag = h * h * mix(0.035, 0.075, tuft.z);
			vec2 sample_at = root.xz + weather_bend.xy * lag;
			vec2 push = wind_displacement(sample_at, VERTEX.y, 0.46, wind_response, wind_stiffness).xz;
			// Rotate around the planted root so a crosswind cannot stretch a blade.
			float strength = length(push);
			vec2 along = push / max(strength, 0.00001);
			float angle = strength * h * mix(1.95, 2.25, tuft.z);
			float c = cos(angle), s = sin(angle);
			float projected = dot(VERTEX.xz, along);
			VERTEX.xz += along * ((c - 1.0) * projected + s * VERTEX.y);
			VERTEX.y = c * VERTEX.y - s * projected;
			tuft_normal.xz += push * (h * 0.60);
		}
#endif
		// Grazing-angle widening is a screen correction, not casting geometry.
		if (!IN_SHADOW_PASS) {
			float grazing = 1.0 - abs(dot(NORMAL, normalize(offset)));
			VERTEX += INV_VIEW_MATRIX[0].xyz * ease_in_quartic(grazing) * width * side;
		}
#ifndef GODOTGRASS_REFERENCE
		// Let short blades grow upright close to the stone. Cap lateral reach
		// after both wind and view widening, independently of blade height.
		float sprout = sqrt(min(1.0, room * mix(2.2, 4.5, hash0)));
		VERTEX.y *= sprout;
		VERTEX = bend_grass(root, VERTEX);
		VERTEX.xz *= min(sqrt(sprout), room / max(length(VERTEX.xz), 0.001));
#endif
		VERTEX *= 1.0 - smoothstep(12.0, 22.0, d);
		VERTEX.y += root.y - MODEL_MATRIX[3].y;
	}
}

#ifdef GODOTGRASS_REFERENCE
void fragment() {
	float fog_factor = exp(-length(VERTEX)*0.017);
	mat3 normal_offset = rotate_y(mix(-0.12, 0.12, UV.x)*PI);
	NORMAL = normalize(normal_offset * NORMAL);
	// Blend grass normal with terrain normal based on distance (assumes up is 0,1,0!)
	NORMAL = mix(vec3(0,1,0), NORMAL, fog_factor);

	float height_factor = 1.0 - UV.y;
	ALBEDO = mix(base_color, tip_color, ease_in_quartic(height_factor));
	ALBEDO *= mix(0.1, 1.0, height_factor*height_factor); // AO
	// Color becomes more uniform as distance increases
	ALBEDO = mix(mix(base_color, tip_color, 0.5)*0.5, ALBEDO, fog_factor);

	//AO = mix(0.1, 1.0, height_factor*height_factor); // Note: This looks better but is only visible when shadows are enabled!
	ROUGHNESS = mix(1.0, 0.4, ease_out_quartic(height_factor));
	ANISOTROPY = 0.85;
}

void light() {
	float diffuse_factor = pow(4.0, dot(NORMAL, LIGHT)) / 4.0; // Diffuse never drops to 0 to simulate ambient bounces
	float sss_factor = max(-dot(VIEW, LIGHT), 0.0) * 0.5;
	DIFFUSE_LIGHT += (diffuse_factor + sss_factor*subsurface_scattering_color) * ATTENUATION * LIGHT_COLOR;
	SPECULAR_LIGHT *= diffuse_factor;
}
#else

// Both ends of the gradient use the island pine hue at different values.
uniform vec3 meadow_green : source_color = vec3(0.22, 0.355, 0.125);
uniform vec3 sunlit_green : source_color = vec3(0.49, 0.67, 0.36);
uniform float root_shade : hint_range(0.0, 1.0) = 1.0;
varying float transmission;

void fragment() {
	vec3 p = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = 1.0 - UV.y;
	// Share the meadow's lighting across both sides of every blade.
	vec3 up = VIEW_MATRIX[1].xyz;
	NORMAL = normalize(mat3(VIEW_MATRIX) * tuft_normal);
	float tip = smoothstep(0.48, 1.0, h);
	transmission = mix(0.32, 0.55, h);
	vec3 tint = mix(meadow_green, sunlit_green, smoothstep(0.18, 0.88, patch_light));
	vec3 base = tint * (0.67 + 0.33 * smoothstep(0.0, 0.72, h) + tip * 0.09);
	float contact = 0.25 * (1.0 - smoothstep(0.0, 0.35, h));
	float overlap = 0.46 * shelter * (1.0 - smoothstep(0.06, 0.81, h));
	base *= (1.0 - root_shade * contact) * (1.0 - root_shade * overlap);
#ifdef DRY_VEGETATION
	vec2 surface = vec2(0.0);
#else
	vec2 surface = surface_history(p, dot(NORMAL, up), p.xz);
#endif
	ALBEDO = snowy_color(base * mix(1.0, 0.95, surface.x), surface.y * smoothstep(0.1, 0.55, h));
	ALBEDO *= cloud_transmission(p);
	BACKLIGHT = ALBEDO * (0.12 + 0.19 * tip);
	ROUGHNESS = mix(0.86, 0.74, surface.x);
	SPECULAR = mix(0.14, 0.38, surface.x);
}

// Keep filtered penumbrae. Thin tips transmit more light than sheltered roots.
void light() {
	float visibility = ATTENUATION;
	if (LIGHT_IS_DIRECTIONAL) {
		visibility = mix(transmission, 1.0, ATTENUATION);
	}
	float tone = smoothstep(-0.16, 0.91, dot(NORMAL, LIGHT));
	DIFFUSE_LIGHT = max(DIFFUSE_LIGHT, LIGHT_COLOR * (visibility * tone / PI));
}
#endif
