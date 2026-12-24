extends SceneTree

## Input is the private 48 kHz stereo foley reel documented in sound-effects.md.
## Entries are four isolated onsets followed by the maximum tail in seconds.
const SOURCE_SHA := "57dafb7aae9013a4b0dcf8deb4d702fa9677ea5580112b3d5d8493afb9975c8a"
const OUTPUT := "res://production/.local/primitive-jump-v1/"
const CUTS := {
	"grass": [0.17, 1.29, 2.43, 3.56, 0.24],
	"dirt": [4.81, 6.00, 7.17, 8.34, 0.22],
	"rock": [9.60, 10.79, 11.99, 13.19, 0.34],
	"sand": [14.40, 15.52, 16.72, 17.93, 0.23],
	"wood": [19.20, 20.39, 21.59, 22.78, 0.17],
	"metal": [24.00, 25.19, 26.39, 27.59, 0.34],
	"gel": [28.88, 29.50, 30.05, 31.21, 0.30],
	"soft": [33.60, 34.80, 36.01, 37.15, 0.32],
	"water": [38.45, 39.68, 40.88, 42.01, 0.48],
	"ice": [43.20, 44.39, 45.61, 46.81, 0.40],
}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or FileAccess.get_sha256(args[0]) != SOURCE_SHA:
		push_error("Expected the original jump surface reel")
		quit(1)
		return
	var source := AudioStreamWAV.load_from_file(args[0])
	if not source or not source.stereo or source.mix_rate != 48000 or source.format != AudioStreamWAV.FORMAT_16_BITS:
		quit(1)
		return
	if DirAccess.make_dir_recursive_absolute(OUTPUT) != OK:
		quit(1)
		return
	var pcm := source.data
	for material: String in CUTS:
		var cuts: Array = CUTS[material]
		for action: String in ["lift", "land"]:
			var pool := AudioStreamRandomizer.new()
			pool.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
			pool.random_pitch = 1.035
			var lift := action == "lift"
			for i in 3:
				var start: float = cuts[i if lift else i + 1]
				var duration: float = cuts[4]
				if lift:
					duration = minf(duration, maxf(0.19, duration * 0.52))
				var clip := _cut(pcm, start - 0.008, duration, lift)
				if not clip:
					quit(1)
					return
				pool.add_stream(i, clip)
			if ResourceSaver.save(pool, OUTPUT + material + "_" + action + ".res") != OK:
				quit(1)
				return
	print("PASS_jump_banks=", CUTS.size() * 2)
	quit(0)


func _cut(pcm: PackedByteArray, start: float, duration: float, lift: bool) -> AudioStreamWAV:
	var offset := roundi(start * 48000)
	var count := roundi(duration * 48000)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var low := 0.0
	var peak := 0.0
	var energy := 0.0
	for i in count:
		var k := (offset + i) * 4
		var value := (pcm.decode_s16(k) + pcm.decode_s16(k + 2)) / 65536.0
		# Keep the short, bright surface release distinct from the grounded hit.
		low = lerpf(low, value, 0.034 if lift else 0.006)
		value -= low
		value *= minf(1.0, i / 96.0) * smoothstep(0.0, 0.30, 1.0 - float(i) / count)
		samples[i] = value
		peak = maxf(peak, absf(value))
		energy += value * value
	if peak < 0.001:
		return null
	var gain := minf(0.83 / peak, 0.126 / sqrt(energy / count))
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		data.encode_s16(2 * i, roundi(samples[i] * gain * 32767))
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = 48000
	clip.data = data
	return clip
