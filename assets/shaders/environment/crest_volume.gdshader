shader_type spatial;
render_mode ambient_light_disabled, specular_disabled, fog_disabled, cull_disabled, depth_draw_never, depth_test_disabled;
#include "res://assets/shaders/environment/crest_cascade.gdshaderinc"

uniform sampler2D scene_color : hint_screen_texture, filter_linear;
uniform sampler2D scene_depth : hint_depth_texture, filter_nearest;
uniform sampler2DArray crest_displacement : filter_linear, repeat_disable;
uniform sampler2DArray crest_absorption : filter_linear, repeat_disable;
uniform sampler2DArray crest_scattering : filter_linear, repeat_disable;
uniform float water_level;
uniform sampler2DArray crest_albedo : filter_linear, repeat_disable;
uniform bool meniscus_pass;
uniform float covered_sky_slope = 0.0;
uniform bool _Crest_DitheringEnabled;
uniform float _Crest_DitheringIntensity;
uniform float _Crest_Radius;
uniform float _Crest_RefractionStrength;
uniform bool _Crest_RefractionEnabled;
uniform bool _Crest_LightingEnabled;
uniform vec3 sun_direction;
uniform vec3 sun_radiance;
uniform sampler2D bed_height : filter_linear, repeat_disable;
uniform float water_extent;
uniform vec2 crest_bed_center = vec2(0.0);
varying vec3 caustic_delta;
uniform float _Crest_Anisotropy;
uniform float _Crest_AmbientTerm;
uniform float _Crest_DirectTerm;
uniform float _Crest_ShadowsAffectsAmbientFactor;

uniform sampler2DArray crest_flow : filter_linear, repeat_disable;
#include "res://assets/shaders/environment/crest_caustics.gdshaderinc"

#include "res://assets/shaders/environment/crest_underwater.gdshaderinc"
#include "res://assets/shaders/environment/optical_layers.gdshaderinc"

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
	float surface = line_height(p);
	float height = near_world.y - surface;
	float radius = _Crest_Radius * (_Crest_RefractionEnabled ? 4.0 : 2.0);
	if (height < 0.0) { radius = max(0.002, radius * 0.25); }
	bool immersed = crest_underwater_enabled && height <= 0.0;
	if (meniscus_pass ? abs(height) > radius : (!immersed && optical_count == 0)) { discard; }
	// Leave the meniscus and every depth receiver (including gel) intact.
	vec3 ray = near_world - CAMERA_POSITION_WORLD;
	bool covered = covered_sky_slope > 0.0 && height < -radius &&
			ray.y > covered_sky_slope * length(ray) && textureLod(scene_depth, SCREEN_UV, 0.0).r == 0.0;
	if (covered && crest_view_depth > 2.0) { discard; }
	if (!covered && sample_lod(crest_albedo, p, c).a < -0.5) { discard; }
	caustic_delta = vec3(0.0);
	ALBEDO = vec3(1.0);
	ALPHA = 1.0;
	OpticalRay path = optical_ray(SCREEN_UV);
	if (!meniscus_pass && !covered) {
		trace_optics(path, -near_view.z/near_view.w, 1e6, immersed, PROJECTION_MATRIX, INV_PROJECTION_MATRIX, VIEWPORT_SIZE);
	}
	if (covered) {
		// A shallow wave can leave isolated MSAA samples uncovered. Keep
		// the far-water scattering colour there instead of exposing raw sky.
		vec3 scatter = texelFetch(crest_scattering, ivec3(0), 0).rgb * _Crest_ExtinctionMultiplier;
		vec3 extinction = texelFetch(crest_absorption, ivec3(0), 0).rgb * _Crest_ExtinctionMultiplier + scatter;
		EMISSION = volume_light(extinction, scatter, 0.0, -normalize(ray), sun_direction, _Crest_SunBoost);
	} else if (!meniscus_pass && !immersed) {
		if (all(equal(path.uv, SCREEN_UV)) && all(equal(path.light, vec3(0.0)))) { discard; }
		EMISSION = path.light + path.weight * textureLod(scene_color, path.uv, 0.0).rgb;
	} else if (!meniscus_pass) {
		float z = textureLod(scene_depth, path.uv, 0.0).r;
		vec4 pos = INV_PROJECTION_MATRIX * vec4(path.uv * 2.0 - 1.0, z, 1.0);
		vec3 receiver = pos.xyz / max(pos.w, 0.00001);
		vec3 target = (INV_VIEW_MATRIX * vec4(receiver, 1.0)).xyz;
		float distance_in_water = -receiver.z + near_view.z / near_view.w;
		WaterFog fog = water_fog(CAMERA_POSITION_WORLD, target, distance_in_water, 0.0);
		// Graph/IntegrateWaterVolume disables this on the water surface.
		if (_Crest_DitheringEnabled) {
			float seed = dot(floor(FRAGCOORD.xy), vec2(171.0, 231.0));
			fog.light += (fract(vec3(seed) / vec3(103.0, 71.0, 97.0)) - 0.5) * (_Crest_DitheringIntensity / 255.0);
		}
		vec3 scene = (path.weight * textureLod(scene_color, path.uv, 0.0).rgb) * fog.outscatter;
		EMISSION = mix(scene, fog.light, fog.opacity) + path.light;
		// Evaluate the directional shadow at the opaque receiver, not the near plane.
		LIGHT_VERTEX = receiver;
		if (_Crest_CausticsEnabled && z > 0.0) {
			vec3 slice = cascade(target.xz);
			slice.y = 0.0;
			vec2 flow = sample_lod(crest_flow, target.xz, slice).xy;
			float level = water_level + sample_lod(crest_displacement, target.xz, slice).y;
			vec3 pattern = flowing_caustics(target, level, -receiver.z, 1.0, flow, true);
			caustic_delta = scene * (pattern - 1.0) * (1.0 - fog.opacity);
		}
	} else {
		float falloff = 1.0 - smoothstep(0.0, radius, abs(height));
		vec3 line = vec3(0.0);
		if (_Crest_LightingEnabled) {
			vec2 eye = CAMERA_POSITION_WORLD.xz;
			vec3 slice = vec3(0.0, 0.0, crest_base_scale);
			vec3 scatter = sample_lod(crest_scattering, eye, slice).rgb;
			vec3 extinction = sample_lod(crest_absorption, eye, slice).rgb + scatter;
			float shadow = sample_lod(crest_absorption, eye, volume_cascade(0.0)).a;
			float opacity = 1.0;
			if (!_Crest_RefractionEnabled && water_extent > 0.0) {
				float bed = textureLod(bed_height, (eye - crest_bed_center) / water_extent + 0.5, 0.0).r;
				opacity = volume_opacity(extinction, (water_level - bed) * 0.25).r;
			}
			vec3 view = normalize(CAMERA_POSITION_WORLD - near_world);
			line = volume_light(extinction, scatter, shadow, mix(vec3(0,1,0), view, opacity),
					mix(vec3(0,-1,0), sun_direction, opacity), _Crest_SunBoost);
		}
		if (_Crest_RefractionEnabled) {
			// Data.hlsl SampleWaterLineNormal uses the same height lookup as the mask.
			float dx = crest_line_texel;
			float east = line_height(p + vec2(dx, 0.0));
			float north = line_height(p + vec2(0.0, dx));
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
		EMISSION = line;
		ALPHA = falloff;
	}
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += caustic_delta * ATTENUATION;
	}
}
