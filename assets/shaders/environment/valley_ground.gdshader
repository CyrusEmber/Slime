shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/noise_2d.gdshaderinc"
#include "res://assets/shaders/environment/water_clip.gdshaderinc"
#include "res://assets/shaders/environment/weather_surface.gdshaderinc"
#define PUDDLE_RECEIVER
#include "res://assets/shaders/environment/rain_film.gdshaderinc"
#include "res://assets/shaders/environment/swash.gdshaderinc"
#include "res://assets/shaders/gel_focus.gdshaderinc"

uniform float water_clip_y = 0.0;
uniform vec2 swash_center = vec2(0.0);
uniform float swash_width = 0.0;
uniform float roughness_dry = 0.93;
uniform float roughness_wet = 0.24;
#ifndef MEADOW_ROOT_PERIOD
#define MEADOW_ROOT_PERIOD 16.0
#endif
uniform sampler2D root_shadow : filter_linear_mipmap, repeat_enable;
uniform sampler2DArray cover_grid : filter_nearest, repeat_disable;
uniform sampler2D rock_distance : filter_linear, repeat_disable, hint_default_white;
uniform vec4 rock_bounds = vec4(0.0);
// 2 m tile, stored as data: palette RGB + AO, then signed normal XZ + roughness + litter mask.
uniform sampler2DArray litter : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float root_shade : hint_range(0.0, 1.0) = 1.0;
uniform float soil_amount : hint_range(0.0, 1.0) = 1.0;
uniform float litter_amount : hint_range(0.0, 1.0) = 1.0;
uniform float litter_relief : hint_range(0.0, 1.0) = 0.72;
varying vec3 world_pos;

// Filter blade coverage across tile seams, including thinning on banks and slopes.
float covered(ivec2 cell, int width, int side) {
	cell = clamp(cell, ivec2(0), ivec2(width * side - 1));
	ivec2 tile = cell / width;
	float sample_a = texelFetch(cover_grid, ivec3(cell % width, tile.y * side + tile.x), 0).a;
	return step(0.5, sample_a) * (2.0 - sample_a);
}

