// Mean velocity and coherent gust travel are in world metres and seconds.
global uniform vec4 weather_wind;
global uniform vec2 weather_travel;
global uniform vec4 weather_bend;

float gust_at(vec2 anchor, vec2 direction) {
	float phase = dot(anchor - weather_travel, direction);
	return 1.0 + weather_wind.z * (0.5 + 0.5 * sin(phase * 1.65 + sin(phase * 0.73)));
}

vec2 moving_air(vec2 anchor) {
	vec2 v = weather_wind.xy;
	return v * gust_at(anchor, v / max(0.001, length(v)));
}

vec3 wind_displacement(vec2 anchor, float height, float weight, float response, float stiffness) {
	vec2 v = mix(weather_bend.zw, weather_bend.xy, smoothstep(0.25, 0.82, stiffness));
	float speed = length(v);
	vec2 direction = v / max(0.001, speed);
	float amount = speed / (speed + 7.0) * gust_at(anchor, direction);
	float flutter = sin(weather_wind.w * 6.6 + dot(anchor, vec2(2.4, 3.2)) + height * 6.0);
	vec2 push = direction + vec2(-direction.y, direction.x) * flutter * 0.12;
	float bend = min(0.225, weight * amount * response * (1.0 - stiffness * 0.44));
	return vec3(push.x, -0.13 * amount, push.y) * bend;
}

vec3 wind_offset(mat4 model, vec3 p, float weight, float response, float stiffness) {
	return inverse(mat3(model)) * wind_displacement(model[3].xz, p.y, weight, response, stiffness);
}
