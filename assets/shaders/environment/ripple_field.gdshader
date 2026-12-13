shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://assets/shaders/environment/splash_crest.gdshaderinc"

// Packed source data is in world metres. A moving texture window samples the
// same positions and ages, so it has no history to shift or resample.
uniform vec4 area;
uniform int source_count = 0;
uniform vec4 sources[64]; // world XZ, age, faded height (m)
uniform vec4 shapes[64];  // radius, velocity XZ, source kind

uniform vec2 footprints[64]; // rigid half-span, crossing bias or push speed in X
uniform int bow_count = 0;
uniform vec4 bow_sites[4]; // center XZ, wetted radius, pressure
uniform vec2 bow_headings[4];
uniform vec2 bow_feet[100]; // radius and local head, 25 samples per sheet
uniform sampler2D flow_field : filter_nearest, repeat_disable;
uniform sampler2D dynamic_waves : filter_linear, repeat_disable;
uniform bool dynamic_waves_enabled = false;
uniform vec2 flow_origin;
uniform bool flow_active = false;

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

// Short gravity waves from the two shoulders. Reconstruct the time the
// body passed this point so adjacent samples agree on the phase. The
// crests move through their envelope at twice the group speed.
float flank_ripples(vec2 offset, float age, vec4 shape) {
	float speed = max(0.01, length(shape.yz));
	vec2 heading = shape.yz / speed;
	float along = dot(offset, heading);
	float passed = age - along / speed;
	if (abs(along) > 0.60 || passed < 0.0) {
		return 0.0;
	}
	float side = abs(dot(offset, vec2(-heading.y, heading.x))) - 1.10 * shape.x;
	float gap = side - 0.385 * passed;
	float envelope = exp(-15.0 * along * along - 7.2 * gap * gap);
	float phase = (side - 0.77 * passed) * (TAU / 0.38);
	return cos(phase) * envelope * smoothstep(0.0, 0.13, passed) * smoothstep(0.0, 0.10, age);
}

// A moving contact leaves two diverging packets. At a given point on the
// path, adjacent samples agree on when the body passed it, even as it turns.
// Each sample retains its own world-space origin and launch velocity.
vec3 push_wave(vec2 offset, float age, vec4 shape, float speed) {
	float wave_speed = length(shape.yz);
	vec2 travel = shape.yz / max(0.001, wave_speed);
	float along = dot(offset, travel);
	float side = dot(offset, vec2(-travel.y, travel.x));
	float radius = shape.x;
	float distance_m = length(offset);
	float forward = along / max(distance_m, 0.001);
	float gap = distance_m - radius * 1.13 - wave_speed * age;
	float width = 0.105 + 0.08 * age;
	float slope = gap / width;
	float inner = (slope + 1.65) * 0.8;
	float crest = exp(-slope * slope);
	float arc = smoothstep(-0.50, 0.68, forward);
	float ridge = (crest - 0.52 * exp(-inner * inner)) * arc / (1.0 + 1.4 * age);
	vec3 wave = vec3(1.10 * ridge, 0.28 * ridge, 11.0 * crest * arc);

	// A released front only carries its radial impulse. The trailing water
	// comes from the samples emitted during the push.
	if (speed > 0.0) {
		float passed = age - along / max(speed, 0.85);
		float trail = exp(-5.0 * along * along) * smoothstep(-0.12, 0.14, passed);
		float spread = 0.76 * wave_speed * passed;
		float lateral = abs(side) - (0.89 * radius + spread);
		float bend = 0.075 * sin(7.0 * along + 3.0 * side) + 0.24 * along * along;
		bend += 0.052 * sin(8.0 * passed + 4.0 * side);
		float flank = lateral + bend;
		float phase = (flank + 0.115 * passed) * 14.0 / (1.0 + 0.27 * max(0.0, passed));
		float fan = trail * exp(-5.2 * (flank + 0.12) * (flank + 0.12));
		float roll = cos(phase);
		float packet = fan * (roll + 0.27 * cos(2.0 * phase + 0.85));
		// Surface pushed aside by the shoulders rushes back across the track.
		float stern = along + 0.83 * radius;
		float core = exp(-4.6 * stern * stern - side * side / max(0.05, 1.4 * radius * radius));
		float curl = 14.0 * side + 1.7 * sin(9.0 * passed + 3.0 * side);
		float churn = core * cos(curl) * sin(12.0 * passed + 1.7 * along);
		float wash = abs(side) - radius + 0.57 * wave_speed * age;
		float fold = core * cos(20.0 * wash + 1.2 * sin(9.0 * stern + curl)) * exp(-9.0 * wash * wash);
		float broken = fan * smoothstep(0.12, 0.95, roll) + core * smoothstep(-0.42, 0.38, churn + fold);
		wave += vec3(0.94 * packet + 0.72 * churn + 0.65 * fold,
				0.32 * packet + 0.42 * churn + 0.39 * fold, 45.0 * broken);
	}
	return wave * smoothstep(0.0, 0.075, age);
}

