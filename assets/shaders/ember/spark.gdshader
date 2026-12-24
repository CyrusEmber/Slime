shader_type spatial;
render_mode unshaded;

varying float along;

void vertex() {
	along = VERTEX.y + 0.5;
	// Preserve a round, hot leading edge as the cooling end narrows.
	VERTEX.xz *= mix(0.16, 1.0, smoothstep(0.0, 0.62, along));
}

void fragment() {
	float core = smoothstep(0.32, 0.78, along) * smoothstep(0.0, 0.65, dot(NORMAL, VIEW));
	ALBEDO = mix(vec3(1.65, 0.115, 0.008), vec3(5.5, 2.35, 0.66), core);
}
