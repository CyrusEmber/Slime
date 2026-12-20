shader_type spatial;
render_mode unshaded, depth_draw_never, blend_mix;

uniform sampler3D fire_noise : repeat_enable, filter_linear;
uniform vec4 flame_color : source_color;
uniform float energy;
uniform float phase;
uniform float flicker;
uniform vec2 lean;
uniform float skill_heat;
varying vec3 local_mm;

void vertex() {
	// Each elliptical ring moves together. The tips lag behind the base.
	local_mm = VERTEX * 1000.0;
	float h = UV.y;
	float side = UV2.x;
	float t = phase * (1.0 + 0.13 * side) + 3.7 * side;
	float wave = 0.65 * sin(8.3 * h - 6.4 * t) + 0.35 * sin(14.0 * h - 10.1 * t);
	float lift = 0.6 * sin(6.2 * t) + 0.4 * sin(11.9 * t + side);
	float motion = min(flicker * 7.0, 1.5) * h * h;
	vec3 offset = vec3(2.4 * wave, 1.65 * lift, 0.55 * sin(4.9 * t - 5.0 * h));
	offset.xz += lean * vec2(3.5, 1.8);
	offset *= motion * (1.0 + 0.3 * skill_heat);
	offset.y += h * h * (2.0 + side) * skill_heat;
	VERTEX += offset * 0.001;
}

void fragment() {
	// Advect a broad fold and finer streaks up the undeformed surface.
	float h = UV.y;
	vec3 p = local_mm * vec3(0.070, 0.026, 0.044);
	p.y -= phase * 0.42;
	float fold = texture(fire_noise, p).r - 0.5;
	p.x += 0.115 * fold;
	float fine = texture(fire_noise, p * 2.13 + vec3(0.31, phase * 0.19, 0.0)).r - 0.5;
	float flow = (1.8 * fold + 0.7 * fine) * min(flicker * 7.0, 1.4);
	// Thin the rim by view angle so the fire also reads in profile.
	vec3 radial = vec3(UV.x, 0.0, UV2.y / 0.65);
	float facing = abs(dot(normalize(mat3(VIEW_MATRIX * MODEL_MATRIX) * radial), VIEW));
	float density = facing - 0.25 - 0.66 * h * h + (0.45 + h) * flow;
	float heat = smoothstep(0.0, 0.75, density);
	vec3 colour = mix(vec3(0.71, 0.088, 0.01), vec3(1.45, 0.82, 0.18), smoothstep(0.0, 0.46, heat));
	colour = mix(colour, vec3(2.0, 3.7, 6.5), smoothstep(0.34, 1.0, heat));
	ALBEDO = flame_color.rgb * colour * energy;
	ALPHA = smoothstep(-0.12, 0.16, density) * smoothstep(0.0, 0.18, h) * (1.0 - smoothstep(0.91, 1.0, h));
}
