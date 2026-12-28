shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx;
#include "res://assets/shaders/render/cloud_shadow.gdshaderinc"

// Unity Water.shadergraph properties are populated at runtime from the package.
uniform bool air_active;
uniform bool outer_active;
uniform mat3 outer_axes;
uniform sampler2D outer_sky : filter_linear, repeat_disable;

vec2 outer_uv(vec3 ray) {
	vec3 local_ray = outer_axes * ray;
	float side = length(local_ray.xy);
	float axis = -local_ray.z;
	float edge = atan(0.5 * sqrt(3.0));
	float scale = side <= 0.5 * sqrt(3.0) * axis ? 1.0 / (sqrt(3.0) * axis) :
			(0.5 + 0.5 * (atan(side, axis) - edge) / (PI - edge)) / max(side, 0.000001);
	return vec2(0.5) + local_ray.xy * vec2(0.5,-0.5) * scale;
}
uniform sampler2D air_color : filter_linear, repeat_disable;
uniform vec4 fire_foam = vec4(0.0); // Centre XZ, body radius, contact heat.
uniform sampler2DArray crest_foam_map : filter_linear, repeat_disable;
uniform sampler2DArray crest_absorption : filter_linear, repeat_disable;
uniform sampler2DArray crest_scattering : filter_linear, repeat_disable;
uniform sampler2DArray crest_flow : filter_linear, repeat_disable;
uniform sampler2DArray crest_albedo : filter_linear, repeat_disable;
uniform sampler2D crest_foam_pattern : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool _Crest_ApplyDisplacementNormals = true;
uniform float _Crest_MinimumReflectionDirectionY;
uniform bool _Crest_ShorelineFoam;
uniform bool _Crest_ShorelineFoamBlend;
uniform float _Crest_ShorelineFoamMaxDepth;
uniform float _Crest_ShorelineFoamStrength;
uniform bool _Crest_PlanarReflectionsApplySmoothness;
uniform float _Crest_PlanarReflectionsRoughness;
uniform bool _Crest_NormalMapEnabled;
uniform float _Crest_NormalMapScrollSpeed;
uniform float _Crest_NormalMapStrength;
uniform float _Crest_NormalMapScale;
uniform bool _Crest_NormalMapTurbulenceEnabled;
uniform float _Crest_NormalMapTurbulenceCoverage;
uniform float _Crest_NormalMapTurbulenceStrength;
uniform sampler2D bed_height : filter_linear, repeat_disable;
uniform sampler2D scene_color : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D scene_depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform float water_extent;
uniform vec2 crest_bed_center = vec2(0.0);
uniform float crest_far_normals;
uniform float crest_normal_far_distance = 80.0;
uniform float _Crest_Fresnel;
uniform float _Crest_RefractiveIndexOfWater;
uniform float _Crest_TotalInternalReflectionIntensity;
uniform float _Crest_NormalsStrengthOverall;
uniform float _Crest_Smoothness;
uniform float _Crest_SmoothnessFar;
uniform float _Crest_SmoothnessFarDistance;
uniform float _Crest_SmoothnessFalloff;
uniform float _Crest_Anisotropy;
uniform float _Crest_AmbientTerm;
uniform float _Crest_DirectTerm;
uniform bool _Crest_SSSEnabled;
uniform float _Crest_SSSPinchMinimum;
uniform float _Crest_SSSPinchMaximum;
uniform float _Crest_SSSPinchFalloff;
uniform float _Crest_SSSDirectionalFalloff;
uniform float _Crest_SSSIntensity;
uniform float _Crest_ShadowsAffectsAmbientFactor;
uniform float _Crest_Specular;
uniform float _Crest_RefractionStrength;
uniform bool _Crest_ApplyFresnelToVolumeLighting;
uniform bool _Crest_FoamEnabled;
uniform float _Crest_FoamScale;
uniform float _Crest_FoamScrollSpeed;
uniform float _Crest_FoamFeather;
uniform float _Crest_FoamSmoothness;
uniform float _Crest_FoamNormalStrength;
uniform float _Crest_Occlusion;
uniform float _Crest_OcclusionUnderwater;
uniform bool _Crest_AlbedoEnabled;
uniform bool _Crest_AlbedoIgnoreFoam;
uniform bool _Crest_ShadowsEnabled;
uniform bool crest_shadow_lod = false;
uniform float _Crest_FoamIntensityAlbedo;
uniform bool _Crest_FoamBioluminescenceEnabled;
uniform bool _Crest_FoamBioluminescenceSparklesEnabled;
uniform bool _Crest_FoamBioluminescenceSeaLevelOnly;
uniform float _Crest_FoamBioluminescenceMaximumDepth;
uniform vec3 _Crest_FoamBioluminescenceColor;
uniform float _Crest_FoamBioluminescenceIntensity;
uniform float _Crest_FoamBioluminescenceGlowCoverage;
uniform float _Crest_FoamBioluminescenceGlowIntensity;
uniform float _Crest_FoamBioluminescenceSparklesCoverage;
uniform float _Crest_FoamBioluminescenceSparklesIntensity;

