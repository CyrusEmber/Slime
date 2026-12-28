shader_type spatial;
render_mode cull_disabled;
#include "res://assets/shaders/dragon_pose.gdshaderinc"

instance uniform float phase = 0.0;
instance uniform float alert = 0.0;
instance uniform float fold = 0.0;
varying vec3 local;

void vertex() {
	local = VERTEX;
	VERTEX = pose_at(VERTEX_ID, phase);
	float head = smoothstep(4.0, 14.0, local.z);
	VERTEX.y += alert * head * 4.0;
	float wing = smoothstep(5.0, 14.0, abs(local.x));
	VERTEX.x *= 1.0 - fold * wing * 0.8;
	VERTEX.z -= fold * wing * 8.0;
}

void fragment() {
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	NORMAL = n.z < 0.0 ? -n : n;
	bool membrane = UV.x > 0.5 && UV.x < 1.5;
	bool eye = UV.x > 1.5 && UV.x < 2.5;
	float distant = smoothstep(350.0, 1400.0, length(VERTEX));
	ALBEDO = membrane ? vec3(0.19,0.018,0.009) : vec3(0.038,0.048,0.068);
	ALBEDO *= 1.0 - 0.48 * distant;
	ROUGHNESS = 0.66;
	METALLIC = membrane ? 0.0 : 0.24;
	float heat = 0.0;
	if (UV.x > 2.5 || UV.y < 4.0) {
		float x = abs(local.x);
		float pulse = sin(0.86*x - phase*12.566);
		float vein = abs(sin(x*1.4 + sin(local.z*2.0) + local.y*1.8));
		float rim = 0.55 + 0.18*pulse + distant*min(3.2,length(VERTEX)*0.0012);
		heat = membrane ? 1.0-smoothstep(0.0,rim,UV.y)
			: 1.0-smoothstep(0.03,0.47+0.13*pulse,vein);
		if (!membrane) {
			// Resolve subpixel lava cracks into a continuous, warm leading edge.
			heat = mix(heat, 0.54 + 0.06*pulse, distant);
		}
	}
	EMISSION = eye ? vec3(6.0,2.1,0.025) : vec3(4.5,0.53,0.012)*heat;
}
