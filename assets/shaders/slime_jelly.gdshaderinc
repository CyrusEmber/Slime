uniform vec4 base_color : source_color;
uniform float roughness : hint_range(0.06, 0.2, 0.01) = 0.09;
uniform float tint_density : hint_range(0.0, 1.0, 0.01) = 0.67;
uniform float refractive_index : hint_range(1.0, 1.5, 0.01) = 1.33;
uniform float body_radius = 0.5;
uniform vec4 support_plane = vec4(0.0, 1.0, 0.0, 0.0);
uniform float contact_compression = 0.0;
uniform float ground_transmission : hint_range(0.0, 1.0, 0.01) = 0.85;
uniform float fresnel_power : hint_range(1.0, 8.0, 0.1) = 4.0;
uniform float fresnel_strength : hint_range(0.0, 1.0, 0.01) = 0.78;
uniform float scatter_strength : hint_range(0.0, 1.0, 0.01) = 0.18;
#ifdef SLIME_WATER_RECEIVER
uniform vec4 cargo_sphere = vec4(0.0);
uniform vec4 cargo_color : source_color;
#endif
uniform int carried_count = 0;
uniform vec4 carried_spheres[5];
uniform vec4 carried_colors[5];
uniform vec4 backpack = vec4(0.0);

#ifndef SLIME_WATER_RECEIVER
uniform sampler2D scene_color : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
#endif
uniform sampler2D rest_positions : repeat_disable, filter_nearest;

varying vec3 rest_position;

void vertex() {
	rest_position = texelFetch(rest_positions, ivec2(VERTEX_ID, 0), 0).rgb;
}

float rounded_box(vec2 point, vec2 half_size, float radius) {
	vec2 corner = abs(point) - half_size + radius;
	float distance_to_edge = length(max(corner, vec2(0.0))) + min(max(corner.x, corner.y), 0.0) - radius;
	float aa = max(fwidth(distance_to_edge), 0.01);
	return 1.0 - smoothstep(-aa, aa, distance_to_edge);
}

vec4 backpack_mark(vec2 point) {
	float shell = rounded_box(point, vec2(0.67, 0.72), 0.22);
	float handle = rounded_box(point - vec2(0.0, 0.73), vec2(0.27, 0.23), 0.13);
	handle *= 1.0 - rounded_box(point - vec2(0.0, 0.73), vec2(0.15, 0.12), 0.07);
	float cloth = rounded_box(point, vec2(0.59, 0.64), 0.19);
	float pocket = rounded_box(point + vec2(0.0, 0.27), vec2(0.46, 0.26), 0.13);
	float flap = rounded_box(point - vec2(0.0, 0.39), vec2(0.59, 0.23), 0.16);
	float strap = rounded_box(point - vec2(0.0, 0.22), vec2(0.12, 0.27), 0.06);
	float buckle = rounded_box(point - vec2(0.0, 0.11), vec2(0.085, 0.063), 0.03);
	vec3 tint = mix(vec3(0.075, 0.036, 0.020), vec3(0.39, 0.19, 0.078), cloth);
	tint = mix(tint, vec3(0.54, 0.30, 0.13), max(pocket, flap));
	tint = mix(tint, vec3(0.15, 0.074, 0.039), strap);
	tint = mix(tint, vec3(0.78, 0.56, 0.29), buckle);
	return vec4(tint, max(shell, handle));
}

float ellipse(vec2 point, vec2 center, vec2 radii) {
	float distance_to_edge = length((point - center) / radii);
	float aa = max(fwidth(distance_to_edge), 0.01);
	return 1.0 - smoothstep(1.0 - aa, 1.0 + aa, distance_to_edge);
}

vec4 expression(vec3 position) {
	vec2 point = vec2(abs(position.x), position.y - 0.17);
	float blush = ellipse(point, vec2(0.48, -0.12), vec2(0.127, 0.074)) * 0.72;
	float eye = ellipse(point, vec2(0.285, 0.065), vec2(0.064, 0.103));
	float catchlight = eye * ellipse(point, vec2(0.27, 0.11), vec2(0.018, 0.023));
	vec3 eye_color = mix(vec3(0.014, 0.021, 0.075), vec3(0.87, 0.95, 1.0), catchlight);

	float mouth = ellipse(point, vec2(0.0, -0.105), vec2(0.107, 0.102));
	float lip = -0.065 + 0.023 * pow(clamp(point.x / 0.107, 0.0, 1.0), 2.0);
	float lip_aa = max(fwidth(point.y), 0.006);
	mouth *= 1.0 - smoothstep(lip - lip_aa, lip + lip_aa, point.y);
	float tongue = ellipse(point, vec2(0.0, -0.202), vec2(0.092, 0.061));
	vec3 mouth_color = mix(vec3(0.10, 0.023, 0.057), vec3(0.67, 0.17, 0.30), tongue);
	vec3 color = mix(mix(vec3(0.81, 0.22, 0.42), eye_color, eye), mouth_color, mouth);
	return vec4(color, max(max(blush, eye), mouth) * smoothstep(0.38, 0.65, position.z));
}

