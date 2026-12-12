// Reconstruct view-space position from depth texture sample.
// d: raw depth value from hint_depth_texture (do NOT remap).
vec3 position_from_depth(vec2 uv, float d, mat4 inv_proj) {
    vec4 view = inv_proj * vec4(uv * 2.0 - 1.0, d, 1.0);
    return view.xyz / view.w;
}

// Underwater absorption path length from camera to scene point.
// cam_w: camera world position. w: fragment world position.
// Returns 0 when entirely above water.
float underwater_path_length(vec3 cam_w, vec3 w, float water_level) {
    float denom = w.y - cam_w.y;
    float t0 = 0.0;
    if (cam_w.y >= water_level && w.y < water_level && abs(denom) > 1e-5)
        t0 = (water_level - cam_w.y) / denom;
    if (w.y >= water_level)
        return 0.0;
    return length(w - (cam_w + (w - cam_w) * t0));
}
