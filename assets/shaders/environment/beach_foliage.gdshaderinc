#include "res://assets/shaders/environment/weather_surface.gdshaderinc"
#include "res://assets/shaders/environment/rain_film.gdshaderinc"
#include "res://assets/shaders/environment/plant_surface.gdshaderinc"
#ifndef TREE_FOLIAGE
#include "res://assets/shaders/environment/grass_contact.gdshaderinc"
#endif
#include "res://assets/shaders/environment/water_clip.gdshaderinc"
uniform sampler2D pine_needles : filter_linear_mipmap, repeat_disable;
uniform sampler2D willow_sprays : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float pine_aspect = 0.57;
uniform sampler2D oak_sprays : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D oak_leaf_detail : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D oak_lobes : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D oak_lobes_detail : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float roughness_dry = 0.85;
uniform float rain_sheen = 0.0;
uniform float roughness_wet = 0.54;
uniform float albedo_scale_dry = 1.0;
uniform float albedo_scale_wet = 0.86;
instance uniform bool distant_crown = false;
instance uniform vec3 crown_joint = vec3(0.0);

varying flat float instance_scale;
varying flat float condition;
varying flat float fire_progress;
varying float blade_height;
varying flat float is_grass;
varying float leaf_reach;
varying flat float burn_back;
varying vec2 leaf_anchor;

#ifdef TREE_FOLIAGE
#include "res://assets/shaders/environment/canopy_light.gdshaderinc"
uniform sampler2D pine_mask : filter_linear_mipmap, repeat_disable;
uniform sampler2D oak_mask : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D willow_mask : filter_linear_mipmap_anisotropic, repeat_disable;
varying flat vec3 card_view;
varying flat float card_width;

// Evaluate the same local point on the card and the pedicel, even in
// shadow passes. Only the short distance above the socket adds flex.
vec3 thicket_sway(mat4 model, vec3 p) {
	float weight = 0.04 * smoothstep(0.0, 0.92, p.y);
	return wind_offset(model, p, weight, wind_response, wind_stiffness);
}
#endif

