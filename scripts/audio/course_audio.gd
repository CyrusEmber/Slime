extends Node
## One set of voices per play course. The body can be replaced during a meal.

const Sounds := preload("res://data/GameAudio.tres")
const Surfaces := preload("res://scripts/audio/primitive_jump_audio.gd")

var _player: Node3D
var _bag: Node3D
var _motion: AudioStreamPlayer3D
var _ground: AudioStreamPlayer3D
var _trail: AudioStreamPlayer3D
var _air: AudioStreamPlayer3D
var _press: AudioStreamPlayer3D
var _peel: AudioStreamPlayer3D
var _patch := 0.0
var _patch_wait := 0.0
var _swallow: AudioStreamPlayer3D
var _digest: AudioStreamPlayer3D
var _splash: AudioStreamPlayer3D
var _swim: AudioStreamPlayer3D
var _dive: AudioStreamPlayer3D
var _charge: AudioStreamPlayer3D
var _blaze: AudioStreamPlayer3D
var _charged := false
var _previous_velocity := Vector3.ZERO
var _impact_wait := 0.0
var impacts := preload("res://scripts/audio/impact_audio.gd").new()
var _surf := AudioStreamPlayer.new()
var _shore_audio := preload("res://scripts/audio/shore_audio.gd").new()
var _canopy := AudioStreamPlayer.new()
var _landscape: Node3D
var _rigid := false
var _radius := 0.5
var _dry_time := 0.0
var _wet_time := 0.0
var _music: AudioStreamPlayer
var _mix := preload("res://scripts/audio/mix_dynamics.gd").new(Sounds.mixer)
var _depth := 0.0
const Voices := preload("res://scripts/audio/virtual_voices.gd")
var _voices: Voices
var _last_mix_time := 0
var _movie := not Engine.get_write_movie_path().is_empty()


func _notification(what: int) -> void:
	if what == NOTIFICATION_UNPAUSED:
		_last_mix_time = Time.get_ticks_usec()


func _listen(delta: float) -> void:
	var viewport := get_viewport()
	var listener: Node3D = viewport.get_audio_listener_3d()
	if not listener:
		listener = viewport.get_camera_3d()
	var now := Time.get_ticks_usec()
	# Live audio keeps running during a slow frame. The movie driver mixes a
	# fixed number of samples per frame instead. Neither follows game time.
	var elapsed := 0.0 if _last_mix_time == 0 else (now - _last_mix_time) * 0.000001
	_last_mix_time = now
	if _movie:
		elapsed = delta / maxf(Engine.time_scale, 0.000001)
	var at := listener.global_position if listener else Vector3.INF
	_voices.advance(at, elapsed * AudioServer.playback_speed_scale)


func _exit_tree() -> void:
	_mix.reset()


func _surf_strength(at: Vector3, island_distance: float) -> float:
	var point := Vector2(at.x, at.z)
	var terrain: Node = _bag.terrain
	if "pcg_plan" in terrain and terrain.pcg_plan and terrain.pcg_plan.valley:
		var field = terrain.pcg_plan.valley.field
		if field and field.RECT.has_point(point):
			var margin: float = field.ocean_margin(point)
			var height := maxf(0.0, at.y - field.water_level)
			var reach := Sounds.attenuation("surf", height)
			var breakers := Sounds.attenuation("surf", minf(island_distance, absf(margin)))
			# Keep one stereo loop phase-continuous across the beach and pier.
			var sea := 0.38 * smoothstep(0.0, 3.0, -margin)
			return reach * maxf(breakers, sea)
	return Sounds.attenuation("surf", island_distance)


func start_music() -> void:
	_music = preload("res://scripts/audio/adaptive_music.gd").new()
	_music.name = "Music"
	add_child(_music)
	_music.begin(_player.checkpoint)
	_bag.injured.connect(_music.duck)
	_bag.died.connect(_music.end_life)
	_player.spawned.connect(_music.relocate)


