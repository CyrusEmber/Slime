## Why

Polished metal and wet streets need local reflected geometry and light sources that track a moving camera. Keep the original sky and baked plate response available for misses.

## What Changes

Add an independent reflection bit to the existing F3 ray menu. Trace one specular bounce in the main Vulkan device, using the current camera and actual world geometry. Verify the switch, moving views, fallback and cost.
