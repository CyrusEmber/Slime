## Context

IslandWeather owns the simulation steps and take recorder. WeatherState already blends channels and schedules thunder. The day clock runs independently of weather Hold. The existing rainy profile resolves to fairly strong rain, so drizzle needs a lower rain target.

## Decisions

- Keep a small table of allowed next phases, weights, dwell ranges and blend durations in the weather settings. Reuse resolved presets with partial channel overrides for cloud buildup, drizzle, cold clearing and recovery. A dwell starts after its blend ends. Exclude zero-weight edges and reject invalid routes before play.
- Sample once at each decision using a dedicated random stream. Give ordinary new games a fresh weather sequence seed and expose it for reproduction. An explicit weather seed fixes the sequence. Leave island generation, lightning and particle random streams independent.
- Advance only on unheld weather simulation steps. Use the same transition path as manual changes without generating manual commands. Keep phase, remaining time, current targets and random state in the take snapshot. Log mode changes with the other timed inputs.
- Manual takeover cancels scheduled transitions at their current values. Returning to Auto selects a compatible continuation from the current air, including a recovery phase for unusual hand-edited mixtures. Preserve deposits and already scheduled thunder. Replay continues from the displayed weather on stop, while the day clock returns to the live hour.

## Risks

Frequent storms could obscure the return route. Start with clear conditions weighted most heavily, give severe weather a recovery period and inspect a seed that crosses dusk. Use accelerated test runs to find rare sequences, then judge warnings and readability at normal speed.
