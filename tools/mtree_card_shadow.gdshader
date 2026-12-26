shader_type spatial;
render_mode cull_disabled, unshaded;

#include "res://assets/shaders/environment/plant_surface.gdshaderinc"
uniform sampler2D sprays : filter_linear_mipmap, repeat_disable;
uniform bool reference_bias = false;

void vertex() {
	vec3 center = CUSTOM0.xyz;
	if (!reference_bias) {
		center += wind_offset(MODEL_MATRIX, center, bark_weight(center.y), 0.18, 0.92);
	}
	vec3 lamp = (MODELVIEW_MATRIX * vec4(center, 1.0)).xyz;
	float width = CUSTOM0.w * length(MODEL_MATRIX[0].xyz);
	vec3 toward = PROJECTION_MATRIX[3][3] > 0.5 ? vec3(0.0, 0.0, 1.0) : -normalize(lamp);
	float c = dot(normalize(MODELVIEW_NORMAL_MATRIX * CUSTOM1.xyz), toward);
	vec2 limits = reference_bias ? vec2(0.30, 1.0) : vec2(0.22, 0.65);
	float bias = c > 0.0 ? min(limits.y, limits.x * sqrt(max(0.0, 1.0 - c*c)) / c) : 0.0;
	vec3 point = lamp + width * (vec3(UV - 0.5, 0.0) - toward * bias);
	POSITION = PROJECTION_MATRIX * vec4(point, 1.0);
}

void fragment() {
	vec2 atlas = vec2((UV.x + UV2.x) * 0.5, UV.y * (2.0 / 3.0));
	float mask = reference_bias ? textureLod(sprays, atlas, 0.0).a : texture(sprays, atlas).a;
	if (mask < 0.50) { discard; }
}
