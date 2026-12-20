shader_type spatial;
uniform sampler2D base : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D field : filter_linear_mipmap_anisotropic, repeat_disable;
varying vec3 local_position;

void vertex() {
	local_position = VERTEX;
}

void fragment() {
	vec3 p = local_position;
	float height = p.y + max(p.y - .865, 0.0) * (.11 - length(p.xz)) * 7.0;
	vec2 uv = vec2(0.5 + atan(p.x, p.z) / 3.5, (1.015 - height) / .30);
	vec4 pigment = texture(base, uv);
	vec4 form = texture(field, uv);
	vec3 n = form.rgb * 2.0 - 1.0;
	vec3 facing = mat3(VIEW_MATRIX) * MODEL_NORMAL_MATRIX * normalize(vec3(p.x, max(p.y - .865, 0.0), p.z));
	float outside = smoothstep(-0.25, 0.10, dot(NORMAL, facing));
	NORMAL = normalize(mix(NORMAL, mat3(VIEW_MATRIX) * MODEL_NORMAL_MATRIX * n, outside));
	ALBEDO = mix(vec3(.03936, .02688, .02112), pigment.rgb * pigment.rgb, outside);
	METALLIC = mix(.52, pigment.a, outside);
	ROUGHNESS = mix(.54, form.a, outside);
}
