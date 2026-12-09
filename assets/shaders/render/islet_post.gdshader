shader_type canvas_item;
render_mode unshaded;
uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_nearest;
uniform sampler2D blue_noise : repeat_enable, filter_nearest;
uniform vec4 shadow_tint : source_color = vec4(0.148, 0.192, 0.294, 1.0);
uniform vec4 highlight_tint : source_color = vec4(1.0, 0.843, 0.639, 1.0);

void fragment() {
	vec3 color = texture(scene, SCREEN_UV).rgb;
	float luma = dot(color, vec3(0.2126, 0.7152, 0.0722));
	color += (1.0 - color) * shadow_tint.rgb * 0.13 * (1.0 - smoothstep(0.12, 0.45, luma));
	color += (1.0 - color) * highlight_tint.rgb * 0.09 * smoothstep(0.50, 0.87, luma);
	float edge = length((SCREEN_UV-0.5) * 1.4142);
	color *= 1.0 - 0.35 * smoothstep(0.65, 1.0, edge);
	float dither = texture(blue_noise, FRAGCOORD.xy / vec2(textureSize(blue_noise, 0))).r * 2.0 - 1.0;
	COLOR = vec4(color + dither/255.0, 1.0);
}
