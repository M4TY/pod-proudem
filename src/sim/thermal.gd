class_name Thermal
extends RefCounted
## Shared thermal accumulator: heat = max(0, heat + (k^2 - k0^2) * dt), trips at heat >= limit.


static func advance(heat: float, k: float, k0: float, dt: float) -> float:
	return maxf(0.0, heat + (k * k - k0 * k0) * dt)


## Time until heat reaches limit at constant k; INF when k <= k0.
static func time_to_limit(heat: float, k: float, k0: float, limit: float) -> float:
	if k <= k0:
		return INF
	return maxf(0.0, limit - heat) / (k * k - k0 * k0)
