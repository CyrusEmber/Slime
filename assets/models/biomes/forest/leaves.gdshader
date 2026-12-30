shader_type spatial;
#define FOREST_WIND
#include "res://assets/shaders/environment/biome_solid.gdshaderinc"

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float tip = smoothstep(2.1, 6.4, VERTEX.y);
	float gust = sin(TIME * 1.65 + dot(at.xz, vec2(0.46, 0.24)));
	VERTEX.xz += tip * (0.068 * gust + 0.018 * sin(TIME * 3.8 + at.z * 3.0)) * vec2(1.0, 0.38);
}
