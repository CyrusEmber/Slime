shader_type spatial;
#define HERO1_SOLID
#define HERO1_INLAY
uniform sampler2D gold_mask : filter_linear_mipmap_anisotropic, repeat_disable;
#include "res://assets/shaders/environment/weather_solid.gdshaderinc"
