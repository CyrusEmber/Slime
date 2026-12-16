uniform sampler2D crest_waterline : filter_linear, repeat_disable;
uniform vec2 crest_line_center;
uniform float crest_line_texel;

float line_height(vec2 at) {
	vec2 uv = (at - crest_line_center) / (vec2(textureSize(crest_waterline, 0)) * crest_line_texel) + 0.5;
	return water_level + textureLod(crest_waterline, uv, 0.0).r;
}

uniform float crest_view_depth;
uniform bool crest_underwater_enabled;

bool crest_submerged(vec4 near_view, mat4 inv_view) {
	vec3 p = (inv_view * vec4(near_view.xyz / near_view.w, 1.0)).xyz;
	return crest_underwater_enabled && (crest_view_depth > 2.0 ||
			(crest_view_depth >= -2.0 && p.y <= line_height(p.xz)));
}
