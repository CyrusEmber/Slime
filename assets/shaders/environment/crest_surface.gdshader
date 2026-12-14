shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx;

// Unity Water.shadergraph properties are populated at runtime from the package.
uniform sampler2DArray crest_displacement : filter_linear, repeat_disable;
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
uniform float crest_lod_black_point;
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
uniform float crest_mesh_density;
uniform float crest_far_normals;
uniform float crest_max_height;
uniform float crest_view_depth;
varying vec3 mesh_cascade;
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

varying vec3 level_normal;

// Cascade.hlsl samples adjacent displacements before normalizing each slice.
vec4 wave_point(vec2 p, float slice, float scale) {
	float pitch = 4.0 * scale / float(textureSize(crest_displacement, 0).x);
	vec2 center = floor(crest_center / pitch) * pitch;
	vec4 wave = textureLod(crest_displacement, vec3((p-center)/(4.0*scale) + 0.5, slice), 0.0);
	wave.y -= wave.w;
	return wave;
}

vec2 level_gradient(vec2 p, float slice, float scale, float level) {
	float dx = 4.0 * scale / float(textureSize(crest_displacement, 0).x);
	return (vec2(wave_point(p + vec2(dx, 0.0), slice, scale).w,
			wave_point(p + vec2(0.0, dx), slice, scale).w) - level) / dx;
}

vec3 wave_normal(vec2 p, float slice, float scale) {
	float dx = 4.0 * scale / float(textureSize(crest_displacement, 0).x);
	vec3 wave = wave_point(p, slice, scale).xyz;
	vec3 east = wave_point(p + vec2(dx, 0.0), slice, scale).xyz + vec3(dx, 0.0, 0.0) - wave;
	vec3 north = wave_point(p + vec2(0.0, dx), slice, scale).xyz + vec3(0.0, 0.0, dx) - wave;
	vec3 up = cross(north, east);
	float determinant_xz = up.y / (dx * dx);
	up.y = max(0.0001, up.y);
	return vec3(normalize(up).xz, determinant_xz);
}

