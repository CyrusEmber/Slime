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


// The near plane and the displaced surface use the same fixed terrain cells.
uniform sampler2D crest_coverage : filter_nearest, repeat_disable;
uniform sampler2D crest_shore : hint_default_black, filter_nearest, repeat_disable;
uniform float crest_domain_extent = 0.0;
float water_coverage(vec2 at) {
	if (crest_domain_extent <= 0.0) { return 1.0; }
	vec2 uv = at / crest_domain_extent + 0.5;
	if (any(lessThan(uv, vec2(0.0))) || any(greaterThanEqual(uv, vec2(1.0)))) { return 1.0; }
	float base = textureLod(crest_coverage, uv, 0.0).r;
	vec4 shore = textureLod(crest_shore, uv, 0.0);
	if (shore.w > 0.0) {
		return shore.x >= 0.001 ? (base > 0.0 ? base : 1.0) : 0.0;
	}
	return base;
}

// Invert horizontal displacement at the receiving world point just as readQuery does.
vec3 water_boundary(sampler2DArray waves, vec2 at, float level) {
	vec2 origin = at;
	for (int i = 0; i < 4; i++) {
		origin = at - sample_lod(waves, origin, cascade(origin)).xz;
	}
	return vec3(origin.x, level + sample_lod(waves, origin, cascade(origin)).y, origin.y);
}
