# Plan: Scripted Spin Roll (Option 1)

> Archived experiment. The scripted roll mode was removed. The eight-station playground is available in `scenes/playground.tscn`. The plan below records the original experiment.
> Related: `DESIGN.md` §4, `docs/implementation.md` §2.

## 1. Flat-floor prototype

Find out whether feeding spin into the existing `SoftBody3D` makes the slime look and feel like it rolls. Use the flat floor in `scenes/test_room.tscn`. Pick a path clear of the box and put a temporary visible marker on a tracked mesh vertex so rotation is easy to see. The test room layout stays available for the existing headless tests.

Bind `roll` to physical Shift (keycode 4194325, device −1). Apply spin while Shift and a movement direction are held and the slime is grounded. Stop applying spin on release, loss of contact, or the frame a jump starts. With roll inactive, use the existing movement controller. During the trial, skip its central movement impulse while spin is active so it cannot drive or brake forward travel.

## 2. Spin field

Sample vertex positions once per physics frame and average them for the center. Seed the previous positions and center from the first sample. For each vertex, target velocity relative to the body center:

```text
axis = UP × normalized_move_dir
angular_speed = roll_speed / rest_radius
target = angular_speed * (axis × (p - center))
center_velocity = (center - previous_center) / delta
relative_velocity = (p - previous_p) / delta - center_velocity
dv = limit_length(target - relative_velocity, roll_accel * delta)
impulse = dv * (total_mass / point_count)
```

The controller uses a rim speed of 3 m/s, a rest radius of 0.5 m, and an acceleration cap of 40 m/s². The initial 6 m/s trial spun faster than it traveled and lifted farther off the floor. Ground friction should turn the spin into travel. If points dig into the floor, use their distance to the contact plane to select near-contact points and limit the correction into the floor. Keep the tangential correction so it can produce traction.

## 3. Decide whether to continue

- On the flat floor, compare Shift + direction with ordinary movement. Look for the marker rotating in the direction of travel and for the slime to move without obvious skating, hopping, or tearing.
- Try Shift alone at rest, release Shift mid-roll, and jump while holding it. Check that the spin drive stops when inactive and that movement and jumping still respond normally.
- Rerun the existing movement, landing, bounce, poke, and push checks. If the visual result is ambiguous, compare runs with the same movement impulse settings and the spin field enabled in only one run. Measure signed rotation about the roll axis across several vertices after subtracting center motion. Ordinary movement speed alone cannot establish rolling.

If a small tuning pass still produces slide or wobble, record the reproduction and stop. Use the fallback criteria in `DESIGN.md` §5 to decide whether to pursue a custom XPBD solver with shape matching and rotation extraction.

## 4. Ramp trial

Open `scenes/roll_slope.tscn` to try the 15° ramp. With Shift held and no movement input, use gravity projected onto the contact plane as the downhill direction. Treat a negligible projection as zero so Shift alone stays idle on flat ground. Use the ground normal for the roll axis and compare speed along the ramp with spin enabled and disabled from the same starting pose. Measure penetration perpendicular to the ramp.

From the same near-rest spawn, the slime traveled 5.26 m in three seconds with Shift held and 4.45 m without it. The final downhill speeds were 1.95 m/s with Shift and 2.46 m/s without Shift.

The full course is in `scenes/playground.tscn`. Use R to reset and 1–8 to try individual stations. Ctrl with a direction lets the slime compress through the slot and tunnel. See `docs/implementation.md` §5 for measurements.
