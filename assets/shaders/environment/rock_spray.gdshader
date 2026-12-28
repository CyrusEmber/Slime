shader_type particles;
render_mode disable_force, disable_velocity;

uniform vec3 wind;

// CUSTOM holds diameter, launch height, drag coefficient and opacity.
void process() {
	VELOCITY.xz = mix(VELOCITY.xz, wind.xz, 1.0 - exp(-CUSTOM.z * DELTA));
	VELOCITY.y -= 9.81 * DELTA;
	TRANSFORM[3].xyz += VELOCITY * DELTA;
	float height = TRANSFORM[3].y - CUSTOM.y;
	// RGB carries signed flight velocity to the billboard for view-dependent stretch.
	COLOR.rgb = clamp(0.5 + VELOCITY / 16.0, vec3(0.0), vec3(1.0));
	COLOR.a = CUSTOM.w * smoothstep(-0.03, 0.09, height);
	if (height < -0.03) {
		ACTIVE = false;
	}
}
