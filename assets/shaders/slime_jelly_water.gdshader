shader_type spatial;

// The water reads the character from the opaque scene buffer.
#define SLIME_WATER_RECEIVER
#define SLIME_SCREEN_REFLECTION
#include "res://assets/shaders/slime_jelly.gdshaderinc"
