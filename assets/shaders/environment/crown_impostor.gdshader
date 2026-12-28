shader_type spatial;
render_mode cull_disabled, diffuse_burley;

#include "res://assets/shaders/environment/weather_surface.gdshaderinc"
#include "res://assets/shaders/environment/water_clip.gdshaderinc"

// Top half is premultiplied linear color, bottom half is normal and depth.
// The current view can be the main eye, a mirror, or a shadow light.
uniform sampler2D directions : filter_linear_mipmap, repeat_disable;
uniform sampler2D oak_lobes : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 center;
uniform float diameter;
uniform float views;
uniform float roughness_dry = 0.85;
uniform float roughness_wet = 0.54;
uniform float albedo_scale_dry = 1.0;
uniform float albedo_scale_wet = 0.86;

varying vec2 tile_uv;
varying flat vec3 local_view;
varying flat mat3 object_to_view;
varying vec3 local_point;

void vertex() {
	vec3 position = (MODELVIEW_MATRIX * vec4(center, 1.0)).xyz;
	vec3 towards = PROJECTION_MATRIX[3][3] > 0.5 ? vec3(0.0, 0.0, 1.0) : -normalize(position);
	local_view = normalize(transpose(mat3(MODELVIEW_MATRIX)) * towards);
	vec3 horizontal = vec3(local_view.z, 0.0, -local_view.x);
	vec3 right = length(horizontal) > 0.0001 ? normalize(horizontal) : vec3(1.0, 0.0, 0.0);
	vec3 up = cross(local_view, right);
	float column = mod(round(atan(-right.z, right.x) * views / TAU), views);
	float elevation = degrees(asin(clamp(local_view.y, -1.0, 1.0)));
	vec3 bins = step(vec3(9.0, 31.5, 67.5), vec3(abs(elevation)));
	float row = 3.0 + sign(elevation) * (bins.x + bins.y + bins.z);
	tile_uv = (vec2(column, row) + UV) / vec2(views, 14.0);
	object_to_view = MODELVIEW_NORMAL_MATRIX;
	local_point = center + (right * (UV.x - 0.5) + up * (UV.y - 0.5)) * diameter;
	VERTEX = local_point;
}

void fragment() {
	vec4 tint = texture(directions, tile_uv);
	if (tint.a < 0.46) { discard; }
	vec4 sample_data = texture(directions, tile_uv + vec2(0.0, 0.5)) / tint.a;
	NORMAL = normalize(object_to_view * (sample_data.xyz * 2.0 - 1.0));
	vec3 rest = local_point + local_view * ((sample_data.w - 0.5) * diameter);
	vec3 p = (MODEL_MATRIX * vec4(rest, 1.0)).xyz;
	if (outside_shore_mirror(CAMERA_VISIBLE_LAYERS, p.y)) { discard; }
	vec2 pattern = fract(p.xz * 0.17 + rest.y * vec2(0.13, 0.079));
	vec4 pigment = textureGrad(oak_lobes, pattern * vec2(1.0, 0.75), dFdx(p.xz) * 0.042, dFdy(p.xz) * 0.042);
	vec3 base = tint.rgb * (1.35 / tint.a) * mix(0.64, 1.36, pigment.a) * vec3(0.95, 1.04, 0.87);
	vec2 surface = surface_history(p, abs((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y), p.xz);
	float sunlight = cloud_transmission(p);
	ALBEDO = snowy_color(base * mix(albedo_scale_dry, albedo_scale_wet, surface.x), surface.y) * sunlight;
	BACKLIGHT = base * (0.2 * (1.0 - surface.y) * sunlight);
	ROUGHNESS = mix(mix(roughness_dry, roughness_wet, surface.x), 0.89, surface.y);
	SPECULAR = mix(0.14, 0.38, surface.x);
}
