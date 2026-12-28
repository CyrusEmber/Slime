extends RefCounted
## Normalize the island profile and explicit sample configurations into the same GPU layout.

const ISLAND_PATH := "res://data/island_water/settings.json"
const DEFAULT_PATH := "res://data/crest510/settings.json"
const ORDER := ["DepthLod", "LevelLod", "FlowLod", "DynamicWavesLod", "AnimatedWavesLod",
	"FoamLod", "AbsorptionLod", "ScatteringLod", "ClipLod", "AlbedoLod", "ShadowLod"]
const FLOW := 2
const DYNAMIC := 3
const WAVES := 4
const FOAM := 5
const ABSORPTION := 6
const SCATTERING := 7
const CLIP := 8
const ALBEDO := 9
const SHADOW := 10
const PERSISTENT := [DYNAMIC, FOAM, SHADOW]
const MAX_SLICES := 15
const FFT_BANDS := 16
# Only signed modes -7 through 7 can contribute to the first transform.
const FFT_ROWS := 15

var records: Array = []
var renderer: Dictionary
var material: Dictionary
var layers: Array[Dictionary] = []
var shape: Dictionary
var spectrum: Dictionary
var swell: Dictionary = {}
var swell_spectrum: Dictionary = {}
var swell_waves := PackedVector4Array()
var slices: int
var gravity: float
var texels := 0
var history_texels := 0
var fft_size := 0
var local_fft: RefCounted
var source_path := ""


func configure(data: Dictionary, scene: String, overrides := {}) -> bool:
	if data.get("version") != "5.10.0" or data.get("order") != ORDER:
		return false
	var id = data.paths.find_key(scene)
	records = data.get("scenes", {}).get(id, data.components.get(id, []))
	if id == null or records.is_empty():
		return false
	source_path = scene
	renderer = {}
	shape = {}
	swell = {}
	swell_spectrum = {}
	swell_waves.clear()
	spectrum = {}
	layers.clear()
	texels = 0
	history_texels = 0
	fft_size = 0
	local_fft = null
	for record in records:
		if not record.enabled or not record.get("active", true):
			continue
		if record["class"] == "WaterRenderer":
			renderer = record.settings.duplicate(true)
		elif record["class"] == "ShapeGerstner" and int(record.settings._Mode) in [3, 5]:
			swell = record.settings.duplicate(true)
			swell_spectrum = data.assets[swell._Spectrum.guid].settings
		elif record["class"] == "ShapeFFT" and record.settings._Mode == 6:
			local_fft = get_script().new()
			local_fft.shape = record.settings.duplicate(true)
			local_fft.fft_size = int(local_fft.shape._Resolution)
			if local_fft.fft_size not in [32, 64, 128, 256, 512]:
				return false
			var asset := str(local_fft.shape._Spectrum.get("guid", ""))
			local_fft.spectrum = data.default_spectrum if asset.is_empty() else data.assets[asset].settings
		elif record["class"] == "ShapeFFT":
			shape = record.settings.duplicate(true)
	if renderer.is_empty():
		return false
	material = data.get("surface_defaults", {}).duplicate(true)
	material.merge(data.get("materials", {}).get(renderer.get("_Material", {}).get("guid", ""), {}), true)
	return _configure_layers(data, overrides) and _configure_fft(data)


func configure_island(profile: Dictionary, quiet := false) -> bool:
	if profile.get("version") != "5.10.0" or not profile.has("renderer"):
		return false
	var selected: String = profile.get("selected", "")
	if not quiet and not profile.get("spectra", {}).has(selected):
		push_error("Unresolved island FFT spectrum: " + selected)
		return false
	source_path = ISLAND_PATH
	renderer = profile.renderer.duplicate(true)
	material = profile.material.duplicate(true)
	records = []
	local_fft = null
	swell = {}
	swell_spectrum = {}
	swell_waves.clear()
	fft_size = 0
	shape = {} if quiet else profile.shape.duplicate(true)
	spectrum = {} if quiet else profile.spectra[selected].duplicate(true)
	if quiet:
		for layer in ORDER:
			renderer["_" + layer]._Enabled = int(layer in ["DepthLod", "DynamicWavesLod", "AnimatedWavesLod"])
	layers.clear()
	texels = 0
	history_texels = 0
	if not _configure_layers({}, {}):
		return false
	return quiet or _valid_fft()


