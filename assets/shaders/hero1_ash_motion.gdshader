shader_type particles;
render_mode disable_velocity;

uniform bool sweep = false;
uniform bool mist = false;
uniform bool gather = false;
uniform bool ash_only = false;
uniform float mist_end = 0.0;
uniform float reconstruction = 1.0;
uniform float blade_heat = 0.0;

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
	if (mist && mist_end > 0.0) {
		height = mix(0.012, mist_end - 0.035, r.x);
		width = mix(0.008, 0.037, smoothstep(0.0, 0.32, height));
	} else if (ash_only) {
		height = 0.012 + (sweep ? r.x * r.x : r.x) * 0.565;
		width = mix(0.008, 0.037, smoothstep(0.0, 0.32, height));
	} else if (mist) {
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
	if ((ash_only || mist_end > 0.0) && !gather && !sweep) {
		float height = 0.012 + scatter(float(NUMBER) + 0.5).x * 0.565;
		if (mist) {
			height = TRANSFORM[3].y;
			// Carry the drifting center to the billboard for a per-pixel fade.
			CUSTOM.w = -1.0 - height;
		}
		float behind = height - 0.620 * (1.0 - reconstruction);
		COLOR.a *= smoothstep(-0.035, 0.086, behind);
		if (mist) {
			COLOR.rgb = mix(vec3(0.34, 0.30, 0.28), vec3(0.57, 0.21, 0.13), blade_heat);
			COLOR.a *= mix(1.0, 0.65, blade_heat) * smoothstep(0.0, 0.14, reconstruction);
		} else if (CUSTOM.w > 0.0) {
			COLOR.rgb = mix(vec3(0.028, 0.013, 0.01), COLOR.rgb * 2.5, blade_heat);
		}
	}
	if (gather) {
		// Converge from ahead of the unfinished tip. Work in sword space during the swing.
		float radius = (0.035 + 0.095 * CUSTOM.z) * (1.0 - age) * (1.0 - age);
		float x = sin(CUSTOM.x) * min(0.026, (1.0 - reconstruction) * 0.13);
		float y = (0.620 - 0.42 * x) * (1.0 - reconstruction);
		TRANSFORM[3].xyz = vec3(x, y, 0.007 * cos(CUSTOM.x)) +
				radius * vec3(sin(spin), -1.5, cos(spin));
		COLOR.a = smoothstep(0.0, 0.18, age) * (1.0 - smoothstep(0.82, 1.0, age))
				* smoothstep(0.0, 0.04, reconstruction) * (1.0 - smoothstep(0.95, 1.0, reconstruction));
		if (CUSTOM.w > 0.0) { COLOR.rgb += vec3(2.8, 0.06, 0.002) * age; }
	}
}
