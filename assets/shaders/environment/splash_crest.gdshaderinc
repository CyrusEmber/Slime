// Signed distance from the moving entry crest, in metres.
float splash_crest_gap(vec2 offset, float age, float contact, float speed, float along) {
	float angle = atan(offset.y, offset.x + 0.00001);
	float travel = 1.52 * speed * (0.36 * age + 0.64 * 0.29 * (1.0 - exp(-age / 0.29)));
	float front = contact * 0.90 + travel * (1.0 + 0.47 * along);
	front += contact * (0.037 * sin(3.0 * angle + 0.8) + 0.026 * sin(7.0 * angle - 1.1));
	return length(offset) - front;
}

float splash_wash_strength(float age) {
	return smoothstep(0.196, 0.268, age) * (0.62 + 0.38 * smoothstep(0.268, 0.42, age))
		* (1.0 - smoothstep(0.52, 0.72, age));
}

float splash_wash_room(float main_gap) {
	return 1.0 - smoothstep(-0.145, -0.043, main_gap);
}

// Two short return waves travel in the water left behind the main crest.
// The bend and drift are evaluated identically for the normals and foam.
vec2 splash_wash_gaps(vec2 offset, float age, float contact, vec2 bias) {
	float elapsed = max(0.0, age - 0.180);
	vec2 local = offset - bias * min(0.38, elapsed) * 1.28;
	float distance = length(local);
	float angle = atan(local.y, local.x + 0.00001);
	float kink = sin(angle * 5.0 - elapsed * 3.9) * 0.066
		+ sin(angle * 11.0 + 0.7) * 0.040;
	float inner = contact * (0.87 + kink) + elapsed * 0.66;
	float outer = contact * (1.31 - kink * 0.84) + elapsed * 1.02;
	return vec2(distance - inner, distance - outer);
}