float bubble(vec3 origin, vec3 ray, float exit_distance, vec3 center, float radius) {
	vec3 offset = center - origin;
	float distance_along_ray = dot(offset, ray);
	vec3 nearest = (offset - ray * distance_along_ray) / radius;
	float radial = length(nearest);
	float aa = clamp(fwidth(radial), 0.035, 0.4);
	float silhouette = 1.0 - smoothstep(1.0 - aa, 1.0 + aa, radial);
	float rim = smoothstep(0.6, 0.95, radial) * (0.14 + 0.46 * abs(nearest.y));
	float glint = 1.0 - smoothstep(0.13, 0.34 + aa, length(nearest - vec3(0.24, -0.62, 0.0)));
	float inside = smoothstep(0.0, 0.10, distance_along_ray);
	inside *= smoothstep(0.0, 0.10, exit_distance - distance_along_ray);
	return silhouette * (rim + glint * 0.65) * inside;
}

void fragment() {
	vec3 normal = normalize(NORMAL);
	float facing = clamp(dot(normal, VIEW), 0.0, 1.0);
	// Trace through one approximate chord of the gel, shortened at opaque contacts.
	vec3 water_ray = refract(-VIEW, normal, 1.0 / refractive_index);
	float thickness = clamp(-dot(normal, water_ray), 0.0, 1.0);
#ifdef SLIME_WATER_RECEIVER
	float optical_length = thickness;
#else
	float depth_here = textureLod(scene_depth, SCREEN_UV, 0.0).r;
	vec4 scene_point = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth_here, 1.0);
	float gap = max(VERTEX.z - scene_point.z / scene_point.w, 0.0);
	float travel = min(2.0 * body_radius * thickness, gap / max(-water_ray.z, 0.01));
	vec4 projected = PROJECTION_MATRIX * vec4(VERTEX + water_ray * travel, 1.0);
	vec2 refracted_uv = projected.xy / projected.w * 0.5 + 0.5;
	vec2 edge = min(refracted_uv, 1.0 - refracted_uv);
	float on_screen = smoothstep(0.0, 0.018, min(edge.x, edge.y));
	float depth = textureLod(scene_depth, refracted_uv, 0.0).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(refracted_uv * 2.0 - 1.0, depth, 1.0);
	float behind_surface = smoothstep(0.02, 0.12, VERTEX.z - behind.z / behind.w);
	vec2 background_uv = mix(SCREEN_UV, refracted_uv, behind_surface * on_screen);
	float optical_length = travel / max(2.0 * body_radius, 0.001);
	vec3 transmission = exp(log(max(base_color.rgb, vec3(0.01))) * tint_density * optical_length);
	vec3 background = textureLod(scene_color, background_uv, roughness * 2.0).rgb;
	vec3 transmitted = background * transmission;

	// Sample the lit opaque surface directly beneath this part of the gel.
	vec3 support_normal = mat3(VIEW_MATRIX) * support_plane.xyz;
	vec3 world_point = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float height = dot(world_point, support_plane.xyz) - support_plane.w;
	float rim = 1.0 - smoothstep(0.035, 0.42, abs(height) / body_radius);
	float contact = ground_transmission * contact_compression * rim;
	if (contact > 0.001) {
		vec3 foot = VERTEX - height * support_normal;
		vec4 clip = PROJECTION_MATRIX * vec4(foot, 1.0);
		vec2 uv = clip.xy / max(clip.w, 0.001) * 0.5 + 0.5;
		vec2 border = min(uv, 1.0 - uv);
		contact *= smoothstep(0.0, 0.015, min(border.x, border.y)) * step(0.001, clip.w);
		float floor_depth = textureLod(scene_depth, uv, 0.0).r;
		vec4 hit = INV_PROJECTION_MATRIX * vec4(uv * 2.0 - 1.0, floor_depth, 1.0);
		float error = distance(foot, hit.xyz / hit.w) / body_radius;
		contact *= 1.0 - smoothstep(0.08, 0.38, error);
		vec3 floor_light = textureLod(scene_color, uv, 1.2).rgb;
		transmitted = mix(transmitted, floor_light * (1.0 + 0.32 * contact_compression), contact);
	}
