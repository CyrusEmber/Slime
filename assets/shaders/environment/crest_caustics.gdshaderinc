uniform sampler2D crest_caustics_pattern : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D crest_normals_pattern : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool _Crest_CausticsEnabled;
uniform bool _Crest_CausticsForceDistortion;
uniform float _Crest_CausticsDistortionStrength;
uniform float _Crest_CausticsDistortionScale;
uniform float _Crest_CausticsScrollSpeed;
uniform float _Crest_CausticsTextureScale;
uniform float _Crest_CausticsTextureAverage;
uniform float _Crest_CausticsStrength;
uniform float _Crest_CausticsFocalDepth;
uniform float _Crest_CausticsDepthOfField;
uniform float crest_time;
uniform float _Crest_CausticsMotionBlur;

vec3 caustics(vec3 receiver, float surface_y, float scene_z, float visibility, float blur, bool underwater) {
	float d = surface_y - receiver.y;
	if (d <= 0.0 || sun_direction.y <= 0.0) { return vec3(1.0); }
	float mip = log2(max(scene_z, 0.00001)) + abs(d - _Crest_CausticsFocalDepth) / _Crest_CausticsDepthOfField + blur;
	vec2 surface_xz = receiver.xz + sun_direction.xz * d / (4.0 * sun_direction.y);
	vec2 p = surface_xz * 10.0 / max(_Crest_CausticsTextureScale, 0.00001);
	float t = crest_time * _Crest_CausticsScrollSpeed;
	vec2 uv0 = p + vec2(0.044 * t + 17.16, -0.169 * t);
	// Crest 5.10 Standalone enables shifting origin, with zero offset on the island.
	vec2 uv1 = p + vec2(0.248, 0.117) * t;
	if (underwater || _Crest_CausticsForceDistortion) {
		vec2 uv = surface_xz * 10.0 / max(_Crest_CausticsDistortionScale,0.00001);
		vec2 distortion = (texture(crest_normals_pattern,uv).rg*2.0-1.0)*_Crest_CausticsDistortionStrength;
		uv0 += 1.30*distortion;
		uv1 += 1.77*distortion;
	}
	vec3 avg = 0.5 * (textureLod(crest_caustics_pattern, uv0, mip).rgb + textureLod(crest_caustics_pattern, uv1, mip).rgb);
	return 1.0 + _Crest_CausticsStrength * visibility * (avg - _Crest_CausticsTextureAverage);
}

vec3 flowing_caustics(vec3 pos, float height, float depth, float visibility, vec2 flow, bool underwater) {
	if (all(equal(abs(flow) + fwidth(flow), vec2(0.0)))) {
		return caustics(pos, height, depth, visibility, 0.0, underwater);
	}
	vec2 offsets = fract(vec2(crest_time, crest_time + 0.5));
	float weight = 1.0 - abs(2.0 * offsets.x - 1.0);
	float blur = length(flow) * _Crest_CausticsMotionBlur;
	vec3 drift = vec3(flow.x, 0.0, flow.y);
	return mix(caustics(pos - drift * offsets.y, height, depth, visibility, blur, underwater),
			caustics(pos - drift * offsets.x, height, depth, visibility, blur, underwater), weight);
}