void vertex() {
#ifdef TREE_FOLIAGE
	// UV2.x = 4 for canopy cards, 5 for thicket socket cards.
	card_width = UV2.x > 3.5 ? CUSTOM0.w : 0.0;
#ifndef CANOPY_CARDS_ONLY
	if (card_width > 0.0) {
#endif
		vec3 center = CUSTOM0.xyz;
		center += trunk_recoil(MODEL_MATRIX, center);
		bool socket_card = UV2.x > 4.5 && INSTANCE_CUSTOM.x >= 0.0;
		if (socket_card) { center += thicket_sway(MODEL_MATRIX, center); }
		card_view = (MODELVIEW_MATRIX * vec4(center, 1.0)).xyz;
		float width = card_width * length(MODEL_MATRIX[0].xyz);
		vec2 offset = UV - 0.5;
		// Pine cards reuse needle tiles 6/7 as 8/9 with a flatter, outward fan.
		bool pine = UV2.y > 7.5;
		bool willow = UV2.y > 1.5 && UV2.y < 3.5 && UV2.x < 4.5;
		if (willow) {
			offset.y *= 0.48;
			vec3 anchor = MODEL_MATRIX[3].xyz;
			vec3 sway = wind_displacement(anchor.xz, center.y, COLOR.a, 0.85, 0.26);
			card_view += mat3(VIEW_MATRIX) * sway;
			center += transpose(mat3(MODEL_MATRIX)) * sway / dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz);
		}
		if (pine) { offset.y *= pine_aspect; }
		vec3 shift = vec3(0.0);
		if (IN_SHADOW_PASS) {
			// Reuse the same quad in the light plane, with a capped slope bias.
			vec3 toward = PROJECTION_MATRIX[3][3] > 0.5 ? vec3(0.0, 0.0, 1.0) : -normalize(card_view);
			float c = dot(normalize(MODELVIEW_NORMAL_MATRIX * NORMAL), toward);
			if (c > 0.0) {
				shift = -toward * min(1.0, 0.30 * sqrt(max(0.0, 1.0 - c*c)) / c);
			}
		} else {
			float seed = fract(dot(CUSTOM0.xyz, vec3(5.37, 3.11, 7.19)));
			float rest = (seed - 0.5) * 1.6;
			if (willow) { rest = PI + rest * mix(1.35, 0.13, smoothstep(0.0, 0.28, COLOR.a)); }
			if (pine) {
				vec3 radial = vec3(center.x, 0.0, center.z);
				float lateral = (MODELVIEW_NORMAL_MATRIX * radial).x;
				float tilt = mix(0.25, 1.92, smoothstep(0.05, 0.56, length(radial)));
				rest = clamp(lateral * 3.0, -1.0, 1.0) * tilt + rest * 0.45;
			}
			vec2 world = (MODEL_MATRIX * vec4(center, 1.0)).xz;
			float air = clamp(length(moving_air(world)) / 4.0, 0.0, 1.0);
			float swing = air * radians(7.0) * sin((weather_wind.w + seed) * TAU * 0.3);
			if (willow) { swing *= 0.12 + COLOR.a * 0.64; }
			vec2 axis = vec2(sin(rest + swing), cos(rest + swing));
			vec2 pivot = socket_card ? axis : vec2(sin(rest), cos(rest));
			offset = axis * UV.x + vec2(-axis.y, axis.x) * offset.y - pivot * 0.5;
		}
		// Tree placements use a uniform scale. Rotate back without a per-vertex inverse.
		VERTEX = center + transpose(mat3(MODELVIEW_MATRIX)) * (vec3(offset, 0.0) + shift)
				* card_width / length(MODEL_MATRIX[0].xyz);
#endif
#ifndef CANOPY_CARDS_ONLY
#ifdef TREE_FOLIAGE
	} else {
	VERTEX += trunk_recoil(MODEL_MATRIX, VERTEX);
	bool blossom = UV2.x < -0.5;
	// A single bit selects the alternate position for this whole blossom.
	if (blossom && INSTANCE_CUSTOM.x >= 0.0 && (int(INSTANCE_CUSTOM.x) & int(CUSTOM0.w)) != 0) {
		VERTEX += CUSTOM0.xyz;
	}
#endif
	blade_height = VERTEX.y;
	leaf_anchor = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	is_grass = step(0.5, INSTANCE_CUSTOM.z);
	instance_scale = mix(1.0, 0.85, clamp(INSTANCE_CUSTOM.x, 0.0, 1.0));
	condition = INSTANCE_CUSTOM.y;
	// Grass starts locally. The crown is the fifth contact zone on a palm.
	float distance_to_crown = INSTANCE_CUSTOM.z > 0.5 ? 0.0 : 4.0 + INSTANCE_CUSTOM.z;
	fire_progress = smoothstep(0.0, 1.0, INSTANCE_CUSTOM.w - distance_to_crown);
	leaf_reach = distance(VERTEX, crown_joint);
	burn_back = max(0.0, INSTANCE_CUSTOM.w - 5.0);
	if (condition > 2.5) {
		// Only grass leaves stubble. The crown has burnt away by touchdown.
		VERTEX *= vec3(1.0, 0.24, 1.0) * is_grass;
	}
#ifdef TREE_FOLIAGE
	// Collapse optional blossoms before wind in both camera and shadow passes.
	if (blossom) {
		instance_scale = 1.0;
		if (INSTANCE_CUSTOM.x < 0.0) {
			VERTEX = vec3(0.0);
		} else {
			VERTEX += thicket_sway(MODEL_MATRIX, VERTEX);
		}
	} else
#endif
	if (!distant_crown && weather_submerged < 0.5 && condition < 2.5) {
		if (UV2.x > 1.5) {
			// Pin the base of each spray to the moving twig.
			VERTEX += wind_offset(MODEL_MATRIX, VERTEX, bark_weight(VERTEX.y), 0.18, 0.92);
			// Keep duplicated UV seams on closed lobes together. Real leaves
			// start 81% along the parent spray and follow its wind weight.
			float reach = UV2.y > 7.5 ? 0.0 : UV2.y > 5.5 ? UV.x : UV2.y > 4.5 ? 0.81 + 0.24 * UV.x : (UV2.y > 3.5 ? 0.0 : UV.x);
			VERTEX += wind_offset(MODEL_MATRIX, VERTEX, 0.08 * reach, wind_response, wind_stiffness);
		} else {
			VERTEX += wind_offset(MODEL_MATRIX, VERTEX, foliage_weight(VERTEX.y, length(VERTEX.xz), is_grass),
					wind_response, wind_stiffness);
#ifndef TREE_FOLIAGE
			if (is_grass > 0.5) {
				mat3 basis = mat3(MODEL_MATRIX);
				vec3 world_blade = basis * VERTEX;
				vec3 bent = bend_grass(MODEL_MATRIX[3].xyz, world_blade);
				VERTEX += inverse(basis) * (bent - world_blade);
			}
#endif
		}
	}
#ifdef TREE_FOLIAGE
	}
#endif
#endif
}

