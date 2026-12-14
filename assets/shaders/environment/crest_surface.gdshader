shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx;

// Unity Water.shadergraph properties are populated at runtime from the package.
uniform sampler2DArray crest_displacement : filter_linear, repeat_disable;
uniform sampler2DArray crest_slopes : filter_linear, repeat_disable;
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
uniform float crest_horizon = 0.0;
uniform float water_level;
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
uniform vec3 ambient_radiance;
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

varying vec2 rest_xz;
varying vec3 displaced;
uniform vec3 sun_direction;
uniform vec3 sun_radiance;

#include "res://assets/shaders/environment/crest_cascade.gdshaderinc"

uniform sampler2D reflection_color : filter_linear, repeat_disable;
uniform bool reflection_active = false;
uniform float reflection_overscan;
uniform float _Crest_PlanarReflectionsIntensity;
uniform float _Crest_PlanarReflectionsDistortion;

#include "res://assets/shaders/environment/crest_caustics.gdshaderinc"

void vertex() {
	if (crest_horizon > 0.0) {
		float fraction = max(abs(VERTEX.x),abs(VERTEX.z))/32.0;
		VERTEX.xz *= 1.0 + (crest_horizon/32.0-1.0)*pow(fraction,8.0);
	}
	rest_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	vec3 offset = sample_lod(crest_displacement, rest_xz, cascade(rest_xz)).xyz;
	displaced = vec3(rest_xz.x, water_level, rest_xz.y) + offset;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(displaced, 1.0)).xyz;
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
	float limit = _Crest_TotalInternalReflectionIntensity;
	return vec2(max(1.0 - reflectance(incident, ior), 1.0 - limit), min(reflection, limit));
}