uniform vec3 sun_direction;
uniform vec3 sun_radiance;

#include "res://assets/shaders/environment/crest_cascade.gdshaderinc"
#include "res://assets/shaders/environment/weather_shelter.gdshaderinc"
uniform float rain_history[48];
uniform int rain_tick;
uniform bool rain_tail = false;
uniform vec2 inland_wind;
uniform vec2 inland_travel;
uniform vec3 river_reach;

// Each cell gets one candidate per cycle. Its birth sample survives later weather edits.
vec2 rain_normal(vec2 p, float scale) {
	vec2 grid = p * scale;
	vec3 random = impact_seed(floor(grid));
	int age = (rain_tick + int(floor(48.0 * random.z))) % 48;
	int birth = rain_tick - age;
	if (birth < 0) { return vec2(0.0); }
	float intensity = rain_history[birth % 48];
	vec3 impact = impact_seed(floor(grid) + float(birth / 48) * 3.41);
	if (intensity <= impact.z) { return vec2(0.0); }
	vec2 center = floor(grid) + mix(vec2(0.33), vec2(0.67), impact.xy);
	if (open_sky(vec3(center.x / scale, weather_precipitation.w, center.y / scale)) < 0.5) { return vec2(0.0); }
	vec2 delta = grid - center;
	float r = length(delta);
	float t = float(age) / 48.0;
	float x = r - 0.032 - 0.30 * sqrt(t);
	float edge = x * exp(-x*x*1050.0) * 44.0;
	float trail = (x + 0.058) * exp(-pow(abs(x + 0.058), 2.0)*1350.0) * 17.0;
	return delta / max(r, 0.002) * (edge + trail) * (1.0 - t) * (1.0 - t);
}

uniform sampler2D reflection_color : filter_linear, repeat_disable;
uniform bool reflection_active = false;
uniform float reflection_overscan;
uniform float _Crest_PlanarReflectionsIntensity;
uniform float _Crest_PlanarReflectionsDistortion;

#include "res://assets/shaders/environment/crest_caustics.gdshaderinc"


uniform sampler2DArray crest_displacement : filter_linear, repeat_disable;
uniform float crest_mesh_density;
uniform sampler2D shallow_state : filter_linear, repeat_disable;
uniform sampler2DArray swash_scroll : filter_linear, repeat_disable;
uniform float shallow_width = 0.0;
uniform vec2 shallow_center = vec2(0.0);
uniform float shallow_shore_share = 0.0;
uniform vec3 shallow_reach = vec3(0.0);
uniform vec4 crest_lake = vec4(0.0);
uniform float crest_lod_black_point;
uniform float water_level;
varying vec3 level_normal;
varying vec3 mesh_cascade;
varying vec2 rest_xz;
varying vec2 surface_flow;
varying vec4 swash_offsets;
varying vec2 swash_blend;
varying vec3 displaced;

#include "res://assets/shaders/environment/crest_geometry.gdshaderinc"
void vertex() {
	vec2 origin;
	vec3 tile, up;
	displaced = displace_vertex(VERTEX.xz, UV, UV2.x, CAMERA_POSITION_WORLD.xz, origin, tile, up);
	rest_xz = origin;
	// Crest Surface/Vertex.hlsl samples Flow at the undisplaced vertex on slice0.
	surface_flow = sample_lod(crest_flow, origin, vec3(tile.x, 0.0, tile.z)).xy;
	swash_offsets = vec4(0.0);
	swash_blend = vec2(0.0);
	if (shallow_width > 0.0 && shallow_center != vec2(0.0)) {
		vec2 uv = (origin - shallow_center) / shallow_width;
		float edge = max(abs(uv.x), abs(uv.y));
		if (edge < 0.5) {
			vec4 a = textureLod(swash_scroll, vec3(uv + 0.5, 0.0), 0.0);
			vec4 b = textureLod(swash_scroll, vec3(uv + 0.5, 1.0), 0.0);
			swash_offsets = vec4(a.xz, b.gb);
			swash_blend = vec2(smoothstep(0.0, 0.75, a.w) * (1.0 - smoothstep(0.45, 0.5, edge)), b.a);
		}
	}
	mesh_cascade = tile;
	level_normal = up;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(displaced, 1.0)).xyz;
}

#include "res://assets/shaders/environment/crest_underwater.gdshaderinc"
#include "res://assets/shaders/environment/optical_layers.gdshaderinc"
// Forward+ blends FOG after all light sources. Keep the island's depth fog
// inside Crest's water integration (IntegrateWaterVolume.hlsl, URP).
uniform vec4 crest_air_depth;
uniform vec3 crest_air_color;
varying vec3 direct_specular;
uniform float _Crest_DirectTermAdditional = 1.0;
uniform float _Crest_AdditionalLightsBlend = 1.0;
varying vec3 additional_volume;
varying vec3 volume_normal;
varying vec3 primary_direction;


