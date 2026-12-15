#include "res://assets/shaders/environment/crest_cascade.gdshaderinc"
uniform sampler2DArray crest_displacement : filter_linear, repeat_disable;
uniform float water_level;
const float POP_AGE = 0.28;

float fire_surface(vec2 xz) {
	vec3 lod = cascade(xz);
	vec2 rest = xz - sample_lod(crest_displacement, xz, lod).xz;
	return water_level + sample_lod(crest_displacement, rest, lod).y;
}