// WaterBuilder stores each tile offset in UV and its LOD in UV2.x.
void vertex() {
	float slice = UV2.x;
	float scale = crest_base_scale * exp2(slice);
	float grid = scale / crest_mesh_density;
	vec2 center = crest_center + UV * scale;
	rest_xz = center + VERTEX.xz * scale - mod(center, vec2(2.0 * grid));
	vec2 distance_xz = abs(rest_xz - crest_center);
	float alpha = max(distance_xz.x, distance_xz.y) / scale - 1.0;
	alpha = max(0.0, (alpha - crest_lod_black_point) / (1.0 - 2.0 * crest_lod_black_point));
	alpha = min(1.0, alpha + (slice == 0.0 ? crest_mesh_alpha : 0.0));
	// SnapAndTransitionVertLayout moves alternate vertices to the next grid.
	vec2 m = fract(rest_xz / (4.0 * grid)) - 0.5;
	if (abs(m.x) < 0.375) { rest_xz.x += m.x * alpha * 4.0 * grid; }
	if (abs(m.y) < 0.375) { rest_xz.y += m.y * alpha * 4.0 * grid; }
	vec2 eye = abs(CAMERA_POSITION_WORLD.xz);
	rest_xz = mix(center, rest_xz, 1.0 + max(eye.x, eye.y) * 0.0000001);
	mesh_cascade = vec3(slice, alpha, scale);
	vec4 offset = wave_point(rest_xz, slice, scale);
	vec2 gradient = level_gradient(rest_xz, slice, scale, offset.w);
	if (slice > crest_last_pair) {
		offset.xyz *= 1.0 - alpha;
	} else if (alpha > 0.0) {
		vec4 next = wave_point(rest_xz, slice + 1.0, scale * 2.0);
		gradient = mix(gradient, level_gradient(rest_xz, slice + 1.0, scale * 2.0, next.w), alpha);
		offset = mix(offset, next, alpha);
	}
	level_normal = normalize(vec3(-gradient.x, 1.0, -gradient.y));
	offset.y += offset.w;
	displaced = vec3(rest_xz.x, water_level, rest_xz.y) + offset.xyz;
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
	vec2 pattern = mix(texture(crest_foam_pattern, uv).rg, texture(crest_foam_pattern, uv * 0.5).rg, c.y * (c.x > crest_last_pair ? crest_far_normals : 1.0));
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
	vec3 c = mesh_cascade;
	c.x = round(c.x);
	vec4 paint = sample_lod(crest_albedo, rest_xz, c);
	float coverage = water_coverage(displaced.xz);
	if (coverage < 0.5 || paint.a < -0.5) { discard; }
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
	vec2 flow = sample_lod(crest_flow, rest_xz, c).xy;
	vec2 flow_phase = fract(vec2(crest_time, crest_time + 0.5));
	float weight0 = 1.0 - abs(2.0 * flow_phase.x - 1.0);
	vec2 first = rest_xz - flow * flow_phase.x;
	vec2 second = rest_xz - flow * flow_phase.y;
	float normal_alpha = c.y * (c.x > crest_last_pair ? crest_far_normals : 1.0);
	vec4 a = sample_lod(crest_absorption, rest_xz, c);
	vec4 s = sample_lod(crest_scattering, rest_xz, c);
	if (!_Crest_ShadowsEnabled) {
		a.a = 0.0;
		s.a = 0.0;
	}
	vec3 n = level_normal;
	n.xz += detail.xy;
	if (_Crest_NormalMapEnabled) {
		vec2 p0 = first + flow * 0.5;
		vec2 p1 = second + flow * 0.5;
		vec2 norm = mix(
			mix(normal_pair(p1, c.z), normal_pair(p1, c.z * 2.0), normal_alpha),
			mix(normal_pair(p0, c.z), normal_pair(p0, c.z * 2.0), normal_alpha), weight0);
		float strength = _Crest_NormalMapStrength;
		if (_Crest_NormalMapTurbulenceEnabled && detail.z < _Crest_NormalMapTurbulenceCoverage) {
			vec3 test_normal = n;
			test_normal.xz += norm * _Crest_NormalMapTurbulenceStrength;
			if (dot(normalize(test_normal), normalize(mat3(INV_VIEW_MATRIX) * VIEW + sun_direction)) >= 0.99) {
				float fade = max(sat(abs(CAMERA_POSITION_WORLD.y - water_level) * 0.01), 1.0 - sat(-VERTEX.z * 0.5));
				strength = mix(_Crest_NormalMapTurbulenceStrength, strength, fade);
			}
		}
		n.xz += norm * strength * sat((coverage * 255.0 - 128.0) / 127.0);
	}
	n = normalize(n);
	if (_Crest_NormalsStrengthOverall < 1.0) {
		n = mix(vec3(0.0, 1.0, 0.0), n, _Crest_NormalsStrengthOverall);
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
	if (!FRONT_FACING && _Crest_TotalInternalReflectionIntensity >= 1.0) {
		eta = 1.0 / eta;
	} else {
		vec2 horizon = (mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0)).xy;
		horizon /= max(length(horizon), 0.00001);
		float edge = sat((dot(SCREEN_UV - 0.5, -horizon) + 0.5) * 2.0);
		ref_normal.y *= FRONT_FACING ? 0.0 : sat(crest_view_depth * 0.2) * sat(crest_max_height - 1.0) * edge;
	}
	// Refraction.hlsl projects twice. The first receiver controls the normal
	// strength at foreground intersections and the second supplies scene colour.
	float strength = _Crest_RefractionStrength * min(4.0, c.z * (1.0 + c.y) * 0.25);
	vec3 ray = refract(-direction, ref_normal, eta) * strength;
	vec4 projected = PROJECTION_MATRIX * VIEW_MATRIX * vec4(displaced + ray, 1.0);
	vec2 uv = projected.xy / projected.w * 0.5 + 0.5;
	float first_depth = textureLod(scene_depth, uv, 0.0).r;
	vec4 hit = INV_PROJECTION_MATRIX * vec4(uv * 2.0 - 1.0, first_depth, 1.0);
	ref_normal *= sat(VERTEX.z - hit.z / max(hit.w, 0.00001));
	ray = refract(-direction, ref_normal, eta) * strength;
	projected = PROJECTION_MATRIX * VIEW_MATRIX * vec4(displaced + ray, 1.0);
	uv = projected.xy / projected.w * 0.5 + 0.5;
	float direct_depth = textureLod(scene_depth, SCREEN_UV, 0.0).r;
	vec4 direct = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, direct_depth, 1.0);
	float depth = textureLod(scene_depth, uv, 0.0).r;
	if (depth > FRAGCOORD.z || projected.w <= 0.0 || any(greaterThan(abs(uv - 0.5), vec2(0.5)))) {
		uv = SCREEN_UV;
		depth = textureLod(scene_depth, uv, 0.0).r;
	}
	vec4 receiver = INV_PROJECTION_MATRIX * vec4(uv * 2.0 - 1.0, depth, 1.0);
	vec3 target = (INV_VIEW_MATRIX * receiver).xyz / max(receiver.w, 0.00001);
	float target_level = displaced.y;
	if (FRONT_FACING && depth > 0.0) {
		target_level = water_boundary(crest_displacement, target.xz, water_level).y;
		if (target.y > target_level || water_coverage(target.xz) < 0.5) {
			uv = SCREEN_UV;
			depth = direct_depth;
			receiver = direct;
			target = (INV_VIEW_MATRIX * receiver).xyz / max(receiver.w, 0.00001);
			target_level = water_boundary(crest_displacement, target.xz, water_level).y;
		}
	}
	float path = max(0.0, VERTEX.z - receiver.z / max(receiver.w, 0.00001));
	if (FRONT_FACING && depth > 0.0 && (target.y > target_level || water_coverage(target.xz) < 0.5)) {
		path = 0.0;
	}
	vec3 extinction = a.rgb + s.rgb;
	vec3 opacity = vec3(1.0) - exp(-extinction * path);
	vec3 amount = clamp(s.rgb / max(extinction, vec3(0.00001)), vec3(0.0), vec3(1.0));
	float ambient = 1.0 - a.a * sat(min(extinction.x, min(extinction.y, extinction.z)) * _Crest_ShadowsAffectsAmbientFactor);
	vec3 color = textureLod(scene_color, uv, 0.0).rgb;
	if (_Crest_CausticsEnabled && depth > 0.0 && FRONT_FACING) {
		color *= flowing_caustics(target, target_level, -receiver.z / receiver.w, 1.0 - s.a, flow, false);
	}
	vec3 weight = FRONT_FACING ? opacity : vec3(fr.y);
	color *= FRONT_FACING ? (1.0 - opacity) : vec3(fr.x);
	if (FRONT_FACING && _Crest_ApplyFresnelToVolumeLighting) { color *= fr.x; weight *= fr.x; }
	// WaterChunkRenderer overrides the material only on the outer transition.
	if (_Crest_ShorelineFoam && FRONT_FACING && direct_depth > 0.0) {
		// ComputeLodAlpha uses linear mesh distance. Query LOD stops before the outer strip.
		float shore_weight = _Crest_ShorelineFoamBlend ? (c.x > crest_last_pair ? c.y : 0.0) : 1.0;
		vec3 scene_pos = (INV_VIEW_MATRIX * direct).xyz / direct.w;
		float distance_to_bed = mix(VERTEX.z - direct.z / direct.w, displaced.y - scene_pos.y, pow(sat(n.y), 128.0));
		density += shore_weight * _Crest_ShorelineFoamStrength * sat(1.0 - distance_to_bed / max(_Crest_ShorelineFoamMaxDepth, 0.00001));
	}
	vec2 foam = _Crest_FoamEnabled ? mix(white_foam(c, density, second), white_foam(c, density, first), weight0) : vec2(0.0);
	float smoothness = mix(_Crest_Smoothness, _Crest_SmoothnessFar,
			pow(sat(-VERTEX.z / _Crest_SmoothnessFarDistance), _Crest_SmoothnessFalloff));
	// Transfer unresolved normal variance to the reflected highlight.
	vec3 dxn = dFdx(n);
	vec3 dzn = dFdy(n);
	float variance = min(0.15, 0.25 * (dot(dxn, dxn) + dot(dzn, dzn)));
	smoothness = 1.0 - sqrt(min(1.0, (1.0 - smoothness) * (1.0 - smoothness) + variance));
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
	if (_Crest_FoamEnabled && density > 0.0) {
		float dd = max(0.00001, -0.25 * VERTEX.z / float(textureSize(crest_foam_pattern, 0).x));
		n.xz -= mix(foam_gradient(c, density, second, foam.x, dd),
				foam_gradient(c, density, first, foam.x, dd), weight0);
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
		EMISSION += foam_emission(density, foam, displaced.y - bed, sample_lod(crest_displacement, rest_xz, c).w);
	}
	if (_Crest_AlbedoEnabled) {
		float alpha = sat(paint.a) * (_Crest_AlbedoIgnoreFoam ? 1.0 - foam.x : 1.0);
		ALBEDO = mix(ALBEDO, paint.rgb, alpha);
		EMISSION *= 1.0 - alpha;
	}
}
