shader_type spatial;
render_mode cull_disabled, diffuse_burley;

uniform vec4 rim_lift : source_color = vec4(0.62, 0.76, 0.34, 1.0);

varying float height_t;

void vertex() {
	height_t = clamp(VERTEX.y * 3.2, 0.0, 1.0);
}

void fragment() {
	vec3 albedo = COLOR.rgb;
	ALBEDO = albedo;
	// Sun behind a blade lights it through; this is the strongest stylised cue on the meadow.
	BACKLIGHT = albedo * 0.30 + rim_lift.rgb * 0.14 * height_t;
	ROUGHNESS = 0.86;
	SPECULAR = 0.10;
}
