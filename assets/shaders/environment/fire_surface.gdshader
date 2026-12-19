shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

#include "res://assets/shaders/environment/plant_surface.gdshaderinc"
#define SLIME_FIRE
#include "res://assets/shaders/fire_field.gdshaderinc"

uniform float tree_step;
uniform float rise_seconds;
uniform float fade_seconds;
uniform vec2 grass_wind;
uniform vec2 crown_wind;
uniform vec2 trunk_wind;

varying vec3 world;
varying float envelope;
varying float lift;
varying float crest;

void vertex() {
	// Zone zero is a grass blade. Palm surfaces start at the first trunk section.
	bool grass = UV2.y < 0.5;
	bool leaf = UV2.x >= 0.0;
	vec2 profile = grass ? grass_wind : (leaf ? crown_wind : trunk_wind);
	float weight = leaf ? foliage_weight(VERTEX.y, length(VERTEX.xz), float(grass)) : bark_weight(VERTEX.y);
	vec3 drift = wind_displacement(MODEL_MATRIX[3].xz, VERTEX.y, weight, profile.x, profile.y);
	vec3 source = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Slot-independent timing, including crown-first and mid-trunk ignition.
	float elapsed = fire_time - INSTANCE_CUSTOM.x;
	float remaining = INSTANCE_CUSTOM.y - elapsed;
	float delay = abs(UV2.y - INSTANCE_CUSTOM.z) * tree_step;
	float age = elapsed - delay - 0.36 * max(0.0, UV2.x);
	float growth = smoothstep(0.0, rise_seconds, age);
	envelope = growth * smoothstep(0.0, 0.8, remaining);
	crest = smoothstep(-0.15, 0.18, fire_flow(source * vec3(2.5, 3.0, 2.5)));
	if (leaf) {
		float loss = 1.0 - smoothstep(0.0, fade_seconds, remaining);
		if (!grass && loss > 0.0) {
			envelope *= smoothstep(0.0, 0.10, crown_rim(loss, UV2.x, 0.0));
		}
		// On downward fronds the surface normal points out as well as up.
		// Roll the base around the bend before the tips turn skyward.
		lift = 1.0 - abs(UV.x);
		float droop = grass ? 0.0 : smoothstep(0.0, 0.36, INSTANCE_CUSTOM.w - VERTEX.y);
		float scale = grass ? 0.58 : 1.0;
		float breadth = (0.096 + 0.068 * crest) * mix(0.24, 1.0, UV.y) * scale;
		VERTEX += NORMAL * (UV.x * (1.0 + lift) * breadth);
		vec3 outward = cross(NORMAL, vec3(0.0, 1.0, 0.0));
		VERTEX += outward * (droop * 0.145 * smoothstep(0.0, 0.38, lift) * envelope);
		float rise = (0.29 + 0.34 * crest) * (0.48 + 0.52 * growth) * scale;
		VERTEX.y += (lift * rise - 0.012) * mix(0.35, 1.0, UV.y);
		vec2 air = moving_air(source.xz);
		drift.xz += lift * scale * (air * 0.14 / (length(air) + 5.0)
				+ vec2(0.14, -0.11) * fire_flow(source * 4.0 + vec3(0.0, lift, 0.0)));
		envelope *= UV.y;
	} else {
		// Flare out near the roots and break up the outer silhouette.
		float roots = 1.0 - smoothstep(0.0, 0.19, UV.x);
		VERTEX += NORMAL * ((0.018 + 0.080 * crest + roots * 0.18) * growth);
		envelope *= smoothstep(0.0, 0.08, UV.x) * (1.0 - smoothstep(0.88, 1.0, UV.x));
		lift = 0.0;
	}
	VERTEX += inverse(mat3(MODEL_MATRIX)) * drift;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// One sample of the same moving field as the volume tips, in world space.
	float flow = fire_flow(world * vec3(4.2, 3.0, 4.2));
	float body;
	float light;
	if (UV2.x >= 0.0) {
		float edge = 0.35 + 0.20 * crest + 1.39 * flow - lift;
		body = smoothstep(-0.24, 0.30, edge) * smoothstep(0.0, 0.19, lift);
		body *= 1.0 - smoothstep(0.75, 1.0, lift);
		light = 0.27 + 0.22 * body + 0.10 * crest + 0.77 * flow - 0.11 * lift;
	} else {
		body = smoothstep(-0.20, 0.27, flow + 0.12 * crest);
		light = 0.28 + 0.22 * body + 0.68 * flow;
	}
	float alpha = envelope * body * (0.36 + 0.33 * crest);
	ALBEDO = fire_radiance(light * (0.70 + 0.30 * envelope));
	ALPHA = alpha;
}
