shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, fog_disabled;

#include "res://assets/shaders/environment/water_surface_height.gdshaderinc"
#include "res://assets/shaders/environment/crest_cascade.gdshaderinc"
uniform bool island_sheet = false;
uniform sampler2DArray crest_displacement : filter_linear, repeat_disable;

uniform vec4 tint : source_color = vec4(0.12, 0.44, 0.42, 1.0);
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
varying vec2 sheet_xz;
varying float surface_gap;
varying float water_depth;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	sheet_xz = world.xz;
	water_depth = surface_bed_depth(sheet_xz);

	// The lower wall follows the displaced surface. The lip stays on the
	// authored curve, where the CPU also launches droplets.
	float displacement;
	float base = water_level;
	if (island_sheet) {
		base = UV2.x;
		displacement = water_boundary(crest_displacement, sheet_xz, water_level).y - base;
		water_depth = water_coverage(sheet_xz) * max(0.0, base + displacement
			- textureLod(bed_height, sheet_xz / water_extent + 0.5, 0.0).r);
	} else {
		vec3 ambient = ambient_water_offset(sheet_xz, water_depth);
		displacement = ambient_water_offset(sheet_xz - ambient.xz, water_depth).y
			+ crossing_water_offset(sheet_xz, water_depth);
	}
	float follow = 1.0 - smoothstep(0.22, 0.72, COLOR.r);
	float lift = displacement * follow;
	VERTEX += inverse(mat3(MODEL_MATRIX)) * vec3(0.0, lift, 0.0);
	surface_gap = world.y + lift - (base + displacement);
}

