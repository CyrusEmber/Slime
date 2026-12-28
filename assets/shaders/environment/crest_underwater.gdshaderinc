#include "res://assets/shaders/environment/crest_waterline.gdshaderinc"

// Crest UnderwaterShared.hlsl and VolumeLighting.hlsl. Both passes sample the
// optical coefficients at the viewer. Displacement and shadow use the coarser slice.
uniform float _Crest_SunBoost;
uniform float _Crest_ExtinctionMultiplier;
uniform float _Crest_OutScatteringFactor;
uniform float _Crest_OutScatteringExtinctionFactor;
uniform float _Crest_DataSliceOffset;
uniform float crest_extinction_length;
uniform float crest_environment_weight = 0.0;
uniform float crest_soft_shadow_factor = 1.0;
uniform vec3 crest_underwater_ambient;
uniform float shaft_strength = 0.0;

struct WaterFog {
	vec3 light;
	vec3 opacity;
	vec3 outscatter;
};

vec3 volume_opacity(vec3 extinction, float distance_in_water) {
	return 1.0 - exp(-extinction * max(0.0, distance_in_water));
}

vec3 volume_light(vec3 extinction, vec3 scattering, float shadow, vec3 view, vec3 sun, float boost) {
	float g = _Crest_Anisotropy;
	float k = 1.5 * g - 0.5 * g * g * g;
	float f = 1.0 + k * dot(sun, view);
	float phase = (1.0 - k * k) / (4.0 * PI * f * f);
	float ambient = 1.0 - shadow * sat(min(extinction.x, min(extinction.y, extinction.z)) * _Crest_ShadowsAffectsAmbientFactor * crest_soft_shadow_factor);
	vec3 light = crest_underwater_ambient * ambient * _Crest_AmbientTerm;
	light += sun_radiance * (1.0 + boost) * phase * (1.0 - shadow) * _Crest_DirectTerm;
	return light * clamp(scattering / max(extinction, vec3(0.00001)), vec3(0.0), vec3(1.0));
}

vec3 volume_cascade(float lod) {
	float slice = clamp(max(lod, _Crest_DataSliceOffset), 0.0, crest_last_pair);
	return vec3(slice, 0.0, crest_base_scale * exp2(slice));
}

// Three soft shafts projected onto the surface along the refracted sunlight.
// Integrate a Gaussian cross section along the visible segment. The smooth
// endpoints approximate the Gaussian integral at the eye and the receiver.
vec3 sun_shafts(vec3 eye, vec3 ray, float level, vec3 extinction, vec3 scatter, float shadow) {
	if (shaft_strength <= 0.0 || sun_direction.y <= 0.0 || eye.y >= level) { return vec3(0.0); }
	vec3 light_dir = -refract(-sun_direction, vec3(0.0, 1.0, 0.0), 1.0 / 1.33);
	vec2 slope = light_dir.xz / max(light_dir.y, 0.001);
	vec2 along = length(sun_direction.xz) > 0.001 ? normalize(sun_direction.xz) : vec2(1.0, 0.0);
	vec2 across = vec2(-along.y, along.x);
	float depth = level - eye.y;
	float reach = min(length(ray), 12.0);
	vec3 view = ray / max(length(ray), 0.0001);
	vec2 origin = eye.xz + (water_level - eye.y) * slope;
	vec2 travel = view.xz - view.y * slope;
	vec2 footprint = origin + travel * min(2.5, reach * 0.5);
	vec3 wave = sample_lod(crest_displacement, footprint, cascade(footprint)).xyz;
	float bend = dot(wave.y * slope - wave.xz, across) * 0.35;
	// Let the lobes drift independently as waves pass through the sunlight.
	vec3 phase = dot(origin, across) * vec3(0.67, 0.47, 0.58)
			+ crest_time * vec3(0.31, -0.39, 0.25);
	vec3 width = vec3(0.15, 0.24, 0.17);
	vec3 spread = vec3(0.46, 0.61, 0.43);
	vec3 x = (vec3(-1.29, -0.14, 1.12) + 0.14 * sin(phase) - bend) / width;
	vec3 z = vec3(2.55, 2.35, 2.72) / spread;
	vec3 dx = dot(travel, across) / width;
	vec3 dz = dot(travel, along) / spread;
	vec3 speed = sqrt(dx * dx + dz * dz + vec3(0.0001));
	vec3 center = (x * dx + z * dz) / speed;
	vec3 offset = (x * dz - z * dx) / speed;
	vec3 segment = smoothstep(vec3(-2.0), vec3(2.0), reach * speed - center)
			- smoothstep(vec3(-2.0), vec3(2.0), -center);
	vec3 t = clamp(center / speed, vec3(0.0), vec3(reach));
	vec3 attenuation = 0.28 * t + 0.36 * max(vec3(0.0), depth - t * view.y);
	vec3 beams = exp(-0.5 * offset * offset - attenuation) * segment / speed;
	float facing = sat(dot(view, light_dir));
	float light = dot(beams, vec3(0.92, 1.0, 0.86)) * (0.11 + facing * facing);
	return 70.0 * sun_radiance * scatter * exp(-extinction * depth * 0.4)
			* (shaft_strength * light * smoothstep(0.0, 0.6, depth) * (1.0 - shadow) * _Crest_DirectTerm);
}

WaterFog water_fog(vec3 eye, vec3 receiver, float eye_depth, float lod) {
#ifdef ISLAND_UNIFORM_FIELDS
	vec3 scatter = texelFetch(crest_scattering, ivec3(0), 0).rgb * _Crest_ExtinctionMultiplier;
	vec3 extinction = texelFetch(crest_absorption, ivec3(0), 0).rgb * _Crest_ExtinctionMultiplier + scatter;
	float shadow = 0.0;
#else
	vec3 c = vec3(lod, 0.0, crest_base_scale * exp2(lod));
	vec3 scatter = sample_lod(crest_scattering, eye.xz, c).rgb * _Crest_ExtinctionMultiplier;
	vec3 extinction = sample_lod(crest_absorption, eye.xz, c).rgb * _Crest_ExtinctionMultiplier + scatter;
	float shadow = sample_lod(crest_absorption, eye.xz, volume_cascade(lod)).a;
#endif
	vec3 coarse = volume_cascade(lod);
	// The publisher already adds the level offset to displacement.y.
	float level = water_level + sample_lod(crest_displacement, eye.xz, coarse).y;
	// UnderwaterRenderer.cs uses the current material, independent of local LOD colours.
	float limit = crest_extinction_length * _Crest_OutScatteringExtinctionFactor;
	vec3 ray = receiver - eye;
	vec3 direction = ray / max(0.00001, length(ray));
	float depth = max(0.0, level - eye.y - direction.y * min(limit, length(ray)));
	WaterFog fog;
	fog.outscatter = exp(-extinction * depth * _Crest_OutScatteringFactor);
	fog.outscatter = mix(fog.outscatter, vec3(1.0), crest_environment_weight);
	fog.light = volume_light(extinction, scatter, shadow, -direction, sun_direction, _Crest_SunBoost) * fog.outscatter;
	fog.opacity = volume_opacity(extinction, eye_depth);
	fog.light += sun_shafts(eye, ray, level, extinction, scatter, shadow);
	return fog;
}
