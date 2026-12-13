shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec3 soil_color : source_color = vec3(0.31, 0.48, 0.14);
uniform vec3 sand_color : source_color = vec3(0.91, 0.85, 0.66);
uniform vec3 sand_wet_color : source_color = vec3(0.79, 0.72, 0.54);
uniform sampler2D noise_tex : repeat_enable;
uniform float blend_scale = 0.22;
uniform float wet_z = 9.0;

varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 wuv = world_xz * blend_scale;

	float n_low  = texture(noise_tex, wuv).r;
	float n_mid  = texture(noise_tex, wuv * 2.7).r;
	float n_fine = texture(noise_tex, wuv * 8.0).r;

	// boundary wobble: only bites where the vertex mask is already partial,
	// so the terrace interior stays solid and the beach stays bare
	float wobble = (n_mid - 0.5) * 0.62 + (n_fine - 0.5) * 0.26;
	float m = clamp(COLOR.r + wobble * COLOR.r * (1.0 - COLOR.r) * 2.4, 0.0, 1.0);
	m = smoothstep(0.30, 0.70, m);

	float wet  = smoothstep(wet_z, wet_z + 3.0, world_xz.y);
	vec3  sand = mix(sand_color, sand_wet_color, wet);
	sand *= 0.93 + 0.14 * n_fine;
	sand += vec3(0.035, 0.030, 0.018) * smoothstep(0.62, 1.0, n_low);

	vec3 soil = soil_color * (0.86 + 0.26 * n_mid);

	vec3 col = mix(sand, soil, m);

	// contact darkening in the seam, plus grain speckle on bare sand
	float seam = m * (1.0 - m) * 4.0;
	col *= 1.0 - 0.42 * seam * (0.55 + 0.45 * n_fine);
	col += vec3(0.02) * smoothstep(0.78, 1.0, n_fine) * (1.0 - m);

	// two-octave normal detail, no normal map asset
	float nx0 = texture(noise_tex, wuv * 0.5 + vec2(0.17, 0.0)).r - 0.5;
	float nz0 = texture(noise_tex, wuv * 0.5 + vec2(0.0, 0.17)).r - 0.5;
	float nx1 = texture(noise_tex, wuv * 3.0 + vec2(0.43, 0.0)).r - 0.5;
	float nz1 = texture(noise_tex, wuv * 3.0 + vec2(0.0, 0.43)).r - 0.5;
	vec3 perturb = vec3((nx0 + nx1) * 0.10, 0.0, (nz0 + nz1) * 0.10);

	ALBEDO    = col;
	NORMAL    = normalize(NORMAL + mat3(VIEW_MATRIX) * perturb * mix(1.0, 0.55, m));
	ROUGHNESS = mix(0.92, 0.70, wet) - 0.10 * m;
	SPECULAR  = 0.08;
}