func setup(player: Node3D, bag: Node3D) -> void:
	_player = player
	var runtime := preload("res://scripts/activity/runtime.gd").find(self)
	if runtime:
		_voices = runtime.voices
	_bag = bag
	impacts.name = "Impacts"
	add_child(impacts)
	bag.feedback.hit.connect(impacts.on_hit)
	bag.feedback.hit.connect(_mix.hit)
	player.spawned.connect(_mix.reset.unbind(1))
	# Sample after the body's normal physics step, even after a form switch.
	process_physics_priority = 10
	_motion = Sounds.voice(self, "Motion", "crawl")
	_ground = Sounds.voice(self, "Ground", "move_rock")
	_trail = Sounds.voice(self, "GroundTrail", "move_rock")
	_air = Sounds.voice(self, "Air", "air_rush")
	for voice in [_ground, _trail, _air]:
		voice.max_distance = 16.0
	_press = Sounds.voice(self, "Press", "gel_press")
	_peel = Sounds.voice(self, "Peel", "gel_peel")
	_swallow = Sounds.voice(self, "Swallow", "swallow")
	_digest = Sounds.voice(self, "Digest", "digest")
	_splash = Sounds.voice(self, "Splash", "splash")
	_swim = Sounds.voice(self, "Swim", "swim")
	_dive = Sounds.voice(self, "Dive", "dive")
	_charge = Sounds.voice(self, "Charge", "charge")
	_blaze = Sounds.voice(self, "Blaze", "blaze")
	_surf.name = "Surf"
	Sounds.bind_voice(_surf, "surf")
	add_child(_surf)
	_shore_audio.setup(self)
	_canopy.name = "Canopy"
	Sounds.bind_voice(_canopy, "canopy")
	add_child(_canopy)
	bag.swallowed.connect(_on_swallowed)
	player.form_changed.connect(_on_form_changed)
	player.transformed.connect(_on_transformed)
	_on_form_changed(player.form_id, player.body)


func _on_transformed(form: String, at: Vector3) -> void:
	var id := "shift_" + form
	if id in Sounds.GROUPS.Forms[1]:
		Sounds.play_at(self, id, at)


func _on_form_changed(form: String, body: Node3D) -> void:
	body.landed.connect(_mix.landed)
	_dry_time = 0.0
	_wet_time = 0.0
	for voice in [_ground, _trail, _air]:
		voice.stop()
		voice.volume_linear = 0.0
	_previous_velocity = Vector3.ZERO
	_charged = false
	_charge.stop()
	_charge.volume_linear = 0.0
	_patch = 0.0
	_patch_wait = 0.4
	_press.stop()
	_peel.stop()
	_motion.stop()
	_motion.volume_linear = 0.0
	_rigid = body is RigidBody3D
	_radius = float(_player.profiles[form].body.radius_m) * pow(_player.volume_ratio, 1.0 / 3.0)
	var id := "roll" if _rigid else "crawl"
	if _motion.get_meta(&"cue") != id:
		Sounds.bind_voice(_motion, id)


func _on_swallowed(at: Vector3, digested: bool) -> void:
	var voice := _digest if digested else _swallow
	voice.global_position = at
	voice.play()


func _jump_charge(body: Node3D, at: Vector3, delta: float) -> void:
	var amount: float = body.get_node("Slime").jump_charge_fraction()
	if amount >= 1.0 and not _charged:
		Sounds.play_at(self, "charged", at)
	_charged = amount >= 1.0
	if amount == 0.0 and not _charge.playing:
		return
	_charge.global_position = at
	if amount > 0.0:
		_charge.pitch_scale = Sounds.pitch("charge") * lerpf(0.78, 1.5, amount)
	# Let the completed chime come through on a held jump.
	var level := 0.32 if _charged else smoothstep(0.05, 0.92, amount)
	Sounds.fade_loop(_charge, level, delta / 0.075)


func rigid_hit(collider: Object, normal: Vector3, incoming: Vector3) -> void:
	var id := "ice_hit" if _player.form_id == "ice" else "stone_hit"
	var body: Node3D = _player.body
	if body is RigidBody3D and body.contact_point.is_finite():
		_impact(id, collider, body.contact_point, normal, incoming, body.contact_shape)
	else:
		_impact(id, collider, body.body_center() - normal * _radius, normal, incoming)


