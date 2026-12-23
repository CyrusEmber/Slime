## Why

The wet town paving already has a low roughness response, but it does not reflect the nearby player slime. A bounded screen-space pass can add this local detail at a small cost.

## What Changes

Keep Forward+ SSR for visible scene objects. Add a separate screen-space character buffer to recover the soft player on wet kingdom paving. Offer a separate opt-in refresh mode for the Island water mirror. Preserve its default, resolution and clipping.

Use the existing weather history to distinguish damp stone, thin films and puddles. Let rain and grounded player contacts disturb reflections locally.