// Mirror shallowCoverage in crest_fields for shoreline foam beyond the last cascade.
float shallow_coverage(vec2 at) {
	float coverage = 0.0;
	if (shallow_width > 0.0) {
		vec2 uv = (at - shallow_center) / shallow_width;
		float margin = 1.0 - smoothstep(0.45, 0.5, max(abs(uv.x), abs(uv.y)));
		coverage = smoothstep(0.0, 0.75, margin * textureLod(shallow_state, uv + 0.5, 0.0).w);
	}
	vec2 d = abs(at - shallow_reach.xy);
	float edge = 0.5 * shallow_reach.z - 2.0 - max(d.x, d.y);
	return max(coverage, smoothstep(0.0, 2.0, edge));
}

float reflectance(float cosine, float ior) {
	float r = (1.0 - ior) / (1.0 + ior);
	return r * r + (1.0 - r * r) * pow(max(0.0, 1.0 - cosine), _Crest_Fresnel);
}

vec2 fresnel_pair(float cosine, bool underwater) {
	float ior = _Crest_RefractiveIndexOfWater;
	float reflection = reflectance(cosine, underwater ? ior : 1.33);
	if (!underwater) { return vec2(1.0 - reflection, reflection); }
	float incident = sqrt(max(0.0, 1.0 - ior * ior * (1.0 - cosine * cosine)));
	// Beyond the critical angle no ray reaches the airborne scene.
	if (incident <= 0.0) { return vec2(0.0, 1.0); }
	float limit = _Crest_TotalInternalReflectionIntensity;
	return vec2(max(1.0 - reflectance(incident, ior), 1.0 - limit), min(reflection, limit));
}

vec2 white_foam(vec3 c, float foam, vec2 position) {
	vec2 uv = (position + crest_time * _Crest_FoamScrollSpeed / 32.0) / (_Crest_FoamScale * c.z * 0.1);
	vec2 pattern = texture(crest_foam_pattern, uv).rg;
	if (c.y > 0.0) {
		pattern = mix(pattern, texture(crest_foam_pattern, uv * 0.5).rg, c.y * (c.x > crest_last_pair ? crest_far_normals : 1.0));
	}
	float black = sat(1.0 - foam);
	return smoothstep(vec2(black), vec2(black + _Crest_FoamFeather), pattern);
}

vec2 foam_gradient(vec3 c, float density, vec2 pos, float base, float step_size) {
	vec2 dd = vec2(step_size, 0.0);
	vec2 neighbors = vec2(white_foam(c, density, pos + dd).x, white_foam(c, density, pos + dd.yx).x);
	return 0.01 * _Crest_FoamNormalStrength * (neighbors - base) / step_size;
}

vec3 foam_emission(float density, vec2 mask, float depth, float level) {
	float weight = 1.0 - sat(depth / max(_Crest_FoamBioluminescenceMaximumDepth, 0.00001));
	float glow = mask.x * _Crest_FoamBioluminescenceIntensity;
	glow += sat(density + _Crest_FoamBioluminescenceGlowCoverage - 1.0) * _Crest_FoamBioluminescenceGlowIntensity;
	if (_Crest_FoamBioluminescenceSparklesEnabled) {
		glow += mask.y * sat(density + _Crest_FoamBioluminescenceSparklesCoverage - 1.0) * _Crest_FoamBioluminescenceSparklesIntensity;
	}
	if (_Crest_FoamBioluminescenceSeaLevelOnly) { weight *= sat(1.0 - abs(level)); }
	return _Crest_FoamBioluminescenceColor * glow * weight;
}

// SurfaceRenderer.Update and Normal.hlsl
vec2 normal_pair(vec2 p, float scale) {
	float texel = scale * 4.0 / float(textureSize(crest_displacement, 0).x);
	float travel = pow(log(1.0 + 2.0 * texel) * 1.875, 1.4) * crest_time * _Crest_NormalMapScrollSpeed;
	float width = _Crest_NormalMapScale * scale * 0.1;
	vec2 first = texture(crest_normals_pattern, (p + vec2(0.94, 0.34) * travel) / width).rg;
	vec2 second = texture(crest_normals_pattern, (p + vec2(-0.85, -0.53) * travel) / width).rg;
	return (first + second) * 2.0 - 2.0;
}

void fragment() {
	// Surface/Facing.hlsl uses the same water mask as the volume near the waterline.
	vec4 near_view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, 1.0, 1.0);
#ifdef ISLAND_SUBMERGED
	// The host selects this variant only below the waterline mask's deep cutoff.
	bool underwater = true;
#else
#ifdef ISLAND_ABOVE_WATER
	bool underwater = false;
#else
	bool underwater = crest_submerged(near_view, INV_VIEW_MATRIX);
#endif
#endif
	vec3 c = mesh_cascade;
	c.x = round(c.x);
	float lake = crest_lake.z > 0.0 ? 1.0 - smoothstep(1.0, 1.2,
			length((rest_xz - crest_lake.xy) / crest_lake.zw)) : 0.0;
#ifdef ISLAND_UNIFORM_FIELDS
	vec4 paint = vec4(0.0);
#else
	vec4 paint = sample_lod(crest_albedo, rest_xz, c);
	if (paint.a < -0.5) { discard; }
