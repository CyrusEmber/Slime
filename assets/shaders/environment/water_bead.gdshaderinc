// View-space optics shared by actual spheres, projected drops and rain.
vec4 bead_surface(vec3 n, vec3 eye, out vec3 shine) {
	// A clear core, reflected sky and a narrow return of light at the lower edge.
	float rim = pow(1.0 - clamp(dot(n, eye), 0.0, 1.0), 2.0);
	float glint = smoothstep(0.85, 0.98, dot(n, vec3(-0.38, 0.55, 0.744)));
	float lower = smoothstep(0.42, 0.93, -n.y);
	float light = glint + lower * 0.55 + rim * 0.35;
	shine = vec3(0.82, 0.95, 1.0) * (glint * 0.68 + lower * 0.16);
	vec3 tint = mix(vec3(0.24, 0.55, 0.79), vec3(0.94, 0.99, 1.0), min(1.0, light + 0.22));
	return vec4(tint, min(1.0, 0.38 + rim + light));
}

vec3 bead_normal(vec2 p, vec2 axis, out float coverage) {
	float r2 = dot(p, p);
	float aa = clamp(fwidth(r2), 0.02, 0.8);
	coverage = 1.0 - smoothstep(1.0 - aa, 1.0 + aa, r2);
	vec2 xy = vec2(axis.y, -axis.x) * p.x + axis * p.y;
	return normalize(vec3(xy, sqrt(max(0.0, 1.0 - r2))));
}

vec4 rain_bead(vec2 p, vec2 axis, vec3 eye) {
	float coverage;
	vec3 shine;
	vec3 n = bead_normal(p, axis, coverage);
	vec4 bead = bead_surface(n, eye, shine);
	return vec4(bead.rgb + shine, coverage * bead.a);
}
