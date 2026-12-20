shader_type particles;
render_mode disable_velocity;

uniform bool sweep = false;
uniform bool mist = false;

// Keep the release frame so detached ash can linger as the sword moves.
vec3 scatter(float id) {
	vec3 p = fract(vec3(id, id + 2.0, id + 5.0) * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.xxy + p.yzz) * p.zyx);
}

void start() {
	vec3 r = scatter(float(NUMBER) + 0.5);
	vec3 s = scatter(float(NUMBER) + 51.3);
	float height = 0.012 + r.x * 1.028;
	float width = mix(0.012, 0.042, smoothstep(0.0, 0.32, height));
	if (height > 0.85) { width = 0.024; }
	// A few particles break away along the two quillons.
	if (mist) {
		height *= 0.68;
		width *= 0.86;
	} else if (sweep) {
		height = 0.012 + r.x * r.x * 0.655;
	} else if (s.y < 0.09) {
		height = 0.808;
		width = mix(0.045, 0.128, r.x);
	}
	float angle = TAU * r.y;
	vec3 anchor = vec3(width * (sin(angle) < 0.0 ? -1.0 : 1.0), height, 0.012 * cos(angle));
	TRANSFORM = EMISSION_TRANSFORM;
	TRANSFORM[3] = EMISSION_TRANSFORM * vec4(anchor, 1.0);
	CUSTOM = vec4(angle, 0.0, r.z, 0.0);
	// Local drift along the blade, plus an outward eddy and slow buoyancy.
	VELOCITY = vec3(0.017 + 0.033 * s.z, 0.029 + 0.051 * r.z, 0.02 + 0.024 * s.y);
	if (mist) {
		CUSTOM.w = -1.0;
		VELOCITY *= 0.35;
		COLOR = vec4(0.34, 0.30, 0.28, 0.0);
	} else {
		// Both chip emitters have even counts. Alternate slots for equal numbers on every cycle.
		bool ember = (INDEX % 2u) == 1u;
		CUSTOM.w = ember ? 1.0 + s.z : 0.0;
		COLOR = vec4(vec3(mix(0.018, 0.072, s.z)), 0.0);
		if (sweep) { VELOCITY *= 2.4; }
	}
}

void process() {
	CUSTOM.y += DELTA / LIFETIME;
	float age = CUSTOM.y;
	if (CUSTOM.w > 0.0) {
		// Each ember has its own phase and rate in seconds, even during a short sweep.
		float phase = CUSTOM.x + age * LIFETIME * mix(7.0, 12.0, CUSTOM.z);
		float pulse = 0.5 + 0.38 * sin(phase) + 0.12 * sin(phase * 2.37);
		vec3 coal = vec3(0.21, 0.003, 0.001) * CUSTOM.w;
		COLOR.rgb = coal + vec3(1.15, 0.058, 0.009) * CUSTOM.w * pulse * pulse;
	}
	float spin = CUSTOM.x + age * (2.8 + 2.1 * CUSTOM.z);
	vec3 drift = VELOCITY * vec3(sin(spin), 1.0, cos(spin));
	if (sweep) { drift.x += 0.42 * (1.0 - age); }
	TRANSFORM[3].xyz += (mat3(TRANSFORM) * drift + vec3(0.0, 0.037 * age, 0.0)) * DELTA;
	COLOR.a = smoothstep(0.0, 0.15, age) * (1.0 - smoothstep(0.46, 1.0, age));
}
