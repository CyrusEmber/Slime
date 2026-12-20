shader_type particles;
render_mode disable_velocity;

uniform float heat;
uniform bool guard = false;

void start() {
	float id = float(NUMBER) + 0.5;
	vec3 r = fract(vec3(id, id + 2.0, id + 5.0) * vec3(0.1031, 0.1030, 0.0973));
	r += dot(r, r.yzx + 33.33);
	r = fract((r.xxy + r.yzz) * r.zyx);
	// Keep the hot/grey split while scaling the expected emission rate by 1.2.
	r.z /= 0.90;
	ACTIVE = r.z <= 0.38 + 0.62 * heat;
	// Keep the release pose in world space as the wearer moves on.
	vec3 root = r.x < 0.5 ? vec3(-0.001, 0.006, 0.006) : vec3(0.004, 0.003, 0.006);
	if (guard) {
		root = r.x < 0.5 ? vec3(0.001, 0.007, 0.0035) : vec3(0.005, 0.001, 0.0035);
		if (r.y < 0.5) { root.z *= -1.0; }
	}
	TRANSFORM = EMISSION_TRANSFORM;
	TRANSFORM[3] = EMISSION_TRANSFORM * vec4(root, 1.0);
	VELOCITY = vec3((r.y - 0.5) * 0.034, 0.022 + 0.022 * r.x, 0.009);
	VELOCITY *= 1.0 + 0.65 * heat;
	if (guard && root.z < 0.0) { VELOCITY.z *= -1.0; }
	// Positive W selects the sword shader's tumbling chips, never smoke.
	CUSTOM = vec4(TAU * r.x, 0.0, r.y, r.z < 0.12 ? 0.05 : 1.0);
}

void process() {
	CUSTOM.y += DELTA / LIFETIME;
	float age = CUSTOM.y;
	float flutter = sin(CUSTOM.x + age * 7.0);
	vec3 drift = mat3(TRANSFORM) * vec3(VELOCITY.x + 0.014 * flutter, 0.0, VELOCITY.z);
	drift.y += VELOCITY.y * (1.0 - 0.72 * age);
	TRANSFORM[3].xyz += drift * DELTA;
	float glow = CUSTOM.w * (1.0 - smoothstep(0.12, 0.65, age));
	vec3 ember = mix(vec3(0.038, 0.029, 0.025), vec3(3.8, 0.12, 0.004), glow);
	ember.g += 0.61 * glow * glow * glow;
	COLOR = vec4(ember, smoothstep(0.0, 0.10, age) * (1.0 - smoothstep(0.59, 1.0, age)));
}
