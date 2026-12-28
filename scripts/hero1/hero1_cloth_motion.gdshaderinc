uniform vec4 wearer_weather = vec4(0.0);
#include "res://assets/shaders/environment/weather_response.gdshaderinc"
varying vec2 cloth_rest;
#include "res://assets/shaders/environment/weather_snow.gdshaderinc"
// Woven fabric absorbs rain without a standing layer or mobile droplets.
uniform float absorption = 0.0;
uniform float surface_water = -1.0;
uniform float film_strength = 0.0;
uniform float film_roughness = 1.0;
uniform float film_specular = 0.5;

void damp_fabric(vec2 history, inout vec3 color, inout float rough, inout float spec) {
	float wet = history.x * (1.0 - smoothstep(0.0, 0.2, history.y));
	float film = film_strength * smoothstep(0.0, 0.76 + absorption * 0.24,
			surface_water < 0.0 ? wet : min(wet, surface_water));
	color *= 1.0 - 0.12 * absorption * wet - 0.06 * film;
	rough = mix(rough, min(rough, film_roughness), film);
	spec = mix(spec, film_specular, film);
}

uniform sampler2D positions : filter_nearest;
uniform sampler2D rest_pose : filter_nearest;
uniform ivec2 grid;
uniform float top;
uniform float drop;
uniform bool upper;
uniform bool simulate;

vec3 displacement(ivec2 cell) {
	int particle = cell.y * grid.x + cell.x;
	return texelFetch(positions, ivec2(particle, 0), 0).xyz - texelFetch(rest_pose, cell, 0).xyz;
}

vec3 cloth_motion(vec3 position, vec2 uv0, inout vec3 normal) {
	float t = clamp((top - position.y) / drop, 0.0, 1.0);
	float influence = 1.0;
	if (upper) {
		float height = 1.19 - uv0.y * 0.31;
		float back = smoothstep(-0.2, 0.85, cos(TAU * uv0.x));
		influence = back * smoothstep(0.90, 0.975, height) * (1.0 - smoothstep(1.03, 1.125, height));
		t = (2.0 + smoothstep(0.96, 1.06, height)) / float(grid.y - 1);
	}
	float width = 0.14 + 0.17 * t;
	vec2 uv = vec2(clamp(0.5 + 0.5 * position.x / width, 0.0, 1.0), t);
	vec2 p = uv * vec2(grid - 1);
	ivec2 cell = min(ivec2(p), grid - 2);
	vec2 f = p - vec2(cell);
	vec3 a = displacement(cell);
	vec3 b = displacement(cell + ivec2(1, 0));
	vec3 c = displacement(cell + ivec2(0, 1));
	vec3 d = displacement(cell + ivec2(1));
	vec3 offset = mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
	if (upper) {
		return influence * offset * (0.014 / (0.035 + length(offset)));
	} else {
		vec3 du = mix(b - a, d - c, f.y) * float(grid.x - 1);
		vec3 dv = mix(c - a, d - b, f.x) * float(grid.y - 1);
		vec3 dx = vec3(1., 0., 0.) + du / (2.0 * width);
		vec3 dy = vec3(0., 1., 0.) - (dv - du * (uv.x - 0.5) * 0.17 / width) / drop;
		vec3 dz = vec3(0., 0., 1.);
		normal = normalize(mat3(cross(dy, dz), cross(dz, dx), cross(dx, dy)) * normal);
		return offset;
	}
}

void vertex() {
	cloth_rest = VERTEX.xy;
#ifdef HOOD_WRAP
	// Interpolate across the back in a second cylindrical chart, away from its cut.
	hood_wrap = vec2(fract(UV.x + 0.5) - 0.5, abs(UV.x - 0.5));
#endif
	if (simulate) {
		VERTEX += cloth_motion(VERTEX, UV, NORMAL);
	}
}
