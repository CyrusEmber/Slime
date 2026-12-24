## Decisions
Bind a camera component to the existing hit signal at course setup. Project world impact direction onto the camera axes at contact. Use a vertical kick for depth so frontal hits remain readable without zooming. Move the image along the projected strike, then reverse and decay. Use pounce damage (proportional to impact energy) and counter charge for strength. Water hits use a lighter response.

Use Camera3D horizontal and vertical offsets. Keep the follow transform and movement basis untouched. Cap combined kicks and clear on travel or camera takeover.

## Verification
Use a fixed input club counter before and after. Check mirrored directions, oblique and head-on impacts, magnitude scaling, saturation, recovery and follow behavior.
