shader_type canvas_item;
render_mode unshaded;

uniform vec4 viewport_m;
uniform vec4 bounds_m;
uniform vec4 domain_m;
uniform vec4 island_m;
uniform sampler2D terrain : filter_linear, repeat_disable;
uniform sampler2D woodland : filter_linear, repeat_disable;
uniform sampler2D north : filter_linear, repeat_disable;
uniform float level;

float height_at(vec2 p) {
	vec2 uv = (p - domain_m.xy) / domain_m.zw;
	vec2 grid = vec2(textureSize(terrain, 0));
	float south = texture(terrain, (0.5 + uv * (grid - 1.0)) / grid).r;
	vec2 upper = (p - island_m.xy) / island_m.zw;
	// Feather only the deep margin of the old soundings. The dry coastline
	// and the waterline remain at their surveyed positions.
	vec2 edge = min(upper, 1.0 - upper) * island_m.zw;
	float coast = texture(north, upper).r;
	// Soundings on the shallow northern shelf are much closer together
	// than on the tidal mainland. Keep their shallow ring legible.
	coast += min(coast - level, 0.0) * 4.0;
	float weight = smoothstep(0.0, 24.0, min(edge.x, edge.y));
	coast = mix(level - 10.0, coast, weight);
	return max(south, coast) - level;
}

void fragment() {
	vec2 p = viewport_m.xy + UV * viewport_m.zw;
	vec2 q = (p - bounds_m.xy) / bounds_m.zw;
	float h = height_at(p);
	float tree = texture(woodland, (p - domain_m.xy) / domain_m.zw).r;
	float along = height_at(p + vec2(-0.78, -0.62)) - height_at(p + vec2(0.78, 0.62));
	vec3 deep = vec3(0.066, 0.195, 0.255);
	vec3 sea = mix(deep, vec3(0.15, 0.49, 0.54), smoothstep(-6.0, -0.1, h));
	float foam = smoothstep(-0.4, 0.0, h);
	sea = mix(sea, vec3(0.48, 0.79, 0.76), foam * 0.75);
	vec3 grass = mix(vec3(0.54, 0.66, 0.42), vec3(0.20, 0.40, 0.29), smoothstep(0.27, 0.83, tree));
	vec3 land = mix(vec3(0.83, 0.73, 0.49), grass, smoothstep(0.05, 1.15, h));
	land = mix(land, vec3(0.49, 0.52, 0.43), smoothstep(4.0, 17.0, h));
	land = mix(land, vec3(0.82, 0.81, 0.71), smoothstep(17.0, 38.0, h));
	land *= 1.0 - 0.28 * clamp(along, -1.0, 1.0);
	float contour = abs(fract(h / 5.0 + 0.5) - 0.5);
	land *= 1.0 - 0.14 * (1.0 - smoothstep(0.0, max(0.02, fwidth(h) * 0.18), contour)) * step(4.0, h);
	vec3 col = mix(sea, land, smoothstep(-0.08, 0.06, h));
	vec2 gap = abs(fract(q * 8.0 + 0.5) - 0.5) / max(vec2(0.0001), fwidth(q * 8.0));
	float grid = 1.0 - smoothstep(0.25, 0.85, min(gap.x, gap.y));
	float outside = step(0.5, max(abs(q.x - 0.5), abs(q.y - 0.5)));
	col = mix(col, vec3(0.045, 0.096, 0.139), outside);
	col += vec3(0.09, 0.13, 0.14) * grid * mix(0.75, 0.21, outside);
	COLOR = vec4(col, 1.0);
}
