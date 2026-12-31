uniform vec4 base_color : source_color;
instance uniform vec4 receiver_weather : instance_index(12) = vec4(0.0);
#include "res://assets/shaders/environment/weather_snow.gdshaderinc"
#include "res://assets/shaders/environment/weather_response.gdshaderinc"
uniform float roughness : hint_range(0.06, 0.2, 0.01) = 0.18;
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
#include "res://assets/shaders/oil_layer.gdshaderinc"
uniform vec3 oil_center = vec3(0.0);
uniform bool clear_shell = false;
uniform vec4 cargo_sphere = vec4(0.0);
uniform vec3 retained_water = vec3(0.0);
uniform vec4 cargo_color : source_color;
#endif
uniform int carried_count = 0;
uniform vec4 carried_spheres[8];
uniform vec4 carried_colors[8];
uniform vec4 carried_trails[8]; // Relative tail displacement, w enables survival styling.
uniform int carried_tiles[8];
uniform sampler2D cargo_atlas : source_color, repeat_disable, filter_linear_mipmap;
uniform vec4 backpack = vec4(0.0);

#include "res://assets/shaders/environment/water_common.gdshaderinc"
#ifdef SLIME_SCREEN_REFLECTION
uniform sampler2D scene_color : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
#endif
#if defined(SLIME_SCREEN_REFLECTION) || defined(SLIME_BODY_ONLY)
uniform float slime_ssr_enabled = 0.0;
#endif
uniform sampler2D rest_positions : repeat_disable, filter_nearest;

uniform bool use_cage_skin = false;
uniform float small_gel_roundness = 0.0;
uniform sampler2D cage_positions : filter_nearest, repeat_disable;
uniform sampler2D cage_faces : filter_nearest, repeat_disable;
uniform vec3 face_center;
uniform vec3 face_extent = vec3(1.0);
uniform vec2 face_forward = vec2(0.0, 1.0);
uniform vec2 eye_offset = vec2(0.0);
uniform bool inspect_tissue = false;
uniform bool chamber_view = false;

varying vec3 rest_position;

// Only the latest hit drives the skin. Detached drops have their own lifetime.
uniform float impact_wave = 1.0;
uniform vec4 impact_profile = vec4(0.0); // pounce, block, hurt, counter
uniform vec3 impact_axis = vec3(0.0, 1.0, 0.0);
uniform vec3 impact_response = vec3(0.0); // compression, radial and recoil speeds in m/s
uniform float impact_age = 0.0;
uniform float pickup_squash = 0.0;
uniform float cargo_sag = 0.0;
uniform float cargo_landing = 0.0;
varying vec3 impact_band;
varying vec3 expression_point;

float gel_bell(float x) {
	return exp(-x * x);
}

void impact_skin(inout vec3 point, inout vec3 normal, out vec3 band) {
	float t = impact_age;
	float fade = 1.0 - smoothstep(0.10, 0.39, t);
	vec3 extent = max(face_extent, vec3(0.01));
	vec3 n = normalize(point - face_center);
	float facing = dot(n, impact_axis);
	float r = length(n - impact_axis);
	float radius = dot(extent, vec3(1.0 / 3.0));
	float strain = impact_response.x;
	float spring = clamp(impact_response.y, -1.2, 1.2);
	float pressure = clamp(3.2 * strain - 0.18 * spring, -0.25, 0.65);
	// Separate the loaded pose and recoil at gameplay speed. No reverse speed, no stretch.
	float press = 1.0 - smoothstep(0.095, 0.175, t);
	float release = smoothstep(0.105, 0.19, t) * (1.0 - smoothstep(0.225, 0.355, t));
	float recoil = min(0.255, impact_response.z * 0.16);
	float pounce = impact_profile.x * (0.46 * press - recoil * release);
	float brace = impact_profile.y * 0.13 * (1.0 - smoothstep(0.09, 0.225, t));
	float buckle = impact_profile.z * 0.235 * (1.0 - smoothstep(0.12, 0.28, t));
	float snap = impact_profile.w * (0.145 * press - 0.20 * max(spring, 0.0) * fade);
	// Reserve room for the real compression, especially when a braced body is already low.
	float squeeze = (pounce + brace + buckle + snap) * (1.0 - 0.48 * pressure);
	squeeze = clamp(squeeze, -0.27, 0.48);
	float lateral = inversesqrt(1.0 - squeeze);
	vec3 offset = point - face_center;
	vec3 axial = impact_axis * dot(offset, impact_axis);
	point += (lateral - 1.0) * (offset - axial) - squeeze * axial;
	// Keep the nose near the target on attack and the far side planted on defence.
	point += impact_axis * radius * (0.55 * max(pounce, 0.0) - 0.72 * (brace + buckle));
	vec3 axial_normal = impact_axis * dot(normal, impact_axis);
	normal = normalize((normal - axial_normal) / lateral + axial_normal / (1.0 - squeeze));

	// A shallow broad brace, a deep lingering dent, or a short outward snap.
	float dent = -0.115 * impact_profile.y * (1.0 - smoothstep(0.08, 0.205, t))
			- 0.325 * impact_profile.z * (1.0 - smoothstep(0.12, 0.255, t))
			+ 0.19 * impact_profile.w * (press + 0.55 * max(spring, 0.0) * release);
	dent *= 1.0 - 0.55 * pressure;
	float width = 0.33 + 0.19 * impact_profile.y + 0.055 * impact_profile.z + 0.12 * pressure;
	float hollow = dent * gel_bell(r / width);
	float front = 0.31 + t * (3.95 - 1.65 * impact_profile.y - 1.15 * impact_profile.z)
			+ 0.42 * impact_profile.x;
	float edge = r - front - 0.15 * pressure;
	float ridge = dot(impact_profile, vec4(0.115, 0.095, 0.062, 0.085)) * gel_bell(edge / 0.17);
	ridge *= impact_wave * (1.0 + 0.55 * pressure + 0.25 * max(spring, 0.0));
	float slope = -2.0 * (hollow * r / (width * width) + ridge * edge / (0.17 * 0.17));
	point += normal * radius * fade * (hollow + ridge);
	normal = normalize(normal - (n * facing - impact_axis) * slope * fade / max(r, 0.01));
	band = vec3(edge, r, fade * (1.0 + 0.54 * pressure + 0.29 * max(spring, 0.0)));
}