func _soft_hit(body: Node3D, at: Vector3, velocity: Vector3) -> void:
	# Soft bodies have no contact signal. Only query the world on abrupt slowdown,
	# then require a wall within the deformed surface before sounding a bump.
	var incoming := _previous_velocity * Vector3(1, 0, 1)
	_previous_velocity = velocity
	if _impact_wait > 0.0 or incoming.length_squared() < 1.0:
		return
	var direction := incoming.normalized()
	if (incoming - velocity).dot(direction) < 0.12:
		return
	var reach: float = body.body_extent(direction) + 0.06
	var ray := PhysicsRayQueryParameters3D.create(at, at + direction * reach,
			body.body_collision_mask(), [body.body_rid()])
	var hit := body.get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		# The outer hit area may have reported the pounce before the solid slowed us.
		if impacts.already_reported(hit.collider):
			return
		var id := "water_hit" if _player.form_id == "water" else "soft_bump"
		if _player.form_id == "fire":
			id = "fire_land"
		_impact(id, hit.collider, hit.position, hit.normal, incoming, hit.shape)


func tree_hit(point: Vector3, strength: float) -> void:
	if _impact_wait <= 0.0:
		_impact_wait = 0.18
		impacts.play_pair("soft_bump", &"wood", point, strength)


func _impact(id: String, collider: Object, at: Vector3, normal: Vector3, incoming: Vector3, shape := -1) -> void:
	var speed := -incoming.dot(normal)
	if _impact_wait > 0.0 or normal.y >= 0.55 or speed < 1.0:
		return
	_impact_wait = 0.18
	var surface := impacts.surface_of(collider, at, shape)
	impacts.play_pair(id, surface, at, speed / 5.0)
	var tangent := incoming.slide(normal).length()
	impacts.scrape(surface, at, smoothstep(0.0, 4.0, tangent - speed))


func _water_motion(body: Node3D, at: Vector3, velocity: Vector3, speed: float, wet: bool, delta: float) -> void:
	_depth = 0.0
	if not wet and not _swim.playing and not _dive.playing:
		return
	var depth := 0.0
	var strength := 0.0
	var push := 0.0
	if wet:
		# Reuse the body's sampled waterline. Ordinary surface bobbing is silent.
		var level: float = _bag.water.level
		var paddle_speed := 0.0
		if _rigid:
			level = body.weather_water_level()
		else:
			var slime := body.get_node("Slime")
			paddle_speed = slime.motion_sample.get("paddle_speed", 0.0)
			push = slime.motion_sample.get("swim_push", 0.0)
			if is_instance_valid(slime.water_sampler):
				var contacts: Node = slime.water_sampler.contacts
				level = contacts.level + contacts.lift
			# Allow for the surface stroke's dip before fading into underwater sound.
			if paddle_speed > 0.0:
				level -= _radius * 0.20
		# Crossfade as the top of the slime passes through the surface.
		depth = smoothstep(_radius * 0.85, _radius * 1.35, level - at.y)
		_depth = depth
		var travel := maxf(paddle_speed, maxf(speed, absf(velocity.y) * depth))
		strength = clampf((travel - 0.18) / 2.4, 0.0, 1.0)
	_swim.global_position = at
	_dive.global_position = at
	_swim.pitch_scale = Sounds.pitch("swim") * (0.83 + strength * 0.32)
	_dive.pitch_scale = Sounds.pitch("dive") * (0.88 + strength * 0.23)
	# Let the belly's actual water reaction (m/s²) lead the splash, then trail off into glide.
	var stroke := smoothstep(1.0, 12.0, push)
	var surface := maxf(sqrt(strength) * (1.0 if _rigid else 0.64), stroke)
	# A soft body still parts the surface as it glides. Keep the existing idle cutoff.
	if wet and not _rigid and push == 0.0:
		var glide := 0.24 * sqrt(clampf((speed - 0.18) / 0.18, 0.0, 1.0))
		surface = maxf(surface, glide)
	Sounds.fade_loop(_swim, surface * sqrt(1.0 - depth), delta / (0.045 if stroke > 0.0 else 0.24))
	Sounds.fade_loop(_dive, sqrt(strength * depth), delta / 0.22)


