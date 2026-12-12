shader_type spatial;
render_mode blend_mix, depth_draw_never, fog_disabled;

// Most of the lake is in the transparent pass. Let it show through the
// centre of each drop and bend opaque scenery only within the bead.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
varying vec2 centre_uv;

void vertex() {
	vec4 centre = PROJECTION_MATRIX * MODELVIEW_MATRIX[3];
	centre_uv = centre.xy / max(centre.w, 0.001) * 0.5 + 0.5;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	float cosine = clamp(dot(n, VIEW), 0.0, 1.0);
	float edge = pow(1.0 - cosine, 2.1);
	vec2 ray = mix(centre_uv, SCREEN_UV, -0.65 * cosine);
	vec2 uv = texture(depth_tex, ray).r > FRAGCOORD.z ? SCREEN_UV : ray;
	vec3 light = textureLod(screen_tex, uv, 0.55).rgb;
	// A small sky catchlight and a broader, refracted crescent opposite it.
	vec2 local = n.xy - VIEW.xy * cosine;
	float spot = 1.0 - smoothstep(0.04, 0.33, length(local - vec2(0.36, 0.49)));
	float arc = exp(-36.0 * (cosine - 0.56) * (cosine - 0.56)) * smoothstep(0.15, 0.83, -local.y);
	float sky_weight = smoothstep(-0.86, 0.65, local.y - 0.46 * local.x);
	edge *= 0.26 + 0.70 * sky_weight;
	vec3 sky = vec3(0.77, 0.93, 0.99);
	ALBEDO = mix(vec3(0.034, 0.13, 0.16), sky, edge);
	EMISSION = light * vec3(0.51, 0.69, 0.76) + sky * (spot * 2.2 + arc * 0.91 + edge * 0.82);
	ALPHA = min(0.96, 0.38 + edge * 0.65 + spot * 0.79 + arc * 0.52);
	ROUGHNESS = 0.11;
	SPECULAR = 0.67;
}
