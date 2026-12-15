uniform sampler2D crest_waterline : filter_linear, repeat_disable;
uniform vec2 crest_line_center;
uniform float crest_line_texel;

float line_height(vec2 at) {
	vec2 uv = (at - crest_line_center) / (vec2(textureSize(crest_waterline, 0)) * crest_line_texel) + 0.5;
	return water_level + textureLod(crest_waterline, uv, 0.0).r;
}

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

WaterFog water_fog(vec3 eye, vec3 receiver, float eye_depth, float lod) {
	vec3 c = vec3(lod, 0.0, crest_base_scale * exp2(lod));
	vec3 scatter = sample_lod(crest_scattering, eye.xz, c).rgb * _Crest_ExtinctionMultiplier;
	vec3 extinction = sample_lod(crest_absorption, eye.xz, c).rgb * _Crest_ExtinctionMultiplier + scatter;
	vec3 coarse = volume_cascade(lod);
	float shadow = sample_lod(crest_absorption, eye.xz, coarse).a;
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
	return fog;
}
