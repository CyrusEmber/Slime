shader_type spatial;
render_mode unshaded, skip_vertex_transform, cull_disabled, depth_draw_never;
#include "res://assets/shaders/environment/weather_wind.gdshaderinc"

varying float age;
varying float phase;

void vertex() {
	// The emitter is anchored to the chimney. Only the airborne column bends.
	age = fract(weather_wind.w * 0.55 + float(INSTANCE_ID) / 12.0);
	vec3 center = MODEL_MATRIX[3].xyz;
	vec2 wind = weather_bend.zw;
	float speed = length(wind);
	vec2 dir = wind / max(0.001, speed);
	float drag = speed / (speed + 8.0) * gust_at(center.xz, dir);
	phase = dot(center.xz, vec2(2.3, 4.7)) + weather_wind.w * 3.4 - age * 9.8;
	center.xz += dir * (1.8 * drag * age * sqrt(age)) + vec2(sin(phase), cos(phase)) * age * 0.126;
	center.y += age * (1.38 - min(0.48, 0.44 * drag));
	VERTEX = (VIEW_MATRIX * vec4(center, 1.0)).xyz + VERTEX * (0.21 + age * 0.85);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float curl = sin(p.x * 6.2 + phase) * sin(p.y * 4.2 - phase);
	float wisp = 1.0 - smoothstep(0.08, 1.0, length(p) + 0.16 * curl);
	ALBEDO = mix(vec3(0.19, 0.16, 0.14), vec3(0.53, 0.51, 0.49), age);
	ALPHA = wisp * smoothstep(0.0, 0.16, age) * (1.0 - smoothstep(0.2, 1.0, age)) * 0.29;
}
