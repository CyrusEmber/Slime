global uniform vec4 weather_precipitation; // rain, snow, time, water level
uniform vec4 weather_bounds = vec4(0.0);
uniform sampler2D weather_shelter : filter_nearest, repeat_disable;

float open_sky(vec3 p) {
	ivec2 dims = textureSize(weather_shelter, 0);
	float ceiling = -1000.0;
	if (weather_bounds.z > 0.0) {
		vec2 uv = (p.xz - weather_bounds.xy) / weather_bounds.zw;
		if (all(greaterThanEqual(uv, vec2(0.0))) && all(lessThan(uv, vec2(1.0)))) {
			ceiling = texelFetch(weather_shelter, ivec2(uv * 512.0), 0).r;
		}
	}
	// Match WeatherExposure. Pages use floor division west of the origin.
	if (dims.y > 512 && all(lessThan(abs(p.xz), vec2(512.0)))) {
		vec2 page = floor(p.xz / 16.0);
		int slot = int(texelFetch(weather_shelter, ivec2(page) + ivec2(32, 544), 0).r);
		if (slot >= 0) {
			int cols = dims.x / 256;
			ivec2 cell = ivec2(floor(p.xz * 16.0) - page * 256.0);
			ivec2 offset = ivec2(slot % cols, slot / cols) * 256 + ivec2(0, 576);
			ceiling = max(ceiling, texelFetch(weather_shelter, offset + cell, 0).r);
		}
	}
	return step(ceiling, p.y + 0.012);
}

vec3 impact_seed(vec2 p) {
	vec3 seed = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	seed += dot(seed, seed.yxz + 33.33);
	return fract((seed.xxy + seed.yzz) * seed.zyx);
}

// Both the spray and the expanding ring start at the same point and time.
global uniform float RAIN_GRID;
const float RAIN_RATE = 1.8;

// The approaching bead targets the next event. Its signed age reaches zero at impact.
vec3 rain_event(vec2 cell, float ahead, out vec3 hit) {
	float cycle = weather_precipitation.z * RAIN_RATE + impact_seed(cell).z;
	hit = impact_seed(cell + (floor(cycle) + ahead) * 0.19);
	return vec3(0.22 + 0.56 * hit.xy, fract(cycle) - ahead);
}

vec3 drop_impact(vec2 grid, out vec3 hit) {
	vec3 event = rain_event(floor(grid), 0.0, hit);
	return vec3(fract(grid) - event.xy, event.z);
}

float drop_splash(vec3 p, float up) {
	float rain = weather_precipitation.x;
	if (rain <= 0.0 || up <= 0.05 || p.y < weather_precipitation.w + 0.016) { return 0.0; }
	vec3 hit;
	vec3 impact = drop_impact(p.xz * 6.0, hit);
	vec2 q = impact.xy;
	float age = impact.z * 5.0;
	vec2 spray = (hit.yx - 0.5) * 0.28 * age;
	float radius = min(length(q), min(length(q - spray), length(q + spray * 0.66)));
	float blur = clamp(fwidth(radius), 0.014, 0.07);
	float bead = 1.0 - smoothstep(0.002, blur + 0.049, radius);
	return bead * max(0.0, 1.0 - age) * step(hit.z, rain) * up * open_sky(p) * 0.74;
}
