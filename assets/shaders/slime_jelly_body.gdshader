shader_type spatial;

// Island player with screen reflections off. Keep the same transparent pass
// and fully covered surface as the screen-reading version.
#define SLIME_WATER_RECEIVER
#define SLIME_BODY_ONLY
#include "res://assets/shaders/slime_jelly.gdshaderinc"
