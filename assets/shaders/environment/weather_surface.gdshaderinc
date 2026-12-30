// Shared exposure and response for the island's opaque materials.
global uniform float world_wetness;
#include "res://assets/shaders/render/cloud_shadow.gdshaderinc"
#include "res://assets/shaders/environment/weather_snow.gdshaderinc"
uniform vec3 weather_history = vec3(-1.0, 0.0, -1.0);
uniform float wet_darkening = 0.0;
uniform float snow_retention = 0.0;
uniform float snow_slope = 90.0;
uniform float wind_response = 0.0;
uniform float wind_stiffness = 0.5;
#ifdef FIXED_SURFACE
const float weather_submerged = 0.0;
const vec4 receiver_weather = vec4(-1.0);
#else
instance uniform float weather_submerged : instance_index(11) = 0.0;
instance uniform vec4 receiver_weather : instance_index(12) = vec4(-1.0, 0.0, 0.0, 0.0);

#endif
#ifdef WEATHER_SOLID
// A multi-surface assembly shares the treatment within one wearer.
uniform vec4 wearer_weather = vec4(-1.0);
#endif
vec4 weather_receiver() {
#ifdef WEATHER_SOLID
	if (wearer_weather.x >= 0.0) { return wearer_weather; }
#endif
	return receiver_weather;
}

float weather_exposure(vec3 world_point) {
	if (weather_submerged > 0.5) { return 0.0; }
	return open_sky(world_point);
}

vec2 surface_history(vec3 world_point, float up, vec2 anchor) {
	vec3 history = weather_history;
	vec4 receiver = weather_receiver();
	if (receiver.x >= 0.0) {
		history = receiver.xyw;
	} else {
		if (history.x < 0.0) { history = vec3(world_wetness, 0.0, world_wetness); }
		history *= weather_exposure(world_point);
	}
	return snow_sample(history, world_point.y, up, anchor, snow_slope, snow_retention);
}