// Same directed one-ring as the GPU skin probe. UV duplicates share normals.
vec3 cage_position(int id) {
	return texelFetch(cage_positions, ivec2(id, 0), 0).xyz;
}

vec3 cage_normal(int id, vec3 p) {
	ivec2 span = ivec2(texelFetch(cage_faces, ivec2(id, 0), 0).xy);
	int width = textureSize(cage_faces, 0).x;
	vec3 sum = vec3(0.0);
	for (int i = span.x; i < span.y; ++i) {
		ivec2 pair = ivec2(texelFetch(cage_faces, ivec2(i % width, 1 + i / width), 0).xy);
		sum += cross(cage_position(pair.y) - p, cage_position(pair.x) - p);
	}
	return sum * inversesqrt(max(dot(sum, sum), 1e-20));
}

void vertex() {
	impact_band = vec3(0.0);
	expression_point = VERTEX;
	if (use_cage_skin) {
		rest_position = normalize(VERTEX);
		int id = int(CUSTOM0.x);
		VERTEX = cage_position(id);
		NORMAL = cage_normal(id, VERTEX);
		if (small_gel_roundness > 0.0) {
			// Soften isolated bumps on tiny cages. Release the skin during a squeeze.
			vec3 axes = max(face_extent, vec3(0.001));
			float aspect = min(min(axes.x, axes.y), axes.z) / max(max(axes.x, axes.y), axes.z);
			float blend = small_gel_roundness * smoothstep(0.65, 0.9, aspect);
			vec3 radial = normalize((VERTEX - face_center) / axes);
			VERTEX = mix(VERTEX, face_center + axes * radial, blend);
			NORMAL = normalize(mix(NORMAL, normalize(radial / axes), blend));
		}
		expression_point = VERTEX;
		if (any(greaterThan(impact_profile, vec4(0.0)))) {
			impact_skin(VERTEX, NORMAL, impact_band);
		}
	} else {
		rest_position = texelFetch(rest_positions, ivec2(VERTEX_ID, 0), 0).rgb;
	}
#ifdef SLIME_WATER_RECEIVER
	NORMAL = normalize(NORMAL);
	VERTEX += NORMAL * (0.016 * retained_water.x);
#endif
	if (cargo_sag > 0.0 || cargo_landing > 0.0) {
		// Like the large cage's belly drive, widen lower slices and leave the crown free.
		float radius = max(face_extent.y, 0.001);
		float depth = clamp((face_center.y - VERTEX.y) / radius, 0.0, 1.0);
		// Translate the crown intact. Compression increases toward the planted base.
		float spread = cargo_sag + 0.55 * cargo_landing;
		float width = 1.0 + spread * depth * depth;
		VERTEX.y -= radius * cargo_landing * (1.0 - depth * depth);
		vec2 offset = VERTEX.xz - face_center.xz;
		VERTEX.xz = face_center.xz + offset * width;
		// Inverse transpose of the depth-dependent stretch.
		NORMAL.xz /= width;
		NORMAL.y += dot(NORMAL.xz, offset) * (2.0 * spread * depth / radius);
		NORMAL.y /= 1.0 - 2.0 * cargo_landing * depth;
		NORMAL = normalize(NORMAL);
	}
	if (pickup_squash != 0.0) {
		float height = 1.0 - pickup_squash;
		float width = inversesqrt(height);
		vec3 stretch = vec3(width, height, width);
		vec3 base = face_center - vec3(0.0, face_extent.y, 0.0);
		VERTEX = base + (VERTEX - base) * stretch;
		NORMAL = normalize(NORMAL / stretch);
	}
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
	float eye = ellipse(point - eye_offset, vec2(0.285, 0.065), vec2(0.064, 0.103));
	float catchlight = eye * ellipse(point - eye_offset, vec2(0.27, 0.11), vec2(0.018, 0.023));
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
#ifdef SLIME_SCREEN_REFLECTION
	if (slime_ssr_enabled > 0.5 && use_cage_skin) {
		// A gas/gel interface brightens toward grazing incidence. Attenuate
		// the far bubbles by their path and fade subpixel glints.
		float cosine = sqrt(max(0.0,1.0-radial*radial));
		float interface_light = 0.021 + 0.979 * pow(1.0-cosine, 5.0);
		rim = (0.14 + 0.48 * abs(nearest.y) + 0.48 * interface_light) * smoothstep(0.46,0.97,radial);
		float transmission = exp(-0.58 * max(0.0,distance_along_ray));
		rim *= transmission;
		glint *= transmission * (1.0-smoothstep(0.18,0.40,aa));
	}
#endif
	float inside = smoothstep(0.0, 0.10, distance_along_ray);
	inside *= smoothstep(0.0, 0.10, exit_distance - distance_along_ray);
	return silhouette * (rim + glint * 0.65) * inside;
}

