shader_type spatial;
render_mode unshaded, skip_vertex_transform, cull_disabled, depth_draw_never;
#include "res://assets/shaders/environment/weather_shelter.gdshaderinc"
#include "res://assets/shaders/environment/weather_wind.gdshaderinc"
#include "res://assets/shaders/environment/crest_cascade.gdshaderinc"
uniform sampler2DArray crest_displacement : filter_linear, repeat_disable;
uniform bool has_waves = false;
uniform float water_level;
#include "res://assets/shaders/environment/crest_waterline.gdshaderinc"
uniform vec2 wind;
uniform vec2 drift;
uniform float fall_phase;
uniform float fall_rate = 1.0;
uniform float amount;
uniform float particle_seed;
uniform bool frozen = false;
varying flat float visibility;
varying vec3 position_ws;

void vertex() {
	float id = float(INSTANCE_ID);
	vec3 random = impact_seed(vec2(id + 0.5, particle_seed));
	vec3 offset = impact_seed(vec2(id + 43.59, 128.41));
	bool near_layer = id < 4000.0;
	vec3 volume = near_layer ? vec3(13.0, 10.0, 13.0) : vec3(38.0, 15.0, 38.0);
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	vec3 origin = eye - volume * 0.5;
	origin.y = max(weather_precipitation.w - 1.5, eye.y - 9.0);
	float speed = mix(7.3, 11.7, offset.y);
	float drag = 0.37 + 0.12 * offset.z;
	if (frozen) {
		speed = mix(0.49, 1.34, offset.y);
		drag = mix(0.40, 0.73, offset.z);
	}
	// Scale only vertical travel and tilt. Keep a defined axis in still air at rate zero.
	vec3 velocity = vec3(wind.x * drag, -speed * max(fall_rate, 0.0001), wind.y * drag);
	vec3 travel = vec3(drift.x * drag, -speed * fall_phase, drift.y * drag);
	if (frozen) {
		float flutter = fall_phase * (1.5 + offset.x) + offset.z * 23.0;
		travel += vec3(sin(flutter) * 0.17, cos(flutter * 0.8) * 0.061, cos(flutter * 1.17) * 0.18);
	}
	vec3 center = origin + mod(random * volume + travel - origin, volume);
	velocity.xz *= gust_at(center.xz, wind / max(0.001, length(wind)));
	vec3 eye_delta = center - eye;
	float d = length(eye_delta);
	float fade = near_layer ? 1.0 - smoothstep(4.6, 6.4, d)
			: smoothstep(4.1, 6.6, d) * (1.0 - smoothstep(14.0, 18.8, d));
	visibility = fade * smoothstep(0.43, 1.04, d) * smoothstep(0.0, 0.2, amount - offset.x * 0.8);
	vec3 along = normalize(velocity);
	vec3 side = normalize(cross(eye_delta, along) + vec3(0.00001));
	float width = max(0.0042, d * 0.00155);
	float span = mix(0.075, 0.185, offset.z);
	position_ws = center + side * VERTEX.x * width + along * VERTEX.y * span;
	if (frozen) {
		float size = max(mix(0.012, 0.035, offset.z), 0.0038 * d);
		float turn = fall_phase * (3.0 + offset.x) + random.y * 57.0;
		vec2 flake = vec2(VERTEX.x, VERTEX.y * (0.50 + 0.50 * abs(sin(turn))));
		position_ws = center + mat3(INV_VIEW_MATRIX) * vec3(flake * size, 0.0);
	}
	VERTEX = (VIEW_MATRIX * vec4(position_ws, 1.0)).xyz;
}

void fragment() {
	// The transmitted-air viewport (AIR_MASK | 1) supplies the sky visible through
	// the surface. Never composite a second copy on top of the underwater view.
	if (CAMERA_VISIBLE_LAYERS != 524289u && crest_underwater_enabled) {
		vec4 near_view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, 1.0, 1.0);
		if (crest_submerged(near_view, INV_VIEW_MATRIX)) { discard; }
	}
	if (visibility < 0.001 || open_sky(position_ws) < 0.5) { discard; }
	float level = weather_precipitation.w;
	if (has_waves && position_ws.y < level + 2.0) {
		level += sample_lod(crest_displacement, position_ws.xz, cascade(position_ws.xz)).y;
	}
	if (position_ws.y < level) { discard; }
	vec2 q = UV * 2.0 - 1.0;
	float shaft = 1.0 - smoothstep(0.0, 0.98, abs(q.x));
	float drop = (1.0 - q.y * q.y) * shaft;
	ALBEDO = vec3(0.72, 0.81, 0.93);
	ALPHA = drop * visibility * (0.19 + 0.24 * amount);
	if (frozen) {
		float r = length(q);
		ALBEDO = vec3(1.33, 1.43, 1.52);
		ALPHA = (1.0 - smoothstep(0.36, 0.99, r)) * visibility * 0.92;
	}
}
