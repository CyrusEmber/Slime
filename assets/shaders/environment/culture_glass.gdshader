shader_type spatial;
render_mode cull_back, depth_draw_never;

varying float height;

void vertex() {
	height = VERTEX.y;
}

void fragment() {
	// Keep the subject visible through the near wall. The rolled edge
	// and grazing angles carry most of the reflections on this thick glass.
	float grazing = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.5);
	float lip = smoothstep(1.28, 1.39, height);
	float edge = max(grazing, lip * 0.47);
	ALBEDO = vec3(0.49, 0.72, 0.73);
	ROUGHNESS = 0.105;
	SPECULAR = 0.82;
	EMISSION = vec3(0.16, 0.24, 0.26) * edge;
	ALPHA = 0.062 + 0.62 * edge;
}
