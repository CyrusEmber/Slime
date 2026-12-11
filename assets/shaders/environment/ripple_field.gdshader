shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://assets/shaders/environment/splash_crest.gdshaderinc"

// Packed source data is in world metres. A moving texture window samples the
// same positions and ages, so it has no history to shift or resample.
uniform vec4 area;
uniform int source_count = 0;
uniform vec4 sources[64]; // world XZ, age, faded height (m)
uniform vec4 shapes[64];  // radius, velocity XZ, source kind

uniform vec2 footprints[64]; // rigid footprint or slime crossing direction bias
uniform int bow_count = 0;
uniform vec4 bow_sites[4]; // center XZ, wetted radius, pressure
uniform vec2 bow_headings[4];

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

// X is displacement, Y is the fine crest, Z is signed transient foam.
vec3 slime_entry(vec2 offset, float age, vec4 shape, vec2 bias) {
	float distance = length(offset);
	float contact = shape.x * 0.6;
	float along = dot(offset, bias) / max(distance, max(contact * 0.65, 0.001));
	float angle = atan(offset.y, offset.x + 0.00001);
	float gap = splash_crest_gap(offset, age, contact, shape.y, along);
	float width = max(0.22, contact * 0.43) + 0.08 * age;
	float lift = smoothstep(0.055, 0.179, age) * (1.0 + 0.40 * along);
	float shoulder_width = width * mix(1.28, 0.74, smoothstep(-0.034, 0.038, gap));
	float crest = (1.0 - smoothstep(0.0, shoulder_width, abs(gap))) * lift;
	float trough = (1.0 - smoothstep(0.0, width * 1.20, abs(gap + width * 1.23)))
		* lift * smoothstep(contact * 0.12, contact * 0.85, distance);
	float bowl = smoothstep(0.0, 0.044, age) * (1.0 - smoothstep(0.063, 0.182, age))
		* (1.0 - smoothstep(contact * 0.47, contact * 1.39, distance));

	// Foam rides scattered sections of the lip and dissolves as it spreads.
	float fragments = sin(11.0 * angle + 1.35 * sin(3.0 * angle))
		+ 0.67 * sin(19.0 * angle - 1.4) + 0.43 * sin(33.0 * angle + 0.5);
	float foam = smoothstep(0.42, 1.21, fragments)
		* (1.0 - smoothstep(0.05, 0.145, abs(gap + 0.014)))
		* smoothstep(0.162, 0.285, age) * (1.0 - smoothstep(0.40, 0.71, age));
	float clear_contact = (1.0 - smoothstep(contact * 0.97, contact * 1.48, distance))
		* smoothstep(0.0, 0.034, age) * (1.0 - smoothstep(0.35, 0.76, age));
	float ridge = 1.0 - smoothstep(0.006, width * 0.52, abs(gap + 0.012));
	float hollow = 1.0 - smoothstep(0.012, width * 0.69, abs(gap + width * 0.63));
	float fine = (0.89 * ridge - 0.24 * hollow) * lift;
	float wash_wave = 0.0;
	if (age > 0.196 && age < 0.72 && distance < contact * 1.6 + 0.72) {
		vec2 wash = splash_wash_gaps(offset, age, contact, bias);
		vec2 ridges = 1.0 - smoothstep(vec2(0.019), vec2(0.096, 0.125), abs(wash));
		vec2 valleys = 1.0 - smoothstep(vec2(0.024), vec2(0.096, 0.116),
			abs(wash + vec2(0.062, 0.074)));
		float strength = splash_wash_strength(age) * splash_wash_room(gap);
		wash_wave = (0.84 * ridges.x - 0.52 * valleys.y
			+ 0.76 * ridges.y - 0.36 * valleys.x) * strength;
		fine += dot(vec2(0.19, 0.15), ridges - valleys * 0.50) * strength;
	}
	return vec3(1.95 * crest - 0.42 * trough - 2.02 * bowl + wash_wave, fine,
		0.72 * foam - clear_contact);
}

