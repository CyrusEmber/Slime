// Gerstner wave sum — mirrors scripts/environment/water_waves.gd exactly.
// Uniforms passed from the host shader:
//   wave_a  = vec3(dir.x, dir.y, k)         wave A
//   wave_a2 = vec3(amp*steep/k, amp, c)      wave A derived
//   wave_b  / wave_b2                        wave B
//   wave_c  / wave_c2                        wave C
//   water_phase                              injected time (seconds)

vec3 gerstner_offset(vec3 wa, vec3 wa2, vec2 p, float t) {
    float f = wa.z * (wa.x * p.x + wa.y * p.y - wa2.z * t);
    return vec3(wa.x * wa2.x * cos(f),
                wa2.y * sin(f),
                wa.y * wa2.x * cos(f));
}

vec3 gerstner_normal_contrib(vec3 wa, vec3 wa2, vec2 p, float t) {
    float f = wa.z * (wa.x * p.x + wa.y * p.y - wa2.z * t);
    // Vertical slope is the derivative of amplitude * sin(k * distance).
    float slope = wa2.y * wa.z * cos(f);
    return vec3(-wa.x * slope,
                0.0,
                -wa.y * slope);
}

vec3 water_offset(vec2 p, float t,
        vec3 wa, vec3 wa2,
        vec3 wb, vec3 wb2,
        vec3 wc, vec3 wc2) {
    return gerstner_offset(wa, wa2, p, t)
         + gerstner_offset(wb, wb2, p, t)
         + gerstner_offset(wc, wc2, p, t);
}

vec3 water_normal(vec2 p, float t,
        vec3 wa, vec3 wa2,
        vec3 wb, vec3 wb2,
        vec3 wc, vec3 wc2) {
    vec3 d = gerstner_normal_contrib(wa, wa2, p, t)
           + gerstner_normal_contrib(wb, wb2, p, t)
           + gerstner_normal_contrib(wc, wc2, p, t);
    return normalize(vec3(d.x, 1.0, d.z));
}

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
