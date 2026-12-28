shader_type spatial;
render_mode unshaded, skip_vertex_transform, cull_disabled, depth_draw_never;
#include "res://assets/shaders/environment/weather_shelter.gdshaderinc"
#include "res://assets/shaders/environment/weather_wind.gdshaderinc"
#include "res://assets/shaders/environment/crest_cascade.gdshaderinc"
uniform sampler2DArray crest_displacement : filter_linear, repeat_disable;
uniform bool has_waves = false;
uniform float water_level;
#include "res://assets/shaders/environment/crest_waterline.gdshaderinc"
#include "res://assets/shaders/environment/water_bead.gdshaderinc"
uniform bool rebound = false;
varying flat float bead_weight;
varying flat vec2 bead_axis;
uniform vec2 wind;
uniform vec2 drift;
uniform float fall_phase;
uniform float fall_rate = 1.0;
uniform float amount;
uniform float particle_seed;
uniform bool frozen = false;
varying flat float visibility;
varying vec3 position_ws;

uniform ivec2 contact_origin;
uniform int drops_per_cell;
uniform sampler2D contact_depth : hint_depth_texture, filter_nearest, repeat_disable;
varying flat vec3 contact_view;
varying flat vec3 contact_normal;
uniform sampler2D contact_planes : filter_nearest, repeat_disable;

vec4 contact_plane(ivec2 key) {
	ivec2 dims = textureSize(contact_planes, 0);
	ivec2 rel = key - contact_origin;
	if (any(lessThan(rel, ivec2(0))) || any(greaterThanEqual(rel, dims))) { return vec4(0.0); }
	return texelFetch(contact_planes, ivec2(mod(vec2(key), vec2(dims))), 0);
}

float contact_weight(vec3 base, vec3 eye) {
	return step(weather_precipitation.w + 0.016, base.y) * (1.0 - smoothstep(1.8, 2.65, distance(base, eye)));
}

float approach_weight(vec3 center, vec3 base) {
	return 1.0 - smoothstep(1.6, 2.45, center.y - base.y);
}