vec3 slime_exit(vec2 offset, float age, vec4 shape, vec2 bias) {
	float distance = length(offset);
	float contact = shape.x * 0.6;
	float along = dot(offset, bias) / max(distance, 0.15);
	float front = contact * 0.68 + shape.y * age * 0.86 * (1.0 - 0.36 * along);
	float gap = distance - front;
	float lift = smoothstep(0.0, 0.10, age) * (1.0 - 0.25 * along);
	float crest = (1.0 - smoothstep(0.0, 0.21, abs(gap))) * lift;
	float skim = (1.0 - smoothstep(0.0, 0.12, abs(gap + 0.014))) * lift;
	float footprint = 1.0 - smoothstep(contact * 0.24, contact * 0.93, distance);
	float lift_off = smoothstep(0.0, 0.035, age) * (1.0 - smoothstep(0.049, 0.15, age));
	float settle = smoothstep(0.06, 0.14, age) * (1.0 - smoothstep(0.15, 0.31, age));
	float contact_foam = footprint * smoothstep(0.0, 0.035, age)
		* (1.0 - smoothstep(0.14, 0.34, age));
	return vec3(crest + footprint * (1.7 * lift_off - 0.72 * settle), 0.40 * skim, -contact_foam);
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
	float foam = 0.0;
	float breaking = 0.0;
	for (int i = 0; i < bow_count; i++) {
		vec4 site = bow_sites[i];
		vec2 offset = (world_xz - site.xy) / max(0.01, site.z);
		float r = length(offset);
		float lead = dot(offset, bow_headings[i]) / max(0.01, r);
		float exposure = smoothstep(-0.72, 0.70, lead);
		float shoulder = 1.17 + 0.22 * exposure;
		float face = (r - shoulder) / (r > shoulder ? 0.33 : 0.48);
		float ramp = site.w * exposure * exp(-face * face);
		displacement += 0.052 * ramp;
		height += 0.009 * ramp;
		breaking += ramp * 0.72;
	}
	for (int i = 0; i < source_count; i++) {
		vec4 source = sources[i];
		vec4 shape = shapes[i];
		vec2 offset = world_xz - source.xy;
		if (dot(offset, offset) > 25.0) {
			continue;
		}
		if (shape.w == 5.0) {
			vec2 travel = normalize(shape.yz);
			float distance = length(offset);
			float forward = dot(offset, travel) / max(distance, 0.001);
			float side = dot(offset, vec2(-travel.y, travel.x));
			float reach = shape.x * 1.13 + length(shape.yz) * source.z;
			float bend = sin(8.0 * side + 2.1 * source.x) * smoothstep(0.04, 0.45, abs(side));
			float gap = distance - reach + 0.055 * bend;
			float width = 0.095 + 0.065 * source.z;
			float slope = gap / width;
			float crest = exp(-slope * slope);
			float inner = (gap + width * 1.55) / (width * 1.25);
			float trough = exp(-inner * inner);
			float arc = smoothstep(-0.63, 0.62, forward);
			float build = smoothstep(0.0, 0.075, source.z);
			float ridge = (crest - 0.60 * trough) * arc / (1.0 + 1.25 * source.z);
			float shoulder = smoothstep(0.15, 0.72, abs(side) / max(distance, 0.01));
			float back_gap = (gap + 0.31 + 0.15 * source.z) / width;
			float secondary = exp(-back_gap * back_gap) * shoulder * arc;
			// Short crossing folds stay in the vacated path. The broad
			// shoulder above carries on beyond them on its original heading.
			float path = exp(-dot(offset, offset) / max(0.05, 1.65 * shape.x * shape.x));
			float along = dot(offset, travel);
			float folds = sin(15.0 * side + 1.4 * sin(8.0 * along) + 5.0 * source.z)
					* cos(9.0 * along - 6.0 * source.z);
			// The shoulders leave divergent packets across the path. Each has
			// a leading ridge and progressively smaller trailing folds.
			float flank = abs(side) - (0.95 * shape.x + 1.18 * source.z + 0.25 * along);
			float phase = 16.0 * flank + 1.1 * sin(4.0 * along + 0.5 * side);
			float fan = exp(-3.8 * flank * flank - 2.6 * along * along);
			float packet = cos(phase) * fan;
			displacement += source.w * build * (1.30 * ridge + 0.55 * secondary + 0.72 * path * folds + 1.35 * packet);
			height += source.w * build * (0.37 * ridge + secondary * 0.45
					+ 0.63 * path * folds + 0.24 * crest * arc * bend + 0.55 * packet);
			// Separate broken water left at contact from the longer unbroken swell.
			float wake_rim = smoothstep(0.2, 0.92, cos(phase)) * fan;
			float churn = path * smoothstep(-0.1, 0.85, folds) + wake_rim * 0.54;
			breaking += source.w * build * (36.0 * churn + 12.0 * crest * arc);
		} else if (shape.w >= 3.0) {
			vec3 crossing = shape.w == 3.0
				? slime_entry(offset, source.z, shape, footprints[i])
				: slime_exit(offset, source.z, shape, footprints[i]);
			displacement += crossing.x * source.w;
			height += crossing.y * source.w;
			foam += crossing.z * smoothstep(0.0, 0.007, source.w);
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
	// B encodes contact foam suppression below 0.5 and crest foam above it.
	COLOR = vec4(stored, 0.5 + 0.5 * clamp(foam * window, -1.0, 1.0),
			1.0 - 0.5 * clamp(breaking * window, 0.0, 1.0));
}
