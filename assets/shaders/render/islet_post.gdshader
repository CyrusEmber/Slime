shader_type canvas_item;
render_mode unshaded;

#include "res://assets/shaders/noise_2d.gdshaderinc"

uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_nearest;
uniform sampler2D blue_noise : repeat_enable, filter_nearest;
uniform vec4 shadow_tint : source_color = vec4(0.148, 0.192, 0.294, 1.0);
uniform vec4 highlight_tint : source_color = vec4(1.0, 0.843, 0.639, 1.0);

uniform float rain_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float rain_phase = 0.0;
uniform bool rain_streaks_visible = true;

float rain_streak(vec2 pixel, vec2 cell_size, float speed, float cycle, float width) {
	vec2 coordinate = pixel / cell_size - vec2(0.0, rain_phase * speed);
	vec2 id = floor(coordinate);
	id.y = mod(id.y, cycle);
	vec2 local = fract(coordinate) * cell_size;
	float seed = hash_2d(id, DETAIL_HASH_SCALE);
	float x = mix(4.0, cell_size.x - 4.0, hash_2d(id + 12.0, DETAIL_HASH_SCALE));
	float y = mix(cell_size.y * 0.30, cell_size.y * 0.68, hash_2d(id + 31.0, DETAIL_HASH_SCALE));
	float length_px = mix(cell_size.y * 0.11, cell_size.y * 0.28, seed);
	float shaft = 1.0 - smoothstep(width * 0.20, width, abs(local.x - x));
	float fade = 1.0 - smoothstep(0.08, 1.0, abs(local.y - y) / length_px);
	return shaft * fade * smoothstep(0.26, 0.83, seed);
}

void fragment() {
	vec3 color = texture(scene, SCREEN_UV).rgb;
	float luma = dot(color, vec3(0.2126, 0.7152, 0.0722));
	color += (1.0 - color) * shadow_tint.rgb * 0.13 * (1.0 - smoothstep(0.12, 0.45, luma));
	color += (1.0 - color) * highlight_tint.rgb * 0.09 * smoothstep(0.50, 0.87, luma);
	float edge = length((SCREEN_UV-0.5) * 1.4142);
	color *= 1.0 - 0.35 * smoothstep(0.65, 1.0, edge);
	if (rain_intensity > 0.0) {
		float wet_luma = dot(color, vec3(0.2126, 0.7152, 0.0722));
		color = mix(color, vec3(wet_luma), rain_intensity * 0.12);
		color = mix(color, vec3(0.68), rain_intensity * 0.06);
		if (rain_streaks_visible) {
			float near_rain = rain_streak(FRAGCOORD.xy, vec2(33.0, 124.0), 4.0, 120.0, 1.3);
			float far_rain = rain_streak(FRAGCOORD.xy + vec2(19.0, 41.0),
				vec2(24.0, 80.0), 316.0 / 30.0, 316.0, 0.9);
			float alpha = max(near_rain, far_rain * 0.53) * rain_intensity * 0.25;
			color = mix(color, max(color, vec3(0.88)), alpha);
		}
	}
	float dither = texture(blue_noise, FRAGCOORD.xy / vec2(textureSize(blue_noise, 0))).r * 2.0 - 1.0;
	COLOR = vec4(color + dither/255.0, 1.0);
}
