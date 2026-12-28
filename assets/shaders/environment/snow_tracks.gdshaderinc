// The HDR mask stores compression, displaced snow and local elevation.
uniform sampler2D snow_tracks : filter_linear, repeat_disable, hint_default_black;
uniform sampler2D snow_limits : filter_nearest, repeat_disable;
uniform int snow_row = 0;
uniform vec4 snow_track_area = vec4(0.0);

void snow_imprint(vec3 p, float cover, float up, mat3 view_rotation, inout vec3 normal, inout vec3 color, inout float rough) {
	if (snow_track_area.w <= 0.0) { return; }
	vec2 uv = (p.xz - snow_track_area.xy) * snow_track_area.w;
	vec4 ink = textureLod(snow_tracks, uv, 0.0);
	// Never interpolate an instance index or elevation across two footprints.
	ivec2 dims = textureSize(snow_tracks, 0);
	ivec2 cell = clamp(ivec2(uv * vec2(dims)), ivec2(0), dims - ivec2(1));
	vec2 meta = texelFetch(snow_tracks, cell, 0).ba;
	int id = int(round(meta.y * 1024.0)) - 1;
	if (id < 0) {
		cover = 0.0;
	} else if (cover > 0.0) {
		float limit = texelFetch(snow_limits, ivec2(id, snow_row), 0).r;
		if (limit < weather_history.y) {
			cover = min(cover, snow_sample(vec3(0.0, limit, 0.0), p.y, up, p.xz, snow_slope, snow_retention).y);
		}
	}
	float height = meta.x + snow_track_area.z;
	float edge = max(abs(uv.x - 0.5), abs(uv.y - 0.5));
	float mask = cover * (1.0 - smoothstep(0.43, 0.495, edge))
			* (1.0 - smoothstep(0.10, 0.24, abs(p.y - height)));
	vec2 mark = ink.rg * mask;
	float relief = 0.019 * mark.y - 0.041 * mark.x;
	// Reconstruct the slope from adjacent fragments without extra texture reads.
	vec3 dpdx = view_rotation * dFdx(p);
	vec3 dpdy = view_rotation * dFdy(p);
	vec3 u = cross(dpdy, normal);
	vec3 v = cross(normal, dpdx);
	float det = dot(dpdx, u);
	vec3 slope = (dFdx(relief) * u + dFdy(relief) * v) * sign(det) / max(abs(det), 1e-8);
	normal = normalize(normal - slope * inversesqrt(1.0 + 5.0 * dot(slope, slope)));
	color *= 1.0 - mark.x * 0.59 + mark.y * 0.36;
	rough = mix(rough, 0.64, mark.x);
}
