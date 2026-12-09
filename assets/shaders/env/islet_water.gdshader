shader_type spatial;
// Fog is handled here so the far water keeps its own depth colour instead of washing to the sky.
render_mode blend_mix, cull_back, depth_draw_opaque, fog_disabled;

uniform sampler2D bed_height : filter_linear, repeat_disable;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform float water_extent = 64.0;
uniform bool live_water = false;
uniform vec4 lagoon : source_color = vec4(0.25, 0.73, 0.68, 1.0);
uniform vec4 channel : source_color = vec4(0.075, 0.46, 0.58, 1.0);
uniform vec4 offshore : source_color = vec4(0.045, 0.22, 0.40, 1.0);
uniform vec4 horizon_haze : source_color = vec4(0.62, 0.70, 0.72, 1.0);
uniform vec4 foam_color : source_color = vec4(0.99, 0.95, 0.88, 1.0);
uniform vec3 absorption = vec3(2.6, 0.85, 0.62);
varying vec2 sea_xz;

float swell(vec2 p) {
	return 0.5 + 0.26*sin(p.x*1.9 + sin(p.y*1.5)) +
		0.15*sin(p.y*2.7 + p.x*1.2) + 0.09*sin(p.x*4.1 - p.y*3.3);
}

vec2 wave_slope(vec2 p, float t) {
	float dx = 0.30*cos(p.x*1.9 + sin(p.y*1.5))
		+ 0.215*cos(p.y*2.7 + p.x*1.2) + 0.37*cos(p.x*4.1 - p.y*3.3);
	float dz = 0.45*cos(p.x*1.9 + sin(p.y*1.5))*cos(p.y*1.5)
		+ 0.41*cos(p.y*2.7 + p.x*1.2) - 0.30*cos(p.x*4.1 - p.y*3.3);
	return vec2(dx, dz) * 0.5;
}

// Two crossing ripple sets; their product leaves fine bright webbing on the bed.
float caustic(vec2 p, float t) {
	vec2 a = p * 7.4 + vec2(0.09*t, 0.05*t);
	vec2 b = p * 9.6 - vec2(0.06*t, 0.11*t);
	float n1 = sin(a.x*2.3 + sin(a.y*1.7)) * sin(a.y*2.1 + sin(a.x*1.3));
	float n2 = sin(b.y*2.7 + sin(b.x*1.9)) * sin(b.x*1.8 - sin(b.y*1.5));
	return pow(max(0.0, 0.5 + 0.5*n1), 8.0) + pow(max(0.0, 0.5 + 0.5*n2), 8.0);
}

void vertex() {
	sea_xz = VERTEX.xz;
	float t = live_water ? TIME : 1.75;
	float depth = -textureLod(bed_height, sea_xz/water_extent + 0.5, 0.0).r;
	VERTEX.y += 0.010 * sin(dot(sea_xz, vec2(1.4, 2.1)) + t) * smoothstep(0.05, 0.40, depth);
}

void fragment() {
	float thickness = max(0.0, -texture(bed_height, sea_xz/water_extent + 0.5).r);
	float t = live_water ? TIME : 1.75;
	vec2 p = sea_xz * 2.1;
	float detail = smoothstep(0.30, 1.5, thickness);
	vec2 slope = wave_slope(p, t) * (0.055 * detail) + wave_slope(sea_xz * 5.4, t*1.7) * 0.020;
	vec3 normal = normalize(vec3(slope.x, 1.0, slope.y));

	vec2 offset = normal.xz * (0.010 / (1.0 + 5.0 * thickness));
	vec2 uv = clamp(SCREEN_UV + offset, vec2(0.002), vec2(0.998));
	vec3 bed = texture(screen_tex, uv).rgb;

	float webbing = caustic(sea_xz, t)
		* smoothstep(0.035, 0.20, thickness) * (1.0 - smoothstep(0.12, 0.60, thickness));
	bed *= 1.0 + 0.16 * webbing;

	vec3 body = mix(lagoon.rgb, channel.rgb, smoothstep(0.15, 0.90, thickness));
	body = mix(body, offshore.rgb, smoothstep(0.90, 1.85, thickness));
	vec3 transmittance = exp(-thickness * absorption);
	vec3 color = bed * transmittance + body * (1.0 - transmittance);

	// Continuous lip right at the waterline, eroded by noise so it is never a drawn line.
	float shore_noise = 0.5 + 0.5 * sin(sea_xz.x * 9.0 + sin(sea_xz.y * 6.5)) * sin(sea_xz.y * 7.5 + 1.7);
	float lip = 1.0 - smoothstep(0.0, 0.014 + 0.014 * shore_noise, thickness);
	float lip_gain = smoothstep(0.06, 0.48, shore_noise);
	// A second, broken arc a little further out reads as the last spent wave.
	float arc_pos = 0.085 + 0.035 * shore_noise;
	float arc = (1.0 - smoothstep(0.010, 0.024, abs(thickness - arc_pos)))
		* smoothstep(0.62, 0.88, shore_noise);
	float erosion = 0.62 + 0.38 * (0.5 + 0.5 * sin(sea_xz.x * 21.0 + sea_xz.y * 17.0)
		* sin(sea_xz.y * 13.0 - 2.1));
	float foam = clamp((lip * lip_gain + arc * 0.45) * erosion, 0.0, 1.0);

	// Distance haze replaces the scene fog this material opts out of.
	float vista = smoothstep(14.0, 62.0, length(VERTEX));
	color = mix(color, horizon_haze.rgb, vista * 0.42);
	ALBEDO = mix(color, foam_color.rgb, foam);
	ALPHA = 1.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(normal, 0.0)).xyz);
	ROUGHNESS = mix(0.14, 0.55, foam);
	SPECULAR = mix(0.14, 0.18, foam);
	METALLIC = 0.0;
}