vec3 contact_position(int id, vec3 eye, out float opacity, out vec3 velocity, out float size,
		out vec3 base, out vec3 normal) {
	int side = textureSize(contact_planes, 0).x;
	int index = id % drops_per_cell;
	bool incoming = index == drops_per_cell - 1;
	int cell = id / drops_per_cell;
	ivec2 key = contact_origin + ivec2(cell % side, cell / side);
	vec4 plane = contact_plane(key);
	vec3 hit;
	vec3 event = rain_event(vec2(key), incoming ? 1.0 : 0.0, hit);
	normal = normalize(vec3(-plane.y, 1.0, -plane.z));
	base.xz = (vec2(key) + event.xy) / RAIN_GRID;
	base.y = plane.x + dot(plane.yz, (event.xy - 0.5) / RAIN_GRID);
	float t = event.z / RAIN_RATE;
	opacity = plane.a * step(hit.z, weather_precipitation.x) * contact_weight(base, eye);
	if (opacity > 0.0) { opacity *= open_sky(base); }
	if (incoming) {
		velocity = vec3(wind.x * 0.35, -mix(7.3, 11.7, hit.x), wind.y * 0.35) * fall_rate;
		vec3 center = base + velocity * t;
		size = mix(0.005, 0.011, hit.y);
		opacity *= approach_weight(center, base) * smoothstep(0.43, 1.04, distance(center, eye));
		opacity *= smoothstep(-1.0, -0.9, event.z) * step(0.001, fall_rate);
		return center;
	}
	vec3 seed = impact_seed(vec2(key) + vec2(float(index), hit.x));
	float angle = TAU * (hit.y + float(index) / float(drops_per_cell - 1)) + seed.x;
	float lift = mix(0.52, 1.16, seed.y);
	opacity *= 1.0 - smoothstep(0.65, 1.0, t * 9.81 / (2.0 * lift));
	vec2 drift_xz = vec2(cos(angle), sin(angle)) * mix(0.21, 0.61, seed.x) + wind * (0.06 * t);
	vec3 tangent = vec3(drift_xz.x, dot(drift_xz, plane.yz), drift_xz.y);
	velocity = tangent + vec3(0.0, lift - 9.81 * t, 0.0);
	size = mix(0.004, 0.012, seed.z);
	return base + tangent * t + vec3(0.0, t * (lift - 4.905 * t), 0.0);
}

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
	bead_weight = frozen ? 0.0 : 1.0 - smoothstep(1.9, 4.5, d);
	if (rebound) {
		vec3 base;
		vec3 normal;
		center = contact_position(INSTANCE_ID, eye, visibility, velocity, width, base, normal);
		contact_view = (VIEW_MATRIX * vec4(base, 1.0)).xyz;
		contact_normal = mat3(VIEW_MATRIX) * normal;
		bead_weight = 1.0;
		bool incoming = INSTANCE_ID % drops_per_cell == drops_per_cell - 1;
		span = width * (1.0 + (incoming ? min(3.8, 0.31 * length(velocity)) : min(length(velocity), 1.0) * 0.48));
	} else if (bead_weight > 0.0) {
		if (near_layer && fall_rate > 0.0) {
			vec2 grid = center.xz * RAIN_GRID;
			vec4 plane = contact_plane(ivec2(floor(grid)));
			vec3 base = center;
			base.y = plane.x + dot(plane.yz, (fract(grid) - 0.5) / RAIN_GRID);
			visibility *= 1.0 - plane.a * contact_weight(base, eye) * approach_weight(center, base);
		}
		width = mix(width, mix(0.005, 0.011, offset.z), bead_weight);
		span = mix(span, width * (1.0 + min(3.8, 0.31 * length(velocity))), bead_weight);
	}
	vec2 projected = (mat3(VIEW_MATRIX) * velocity).xy;
	bead_axis = length(projected) > 0.001 ? normalize(projected) : vec2(0.0, 1.0);
	position_ws = center + side * VERTEX.x * width + along * VERTEX.y * span;
	if (bead_weight > 0.0) {
		vec2 xy = vec2(bead_axis.y, -bead_axis.x) * VERTEX.x * width + bead_axis * VERTEX.y * span;
		vec3 billboard = center + mat3(INV_VIEW_MATRIX) * vec3(xy, 0.0);
		position_ws = mix(position_ws, billboard, bead_weight);
	}
	if (frozen) {
		float size = max(mix(0.012, 0.035, offset.z), 0.0038 * d);
		float turn = fall_phase * (3.0 + offset.x) + random.y * 57.0;
		vec2 flake = vec2(VERTEX.x, VERTEX.y * (0.50 + 0.50 * abs(sin(turn))));
		position_ws = center + mat3(INV_VIEW_MATRIX) * vec3(flake * size, 0.0);
	}
	VERTEX = (VIEW_MATRIX * vec4(position_ws, 1.0)).xyz;
	if (visibility < 0.001) { VERTEX = vec3(0.0, 0.0, 1.0); }
}

void fragment() {
	// The transmitted-air viewport (AIR_MASK | 1) supplies the sky visible through
	// the surface. Never composite a second copy on top of the underwater view.
	if (CAMERA_VISIBLE_LAYERS != 524289u && crest_underwater_enabled) {
		vec4 near_view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, 1.0, 1.0);
		if (crest_submerged(near_view, INV_VIEW_MATRIX)) { discard; }
	}
	if (visibility < 0.001 || open_sky(position_ws) < 0.5) { discard; }
	// A plane sampled over a ledge can extend into thin air. Test the actual
	// event point, never the falling bead or the fragments above the surface.
	if (rebound && contact_view.z < 0.0) {
		vec4 clip = PROJECTION_MATRIX * vec4(contact_view, 1.0);
		vec2 uv = clip.xy / clip.w * 0.5 + 0.5;
		if (all(greaterThanEqual(uv, vec2(0.0))) && all(lessThan(uv, vec2(1.0)))) {
			float depth = textureLod(contact_depth, uv, 0.0).r;
			vec4 surface = INV_PROJECTION_MATRIX * vec4(uv * 2.0 - 1.0, depth, 1.0);
			if (depth == 0.0 || dot(surface.xyz / surface.w - contact_view, contact_normal) < -0.018) { discard; }
		}
	}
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
	if (bead_weight > 0.0) {
		vec4 bead = rain_bead(vec2(q.x, -q.y), bead_axis, VIEW);
		ALBEDO = mix(ALBEDO, bead.rgb, bead_weight);
		ALPHA = mix(ALPHA, bead.a * visibility * (rebound ? 0.94 : 0.74), bead_weight);
	}
	if (frozen) {
		float r = length(q);
		ALBEDO = vec3(1.33, 1.43, 1.52);
		ALPHA = (1.0 - smoothstep(0.36, 0.99, r)) * visibility * 0.92;
	}
}
