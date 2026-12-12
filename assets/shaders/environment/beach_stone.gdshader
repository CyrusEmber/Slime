shader_type spatial;

global uniform float world_wetness;
#include "res://assets/shaders/environment/water_clip.gdshaderinc"

varying vec3 world;
varying float up;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up = (MODEL_NORMAL_MATRIX * NORMAL).y;
}

float hash2(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float grain(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(hash2(i), hash2(i + vec2(1,0)), f.x),
	           mix(hash2(i + vec2(0,1)), hash2(i + vec2(1,1)), f.x), f.y);
}

void fragment() {
	if (below_mirror_plane(CAMERA_VISIBLE_LAYERS, world.y)) {
		discard;
	}
	vec2 uv = world.xz + world.y * vec2(0.62, -1.8);
	float detail = grain(uv * 82.0);
	float patch = grain(uv * 4.2) + 0.25 * grain(uv * 17.0) + 0.14 * detail;
	float moss = smoothstep(0.67, 0.85, patch) * smoothstep(0.32, 0.8, up);
	float wet = max(world_wetness, 1.0 - smoothstep(0.045, 0.115, world.y - water_clip_y + detail * 0.023));
	float seam = 1.0 - smoothstep(0.0, 0.09, abs(fract(world.y * 8.0 - world.x * 1.9 + patch * 0.34) - 0.5));
	vec3 rock = COLOR.rgb * (0.49 + 0.38 * patch + 0.19 * detail - 0.28 * seam);
	ALBEDO = mix(rock, vec3(0.15, 0.205, 0.036) * (0.48 + detail), moss) * (1.0 - 0.48 * wet);
	ROUGHNESS = mix(0.89, 0.32, wet * (1.0 - 0.8 * moss));
}
