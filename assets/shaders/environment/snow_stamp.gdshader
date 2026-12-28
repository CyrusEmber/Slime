shader_type canvas_item;
render_mode unshaded, blend_disabled;

// INSTANCE_CUSTOM contains style, compaction, relative elevation and lifetime fade.
varying flat vec4 stamp;
varying flat float sample_id;

void vertex() {
	stamp = INSTANCE_CUSTOM;
	// Reserve zero for untouched snow. Half floats exactly store all 1024 IDs.
	sample_id = float(INSTANCE_ID + 1) / 1024.0;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	int style = int(stamp.x + 0.5);
	float r = length(p);
	float tread = 1.0;
	if (style == 1) {
		// Paired lobes with a shallow cleft at the toe.
		r = length(vec2(p.x, (abs(p.y) - 0.25) * 1.52));
		tread -= 0.58 * smoothstep(-0.18, 0.55, p.x) * (1.0 - smoothstep(0.025, 0.13, abs(p.y)));
	} else if (style == 2) {
		vec2 q = vec2(max(abs(p.x) - 0.40, 0.0) * 2.0, p.y);
		r = length(q) * (1.0 + 0.24 * (1.0 - smoothstep(0.0, 0.35, abs(p.x + 0.19))));
		tread -= 0.48 * (1.0 - smoothstep(0.04, 0.13, abs(p.x + 0.23)));
	} else if (style == 3) {
		r = length(vec2(max(abs(p.x) - 0.38, 0.0) * 1.78, p.y * (1.0 - p.x * 0.19)));
		tread *= 0.86 + 0.14 * cos(p.y * 19.0 + p.x * 0.8);
	} else if (style == 4) {
		r *= 1.0 + 0.032 * sin(atan(p.y, p.x) * 9.0);
	} else if (style == 5) {
		float pad = length((p + vec2(0.22, 0.0)) * vec2(1.75, 1.45));
		float toes = min(length(p - vec2(0.49, 0.0)), length(vec2(p.x - 0.30, abs(p.y) - 0.48)));
		r = min(pad, toes * 3.1);
	} else {
		vec2 toe = vec2(clamp(p.x, -0.46, 0.61), 0.0);
		vec2 fork = vec2(p.x, abs(p.y));
		vec2 side = vec2(0.45, 0.59);
		r = 4.4 * min(length(p - toe), length(fork - side * clamp(dot(fork, side) / dot(side, side), 0.0, 1.0)));
	}
	if (r > 0.99) { discard; }
	float hollow = (1.0 - smoothstep(0.39, 0.78, r)) * tread;
	float rim = smoothstep(0.60, 0.81, r) * (1.0 - smoothstep(0.81, 0.99, r));
	COLOR = vec4(vec2(hollow, rim) * stamp.y * stamp.w, stamp.z, sample_id);
}
