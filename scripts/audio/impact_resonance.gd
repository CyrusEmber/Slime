extends RefCounted

## Short mono responses built once when the game mix loads. Each mode is
## frequency (Hz), amplitude and decay time (s). No DSP in the physics loop.
const RATE := 24000
const MODES := {
	&"soft": [Vector3(145, 0.34, 0.044), Vector3(260, 0.15, 0.026), Vector3(495, 0.08, 0.018)],
	&"wood": [Vector3(315, 0.27, 0.055), Vector3(726, 0.23, 0.035), Vector3(1360, 0.14, 0.021)],
	&"metal": [Vector3(460, 0.16, 0.046), Vector3(1085, 0.19, 0.068), Vector3(1157, 0.12, 0.041),
			Vector3(1796, 0.13, 0.059), Vector3(3120, 0.11, 0.035)],
	&"hard": [Vector3(235, 0.17, 0.031), Vector3(625, 0.18, 0.026), Vector3(1980, 0.13, 0.014)],
}


static func render(surface: StringName) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 421
	var frames := int(RATE * (0.42 if surface == &"metal" else 0.25))
	var data := PackedByteArray()
	data.resize(frames * 2)
	var modes: Array = MODES[surface]
	var brightness := 0.12 if surface == &"soft" else 0.65
	var noise := 0.0
	for i in frames:
		var t := float(i) / RATE
		noise = lerpf(noise, rng.randf_range(-1.0, 1.0), brightness)
		var value := noise * 0.52 * exp(-t * 105.0)
		if surface == &"metal" and t > 0.012:
			# A shorter secondary rattle follows the first plate contact.
			value += noise * 0.34 * exp(-(t - 0.012) * 52.0)
		# The initial compression drops from 175 Hz towards 78 Hz.
		value += 0.49 * sin(TAU * (78.0 * t + 1.94 * (1.0 - exp(-50.0 * t)))) * exp(-t * 21.0)
		for mode: Vector3 in modes:
			value += mode.y * sin(TAU * mode.x * t) * exp(-t / mode.z)
		var fade := minf(1.0, minf(i / 12.0, (frames - 1 - i) / 360.0))
		data.encode_s16(i * 2, roundi(28500.0 * tanh(value) * fade))
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = RATE
	clip.data = data
	return clip