void fragment() {
#ifdef TREE_FOLIAGE
#ifndef CANOPY_CARDS_ONLY
	if (card_width > 0.0) {
#endif
		// Interpolation can put tile 6 just below 6. Modulo would select the transparent atlas edge.
		float tile = round(UV2.y);
		vec2 atlas = vec2((UV.x + mod(tile, 2.0)) * 0.5, UV.y);
		bool willow = tile >= 2.0 && tile <= 3.0 && UV2.x < 4.5;
		float mask = willow ? texture(willow_mask, atlas, -0.4).r :
				(tile >= 6.0 ? texture(pine_mask, atlas).r : texture(oak_mask, atlas * vec2(1.0, 2.0/3.0)).r);
		// Sample before the cutout so derivatives match the original willow atlas.
		float pigment = 1.0;
		if (willow && !IN_SHADOW_PASS) { pigment = texture(willow_sprays, atlas, -0.4).r; }
		vec3 pos = (INV_VIEW_MATRIX * vec4(card_view, 1.0)).xyz;
		if (mask < (willow ? 0.34 : 0.50) || outside_shore_mirror(CAMERA_VISIBLE_LAYERS, pos.y)) { discard; }
		if (!IN_SHADOW_PASS) {
			if (!FRONT_FACING) { NORMAL = -NORMAL; }
			LIGHT_VERTEX = card_view;
#ifdef DRY_VEGETATION
			vec2 wet = vec2(0.0);
#else
			vec2 wet = surface_history(pos, abs((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y), pos.xz);
#endif
			vec3 tint = COLOR.rgb * mix(albedo_scale_dry, albedo_scale_wet, wet.x);
			if (willow) { tint *= 0.46 + pigment * 0.78; }
			ALBEDO = snowy_color(tint, wet.y) * cloud_transmission(pos);
			ROUGHNESS = mix(roughness_dry, roughness_wet, wet.x);
			SPECULAR = 0.0;
#ifndef DRY_VEGETATION
			rain_film(pos, pos, 1.0, wet, 1.0, 0.0, mat3(VIEW_MATRIX), NORMAL, ALBEDO, ROUGHNESS, SPECULAR);
#endif
		}
#endif
#ifndef CANOPY_CARDS_ONLY
#ifdef TREE_FOLIAGE
	} else {
#endif
	// Blender exports length and width coordinates for each individual leaflet.
	// UV.x below zero marks the rachis or the flower stalk.
	float across = abs(2.0 * UV.y - 1.0);
	float feather = max(fwidth(across), 0.01);
	float midrib = 1.0 - smoothstep(0.0, 0.065 + feather, across);
	float edge = smoothstep(0.83, 1.0 + feather, across);
	float veins = sin(across * 36.0 + UV.x * 4.0) * (1.0 - smoothstep(0.02, 0.12, feather));
	float blade = step(0.0, UV.x);
	float pattern = 0.94 + midrib * 0.37 + edge * 0.24 + veins * 0.045;
	vec3 base = COLOR.rgb * instance_scale * mix(1.35, pattern, blade);
#ifndef TREE_FOLIAGE
	// Meadow blades share the tuft's upward normals on both sides.
	if (UV.y < -0.5) {
		if (!FRONT_FACING) { NORMAL = -NORMAL; }
		base = COLOR.rgb * instance_scale;
	}
#endif
	float transmission = 0.0;
	if (UV2.x > 1.5 && UV2.y < 7.5) {
		vec4 spray;
		// Distant cutouts retain both sides and the alpha silhouette.
		// Use a flat normal and mean visibility instead of a second atlas.
		vec4 detail = vec4(0.5, 0.5, 0.8, 0.45);
		if (UV2.y > 5.5) {
			vec2 atlas = vec2((UV.x + UV2.y - 6.0) * 0.5, UV.y);
			vec4 needles = texture(pine_needles, atlas, -0.5);
			spray = vec4(vec3(0.71 + 0.53 * needles.b), needles.a * 1.32);
			detail = vec4(needles.rgb, needles.b * 0.37);
		} else if (UV2.y > 3.5) {
			vec2 atlas = UV2.y < 4.5 ? UV * vec2(1.0, 0.75) :
					(vec2(8.5, 776.5) + UV * vec2(383.0, 239.0)) / vec2(1536.0, 1024.0);
			spray = texture(oak_lobes, atlas, -0.5);
			if (!distant_crown) { detail = texture(oak_lobes_detail, atlas, -0.5); }
			// Let the surrounding twigs break up the volume's grazing edges.
			if (!distant_crown && UV2.y < 4.5) {
				float facing = abs(dot(normalize(NORMAL), VIEW));
				spray.a *= smoothstep(0.18, 0.39, facing - dot(detail.rg, vec2(0.21, 0.12)));
			}
		} else {
			float fork = step(1.5, UV2.y);
			vec2 atlas = vec2((UV.x + UV2.y - 2.0 * fork) * 0.5,
					(2.0 * fork + UV.y * (2.0 - fork)) / 3.0);
			spray = texture(oak_sprays, atlas, -0.5);
			if (!distant_crown) { detail = texture(oak_leaf_detail, atlas, -0.5); }
		}
		if (spray.a < 0.4) { discard; }
		// Forward+ already flips NORMAL for back faces. Invert only the
		// tangent-plane perturbation so the underside follows the same leaf.
		vec2 tilt = (detail.rg * 2.0 - 1.0) * (FRONT_FACING ? 1.0 : -1.0);
		float nz = sqrt(max(0.0, 1.0 - dot(tilt, tilt)));
		if (!distant_crown) {
			NORMAL = normalize(NORMAL * nz + TANGENT * tilt.x + BINORMAL * tilt.y);
		}
		float sky = clamp(UV2.x - 2.0, 0.0, 1.0);
		float visibility = detail.b * mix(0.55, 1.0, sky);
		AO = visibility;
		AO_LIGHT_AFFECT = 0.32;
		base = COLOR.rgb * instance_scale * spray.rgb * mix(0.87, 1.23, sky);
		transmission = detail.a * mix(0.44, 1.0, sky);
	} else if (distant_crown) {
		// Project a continuous pigment pattern across closed lobes. Keep all
		// pixels covered and share the existing atlas and weather response.
		vec2 patch_uv = fract(leaf_anchor * 0.17 + blade_height * vec2(0.13, 0.079));
		vec4 pigment = textureGrad(oak_lobes, patch_uv * vec2(1.0, 0.75),
				dFdx(leaf_anchor) * 0.042, dFdy(leaf_anchor) * 0.042);
		base *= mix(0.64, 1.36, pigment.a) * vec3(0.95, 1.04, 0.87);
	}
	vec3 p = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (outside_shore_mirror(CAMERA_VISIBLE_LAYERS, p.y)) {
		discard;
	}
	// Burned edges affect coverage in both the colour and depth passes.
	float rim = condition > 1.5 ? crown_rim(burn_back, leaf_reach, UV.x) : 0.0;
	if (burn_back > 0.0 && rim < 0.0) { discard; }
	if (!IN_SHADOW_PASS) {
#ifdef DRY_VEGETATION
		vec2 surface = vec2(0.0);
#else
		vec2 surface = surface_history(p, abs((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y), leaf_anchor);
#endif
		ALBEDO = base * mix(albedo_scale_dry, albedo_scale_wet, surface.x);
		BACKLIGHT = base * (distant_crown ? 0.2 : (0.24 + 0.32 * edge) * blade);
		if (UV2.x > 1.5 && UV2.y < 7.5) {
			BACKLIGHT = base * vec3(1.65, 1.44, 0.86) * transmission;
		}
		ROUGHNESS = mix(roughness_dry, roughness_wet, surface.x);
		SPECULAR = mix(0.14, 0.38, surface.x);
		if (condition > 1.5) {
			float ash = dot(base, vec3(0.21, 0.72, 0.07));
			float amount = condition > 2.5 ? 1.0 : fire_progress;
			ALBEDO = mix(ALBEDO, mix(base, vec3(ash), 0.90) * 0.12, amount);
			BACKLIGHT *= 1.0 - amount;
			ROUGHNESS = mix(ROUGHNESS, 0.98, amount);
			if (condition < 2.5) {
				float ember = (0.12 + edge * 0.65 + ash) * mix(0.32, 1.0, is_grass);
				ember += (1.0 - smoothstep(0.0, 0.07, rim)) * step(0.001, burn_back) * 1.8;
				EMISSION = vec3(1.0, 0.11, 0.003) * ember * amount;
			}
		} else if (condition > 0.5) {
			float root = 1.0 - smoothstep(0.04, 0.16, blade_height);
			ALBEDO = base * mix(0.71, 0.47, root);
			BACKLIGHT *= 0.48;
			float glaze = rain_sheen * weather_exposure(p);
			ROUGHNESS = mix(0.42, 0.22, max(root, glaze));
			ALBEDO *= 1.0 - 0.16 * glaze;
			SPECULAR = 0.66;
		}
		// Leave the basal colour and glints readable, including after a short shower.
		if (condition < 1.5) {
			float frost = surface.y * mix(1.0, smoothstep(0.10, 0.23, blade_height), is_grass);
			ALBEDO = snowy_color(ALBEDO, frost);
			BACKLIGHT *= 1.0 - frost;
			ROUGHNESS = mix(ROUGHNESS, 0.89, frost);
		}
		float sunlight = cloud_transmission(p);
		ALBEDO *= sunlight;
		BACKLIGHT *= sunlight;
#ifndef DRY_VEGETATION
		if (!distant_crown && condition < 1.5) {
			rain_film(p, p, 1.0, surface, 1.0, 0.0, mat3(VIEW_MATRIX), NORMAL, ALBEDO, ROUGHNESS, SPECULAR);
		}
#endif
	}
#ifdef TREE_FOLIAGE
	}
#endif
#endif
}
