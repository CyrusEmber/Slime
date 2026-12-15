// Cascade.hlsl samples adjacent displacements before normalizing each slice.
vec4 wave_point(vec2 p, float slice, float scale) {
	float pitch = 4.0 * scale / float(textureSize(crest_displacement, 0).x);
	vec2 center = floor(crest_center / pitch) * pitch;
	vec4 wave = textureLod(crest_displacement, vec3((p-center)/(4.0*scale) + 0.5, slice), 0.0);
	wave.y -= wave.w;
	return wave;
}

vec2 level_gradient(vec2 p, float slice, float scale, float level) {
	float dx = 4.0 * scale / float(textureSize(crest_displacement, 0).x);
	return (vec2(wave_point(p + vec2(dx, 0.0), slice, scale).w,
			wave_point(p + vec2(0.0, dx), slice, scale).w) - level) / dx;
}

vec3 wave_normal(vec2 p, float slice, float scale) {
	float dx = 4.0 * scale / float(textureSize(crest_displacement, 0).x);
	vec3 wave = wave_point(p, slice, scale).xyz;
	vec3 east = wave_point(p + vec2(dx, 0.0), slice, scale).xyz + vec3(dx, 0.0, 0.0) - wave;
	vec3 north = wave_point(p + vec2(0.0, dx), slice, scale).xyz + vec3(0.0, 0.0, dx) - wave;
	vec3 up = cross(north, east);
	float determinant_xz = up.y / (dx * dx);
	up.y = max(0.0001, up.y);
	return vec3(normalize(up).xz, determinant_xz);
}

// WaterBuilder stores each tile offset in UV and its LOD in UV2.x.
vec3 displace_vertex(vec2 vertex_xz, vec2 tile, float slice, vec2 eye_xz,
		out vec2 base_xz, out vec3 tile_cascade, out vec3 surface_normal) {
	float scale = crest_base_scale * exp2(slice);
	float grid = scale / crest_mesh_density;
	vec2 center = crest_center + tile * scale;
	base_xz = center + vertex_xz * scale - mod(center, vec2(2.0 * grid));
	vec2 distance_xz = abs(base_xz - crest_center);
	float alpha = max(distance_xz.x, distance_xz.y) / scale - 1.0;
	alpha = max(0.0, (alpha - crest_lod_black_point) / (1.0 - 2.0 * crest_lod_black_point));
	alpha = min(1.0, alpha + (slice == 0.0 ? crest_mesh_alpha : 0.0));
	// SnapAndTransitionVertLayout moves alternate vertices to the next grid.
	vec2 m = fract(base_xz / (4.0 * grid)) - 0.5;
	if (abs(m.x) < 0.375) { base_xz.x += m.x * alpha * 4.0 * grid; }
	if (abs(m.y) < 0.375) { base_xz.y += m.y * alpha * 4.0 * grid; }
	vec2 eye = abs(eye_xz);
	base_xz = mix(center, base_xz, 1.0 + max(eye.x, eye.y) * 0.0000001);
	tile_cascade = vec3(slice, alpha, scale);
	vec4 offset = wave_point(base_xz, slice, scale);
	vec2 gradient = level_gradient(base_xz, slice, scale, offset.w);
	if (slice > crest_last_pair) {
		offset.xyz *= 1.0 - alpha;
	} else if (alpha > 0.0) {
		vec4 next = wave_point(base_xz, slice + 1.0, scale * 2.0);
		gradient = mix(gradient, level_gradient(base_xz, slice + 1.0, scale * 2.0, next.w), alpha);
		offset = mix(offset, next, alpha);
	}
	surface_normal = normalize(vec3(-gradient.x, 1.0, -gradient.y));
	offset.y += offset.w;
	return vec3(base_xz.x, water_level, base_xz.y) + offset.xyz;
}
