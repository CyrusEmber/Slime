// Four vec4s per analytic contributor. Mesh receivers already have per-pixel depth.
// Trace front to back, accumulating radiance before sampling the displaced receiver.
uniform int optical_count = 0;
uniform vec4 optical_layers[128];
const int MAX_BENDS = 4;

struct OpticalRay {
	vec2 uv;
	vec3 light;
	float weight;
	int visited;
	int bends;
};

OpticalRay optical_ray(vec2 uv) {
	return OpticalRay(uv, vec3(0.0), 1.0, 0, 0);
}

float optical_depth(vec2 uv, mat4 inv_proj) {
	float z = textureLod(scene_depth, uv, 0.0).r;
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, z, 1.0);
	return -v.z / max(v.w, 0.00001);
}

vec2 guarded_offset(vec2 uv, vec2 delta, float front, mat4 inv_proj) {
	vec2 at = uv + delta;
	vec2 edge = min(at, 1.0 - at);
	if (min(edge.x, edge.y) <= 0.0) { return uv; }
	float safe = smoothstep(0.0, 0.012, min(edge.x, edge.y));
	return uv + delta * safe * smoothstep(0.0, 0.04, optical_depth(at, inv_proj) - front);
}

void trace_optics(inout OpticalRay ray, float start, float stop, bool wet, mat4 proj, mat4 inv_proj, vec2 viewport) {
	if (optical_count == 0) { return; }
	vec2 scale = vec2(proj[0].x, proj[1].y) * 0.5;
	float entrance = start;
	// Once displacement is exhausted, walk the remaining front-sorted
	// inputs once, retaining depth-tested rims, glints and eyes.
	int next = 0;
	for (int pass_index = 0; pass_index < optical_count; pass_index++) {
		bool bend_ray = ray.bends < MAX_BENDS;
		float nearest = stop;
		int index = -1;
		vec2 disk = vec2(0.0);
		vec2 point = vec2(0.0);
		vec2 radius_uv = vec2(0.0);
		for (int i = next; i < optical_count; i++) {
			if ((ray.visited & (1 << i)) != 0) { continue; }
			int k = i * 4;
			vec4 center = optical_layers[k];
			vec4 axis = optical_layers[k+1];
			// A rising field is an ellipsoid stretched along world up in view space.
			if (optical_layers[k+3].z > 0.0) {
				if (!wet || !bend_ray) { continue; }
				vec3 dir = vec3((ray.uv-0.5)/scale, -1.0);
				vec3 origin = center.xyz + axis.xyz * center.w * 0.84;
				vec3 u = dir - 0.46 * axis.xyz * dot(dir,axis.xyz);
				vec3 v = origin - 0.46 * axis.xyz * dot(origin,axis.xyz);
				float closest = dot(u,v) / dot(u,u);
				vec3 delta = u * closest - v;
				float span = (center.w * center.w - dot(delta,delta)) / dot(u,u);
				if (span <= 0.0) { continue; }
				float front = max(start, closest - sqrt(span));
				float end = min(min(stop, optical_depth(ray.uv, inv_proj)), closest + sqrt(span));
				if (end <= front || front >= nearest) { continue; }
				index = i;
				nearest = front;
				point = vec2((end - front) / center.w, (end+front)*0.5);
				continue;
			}
			vec2 plane = (ray.uv - 0.5) * (-center.z) / scale;
			vec2 d = (plane - center.xy) / center.w;
			axis.y *= sign(proj[1].y);
			if (dot(d,d) > 2.25) { continue; }
			vec2 p = d * (1.0 + 0.45 * axis.z) - 1.4 * axis.z * axis.xy * dot(d, axis.xy);
			bool fitted = optical_layers[k+3].z < 0.0;
			if (fitted) { p = d * center.w / max(abs(axis.xy), vec2(0.001)); }
			if (dot(p,p) >= 1.0) { continue; }
			float front = -center.z - (fitted ? axis.z : center.w) * sqrt(max(0.0, 1.0 - dot(p,p)));
			if (front < start || front >= nearest) { continue; }
			nearest = front;
			index = i;
			disk = d;
			point = p;
			radius_uv = center.w * scale / (-center.z);
			if (!bend_ray) { break; }
		}
		if (index < 0) { break; }
		if (!bend_ray) { next = index + 1; }
		if (optical_depth(ray.uv, inv_proj) <= nearest) {
			if (bend_ray) { break; }
			continue;
		}
		ray.visited |= 1 << index;
		if (bend_ray) { start = nearest; ray.bends++; }
		int k = index * 4;
		vec4 motion = optical_layers[k+1];
		vec4 gaze = optical_layers[k+2];
		vec4 style = optical_layers[k+3];
		if (style.z > 0.0) {
			vec4 center = optical_layers[k];
			vec3 pos = vec3((ray.uv-0.5)/scale, -1.0)*point.y - center.xyz;
			float h = dot(pos, motion.xyz);
			float radial = length(pos - motion.xyz*h) / center.w;
			float column = 1.0 - smoothstep(0.15, 1.0, radial);
			float hot = motion.w * column * smoothstep(0.0, 0.7, point.x);
			float t = style.x;
			vec3 q = pos / center.w * 11.0 - motion.xyz*t*6.0;
			vec2 ripple = sin(q.xy + cos(q.yz*1.7 + t) + q.z*0.7);
			ripple += 0.45 * sin(q.yx*2.3 - t + q.z);
			float extent = center.w / max(point.y, center.w);
			vec2 shift = ripple * abs(scale) * extent * 0.063 * hot;
			ray.uv = guarded_offset(ray.uv, shift, nearest, inv_proj);
			continue;
		}
		// View space is Y-up. Eyes, glints and animation use screen coordinates.
		point.y *= sign(proj[1].y);
		float r = length(point);
		float z = sqrt(max(0.0, 1.0 - r*r));
		float aa = 1.0 / max(1.0, abs(radius_uv.x) * viewport.x);
		float coverage = 1.0 - smoothstep(1.0-aa, 1.0, r);
		float bend = (0.73 - 0.12*r*r + 0.23*motion.w) * smoothstep(0.0, 0.34, z);
		if (bend_ray) {
			ray.uv = guarded_offset(ray.uv, -disk * radius_uv * bend * coverage * style.w, nearest, inv_proj);
		}
		vec2 right = vec2(cos(style.x), sin(style.x));
		vec2 down = vec2(-right.y, right.x);
		float sector = smoothstep(0.73, 0.97, dot(point/max(0.001,r), 0.68*right - 0.733*down));
		float flash = style.y * sector * smoothstep(0.77, 0.96, r);
		vec3 bands = (vec3(0.970,0.932,0.894)-r) / (0.022 + 0.36*aa);
		float rim = pow(1.0-z, 6.0) * (1.0-flash);
		float alignment = dot(vec3(point,z), normalize(vec3(-0.61,-0.64,0.47)));
		float glint = smoothstep(0.995-aa*0.07, 0.999, alignment);
		vec2 eye = point - 0.38*gaze.xy;
		eye = vec2(abs(dot(eye,right))-0.30, dot(eye,down));
		float halo = exp(-75.0*dot(eye,eye));
		eye.y /= mix(0.15,1.12,gaze.w);
		float pupil = 1.0 - smoothstep(0.047, 0.071+aa, length(eye));
		vec3 radiance = vec3(0.84,0.93,1.0) * (rim*0.48 + 1.65*glint);
		radiance += vec3(0.87,0.95,1.0) * gaze.z * (pupil*3.5 + halo*0.48*gaze.w);
		// Highlights travel only to the curved front, even against a distant seabed.
		float through = wet ? exp(log(0.000001) * (nearest-entrance) / max(0.001,crest_extinction_length)) : 1.0;
		ray.light += through * ray.weight * coverage * mix(radiance, 2.4*exp(-bands*bands), flash);
		ray.weight *= 1.0 - coverage * max(flash, gaze.z*pupil);
	}
}
