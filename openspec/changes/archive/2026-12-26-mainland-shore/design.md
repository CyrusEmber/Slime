The field owns the signed ocean boundary, including the two terrain noise terms. Course audio uses it for surf and a quieter offshore floor. Weather owns rain and wind. Music keeps its existing inputs.

The render thread reuses the fixed resolution Beach solver. A moving region samples the same triangular bed as mainland collision. Changing region or editing the mainland invalidates local history. A wide margin limits resets during ordinary walking. The original island depth map remains in world space.

The bridge and harbour generators publish actual pile positions. The effects system tracks one near pile and one low beach point. Crest adds at most two centre samples to an existing query batch at 10 Hz after physics requests. The effects system compares successive measurements at the same point. Playback has no music dependency.
