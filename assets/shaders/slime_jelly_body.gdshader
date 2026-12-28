shader_type spatial;

// Crest needs the deformed skin in opaque colour and depth before water draws.
#define SLIME_WATER_RECEIVER
#define SLIME_BODY_ONLY
#include "res://assets/shaders/slime_jelly.gdshaderinc"
