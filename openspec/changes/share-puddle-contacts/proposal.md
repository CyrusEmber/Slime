## Why

The city street reacts to a single player with identical circular ripples. Other
pooled surfaces and the existing foot contacts need the same action response.

## What Changes

- Reuse the nearby contact pass for grounded footsteps and sliding bodies.
- Record size, speed, travel direction and impact strength for short-lived GPU waves.
- Gate water displacement with the existing local pool coverage on paving and terrain.

## Impact

This changes play rendering only. Keep the grass response, movement, weather,
surface drying, deep water and AI behavior intact.
