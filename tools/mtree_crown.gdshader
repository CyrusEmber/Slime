shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;

#include "res://assets/shaders/environment/weather_surface.gdshaderinc"
#include "res://assets/shaders/environment/plant_surface.gdshaderinc"
#include "res://assets/shaders/environment/water_clip.gdshaderinc"

uniform sampler2D sprays : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 pigment : source_color = vec3(0.57, 0.67, 0.31);
varying vec2 anchor;
uniform bool card_center = false;
uniform bool face_camera = false;
varying vec3 sample_center;

void vertex() {
	if (face_camera) {
		// Orient geometry in the camera plane, retaining the canopy normals.
		float angle = (fract(dot(CUSTOM0.xyz, vec3(5.37, 3.11, 7.19))) - 0.5) * 1.6;
		vec2 axis = vec2(sin(angle), cos(angle));
		vec2 offset = mat2(axis, vec2(-axis.y, axis.x)) * (UV - 0.5);
		VERTEX = CUSTOM0.xyz + transpose(mat3(MODELVIEW_MATRIX)) * vec3(offset, 0.0)
				* CUSTOM0.w / length(MODEL_MATRIX[0].xyz);
	}
	anchor = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	vec3 stem = wind_offset(MODEL_MATRIX, VERTEX, bark_weight(VERTEX.y), 0.18, 0.92);
	float wave = sin(weather_wind.w * 2.0 + UV2.y);
	vec3 branch = wind_offset(MODEL_MATRIX, VERTEX, 0.09 + 0.035 * wave, 0.85, 0.62);
	float flutter = sin(weather_wind.w * 7.0 + UV2.y + VERTEX.y * 4.0);
	VERTEX += stem + branch + NORMAL * flutter * UV.x * length(branch) * 0.38;
	if (card_center) {
		sample_center = (MODELVIEW_MATRIX * vec4(CUSTOM0.xyz + stem + branch, 1.0)).xyz;
	}
}

void fragment() {
	vec2 atlas = vec2((UV.x + UV2.x) * 0.5, UV.y * (2.0 / 3.0));
	// Wide tiles have binary silhouettes at mip zero. Approximate the
	// 44% and 43% coverage quantiles of box-filtered mips 1 through 6.
	float mip = clamp(textureQueryLod(sprays, atlas).x, 0.0, 6.0);
	float cutoff = mix(0.4, 0.505, min(mip, 1.0))
			+ max(mip - 1.0, 0.0) * mix(0.012, 0.010, UV2.x);
	vec4 leaf = texture(sprays, atlas);
	vec3 p = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (leaf.a < cutoff || outside_shore_mirror(CAMERA_VISIBLE_LAYERS, p.y)) { discard; }
	// Keep the volume normal on both sides of a card.
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	if (card_center) {
		LIGHT_VERTEX = sample_center;
	}
	vec2 surface = surface_history(p, abs((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y), anchor);
	// Retain leaf value variation without importing the atlas hue.
	float value = clamp(1.0 + (leaf.g - 0.71) * 1.85, 0.55, 1.42);
	// Preserve the open-sky curve, with only local tuft exposure in red.
	float relief = mix(0.48, 1.38, smoothstep(0.24, 0.86, 0.65 + COLOR.r * 0.35));
	vec3 base = pigment * COLOR.r * relief * value * mix(1.0, 0.86, surface.x);
	ALBEDO = snowy_color(base, surface.y) * cloud_transmission(p);
	// Forward+ multiplies the combined diffuse contribution by ALBEDO.
	BACKLIGHT = vec3(0.115) * (1.0 - surface.y);
	ROUGHNESS = 0.64;
}
