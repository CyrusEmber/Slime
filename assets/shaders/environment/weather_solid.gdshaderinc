#define WEATHER_SOLID
#include "res://assets/shaders/environment/weather_surface.gdshaderinc"
instance uniform float mobile_water : instance_index(14) = -1.0;
#ifndef HERO1_SOLID
#define PUDDLE_RECEIVER
#include "res://assets/shaders/environment/street_water.gdshaderinc"
#endif
#include "res://assets/shaders/environment/rain_film.gdshaderinc"
uniform float roughness_wet = 0.35;
uniform float roughness_dry = 1.0;
uniform vec4 base_tint : source_color = vec4(1.0);
uniform float metal = 0.0;
uniform bool legacy_splash = false;
uniform vec4 hearth = vec4(0.0);
#ifdef HERO1_SOLID
uniform float plate_polish = 0.0;
uniform samplerCube plate_environment : filter_linear;
uniform float plate_energy = -1.0;
uniform bool baked_steel = false;
uniform sampler2D steel_finish : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 rest_normal;
#ifndef HERO1_INLAY
varying flat vec4 plate_finish;
varying flat float plate_metal;
#endif
#endif
#ifdef HERO1_INLAY
uniform vec4 inlay_tint : source_color = vec4(0.5255, 0.4078, 0.2549, 1.0);
#endif
instance uniform vec4 weather_tint : instance_index(13), source_color = vec4(1.0);
varying vec3 rest;
#ifndef HERO1_SOLID
#include "res://assets/shaders/gel_focus.gdshaderinc"
uniform sampler2D base_texture : source_color, hint_default_white;
uniform sampler2D normal_texture : hint_normal;
uniform float normal_amount = 0.0;
uniform bool use_vertex_tint = false;
// The village's instanced timber and stone use local metres to keep grain aligned to the pieces.
uniform float joinery = 0.0;
uniform bool joinery_uv = false;
varying vec2 grain_coord;
#ifdef CHAPEL_STONE
uniform sampler2D limestone : filter_linear_mipmap_anisotropic, repeat_enable;
#endif
#endif

void vertex() {
	rest = VERTEX;
#ifdef HERO1_SOLID
	rest_normal = NORMAL;
#ifndef HERO1_INLAY
	bool batched_plates = CUSTOM1.y < 0.0;
	plate_finish = batched_plates ? CUSTOM0 : vec4(base_tint.rgb, roughness_dry);
	plate_metal = batched_plates ? CUSTOM1.x : metal;
#endif
#endif
#ifndef HERO1_SOLID
	grain_coord = vec2(0.0);
	paving_data = street_paving > 0.5 ? INSTANCE_CUSTOM.xy : vec2(0.0);
	if (joinery > 0.5) {
		vec3 extent = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
		vec3 q = VERTEX * extent;
		vec3 n = abs(NORMAL);
		if (joinery > 1.5) {
			// Project blocks onto the face plane, including the ends of a deep stone.
			grain_coord = n.x > max(n.y, n.z) ? q.zy : (n.y > n.z ? q.xz : q.xy);
		} else if (extent.y > max(extent.x, extent.z)) {
			grain_coord = vec2(q.y, q.x + q.z);
		} else if (extent.x > extent.z) {
			grain_coord = vec2(q.x, q.y + q.z);
		} else {
			grain_coord = vec2(q.z, q.x + q.y);
		}
		grain_coord = joinery_uv ? UV : grain_coord + MODEL_MATRIX[3].xz;
#ifdef CHAPEL_STONE
		grain_coord.y += MODEL_MATRIX[3].y;
#endif
	}
#endif
}

