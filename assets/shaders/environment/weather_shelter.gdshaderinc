global uniform vec4 weather_precipitation; // rain, snow, time, water level
uniform vec4 weather_bounds = vec4(0.0);
uniform sampler2D weather_shelter : filter_nearest, repeat_disable;

float open_sky(vec3 p) {
	if (weather_bounds.z > 0.0) {
		vec2 uv = (p.xz - weather_bounds.xy) / weather_bounds.zw;
		if (all(greaterThanEqual(uv, vec2(0.0))) && all(lessThan(uv, vec2(1.0)))) {
			return step(textureLod(weather_shelter, uv, 0.0).r, p.y + 0.012);
		}
	}
	return 1.0;
}

vec3 impact_seed(vec2 p) {
	vec3 seed = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	seed += dot(seed, seed.yxz + 33.33);
	return fract((seed.xxy + seed.yzz) * seed.zyx);
}

float drop_splash(vec3 p, float up) {
	float rain = weather_precipitation.x;
	if (rain <= 0.0 || up <= 0.05 || p.y < weather_precipitation.w + 0.016) { return 0.0; }
	vec2 grid = p.xz * 6.0;
	vec3 seed = impact_seed(floor(grid));
	float cycle = weather_precipitation.z * 1.8 + seed.z;
	vec3 hit = impact_seed(floor(grid) + floor(cycle) * 0.19);
	vec2 q = fract(grid) - 0.22 - 0.56 * hit.xy;
	float age = fract(cycle) * 5.0;
	vec2 spray = (hit.yx - 0.5) * 0.28 * age;
	float radius = min(length(q), min(length(q - spray), length(q + spray * 0.66)));
	float blur = clamp(fwidth(radius), 0.014, 0.07);
	float bead = 1.0 - smoothstep(0.002, blur + 0.049, radius);
	return bead * max(0.0, 1.0 - age) * step(hit.z, rain) * up * open_sky(p) * 0.74;
}
