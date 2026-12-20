#include "res://assets/shaders/environment/weather_shelter.gdshaderinc"

// The same grain is used during accumulation and retreat. An actor passes
// rest-space coordinates so its patches cannot slide as the actor moves.
float snow_grain(vec2 p) {
	vec2 cell = floor(p);
	vec2 t = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	float a = mix(impact_seed(cell).x, impact_seed(cell + vec2(1.0, 0.0)).x, t.x);
	float b = mix(impact_seed(cell + vec2(0.0, 1.0)).x, impact_seed(cell + vec2(1.0)).x, t.x);
	return mix(a, b, t.y);
}

// History contains total liquid, retained snow and liquid without thaw.
vec2 snow_sample(vec3 history, float y, float up, vec2 anchor, float degrees_limit, float capacity) {
	if (history.y <= 0.0 && history.x == history.z) { return history.xy; }
	float cutoff = cos(radians(degrees_limit));
	float slope = smoothstep(cutoff, min(1.0, cutoff + 0.21) + 0.00001, up);
	float weight = slope * smoothstep(0.03, 0.15, y - weather_precipitation.w);
	float wet = mix(history.z, history.x, weight);
	float snow = min(capacity, history.y);
	if (weight * snow <= 0.0) { return vec2(wet, 0.0); }
	float mottling = snow_grain(anchor * 4.6) * 0.72 + snow_grain(anchor * 23.0) * 0.28;
	float edge = 0.08 + 0.65 * mottling;
	float amount = smoothstep(edge - 0.18, edge + 0.23, snow);
	return vec2(wet, weight * amount * smoothstep(0.0, 0.20, snow) * (0.82 + 0.14 * mottling));
}

vec3 snowy_color(vec3 base, float cover) {
	// Retain fine contrast and occlusion from the underlying material.
	return mix(base, vec3(0.67, 0.76, 0.85) + 0.12 * base, cover);
}
