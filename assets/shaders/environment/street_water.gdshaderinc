// Only the generated street blocks carry a paving marker and relative height.
varying flat vec2 paving_data;
// Unmarked scenery uses the natural surface. Zero disables pooling on paving.
instance uniform float street_paving : instance_index(7) = -1.0;
