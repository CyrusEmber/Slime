## Context

Create a runtime Node3D in play only. Track the player's world center independently of heading and body roll. Keep the ground trail and colony slots in [companion.gd](../../../../scripts/slime_forms/companion.gd) unchanged.

## Goals / Non-Goals

Evaluate flight and readability during normal play. No rigid body, pathfinding, authored model, subscene, inventory integration or death-site persistence.

## Decisions

### Interpolate velocity on physics ticks

Clamp the current horizontal separation to the player radius plus 0.22–0.58 m, preserving the bearing. Inside that band only the height needs correction. Use a diagonal fallback for coincident centers and recovery from long distances. Apply idle bob to the visual child only. Use the full 3D offset for pursuit, including dives.

```gdscript
var offset := anchor - global_position
var desired := (offset * approach_gain).limit_length(max_speed)
var braking := velocity.dot(desired - velocity) < 0.0
var rate := brake_rate if braking else acceleration_rate
var weight := 1.0 - exp(-rate * delta)
velocity = velocity.lerp(desired, weight)
global_position += velocity * delta
```

The speed cap limits long chases. The target speed falls with remaining distance, so braking starts before arrival. Opposing motion uses the braking rate until the heading reverses. Use positive rates in inverse seconds. Start with braking at least four times the approach gain to damp straight-line settling, then check discrete ticks in play. Tune one parameter at a time. Use lens deformation for the soft rebound.

Before stepping, handle respawn or excessive separation once by moving to the fresh anchor, clearing velocity and deformation history, and triggering a short refraction pulse. Keep recovery outside ordinary jump and dive distances. Advance all phases with unpaused simulation time.

### Draw a lens on a camera-facing QuadMesh

Leave margin for peak deformation. Disable shadow casting and retain depth testing. Transform centered UVs by the inverse stretch and breathing scale `1 + 0.05 * sin(TAU * seconds / 4)`. Use the same disk for coverage, reconstructed sphere normals and screen offset. Project travel onto the camera plane for stretch and ease back to a sphere after compression.

Follow the depth guards in [slime_jelly.gdshaderinc](../../../../assets/shaders/slime_jelly.gdshaderinc). Reduce offsets at screen boundaries or foreground samples. Mask a short Fresnel arc by angle and time, splitting RGB samples radially only during a pulse. Use two fading shader highlights for a glance.

Space the two centers 0.30 diameters apart. During a glance, compress both highlights vertically over 95 ms, then open them over 95 ms. Dim the halo as they close. At rest, alternate left and right glances with a varying turn angle. Rotate the eye line and prism arc together while keeping the light reflection anchored. Leave gaze and dispersion on independent timers.

## Risks / Trade-offs

[Godot screen textures](https://docs.godotengine.org/en/stable/tutorials/shaders/screen-reading_shaders.html) omit transparent geometry. Check water and player overlap in matched views. If the lens exposes the wrong background, reduce distortion and coverage there while retaining the faint rim. A non-colliding follower can cross scenery. Verify opaque occlusion and recovery after narrow passages.

## Playback measurements

The follow-up optical pass (`space_sharp15c`) narrowed the Fresnel rim and concentrated the glint. Refraction now varies from 0.73 near the center to 0.61 before the edge fade. The subsequent flight pass (`space_roam15b`) recorded a 25.37 ms median viewport GPU time and the same 0.3325–0.3675 m diameter range. The companion changed her gaze and tilted her eyes while idle. During reversal she briefly overlapped the player in projection before settling on the other side. The four cardinal positions at 0.9 m each passed the no-horizontal-correction check.

Local runs on 2026-12-15 used Godot 4.7.2 Forward+, D3D12 and an RTX 3060 Ti at 1920×1080. Labels below live under `screenshots/islet/`.

- `space_base15` and `space_pairs15` measured median viewport GPU times of 25.76 and 25.41 ms in the same idle view. Single runs cannot isolate the cost of the lens.
- `space_blink15` recorded eight seconds of idle animation and five seconds of lateral travel. The diameter driven by the shader ranged from 0.3325 to 0.3675 m. The close view shows approximately 41 pixels between eye centers, open at frame 12 and flattened at frame 22 after the camera cut.
- `space_pairs15` includes paused pairs with the lens visible and hidden. The rock occludes the lens. The sea remains visible through it underwater. Underwater coverage is attenuated because the screen copy lacks transparent water. The overlapping player remains visible without true refraction of its transparent surface.
- `test_space_slime.gd` checked velocity interpolation at 60 and 120 Hz. In a charged jump at 60 Hz the player rose 0.774 m and the follower rose 0.684 m, peaking 14 ticks later. Pause, blink, recovery, respawn and colony independence passed.