func _sliding_power(slime: SoftBody3D, sample: Dictionary, delta: float) -> float:
	# Static friction cancels elastic corrections within each substep. Limit
	# audible power by tangential travel left after all constraints have run.
	var normal: Vector3 = sample.floor_support.normalized()
	if normal == Vector3.ZERO or sample.floor_work <= 0.0:
		return 0.0
	var points: PackedVector3Array = slime.body_surface_points()
	var previous: PackedVector3Array = slime.body_surface_points(true)
	if points.size() != previous.size():
		return 0.0
	var bottom := INF
	for point in points:
		bottom = minf(bottom, point.dot(normal))
	var limit: float = bottom + slime.ground_contact_margin
	var travel := 0.0
	var count := 0
	for i in points.size():
		if points[i].dot(normal) <= limit:
			travel += (points[i] - previous[i]).slide(normal).length()
			count += 1
	var work := minf(sample.floor_work, sample.floor_usage * travel / maxi(count, 1))
	return work / (delta * slime.total_mass)


func _gel_motion(slime: SoftBody3D, at: Vector3, wet: bool, delta: float) -> float:
	var sample: Dictionary = slime.motion_sample
	_patch_wait = maxf(_patch_wait - delta, 0.0)
	if wet or sample.is_empty() or sample.contact_fraction <= 0.0:
		_patch = 0.0
		Sounds.fade_loop(_motion, 0.0, delta / 0.07)
		return 0.0

	# Power per kilogram. A loaded or enlarged body has more contact mass.
	var slip := _sliding_power(slime, sample, delta)
	var strain := smoothstep(0.13, 0.8, sample.strain_rate)
	var friction := sqrt(clampf((slip - 0.045) / 6.0, 0.0, 1.0))
	var pitch := 0.77 + 0.32 * friction + 0.21 * strain
	_motion.pitch_scale = move_toward(_motion.pitch_scale, Sounds.pitch("crawl") * pitch, delta * 3.0)
	var strength := friction * (0.67 + 0.33 * strain)
	Sounds.fade_loop(_motion, strength, delta / 0.09)

	# The lagging contact area detects a growing or peeling patch. Ignore a
	# new landing (handled by the jump sounds) and stationary solver jitter.
	var change: float = sample.contact_fraction - _patch
	if _patch > 0.0 and _patch_wait <= 0.0 and absf(change) > 0.012 and (strain > 0.08 or friction > 0.15):
		var voice := _press if change > 0.0 else _peel
		var id := "gel_press" if change > 0.0 else "gel_peel"
		voice.global_position = at
		voice.pitch_scale = Sounds.pitch(id) * (0.86 + 0.35 * strain) * sqrt(0.5 / _radius)
		voice.volume_linear = db_to_linear(Sounds.db(id)) * clampf(absf(change) * 14.0 + 0.4 * strain, 0.0, 1.0)
		voice.play()
		_patch_wait = 0.14
	_patch = sample.contact_fraction if _patch == 0.0 else lerpf(_patch, sample.contact_fraction, 1.0 - exp(-delta / 0.075))
	return strength


func _ground_motion(surface: Dictionary, at: Vector3, strength: float, delta: float) -> void:
	if surface.is_empty():
		strength = 0.0
	else:
		var id := "move_" + String(surface.material) if Surfaces.BANKS.has(surface.material) else "move_rock"
		if _ground.get_meta(&"cue") != id:
			# Two reusable voices let a boundary crossing fade in both directions.
			var old := _ground
			_ground = _trail
			_trail = old
			if _ground.get_meta(&"cue") != id:
				_ground.stop()
				Sounds.bind_voice(_ground, id)
		_ground.global_position = at
		_ground.pitch_scale = Sounds.pitch(id) * lerpf(0.82, 1.16, strength)
	Sounds.fade_loop(_ground, strength, delta / 0.10)
	Sounds.fade_loop(_trail, 0.0, delta / 0.10)