vec2 white_foam(vec3 c, float foam, vec2 position) {
	vec2 uv = (position + crest_time * _Crest_FoamScrollSpeed / 32.0) / (_Crest_FoamScale * c.z * 0.1);
	vec2 pattern = mix(texture(crest_foam_pattern, uv).rg, texture(crest_foam_pattern, uv * 0.5).rg, c.y);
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
	vec3 c = cascade(rest_xz);
	vec4 paint = sample_lod(crest_albedo, rest_xz, c);
	if (paint.a < -0.5) { discard; }
	vec4 detail = sample_lod(crest_slopes, rest_xz, c);
	// FlowLod and Flow.hlsl use two staggered one-second cycles.
	vec2 flow = sample_lod(crest_flow, rest_xz, c).xy;
	vec2 flow_phase = fract(vec2(crest_time, crest_time + 0.5));
	float weight0 = 1.0 - abs(2.0 * flow_phase.x - 1.0);
	vec2 first = rest_xz - flow * flow_phase.x;
	vec2 second = rest_xz - flow * flow_phase.y;
	vec4 a = sample_lod(crest_absorption, rest_xz, c);
	vec4 s = sample_lod(crest_scattering, rest_xz, c);
	if (!_Crest_ShadowsEnabled) {
		a.a = 0.0;
		s.a = 0.0;
	}
	if (!_Crest_ApplyDisplacementNormals) { detail.xyz = vec3(0.0, 0.0, 1.0); }
	vec3 n = normalize(vec3(-detail.x * _Crest_NormalsStrengthOverall, 1.0, -detail.y * _Crest_NormalsStrengthOverall));
	if (_Crest_NormalMapEnabled) {
		vec2 p0 = first + flow * 0.5;
		vec2 p1 = second + flow * 0.5;
		vec2 norm = mix(
			mix(normal_pair(p1, c.z), normal_pair(p1, c.z * 2.0), c.y),
			mix(normal_pair(p0, c.z), normal_pair(p0, c.z * 2.0), c.y), weight0);
		float strength = _Crest_NormalMapStrength;
		if (_Crest_NormalMapTurbulenceEnabled && detail.z < _Crest_NormalMapTurbulenceCoverage) {
			vec3 test_normal = n;
			test_normal.xz += norm * _Crest_NormalMapTurbulenceStrength;
			if (dot(normalize(test_normal), normalize(mat3(INV_VIEW_MATRIX) * VIEW + sun_direction)) >= 0.99) {
				float fade = max(sat(abs(CAMERA_POSITION_WORLD.y - water_level) * 0.01), 1.0 - sat(-VERTEX.z * 0.5));
				strength = mix(_Crest_NormalMapTurbulenceStrength, strength, fade);
			}
		}
		n.xz += norm * strength;
		n = normalize(n);
	}
	if (FRONT_FACING && _Crest_MinimumReflectionDirectionY > -1.0) {
		vec3 eye = mat3(INV_VIEW_MATRIX) * VIEW;
		vec3 reflected = reflect(-eye, n);
		if (reflected.y < _Crest_MinimumReflectionDirectionY) {
			reflected.y = _Crest_MinimumReflectionDirectionY;
			vec3 half_vector = eye + reflected / max(length(reflected), 0.00001);
			if (length(half_vector) > 0.00001) { n = normalize(half_vector); }
		}
	}
	if (!FRONT_FACING) { n = -n; }
	NORMAL = mat3(VIEW_MATRIX) * n;
	vec2 fr = fresnel_pair(sat(dot(NORMAL, VIEW)), !FRONT_FACING);
	float eta = 1.0 / _Crest_RefractiveIndexOfWater;
	vec3 direction = mat3(INV_VIEW_MATRIX) * VIEW;
	vec3 ref_normal = n;
	if (FRONT_FACING) { ref_normal.y = 0.0; }
	else if (_Crest_TotalInternalReflectionIntensity >= 1.0) { eta = 1.0 / eta; }
	float strength = _Crest_RefractionStrength * min(4.0, c.z * (1.0 + c.y) * 0.25);
	vec3 ray = refract(-direction, ref_normal, eta) * strength;
	vec4 projected = PROJECTION_MATRIX * VIEW_MATRIX * vec4(displaced + ray, 1.0);
	vec2 uv = projected.xy / projected.w * 0.5 + 0.5;
	float depth = textureLod(scene_depth, uv, 0.0).r;
	if (depth > FRAGCOORD.z || projected.w <= 0.0 || any(greaterThan(abs(uv - 0.5), vec2(0.5)))) {
		uv = SCREEN_UV;
		depth = textureLod(scene_depth, uv, 0.0).r;
	}
	vec4 receiver = INV_PROJECTION_MATRIX * vec4(uv * 2.0 - 1.0, depth, 1.0);
	float path = length(receiver.xyz / max(receiver.w, 0.00001) - VERTEX);
	vec3 extinction = a.rgb + s.rgb;
	vec3 opacity = vec3(1.0) - exp(-extinction * path);
	vec3 amount = clamp(s.rgb / max(extinction, vec3(0.00001)), vec3(0.0), vec3(1.0));
	float ambient = 1.0 - a.a * sat(min(extinction.x, min(extinction.y, extinction.z)) * _Crest_ShadowsAffectsAmbientFactor);
	vec3 color = textureLod(scene_color, uv, 0.0).rgb;
	if (_Crest_CausticsEnabled && depth > 0.0 && FRONT_FACING) {
		vec3 target = (INV_VIEW_MATRIX * receiver).xyz / receiver.w;
		color *= flowing_caustics(target, displaced.y, -receiver.z / receiver.w, 1.0 - s.a, flow, false);
	}
	vec3 weight = FRONT_FACING ? opacity : vec3(fr.y);
	color *= FRONT_FACING ? (1.0 - opacity) : vec3(fr.x);
	if (FRONT_FACING && _Crest_ApplyFresnelToVolumeLighting) { color *= fr.x; weight *= fr.x; }
	if (_Crest_ShorelineFoam && FRONT_FACING) {
		float z = textureLod(scene_depth, SCREEN_UV, 0.0).r;
		vec4 bottom = INV_PROJECTION_MATRIX * vec4(SCREEN_UV*2.0-1.0, z, 1.0);
		float distance_to_bed = max(0.0, VERTEX.z - bottom.z/max(bottom.w, 0.00001));
		float foam_at_shore = _Crest_ShorelineFoamStrength * sat(1.0-distance_to_bed/max(_Crest_ShorelineFoamMaxDepth,0.00001));
		detail.w += foam_at_shore * (_Crest_ShorelineFoamBlend ? c.y : 1.0);
	}
	vec2 foam = _Crest_FoamEnabled ? mix(white_foam(c, detail.w, second), white_foam(c, detail.w, first), weight0) : vec2(0.0);
	float smoothness = mix(_Crest_Smoothness, _Crest_SmoothnessFar,
			pow(sat(-VERTEX.z / _Crest_SmoothnessFarDistance), _Crest_SmoothnessFalloff));
	float occlusion = FRONT_FACING ? _Crest_Occlusion : _Crest_OcclusionUnderwater;
	vec4 plane = vec4(0.0);
	// Reflection.hlsl. The mirrored camera reverses the horizontal basis.
	if (reflection_active) {
		vec3 plane_normal = vec3(0.0, FRONT_FACING ? 1.0 : -1.0, 0.0);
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
	SPECULAR = _Crest_Specular * fr.y * (1.0 - s.a);
	// MultiScaleFoamNormal and ApplyFoamToSurface run after Fresnel.
	if (_Crest_FoamEnabled && detail.w > 0.0) {
		float dd = max(0.00001, -0.25 * VERTEX.z / float(textureSize(crest_foam_pattern, 0).x));
		n.xz -= mix(foam_gradient(c, detail.w, second, foam.x, dd),
				foam_gradient(c, detail.w, first, foam.x, dd), weight0);
		if (!FRONT_FACING && foam.x > 0.0) {
			n = vec3(0.0, 1.0, 0.0);
			SPECULAR = mix(SPECULAR, _Crest_Specular, foam.x);
		}
		NORMAL = mat3(VIEW_MATRIX) * normalize(n);
	}
	float g = _Crest_Anisotropy;
	float k = 1.5 * g - 0.5 * g * g * g;
	float phase = 1.0 + k * dot(sun_direction, direction);
	float schlick = (1.0 - k * k) / (4.0 * PI * phase * phase);
	// VolumeLighting.hlsl PinchSSS uses compression and backlighting.
	float boost = 0.0;
	if (_Crest_SSSEnabled) {
		float span = max(0.00001, _Crest_SSSPinchMaximum - _Crest_SSSPinchMinimum);
		float pinch = sat((max(2.0 - detail.z, 0.0) - _Crest_SSSPinchMinimum) / span);
		float backlight = pow(sat(dot(direction, -sun_direction)), _Crest_SSSDirectionalFalloff);
		boost = pow(pinch, _Crest_SSSPinchFalloff) * backlight * _Crest_SSSIntensity;
	}
	color += amount * weight * (1.0 + boost) * schlick * sun_radiance * _Crest_DirectTerm * (1.0 - a.a);
	color += amount * weight * ambient_radiance * _Crest_AmbientTerm * ambient;
	color = mix(color, plane.rgb, plane.a * fr.y * occlusion);
	AO = mix(occlusion * (1.0 - plane.a), _Crest_Occlusion, foam.x);
	ALBEDO = vec3(_Crest_FoamIntensityAlbedo * foam.x);
	EMISSION = color * (1.0 - foam.x);
	if (_Crest_FoamBioluminescenceEnabled) {
		float bed = texture(bed_height, displaced.xz / water_extent + 0.5).r;
		EMISSION += foam_emission(detail.w, foam, displaced.y - bed, sample_lod(crest_displacement, rest_xz, c).w);
	}
	if (_Crest_AlbedoEnabled) {
		float alpha = sat(paint.a) * (_Crest_AlbedoIgnoreFoam ? 1.0 - foam.x : 1.0);
		ALBEDO = mix(ALBEDO, paint.rgb, alpha);
		EMISSION *= 1.0 - alpha;
	}
}