#endif

	mat3 view_to_world = mat3(INV_VIEW_MATRIX);
	float fresnel = pow(1.0 - facing, fresnel_power);

	vec3 ray = -normalize(view_to_world * VIEW);
	float exit_distance = -2.0 * dot(ray, rest_position);
	float bubbles = bubble(rest_position, ray, exit_distance, vec3(-0.45, -0.44, 0.30), 0.107);
	bubbles += bubble(rest_position, ray, exit_distance, vec3(0.45, -0.38, 0.12), 0.051);
	bubbles += bubble(rest_position, ray, exit_distance, vec3(-0.50, 0.31, 0.28), 0.034);
	bubbles += bubble(rest_position, ray, exit_distance, vec3(0.08, -0.35, 0.48), 0.023);
	bubbles += bubble(rest_position, ray, exit_distance, vec3(0.30, 0.39, -0.12), 0.031);

	vec3 gel_tint = base_color.rgb * scatter_strength * optical_length;
	gel_tint += vec3(0.18, 0.85, 1.0) * (0.28 * bubbles);
	vec4 face = expression(rest_position);
	vec3 cargo_tint = vec3(0.0);
	float cargo_coverage = 0.0;
	float cargo_depth = 10000.0;
	for (int i = 0; i < carried_count; i++) {
		vec4 sphere = carried_spheres[i];
		vec3 to_item = (VIEW_MATRIX * vec4(sphere.xyz, 1.0)).xyz - VERTEX;
		float along = dot(to_item, -VIEW);
		float radial = length(to_item + VIEW * along) / max(sphere.w, 0.0001);
		if (along > 0.0 && along < cargo_depth && radial < 1.02) {
			cargo_depth = along;
			cargo_coverage = (1.0 - smoothstep(0.90, 1.02, radial)) * (0.88 - 0.5 * fresnel);
			float item_light = 0.52 + 0.48 * sqrt(max(1.0 - radial * radial, 0.0));
			cargo_tint = mix(carried_colors[i].rgb * item_light, base_color.rgb * 0.45, 0.25);
		}
	}
	if (backpack.w > 0.0) {
		vec3 center = (VIEW_MATRIX * vec4(backpack.xyz, 1.0)).xyz;
		float along = (VERTEX.z - center.z) / max(VIEW.z, 0.001);
		vec2 point = (VERTEX.xy - VIEW.xy * along - center.xy) / backpack.w;
		vec4 bag = backpack_mark(point);
		cargo_tint = mix(bag.rgb, base_color.rgb * 0.45, 0.18);
		cargo_coverage = bag.a * step(0.0, along) * (0.96 - 0.45 * fresnel);
	}

#ifdef SLIME_WATER_RECEIVER
	vec3 body_color = base_color.rgb * mix(0.52, 0.86, optical_length) + gel_tint;
	if (cargo_sphere.w > 0.0) {
		vec3 to_cargo = (VIEW_MATRIX * vec4(cargo_sphere.xyz, 1.0)).xyz - VERTEX;
		float along = dot(to_cargo, -VIEW);
		float radial = length(to_cargo + VIEW * along) / cargo_sphere.w;
		float covered = (1.0 - smoothstep(0.90, 1.02, radial)) * step(0.0, along);
		float sphere_light = 0.52 + 0.48 * sqrt(max(1.0 - radial * radial, 0.0));
		vec3 tinted_cargo = mix(cargo_color.rgb * sphere_light, base_color.rgb * 0.45, 0.25);
		body_color = mix(body_color, tinted_cargo, covered * (0.88 - 0.5 * fresnel));
	}
	ALBEDO = mix(mix(body_color, cargo_tint, cargo_coverage), face.rgb * 0.88, face.a);
	SSS_STRENGTH = 0.45 * (1.0 - face.a);
	EMISSION = base_color.rgb * (0.055 + 0.07 * fresnel) * (1.0 - face.a);
#else
	ALBEDO = mix(gel_tint, face.rgb * 0.88, face.a);
	EMISSION = mix(transmitted, cargo_tint, cargo_coverage) * (1.0 - fresnel * fresnel_strength) * (1.0 - face.a);
	// The refracted sample already supplies the background portion of the color.
	ALPHA = 1.0;
#endif
	ROUGHNESS = roughness;
	METALLIC = 0.0;
	// Godot lights the wet surface with the scene probe and direct light.
	SPECULAR = 0.68;
	CLEARCOAT = 0.42;
	CLEARCOAT_ROUGHNESS = 0.10;
}
