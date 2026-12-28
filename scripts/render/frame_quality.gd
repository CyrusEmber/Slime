extends RefCounted

## Presentation only. One sample per drawn frame, never per physics step.
## Values picked in the menu stay intact. Only the effective level changes.
enum Mode { MANUAL, RESOLUTION, QUALITY, BOTH, TEMPORAL, TEMPORAL_AUTO }
const TARGET_MS := 1000.0 / 60.0
const WINDOW := 30
const SETTLE := 45
const DOWN := 2
const UP := 6
const SCALES := [0.875, 0.75, 2.0 / 3.0]

var mode := Mode.MANUAL
var automatic := false
var temporal := false
var level := 0
var changes := 0
var last_ms := 0.0
var _levels: Array[Vector2] = []
var _frames := 0
var _total := 0.0
var _high := 0
var _low := 0
var _settle := 0
var _missing := 0


func configure(request: int, scale: float, msaa: int, height: int, supported: bool, locked: bool) -> void:
	mode = request as Mode
	if locked or request < Mode.MANUAL or request > Mode.TEMPORAL_AUTO:
		mode = Mode.MANUAL
	if mode in [Mode.TEMPORAL, Mode.TEMPORAL_AUTO] and not supported:
		mode = Mode.MANUAL
		scale = 1.0
	temporal = mode in [Mode.TEMPORAL, Mode.TEMPORAL_AUTO]
	if temporal:
		scale = minf(scale, 0.75)
	var resolution := mode in [Mode.RESOLUTION, Mode.BOTH, Mode.TEMPORAL_AUTO]
	var quality := mode in [Mode.QUALITY, Mode.BOTH, Mode.TEMPORAL_AUTO]
	_levels.assign([Vector2(scale, msaa)])
	if resolution:
		for ratio: float in SCALES:
			if ratio < scale and height * ratio >= 720.0:
				_levels.append(Vector2(ratio, msaa))
	if quality and msaa == Viewport.MSAA_4X:
		_levels.append(Vector2(_levels.back().x, Viewport.MSAA_2X))
	automatic = _levels.size() > 1
	level = 0
	changes = 0
	last_ms = 0.0
	_missing = 0
	_reset()


func forget_load() -> void:
	_missing = 0
	_reset()


func scale() -> float:
	return _levels[level].x


func samples() -> Viewport.MSAA:
	return int(_levels[level].y) as Viewport.MSAA


func _reset() -> void:
	_frames = 0
	_total = 0.0
	_high = 0
	_low = 0
	_settle = SETTLE


## The renderer may report zero until timestamps arrive. Never treat it as spare capacity.
func sample(ms: float) -> bool:
	if not automatic:
		return false
	if _settle > 0:
		_settle -= 1
		return false
	if not is_finite(ms) or ms <= 0.0:
		_missing += 1
		if _missing == 4 * WINDOW:
			automatic = false
			level = 0
			return true
		return false
	_missing = 0
	_total += minf(ms, TARGET_MS * 2.0)
	_frames += 1
	if _frames < WINDOW:
		return false
	last_ms = _total / _frames
	_frames = 0
	_total = 0.0
	_high = _high + 1 if last_ms > TARGET_MS * 1.05 else 0
	_low = _low + 1 if last_ms < TARGET_MS * 0.72 else 0
	if _high >= DOWN and level + 1 < _levels.size():
		level += 1
	elif _low >= UP and level > 0:
		level -= 1
	else:
		return false
	_reset()
	changes += 1
	return true