float meadow_cover(vec2 uv) {
	ivec3 size = textureSize(cover_grid, 0);
	int side = int(sqrt(float(size.z)));
	vec2 grid = uv * float(size.x * side) - 0.5;
	ivec2 i = ivec2(floor(grid));
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(grid));
	return mix(mix(covered(i, size.x, side), covered(i + ivec2(1, 0), size.x, side), f.x),
			mix(covered(i + ivec2(0, 1), size.x, side), covered(i + ivec2(1), size.x, side), f.x), f.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (outside_shore_mirror(CAMERA_VISIBLE_LAYERS, world_pos.y)) {
		discard;
	}
	// Shadow maps need the same shoreline cut but only write depth.
	if (!IN_SHADOW_PASS) {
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
		float pixel = length(fwidth(p));
		float grain = mix(value_noise(p * 17.0, ISLET_HASH_SCALE), 0.5, smoothstep(0.02, 0.085, pixel)) * 0.6
				+ mix(value_noise(p * 41.0, ISLET_HASH_SCALE), 0.5, smoothstep(0.009, 0.04, pixel)) * 0.4;
		float tuft = smoothstep(0.27, 0.74, grain + (clumps - 0.5) * 0.62 + (field - 0.5) * 0.38);
		float height = world_pos.y - water_clip_y;
		float y = height + 0.12 * (clumps - 0.5) + 0.19 * (field - 0.5);
		// The four channels encode the path, canopy, fresh water and lane distance.
		float shade = smoothstep(0.24, 0.96, COLOR.g + (field - 0.5) * 0.25);
		// Group the grass into broad washes. Keep fine marks local to each patch.
		float wash = smoothstep(0.24, 0.78, field + 0.20 * (clumps - 0.5));
		vec3 meadow = mix(vec3(0.40, 0.58, 0.27), vec3(0.24, 0.37, 0.15), shade + (1.0 - shade) * 0.38 * (1.0 - wash));
		meadow *= 0.90 + 0.055 * wash + 0.11 * tuft;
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
		// Continue steep outcrops through the waterline without tinting river banks.
		float outcrop = (1.0 - smoothstep(0.63, 0.89, up)) * (1.0 - COLOR.b);
		base = mix(base, rock, max(outcrop, scree * smoothstep(0.4, 1.8, y)));
		float path = smoothstep(0.16, 0.83, COLOR.r + 0.41 * (clumps - 0.5) + 0.32 * (grain - 0.5) + 0.27 * (field - 0.5));
		float rut = 1.0 - smoothstep(0.05, 0.23, abs(COLOR.a - 0.55 + (clumps - 0.5) * 0.14));
		vec3 earth = mix(vec3(0.59, 0.44, 0.30), vec3(0.84, 0.71, 0.51), 0.34 * field + 0.31 * grain + 0.35 * COLOR.r);
		earth *= 0.97 + 0.11 * rut - 0.08 * (1.0 - smoothstep(0.25, 0.38, COLOR.a));
		earth = mix(earth, meadow, smoothstep(0.73, 0.96, COLOR.a) * (0.08 + 0.29 * field));
		float relief = mix(0.003 * tuft + 0.009 * clumps, 0.002 * clumps + 0.006 * rut, path);
		float paving = 0.0;
		if (UV.x > 0.005) {
			// Laid stone at shop fronts breaks into packed dirt at the edges.
			vec2 lane = p * vec2(2.36, 3.55) + (clumps - 0.5) * 0.18;
			// Filter before staggering the rows so the half-stone shift doesn't
			// turn horizontal mortar lines into a dotted pattern.
			vec2 footprint = fwidth(lane);
			lane.x += floor(lane.y) * 0.5;
			vec2 edge = abs(fract(lane) - 0.5);
			float face = max(edge.x, edge.y) + 0.27 * max(0.0, edge.x + edge.y - 0.79);
			float joint = smoothstep(0.425, 0.49, face + 0.049 * (grain - 0.5));
			float bevel = 1.0 - smoothstep(0.35, 0.49, face);
			float variation = hash_2d(floor(lane), DETAIL_HASH_SCALE);
			vec3 cobble = mix(vec3(0.49, 0.41, 0.36), vec3(0.73, 0.66, 0.56), 0.5 * variation + 0.5 * field);
			cobble *= 0.94 - 0.32 * joint + 0.13 * grain;
			cobble = mix(cobble, meadow, joint * smoothstep(0.48, 0.81, clumps) * 0.58);
			float setts = smoothstep(0.34, 0.82, UV.x * (0.54 + 0.64 * clumps) + 0.18 * (variation - 0.5));
			paving = setts * (1.0 - smoothstep(0.09, 0.48, max(footprint.x, footprint.y)));
			earth = mix(earth, cobble, paving);
			relief = mix(relief, bevel * (0.005 + 0.003 * variation), paving * path);
		}
		base = mix(base, earth, path * smoothstep(0.03, 0.39, height));
		vec2 litter_slope = vec2(0.0);
		float dry_roughness = roughness_dry - 0.19 * paving * path;
		float camera_distance = distance(world_pos, CAMERA_POSITION_WORLD);
		float near_field = 1.0 - smoothstep(8.0, 19.0, camera_distance);
		float far_field = smoothstep(12.0, 22.0, camera_distance) * (1.0 - smoothstep(50.0, 90.0, camera_distance));
		// Capture derivatives before branching. Keep the shore, paths and cliffs clear.
		vec2 dx = dFdx(p), dz = dFdy(p);
		if (rock_bounds.z > 0.0 && near_field + far_field > 0.0) {
			vec2 uv = (p - rock_bounds.xy) / rock_bounds.z;
			float cover = meadow_cover(uv) * (1.0 - max(path, max(scree, outcrop)))
					* smoothstep(0.30, 0.80, height);
			// Take over the grass silhouette with patches of light and shade on the terrain.
			float distant = far_field * cover;
			base = mix(base, meadow * (0.79 + 0.23 * wash + 0.14 * tuft), distant);
			relief += distant * (0.011 * clumps + 0.008 * tuft);
			if (near_field > 0.0) {
				cover *= near_field;
				float gap = textureLod(rock_distance, uv, 0.0).r * rock_bounds.w;
				float edge = 1.0 - smoothstep(0.04, 0.48, gap + (clumps - 0.5) * 0.22 + (grain - 0.5) * 0.16);
				float contact = textureGrad(root_shadow, p / MEADOW_ROOT_PERIOD, dx / MEADOW_ROOT_PERIOD, dz / MEADOW_ROOT_PERIOD).r;
				vec4 pigment = textureGrad(litter, vec3(p * 0.5, 0.0), dx * 0.5, dz * 0.5);
				vec4 material = textureGrad(litter, vec3(p * 0.5, 1.0), dx * 0.5, dz * 0.5);
				float debris = cover * litter_amount;
				float soil = edge * soil_amount * cover * (0.88 - 0.44 * material.a);
				base = mix(base, vec3(0.34, 0.315, 0.20) * (0.85 + 0.25 * tuft), soil);
				base = mix(base, pigment.rgb * (1.0 - 0.29 * shade), debris * material.a * 0.82);
				base *= mix(1.0, pigment.a, debris * 0.52);
				// Separate the individual footprint from the softer surrounding tuft.
				float density = textureLod(root_shadow, p / MEADOW_ROOT_PERIOD, 2.0).r;
				float nearby = smoothstep(0.22, 0.56, density);
				float roots = smoothstep(0.02, 0.17, gap);
				float footprint = 0.32 * contact + (0.065 + 0.15 * nearby) * (1.0 - smoothstep(0.012, 0.045, pixel));
				base *= 1.0 - cover * root_shade * (0.045 + roots * footprint);
				litter_slope = (material.rg * 2.0 - 1.0) * litter_relief * cover;
				dry_roughness = mix(dry_roughness, material.b, debris);
			}
		}

		vec2 surface = surface_history(world_pos, up, world_pos.xz);
		// The two refined mainland meshes carry signed biome weight and
		// surface type. Unrefined ground has no secondary UVs.
		float lava = 0.0;
		if (UV2.x > 0.0) {
			float bedrock = max(smoothstep(0.25, 0.8, -UV2.y), 1.0 - smoothstep(0.56, 0.82, up + 0.14 * (field - 0.5)));
			float ice = smoothstep(0.25, 0.8, UV2.y);
			vec3 frost = mix(vec3(0.84, 0.90, 0.97), vec3(0.49, 0.71, 0.84), ice);
			vec3 crag = mix(vec3(0.23, 0.26, 0.32), vec3(0.51, 0.55, 0.61), field);
			base = mix(base, mix(frost, crag, bedrock), UV2.x);
			dry_roughness = mix(dry_roughness, 0.27, ice * UV2.x);
		} else if (UV2.x < 0.0) {
			float joint = smoothstep(0.1, 0.8, -UV2.y);
			vec3 basalt = mix(vec3(0.16, 0.15, 0.17), vec3(0.38, 0.32, 0.30), field * 0.55 + grain * 0.45);
			base = mix(base, basalt * (1.0 - 0.73 * joint), -UV2.x);
			lava = smoothstep(0.32, 0.78, UV2.y + (field - 0.5) * 0.27) * -UV2.x;
			surface *= 1.0 - lava;
		}
		float wet = max(1.0 - smoothstep(0.02, 0.22, height), surface.x);
		if (swash_width > 0.0 && abs(height) < 1.0) {
			vec2 uv = (p - swash_center) / swash_width;
			float fade = 1.0 - smoothstep(0.45, 0.5, max(abs(uv.x), abs(uv.y)));
			if (fade > 0.0) {
				float trail = swash_trail(uv + 0.5) * fade * smoothstep(-0.24, -0.04, height);
				base *= 1.0 - 0.15 * trail;
				wet = max(wet, trail);
			}
		}
		NORMAL = normalize(mix(NORMAL, plane, mix(0.56, 0.71, scree) * (1.0 - wet)));
		// Convert the relief in metres to a tangent gradient without extra vertices.
		vec3 u = cross(dFdy(VERTEX), NORMAL);
		vec3 v = cross(NORMAL, dFdx(VERTEX));
		float det = dot(dFdx(VERTEX), u);
		vec3 slope = (dFdx(relief) * u + dFdy(relief) * v) * sign(det) / max(abs(det), 1e-8);
		slope *= inversesqrt(1.0 + 16.0 * dot(slope, slope));
		vec3 tilt = mat3(VIEW_MATRIX) * vec3(litter_slope.x, 0.0, litter_slope.y);
		slope -= tilt - NORMAL * dot(NORMAL, tilt);
		float detail = smoothstep(0.14, 0.58, height) * (1.0 - smoothstep(0.025, 0.12, pixel));
		NORMAL = normalize(NORMAL - slope * detail * (1.0 - surface.y) * (1.0 - 0.58 * wet));
		vec3 albedo = pow(base, vec3(2.2)) * (0.93 + 0.14 * grain) * (1.0 - 0.32 * wet);
		ALBEDO = snowy_color(albedo, surface.y) * cloud_transmission(world_pos);
		ROUGHNESS = mix(mix(dry_roughness, roughness_wet, wet), 0.89, surface.y);
		snow_imprint(world_pos, surface.y, up, mat3(VIEW_MATRIX), NORMAL, ALBEDO, ROUGHNESS);
		SPECULAR = mix(0.22, 0.55, wet * (1.0 - surface.y));
		EMISSION = gel_focus(world_pos, up, ALBEDO);
		if (lava > 0.0) {
			float heat = smoothstep(0.38, 0.75, field * 0.65 + clumps * 0.35);
			float crust = smoothstep(0.035, 0.12, abs(field - 0.5) + (clumps - 0.5) * 0.13);
			EMISSION += lava * (1.0 - 0.88 * crust) * mix(vec3(0.67, 0.022, 0.003), vec3(3.4, 0.64, 0.028), heat);
		}
		rain_film(world_pos, world_pos, 1.0, surface, mix(0.54, 1.0, path), relief * 16.0, mat3(VIEW_MATRIX), NORMAL, ALBEDO, ROUGHNESS, SPECULAR);
	}
}
