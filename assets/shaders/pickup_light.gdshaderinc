#ifdef PICKUP_OVER_WATER
global uniform vec3 island_sun;
#endif
instance uniform vec4 pickup_bounds; // local center and radius
instance uniform vec3 pickup_light; // near, selected, glint
varying flat vec4 projected_bounds;

vec4 project_pickup(mat4 model_view) {
	vec3 center = (model_view * vec4(pickup_bounds.xyz, 1.0)).xyz;
	return vec4(center, max(0.001, pickup_bounds.w * length(model_view[0].xyz)));
}

vec3 pickup_emission(vec3 normal, vec3 view, vec3 vertex) {
	float day = smoothstep(0.0, 0.55, island_sun.y);
	float edge = 1.0 - clamp(dot(normalize(normal), view), 0.0, 1.0);
	float rim = smoothstep(0.28, 0.91, edge);
	float light = (pickup_light.x * 0.27 + pickup_light.y * 0.73)
			* (0.034 + 0.87 * rim) * mix(0.48, 1.35, day);

	// A camera-facing four-point reflection, clipped to the visible surface.
	vec3 center = projected_bounds.xyz;
	vec2 p = (vertex.xy - center.xy * vertex.z / min(center.z, -0.001)) / projected_bounds.w;
	vec2 q = abs(p - vec2(0.23, 0.24)) * vec2(1.25, 1.0);
	float cross_distance = q.x + q.y + 14.0 * q.x * q.y;
	float star = 1.0 - smoothstep(0.07, 0.66, cross_distance);
	float halo = exp(-16.0 * dot(q, q));
	float glint = pickup_light.z * (star * 2.8 + halo * 0.29) * mix(0.6, 1.3, day);
	return vec3(1.0, 0.87, 0.64) * light + vec3(1.0, 0.95, 0.8) * glint;
}
