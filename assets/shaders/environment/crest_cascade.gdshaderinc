float sat(float v) { return clamp(v, 0.0, 1.0); }

// Cascade.hlsl. Supplied by the selected WaterRenderer.
uniform float crest_base_scale = 4.0;
uniform float crest_mesh_alpha = 0.0;
uniform float crest_last_pair = 7.0;
uniform vec2 crest_center = vec2(0.0);
vec3 cascade(vec2 p) {
	p -= crest_center;
	float lod = clamp(log2(max(1.0, max(abs(p.x), abs(p.y)) / crest_base_scale)), 0.0, crest_last_pair);
	float alpha = sat((fract(lod) - 0.15) / 0.7);
	return vec3(floor(lod), sat(alpha + (lod < 1.0 ? crest_mesh_alpha : 0.0)), crest_base_scale * exp2(floor(lod)));
}

vec4 sample_lod(sampler2DArray fields, vec2 p, vec3 c) {
	float spacing = 4.0 * c.z / float(textureSize(fields, 0).x);
	vec2 origin = floor(crest_center / spacing) * spacing;
	if (c.x > crest_last_pair) {
		return textureLod(fields, vec3((p-origin)/(4.0*c.z) + 0.5, c.x), 0.0);
	}
	vec2 next_origin = floor(crest_center / (2.0 * spacing)) * (2.0 * spacing);
	return mix(textureLod(fields, vec3((p-origin)/(4.0*c.z) + 0.5, c.x), 0.0),
			textureLod(fields, vec3((p-next_origin)/(8.0*c.z) + 0.5, c.x + 1.0), 0.0), c.y);
}