func _water_transition(at: Vector3, velocity: Vector3, speed: float, wet: bool, delta: float) -> void:
	# A change of form resets both timers. Ignore short wave crossings.
	if wet:
		var entry_speed := maxf(-velocity.y, speed * 0.45)
		if _dry_time >= 0.12 and entry_speed > 0.22:
			_splash.global_position = at
			_splash.volume_db = Sounds.db("splash") + linear_to_db(clampf(entry_speed / 4.5, 0.32, 1.0))
			_splash.play()
		_dry_time = 0.0
		_wet_time += delta
	else:
		var exit_speed := maxf(velocity.y, speed * 0.45)
		if _wet_time >= 0.12 and exit_speed > 0.55:
			Sounds.play_at(self, "water_exit", at, clampf(exit_speed / 3.5, 0.30, 1.0))
		_wet_time = 0.0
		_dry_time += delta


func _physics_process(delta: float) -> void:
	if _voices:
		_listen(delta)
	var body: Node3D = _player.body
	var at: Vector3 = body.body_center()
	var velocity: Vector3 = body.body_velocity()
	_impact_wait = maxf(0.0, _impact_wait - delta)
	if not _rigid:
		_jump_charge(body, at, delta)
		_soft_hit(body, at, velocity)
	var fire_form: bool = _player.form_id == "fire"
	var oil: bool = _bag.oil_reaction != null and _bag.oil_reaction.burning
	var heat: float = body.get_node("Flames").intensity if fire_form else float(oil)
	Sounds.fire_loop(_blaze, at, heat, delta, not fire_form)
	var speed := Vector2(velocity.x, velocity.z).length()
	var wet: bool = body.touches_water()
	var grounded: bool = body.body_is_grounded()
	var contact := 0.0
	_motion.global_position = at
	if _rigid:
		var moving := grounded and not wet
		var strength := clampf((speed - 0.12) / 4.5, 0.0, 1.0) if moving else 0.0
		var rate := Sounds.pitch("roll") * (0.76 + strength * 0.48)
		_motion.pitch_scale = move_toward(_motion.pitch_scale, rate, delta * 2.0)
		contact = sqrt(strength)
		Sounds.fade_loop(_motion, contact, delta / 0.12)
	else:
		contact = _gel_motion(body.get_node("Slime"), at, wet, delta)
	_ground_motion(body.support_surface() if grounded and contact > 0.0 else {}, at, contact, delta)
	_air.global_position = at
	var rush := smoothstep(4.5, 11.0, velocity.length()) if not grounded and not wet else 0.0
	Sounds.fade_loop(_air, rush, delta / 0.09)
	_water_motion(body, at, velocity, speed, wet, delta)
	_water_transition(at, velocity, speed, wet, delta)

	if _bag.terrain != null:
		var point := Vector2(at.x, at.z)
		var distance: float = _bag.terrain.coast_distance(point)
		var shore := _surf_strength(at, distance)
		Sounds.fade_loop(_surf, shore, delta / 0.8)
		_shore_audio.advance(_bag.terrain, at, _bag.water.level, delta, distance)
		if not _landscape:
			_landscape = _bag.terrain.get_node("SurvivalLandscape")
		var weather: Node = _bag.terrain.weather
		var canopy := INF
		if weather:
			_canopy.stream_paused = weather.state.held
			if not weather.state.held:
				canopy = _landscape.canopy_distance(point)
				var trees := Sounds.attenuation("canopy", canopy)
				Sounds.fade_loop(_canopy, trees * weather.breeze_strength(), delta / 0.8)
		if _music and weather:
			_music.observe(delta, at, speed, distance, canopy, weather.state.air.rain,
					_bag.water.level, _bag.terrain, wet, oil)
	var movement := maxf(speed, absf(velocity.y) * _depth) if wet else speed
	var surface: String = "water" if wet else _ground.get_meta(&"cue")
	_mix.advance(delta, movement, surface, _depth, get_tree().has_group(&"audio_focus_menu"),
			oil or (_music != null and _music._danger > 0.0))
