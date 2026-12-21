extends Node
## QueryEvents, Animator position tracks and the audio bindings used by Examples.
const Inputs := preload("res://scripts/environment/crest_source_inputs.gd")
var tracks := {}
var listeners := []
var audio := {}
var silent := false
var updates := 0


func configure(rows: Array, source: Dictionary, checking: bool) -> void:
	silent = checking
	for row in rows:
		if not row.get("active", true):
			continue
		var s: Dictionary = row.settings
		if row["class"] == "Animator" and row.enabled:
			var keys: Array = source.animations.get(s.m_Controller.get("guid", ""), [])
			if keys.is_empty():
				continue
			var marker := Marker3D.new()
			get_parent().add_child(marker)
			marker.global_transform = Inputs.world_pose(row).orthonormalized()
			tracks[row.transform.id] = {"node": marker, "keys": keys, "origin": marker.position}
		elif row["class"] == "AudioSource":
			var player := AudioStreamPlayer.new()
			var path: String = source.paths[s.m_audioClip.guid]
			var folder := "res://production/.local/crest510"
			if not FileAccess.file_exists(folder.path_join(path.get_file().get_basename() + ".wav")):
				if FileAccess.file_exists("res://screenshots/islet/crest510/" + path.get_file().get_basename() + ".wav"):
					folder = "res://screenshots/islet/crest510"
				else:
					player.free()
					continue
			var wav := AudioStreamWAV.load_from_file(folder.path_join(path.get_file().get_basename() + ".wav"))
			if not wav:
				player.free()
				push_warning("Reimport the example audio with imageio-ffmpeg installed.")
				continue
			if s.Loop:
				wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
				wav.loop_end = roundi(wav.get_length() * wav.mix_rate)
			player.stream = wav
			player.volume_linear = s.m_Volume
			player.pitch_scale = s.m_Pitch
			add_child(player)
			audio[row.id] = player
			if not silent and row.enabled and s.m_PlayOnAwake and not s.Mute:
				player.play()
	for row in rows:
		if row["class"] == "QueryEvents" and row.enabled and row.has("transform") and tracks.has(row.transform.id):
			listeners.append({"node": tracks[row.transform.id].node, "settings": row.settings})


func update(time: float, preview: RefCounted, level: float) -> void:
	for track in tracks.values():
		var keys: Array = track.keys
		var t := fposmod(time, keys.back().time)
		for i in range(1, keys.size()):
			if keys[i].time >= t:
				var a: Dictionary = keys[i-1]
				var b: Dictionary = keys[i]
				var duration: float = b.time - a.time
				var u: float = (t-a.time) / duration
				var pos := Inputs.source_vector(a.value).lerp(Inputs.source_vector(b.value), u*u*(3.0-2.0*u))
				pos += duration*u*(1-u)*((1-u)*Inputs.source_vector(a.outSlope)-u*Inputs.source_vector(b.inSlope))
				track.node.position = track.origin + Basis.FLIP_Z * (pos - Inputs.source_vector(keys[0].value))
				break
	for listener in listeners:
		var pos: Vector3 = listener.node.global_position
		var s: Dictionary = listener.settings
		var fields: Dictionary = preview.sample_fields(listener.node, Vector2(pos.x,pos.z), s._MinimumWavelength*0.5)
		if fields.is_empty():
			continue
		var height: float = pos.y - level - fields.AnimatedWavesLod.y
		var event: Dictionary = s._OnBelowWater if height < 0 else s._OnAboveWater
		for call_data in event.m_PersistentCalls.m_Calls:
			var player: AudioStreamPlayer = audio.get(call_data.m_Target.fileID)
			if player and not silent and call_data.m_MethodName == "set_enabled":
				var active := bool(call_data.m_Arguments.m_BoolArgument)
				if active != player.playing:
					player.playing = active
		for key in ["_DistanceFromSurface", "_DistanceFromEdge"]:
			for action in s[key].m_PersistentCalls.m_Calls:
				var player: AudioStreamPlayer = audio.get(action.m_Target.fileID)
				if not player or action.m_MethodName != "set_volume":
					continue
				var distance: float = height if key == "_DistanceFromSurface" else fields.DepthLod.y
				var u := clampf(1.0-absf(distance)/float(s[key+"Maximum"]), 0.0, 1.0)
				var curve: Array = s[key+"Curve"].m_Curve
				var out_slope: float = curve[0].outSlope
				var in_slope: float = curve[1].inSlope
				player.volume_linear = u*u*(3.0-2.0*u)+u*(1-u)*((1-u)*out_slope-u*in_slope)
				updates += 1
