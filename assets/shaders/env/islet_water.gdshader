shader_type spatial;
render_mode blend_mix, cull_back;

uniform sampler2D bed_height : filter_linear, repeat_disable;
uniform float water_extent = 64.0;
uniform bool live_water = false;
uniform vec4 lagoon : source_color = vec4(0.35, 0.74, 0.70, 1.0);
uniform vec4 channel : source_color = vec4(0.16, 0.46, 0.55, 1.0);
uniform vec4 offshore : source_color = vec4(0.065, 0.23, 0.36, 1.0);
uniform vec4 foam_color : source_color = vec4(0.98, 0.91, 0.79, 1.0);
varying vec2 sea_xz;

float swell(vec2 p) {
	return 0.5 + 0.26*sin(p.x*1.9 + sin(p.y*1.5)) +
		0.15*sin(p.y*2.7 + p.x*1.2) + 0.09*sin(p.x*4.1 - p.y*3.3);
}

void vertex() {
	sea_xz = VERTEX.xz;
	float t = live_water ? TIME : 1.75;
	float depth = -textureLod(bed_height, sea_xz/water_extent + 0.5, 0.0).r;
	VERTEX.y += 0.014 * sin(dot(sea_xz, vec2(1.4, 2.1)) + t) * smoothstep(0.06, 0.45, depth);
}

void fragment() {
	float depth = max(0.0, -texture(bed_height, sea_xz/water_extent + 0.5).r);
	float t = live_water ? TIME : 1.75;
	float drift = swell(sea_xz * 2.1 + vec2(0.10*t, 0.0));
	float ripple = swell(sea_xz * vec2(3.0, 7.5) + vec2(0, 0.28*t));
	vec3 tint = mix(lagoon.rgb, channel.rgb, smoothstep(0.26, 0.72, depth));
	tint = mix(tint, offshore.rgb, smoothstep(0.92, 1.55, depth));
	float lip = 0.034 + 0.026 * drift + 0.010 * sin(t + sea_xz.y*3.5);
	float foam = (1.0 - smoothstep(0.005, 0.022, abs(depth-lip))) * smoothstep(0.15, 0.74, drift);
	float wave = sin(sea_xz.y*17.0 + sea_xz.x*1.2 + 4.3*drift + 1.2*ripple + t*0.9);
	float surface_detail = mix(1.0, 0.22, smoothstep(0.45, 1.65, depth));
	float fleck = smoothstep(0.91, 0.99, wave) * smoothstep(0.65, 0.89, ripple) * surface_detail;
	ALBEDO = mix(tint * (0.95 + 0.10*drift), foam_color.rgb, foam*0.93 + fleck*0.18);
	ALPHA = mix(0.22 + 0.66*smoothstep(0.02, 1.25, depth), 0.87, foam);
	vec3 wave_normal = normalize(vec3(0.032*(drift-0.5)*surface_detail, 1.0, 0.042*wave*surface_detail));
	NORMAL = normalize((VIEW_MATRIX * vec4(wave_normal, 0.0)).xyz);
	ROUGHNESS = mix(0.31, 0.63, foam);
	SPECULAR = mix(0.13, 0.35, smoothstep(0.1, 1.2, depth));
}
