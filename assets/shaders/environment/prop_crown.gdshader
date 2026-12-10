shader_type spatial;
render_mode cull_disabled, diffuse_burley;

uniform vec4 backlight_color : source_color = vec4(0.30, 0.42, 0.12, 1.0);

void fragment() {
	ALBEDO = COLOR.rgb;
	BACKLIGHT = backlight_color.rgb;
	ROUGHNESS = 0.88;
}
