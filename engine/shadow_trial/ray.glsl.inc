#ifndef MODE_RENDER_SDF
layout(set=1, binding=37, std430) buffer TrialSunRays { vec4 data[]; } sun_rays;

// Transform a world ray into each unit BoxMesh. Positions are relative
// to the gel center. Transform the direction without normalizing so the
// parameter along the ray remains in world metres.
bool architecture_hit(vec3 point, vec3 direction) {
	for (int j = 434; j+2 < sun_rays.data.length(); j+=3) {
		vec4 a = sun_rays.data[j];
		vec4 b = sun_rays.data[j+1];
		vec4 c = sun_rays.data[j+2];
		vec4 p = vec4(point, 1.0);
		vec3 origin = vec3(dot(a,p), dot(b,p), dot(c,p));
		vec3 d = vec3(dot(a.xyz,direction), dot(b.xyz,direction), dot(c.xyz,direction));
		d = mix(d, vec3(1e-12), lessThan(abs(d),vec3(1e-12)));
		vec3 s = (-0.5-origin)/d;
		vec3 t = (0.5-origin)/d;
		vec3 lo = min(s,t);
		vec3 hi = max(s,t);
		if (max(max(lo.x,lo.y),max(lo.z,0.0001)) <= min(min(hi.x,hi.y),hi.z)) {
			return true;
		}
	}
	return false;
}

float solar_visibility(vec3 point, int count) {
	vec3 axis = normalize(sun_rays.data[1].xyz);
	vec3 u = normalize(cross(axis, vec3(0,1,0)));
	vec3 v = cross(axis,u);
	int visible = 0;
	for (int k = 0; k < count; k++) {
		float theta = float(k) * 2.39996323;
		float offset = sqrt((float(k)+0.5)/float(count)) * sun_rays.data[0].w;
		vec3 dir = normalize(axis + offset * (cos(theta)*u + sin(theta)*v));
		if (!architecture_hit(point, dir)) {
			visible++;
		}
	}
	return float(visible)/float(count);
}
#endif
