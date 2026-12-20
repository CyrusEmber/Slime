shader_type spatial;
#define HERO1_SOLID
#define HERO1_INLAY
#define HERO1_INLAY_DETAIL
uniform sampler2D gold_mask : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D object_normal : filter_linear_mipmap_anisotropic, repeat_disable;
#include "res://assets/shaders/environment/weather_solid.gdshaderinc"
