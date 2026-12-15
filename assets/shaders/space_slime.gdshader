shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;

uniform sampler2D scene_color : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
#include "res://assets/shaders/environment/crest_cascade.gdshaderinc"
uniform sampler2DArray crest_displacement : filter_linear, repeat_disable;
uniform bool has_surface = false;
uniform float radius;
uniform float margin;
uniform float water_level;
uniform float breath = 1.0;
uniform float pulse;
uniform float arc;
uniform vec2 eyes;
uniform vec3 look;
uniform float roll;
uniform vec4 motion;

varying vec2 gaze;
varying vec2 axis;

void vertex() {
	MODELVIEW_MATRIX = mat4(vec4(1.,0.,0.,0.), vec4(0.,1.,0.,0.), vec4(0.,0.,1.,0.), MODELVIEW_MATRIX[3]);
	gaze = (mat3(VIEW_MATRIX) * look).xy * vec2(1., -1.);
	axis = (mat3(VIEW_MATRIX) * motion.xyz).xy * vec2(1., -1.);
}

void fragment() {
	vec2 disk = (UV * 2.0 - 1.0) * margin / breath;
	vec2 p = disk * (1.0 + 0.45 * motion.w) - 1.4 * motion.w * axis * dot(disk, axis);
	float r = length(p);
	float aa = max(fwidth(r), 0.001);
	float coverage = 1.0 - smoothstep(1.0 - aa, 1.0, r);
	float z = sqrt(max(0.0, 1.0 - r*r));
	vec2 radial = p / max(0.001, r);
	vec2 radius_uv = 1.0 / (VIEWPORT_SIZE * max(0.0001, abs(dFdx(disk.x))));
	float bend = (0.73 - 0.12 * r * r + 0.23 * pulse) * smoothstep(0., 0.34, z);
	vec2 offset = -disk * radius_uv * bend;
	vec2 sample_uv = SCREEN_UV + offset;
	vec2 edge = min(sample_uv, 1.0 - sample_uv);
	float depth = textureLod(scene_depth, sample_uv, 0.0).r;
	vec4 scene = INV_PROJECTION_MATRIX * vec4(sample_uv * 2.0 - 1.0, depth, 1.);
	float safe = smoothstep(0.01, 0.1, VERTEX.z - scene.z / scene.w)
			* smoothstep(0.0, 0.012, min(edge.x, edge.y));
	sample_uv = SCREEN_UV + offset * safe;
	vec3 color = textureLod(scene_color, sample_uv, 0.0).rgb;
	vec2 right = vec2(cos(roll), sin(roll));
	vec2 down = vec2(-right.y, right.x);
	float sector = smoothstep(0.73, 0.97, dot(radial, 0.68 * right - 0.733 * down));
	float flash = arc * sector * smoothstep(0.77, 0.96, r);
	if (flash > 0.001) {
		vec2 split = radial * radius_uv * 0.055 * flash * safe;
		color.r = textureLod(scene_color, sample_uv - split, 0.).r;
		color.b = textureLod(scene_color, sample_uv + split, 0.).b;
		vec3 bands = (vec3(0.970, 0.932, 0.894) - r) / (0.022 + 0.36 * aa);
		color = mix(color, 2.4 * exp(-bands * bands), flash);
	}
	float rim = pow(1.0 - z, 6.0) * (1.0 - flash);
	float alignment = dot(vec3(p, z), normalize(vec3(-0.61, -0.64, 0.47)));
	float glint = smoothstep(0.995 - aa * 0.07, 0.999, alignment);
	color += vec3(0.84, 0.93, 1.0) * (rim * 0.48 + 1.65 * glint);

	// A glance focuses two points. Flatten both into short lines during a blink.
	vec2 relative = p - 0.38 * gaze;
	vec2 eye = vec2(dot(relative, right), dot(relative, down));
	eye.x = abs(eye.x) - 0.30;
	float halo = exp(-75.0 * dot(eye, eye));
	eye.y /= mix(0.15, 1.12, eyes.y);
	float light = 1.0 - smoothstep(0.047, 0.071 + aa, length(eye));
	color += vec3(0.87, 0.95, 1.0) * eyes.x * (light * 3.5 + halo * 0.48 * eyes.y);
	ALBEDO = color;
	// Reconstruct the front of the breathing sphere, not the billboard's centre plane.
	vec3 front = (INV_VIEW_MATRIX * vec4(VERTEX + vec3(0., 0., radius * breath * z), 1.)).xyz;
	float surface = water_level;
	if (has_surface) {
		vec3 lod = cascade(front.xz);
		vec2 rest = front.xz - sample_lod(crest_displacement, front.xz, lod).xz;
		surface += sample_lod(crest_displacement, rest, lod).y;
	}
	float height = front.y - surface;
	float dry = smoothstep(-0.014, 0.014, height);
	// The screen copy excludes transparent water. Keep the rendered sea behind the lens.
	vec4 hit = INV_VIEW_MATRIX * scene;
	float above = smoothstep(-0.08, 0.08, hit.y / max(hit.w, 0.00001) - water_level);
	float transmission = mix(0.055, 0.84, mix(1.0, above, safe));
	float highlights = rim + glint + flash + eyes.x * light;
	float visibility = mix(0.42 * exp(2.0 * min(height, 0.0)), 1.0, dry);
	ALPHA = coverage * visibility * clamp(mix(0.025, transmission, dry) + highlights, 0., 1.);
}
