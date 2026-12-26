// Slime review of riverfjs/stylized-tree (2f52416), using Dylearn's
// card-center lighting approach with our atlas, weather and Forward+.
shader_type spatial;
render_mode cull_disabled, specular_disabled;

#include "res://assets/shaders/environment/weather_surface.gdshaderinc"
#include "res://assets/shaders/environment/plant_surface.gdshaderinc"
#include "res://assets/shaders/environment/water_clip.gdshaderinc"

uniform sampler2D sprays : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 pigment : source_color = vec3(0.57, 0.67, 0.31);
uniform bool local_exposure = false;
varying vec3 card_view;
varying vec3 card_world;

void vertex() {
	vec3 center = CUSTOM0.xyz;
	card_world = (MODEL_MATRIX * vec4(center, 1.0)).xyz;
	card_view = (MODELVIEW_MATRIX * vec4(center, 1.0)).xyz;
	float seed = fract(dot(center, vec3(5.37, 3.11, 7.19)));
	float rest = (seed - 0.5) * 1.6;
	float air = clamp(length(moving_air(card_world.xz)) / 4.0, 0.0, 1.0);
	float swing = air * radians(7.0) * sin((weather_wind.w + seed) * TAU * 0.3);
	vec2 stem = vec2(sin(rest), cos(rest));
	vec2 axis = vec2(sin(rest + swing), cos(rest + swing));
	vec2 corner = axis * UV.x + vec2(-axis.y, axis.x) * (UV.y - 0.5) - stem * 0.5;
	VERTEX = center + transpose(mat3(MODELVIEW_MATRIX)) * vec3(corner, 0.0)
			* CUSTOM0.w / length(MODEL_MATRIX[0].xyz);
}

void fragment() {
	vec2 atlas = vec2((UV.x + UV2.x) * 0.5, UV.y * (2.0 / 3.0));
	if (texture(sprays, atlas).a < 0.5 || outside_shore_mirror(CAMERA_VISIBLE_LAYERS, card_world.y)) {
		discard;
	}
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	LIGHT_VERTEX = card_view;
	vec2 surface = surface_history(card_world, abs((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y), card_world.xz);
	vec3 tint = pigment * (local_exposure ? COLOR.r : 1.0);
	ALBEDO = snowy_color(tint * mix(1.0, 0.86, surface.x), surface.y) * cloud_transmission(card_world);
	ROUGHNESS = 0.87;
}

#include "res://assets/shaders/environment/canopy_light.gdshaderinc"
