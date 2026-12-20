shader_type spatial;
uniform sampler2D base : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D field : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D light_map : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec2 phase = vec2(0.0);
uniform bool facets = false;
varying float distance_to_guard;

void vertex() {
	distance_to_guard = -VERTEX.y / 0.808;
}

void fragment() {
	vec2 surface_uv = UV;
	if (facets) {
		vec2 size = vec2(textureSize(field, 0));
		vec2 cell = UV * size - 0.5;
		float close_up = 1.0 - smoothstep(0.35, 1.0, max(fwidth(cell).x, fwidth(cell).y));
		vec2 sharp = floor(cell) + smoothstep(vec2(0.06), vec2(0.94), fract(cell));
		surface_uv = mix(UV, (sharp + 0.5) / size, close_up);
	}
	vec4 pigment = textureGrad(base, surface_uv, dFdx(UV), dFdy(UV));
	vec4 form = textureGrad(field, surface_uv, dFdx(UV), dFdy(UV));
	vec4 fire = texture(light_map, UV);
	vec3 n = form.rgb * 2.0 - 1.0;
	NORMAL = normalize(mat3(VIEW_MATRIX) * MODEL_NORMAL_MATRIX * n);
	ALBEDO = pigment.rgb * pigment.rgb;
	METALLIC = pigment.a;
	ROUGHNESS = form.a;
	if (facets) {
		float polished = smoothstep(0.55, 0.8, pigment.a) * (1.0 - smoothstep(0.86, 0.99, abs(n.z)));
		ROUGHNESS *= 1.0 - 0.12 * polished;
	}
	// Keep the dark carbon islands visible when several hot slivers share a texel.
	float heat = fire.a * 9.0 * mix(0.30, 1.0, smoothstep(0.25, 0.82, fire.a));
	float retreat = distance_to_guard + 1.18 * phase.y;
	float gain = phase.x * (1.0 - smoothstep(1.0, 1.18, retreat));
	gain *= 0.92 + 0.08 * sin(distance_to_guard * 71.0);
	vec3 tint = mix(vec3(1.0, 0.002, 0.00035), vec3(1.0, 0.032, 0.0012), smoothstep(7.0, 9.0, heat));
	if (pigment.a > 0.85 && heat < 1.5) { tint = vec3(1.0, 0.1714, 0.01786); }
	EMISSION = fire.rgb * fire.rgb * 4.0 + tint * heat * gain;
}