func _configure_layers(data: Dictionary, overrides: Dictionary) -> bool:
	var absorption: Dictionary = material.get("_Crest_Absorption", {})
	if absorption.has("x"):
		material._Crest_Absorption = {"r": absorption.x, "g": absorption.y, "b": absorption.z}
	slices = int(renderer._Slices)
	if slices < 2 or slices > MAX_SLICES:
		return false
	gravity = absf(renderer._GravityOverride if renderer._OverrideGravity else 9.81) * renderer._GravityMultiplier
	for i in ORDER.size():
		var key := "_" + str(ORDER[i])
		var layer: Dictionary = renderer[key].duplicate(true)
		layer.merge(overrides.get(ORDER[i], {}), true)
		var ref: String = layer.get("_Settings", {}).get("guid", "")
		if not ref.is_empty() and not data.assets.has(ref):
			push_error("Missing Crest settings " + ref)
			return false
		layer.settings = data.assets[ref].settings.duplicate(true) if not ref.is_empty() else layer.get("settings", {})
		if i == DYNAMIC:
			layer.settings.merge({"_Damping": 0.05, "_CourantNumber": 0.7, "_HorizontalDisplace": 3.0,
					"_DisplaceClamp": 0.3, "_GravityMultiplier": 1.0})
		if i == FOAM:
			layer.settings.merge({"_Maximum": 10.0, "_FoamFadeRate": 0.8, "_WaveFoamStrength": 1.0,
					"_WaveFoamCoverage": 0.55, "_FilterWaves": 2, "_ShorelineFoamMaximumDepth": 0.65,
					"_ShorelineFoamStrength": 2.0, "_ShorelineFoamPriming": 5.0})
		if int(layer.get("_SimulationFrequency", 60)) <= 0:
			return false
		layer.size_px = int(layer._Resolution if layer._OverrideResolution else renderer._Resolution)
		if layer.size_px <= 0:
			return false
		layer.base = texels
		layer.history = history_texels
		layer.elapsed = 0.0
		layer.fresh = true
		if layer._Enabled:
			var count: int = slices * layer.size_px * layer.size_px
			texels += count
			if i in PERSISTENT:
				history_texels += count
		layers.append(layer)
	if local_fft:
		local_fft.layers = layers
		local_fft.renderer = renderer
	if not swell.is_empty():
		generate_swell(renderer._WindSpeed, renderer._WindDirection)
	return true


func _configure_fft(data: Dictionary) -> bool:
	if shape.is_empty():
		return true
	var guid: String = shape._Spectrum.get("guid", "")
	if guid.is_empty() and data.has("default_spectrum"):
		spectrum = data.default_spectrum.duplicate(true)
	elif not data.assets.has(guid) or data.assets[guid]["class"] != "WaveSpectrum":
		push_error("Unresolved FFT spectrum for " + source_path)
		return false
	else:
		spectrum = data.assets[guid].settings
	return _valid_fft()


func fft_texels() -> int:
	# Full spatial output followed by packed intermediate rows.
	return FFT_BANDS * fft_size * (fft_size + FFT_ROWS)


func _valid_fft() -> bool:
	fft_size = int(shape._Resolution)
	return fft_size in [32, 64, 128, 256, 512] and spectrum._PowerLogarithmicScales.size() == 14


# ShapeGerstner.UpdateWaveData and WaveSpectrum.GetAmplitude. Each octave
# carries a range followed by wave vector, frequency, chop and paired amplitudes.
func generate_swell(speed: float, heading: float) -> void:
	swell_waves.clear()
	if swell.is_empty():
		return
	var spectrum_data := swell_spectrum
	var count := int(swell._ComponentsPerOctave)
	var g: float = gravity * spectrum_data._GravityScale
	var wind: float = (swell._WindSpeed if swell._OverrideGlobalWindSpeed else speed) / 3.6
	if g <= 0 or wind <= 0 or count <= 0 or 14 * count > 1024:
		return
	var rotation := deg_to_rad(swell._WaveDirectionHeadingAngle if swell._OverrideGlobalWindDirection else heading)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(swell._RandomSeed)
	var waves := []
	for i in 14:
		var low := 0.0625 * (1 << i)
		var high := mini(i + 1, 13)
		var a: float = -8 if spectrum_data._PowerDisabled[i] else spectrum_data._PowerLogarithmicScales[i]
		var b: float = -8 if spectrum_data._PowerDisabled[high] else spectrum_data._PowerLogarithmicScales[high]
		var delta := sqrt(g * TAU / low) * (1.0 - sqrt(0.5)) / count
		for j in count:
			var t := (j + rng.randf()) / count
			var angle := deg_to_rad((2.0 * (j + rng.randf()) / count - 1.0) * spectrum_data._WaveDirectionVariance)
			var k := TAU / (low * (1.0 + t))
			var power := pow(10.0, lerpf(a, b, t)) * exp(-1.291 * pow(0.87 * g / (wind * sqrt(g * k)), 4))
			var amplitude: float = 5.0 * sqrt(2.0 * power * delta) * spectrum_data._Multiplier
			var unit := TAU / (8.0 * low)
			var wave := (Vector2.from_angle(angle) * k / unit).round().rotated(rotation) * unit
			var omega := wave.length() * sqrt(g * spectrum_data._GravityScales[i] / k)
			var chop: float = -spectrum_data._ChopScales[i] * spectrum_data._Chop
			waves.append([Vector4(wave.x, wave.y, omega, chop), Vector4(amplitude, 0, 0, 0)])
	for pair in waves:
		var base: float = pair[1].x
		pair[1].x = base * (rng.randf() if swell._Randomize else 0.5)
		if not swell._Swell:
			pair[1].y = base * swell._ReverseWaveWeight * (rng.randf() if swell._Randomize else 0.5)
	swell_waves.resize(14)
	for i in 14:
		var start := swell_waves.size()
		for j in count:
			var pair: Array = waves[i * count + j]
			pair[1].z = TAU * (j + (rng.randf() if swell._Randomize else 0.5)) / count
			if not swell._Swell:
				pair[1].w = TAU * (j + (rng.randf() if swell._Randomize else 0.5)) / count
			if pair[1].x >= 0.001:
				swell_waves.append(pair[0])
				swell_waves.append(pair[1])
		swell_waves[i] = Vector4(start, swell_waves.size(), swell._Weight,
				swell._RespectShallowWaterAttenuation * spectrum_data._Attenuation[i])


