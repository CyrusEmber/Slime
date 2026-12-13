uniform sampler2D bed_height : hint_default_black, filter_linear, repeat_disable;
uniform sampler2D height_field : filter_linear, repeat_disable;
uniform float water_extent = 64.0;
uniform float water_level = 0.0;
uniform float water_phase = 1.75;
uniform bool ocean_waves = false;
uniform sampler2DArray displacements : filter_linear, repeat_enable;
uniform vec4 map_scales[3]; // GodotOceanWaves UV scale, displacement gain, normal gain
uniform bool ripple_enabled = false;
uniform vec4 ripple_rect = vec4(-8.0, -8.0, 16.0, 16.0);
// Packed by WaterWaves.spectrum. The first twelve components deform the
// mesh and sheet roots. Remaining bands only contribute to lighting.
uniform vec4 wave_band[24]; // wave vector, amplitude, angular frequency
uniform vec4 wave_shape[24]; // horizontal amplitude XZ (heading for fine waves), phase, crest coefficient

float swell_profile(float s, float crest) {
	return s + crest * (s * s - 0.5);
}

float surface_bed_depth(vec2 xz) {
	return max(0.0, water_level - textureLod(bed_height, xz / water_extent + 0.5, 0.0).r);
}

vec3 ambient_water_offset(vec2 xz, float depth) {
	vec3 displacement = vec3(0.0);
	if (ocean_waves) {
		for (int i = 0; i < 3; i++) {
			vec4 scales = map_scales[i];
			if (scales.z > 0.0) {
				displacement += textureLod(displacements, vec3(xz * scales.xy, float(i)), 0.0).xyz * scales.z;
			}
		}
	} else {
		for (int i = 0; i < 12; i++) {
			vec4 w = wave_band[i];
			vec4 shape = wave_shape[i];
			float phase = dot(w.xy, xz) - w.w * water_phase + shape.z;
			displacement.xz += shape.xy * cos(phase);
			displacement.y += w.z * swell_profile(sin(phase), shape.w);
		}
	}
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