void fragment() {
	float rise = COLOR.r;
	float bow = step(0.5, -UV.y);
	float lip = smoothstep(mix(0.74, 0.83, bow), 0.95, rise);
	float facing = clamp(abs(dot(normalize(NORMAL), VIEW)), 0.0, 1.0);
	float grazing = pow(1.0 - facing, 2.6);
	float grain = 0.50 + 0.50 * sin(dot(sheet_xz, vec2(36.0, -19.0))
		+ sin(dot(sheet_xz, vec2(11.0, 28.0))));
	float foot = UV.x * (1.0 - smoothstep(0.34, 0.70, rise));
	float emerge = smoothstep(mix(-0.008, -0.025, foot), mix(0.041, 0.023, foot), surface_gap)
		* smoothstep(0.018, 0.095, water_depth);
	float seam = foot * smoothstep(-0.011, 0.027, surface_gap)
		* (1.0 - smoothstep(0.110, 0.220, surface_gap));

	// Refract the opaque terrain and body through the wall. At a silhouette,
	// reject offset taps that land on geometry in front of this sheet.
	float thickness = 0.52 + 0.48 * sin(dot(sheet_xz, vec2(19.0, -12.0))
		+ sin(dot(sheet_xz, vec2(6.0, 16.0))) + rise * 4.6);
	vec2 folds = vec2(grain - 0.5, sin(dot(sheet_xz, vec2(29.0, 44.0))) * 0.5);
	vec2 bent_uv = SCREEN_UV + (NORMAL.xy + folds * (0.18 + seam * 0.24))
		* (0.007 + 0.010 * lip + 0.018 * seam * thickness);
	float behind_sheet = texture(depth_tex, bent_uv).r;
	vec2 water_uv = behind_sheet > FRAGCOORD.z ? SCREEN_UV : bent_uv;
	vec3 body = mix(tint.rgb, vec3(0.16, 0.54, 0.57), 0.46);
	vec3 transmitted = textureLod(screen_tex, water_uv, lip * 0.55 + seam * 0.65).rgb;
	vec3 absorbed = transmitted * vec3(0.53, 0.84, 0.88) + body * 0.20;
	transmitted = mix(transmitted, absorbed, seam * (0.54 + 0.30 * thickness));
	vec3 edge = vec3(0.78, 0.93, 0.96);
	if (bow > 0.0) {
		// The moving sheet stretches between the waterline and the rim.
		// Follow the same section of film as the whole front moves.
		float neck = step(2.5, -UV.y);
		float arc = -UV.y - 1.0;
		float stretch = COLOR.g * (1.0 - neck);
		// Thin the most strained patches from their centres. The opening
		// is continuous across triangles and rolls up along its edge.
		float centre = rise - 0.69 - 0.055 * sin(arc * 74.0);
		float strain = stretch - 22.0 * centre * centre;
		float opening = smoothstep(0.76, 1.0, strain);
		float welt = smoothstep(0.62, 0.85, strain) * (1.0 - opening);
		float along = arc * 85.0 + 0.52 * sin(arc * 39.0 + 5.8 * rise) + rise * 1.9;
		float strand = sin(along + 1.48 * sin(2.37 * along - 4.5 * rise));
		float width = 0.36 + 0.64 * smoothstep(-0.9, 0.55, strand);
		float path = width * (1.0 - 0.68 * stretch) * (1.0 - 0.66 * rise);
		float fresnel = 0.021 + 0.979 * pow(1.0 - facing, 4.0);
		float roll = smoothstep(0.92 - 0.06 * width, 1.0, rise);
		float line = smoothstep(0.96 - 0.035 * width, 1.0, rise);
		float flash = smoothstep(0.65, 0.98, 0.65 * grain + 0.35 * width);
		float ribs = smoothstep(0.91, 1.0, strand) * smoothstep(0.03, 0.42, surface_gap);
		float shine = COLOR.b * (line * (0.77 + flash * 1.26) + roll * grazing * 0.71
				+ fresnel * 0.48 + ribs * (0.15 + 0.31 * grain) + seam * flash * 0.36);
		// The foot follows the same deformed water height as the lake.
		float line_gap = surface_gap - (0.039 + 0.027 * (grain - 0.5));
		float wet_edge = seam * (1.0 - smoothstep(0.002, 0.021, abs(line_gap)));
		float catch_light = wet_edge * smoothstep(0.31, 0.76, thickness * 0.56 + grain * 0.44);
		shine += 1.14 * catch_light + welt * 0.41 + 0.28 * seam * width * smoothstep(0.0, 0.08, surface_gap);
		shine = mix(shine, 0.15 + 0.53 * grazing + 0.31 * grain, neck);
		vec3 through = transmitted * mix(vec3(0.72, 0.91, 0.97), vec3(0.21, 0.69, 0.74), path);
		// Refraction through a thick foot picks up lake colour even where
		// the opaque scene behind it contains the submerged blue body.
		float apron = seam * (1.0 - smoothstep(0.012, 0.094, surface_gap));
		through = mix(through, body * 1.15, apron * 0.76);
		ALBEDO = mix(body * (0.29 + 0.56 * path), edge, min(1.0, 0.44 * shine));
		EMISSION = through * 0.72 + edge * shine + body * (0.21 + 1.92 * seam * width);
		SPECULAR = 0.35 + 0.48 * roll;
		ROUGHNESS = 0.09 + 0.10 * path;
		float opacity = 0.17 + 0.32 * path + 0.28 * grazing + 0.19 * seam + 0.32 * apron
				+ 0.35 * roll + 0.33 * line + 0.18 * ribs;
		opacity = (opacity + 0.46 * welt + 0.20 * catch_light) * (1.0 - opening);
		ALPHA = COLOR.a * emerge * min(0.96, mix(opacity, 0.59, neck));
	} else {
		float bead = smoothstep(0.55, 0.92, COLOR.g * 0.77 + grain * 0.23);
		float rim = lip * COLOR.b * (0.30 + 0.58 * bead + 0.30 * grazing);
		vec3 foot_color = mix(body, tint.rgb * vec3(0.71, 1.0, 1.0), seam);
		float glint = rim * (0.16 + 0.60 * bead + 0.38 * grazing);
		float foot_glints = seam * smoothstep(0.62, 0.96, thickness * 0.64 + 0.36 * grain)
			* smoothstep(0.022, 0.058, surface_gap);
		float roll_face = UV.x * smoothstep(0.13, 0.34, rise) * (1.0 - smoothstep(0.52, 0.83, rise));
		float roll_light = roll_face * smoothstep(0.21, 0.69, thickness * 0.72 + grazing * 0.28);
		float waterline_edge = 1.0 - smoothstep(0.006, 0.032,
			abs(surface_gap - 0.034 + 0.015 * (grain - 0.5)));
		float skirt_glint = seam * waterline_edge * smoothstep(0.43, 0.88, thickness);
		float reflection = 0.14 * grazing * (1.0 - seam) + 0.92 * rim + 0.13 * foot_glints
			+ roll_light * 0.30;
		ALBEDO = mix(foot_color, edge, min(1.0, reflection));
		EMISSION = transmitted * mix(vec3(0.26, 0.48, 0.51), vec3(0.47, 0.68, 0.72), grazing)
			* (1.0 - 0.40 * seam) + edge * (glint * 0.22 + foot_glints * 0.047
			+ roll_light * 0.074 + skirt_glint * 0.13);
		ROUGHNESS = mix(0.26, 0.12, rim) + 0.09 * seam;
		SPECULAR = 0.37 + 0.38 * rim - 0.16 * seam;
		ALPHA = COLOR.a * emerge * min(0.96,
				0.38 + 0.15 * grazing + 0.60 * rim + 0.48 * seam + 0.22 * max(0.0, UV.y) + roll_face * 0.25);
	}
}