float gel_wisp(vec3 origin, vec3 ray, float exit_distance, vec3 center, vec3 half_span, float aa) {
	// Intersect a slice inside the rest shape so the wisp has depth and moves with the gel.
	vec3 tangent = normalize(half_span);
	vec3 slice_normal = normalize(cross(tangent, vec3(0.0, 1.0, 0.14)));
	vec3 across = cross(slice_normal, tangent);
	float incidence = dot(ray, slice_normal);
	float along = dot(center - origin, slice_normal) * sign(incidence) / max(abs(incidence), 0.12);
	vec3 hit = origin + ray * along - center;
	float t = dot(hit, tangent) / length(half_span);
	float taper = 1.0 - smoothstep(0.24, 1.0, abs(t));
	float curve = 0.035 * (sin(2.8 * t) + 0.36 * sin(7.0 * t + 0.5));
	float offset = abs(dot(hit, across) - curve);
	float width = 0.004 + 0.012 * taper;
	float core = 1.0 - smoothstep(width * 0.35, width + aa, offset);
	float halo = 1.0 - smoothstep(width, width * 3.4 + aa, offset);
	float inside = smoothstep(0.08, 0.28, along) * smoothstep(0.06, 0.18, exit_distance - along);
	float orientation = smoothstep(0.12, 0.48, abs(incidence));
	return (0.73 * core + 0.27 * halo) * taper * inside * orientation / (1.0 + 0.65 * max(along, 0.0));
}

#ifdef SLIME_SCREEN_REFLECTION
#include "res://assets/shaders/slime_screen.gdshaderinc"
#endif

