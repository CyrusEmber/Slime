shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha, diffuse_burley;

uniform vec3  petal_color : source_color = vec3(0.70, 0.62, 1.0);
uniform vec3  stem_color  : source_color = vec3(0.32, 0.45, 0.16);
uniform float rim_amount  = 0.16;

void fragment() {
	// five petals sitting on top of a thin stem
	vec2  cuv    = (UV - vec2(0.5, 0.80)) * vec2(2.4, 2.0);
	float ang    = all(equal(cuv, vec2(0.0))) ? 0.0 : atan(cuv.y, cuv.x);
	float rad    = length(cuv);
	float petals = 0.40 + 0.17 * cos(ang * 5.0);
	float head   = 1.0 - smoothstep(petals - 0.03, petals + 0.03, rad);

	float halfw  = 0.035 * (1.0 - 0.55 * UV.y);
	float stem   = step(abs(UV.x - 0.5), halfw) * step(UV.y, 0.74);
	float mask   = max(head, stem);
	if (mask < 0.5) { discard; }

	vec3 col = mix(stem_color, petal_color, step(0.001, head));
	col *= COLOR.rgb;

	// petals read as a soft cup, not a flat sticker
	float inner = (1.0 - smoothstep(0.0, 0.32, rad)) * head;
	col += vec3(0.16, 0.13, 0.10) * inner;

	// petal edges darken slightly before the silhouette ends
	col *= 1.0 - 0.16 * smoothstep(petals - 0.10, petals, rad) * head;

	// thin rim light on the outer petals, no specular
	col += petal_color * pow(1.0 - clamp(dot(NORMAL, normalize(VIEW)), 0.0, 1.0), 3.0) * rim_amount;

	ALBEDO    = col;
	ROUGHNESS = 0.95;
	SPECULAR  = 0.0;
	ALPHA     = mask;
}
