extends RefCounted

## Fixed spatial emitters only. Combat, movement, weather beds and music use
## their own clocks. Retiring a mixer playback must not restart its timeline.
const KEY := &"_spatial_voice"


class Voice:
	var sound: AudioStreamPlayer3D
	var start := 0.0
	var offset := 0.0
	var rate := 1.0
	var end := 0.0
	var loop := -1.0
	var physical := false
	var suspended := false
	var wanted := false
	var rank := 0.0
	var order := 0

	func bind(clip: AudioStream, now: float) -> void:
		start = now
		offset = 0.0
		rate = sound.pitch_scale
		end = clip.get_length()
		loop = -1.0
		if clip is AudioStreamWAV:
			if clip.loop_mode == AudioStreamWAV.LOOP_FORWARD:
				loop = float(clip.loop_begin) / clip.mix_rate
				if clip.loop_end > 0:
					end = minf(end, float(clip.loop_end) / clip.mix_rate)
		elif clip.loop:
			loop = clip.loop_offset

	func cursor(now: float) -> float:
		var at := offset + (now - start) * rate
		if loop >= 0.0 and at >= end:
			return loop + fposmod(at - loop, end - loop)
		return at


var limit := 16
var _bank: Dictionary[AudioStreamPlayer3D, Voice] = {}
var _eligible: Array[Voice] = []
var _expired: Array[Voice] = []
var _clock := 0.0
var _next_end := INF
var _dirty := true
var _last := Vector3.INF
var _safe_move := 0.0
var _serial := 0
var _audible := 0
var resumed := 0
var completed := 0


func configure(count: int) -> void:
	if limit != count:
		limit = count
		_dirty = true


## Unsupported seek modes keep the original physical playback.
func register(sound: AudioStreamPlayer3D) -> bool:
	var clip := sound.stream
	if not clip or not sound.is_inside_tree() or clip.get_length() <= 0.0:
		return false
	if clip is AudioStreamWAV:
		if clip.format == AudioStreamWAV.FORMAT_IMA_ADPCM or clip.loop_mode > AudioStreamWAV.LOOP_FORWARD:
			return false
	elif not (clip is AudioStreamOggVorbis or clip is AudioStreamMP3):
		return false
	if _bank.has(sound):
		return true
	var entry := Voice.new()
	entry.sound = sound
	entry.bind(clip, _clock)
	if entry.loop >= entry.end:
		return false
	entry.order = _serial
	_serial += 1
	_bank[sound] = entry
	sound.set_meta(KEY, self)
	sound.tree_exiting.connect(_remove.bind(sound), CONNECT_ONE_SHOT)
	_dirty = true
	return true


func stop(sound: AudioStreamPlayer3D) -> void:
	if _bank.has(sound):
		sound.tree_exiting.disconnect(_remove.bind(sound))
		_remove(sound)
	sound.stop()


func _remove(sound: AudioStreamPlayer3D) -> void:
	var entry := _bank.get(sound) as Voice
	if entry:
		_audible -= int(entry.physical)
		_bank.erase(sound)
		sound.remove_meta(KEY)
		_dirty = true


## The mixer edits pitch or replaces the clip while a source is out of range.
func retune(sound: AudioStreamPlayer3D, replaced: bool) -> void:
	var entry := _bank.get(sound) as Voice
	if not entry:
		return
	if replaced:
		entry.bind(sound.stream, _clock)
	else:
		entry.offset = entry.cursor(_clock)
		entry.start = _clock
		entry.rate = sound.pitch_scale
	_dirty = true


func _nearer(a: Voice, b: Voice) -> bool:
	return a.rank < b.rank or (a.rank == b.rank and a.order < b.order)


func advance(listener: Vector3, elapsed: float) -> void:
	if _bank.is_empty():
		return
	_clock += elapsed
	if not _dirty and _clock < _next_end and (listener == _last \
			or listener.distance_squared_to(_last) < _safe_move * _safe_move):
		return
	_dirty = false
	_next_end = INF
	_last = listener
	# Keep attenuation and panning in the mixer. A rank change may wait 15 cm.
	# A crossing of any hard distance boundary must be observed immediately.
	_safe_move = 0.15 if _bank.size() > limit else INF
	for sound: AudioStreamPlayer3D in _bank:
		var entry := _bank[sound]
		entry.wanted = false
		if sound.is_queued_for_deletion():
			continue
		var square := listener.distance_squared_to(sound.global_position)
		var radius := sound.max_distance
		if radius > 0.0:
			_safe_move = minf(_safe_move, absf(sqrt(square) - radius))
			if square >= radius * radius:
				continue
		# Grace only applies to ranking, never beyond max_distance.
		entry.rank = square * (0.90 if entry.physical else 1.0)
		entry.wanted = true
		_eligible.append(entry)
	if _eligible.size() > limit:
		_eligible.sort_custom(_nearer)
		for i in range(limit, _eligible.size()):
			_eligible[i].wanted = false
	_eligible.clear()

	for sound: AudioStreamPlayer3D in _bank:
		var entry := _bank[sound]
		if sound.is_queued_for_deletion():
			continue
		if entry.physical:
			if entry.wanted:
				continue
			entry.offset = sound.get_playback_position()
			entry.start = _clock
			sound.stop()
			entry.physical = false
			_audible -= 1
		if entry.loop < 0.0:
			var until := entry.start + (entry.end - entry.offset) / entry.rate
			if until <= _clock:
				_expired.append(entry)
				continue
			if not entry.wanted:
				_next_end = minf(_next_end, until)
		if entry.wanted:
			var position := entry.cursor(_clock)
			sound.play(position)
			_audible += 1
			entry.physical = true
			resumed += int(entry.suspended)
		else:
			entry.suspended = true
	# Completion handlers can free the source or emit another sound.
	for entry in _expired:
		_remove(entry.sound)
		completed += 1
		entry.sound.finished.emit()
	_expired.clear()


func metrics() -> Dictionary:
	return {"limit": limit, "physical": _audible, "virtual": _bank.size() - _audible,
		"resumed": resumed, "expired": completed}


func clear() -> void:
	for sound: AudioStreamPlayer3D in _bank:
		sound.remove_meta(KEY)
		if _bank[sound].physical:
			sound.stop()
	_bank.clear()
	_audible = 0
	_dirty = true
