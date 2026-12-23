shader_type spatial;
// Refraction supplies the background color, so nearer gel can fully cover deeper folds.
render_mode depth_draw_always;

#define SLIME_SCREEN_REFLECTION
#include "res://assets/shaders/slime_jelly.gdshaderinc"
