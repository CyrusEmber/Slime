shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;

uniform sampler3D field : repeat_enable, filter_linear;

void fragment() {
	float age = COLOR.r;
	float along = UV.x;
	float blade = UV.y;
	float arc = smoothstep(0.0, 0.16, along) * (1.0 - smoothstep(0.77, 1.0, along));
	vec3 p = vec3(along * 3.3, blade * 1.62, age * 0.32);
	float warp = texture(field, p).r;
	float curl = texture(field, p * vec3(1.9, 3.3, 1.0) + warp * 0.77).r;
	// Trace only the sword point. ShedAsh supplies the loose particles.
	float d = abs(blade - 0.042 - (warp - 0.5) * 0.052 * age);
	float glint = exp(-d * 145.0) + 0.23 * exp(-d * 17.0);
	float hot = (1.0 - smoothstep(0.13, 0.78, age)) * (0.5 + curl);
	ALBEDO = vec3(0.58, 0.048, 0.009) * hot + vec3(4.1, 0.98, 0.04) * glint * hot;
	ALPHA = arc * (1.0 - smoothstep(0.19, 1.0, age)) * clamp(glint * hot, 0.0, 1.0);
}
