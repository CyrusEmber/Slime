shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, depth_test_disabled;

#include "res://assets/shaders/environment/plant_surface.gdshaderinc"
#define SLIME_FIRE
#include "res://assets/shaders/fire_field.gdshaderinc"
uniform sampler2D opaque_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform float rise_seconds;
uniform float fade_seconds;
uniform vec2 grass_wind;
uniform vec2 trunk_wind;
uniform vec2 crown_wind;

varying flat vec3 eye;
varying flat vec3 drift;
varying flat vec2 fork_axis;
varying flat vec2 lean;
varying flat float opacity;
varying flat float surface_fire;
varying flat float height;
varying flat float width;
varying flat float split;
varying flat float curl;
varying flat vec2 tip_height;
varying vec3 local_position;

float random_at(vec3 p) {
	vec3 q = fract(p * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void vertex() {
	// COLOR holds the plant's world origin XZ, vertex height and local radius.
	// Negative reach marks grass (-2) or wood (-1). The crown carries real leaf UV.
	float reach = INSTANCE_CUSTOM.z;
	bool grass = reach < -1.5;
	bool crown = reach >= 0.0;
	vec2 profile = crown ? crown_wind : (grass ? grass_wind : trunk_wind);
	float weight = (grass || crown) ? foliage_weight(COLOR.z, COLOR.w, float(grass)) : bark_weight(COLOR.z);
	drift = wind_displacement(COLOR.xy, COLOR.z, weight, profile.x, profile.y);
	vec3 offset = inverse(mat3(MODEL_MATRIX)) * drift;
	local_position = VERTEX;
	eye = inverse(MODELVIEW_MATRIX)[3].xyz - offset;
	VERTEX += offset;

	float age = fire_time - INSTANCE_CUSTOM.x;
	float remaining = INSTANCE_CUSTOM.y - age;
	// The visible front runs from the joint out along each frond. Burnout
	// still uses the whole tree's clock and the exact cut edge of the leaf.
	if (crown) { age -= 0.36 * reach; }
	float growth = smoothstep(0.0, rise_seconds, age);
	float envelope = growth * smoothstep(0.0, 0.8, remaining);
	if (crown) {
		float loss = 1.0 - smoothstep(0.0, fade_seconds, remaining);
		if (loss > 0.0) {
			envelope *= smoothstep(0.0, 0.10, crown_rim(loss, reach, INSTANCE_CUSTOM.w));
		}
	}

	// One birth per cycle. Seeds are spatial, so a slot change cannot restart a tongue.
	vec3 source = MODEL_MATRIX[3].xyz;
	float seed = random_at(source * 9.37);
	float clock = max(0.0, age - 0.34 * seed) / mix(0.66, 1.02, seed);
	float life = fract(clock);
	float event = random_at(vec3(seed, floor(clock), 0.73));
	float rise = smoothstep(0.0, 0.53, life);
	float die = smoothstep(0.71, 0.99, life);
	split = smoothstep(0.29, 0.55, life);
	height = (0.06 + 0.86 * rise) * (0.57 + 0.43 * event) * (0.55 + 0.45 * growth);
	width = (0.52 + 0.48 * smoothstep(0.0, 0.24, life)) * (1.0 - 0.85 * die);
	opacity = envelope * smoothstep(0.0, 0.13, life) * (1.0 - die);
	surface_fire = grass ? 0.0 : envelope;
	if (!grass) {
		// One travelling fold drives the neighbouring tips. Only its crests
		// flare high above the continuous layer of fire against the tree.
		float crest = smoothstep(-0.10, 0.17, fire_flow(source * vec3(2.5, 3.0, 2.5)));
		surface_fire *= 0.46 + 0.54 * crest;
		height *= 0.37 + 0.63 * crest;
		opacity *= 0.23 + 0.72 * crest;
	}
	float angle = 6.283185 * event;
	fork_axis = vec2(cos(angle), sin(angle));
	curl = 6.283185 * (life + seed);
	vec2 air = moving_air(source.xz);
	lean = air * (0.21 / (length(air) + 5.0));
	// First one tip, then two with different lengths and extinction times.
	tip_height = vec2(1.0, 1.0 - split * (0.13 + 0.16 * seed)) - vec2(0.24, 0.52) * die;
	if (max(opacity, surface_fire) < 0.001) { VERTEX = vec3(0.0); }
}

void fragment() {
	// Stop at the first opaque blade, trunk or ground intersecting the volume.
	vec3 ray = local_position - eye;
	vec3 near_face = (-sign(ray) * 0.5 - eye) / (ray + vec3(0.000001));
	float first = max(0.0, max(near_face.x, max(near_face.y, near_face.z)));
	float depth = textureLod(opaque_depth, SCREEN_UV, 0.0).r;
	vec4 hit = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float last = min(1.0, hit.z / (hit.w * VERTEX.z));
	if (last <= first) { discard; }
	float step_size = (last - first) / 12.0;
	float thickness = length(ray) * step_size;
	vec3 glow = vec3(0.0);
	float alpha = 0.0;
	for (int i = 0; i < 12; i++) {
		vec3 p = eye + ray * (first + (float(i) + 0.5) * step_size);
		// The root lies on the sampled surface at y = -0.45 in box space.
		float lift = p.y + 0.45;
		float h = lift / height;
		bool on_surface = surface_fire > 0.0 && lift < 0.43;
		if (!on_surface && (h < -0.09 || h > 1.04)) { continue; }
		vec3 world = (MODEL_MATRIX * vec4(p, 1.0)).xyz + drift;
		float flow = fire_flow(world * vec3(4.2, 3.0, 4.2));
		// Adjacent volumes overlap at their feet. Sample one field in world
		// space, independent of the birth and death of any particular tip.
		float sheet = 0.0;
		if (on_surface) {
			vec2 foot_xz = p.xz - lift * (lean + vec2(0.83, -0.56) * flow);
			float edge = lift + 1.65 * dot(foot_xz, foot_xz) - 0.57 * flow;
			sheet = (1.0 - smoothstep(0.06, 0.36, edge)) * smoothstep(-0.05, 0.016, lift);
			sheet *= 1.0 - smoothstep(0.28, 0.43, lift);
		}
		h = clamp(h, -0.09, 1.18);
		float wave = curl - 6.4 * h;
		vec2 bend = lean * h + vec2(sin(wave), cos(wave * 1.25)) * 0.125 + vec2(0.73, -0.54) * flow;
		vec2 radial = p.xz - bend * h;

		// Both branches share a foot. Lift the cleft out of the tip, then
		// widen it down to the middle without filling the gap with glow.
		float branch = split * smoothstep(0.65 - 0.41 * split, 0.77, h);
		vec2 fork = fork_axis * branch * (0.235 + 0.05 * sin(wave));
		vec2 distance_to_axis = vec2(length(radial - fork), length(radial + fork));
		vec2 taper = clamp((tip_height - h + 0.16 * flow) / tip_height, vec2(0.0), vec2(1.0));
		// Pinch the base to the narrow supporting blade. A fold travels up
		// from the point of contact before the two tips pull apart.
		float foot = 0.21 + 0.79 * smoothstep(-0.04, 0.24, h);
		float fold = 1.0 + 0.15 * sin(wave * 1.8) + 0.75 * flow - 0.15 * branch;
		vec2 radius = (0.040 + 0.238 * taper) * width * foot * fold;
		vec2 body = 1.0 - smoothstep(radius * 0.24, radius + 0.046, distance_to_axis);
		body *= smoothstep(vec2(0.0), vec2(0.15), taper);
		float gas = max(body.x, body.y) * smoothstep(-0.09, 0.025, h);
		float mask = 1.0 - smoothstep(0.40, 0.5, length(p.xz));
		gas *= mask;
		sheet *= mask;
		float density = max(gas * opacity, sheet * surface_fire * 0.30);
		float absorb = (1.0 - alpha) * (1.0 - exp(-density * thickness * 6.1));
		float light = (0.31 + 0.47 * gas * gas + flow * 0.58 - h * 0.10) * (0.62 + 0.38 * opacity);
		if (on_surface) {
			light = max(light, (0.25 + 0.32 * sheet + 0.60 * flow) * (0.63 + 0.37 * surface_fire));
		}
		glow += absorb * fire_radiance(light);
		alpha += absorb;
	}
	if (alpha < 0.003) { discard; }
	ALBEDO = glow / alpha;
	ALPHA = alpha;
}
