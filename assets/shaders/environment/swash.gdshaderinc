uniform sampler2DArray swash_history : filter_linear, repeat_disable;

float swash_trail(vec2 uv) {
	// Convolve a cubic B-spline with a one-cell tent. Pair adjacent weights
	// so nine linear reads reconstruct the 6x6 footprint without ringing.
	vec2 size = vec2(textureSize(swash_history, 0).xy);
	vec2 cell = uv * size - 0.5;
	vec2 f = fract(cell);
	vec2 r = 1.0 - f;
	vec2 w0 = r * r * r / 6.0;
	vec2 w3 = f * f * f / 6.0;
	vec2 w1 = (4.0 - f * f * (6.0 - 3.0 * f)) / 6.0;
	vec2 w2 = (4.0 - r * r * (6.0 - 3.0 * r)) / 6.0;
	vec2 left = 3.0 * w0 + w1;
	vec2 right = w2 + 3.0 * w3;
	vec2 mid = 4.0 - left - right;
	vec2 center = floor(cell) + 0.5;
	vec2 a = (center - 1.0 - w0 / left) / size;
	vec2 b = (center + (w1 + 2.0 * w2 + w3) / mid) / size;
	vec2 c = (center + 2.0 + w3 / right) / size;
	vec3 weights = vec3(left.x, mid.x, right.x) * 0.25;
	vec3 rows;
	for (int i = 0; i < 3; i++) {
		float y = i == 0 ? a.y : (i == 1 ? b.y : c.y);
		rows[i] = dot(weights, vec3(textureLod(swash_history, vec3(a.x, y, 1.0), 0.0).r,
			textureLod(swash_history, vec3(b.x, y, 1.0), 0.0).r,
			textureLod(swash_history, vec3(c.x, y, 1.0), 0.0).r));
	}
	return dot(rows, vec3(left.y, mid.y, right.y) * 0.25);
}
