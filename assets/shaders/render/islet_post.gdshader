shader_type canvas_item;
render_mode unshaded;

#include "res://assets/shaders/noise_2d.gdshaderinc"

uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D blue_noise : repeat_enable, filter_nearest;
uniform vec4 shadow_tint : source_color = vec4(0.148, 0.192, 0.294, 1.0);
uniform vec4 highlight_tint : source_color = vec4(1.0, 0.843, 0.639, 1.0);

uniform float rain_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float rain_phase = 0.0;
uniform float clear_light : hint_range(0.0, 1.0) = 1.0;
uniform float low_sun : hint_range(0.0, 1.0) = 0.0;
uniform float indirect_night : hint_range(0.0, 1.0) = 0.0;
uniform float pulse = 0.0;
uniform vec3 solar_source = vec3(0.0);

void fragment() {
	vec3 color = textureLod(scene, SCREEN_UV, 0.0).rgb;
	const vec3 weights = vec3(0.2126, 0.7152, 0.0722);
	float luma = dot(color, weights);
	float dither = texture(blue_noise, FRAGCOORD.xy / vec2(textureSize(blue_noise, 0))).r * 2.0 - 1.0;
	// Integrate visible sky brightness back toward the light. End the ray
	// short of the disc so the bright rim cannot wash over every silhouette.
	vec2 toward = solar_source.xy - SCREEN_UV;
	float radius = length(toward * vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.0));
	float scatter = solar_source.z * clear_light * (1.0 - pulse) * (1.0 - smoothstep(0.42, 0.93, radius));
	scatter *= smoothstep(0.085, 0.20, radius) * (1.0 - smoothstep(0.60, 0.91, luma));
	float rays = 0.0;
	if (scatter > 0.001) {
		for (int i = 0; i < 10; i++) {
			float f = (float(i) + 0.5 + dither * 0.41) * 0.068;
			vec2 uv = SCREEN_UV + toward * f;
			vec2 inside = min(uv, 1.0 - uv);
			float edge_fade = smoothstep(0.0, 0.035, min(inside.x, inside.y));
			float source = dot(textureLod(scene, uv, 2.0 + f * 2.0).rgb, weights);
			rays += smoothstep(0.50, 0.88, source) * edge_fade;
		}
	}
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
	color += (1.0 - color) * highlight_tint.rgb * rays * scatter * (0.011 + 0.012 * low_sun);
	float edge = length((SCREEN_UV-0.5) * 1.4142);
	color *= 1.0 - 0.16 * smoothstep(0.65, 1.0, edge);
	color += max(vec3(0.0), 1.0 - color) * vec3(0.09, 0.13, 0.19) * pulse;
	COLOR = vec4(color + dither/255.0, 1.0);
}
