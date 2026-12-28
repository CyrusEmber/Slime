shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;

uniform sampler2D path_map : filter_nearest, repeat_disable;
#include "res://assets/shaders/dragon_pose.gdshaderinc"
uniform sampler2D noise_map : repeat_enable, filter_linear_mipmap;
uniform vec3 route_data; // Length, metres per beat cycle, landing run.
instance uniform vec3 flight; // Arc distance, cycle phase, visibility.
varying float power;

vec3 path_at(float distance_m) {
	int last = textureSize(path_map, 0).x - 1;
	float k = clamp(distance_m / route_data.x, 0.0, 1.0) * float(last);
	int i = min(int(k), last - 1);
	return mix(texelFetch(path_map, ivec2(i, 0), 0).xyz,
		texelFetch(path_map, ivec2(i + 1, 0), 0).xyz, k - float(i));
}

vec3 tip_at(float age, int id, mat4 model) {
	// The first column of each baked wake panel is the outermost wing finger.
	vec3 tip = pose_at(id, flight.y - age * 0.5);
	if (age <= 0.0) {
		return (model * vec4(tip, 1.0)).xyz;
	}
	float d = max(0.0, flight.x - age * 0.5 * route_data.y);
	vec3 front = normalize(path_at(d + 2.0) - path_at(d - 2.0));
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), front));
	vec3 p = path_at(d) + mat3(right, cross(front, right), front) * tip;
	return p;
}

void vertex() {
	int id = int(VERTEX.x) * (textureSize(poses, 0).x / 2);
	float age = UV.x;
	vec3 p = tip_at(age, id, MODEL_MATRIX);
	vec3 tangent = tip_at(age + 0.009, id, MODEL_MATRIX) - tip_at(max(age - 0.009, 0.0), id, MODEL_MATRIX);
	vec3 side = cross(tangent, p - CAMERA_POSITION_WORLD);
	side /= max(length(side), 0.0001);
	float t = flight.y - age * 0.5;
	float beat = max(0.0, sin(t * 18.84956 - 1.35)) *
		clamp(5.0 * (0.52 + cos(t * 6.283185 - 2.1)), 0.0, 1.0);
	float fade = smoothstep(route_data.z * 0.85, route_data.z, flight.x - age * route_data.y * 0.5);
	power = (0.68 + 0.32 * beat) * fade * flight.z;
	// Retain a luminous core a few pixels wide when viewed from across the bay.
	float pixel = length(p - CAMERA_POSITION_WORLD) * 2.0 / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	float width = max(2.4 + 1.7 * beat, min(10.0, 4.5 * pixel)) * (1.0 - 0.7 * age);
	VERTEX = (VIEW_MATRIX * vec4(p + side * (UV.y * 2.0 - 1.0) * width, 1.0)).xyz;
}

void fragment() {
	float age = UV.x;
	float noise = texture(noise_map, vec2(age * 2.0 - flight.y * 4.0, UV.y * 0.12)).r;
	float radial = abs(2.0 * UV.y - 1.0 + (noise - 0.5) * age * 0.45);
	float core = 1.0 - smoothstep(0.0, 0.24, radial);
	float halo = 1.0 - smoothstep(0.0, 1.0, radial);
	float fade = (1.0 - smoothstep(0.02, 1.0, age)) * power;
	ALBEDO = mix(vec3(1.5, 0.105, 0.008), vec3(5.2, 1.9, 0.16), core);
	ALPHA = fade * (0.43 * halo + 0.57 * core) * (0.74 + noise * 0.52);
}
