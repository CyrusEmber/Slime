shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never, depth_test_disabled;
#include "res://assets/shaders/environment/crest_cascade.gdshaderinc"

uniform sampler2D scene_color : hint_screen_texture, filter_linear;
uniform sampler2D scene_depth : hint_depth_texture, filter_nearest;
uniform sampler2DArray crest_displacement : filter_linear, repeat_disable;
uniform sampler2DArray crest_absorption : filter_linear, repeat_disable;
uniform sampler2DArray crest_scattering : filter_linear, repeat_disable;
uniform float water_level;
uniform sampler2DArray crest_albedo : filter_linear, repeat_disable;
uniform bool meniscus_pass;
uniform float _Crest_Radius;
uniform float _Crest_RefractionStrength;
uniform bool _Crest_RefractionEnabled;
uniform bool _Crest_LightingEnabled;
uniform vec3 sun_direction;
uniform vec3 sun_radiance;
uniform vec3 ambient_radiance;
uniform float _Crest_SunBoost;
uniform float _Crest_Anisotropy;
uniform float _Crest_AmbientTerm;
uniform float _Crest_DirectTerm;
uniform float _Crest_ExtinctionMultiplier;
uniform float _Crest_OutScatteringFactor;
uniform float _Crest_ShadowsAffectsAmbientFactor;

uniform sampler2DArray crest_flow : filter_linear, repeat_disable;
uniform float _Crest_OutScatteringExtinctionFactor;
#include "res://assets/shaders/environment/crest_caustics.gdshaderinc"

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

// UnderwaterShared.hlsl. Sample optical data at the viewer.
void fragment() {
	// Meniscus.hlsl evaluates the displaced line at the near plane for each pixel.
	vec4 near_view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, 1.0, 1.0);
	vec3 near_world = (INV_VIEW_MATRIX * vec4(near_view.xyz / near_view.w, 1.0)).xyz;
	vec2 p = near_world.xz;
	vec3 c = cascade(p);
	vec3 boundary = water_boundary(crest_displacement, p, water_level);
	vec2 origin = boundary.xz;
	float surface = boundary.y;
	float height = near_world.y - surface;
	float radius = _Crest_Radius * (_Crest_RefractionEnabled ? 4.0 : 2.0);
	if (height < 0.0) { radius = max(0.002, radius * 0.25); }
	if (meniscus_pass ? abs(height) >= radius : height >= 0.0) { discard; }
	if (water_coverage(p) < 0.5 || sample_lod(crest_albedo, origin, c).a < -0.5) { discard; }
	p = CAMERA_POSITION_WORLD.xz;
	c = cascade(p);
	vec4 absorption = sample_lod(crest_absorption, p, c);
	vec3 scatter = sample_lod(crest_scattering, p, c).rgb * _Crest_ExtinctionMultiplier;
	vec3 extinction = absorption.rgb * _Crest_ExtinctionMultiplier + scatter;
	float z = textureLod(scene_depth, SCREEN_UV, 0.0).r;
	vec4 pos = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	vec3 ray = mat3(INV_VIEW_MATRIX) * pos.xyz / max(0.00001, pos.w);
	float minimum_density = max(0.0001, min(extinction.x, min(extinction.y, extinction.z)));
	float limit = -log(0.000001) / minimum_density * _Crest_OutScatteringExtinctionFactor;
	float wet_distance = length(ray);
	if (ray.y > 0.0001) {
		wet_distance *= sat((surface - CAMERA_POSITION_WORLD.y) / ray.y);
	}
	float d = max(0.0, surface - CAMERA_POSITION_WORLD.y - ray.y * sat(min(limit, wet_distance) / max(0.00001, length(ray))));
	vec3 outscatter = exp(-extinction * d * _Crest_OutScatteringFactor);
	float g = _Crest_Anisotropy;
	float k = 1.5 * g - 0.5 * g * g * g;
	float f = 1.0 + k * dot(sun_direction, -normalize(ray));
	float phase = (1.0 - k * k) / (4.0 * PI * f * f);
	float ambient = 1.0 - absorption.a * sat(min(extinction.x, min(extinction.y, extinction.z)) * _Crest_ShadowsAffectsAmbientFactor);
	vec3 light = ambient_radiance * ambient * _Crest_AmbientTerm;
	light += sun_radiance * (1.0 + _Crest_SunBoost) * phase * (1.0 - absorption.a) * _Crest_DirectTerm;
	light *= clamp(scatter / max(extinction, vec3(0.00001)), vec3(0.0), vec3(1.0));
	vec3 opacity = 1.0 - exp(-extinction * wet_distance);
	vec3 scene = textureLod(scene_color, SCREEN_UV, 0.0).rgb;
	if (_Crest_CausticsEnabled && z > 0.0 && !meniscus_pass) {
		vec3 target = CAMERA_POSITION_WORLD + ray;
		vec3 slice = cascade(target.xz);
		vec2 flow = sample_lod(crest_flow, target.xz, slice).xy;
		float level = water_boundary(crest_displacement, target.xz, water_level).y;
		float shadow = sample_lod(crest_scattering, target.xz, slice).a;
		scene *= flowing_caustics(target, level, -pos.z / max(pos.w, 0.00001), 1.0 - shadow, flow, true);
	}
	ALBEDO = mix(scene, light, opacity) * outscatter;
	ALPHA = 1.0;
	if (meniscus_pass) {
		float falloff = 1.0 - smoothstep(0.0, radius, abs(height));
		vec3 line = _Crest_LightingEnabled ? light : vec3(0.0);
		if (_Crest_RefractionEnabled) {
			// Data.hlsl SampleWaterLineNormal uses the same height lookup as the mask.
			float dx = 4.0 * crest_base_scale / float(textureSize(crest_displacement, 0).x);
			float east = water_boundary(crest_displacement, near_world.xz + vec2(dx, 0.0), water_level).y;
			float north = water_boundary(crest_displacement, near_world.xz + vec2(0.0, dx), water_level).y;
			vec3 n = normalize(vec3(east - surface, dx, north - surface));
			vec4 projected = PROJECTION_MATRIX * VIEW_MATRIX * vec4(near_world + 0.01 * n, 1.0);
			vec2 offset = projected.xy / max(0.00001, projected.w) - (SCREEN_UV * 2.0 - 1.0);
			vec2 dir = offset / max(length(offset), 0.00001);
			dir.x *= VIEWPORT_SIZE.y / VIEWPORT_SIZE.x;
			vec2 uv = clamp(SCREEN_UV - dir * falloff * _Crest_RefractionStrength, vec2(0.0), vec2(1.0));
			vec3 refracted = textureLod(scene_color, uv, 0.0).rgb;
			refracted = mix(refracted, textureLod(scene_color, SCREEN_UV, 0.0).rgb, sat(height * 5.0 / max(radius, 0.000001)));
			line = mix(line, refracted, 0.5);
		}
		ALBEDO = line;
		ALPHA = falloff;
	}
}
