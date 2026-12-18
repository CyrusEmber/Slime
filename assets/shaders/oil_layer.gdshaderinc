uniform vec4 oil_state = vec4(0.0); // Meal time, drops, exposed film, scorch.

// Body coordinates stick to the original gel vertices through rolls and squash.
vec4 oil_layer(vec3 skin, vec3 gel, vec3 sight, float facing) {
	float t = oil_state.x;
	vec4 layer = vec4(0.0);
	if (oil_state.y > 0.0) {
		for (int i = 0; i < 7; i++) {
			float phase = float(i) * 2.4;
			float angle = phase + 0.28 * sin(t * 1.7 + phase);
			vec3 bead = vec3(0.68 * cos(angle), 0.38 * cos(phase * 2.1) + 0.15 * sin(phase + t * 2.4), 0.61 * sin(angle));
			vec3 delta = gel - bead;
			vec3 radial = (delta - sight * dot(delta, sight)) / (0.085 + 0.027 * cos(phase));
			float r = length(radial);
			float alpha = (1.0 - smoothstep(0.84, 1.04, r)) * oil_state.y;
			if (alpha > layer.a) {
				vec3 gold = mix(vec3(1.25, 0.57, 0.024), vec3(0.55, 0.14, 0.006), r * r);
				gold += vec3(1.2, 1.0, 0.6) * smoothstep(0.22, 0.43, radial.y - 0.35 * radial.x) * (1.0 - smoothstep(0.55, 0.75, r));
				layer = vec4(gold, alpha);
			}
		}
	}
	if (oil_state.z > 0.0) {
		float ripple = sin(10.0 * skin.x + 2.0 * t) * 0.045 + sin(7.0 * skin.z - t) * 0.055;
		float film = 1.0 - smoothstep(0.23, 0.66, facing + ripple);
		float glint = 1.0 - smoothstep(0.01, 0.06, abs(facing + ripple - 0.47));
		float coat = oil_state.z * (0.17 + 0.65 * film + 0.16 * glint);
		vec3 honey = vec3(1.12, 0.49, 0.035) + glint * vec3(0.9, 0.76, 0.42);
		layer = vec4(mix(honey, layer.rgb, layer.a), max(layer.a, coat));
	}
	if (oil_state.w > 0.0) {
		float edge = sin(19.0 * skin.x + 7.0 * skin.y) * sin(16.0 * skin.z - 8.0 * skin.y);
		float patch = sin(5.8 * skin.x + 2.0 * skin.z) * sin(6.2 * skin.y - 2.4 * skin.z) + 0.21 * edge;
		float charred = smoothstep(0.31, 0.51, patch) * oil_state.w;
		vec3 ash = mix(vec3(0.24, 0.076, 0.022), vec3(0.027, 0.013, 0.012), smoothstep(0.41, 0.68, patch));
		layer = vec4(mix(layer.rgb, ash, charred), max(layer.a, charred));
	}
	return layer;
}
