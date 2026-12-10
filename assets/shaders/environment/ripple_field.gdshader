shader_type canvas_item;
render_mode unshaded, blend_disabled;

// Packed source data is in world metres. A moving texture window samples the
// same positions and ages, so it has no history to shift or resample.
uniform vec4 area;
uniform int source_count = 0;
uniform vec4 sources[64]; // world XZ, age, faded height (m)
uniform vec4 shapes[64];  // radius, velocity XZ, source kind

uniform vec2 footprints[64]; // rigid footprint or slime crossing direction bias

float ring(vec2 offset, float age, vec4 shape, vec2 half_span) {
	float span_sq = dot(half_span, half_span);
	if (span_sq > 0.0001) {
		offset -= half_span * clamp(dot(offset, half_span) / span_sq, -1.0, 1.0);
	}
	float radius = shape.x * 0.6 + shape.y * age;
	float wavelength = max(0.22, shape.x * 0.56);
	float distance = length(offset);
	float gap = (distance - radius) / wavelength;
	if (gap > 0.6 || gap < -2.1) {
		return 0.0;
	}
	float envelope = exp(-0.9 * gap * gap);
	return cos(TAU * gap) * envelope * smoothstep(0.0, wavelength * 0.6, distance);
}

// Fine outgoing waves, broad mesh displacement, and contact foam suppression.
vec3 slime_crossing(vec2 offset, float age, vec4 shape, vec2 bias, bool leaving) {
	float distance = length(offset);
	float contact = shape.x * 0.6;
	float along = dot(offset, bias) / max(distance, max(contact * 0.65, 0.001));
	float travel = shape.y * (0.28 * age + 0.72 * 0.40 * (1.0 - exp(-age / 0.40)));
	float reach = travel * (1.0 + 0.72 * along);
	float front = contact * (leaving ? 0.76 : 0.90) + reach;
	float width = max(0.29, contact * 0.70) + 0.16 * age;
	float crest = (1.0 - smoothstep(0.0, width, abs(distance - front)))
		* smoothstep(contact * 0.34, contact * 0.80, distance)
		* smoothstep(0.055, 0.17, age) * (1.0 - smoothstep(0.22, 0.76, age));
	float footprint = 1.0 - smoothstep(contact * 0.32, contact * 1.04, distance);
	float contact_pulse = smoothstep(0.0, 0.046, age) * (1.0 - smoothstep(0.055, 0.20, age));
	float recoil = smoothstep(0.065, 0.16, age) * (1.0 - smoothstep(0.16, 0.36, age));
	float center_height = leaving ? 3.9 * contact_pulse - 1.8 * recoil : -3.7 * contact_pulse;
	float displacement = 2.6 * crest * (1.0 + 0.60 * along) + footprint * center_height;

	float wavelength = max(0.31, contact * 0.65) + 0.15 * age;
	float gap = (distance - (front + contact * 0.24 + reach * 0.32)) / wavelength;
	float fine = cos(TAU * gap) * exp(-0.95 * (gap + 0.34) * (gap + 0.34));
	fine *= smoothstep(contact * 0.35, contact * 0.94, distance)
		* smoothstep(0.025, 0.12, age) * (0.92 + 0.52 * along);
	float clear_contact = (1.0 - smoothstep(contact * 1.30, contact * 2.45, distance))
		* smoothstep(0.0, 0.035, age) * (1.0 - smoothstep(0.23, 0.48, age));
	return vec3(fine, displacement, clear_contact);
}

float wake(vec2 offset, float age, vec4 shape) {
	vec2 direction = normalize(shape.yz);
	float along = dot(offset, direction);
	float side = abs(dot(offset, vec2(-direction.y, direction.x)));
	float reach = shape.x * 0.60 + 0.38 * age;
	float gap = (side - reach) / 0.145;
	float stretch = max(shape.x, length(shape.yz) * 0.25);
	float trail = along / stretch;
	if (abs(gap) > 2.0 || abs(trail) > 2.0) {
		return 0.0;
	}
	// Older samples spread sideways. Neighbouring samples connect into two
	// continuous arms and fade as they fall behind the floating body.
	return cos(PI * gap) * exp(-2.0 * gap * gap - 2.0 * trail * trail);
}

void fragment() {
	vec2 world_xz = area.xy + UV * area.zw;
	float height = 0.0;
	float displacement = 0.0;
	float clear_contact = 0.0;
	for (int i = 0; i < source_count; i++) {
		vec4 source = sources[i];
		vec4 shape = shapes[i];
		vec2 offset = world_xz - source.xy;
		if (dot(offset, offset) > 25.0) {
			continue;
		}
		if (shape.w == 3.0 || shape.w == 4.0) {
			vec3 crossing = slime_crossing(offset, source.z, shape, footprints[i], shape.w == 4.0);
			height += crossing.x * source.w;
			displacement += crossing.y * source.w;
			clear_contact = max(clear_contact, crossing.z);
		} else {
			float profile = shape.w == 1.0 ? wake(offset, source.z, shape)
				: ring(offset, source.z, shape, footprints[i]);
			height += profile * source.w;
		}
	}
	vec2 edge = min(UV, vec2(1.0) - UV);
	float window = smoothstep(0.0, 0.04, min(edge.x, edge.y));
	// R encodes fine ripples in ±0.02 m. G encodes mesh displacement in ±0.064 m.
	vec2 stored = clamp(0.5 + vec2(height * 25.0, displacement / 0.128) * window, 0.0, 1.0);
	COLOR = vec4(stored, clear_contact * window, 1.0);
}
