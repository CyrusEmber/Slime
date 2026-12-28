Actor poses own world-space sole positions and reach. A camera-local field collects the
nearest contacts after animation. Two lookups per nearby vertex keep shader work bounded
as populations grow. Both grass materials apply the strongest local pressure after wind.
Only the blade length above a sole or body underside contributes to bending.
Clear the player's ground trail on takeoff and keep sampling the moving underside.
Puddle impulses still require support or a transition at the ground.
No actor queries grass or changes its decisions in response to rendering.

The field covers a 25.6 m square around the camera with 10 cm cells. Each cell
stores one planted and one lifted sample in separate halves of the same texture.
Within each half, distance relative to radius selects the nearest contact.
Meadow animals use the animated sole bone, support phase and species radius.
Workers use boot joints, sentries use foot bones and the static pilgrim uses
two stance offsets. Companion Slimes use their current ellipsoid axes.
The player keeps the existing independent four-sample trail.

Run `./verify.ps1 grass_contacts quadruped wildlife guard_contact settlement_routes movement companion_outing`.
The foot test covers overlap, animated lift, boot height, scale and removal.
