shader_type canvas_item;
render_mode unshaded;

#include "res://assets/shaders/noise_2d.gdshaderinc"

uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_nearest;
uniform sampler2D blue_noise : repeat_enable, filter_nearest;
uniform vec4 shadow_tint : source_color = vec4(0.148, 0.192, 0.294, 1.0);
uniform vec4 highlight_tint : source_color = vec4(1.0, 0.843, 0.639, 1.0);

uniform float rain_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float rain_phase = 0.0;
uniform float clear_light : hint_range(0.0, 1.0) = 1.0;
uniform float low_sun : hint_range(0.0, 1.0) = 0.0;
uniform float indirect_night : hint_range(0.0, 1.0) = 0.0;
uniform float pulse = 0.0;

void fragment() {
	vec3 color = texture(scene, SCREEN_UV).rgb;
	const vec3 weights = vec3(0.2126, 0.7152, 0.0722);
	float luma = dot(color, weights);
	float shade = 1.0 - smoothstep(0.14, 0.38, luma);
	color += (1.0 - color) * shadow_tint.rgb * 0.13 * shade;
	// Keep the lifted luminance while cooling the darkest surfaces.
	vec3 sky = shadow_tint.rgb / max(dot(shadow_tint.rgb, weights), 0.001);
	color = mix(color, sky * dot(color, weights), 0.58 * shade);
	// Preserve silhouettes under SDFGI occlusion, leaving lamp cores unchanged.
	color += sky * 0.036 * indirect_night * (1.0 - smoothstep(0.04, 0.23, luma));
	// Lift backlit midtones without raising sand highlights or the kiln core.
	float lift = 0.22 + 0.058 * low_sun * (1.0 - smoothstep(0.36, 0.50, luma));
	color *= 1.0 + lift * clear_light * (1.0 - smoothstep(0.36, 0.64, luma));
	color += (1.0 - color) * highlight_tint.rgb * 0.045 * smoothstep(0.50, 0.87, luma);
	float edge = length((SCREEN_UV-0.5) * 1.4142);
	color *= 1.0 - 0.16 * smoothstep(0.65, 1.0, edge);
	color += max(vec3(0.0), 1.0 - color) * vec3(0.09, 0.13, 0.19) * pulse;
	float dither = texture(blue_noise, FRAGCOORD.xy / vec2(textureSize(blue_noise, 0))).r * 2.0 - 1.0;
	COLOR = vec4(color + dither/255.0, 1.0);
}
