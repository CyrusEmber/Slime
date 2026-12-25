shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

global uniform vec4 weather_precipitation;
uniform float fall_phase;

void fragment() {
	float rain = weather_precipitation.x;
	float x = UV.x * 19.0;
	float channel = floor(x);
	vec3 seed = fract(sin(channel * vec3(7.13, 13.51, 29.73)) * 1571.17);
	float flow = smoothstep(seed.y * 0.78, seed.y * 0.78 + 0.22, rain);
	// Time of flight from the lip, with a small initial downward velocity.
	float flight = (sqrt(0.64 + 19.62 * max(UV.y, 0.0)) - 0.8) / 9.81;
	float phase = fract((flight - fall_phase) * (3.0 + seed.x * 3.0) + seed.z);
	float pulse = smoothstep(0.0, 0.12, phase) *
			(1.0 - smoothstep(0.16, 0.32 + 0.52 * rain * seed.x, phase));
	float axis = abs(fract(x) - (0.22 + 0.56 * seed.z));
	float width = 0.035 + 0.065 * rain * seed.x;
	float aa = max(fwidth(x), 0.01);
	float line = 1.0 - smoothstep(width - aa * 0.5, width + aa * 0.5, axis);
	float fade = 1.0 - smoothstep(6.0, 18.0, length(VERTEX));
	ALBEDO = vec3(0.66, 0.80, 0.93);
	ALPHA = flow * pulse * line * min(1.0, 2.0 * width / aa) * fade * 0.62;
}
