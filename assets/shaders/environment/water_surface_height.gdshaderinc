uniform sampler2D bed_height : hint_default_black, filter_linear, repeat_disable;
uniform sampler2D height_field : filter_linear, repeat_disable;
uniform float water_extent = 64.0;
uniform float water_level = 0.0;
uniform float water_phase = 1.75;
uniform bool ocean_waves = false;
uniform bool crest_live = false;
uniform sampler2DArray displacements : filter_linear, repeat_enable;
uniform vec4 map_scales[3]; // GodotOceanWaves UV scale, displacement gain, normal gain
uniform bool ripple_enabled = false;
uniform bool shore_trial = false;
uniform sampler2D shore_state : filter_linear, repeat_disable;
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

float shore_weight(vec2 xz, float depth) {
	if (!shore_trial || !ripple_enabled) return 0.0;
	vec2 uv = (xz - ripple_rect.xy) / ripple_rect.zw;
	vec2 edge = min(uv, 1.0 - uv);
	return smoothstep(0.0, 0.08, min(edge.x, edge.y)) * (1.0 - smoothstep(0.17, 0.38, depth));
}

// The Wakes preview uses nine world-anchored cascades at base scale 4 m.
vec4 crest_sample(sampler2DArray data, vec2 xz) {
	float lod = clamp(log2(max(1.0, max(abs(xz.x), abs(xz.y)) / 4.0)), 0.0, 7.0);
	float slice = floor(lod);
	vec2 uv = xz / (16.0 * exp2(slice));
	vec4 a = textureLod(data, vec3(uv + 0.5, slice), 0.0);
	vec4 b = textureLod(data, vec3(uv * 0.5 + 0.5, slice + 1.0), 0.0);
	return mix(a, b, clamp((fract(lod) - 0.15) / 0.7, 0.0, 1.0));
}

vec3 ambient_water_offset(vec2 xz, float depth) {
	if (crest_live) {
		return crest_sample(displacements, xz).xyz * smoothstep(0.0, 0.08, depth);
	}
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
	displacement *= smoothstep(0.05, 0.45, depth) * (1.0 - shore_weight(xz, depth));
	return displacement;
}

float entry_depth_weight(float depth) {
	return smoothstep(0.045, 0.25, depth);
}

float crossing_water_offset(vec2 xz, float depth) {
	vec2 ruv = (xz - ripple_rect.xy) / ripple_rect.zw;
	if (ripple_enabled && all(greaterThan(ruv, vec2(0.0))) && all(lessThan(ruv, vec2(1.0)))) {
		float height = (textureLod(height_field, ruv, 0.0).g - 0.5) * 0.256;
		float local = height * entry_depth_weight(depth);
		if (shore_trial) {
			float column = textureLod(shore_state, ruv, 0.0).x;
			float bed = textureLod(bed_height, xz / water_extent + 0.5, 0.0).r - water_level;
			float rise = column + max(0.0, bed) * smoothstep(0.0, 0.001, column);
			local = mix(local, rise, shore_weight(xz, depth));
		}
		return local;
	}
	return 0.0;
}