#endif
	vec3 detail = vec3(0.0, 0.0, 1.0);
	if (_Crest_ApplyDisplacementNormals) {
		detail = wave_normal(rest_xz, c.x, c.z);
		if (c.x > crest_last_pair) {
			detail = mix(detail, vec3(0.0, 0.0, 1.0), c.y);
		} else if (c.y > 0.0) {
			detail = mix(detail, wave_normal(rest_xz, c.x + 1.0, 2.0 * c.z), c.y);
		}
	}
	float density = _Crest_FoamEnabled ? sample_lod(crest_foam_map, rest_xz, c).r : 0.0;
	// FlowLod and Flow.hlsl use two staggered one-second cycles.
	vec2 flow = surface_flow;
	// With no current, both phases address the same water. Keep the dual
	// samples across flow boundaries where their texture footprints differ.
	bool still = all(equal(abs(flow) + fwidth(flow), vec2(0.0))) && swash_blend.x == 0.0;
	vec2 flow_phase = fract(vec2(crest_time, crest_time + 0.5));
	float weight0 = 1.0 - abs(2.0 * flow_phase.x - 1.0);
	weight0 = mix(weight0, swash_blend.y, swash_blend.x);
	vec2 first = rest_xz - mix(flow * flow_phase.x, swash_offsets.xy, swash_blend.x);
	vec2 second = rest_xz - mix(flow * flow_phase.y, swash_offsets.zw, swash_blend.x);
	float normal_alpha = c.y * (c.x > crest_last_pair ? crest_far_normals : 1.0);
#ifdef ISLAND_UNIFORM_FIELDS
	// Without local colour fields or shadows the publisher fills every slice
	// with the same half-precision material coefficients.
	vec4 a = texelFetch(crest_absorption, ivec3(0), 0);
	vec4 s = texelFetch(crest_scattering, ivec3(0), 0);
#else
	vec4 a = sample_lod(crest_absorption, rest_xz, c);
	vec4 s = sample_lod(crest_scattering, rest_xz, c);
	// Fragment.hlsl uses world XZ for shadows and undisplaced XZ for optical fields.
	if (crest_shadow_lod && _Crest_ShadowsEnabled) {
		a.a = sample_lod(crest_absorption, displaced.xz, c).a;
		s.a = sample_lod(crest_scattering, displaced.xz, c).a;
	} else {
		a.a = 0.0;
		s.a = 0.0;
	}
