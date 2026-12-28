shader_type spatial;

// Publish the reflective skin's depth with its colour before Crest samples it.
render_mode depth_draw_always;
#define SLIME_WATER_RECEIVER
#define SLIME_SCREEN_REFLECTION
#include "res://assets/shaders/slime_jelly.gdshaderinc"