void fragment() {
#ifdef HERO1_INLAY_DETAIL
	// Ignore unrelated island samples at coarse mips and grazing UV boundaries.
	vec3 field = texture(object_normal, UV).rgb * 2.0 - 1.0;
	vec3 high = mat3(VIEW_MATRIX) * MODEL_NORMAL_MATRIX * field;
	high /= max(length(high), 0.0001);
	float valid = smoothstep(0.38, 0.86, dot(high, NORMAL));
	valid *= 1.0 - smoothstep(0.23, 0.60, abs(length(field) - 1.0));
	NORMAL = normalize(mix(NORMAL, high, valid));
#endif
#ifdef DOUBLE_SIDED
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
#endif
	vec3 p = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
#ifdef SHORE_STRUCTURE
	if (outside_shore_mirror(CAMERA_VISIBLE_LAYERS, p.y)) {
		discard;
	}
	// The shoreline cut also runs in depth passes. Only the colour pass
	// needs the wood, masonry and weather response below.
	if (!IN_SHADOW_PASS) {
#endif
	float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	float above_water = 1.0;
	float relief_bias = 0.0;
#ifdef HERO1_SOLID
	// The wearer publishes liquid, retained snow and shelter for each finish.
	vec2 anchor = rest.xz + rest.y * vec2(0.3, 0.5);
	vec2 surface = snow_sample(wearer_weather.xyw, p.y, up, anchor, snow_slope, snow_retention);
	float exposed = wearer_weather.z;
#ifdef HERO1_INLAY
	vec3 plate_color = base_tint.rgb;
	float plate_metal = metal;
#else
	vec3 plate_color = plate_finish.rgb;
#endif
	vec3 tint = weather_tint.rgb * plate_color;
#else
	vec4 receiver = weather_receiver();
	vec2 anchor = receiver.x >= 0.0 ? rest.xz + rest.y * vec2(0.3, 0.5) : p.xz;
	vec2 surface = surface_history(p, up, anchor);
	if (hearth.w > 0.0) {
		surface *= smoothstep(0.12, hearth.w, length(p - hearth.xyz));
	}
	float exposed = receiver.x >= 0.0 ? receiver.z : 1.0;
#ifdef RIVER_BANK
	if (has_waves && p.y < weather_precipitation.w + 2.0 && (surface.y > 0.0 || weather_precipitation.x > 0.0)) {
		float depth = p.y - weather_precipitation.w - sample_lod(crest_displacement, p.xz, cascade(p.xz)).y;
		above_water = smoothstep(0.016, 0.10, depth);
		surface.y *= above_water;
	}
#endif
	vec3 tint = weather_tint.rgb * base_tint.rgb * texture(base_texture, UV).rgb;
	if (use_vertex_tint) { tint *= COLOR.rgb; }
#ifdef CHAPEL_STONE
	// Project in metres like the other instanced masonry. Offset successive courses.
	vec2 stone = texture(limestone, grain_coord / 1.35).rg;
	tint *= 0.48 + stone.r;
	relief_bias = stone.r - 0.5;
#else
	if (joinery > 0.5) {
		vec2 uv = grain_coord;
		float broad = snow_grain(uv * 5.0);
		if (joinery < 1.5) {
			uv.y += 0.011 * broad + 0.018 * sin(5.0 * uv.x + 6.0 * uv.y);
			uv *= vec2(3.0, 84.0);
		} else {
			uv *= 37.0;
		}
		float micro = (snow_grain(uv) - 0.5) * (1.0 - smoothstep(0.4, 1.4, length(fwidth(uv))));
		float grain = 0.79 + 0.40 * broad + 0.44 * micro;
		// Combine existing grain with the local edges of unit planks and pavers.
		float seam = smoothstep(0.43, 0.5, max(abs(rest.x), abs(rest.z)));
		relief_bias = (grain - 1.0) * 0.62 - seam * 0.37;
		relief_bias *= (1.0 - smoothstep(0.008, 0.035, length(fwidth(p)))) * float(!joinery_uv);
		tint *= joinery_uv ? mix(1.0, grain, COLOR.a) : grain;
	}
#endif
	NORMAL_MAP = texture(normal_texture, UV).rgb;
	NORMAL_MAP_DEPTH = normal_amount;
	NORMAL_MAP_DEPTH *= 1.0 - 0.76 * surface.y;
#endif
#if defined(HERO1_SOLID) && !defined(HERO1_INLAY)
	float dry = plate_finish.w;
#else
	float dry = roughness_dry;
#endif
#ifdef CHAPEL_STONE
	dry *= stone.g;
#endif
#ifndef HERO1_SOLID
	METALLIC = metal;
#endif
#ifdef HERO1_SOLID
	METALLIC = plate_metal;
	if (!baked_steel) {
		vec2 finish_uv = vec2(dot(rest, vec3(1.0, 0.37, 0.19)),
				dot(rest, vec3(-0.23, 0.71, 0.59)));
		float broad_finish = snow_grain(finish_uv * 7.0);
		float fine_finish = snow_grain(finish_uv * 92.0);
		tint *= mix(0.91, 1.09, broad_finish) * mix(0.96, 1.04, fine_finish);
		dry = clamp(dry + (0.5 - fine_finish) * 0.10, 0.0, 1.0);
	}
#endif
#ifdef HERO1_INLAY
	float gold = texture(gold_mask, UV).r;
#endif
#ifdef HERO1_SOLID
	// Unpainted armor has vertex alpha 1. Keep open faces and accumulated snow unoccluded.
	// Edge samples on thin triangles can extrapolate the interpolated alpha.
	float visibility = clamp(COLOR.a, 0.0, 1.0);
	float cavity = (1.0 - visibility * visibility) * (1.0 - surface.y);
	AO = 1.0 - 0.84 * cavity;
	AO_LIGHT_AFFECT = 0.54 * smoothstep(0.0, 0.35, cavity);
	// Metallic plate receives most of its indirect light through sky reflections.
	float occluded = 0.82 * plate_metal * cavity;
	RADIANCE = vec4(0.0, 0.0, 0.0, occluded);
	if (plate_polish > 0.0) {
		if (baked_steel) {
			// Cycles swatch: tangent XY, roughness, linear pigment. No UV seams on rigid plates.
			vec3 uvw = rest / 0.120;
			vec3 w = rest_normal * rest_normal;
			w *= w;
			w /= max(dot(w, vec3(1.0)), 0.0001);
			vec4 side = texture(steel_finish, vec2(uvw.z, -uvw.y));
			vec4 top = texture(steel_finish, vec2(uvw.x, -uvw.z));
			vec4 front = texture(steel_finish, vec2(uvw.x, -uvw.y));
			vec4 sample_data = side * w.x + top * w.y + front * w.z;
			vec3 slope = vec3(0.0, side.g - 0.5, side.r - 0.5) * w.x
					+ vec3(top.r - 0.5, 0.0, top.g - 0.5) * w.y
					+ vec3(front.r - 0.5, front.g - 0.5, 0.0) * w.z;
			float amount = 1.0 - surface.y;
#ifdef HERO1_INLAY
			amount *= 1.0 - gold;
#endif
			vec3 delta = mat3(VIEW_MATRIX) * MODEL_NORMAL_MATRIX * slope;
			NORMAL = normalize(NORMAL + (delta - dot(delta, NORMAL) * NORMAL) * (2.0 * amount));
			tint *= mix(1.0, sample_data.a * 2.0, amount);
			dry = sample_data.b;
		}
		vec3 reflected = mat3(INV_VIEW_MATRIX) * reflect(-VIEW, NORMAL);
		if (plate_energy >= 0.0) {
			float sample_luma = textureLod(plate_environment, reflected, 0.0).r;
			float opening = smoothstep(0.13, 0.34, sample_luma);
			// Let bright openings shape the broad sky reflection and keep ground bounce soft.
			float height = 0.42 + 0.21 * opening;
			float sky = 1.0 - smoothstep(0.0, 0.49, abs(reflected.y - height));
			float local = 0.08 + 0.22 * opening + 4.2 * opening * opening * opening * sky;
			// Preserve the existing metal's warmth in the brightest grazing reflections.
			vec3 finish = mix(vec3(1.0), plate_color / max(plate_color.r, 0.001), 0.42);
			float weight = 0.72 * plate_polish * (1.0 - surface.y);
#ifdef HERO1_INLAY
			weight *= 1.0 - gold;
#endif
			// Blend indirect reflection first, then apply the same vertex visibility to both.
			float visible = weight * (1.0 - occluded);
			float blend = occluded + visible;
			RADIANCE = vec4(finish * (plate_energy * local * visible / max(blend, 0.0001)), blend);
			if (!baked_steel) { dry = mix(dry, 0.44, plate_polish); }
		} else {
			float band = 1.0 - smoothstep(0.0, 0.44, abs(reflected.y - 0.59));
			tint += weather_tint.rgb * vec3(0.34, 0.242, 0.151) * (plate_polish * band);
			if (!baked_steel) { dry = mix(dry, 0.50, plate_polish); }
		}
	}
#endif
#ifdef HERO1_INLAY
	tint = mix(tint, weather_tint.rgb * inlay_tint.rgb, gold);
	METALLIC = mix(metal, 0.903, gold);
	dry = mix(dry, 0.37, gold);
#endif
	ALBEDO = tint * (1.0 - wet_darkening * surface.x);
	ROUGHNESS = mix(dry, min(roughness_wet, dry), surface.x);
	SPECULAR = mix(0.5, 0.65, surface.x);
#ifndef HERO1_SOLID
	if (receiver.x < 0.0 && above_water > 0.0) {
		float retention = street_paving == 0.0 ? 0.0 : 1.0;
		rain_film(p, p, exposed, surface, retention, paving_data.y + relief_bias, mat3(VIEW_MATRIX), NORMAL, ALBEDO, ROUGHNESS, SPECULAR);
	}
#endif
	vec4 local_weather = weather_receiver();
	if (local_weather.x >= 0.0 && !legacy_splash) {
		rain_film(p, rest, exposed, surface, 1.0, relief_bias, mat3(VIEW_MATRIX), NORMAL, ALBEDO, ROUGHNESS, SPECULAR);
	}
	ALBEDO = snowy_color(ALBEDO, surface.y);
	ROUGHNESS = mix(ROUGHNESS, 0.89, surface.y);
#ifndef HERO1_SOLID
	if (street_paving > 0.5) {
		snow_imprint(p, surface.y * step(0.5, paving_data.x), up, mat3(VIEW_MATRIX), NORMAL, ALBEDO, ROUGHNESS);
	}
#endif
	METALLIC *= 1.0 - surface.y;
	// Moving owners can carry water indoors. Only their current exposure admits new impacts.
	EMISSION = legacy_splash ? vec3(0.44, 0.53, 0.61) * drop_splash(p, above_water * exposed * up) : vec3(0.0);
#ifndef HERO1_SOLID
	if (joinery > 0.5) { EMISSION += gel_focus(p, up, ALBEDO); }
#endif
#ifdef KINGDOM_VISIBILITY
	EMISSION += fixture_light(p, normalize(mat3(INV_VIEW_MATRIX) * NORMAL), CAMERA_POSITION_WORLD, ALBEDO, ROUGHNESS);
#endif
#ifdef SHORE_STRUCTURE
	}
#endif
}
