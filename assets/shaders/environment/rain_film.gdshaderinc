uniform float absorption = 0.0;
uniform float film_strength = 0.0;
uniform float film_roughness = 1.0;
uniform float film_specular = 0.5;
uniform float puddle_retention = 0.0;
uniform float runoff_strength = 0.0;
uniform float droplet_retention = 0.0;
uniform float impact_strength = 0.0;
uniform float surface_water = -1.0;

// Tilt the reflected light at the
// leading and trailing edges of each ripple, including the initial crown.
vec2 rain_wave(vec2 p, float pixel, float pool) {
	vec3 hit;
	vec3 drop = drop_impact(p * RAIN_GRID, hit);
	if (hit.z > weather_precipitation.x) { return vec2(0.0); }
	float t = drop.z;
	float r = length(drop.xy);
	float margin = min(min(hit.x, hit.y), min(1.0 - hit.x, 1.0 - hit.y));
	float reach = (0.19 + 0.48 * margin) * mix(0.67, 1.0, pool);
	float front = 0.018 + reach * sqrt(t);
	float width = 0.017 + 0.014 * t + pixel * 2.2;
	float a = (r - front) / width;
	float b = a + 0.068 / width;
	float wave = a * exp(-a*a) + 0.46 * smoothstep(0.08, 0.24, t) * b * exp(-b*b);
	float crown = 1.0 - smoothstep(0.0, 0.16, t);
	float fade = (1.0 - smoothstep(0.05, 0.92, t)) * (1.0 - smoothstep(0.004, 0.023, pixel));
	return drop.xy / max(r, 0.001) * wave * fade * (0.24 + 0.39 * pool + 0.68 * crown);
}

#ifdef PUDDLE_RECEIVER
#include "res://assets/shaders/environment/puddle_contacts.gdshaderinc"
#include "res://assets/shaders/environment/snow_tracks.gdshaderinc"
#endif

void rain_film(vec3 p, vec3 anchor, float exposure, vec2 history, float retention, float elevation, mat3 view_rotation,
		inout vec3 normal, inout vec3 color, inout float rough, inout float spec) {
	float wet = history.x * (1.0 - smoothstep(0.0, 0.2, history.y));
	float pixel = length(fwidth(p));
	if (wet <= 0.0 || p.y < weather_precipitation.w + 0.016) { return; }
	vec3 n = normal * view_rotation;
	float available = surface_water;
#ifdef WEATHER_SOLID
	if (mobile_water >= 0.0) { available = mobile_water; }
#endif
	float liquid = available < 0.0 ? wet : min(wet, available);
	float saturation = smoothstep(0.0, 0.76 + absorption * 0.24, liquid);
	float film = film_strength * saturation * smoothstep(-0.3, 0.15, n.y);
	float pool = 0.0;
	float stream = 0.0;
	if (n.y > 0.74) {
		// Receding water exposes the same islands of high ground as it dries.
		if (puddle_retention * retention > 0.0 && liquid > 0.30 && pixel < 0.095) {
			float basin = 0.62 * snow_grain(anchor.xz * 1.42) + 0.25 * snow_grain(anchor.xz * 4.8)
					+ 0.13 * snow_grain(anchor.xz * 15.4);
			float level = liquid - (0.49 + 0.90 * basin + 0.28 * elevation);
			pool = smoothstep(-0.045, 0.045, level) * smoothstep(0.86, 0.99, n.y) * retention * puddle_retention;
		}
		pool *= 1.0 - smoothstep(0.05, 0.095, pixel);
		n = mix(n, vec3(0.0, 1.0, 0.0), pool * 0.86);
#ifdef PUDDLE_RECEIVER
		float coverage = pool;
#ifdef WEATHER_SOLID
		coverage *= step(0.5, paving_data.x);
#endif
		if (puddle_active && coverage > 0.001 && pixel < 0.045) {
			vec3 wake = puddle_response(p, pixel) * coverage * (1.0 - smoothstep(0.018, 0.045, pixel));
			n.xz += wake.xy;
			color += vec3(0.18) * wake.z;
		}
#endif
		if (weather_precipitation.x * exposure > 0.0 && pixel < 0.023) {
			n.xz += rain_wave(anchor.xz, pixel, pool) * smoothstep(0.74, 0.96, n.y) * impact_strength * saturation;
		}
	} else if (saturation * runoff_strength > 0.0 && pixel < 0.036 && n.y > -0.3) {
		// Fixed winding channels with pulses travelling down them.
		vec3 axis = abs(n.x) > abs(n.z) ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
		float u = dot(anchor, axis);
		float lane = 13.0 * u + 0.47 * snow_grain(vec2(u * 5.0, anchor.y * 3.2)) + 0.19 * elevation;
		vec3 seed = impact_seed(vec2(floor(lane), 17.0));
		float x = fract(lane) - 0.25 - 0.5 * seed.x;
		float pulse = fract(anchor.y * 1.27 + seed.z + weather_precipitation.z * (0.38 + 0.63 * seed.y));
		float flow = smoothstep(0.0, 0.06, pulse) * (1.0 - smoothstep(0.06, 0.72, pulse));
		stream = saturation * (1.0 - smoothstep(0.46, 0.74, n.y)) * (1.0 - smoothstep(0.006, 0.036, pixel));
		stream *= exp(-x*x * 125.0) * (0.18 + 0.82 * flow) * runoff_strength;
		n += axis * (x * 5.0 * stream);
	}
	float water = max(pool, stream);
	if (droplet_retention > 0.0 && pixel < 0.009 && saturation > 0.0) {
		// Two beads coalesce and slide down a gravity-aligned lane.
		float wall = 1.0 - smoothstep(0.3, 0.86, abs(n.y));
		vec2 grid = mix(anchor.xz, vec2(dot(anchor.xz, vec2(0.83, 0.71)), anchor.y), wall) * 36.0;
		float cycle = weather_precipitation.z * 0.61 + fract(floor(grid.x) * 0.618);
		float phase = fract(cycle);
		grid.y += wall * (floor(cycle) + smoothstep(0.48, 1.0, phase)) * 2.0;
		vec3 seed = impact_seed(floor(grid));
		vec2 offset = fract(grid) - 0.4 - seed.xy * 0.2;
		float gather = smoothstep(0.04, 0.48, phase);
		float radius = mix(0.10, 0.22, gather) * (1.0 - smoothstep(0.84, 1.0, phase));
		offset.y -= sign(offset.y) * 0.16 * (1.0 - gather) * wall;
		float bead = (1.0 - smoothstep(radius * 0.48, radius + 0.035, length(offset))) * saturation;
		bead *= step(seed.z, droplet_retention) * (1.0 - smoothstep(0.002, 0.009, pixel)) * (1.0 - pool);
		n += mix(vec3(offset.x, 0.0, offset.y), vec3(offset.x * 0.83, offset.y, offset.x * 0.71), wall) * (3.2 * bead);
		water = max(water, bead);
	}
	color *= 1.0 - 0.12 * absorption * wet - 0.06 * film - 0.33 * water;
	rough = mix(rough, min(rough, film_roughness), film);
	float water_rough = mix(0.04, film_roughness, 0.18 + 0.38 * absorption);
	rough = mix(rough, min(rough, water_rough), water);
	spec = mix(spec, film_specular, film);
	spec = mix(spec, mix(film_specular, 0.92, 0.6 - 0.4 * absorption), water);
	normal = normalize(view_rotation * n);
}
