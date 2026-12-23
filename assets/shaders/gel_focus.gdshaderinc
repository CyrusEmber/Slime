// Paraxial approximation to the outgoing sunlight bundle. Both transverse
// focal lengths change when the soft body flattens. No light or decal nodes.
global uniform vec4 gel_lens_center;
global uniform vec4 gel_lens_extent;

vec3 gel_focus(vec3 p, float up, vec3 albedo) {
	if (gel_lens_center.w <= 0.0 || up < 0.45 || island_sun.y < 0.12) { return vec3(0.0); }
	vec3 axes = max(gel_lens_extent.xyz,vec3(0.025));
	vec3 d = p-gel_lens_center.xyz;
	float along = -dot(d,island_sun);
	float radius = length(axes*island_sun);
	if (along < 0.75*radius || along > 6.0*radius || d.y >= 0.0) { return vec3(0.0); }
	vec3 u = normalize(cross(island_sun,vec3(0.0,1.0,0.0)));
	vec3 v = cross(island_sun,u);
	vec2 aperture = vec2(length(u*axes),length(v*axes));
	vec2 offset = vec2(dot(d,u),dot(d,v))/aperture;
	if (dot(offset,offset)>1.3) { return vec3(0.0); }
	float ior = gel_lens_extent.w;
	vec2 focal = ior*aperture*aperture / max(2.0*(ior-1.0)*radius,0.0001);
	vec2 width = sqrt(vec2(0.038) + pow(abs(1.0-along/focal),vec2(2.0)));
	vec2 spot = offset/width;
	float flux = exp(-2.0*dot(spot,spot)) / (width.x*width.y);
	float fade = smoothstep(0.75,1.1,along/radius) * (1.0-smoothstep(3.2,6.0,along/radius));
	fade *= smoothstep(0.12,0.38,island_sun.y) * smoothstep(0.45,0.9,up);
	fade *= 1.0-smoothstep(0.65,1.14,dot(offset,offset));
	return albedo * vec3(0.29,0.69,1.0) * (0.055*min(flux,7.0)*fade*gel_lens_center.w);
}