# ShapeFFT.ReportMaxDisplacement and ShapeGerstner.ReportMaxDisplacement.
func reported_displacement() -> Vector2:
	var height := 0.0
	var horizontal := 0.0
	if not shape.is_empty() and shape.get("_Mode", 5) == 5:
		var weight := float(shape._Weight)
		if shape.get("_OverrideCulling", false):
			height = shape._MaximumVerticalDisplacement * weight
			horizontal = shape._MaximumHorizontalDisplacement * weight
		else:
			var power := 0.0
			for i in 14:
				if not spectrum._PowerDisabled[i]:
					power += pow(10.0, spectrum._PowerLogarithmicScales[i]) * pow(spectrum._Multiplier, 2)
			var wind: float = shape._WindSpeed if shape._OverrideGlobalWindSpeed else renderer._WindSpeed
			height = sqrt(power) * 5.0 * weight * clampf(wind / 150.0, 0.0, 1.0)
			horizontal = height * spectrum._Chop
	if not swell_waves.is_empty() and swell.get("_Mode", 5) == 5:
		for i in range(15, swell_waves.size(), 2):
			var amplitude: float = swell_waves[i].x * swell._Weight
			height += amplitude
			horizontal -= amplitude * swell_waves[i - 1].w
	return Vector2(horizontal, height)


func cascade(layer: int, slice: int, center: Vector2, scale: float) -> Vector4:
	var width := 4.0 * scale * float(1 << slice)
	var spacing: float = width / layers[layer].size_px
	var snap := spacing
	if layer == 9:
		snap = width / renderer._Resolution * 4.0 * renderer._GeometryDownSampleFactor
	var origin := (center / snap).floor() * snap
	return Vector4(origin.x, origin.y, spacing, width)


func steps(layer: int, delta: float) -> int:
	var config := layers[layer]
	var hz := int(config.get("_SimulationFrequency", 60))
	config.elapsed += delta
	var count := floori(config.elapsed * hz + 1e-8)
	config.elapsed -= float(count) / hz
	return count


func fft_parameters() -> PackedVector4Array:
	var params := PackedVector4Array()
	if shape.is_empty():
		params.resize(17)
		params[2] = Vector4(0, 0, layers[WAVES]._AttenuationInShallows, layers[WAVES]._WaveResolutionMultiplier)
		return params
	var angle := deg_to_rad(shape._WaveDirectionHeadingAngle if shape._OverrideGlobalWindDirection else renderer._WindDirection)
	var speed: float = shape._WindSpeed if shape._OverrideGlobalWindSpeed else renderer._WindSpeed
	var turbulence: float = shape._WindTurbulence if shape._OverrideGlobalWindTurbulence else renderer._WindTurbulence
	params.append(Vector4(cos(angle), sin(angle), speed / 3.6, turbulence))
	var period := -1.0 if str(shape._TimeLoopLength) == "Infinity" else float(shape._TimeLoopLength)
	params.append(Vector4(shape._WindAlignment, period, spectrum._GravityScale, spectrum._Chop))
	params.append(Vector4(shape._Weight, shape._RespectShallowWaterAttenuation,
			layers[WAVES]._AttenuationInShallows, layers[WAVES]._WaveResolutionMultiplier))
	for i in 14:
		var power := pow(10.0, spectrum._PowerLogarithmicScales[i]) * pow(spectrum._Multiplier, 2.0)
		var advanced := bool(shape._ApplyAdvancedSpectrumControls)
		params.append(Vector4(0.0 if spectrum._PowerDisabled[i] else power,
				spectrum._ChopScales[i] if advanced else 1.0,
				spectrum._GravityScales[i] if advanced else 1.0,
				spectrum.get("_Attenuation", [])[i] if spectrum.has("_Attenuation") else 1.0))
	return params
