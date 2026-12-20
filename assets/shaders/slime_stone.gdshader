shader_type spatial;
instance uniform vec4 receiver_weather : instance_index(12) = vec4(0.0);
#include "res://assets/shaders/environment/weather_snow.gdshaderinc"
#include "res://assets/shaders/environment/weather_response.gdshaderinc"

uniform vec4 stone_color : source_color = vec4(0.54, 0.51, 0.46, 1.0);
uniform float roughness : hint_range(0.0, 1.0) = 0.83;
uniform float texture_scale = 5.2;
uniform float grain_scale = 5.3;
uniform float contrast : hint_range(0.0, 1.0) = 0.65;
uniform float stone_specular : hint_range(0.0, 1.0) = 0.3;
uniform float vertex_lightness_scale = 1.0;

varying vec3 stone_position;

float hash31(vec3 point) {
	vec3 p = fract(point * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float stone_noise(vec3 point) {
	vec3 cell = floor(point);
	vec3 t = fract(point);
	t = t * t * (3.0 - 2.0 * t);
	float near_plane = mix(
		mix(hash31(cell), hash31(cell + vec3(1.0, 0.0, 0.0)), t.x),
		mix(hash31(cell + vec3(0.0, 1.0, 0.0)), hash31(cell + vec3(1.0, 1.0, 0.0)), t.x), t.y);
	vec3 far_cell = cell + vec3(0.0, 0.0, 1.0);
	float far_plane = mix(
		mix(hash31(far_cell), hash31(far_cell + vec3(1.0, 0.0, 0.0)), t.x),
		mix(hash31(far_cell + vec3(0.0, 1.0, 0.0)), hash31(far_cell + vec3(1.0, 1.0, 0.0)), t.x), t.y);
	return mix(near_plane, far_plane, t.z);
}

void vertex() {
	stone_position = VERTEX;
}

void fragment() {
	vec3 p = stone_position * texture_scale;
	float mineral = stone_noise(p);
	float grains = stone_noise(p * grain_scale + vec3(11.0));
	float layers = dot(p, vec3(0.55, 0.77, -0.33)) + 0.48 * mineral;
	float seam = 1.0 - smoothstep(0.012, 0.08 + fwidth(layers), abs(fract(layers) - 0.5));
	seam *= smoothstep(0.28, 0.65, stone_noise(p * 1.65));
	float lightness = 1.0 + contrast * (0.46 * (mineral - 0.5) + 0.22 * (grains - 0.5) - 0.42 * seam);
	ALBEDO = stone_color.rgb * COLOR.r * vertex_lightness_scale * lightness;
	ROUGHNESS = clamp(roughness + contrast * (grains - 0.5) * 0.15, 0.0, 1.0);
	SPECULAR = stone_specular;
	float height = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).y;
	float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	vec2 surface = snow_sample(receiver_weather.xyw, height, up, stone_position.xz, snow_slope, snow_retention);
	ALBEDO = snowy_color(ALBEDO * (1.0 - wet_darkening * surface.x), surface.y);
	ROUGHNESS = mix(ROUGHNESS, min(ROUGHNESS, roughness_wet), surface.x);
	ROUGHNESS = mix(ROUGHNESS, 0.89, surface.y);

	float relief = contrast * (grains * 0.0025 - seam * 0.004);
	vec3 slope_x = cross(dFdy(VERTEX), NORMAL);
	vec3 slope_y = cross(NORMAL, dFdx(VERTEX));
	float area = dot(dFdx(VERTEX), slope_x);
	vec3 gradient = dFdx(relief) * slope_x + dFdy(relief) * slope_y;
	if (abs(area) > 0.00000001) {
		NORMAL = normalize(abs(area) * NORMAL - sign(area) * gradient);
	}
}
