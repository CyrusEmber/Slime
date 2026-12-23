// Only the generated street blocks carry a paving marker and relative height.
varying flat vec2 paving_data;
instance uniform float street_paving : instance_index(7) = 0.0;
instance uniform vec4 street_wave_a : instance_index(8) = vec4(0.0);
instance uniform vec4 street_wave_b : instance_index(9) = vec4(0.0);
instance uniform vec4 street_wave_c : instance_index(10) = vec4(0.0);

// A damped wave packet. The two slopes bend a reflection in opposite directions.
vec2 street_wave(vec2 offset, float front, float width, float amplitude) {
	float r = length(offset);
	float u = (r - front) / width;
	return offset / max(r, 0.001) * (amplitude * u * exp(-u*u));
}

vec2 contact_wave(vec2 p, vec4 event_data) {
	if (event_data.w <= 0.0) { return vec2(0.0); }
	float t = event_data.z;
	float force = event_data.w * (1.0 - smoothstep(0.07, 0.82, t));
	return street_wave(p - event_data.xy, 0.14 + 1.22*t, 0.052 + t*0.022, force);
}

vec3 street_water(vec2 p, float height, float wet, float snow) {
	// Fixed depressions retreat along the same contours when the surface dries.
	float basin = 0.62*snow_grain(p*1.42) + 0.25*snow_grain(p*4.8) + 0.13*snow_grain(p*15.4);
	float level = wet - (0.49 + 0.77*basin + 0.28*height);
	float film = smoothstep(0.35, 0.94, wet);
	float pool = smoothstep(-0.024, 0.033, level);
	float water = (0.14*film + 0.86*pool) * (1.0-smoothstep(0.0,0.2,snow));
	vec2 slope = vec2(0.0);
	float pixel = length(fwidth(p));
	if (water > 0.02 && pixel < 0.07) {
		slope = contact_wave(p, street_wave_a) + contact_wave(p, street_wave_b) + contact_wave(p, street_wave_c);
		if (weather_precipitation.x > 0.0) {
			vec3 hit;
			vec3 drop = drop_impact(p*6.0, hit);
			float fade = (1.0-smoothstep(0.12,0.87,drop.z)) * step(hit.z,weather_precipitation.x);
			fade *= 1.0-smoothstep(0.008,0.032,pixel);
			float edge = min(min(hit.x,1.0-hit.x),min(hit.y,1.0-hit.y));
			slope += street_wave(drop.xy, drop.z*(0.24+0.53*edge), 0.058+pixel*2.0, 0.23*fade);
		}
		slope *= (1.0-smoothstep(0.035,0.07,pixel))*water;
	}
	return vec3(slope,water);
}
