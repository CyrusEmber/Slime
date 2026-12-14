extends RefCounted

const SAVE_PATH := "user://sea_profiles.json"
const SCALARS := ["wind", "spread", "swell", "clarity", "glow", "current", "whitecaps"]
const BANDS := 14

var _path: String
var presets: Dictionary
var overrides := {}
var active: String
var target: Dictionary
var state: Dictionary
var _start: Dictionary
var _duration := 0.0
var _time := 0.0
var _changed := false


func _init(config: Dictionary, interactive: bool, path := SAVE_PATH) -> void:
	_path = path
	presets = config.profiles
	active = config.default
	if interactive and FileAccess.file_exists(_path):
		var saved = JSON.parse_string(FileAccess.get_file_as_string(_path))
		if saved is Dictionary and presets.has(saved.get("active")) and saved.get("profiles") is Dictionary:
			active = saved.active
			overrides = saved.profiles
	var requested := OS.get_environment("SLIME_SEA_PROFILE")
	select(requested if presets.has(requested) else active, 0.0)


func select(id: String, duration: float, reset := false) -> void:
	active = id
	var config: Dictionary = presets[id]
	target = config.duplicate(true)
	target.seed = 1234
	target.layers = 3
	target.swell = 1.0
	target.gain = []
	target.mute = []
	target.chop = []
	for i in BANDS:
		target.gain.append(0.0)
		target.mute.append(false)
		target.chop.append(config.sharpness)
	if reset:
		overrides.erase(id)
	elif overrides.get(id) is Dictionary:
		var saved: Dictionary = overrides[id]
		for key in saved:
			if key in ["gain", "chop", "mute"]:
				if saved[key] is Array and saved[key].size() == BANDS:
					for i in BANDS:
						var value = saved[key][i]
						if key == "mute" and value is bool:
							target[key][i] = value
						elif key != "mute" and value is float and is_finite(value):
							target[key][i] = clampf(value, -24, 12) if key == "gain" else clampf(value, 0, 1.8)
			elif (key in SCALARS or key in ["seed", "layers", "direction"]) and saved[key] is float and is_finite(saved[key]):
				target[key] = saved[key]
		target.layers = clampi(int(target.layers), 2, 3)
	_duration = duration
	_time = 0.0
	if duration <= 0.0:
		state = target.duplicate(true)
		_changed = true
	_start = state.duplicate(true)


func change(key: String, value: Variant, band := -1) -> void:
	_start = state.duplicate(true)
	if band < 0:
		target[key] = value
	else:
		target[key][band] = value
	_duration = 0.20
	_time = 0.0


func advance(delta: float) -> bool:
	if _time >= _duration:
		var dirty := _changed
		_changed = false
		return dirty
	_time = minf(_time + delta, _duration)
	var t := smoothstep(0.0, _duration, _time)
	for key in SCALARS:
		state[key] = lerpf(_start[key], target[key], t)
	state.direction = rad_to_deg(lerp_angle(deg_to_rad(_start.direction), deg_to_rad(target.direction), t))
	for i in BANDS:
		var start: float = 0.0 if _start.mute[i] else _start.rms[i] * db_to_linear(_start.gain[i])
		var end: float = 0.0 if target.mute[i] else target.rms[i] * db_to_linear(target.gain[i])
		state.rms[i] = sqrt(lerpf(start * start, end * end, t))
		state.gain[i] = 0.0
		state.mute[i] = false
		state.chop[i] = lerpf(_start.chop[i], target.chop[i], t)
	if _time == _duration:
		state = target.duplicate(true)
	return true


func save() -> bool:
	var file := FileAccess.open(_path, FileAccess.WRITE)
	if not file:
		return false
	overrides[active] = target.duplicate(true)
	file.store_string(JSON.stringify({"active": active, "profiles": overrides}))
	return true