void fragment() {
	vec2 world_xz = area.xy + UV * area.zw;
	float height = 0.0;
	float displacement = 0.0;
	float foam = 0.0;
	float breaking = 0.0;
	if (flow_active) {
		// The window can follow the player between two fixed simulation ticks.
		vec2 cell = (world_xz - flow_origin) / area.zw;
		vec4 flow = texture(flow_field, cell);
		if (any(lessThan(cell, vec2(0.0))) || any(greaterThanEqual(cell, vec2(1.0)))) {
			flow = vec4(0.0);
		}
		// Preserve the shape of a shallow travelling crest against the swell.
		// Compress the bow smoothly into the displacement channel's ±64 mm.
		displacement = 0.064 * tanh(1.52 * flow.x / 0.064);
		// The tracer is transported by the shallow-water flux. A smooth,
		// fast current alone does not produce a train of white crests.
		breaking = smoothstep(0.002, 0.042, flow.w);
		// Resolve the local convex front from the simulated surface itself.
		vec2 dx = vec2(1.0 / float(textureSize(flow_field, 0).x), 0.0);
		float adjacent = texture(flow_field, cell+dx).x + texture(flow_field, cell-dx).x
				+ texture(flow_field, cell+dx.yx).x + texture(flow_field, cell-dx.yx).x;
		float bend = flow.x - 0.25 * adjacent;
		height = 0.19 * displacement + clamp(bend * 1.65, -0.006, 0.006) + 0.003 * breaking;
		if (dynamic_waves_enabled && all(greaterThanEqual(cell, vec2(0.0))) && all(lessThan(cell, vec2(1.0)))) {
			height += texture(dynamic_waves, cell).r;
		}
	}
	for (int i = 0; i < bow_count; i++) {
		vec4 site = bow_sites[i];
		vec2 offset = (world_xz - site.xy) / max(0.01, site.z);
		float r = length(offset);
		float lead = dot(offset, bow_headings[i]) / max(0.01, r);
		if (flow_active) {
			if (r < 0.55 || r > 2.2 || lead < -0.69) {
				continue;
			}
			vec2 axis = bow_headings[i];
			float angle = atan(dot(offset, vec2(-axis.y, axis.x)), dot(offset, axis));
			float sample_at = clamp(12.0 + angle * (12.0 / 2.32), 0.0, 24.0);
			int left = min(23, int(sample_at));
			int k = i * 25 + left;
			vec2 foot = mix(bow_feet[k], bow_feet[k+1], sample_at - float(left));
			float support = site.w * smoothstep(0.03, 0.23, foot.y);
			float distance_m = length(world_xz - site.xy) - foot.x;
			float width = 0.061 + min(0.048, foot.y * 0.19);
			float x = distance_m / width;
			float roll = support * exp(-x*x);
			// The solver supplies the broad wave. Only use the remaining
			// height range for the narrow rise where the film meets it.
			displacement += 0.019 * roll * (1.0 - smoothstep(0.031, 0.063, displacement));
			height += 0.005 * roll;
			breaking = max(breaking, roll * 0.76);
			continue;
		}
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
		if (shape.w == 6.0) {
			height += source.w * flank_ripples(offset, source.z, shape);
		} else if (shape.w == 5.0) {
			vec3 push = source.w * push_wave(offset, source.z, shape, footprints[i].x);
			displacement += push.x;
			height += push.y;
			breaking += push.z;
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
