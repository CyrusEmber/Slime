// Forward+ uses reversed depth. A crossing is behind the sampled opaque depth.
// A quadratic schedule keeps short contacts dense without a per-view Hi-Z pass.
vec4 gel_screen_hit(vec3 origin, vec3 direction, float blur, mat4 projection, mat4 inverse_projection) {
	float reach = mix(8.0, 2.0, smoothstep(0.12, 0.55, blur));
	float previous = 0.0;
	vec4 base = projection * vec4(origin, 1.0);
	vec4 slope = projection * vec4(direction, 0.0);
	vec2 start = base.xy / base.w;
	for (int i = 1; i <= 14; i++) {
		float t = float(i) / 14.0;
		float travel = reach * t*t;
		vec4 clip = base + slope * travel;
		if (clip.w <= 0.0) { break; }
		vec2 uv = clip.xy / clip.w * 0.5 + 0.5;
		vec2 edge = min(uv, 1.0-uv);
		if (min(edge.x,edge.y) <= 0.0) { break; }
		float z = textureLod(scene_depth, uv, 0.0).r;
		if (z > 0.0 && clip.z / clip.w <= z) {
			// Refine only the first crossing. Never continue behind a foreground object.
			float lo = previous;
			float hi = travel;
			for (int j = 0; j < 4; j++) {
				float mid = 0.5 * (lo+hi);
				vec4 q = base + slope*mid;
				vec2 coord = q.xy/q.w * 0.5 + 0.5;
				float sampled = textureLod(scene_depth, coord, 0.0).r;
				if (sampled > 0.0 && q.z/q.w <= sampled) {
					hi = mid;
					uv = coord;
					z = sampled;
				} else {
					lo = mid;
				}
			}
			float gap = position_from_depth(uv,z,inverse_projection).z - (origin.z + direction.z*hi);
			float accuracy = 1.0-smoothstep(0.012,0.044+0.009*hi,abs(gap));
			vec2 border = min(uv,1.0-uv);
			float confidence = smoothstep(0.005,0.055,min(border.x,border.y)) * accuracy*accuracy;
			confidence *= smoothstep(0.035,0.13,hi) * (1.0-smoothstep(0.65*reach,reach,hi));
			float pixels = length((uv-0.5-start*0.5) * vec2(textureSize(scene_color,0)));
			confidence *= smoothstep(2.0,7.0,pixels);
			if (confidence < 0.002) { break; }
			// Let the roughness cone footprint select a filtered colour mip.
			float lod = clamp(log2(1.0+pixels*blur*blur*0.42),0.0,4.5);
			vec3 light = max(vec3(0.0),textureLod(scene_color, uv, lod).rgb);
			return vec4(light / (1.0+0.35*max(light.r,max(light.g,light.b))),confidence);
		}
		previous = travel;
	}
	return vec4(0.0);
}

// The front is the actual soft skin. Estimate the exit on a stretched sphere
// fitted to the completed simulation bounds, clipped by the first opaque hit.
vec4 gel_transmission(vec3 p, vec3 inside, vec3 axes, vec3 to_center, mat3 world_to_view,
		mat4 projection, mat4 inverse_projection, vec2 uv, float blur) {
	vec3 offset = -to_center / axes;
	vec3 dir = inside / axes;
	float b = dot(offset, dir);
	float a = max(dot(dir,dir), 0.001);
	float discriminant = b*b - a*(dot(offset,offset)-1.0);
	float chord = max(0.0, (sqrt(max(discriminant,0.0))-b)/a);
	float front_z = position_from_depth(uv,textureLod(scene_depth,uv,0.0).r,inverse_projection).z;
	vec3 travel = world_to_view * inside;
	float gap = max(0.0,p.z-front_z);
	chord = min(chord, gap / max(-travel.z,0.02));
	vec3 exit_gradient = (offset+dir*chord)/axes;
	vec3 exit_n = exit_gradient * inversesqrt(max(1e-8,dot(exit_gradient,exit_gradient)));
	vec3 outside = refract(inside, -exit_n, refractive_index);
	// Smoothly limit the exit deflection near total internal reflection.
	float valid = smoothstep(0.0,0.09,discriminant) * smoothstep(0.0,0.5,dot(outside,outside));
	vec3 exit_ray = world_to_view * mix(inside, outside, valid);
	vec3 q = p + travel*chord + exit_ray*min(0.55*body_radius, max(0.0,gap-chord));
	vec4 clip = projection * vec4(q,1.0);
	vec2 at = clip.xy / max(0.001,clip.w) * 0.5 + 0.5;
	vec2 edge = min(at,1.0-at);
	float confidence = smoothstep(0.0,0.04,min(edge.x,edge.y)) * step(0.001,clip.w);
	at = clamp(at,vec2(0.0),vec2(1.0));
	float hit_z = position_from_depth(at,textureLod(scene_depth,at,0.0).r,inverse_projection).z;
	confidence *= smoothstep(0.015,0.10,p.z-hit_z);
	vec3 background = textureLod(scene_color,mix(uv,at,confidence),1.2+blur*5.0).rgb;
	float path = clamp(chord / max(2.0*body_radius,0.01),0.0,1.45);
	vec3 transmittance = exp(log(max(base_color.rgb,vec3(0.02))) * path * tint_density);
	return vec4(min(background,vec3(2.0))*transmittance,path);
}
