uniform sampler2D poses : filter_nearest, repeat_disable;
// Periodic Catmull-Rom keeps the velocity continuous at every baked pose,
// including the glide-to-flap seam. The trail uses the same wingtip curve.
vec3 pose_at(int id, float cycle) {
	int count = textureSize(poses, 0).y;
	float row = fract(cycle) * float(count);
	int a = int(row);
	float t = fract(row);
	vec3 p0 = texelFetch(poses, ivec2(id, (a + count - 1) % count), 0).xyz;
	vec3 p1 = texelFetch(poses, ivec2(id, a), 0).xyz;
	vec3 p2 = texelFetch(poses, ivec2(id, (a + 1) % count), 0).xyz;
	vec3 p3 = texelFetch(poses, ivec2(id, (a + 2) % count), 0).xyz;
	vec3 v1 = 0.5 * (p2 - p0);
	vec3 v2 = 0.5 * (p3 - p1);
	vec3 delta = p2 - p1;
	return p1 + t * (v1 + t * (3.0 * delta - 2.0 * v1 - v2 + t * (v1 + v2 - 2.0 * delta)));
}
