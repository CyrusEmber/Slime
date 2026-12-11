#include "res://assets/shaders/environment/water_common.gdshaderinc"

uniform sampler2D bed_height : hint_default_black, filter_linear, repeat_disable;
uniform sampler2D height_field : filter_linear, repeat_disable;
uniform float water_extent = 64.0;
uniform float water_level = 0.0;
uniform float water_phase = 1.75;
uniform bool ripple_enabled = false;
uniform vec4 ripple_rect = vec4(-8.0, -8.0, 16.0, 16.0);
uniform vec3 wave_a = vec3(0.0);
uniform vec3 wave_a2 = vec3(0.0);
uniform vec3 wave_b = vec3(0.0);
uniform vec3 wave_b2 = vec3(0.0);
uniform vec3 wave_c = vec3(0.0);
uniform vec3 wave_c2 = vec3(0.0);

float surface_bed_depth(vec2 xz) {
	return max(0.0, water_level - textureLod(bed_height, xz / water_extent + 0.5, 0.0).r);
}

vec3 ambient_water_offset(vec2 xz, float depth) {
	if (wave_a.z <= 0.0) {
		return vec3(0.0);
	}
	vec3 displacement = water_offset(xz, water_phase, wave_a, wave_a2, wave_b, wave_b2, wave_c, wave_c2);
	displacement *= smoothstep(0.05, 0.45, depth);
	float amplitude = length(displacement);
	if (amplitude > 0.06) {
		displacement *= 0.06 / amplitude;
	}
	return displacement;
}

float entry_depth_weight(float depth) {
	return smoothstep(0.045, 0.25, depth);
}

float crossing_water_offset(vec2 xz, float depth) {
	vec2 ruv = (xz - ripple_rect.xy) / ripple_rect.zw;
	if (ripple_enabled && all(greaterThan(ruv, vec2(0.0))) && all(lessThan(ruv, vec2(1.0)))) {
		float height = (textureLod(height_field, ruv, 0.0).g - 0.5) * 0.128;
		return height * entry_depth_weight(depth);
	}
	return 0.0;
}