#endif
	a.a = 1.0 - (1.0 - a.a) * cloud_transmission(displaced);
	vec3 n = level_normal;
	n.xz += detail.xy;
	if (_Crest_NormalMapEnabled) {
		vec2 p0 = first + flow * (0.5 * (1.0 - swash_blend.x));
		vec2 p1 = second + flow * (0.5 * (1.0 - swash_blend.x));
		vec2 norm;
		if (-VERTEX.z > crest_normal_far_distance) {
			norm = normal_pair(mix(p0, p1, weight0), c.z);
		} else {
			norm = normal_pair(p1, c.z);
			if (normal_alpha > 0.0) {
				norm = mix(norm, normal_pair(p1, c.z * 2.0), normal_alpha);
			}
			if (!still) {
				vec2 other = normal_pair(p0, c.z);
				if (normal_alpha > 0.0) {
					other = mix(other, normal_pair(p0, c.z * 2.0), normal_alpha);
				}
				norm = mix(norm, other, weight0);
			}
		}
		float strength = _Crest_NormalMapStrength;
		if (_Crest_NormalMapTurbulenceEnabled && detail.z < _Crest_NormalMapTurbulenceCoverage) {
			vec3 test_normal = n;
			test_normal.xz += norm * _Crest_NormalMapTurbulenceStrength;
			if (dot(normalize(test_normal), normalize(mat3(INV_VIEW_MATRIX) * VIEW + sun_direction)) >= 0.99) {
				float fade = max(sat(abs(CAMERA_POSITION_WORLD.y - water_level) * 0.01), 1.0 - sat(-VERTEX.z * 0.5));
				strength = mix(_Crest_NormalMapTurbulenceStrength, strength, fade);
			}
		}
		n.xz += norm * strength * (1.0 - lake);
	}
	vec2 ring = vec2(0.0);
	float river = river_reach.z > 0.0 ? 1.0 - smoothstep(0.82, 1.0,
			length((rest_xz - river_reach.xy) / river_reach.z)) : 0.0;
	float inland = max(lake, river * 0.65);
	float wind_glint = 0.0;
	if (inland > 0.0 && length(inland_wind) > 0.01) {
		// Fine wind wrinkles affect reflected light only, after incident-wave exclusion.
		vec2 dir = normalize(inland_wind);
		vec2 coord = rest_xz - inland_travel * 0.085;
		vec2 across = vec2(-dir.y, dir.x);
		float along = dot(coord, dir);
		float side = dot(rest_xz, across);
		float warp = 0.9 * sin(8.2 * side + 5.5 * along) + 0.58 * sin(17.4 * side - 6.0 * along);
		float bands = sin(52.0 * along + warp)
				+ 0.62 * sin(76.0 * along - 20.7 * side - warp) + 0.36 * sin(99.5 * along + 24.6 * side);
		float response = inland * smoothstep(0.0, 9.0, length(inland_wind)) * (1.0 - smoothstep(4.0, 15.0, -VERTEX.z));
		n.xz += response * (dir * bands * 0.058 + across * sin(48.0 * along + 5.0 * side) * 0.016);
		// A narrow broken sky reflection remains legible over the lake's strong bed tint.
		float peak = max(0.0, bands - 0.52);
		float breakup = 0.5 + 0.5 * sin(6.0 * side + 3.2 * along + sin(13.0 * along + 3.7 * side));
		wind_glint = response * peak * peak * (0.09 + 0.25 * breakup);
	}
	if (rain_tail) {
		float fade = 1.0 - smoothstep(4.0, 13.0, -VERTEX.z);
		if (fade > 0.0) {
			ring = (rain_normal(rest_xz, 2.94) + rain_normal(rest_xz, 3.81)) * fade;
			n.xz += ring * 0.16;
		}
	}
	n = normalize(n);
	if (_Crest_NormalsStrengthOverall < 1.0) {
		n = mix(vec3(0.0, 1.0, 0.0), n, _Crest_NormalsStrengthOverall);
	}
	if (underwater) { n = -n; }
	NORMAL = mat3(VIEW_MATRIX) * n;
	volume_normal = NORMAL;
	primary_direction = mat3(VIEW_MATRIX) * sun_direction;
	vec2 fr = fresnel_pair(sat(dot(NORMAL, VIEW)), underwater);
	float direct_depth = textureLod(scene_depth, SCREEN_UV, 0.0).r;
	vec4 direct = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, direct_depth, 1.0);
	// Fragment.hlsl feathers transparent intersections over 20 cm.
	ALPHA = sat((VERTEX.z - direct.z / max(direct.w, 0.00001)) / 0.2);
	OpticalRay near_ray = optical_ray(SCREEN_UV);
	trace_optics(near_ray, -near_view.z/near_view.w, -VERTEX.z, underwater, PROJECTION_MATRIX, INV_PROJECTION_MATRIX, VIEWPORT_SIZE);
	vec3 direction = mat3(INV_VIEW_MATRIX) * VIEW;
	vec3 extinction = a.rgb + s.rgb;
	vec2 uv = SCREEN_UV;
	OpticalRay far_ray = optical_ray(uv);
	bool outside = false;
	float outer_mix = 0.0;
	float path = 0.0;
	vec3 color = vec3(0.0);
	// Total internal reflection has no transmitted scene. Always keep the
	// camera-side optical path and the intersection fade computed above.
	if (!underwater || fr.x > 0.0) {
		float eta = 1.000293 / _Crest_RefractiveIndexOfWater;
		vec3 ref_normal = n;
		// The media determine the ratio even when artistic reflection is capped.
		if (underwater) {
			eta = 1.0 / eta;
			ref_normal = normalize(n);
		} else {
			ref_normal.y = 0.0;
		}
		// Refraction.hlsl projects twice. The first receiver controls the normal
		// strength at foreground intersections and the second supplies scene colour.
		float strength = _Crest_RefractionStrength * min(4.0, c.z * (1.0 + c.y) * 0.25);
		vec3 ray = refract(-direction, ref_normal, eta) * strength;
		vec4 projected = PROJECTION_MATRIX * VIEW_MATRIX * vec4(displaced + ray, 1.0);
		uv = projected.xy / projected.w * 0.5 + 0.5;
		float first_depth = textureLod(scene_depth, uv, 0.0).r;
		vec4 hit = INV_PROJECTION_MATRIX * vec4(uv * 2.0 - 1.0, first_depth, 1.0);
		// Shorten the projected path at nearby receivers. Scaling the normal
		// instead can spuriously trigger total internal reflection on exit.
		float clearance = sat(VERTEX.z - hit.z / max(hit.w, 0.00001));
		if (underwater) {
			strength *= clearance;
		} else {
			ref_normal *= clearance;
		}
		ray = refract(-direction, ref_normal, eta) * strength;
		projected = PROJECTION_MATRIX * VIEW_MATRIX * vec4(displaced + ray, 1.0);
		uv = projected.xy / projected.w * 0.5 + 0.5;
		uv += near_ray.uv - SCREEN_UV;
		if (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0))) ||
				optical_depth(uv, INV_PROJECTION_MATRIX) < -VERTEX.z) {
			uv = SCREEN_UV;
		}
		// Keep the validated finite projection as the fallback. Only the sky
		// and distant solar mesh can replace it with an angular sample.
		// In reversed-Z perspective 1/depth = z * inv_proj[2].w + 1/far,
		// so depth >= far/2 requires just one multiply and compare.
		float inv_far = INV_PROJECTION_MATRIX[3].w;
		if (underwater && strength > 0.0 && PROJECTION_MATRIX[3].w == 0.0 &&
				hit.w <= 2.0 * inv_far && clearance == 1.0) {
			vec4 sky = PROJECTION_MATRIX * VIEW_MATRIX * vec4(ray, 0.0);
			vec2 at = sky.xy / max(sky.w, 0.00001) * 0.5 + 0.5 + (near_ray.uv - SCREEN_UV);
			if (sky.w > 0.00001 && all(greaterThanEqual(at, vec2(0.0))) && all(lessThanEqual(at, vec2(1.0)))) {
				if (textureLod(scene_depth, at, 0.0).r * INV_PROJECTION_MATRIX[2].w <= inv_far) {
					uv = at;
					// Fade the difference in cloud detail before the screen runs out.
					vec2 border = min(at, 1.0 - at);
					if (outer_active) {
						outer_mix = 1.0 - smoothstep(0.0, 0.085, min(border.x, border.y));
					}
				}
			} else if (outer_active) {
				outside = true;
				color = textureLod(outer_sky, outer_uv(ray), 0.0).rgb;
			}
		}
		if (!outside) {
			far_ray.uv = uv;
			far_ray.visited = near_ray.visited;
			far_ray.bends = near_ray.bends;
			trace_optics(far_ray, -VERTEX.z, 1e6, !underwater, PROJECTION_MATRIX, INV_PROJECTION_MATRIX, VIEWPORT_SIZE);
			uv = far_ray.uv;
			color = far_ray.weight * textureLod(scene_color, uv, 0.0).rgb;
			if (outer_mix > 0.0) {
				color = mix(color, far_ray.weight * textureLod(outer_sky, outer_uv(ray), 0.0).rgb, outer_mix);
			}
		}
	}
	if (!underwater) {
		float depth = textureLod(scene_depth, uv, 0.0).r;
		// URP RefractedScene uses the second clamped texture sample directly.
		vec4 receiver = INV_PROJECTION_MATRIX * vec4(uv * 2.0 - 1.0, depth, 1.0);
		path = max(0.0, VERTEX.z - receiver.z / max(receiver.w, 0.00001));
		vec3 target = (INV_VIEW_MATRIX * receiver).xyz / max(receiver.w, 0.00001);
		// Fragment.hlsl attenuates incident light vertically before applying
		// caustics. Their mip level uses the refracted segment's eye depth.
		color *= exp(-extinction * max(0.0, displaced.y - target.y));
		if (_Crest_CausticsEnabled && depth > 0.0 && lake < 1.0) {
			color *= flowing_caustics(target, displaced.y, path, 1.0 - s.a, flow, false);
		}
	}
	// WaterChunkRenderer overrides the material only on the outer transition.
	if (_Crest_ShorelineFoam && !underwater && direct_depth > 0.0) {
		// ComputeLodAlpha uses linear mesh distance. Query LOD stops before the outer strip.
		float shore_weight = _Crest_ShorelineFoamBlend ? (c.x > crest_last_pair ? c.y : 0.0) : 1.0;
		vec3 scene_pos = (INV_VIEW_MATRIX * direct).xyz / direct.w;
		float distance_to_bed = mix(VERTEX.z - direct.z / direct.w, displaced.y - scene_pos.y, pow(sat(n.y), 128.0));
		if (shore_weight > 0.0) { shore_weight *= mix(1.0, shallow_shore_share, shallow_coverage(rest_xz)); }
		density += shore_weight * _Crest_ShorelineFoamStrength * sat(1.0 - distance_to_bed / max(_Crest_ShorelineFoamMaxDepth, 0.00001));
	}
	density *= 1.0 - lake;
	if (fire_foam.w > 0.0 && _Crest_FoamEnabled) {
		float radius = distance(displaced.xz, fire_foam.xy) / fire_foam.z;
		float froth = smoothstep(0.62, 1.02, radius) * (1.0 - smoothstep(1.19, 1.94, radius));
		density += froth * fire_foam.w * 0.91;
	}
	vec2 foam = vec2(0.0);
	if (_Crest_FoamEnabled && density > 0.0) {
		foam = white_foam(c, density, second);
		if (!still) { foam = mix(foam, white_foam(c, density, first), weight0); }
	}
	float smoothness = mix(_Crest_Smoothness, _Crest_SmoothnessFar,
			pow(sat(-VERTEX.z / _Crest_SmoothnessFarDistance), _Crest_SmoothnessFalloff));
	float occlusion = underwater ? _Crest_OcclusionUnderwater : _Crest_Occlusion;
	vec4 plane = vec4(0.0);
	// Reflection.hlsl. The mirrored camera reverses the horizontal basis.
	if (reflection_active) {
		vec3 plane_normal = vec3(0.0, underwater ? -1.0 : 1.0, 0.0);
		vec3 refl = reflect(-direction, mix(plane_normal, n, _Crest_PlanarReflectionsDistortion));
		refl.y = -refl.y;
		vec4 pos = PROJECTION_MATRIX * VIEW_MATRIX * vec4(refl, 0.0);
		vec2 suv = pos.xy / max(0.00001, pos.w) * 0.5 * reflection_overscan + 0.5;
		suv.x = 1.0 - suv.x;
		vec4 mirror = texture(reflection_color, suv);
		if (_Crest_PlanarReflectionsApplySmoothness) {
			// ViewportTexture has no mip chain. Filter over the equivalent footprint.
			float r = 1.0-smoothness;
			vec2 step_uv = (exp2(r*(1.7-0.7*r)*_Crest_PlanarReflectionsRoughness)-1.0)
					/ vec2(textureSize(reflection_color, 0));
			mirror = 0.25*(texture(reflection_color,suv+step_uv) + texture(reflection_color,suv-step_uv)
					+ texture(reflection_color,suv+step_uv*vec2(1.0,-1.0))
					+ texture(reflection_color,suv+step_uv*vec2(-1.0,1.0)));
		}
		if (pos.w > 0.0 && all(lessThan(abs(suv - 0.5), vec2(0.5)))) {
			plane = vec4(mirror.rgb, sat(mirror.a * _Crest_PlanarReflectionsIntensity));
		}
	}
	ROUGHNESS = 1.0 - mix(smoothness, _Crest_FoamSmoothness, foam.x);
	float specular = _Crest_Specular * fr.y * (1.0 - s.a);
	// MultiScaleFoamNormal and ApplyFoamToSurface run after Fresnel.
	if (_Crest_FoamEnabled && density > 0.0) {
		if (underwater && foam.x > 0.0) {
			n = vec3(0.0, 1.0, 0.0);
			specular = mix(specular, _Crest_Specular, foam.x);
		} else {
			float dd = max(0.00001, -0.25 * VERTEX.z / float(textureSize(crest_foam_pattern, 0).x));
			vec2 gradient = foam_gradient(c, density, second, foam.x, dd);
			if (!still) { gradient = mix(gradient, foam_gradient(c, density, first, foam.x, dd), weight0); }
			n.xz -= gradient;
		}
		NORMAL = mat3(VIEW_MATRIX) * normalize(n);
	}
	// VolumeLighting.hlsl PinchSSS uses compression and backlighting.
	float boost = 0.0;
	if (_Crest_SSSEnabled) {
		float span = max(0.00001, _Crest_SSSPinchMaximum - _Crest_SSSPinchMinimum);
		float pinch = sat((max(2.0 - detail.z, 0.0) - _Crest_SSSPinchMinimum) / span);
		float backlight = pow(sat(dot(direction, -sun_direction)), _Crest_SSSDirectionalFalloff);
		boost = pow(pinch, _Crest_SSSPinchFalloff) * backlight * _Crest_SSSIntensity;
	}
	// VolumeLighting.hlsl is linear in additional light. Carry the coefficient
	// through every subsequent surface blend and evaluate each light in light().
	vec3 amount = clamp(s.rgb / max(extinction, vec3(0.00001)), vec3(0.0), vec3(1.0));
	additional_volume = _Crest_DirectTermAdditional * mix(vec3(1.0), amount, _Crest_AdditionalLightsBlend);
	vec3 lighting = volume_light(extinction, s.rgb, a.a, direction, sun_direction, boost);
	if (underwater) {
		if (air_active && fr.x > 0.0 && !outside) {
			vec4 effect = textureLod(air_color, uv, 0.0);
			color = color * (1.0 - effect.a) + far_ray.weight * effect.rgb;
		}
		color = (color + far_ray.light) * fr.x + lighting * fr.y;
		additional_volume *= fr.y;
	} else {
		vec3 opacity = volume_opacity(extinction, path);
		additional_volume *= opacity;
		color = mix(color, lighting, opacity) + far_ray.light;
		if (lake > 0.0) {
			float bed = texture(bed_height, (rest_xz - crest_bed_center) / water_extent + 0.5).r;
			float column = max(0.0, water_level - bed);
			vec3 tint = mix(vec3(0.09, 0.50, 0.31), vec3(0.016, 0.27, 0.18), sat(column / 1.35));
			float blend = lake * (1.0 - exp(-2.3 * column));
			additional_volume *= 1.0 - blend;
			color = mix(color, tint, blend);
		}
		if (_Crest_ApplyFresnelToVolumeLighting) {
			color *= fr.x;
			additional_volume *= fr.x;
		}
	}
	additional_volume *= (1.0 - plane.a * fr.y * occlusion) * (1.0 - foam.x);
	color = mix(color, plane.rgb, plane.a * fr.y * occlusion);
	float indirect = mix(occlusion * (1.0 - plane.a), _Crest_Occlusion, foam.x);
	SPECULAR = specular;
	AO = underwater ? 1.0 : indirect;
	// Forward+ specular occlusion depends on view angle, even at AO = 0.
	// Crest applies material occlusion to indirect radiance at all angles.
	float blocked = underwater ? 1.0 - indirect : 0.0;
	RADIANCE = vec4(0.0, 0.0, 0.0, blocked);
	IRRADIANCE = vec4(0.0, 0.0, 0.0, blocked);
	ALBEDO = vec3(_Crest_FoamIntensityAlbedo * foam.x);
	EMISSION = color * (1.0 - foam.x);
	if (!underwater) {
		EMISSION += vec3(0.13, 0.17, 0.18) * wind_glint * (1.0 - foam.x);
	}
	if (!underwater && rain_tail) {
		// Break the reflection on the light-facing rim, including in the still basin.
		float glint = max(0.0, dot(ring, vec2(0.8, 0.6))) + 0.32 * length(ring);
		EMISSION += vec3(0.24, 0.30, 0.34) * glint * (1.0 - foam.x);
	}
	if (_Crest_FoamBioluminescenceEnabled) {
		float bed = texture(bed_height, (displaced.xz - crest_bed_center) / water_extent + 0.5).r;
		EMISSION += ALPHA * ALPHA * ALPHA * foam_emission(density, foam, displaced.y - bed, sample_lod(crest_displacement, rest_xz, c).w);
	}
	if (_Crest_AlbedoEnabled) {
		float alpha = sat(paint.a) * (_Crest_AlbedoIgnoreFoam ? 1.0 - foam.x : 1.0);
		ALBEDO = mix(ALBEDO, paint.rgb, alpha);
		EMISSION *= 1.0 - alpha;
		additional_volume *= 1.0 - alpha;
	}
	ALBEDO *= 1.0 - specular;
	// Only the final lighting normal is horizon-limited in Fragment.hlsl.
	if (!underwater && _Crest_MinimumReflectionDirectionY > -1.0) {
		vec3 eye = mat3(INV_VIEW_MATRIX) * VIEW;
		vec3 final_normal = mat3(INV_VIEW_MATRIX) * NORMAL;
		vec3 reflected = reflect(-eye, final_normal);
		if (reflected.y < _Crest_MinimumReflectionDirectionY) {
			reflected.y = _Crest_MinimumReflectionDirectionY;
			vec3 half_vector = eye + reflected / max(length(reflected), 0.00001);
			if (length(half_vector) > 0.00001) { NORMAL = mat3(VIEW_MATRIX) * normalize(half_vector); }
		}
	}
	// The island uses depth fog with a constant light colour.
	float air = crest_air_depth.w * pow(smoothstep(crest_air_depth.x, crest_air_depth.y,
			length(VERTEX)), crest_air_depth.z);
	FOG = vec4(crest_air_color, air);
	direct_specular = vec3(specular);
	if (underwater) {
		float length_in_water = max(0.0, -VERTEX.z + near_view.z / near_view.w);
		WaterFog fog = water_fog(CAMERA_POSITION_WORLD, displaced, length_in_water, c.x);
		// Factor the RGB transmission into a common post-lighting factor
		// and a per-channel remainder for emission, diffuse and direct GGX.
		vec3 transmission = 1.0 - fog.opacity;
		float shared_transmission = max(transmission.r, max(transmission.g, transmission.b));
		vec3 remainder = transmission / max(shared_transmission, 0.000001);
		ALBEDO *= remainder;
		EMISSION *= remainder;
		direct_specular *= remainder;
		additional_volume *= remainder;
		float opacity = 1.0 - (1.0 - air) * shared_transmission;
		vec3 scatter = fog.light * fog.opacity + crest_air_color * air * transmission;
		FOG = vec4(scatter / max(opacity, 0.000001), opacity);
	}
	EMISSION = EMISSION * near_ray.weight + near_ray.light / max(0.001, 1.0 - FOG.a);
}

