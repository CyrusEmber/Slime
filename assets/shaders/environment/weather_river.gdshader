shader_type spatial;
#define RIVER_BANK
#include "res://assets/shaders/environment/crest_cascade.gdshaderinc"
uniform sampler2DArray crest_displacement : filter_linear, repeat_disable;
uniform bool has_waves = false;
#include "res://assets/shaders/environment/weather_solid.gdshaderinc"
