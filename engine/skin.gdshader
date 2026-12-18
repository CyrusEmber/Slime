shader_type spatial;
render_mode cull_disabled;

uniform sampler2D cage_positions : filter_nearest, repeat_disable;
uniform sampler2D cage_faces : filter_nearest, repeat_disable;
uniform vec4 tint : source_color;
uniform float surface_roughness;

vec3 node_position(int id) {
	return texelFetch(cage_positions, ivec2(id, 0), 0).xyz;
}

// The first row stores ranges into the packed directed one-ring.
vec3 node_normal(int id, vec3 p) {
	ivec2 span = ivec2(texelFetch(cage_faces, ivec2(id, 0), 0).xy);
	int width = textureSize(cage_faces, 0).x;
	vec3 sum = vec3(0.0);
	for (int i = span.x; i < span.y; ++i) {
		ivec2 pair = ivec2(texelFetch(cage_faces, ivec2(i % width, 1 + i / width), 0).xy);
		sum += cross(node_position(pair.y) - p, node_position(pair.x) - p);
	}
	return sum * inversesqrt(max(dot(sum, sum), 1e-20));
}

void vertex() {
	ivec3 ids = ivec3(CUSTOM0.xyz);
	vec3 a = node_position(ids.x);
	vec3 b = node_position(ids.y);
	vec3 c = node_position(ids.z);
	vec3 w = CUSTOM1.xyz;
	vec3 n = node_normal(ids.x, a) * w.x + node_normal(ids.y, b) * w.y + node_normal(ids.z, c) * w.z;
	n = normalize(n);
	vec3 offset_normal = CUSTOM1.w > 0.5 ? normalize(cross(c-a, b-a)) : n;
	VERTEX = a * w.x + b * w.y + c * w.z + offset_normal * CUSTOM0.w;
	vec3 t = (b - a) * CUSTOM2.x + (c - a) * CUSTOM2.y;
	t -= n * dot(n, t);
	if (dot(t, t) < 1e-12) {
		t = cross(n, abs(n.y) < 0.9 ? vec3(0, 1, 0) : vec3(1, 0, 0));
	}
	NORMAL = n;
	TANGENT = normalize(t);
	BINORMAL = cross(n, TANGENT) * CUSTOM2.z;
}

void fragment() {
	ALBEDO = tint.rgb;
	ROUGHNESS = surface_roughness;
}