void fragment() {
	vec3 normal = normalize(NORMAL);
	float facing = clamp(dot(normal, VIEW), 0.0, 1.0);
	// The part of the shell turning into the floor changes as the slime rolls.
	vec3 support_normal = mat3(VIEW_MATRIX) * support_plane.xyz;
	vec3 world_point = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float height = dot(world_point, support_plane.xyz) - support_plane.w;
	float proximity = 1.0 - smoothstep(0.035, 0.42, abs(height) / body_radius);
	float contact = contact_compression * proximity;
	float bend = contact * smoothstep(-0.12, 0.85, -dot(normal, support_normal));

	// Trace through one approximate chord of the gel, shortened at opaque contacts.
	vec3 water_ray = refract(-VIEW, normal, 1.0 / refractive_index);
	float thickness = clamp(-dot(normal, water_ray), 0.0, 1.0);
#ifdef SLIME_WATER_RECEIVER
	float optical_length = thickness;
#else
	float depth_here = textureLod(scene_depth, SCREEN_UV, 0.0).r;
	float scene_z = position_from_depth(SCREEN_UV, depth_here, INV_PROJECTION_MATRIX).z;
	float gap = max(VERTEX.z - scene_z, 0.0);
	float travel = min(2.0 * body_radius * thickness, gap / max(-water_ray.z, 0.01));
	vec4 projected = PROJECTION_MATRIX * vec4(VERTEX + water_ray * travel, 1.0);
	vec2 refracted_uv = projected.xy / projected.w * 0.5 + 0.5;
	// The approximate chord bends too far at grazing angles and stretches objects across the rim.
	refracted_uv = mix(SCREEN_UV, refracted_uv, 0.54 * smoothstep(0.05, 0.45, facing));
	vec2 edge = min(refracted_uv, 1.0 - refracted_uv);
	float on_screen = smoothstep(0.0, 0.018, min(edge.x, edge.y));
	float depth = textureLod(scene_depth, refracted_uv, 0.0).r;
	float behind_z = position_from_depth(refracted_uv, depth, INV_PROJECTION_MATRIX).z;
	float refracted_gap = VERTEX.z - behind_z;
	float refraction = smoothstep(0.02, 0.12, refracted_gap) * on_screen;
	vec2 background_uv = mix(SCREEN_UV, refracted_uv, refraction);
	float optical_length = travel / max(2.0 * body_radius, 0.001);
	vec3 transmission = exp(log(max(base_color.rgb, vec3(0.01))) * tint_density * optical_length * 0.84);
	float background_distance = mix(gap, refracted_gap, refraction);
	float far_background = smoothstep(2.6, 5.5, background_distance / max(body_radius, 0.001));
	float background_lod = roughness * 2.0 + optical_length * 0.8 + 2.5 * far_background;
	vec3 background = textureLod(scene_color, background_uv, background_lod).rgb;
	vec3 transmitted = background * transmission;

	// Sample the lit opaque surface directly beneath this part of the gel.
	float floor_weight = ground_transmission * bend;
	if (floor_weight > 0.001) {
		vec3 foot = VERTEX - height * support_normal;
		vec4 clip = PROJECTION_MATRIX * vec4(foot, 1.0);
		vec2 uv = clip.xy / max(clip.w, 0.001) * 0.5 + 0.5;
		vec2 border = min(uv, 1.0 - uv);
		floor_weight *= smoothstep(0.0, 0.015, min(border.x, border.y)) * step(0.001, clip.w);
		float floor_depth = textureLod(scene_depth, uv, 0.0).r;
		vec3 hit = position_from_depth(uv, floor_depth, INV_PROJECTION_MATRIX);
		float error = distance(foot, hit) / body_radius;
		floor_weight *= 1.0 - smoothstep(0.08, 0.38, error);
		vec3 floor_light = textureLod(scene_color, uv, 1.2).rgb;
		// Keep a trace of blue even when the refracted ray hits the floor immediately.
		vec3 floor_tint = mix(vec3(1.0), base_color.rgb, tint_density * 0.5);
		transmitted = mix(transmitted, floor_light * floor_tint, floor_weight);
	}
#endif

	mat3 view_to_world = mat3(INV_VIEW_MATRIX);
	float fresnel = pow(1.0 - facing, fresnel_power);

	vec3 ray = -normalize(view_to_world * VIEW);
#if defined(SLIME_SCREEN_REFLECTION) && defined(SLIME_WATER_RECEIVER)
	vec4 transmitted_gel = vec4(0.0);
	bool lens = slime_ssr_enabled > 0.5 && use_cage_skin && !clear_shell;
	if (lens) {
		vec3 axes = max(face_extent,vec3(0.01));
		vec3 inside = view_to_world * water_ray;
		transmitted_gel = gel_transmission(VERTEX,inside,axes,face_center-world_point,
				mat3(VIEW_MATRIX),PROJECTION_MATRIX,INV_PROJECTION_MATRIX,SCREEN_UV,roughness);
		optical_length = mix(thickness,transmitted_gel.a,0.72);
		// Follow the refracted view in the stretched rest volume.
		// Avoid magnifying a small bubble into a streak at grazing angles.
		ray = normalize(mix(ray,normalize(inside/axes),0.46*smoothstep(0.08,0.55,facing)));
	}
#endif
	float exit_distance = -2.0 * dot(ray, rest_position);
	float bubbles = bubble(rest_position, ray, exit_distance, vec3(-0.45, -0.44, 0.30), 0.107);
	bubbles += bubble(rest_position, ray, exit_distance, vec3(0.45, -0.38, 0.12), 0.051);
	bubbles += bubble(rest_position, ray, exit_distance, vec3(-0.50, 0.31, 0.28), 0.034);
	bubbles += bubble(rest_position, ray, exit_distance, vec3(0.08, -0.35, 0.48), 0.023);
	bubbles += bubble(rest_position, ray, exit_distance, vec3(0.30, 0.39, -0.12), 0.031);

	vec3 detail_ray = normalize(mix(ray, view_to_world * water_ray, 0.18));
	float detail_exit = -2.0 * dot(detail_ray, rest_position);
	float micro_bubbles = bubble(rest_position, detail_ray, detail_exit, vec3(-0.57, 0.42, 0.06), 0.026);
	micro_bubbles += bubble(rest_position, detail_ray, detail_exit, vec3(-0.63, 0.48, 0.06), 0.014);
	micro_bubbles += bubble(rest_position, detail_ray, detail_exit, vec3(-0.08, 0.57, 0.20), 0.018);
	micro_bubbles += bubble(rest_position, detail_ray, detail_exit, vec3(0.12, 0.63, -0.20), 0.014);
	micro_bubbles += bubble(rest_position, detail_ray, detail_exit, vec3(0.49, 0.47, 0.25), 0.025);
	micro_bubbles += bubble(rest_position, detail_ray, detail_exit, vec3(0.58, 0.49, 0.22), 0.015);
	micro_bubbles += bubble(rest_position, detail_ray, detail_exit, vec3(0.50, -0.24, 0.24), 0.028);
	micro_bubbles += bubble(rest_position, detail_ray, detail_exit, vec3(-0.30, -0.42, -0.17), 0.019);

	float detail_aa = length(fwidth(rest_position)) * 0.65;
	float wisps = gel_wisp(rest_position, detail_ray, detail_exit, vec3(-0.34, 0.50, -0.10), vec3(0.22, 0.08, 0.12), detail_aa);
	wisps += 0.72 * gel_wisp(rest_position, detail_ray, detail_exit, vec3(0.32, 0.54, 0.13), vec3(0.14, -0.08, -0.12), detail_aa);
	wisps += 0.68 * gel_wisp(rest_position, detail_ray, detail_exit, vec3(0.46, -0.24, -0.20), vec3(0.14, 0.07, 0.13), detail_aa);
	vec3 internal_light = vec3(0.25, 0.80, 1.0) * (0.36 * micro_bubbles);
	internal_light += vec3(0.73, 0.84, 0.95) * (0.09 * wisps);
	internal_light *= 1.0 - smoothstep(0.025, 0.060, detail_aa);

	vec3 depth_tint = mix(vec3(0.42, 0.58, 0.85), vec3(0.60, 1.34, 1.0), bend);
	vec3 gel_tint = base_color.rgb * depth_tint * scatter_strength * optical_length;
	internal_light += vec3(0.21, 0.82, 1.0) * (0.55 * bubbles);
#ifdef SLIME_WATER_RECEIVER
	if (retained_water.y > 0.0) {
		float spread = retained_water.z;
		vec3 pocket = vec3(0.42 - 0.22 * spread, 0.20, 0.14 + 0.47 * spread);
		float pockets = bubble(rest_position, ray, exit_distance, pocket, 0.18);
		pockets += bubble(rest_position, ray, exit_distance, -pocket, 0.16);
		pockets += bubble(rest_position, ray, exit_distance, vec3(-pocket.x, 0.35, pocket.z), 0.12);
		internal_light += vec3(0.13, 0.62, 1.0) * pockets * retained_water.y;
	}
#endif
	internal_light += base_color.rgb * scatter_strength * (0.48 * bend);

	// Broad sky reflection with a narrow bright core, independent of the sun glint.
	vec3 reflected = view_to_world * reflect(-VIEW, normal);
	vec3 sky_delta = reflected - normalize(vec3(-0.56, 0.54, -0.63));
	sky_delta.z *= 1.9;
	float sky_distance = dot(sky_delta, sky_delta);
	float sheen = 0.82 * (1.0 - smoothstep(0.018, 0.052, sky_distance));
	sheen += 0.24 * (1.0 - smoothstep(0.0, 0.18, sky_distance));
	sheen *= 1.0 - smoothstep(0.68, 0.86, rest_position.z);
	vec3 shell_light = vec3(0.46, 0.82, 1.0) * 0.32 * pow(1.0 - facing, 2.0);
	shell_light += vec3(0.78, 0.92, 1.0) * sheen;
	shell_light *= 1.0 - contact;
	// Keep the expression upright as the gel rolls. Bubbles stay attached to the skin.
	vec3 face_position = rest_position;
	if (use_cage_skin && !chamber_view) {
		vec3 anchor = impact_band.z > 0.0 ? expression_point : world_point;
		vec3 p = (anchor - face_center) / max(face_extent, vec3(0.001));
		face_position = vec3(dot(p.xz, vec2(face_forward.y, -face_forward.x)), p.y, dot(p.xz, face_forward));
	}
	vec4 face = expression(face_position);
	vec3 cargo_tint = vec3(0.0);
	float cargo_coverage = 0.0;
	float covered = 0.0;
	float cargo_depth = 10000.0;
	for (int i = 0; i < carried_count; i++) {
		vec4 sphere = carried_spheres[i];
		vec3 to_item = (VIEW_MATRIX * vec4(sphere.xyz, 1.0)).xyz - VERTEX;
		float along = dot(to_item, -VIEW);
		float radial = length(to_item + VIEW * along) / max(sphere.w, 0.0001);
		float pulp = carried_colors[i].a;
		if (carried_trails[i].w > 0.0) {
			if (along <= 0.0 || radial > 1.85) {
				continue;
			}
			vec2 p = -(to_item + VIEW * along).xy / sphere.w;
			vec2 tail = (mat3(VIEW_MATRIX) * carried_trails[i].xyz).xy / sphere.w;
			vec3 dye = carried_colors[i].rgb;
			float shade = 1.0;
			float density;
			if (carried_tiles[i] == -2) {
				vec2 axis = vec2(0.86, 0.51);
				float stem = length(p - axis * clamp(dot(p, axis), -1.13, 1.13));
				vec2 fork = p + vec2(0.14, 0.08);
				fork.y -= clamp(fork.y, 0.0, 0.82);
				density = 1.0 - smoothstep(0.11, 0.27, min(stem, length(fork) + 0.06));
				shade = 1.5 - stem * 0.55;
			} else if (carried_tiles[i] < 0) {
				// Isometric cube with a softly bevelled silhouette and three lit faces.
				float edge = max(abs(p.x), dot(abs(p), vec2(0.5, 0.866)));
				float top = smoothstep(-0.08, 0.08, p.y - abs(p.x) * 0.577);
				shade = mix(mix(0.48, 0.85, smoothstep(-0.07, 0.07, p.x)), 1.55, top);
				density = 1.0 - smoothstep(0.72, 0.99, edge);
			} else {
				if (carried_tiles[i] > 0) {
					vec2 uv = vec2(0.5) + p * vec2(0.2, -0.2);
					uv.x = (uv.x + float(carried_tiles[i] - 1)) / 5.0;
					vec4 pigment = textureLod(cargo_atlas, uv, 2.0);
					dye = mix(dye, pigment.rgb, 0.2 * pigment.a * (1.0 - pulp));
				}
				float dist = length(p * mix(vec2(1.0), vec2(0.90, 1.12), pulp));
				density = 1.0 - smoothstep(0.32, 1.13, dist);
				shade = 1.25 - 0.32 * dist;
			}
			float wake = 0.32 * length(tail) * (1.0 - smoothstep(0.0, 0.95, length(p - tail)));
			float coverage = max(density, wake) * (0.87 - 0.4 * fresnel);
			if (coverage > 0.001) {
				// Keep the grinding tool legible through the translucent fruit.
				float layer = carried_tiles[i] == -1 ? -1.0 / along : along;
				float visible = layer < cargo_depth ? coverage : coverage * (1.0 - cargo_coverage);
				float combined = cargo_coverage + coverage * (1.0 - cargo_coverage);
				cargo_tint = mix(cargo_tint, dye * shade, visible / combined);
				cargo_coverage = combined;
				cargo_depth = min(cargo_depth, layer);
			}
			continue;
		}
		if (pulp > 0.0) {
			vec2 p = (to_item + VIEW * along).xy / max(sphere.w, 0.0001);
			float wave = sin(5.0 * p.x + TIME * 2.6) * cos(4.0 * p.y - TIME * 1.9);
			radial = mix(radial, length(p * vec2(0.83, 1.17)) + 0.085 * wave, pulp);
		}
		if (along > 0.0 && along < cargo_depth && radial < 1.02) {
			cargo_depth = along;
			cargo_coverage = (1.0 - smoothstep(0.90, 1.02, radial)) * (0.88 - 0.5 * fresnel);
			float item_light = 0.52 + 0.48 * sqrt(max(1.0 - radial * radial, 0.0));
			cargo_tint = mix(carried_colors[i].rgb * item_light, base_color.rgb * 0.45, 0.25);
			cargo_tint = mix(cargo_tint, carried_colors[i].rgb * 1.35 * item_light, pulp);
			cargo_coverage = mix(cargo_coverage, 1.0 - smoothstep(0.78, 1.02, radial), pulp);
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
	vec3 body_color = base_color.rgb * depth_tint * mix(0.52, 0.86, optical_length) + gel_tint;
#ifdef SLIME_SCREEN_REFLECTION
	if (lens) {
		float scatter = 1.0 - exp(-1.4*optical_length);
		float through = (1.0 - 0.60*scatter) * (1.0-fresnel) * (1.0-contact);
		float transmission = 0.45 * through;
		body_color *= 1.0-transmission;
		internal_light += transmitted_gel.rgb*transmission;
		internal_light += base_color.rgb * scatter_strength * scatter
				* (0.22 + 0.55 * pow(1.0-facing,2.0));
	}
#endif
#ifdef SLIME_FIRE
	vec3 local_point = (world_point - fire_origin) / fire_extent;
	body_color = vec3(0.055 + 0.08 * burn, 0.005, 0.002) * (0.55 + 0.45 * thickness);
	vec4 flame = inner_fire(local_point, detail_ray);
	internal_light = flame.rgb;
	// Approximate multiply scattered light through the cooler amber skin.
	body_color += vec3(0.42, 0.115, 0.025) * flame.a * (1.0 - fresnel);
	// A translucent skin catches the rolling reaction front even on the underside.
	float fold = fire_flow(local_point * 1.3);
	float tongue = smoothstep(0.08, 0.34, fold) * (1.0 - smoothstep(0.36, 0.48, fold));
	internal_light += vec3(1.0, 0.24, 0.016) * burn * tongue * (0.32 + 1.6 * fresnel);
	float upper = smoothstep(-0.45, 0.95, local_point.y);
	float warmth = burn * flicker * (0.11 + upper * 0.32);
	internal_light += vec3(1.0, 0.36, 0.025) * warmth * (0.25 + 1.4 * fresnel);
	shell_light += vec3(0.96, 0.42, 0.04) * warmth * pow(1.0 - facing, 1.6);
	internal_light += vec3(0.9, 0.061, 0.005) * (0.09 + burn) * (0.055 + fresnel);
	shell_light *= vec3(0.92, 0.52, 0.41);
	internal_light += vec3(1.7, 0.19, 0.012) * burn * smoothstep(0.74, 1.0, -local_point.y);
#endif
	if (cargo_sphere.w > 0.0) {
		vec3 to_cargo = (VIEW_MATRIX * vec4(cargo_sphere.xyz, 1.0)).xyz - VERTEX;
		float along = dot(to_cargo, -VIEW);
		float radial = length(to_cargo + VIEW * along) / cargo_sphere.w;
		covered = (1.0 - smoothstep(0.90, 1.02, radial)) * step(0.0, along);
		float sphere_light = 0.52 + 0.48 * sqrt(max(1.0 - radial * radial, 0.0));
		vec3 tinted_cargo = mix(cargo_color.rgb * sphere_light, base_color.rgb * 0.45, 0.25);
		body_color = mix(body_color, tinted_cargo, covered * (0.88 - 0.5 * fresnel));
		internal_light *= 1.0 - covered;
	}
	// Analytic transmission replaces only the clear part of a lens.
	// Opaque features retain their exact deformed mesh positions and depth.
	if (clear_shell && max(face.a, max(cargo_coverage, covered)) < 0.01) { discard; }
	ALBEDO = mix(mix(body_color, cargo_tint, cargo_coverage), face.rgb * 0.88, face.a);
	EMISSION = base_color.rgb * (0.055 + 0.07 * fresnel) * (1.0 - face.a);
	EMISSION += internal_light * (1.0 - face.a) * (1.0 - cargo_coverage);
	if (carried_count > 0 && cargo_sphere.w > 0.0) {
		EMISSION += cargo_tint * cargo_coverage * 0.32 * (1.0 - face.a);
	}
#else
	ALBEDO = mix(gel_tint, face.rgb * 0.88, face.a);
	float sky_facing = smoothstep(-0.25, 0.55, (view_to_world * normal).y);
	vec3 rim_light = mix(base_color.rgb, vec3(0.78, 0.88, 0.98), 0.60) * mix(0.24, 0.60, sky_facing);
	vec3 through_gel = mix(transmitted + internal_light, cargo_tint, cargo_coverage);
	float rim_reflection = fresnel * fresnel_strength * (1.0 - contact);
	EMISSION = mix(through_gel, rim_light, rim_reflection) * (1.0 - face.a);
	// The refracted sample already supplies the background portion of the color.
	ALPHA = 1.0;
#endif
	EMISSION += shell_light * (1.0 - face.a);
	ROUGHNESS = roughness * 0.82;
	METALLIC = 0.0;
	// Godot lights the wet surface with the scene probe and direct light.
	SPECULAR = 0.25 * (1.0 - contact);
	CLEARCOAT = 0.24 * (1.0 - contact);
	CLEARCOAT_ROUGHNESS = 0.13;
	vec2 deposit = snow_sample(receiver_weather.xyw, world_point.y, (view_to_world * normal).y,
			rest_position.xz * 1.8, snow_slope, snow_retention);
	if (deposit.x > 0.0) {
		float film = deposit.x * (1.0 - max(face.a, max(cargo_coverage, covered))) * (1.0 - contact);
		ALBEDO *= 1.0 - wet_darkening * film;
		EMISSION *= 1.0 - wet_darkening * film;
		ROUGHNESS = mix(ROUGHNESS, min(ROUGHNESS, roughness_wet), film);
		SPECULAR = mix(SPECULAR, 0.64, film);
		CLEARCOAT = mix(CLEARCOAT, 0.78, film);
		CLEARCOAT_ROUGHNESS = mix(CLEARCOAT_ROUGHNESS, 0.045, film);
		vec3 cell = rest_position / body_radius * 13.0;
		vec3 center = fract(cell) - 0.5;
		float phase = fract(sin(dot(floor(cell), vec3(41.2, 83.1, 17.3))) * 724.9);
		float bead = (1.0 - smoothstep(0.05, 0.21, length(center))) * smoothstep(0.36, 0.77, phase);
		bead *= film;
		float footprint = max(length(dFdx(cell)),length(dFdy(cell)));
		float glint = (1.0 - smoothstep(0.12,0.38,footprint)) * (0.18 + 0.42*fresnel);
		EMISSION += vec3(0.47, 0.61, 0.74) * bead * glint;
	}
	float frost = deposit.y * (1.0 - max(face.a, max(cargo_coverage, covered)));
	ALBEDO = snowy_color(ALBEDO, frost);
	EMISSION = mix(EMISSION, vec3(0.16, 0.19, 0.23), frost);
	ROUGHNESS = mix(ROUGHNESS, 0.89, frost);
	CLEARCOAT *= 1.0 - frost;
#ifdef SLIME_WATER_RECEIVER
	if (oil_state != vec4(0.0)) {
		vec3 local_gel = (world_point - oil_center) / body_radius;
		vec4 oil = oil_layer(normalize(rest_position), local_gel, view_to_world * VIEW, facing);
		float mask = oil.a * (1.0 - max(face.a, max(cargo_coverage, covered)));
		ALBEDO = mix(ALBEDO, oil.rgb * 0.52, mask);
		EMISSION = mix(EMISSION, oil.rgb * 0.62, mask);
		ROUGHNESS = mix(ROUGHNESS, mix(0.06, 0.86, oil_state.w), mask);
		CLEARCOAT *= 1.0 - oil_state.w * mask;
	}
#endif
#ifdef SLIME_SCREEN_REFLECTION
	// Wait for the final roughness and all opaque masks, including the single cargo sphere.
	float gel_visibility = (1.0 - max(face.a, max(cargo_coverage, covered))) * (1.0-contact) * (1.0-frost);
	float f0 = (refractive_index-1.0) / (refractive_index+1.0);
	float reflectance = mix(f0*f0, 1.0, fresnel);
	float clarity = 1.0 - smoothstep(0.24, 0.57, ROUGHNESS);
	float polish = clarity * gel_visibility;
	if (slime_ssr_enabled > 0.5 && use_cage_skin) {
		// Keep a soft blue core under a sharper image of the local surroundings.
		// The dedicated probe only illuminates this skin. Do not glaze the face.
		float coat = polish * mix(0.92, 1.0, deposit.x);
		float edge = smoothstep(0.0, 0.55, 1.0-facing);
		ROUGHNESS = mix(ROUGHNESS, 0.022, coat);
		SPECULAR = 0.92 * coat;
		CLEARCOAT = 0.76 * coat;
		CLEARCOAT_ROUGHNESS = mix(0.045, 0.025, deposit.x);
		ALBEDO *= 1.0 - coat * (0.28 + 0.30 * edge);
		EMISSION *= 1.0 - coat * (0.20 + 0.42 * edge);
	}
	float weight = reflectance * fresnel_strength * mix(0.82, 1.0, deposit.x) * polish;
	if (slime_ssr_enabled > 0.5 && weight > 0.012) {
		vec4 hit = gel_screen_hit(VERTEX + normal * 0.012, reflect(-VIEW,normal),
				ROUGHNESS, PROJECTION_MATRIX, INV_PROJECTION_MATRIX);
		// Replace part of the shell response, preserving existing illumination on misses.
		float share = weight * hit.a;
		ALBEDO *= 1.0-share;
		EMISSION = mix(EMISSION,hit.rgb,share);
		SPECULAR *= 1.0-share;
		CLEARCOAT *= 1.0-share;
	}
#endif
	if (impact_band.z > 0.0) {
		float edge = impact_band.x;
		float clean = 1.0 - max(face.a, max(cargo_coverage, covered));
		float sheen = 0.28 + 0.72 * smoothstep(-0.4, 0.88, (view_to_world * normal).y);
		float amount = impact_wave * impact_band.z * clean * sheen * (1.0 - frost);
		float crest = 0.88 * gel_bell(edge / 0.075) + 0.32 * gel_bell(edge / 0.155);
		float line = gel_bell((edge - 0.235) / 0.044);
		float shadow = gel_bell((edge + 0.12) / 0.09);
		float spot = gel_bell(impact_band.y / 0.43);
		vec3 wet = vec3(0.57, 0.86, 1.0);
		vec3 shine = wet * (impact_profile.x * 1.46 + impact_profile.y * 1.08) * crest;
		shine += wet * line * (0.78 * impact_profile.y + 0.24 * impact_profile.x);
		shine += vec3(1.0, 0.24, 0.105) * impact_profile.z *
				(0.64 * crest + 1.5 * spot * exp(-impact_age * 4.5));
		shine += vec3(1.0, 0.80, 0.49) * impact_profile.w *
				(1.16 * crest + 2.5 * spot * exp(-impact_age * 22.0));
		float shade = 1.0 - 0.35 * amount * shadow;
		ALBEDO *= shade;
		EMISSION = EMISSION * shade + amount * shine;
	}
	if (chamber_view && inspect_tissue) {
		EMISSION += COLOR.r * vec3(0.86, 0.46, 0.08);
	}
}