// URP BRDF.hlsl DirectBRDFSpecular, desktop precision. Godot supplies
// LIGHT_COLOR multiplied by PI and applies ALBEDO to DIFFUSE_LIGHT.
void light() {
	float roughness = max(ROUGHNESS * ROUGHNESS, 0.0078125);
	float r2 = roughness * roughness;
	vec3 half_vector = LIGHT + VIEW;
	half_vector *= inversesqrt(max(dot(half_vector, half_vector), 1e-8));
	float nh = clamp(dot(NORMAL, half_vector), 0.0, 1.0);
	float lh = clamp(dot(LIGHT, half_vector), 0.0, 1.0);
	float d = nh * nh * (r2 - 1.0) + 1.00001;
	float ggx = r2 / (d * d * max(0.1, lh * lh) * (4.0 * roughness + 2.0));
	vec3 irradiance = LIGHT_COLOR * (ATTENUATION * max(dot(NORMAL, LIGHT), 0.0) / PI);
	// URP clustered directional lights omit the 0.25 cosine floor.
	// Use the additive channel because Godot multiplies diffuse by foam albedo.
	if (!LIGHT_IS_DIRECTIONAL || dot(LIGHT, primary_direction) < 0.999999) {
		float angular = LIGHT_IS_DIRECTIONAL ? 1.0 : max(0.25, dot(volume_normal, LIGHT));
		SPECULAR_LIGHT += additional_volume * LIGHT_COLOR * (ATTENUATION * angular / PI);
	}
	DIFFUSE_LIGHT += irradiance;
	SPECULAR_LIGHT += irradiance * direct_specular * ggx;
}
