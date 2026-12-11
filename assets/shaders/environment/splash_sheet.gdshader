shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, fog_disabled;

#include "res://assets/shaders/environment/water_surface_height.gdshaderinc"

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
	vec3 ambient = ambient_water_offset(sheet_xz, water_depth);
	float displacement = ambient_water_offset(sheet_xz - ambient.xz, water_depth).y
		+ crossing_water_offset(sheet_xz, water_depth);
	float follow = 1.0 - smoothstep(0.22, 0.72, COLOR.r);
	float lift = displacement * follow;
	VERTEX += inverse(mat3(MODEL_MATRIX)) * vec3(0.0, lift, 0.0);
	surface_gap = world.y + lift - (water_level + displacement);
}

void fragment() {
	float rise = COLOR.r;
	float lip = smoothstep(0.74, 0.95, rise);
	float facing = clamp(abs(dot(normalize(NORMAL), VIEW)), 0.0, 1.0);
	float grazing = pow(1.0 - facing, 2.6);
	float grain = 0.50 + 0.50 * sin(dot(sheet_xz, vec2(36.0, -19.0))
		+ sin(dot(sheet_xz, vec2(11.0, 28.0))));
	float bead = smoothstep(0.55, 0.92, COLOR.g * 0.77 + grain * 0.23);
	float rim = lip * COLOR.b * (0.30 + 0.58 * bead + 0.30 * grazing);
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
	vec3 foot_color = mix(body, tint.rgb * vec3(0.71, 1.0, 1.0), seam);
	vec3 edge = vec3(0.78, 0.93, 0.96);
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
			0.38 + 0.15 * grazing + 0.60 * rim + 0.48 * seam + 0.22 * UV.y + roll_face * 0.25);
}
