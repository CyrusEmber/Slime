extends "res://tests/test_build_menu.gd"


func _run() -> void:
	var route: Node3D = _start_nursery()
	family = route.colony
	bag = route.resources
	sites = family.garden.sites
	# A long approach can advance the automatic weather into a cold spell.
	# Chilly children shiver instead of bouncing. Test the cold response below.
	var weather: Node = bag.terrain.weather
	_check("play_temperature", weather.change({"temperature": 20.0}))
	var leader: Node3D = route.player_state
	await _ticks(45)
	_check("grown", leader.resize(1.2))
	await _ticks(12)
	await _press(&"core_interact")
	_check("ready", leader.resize(1.8))
	await _ticks(12)
	for i in 3:
		await _press(&"core_interact")
		_check("preview_%d" % i, family.preview)
		await _press(&"core_interact")
		_check("birth_%d" % i, family.residents.size() == i + 1)
	if family.residents.size() != 3:
		_case_done(1)
		return
	var kids: Array = family.residents
	var yard: Node3D = family.nursery
	var newborn_radius: float = kids[0]._radius
	_check("tiny", is_equal_approx(newborn_radius, 0.3 * pow(0.35, 1.0 / 3.0)))
	_check("birth_cost", is_equal_approx(leader.volume_ratio, 0.75))
	_check("refill", leader.resize(1.2))
	await _ticks(12)
	await _press(&"core_interact")
	_check("full", not family.preview and is_equal_approx(leader.volume_ratio, 1.2)
			and family._hint().contains("full") and kids.size() == 3)
	await _check_brains("three", kids)
	var stable := 0
	var peak := 0.0
	var separated := false
	var down_first := false
	var jumped := false
	var delight := false
	var surprise := false
	var squeeze := false
	var overlap := 0
	var cuddle := false
	var leap := false
	var drop := false
	var head_start := Vector3.INF
	var traveled := 0.0
	var ride_ticks := 0
	for frame in 930:
		await physics_frame
		if frame == 140:
			Input.action_press("move_right")
		elif frame == 158:
			Input.action_release("move_right")
		var guest: Node3D = yard.visitor
		if guest != null:
			var action: int = yard.minds[guest].activity
			cuddle = cuddle or action == yard.Activity.CUDDLE and guest.mood == yard.Mood.COZY
			leap = leap or action == yard.Activity.LEAP
			drop = drop or action == yard.Activity.DOWN
			if action == yard.Activity.RIDE:
				var head: Vector3 = leader.body.body_center() + Vector3.UP * leader.body.body_extent(Vector3.UP)
				var offset: Vector3 = guest.position - Vector3.UP * guest._body.scale.y - head
				if not head_start.is_finite():
					head_start = head
				traveled = maxf(traveled, head_start.distance_to(head))
				if absf(offset.x) <= 0.065 and absf(offset.z) <= 0.025 and offset.y >= -0.025 and offset.y < 0.145:
					ride_ticks += 1
				if kids.any(func(k): return k.mood == yard.Mood.ASLEEP) and yard._busy(yard.Activity.BALL):
					overlap += 1
		var base: Node3D = kids[0]
		var middle: Node3D = kids[1]
		var top: Node3D = kids[2]
		peak = maxf(peak, top.position.y - family._den.y)
		if yard.game != yard.Game.TOWER:
			continue
		delight = delight or top.mood == yard.Mood.HAPPY
		surprise = surprise or middle.mood == yard.Mood.SURPRISED
		squeeze = squeeze or base.mood == yard.Mood.SQUISHED
		var bottom_contact := _touches(base, middle)
		var top_contact := _touches(middle, top)
		if bottom_contact and top_contact and base._body.scale.y < base._radius * 0.76:
			stable += 1
		if stable > 60 and bottom_contact and top.position.x > middle.position.x + 0.45:
			down_first = true
		if stable > 60 and middle.position.distance_to(base.position) > 1.0:
			separated = true
		if not bottom_contact and middle.position.y > base.position.y + 0.85:
			jumped = true
	Input.action_release("move_right")
	print("overlap=", overlap, " ride=", ride_ticks, " traveled=", traveled)
	_check("independent", overlap >= 45)
	_check("affection", cuddle and leap and drop)
	_check("rides_moving_parent", ride_ticks > 90 and traveled > 0.15)
	print("tower ticks=", stable, " peak=", peak, " game=", yard.game)
	_check("expressions", delight and surprise and squeeze)
	_check("jump", jumped and peak > 1.65)
	_check("tower", stable > 90 and down_first and separated)
	_check("toy", is_instance_valid(yard.toy) and bag.carried.is_empty())
	for id in ["spring_pad", "nap_mat"]:
		_give("gel")
		var point := _find(id)
		_check("place_" + id, point.is_finite() and sites.place(id, point)
				and bag.carried.is_empty() and not sites.place("campfire", point))
	if sites.placed.size() != 2:
		_case_done(1)
		return
	var bounce := false
	var asleep := false
	for frame in 1000:
		await physics_frame
		for kid in kids:
			var foot: Vector3 = kid.position - Vector3.UP * kid._body.scale.y
			var pad: Vector3 = sites.placed[0].at
			if yard.minds.has(kid) and yard.minds[kid].activity == yard.Activity.BOUNCE and foot.y > pad.y + 0.75 and Vector2(
					foot.x - pad.x, foot.z - pad.z).length() < 0.4:
				bounce = true
			if yard.minds.has(kid) and yard.minds[kid].activity == yard.Activity.NAP and foot.distance_to(sites.placed[1].at) < 0.6 and kid._eyes[0].scale.y < 0.25:
				asleep = true
	_check("pad", bounce)
	_check("mat", asleep)
	leader.spawn("primitive", leader.checkpoint + Vector3.LEFT * 7.0)
	await _ticks(12)
	leader.spawn("primitive", leader.checkpoint)
	await _ticks(12)
	_check("welcome", yard.visitor != null or yard._greeting)
	var arrived := false
	var exclusive := true
	for frame in 600:
		await physics_frame
		var riders := 0
		for intent in yard.minds.values():
			if intent.activity == yard.Activity.RIDE:
				riders += 1
		exclusive = exclusive and riders <= 1
		if riders == 1 and yard.visitor != null:
			arrived = true
			break
	_check("one_visitor", arrived and exclusive)
	leader.spawn("primitive", leader.checkpoint + Vector3.LEFT * 7.0)
	await _ticks(50)
	_check("leave_at_home", yard.visitor == null and kids.all(
			func(kid): return kid.position.distance_to(family._den) < 4.0))
	leader.spawn("primitive", leader.checkpoint)
	await _ticks(12)
	_give("fired_shell")
	await _press(&"bowl_interact")
	_give("gel")
	await _press(&"nest_use")
	_give("gel")
	await _press(&"pool_build")
	_give("mash")
	await _press(&"bowl_interact")
	var chewing := false
	for frame in 170:
		await physics_frame
		chewing = chewing or kids[0].mood == yard.Mood.CHEWING
	_check("chew_and_grow", chewing and kids[0]._radius > newborn_radius)
	_check("shared_pool", family.garden.installed.has("nutrient_pool") and not family.bowl_full
			and family.garden.nutrition == 0 and is_equal_approx(kids[0].volume, 0.75)
			and is_equal_approx(kids[1].volume, 0.35) and is_equal_approx(kids[2].volume, 0.35))
	# A second serving goes to a sibling while the first is still satisfied.
	_give("berry")
	await _press(&"bowl_interact")
	await _ticks(140)
	_check("take_turns", is_equal_approx(kids[0].volume, 0.75)
			and is_equal_approx(kids[1].volume, 0.45) and is_equal_approx(kids[2].volume, 0.35))
	_check("freeze", weather.change({"temperature": -8.0}))
	await _ticks(110)
	_check("cold_no_fire", kids.all(func(kid): return kid.fire == null and kid.chill > 0.9))
	family.campfire.toggle()
	await _ticks(12)
	_check("seeking_heat", kids.all(func(kid): return kid.fire == family.campfire))
	family.campfire.toggle()
	await _ticks(3)
	_check("fire_out", kids.all(func(kid): return kid.fire == null))
	family.campfire.toggle()
	var cozy := {}
	for frame in 420:
		await physics_frame
		for kid in kids:
			if kid.mood == yard.Mood.COZY and family.campfire.warm_at(kid.position):
				cozy[kid] = kid.position
	_check("rest_by_fire", cozy.size() == 3)
	if cozy.size() == 3:
		for i in kids.size():
			var seat: Vector3 = cozy[kids[i]]
			_check("separate_seat_%d" % i, seat.distance_to(cozy[kids[(i + 1) % 3]]) > 0.7
					and seat.distance_to(family.campfire.global_position) > 1.0)
	_check("play_again", yard.group.size() == 3 and kids.all(func(kid): return kid.warm_timer > 0.0))
	_check("last", family.residents.size() == 3 and family.foraging.cargo == null)
	_meal_commit()
	_case_done(0 if _passed else 1)


func _meal_commit() -> void:
	var child: Node3D = family.residents[0]
	var garden: Node3D = family.garden
	child.hide()
	child.position = family._bowl
	child.satiety = 0.0
	child.chewing = 0.0
	family.diner = child
	var volume: float = child.volume
	# Selection preceded the last withdrawal. A rejected bite has no clocks.
	family.approach_meal(child, 1.0 / 60.0)
	_check("empty_bite", child.volume == volume and garden.nutrition == 0
			and child.chewing == 0.0 and child.satiety == 0.0)
	child.chewing = 0.0
	child.satiety = 0.0
	child.grow(family.settings.initial_limit - child.volume - 0.05)
	garden.nutrition = 10
	family.bowl_full = true
	family.approach_meal(family.residents[1], 1.0 / 60.0)
	_check("stale_turn", garden.nutrition == 10 and child.chewing == 0.0 and not child.adult)
	family.approach_meal(child, 1.0 / 60.0)
	_check("hidden_last_bite", child.adult and is_equal_approx(child.volume, family.settings.initial_limit)
			and child.chewing == 0.18 and child.satiety == 0.0 and garden.nutrition == 5)
	var oil: RefCounted = child.oil_reaction
	oil.set_carried(true)
	_check("hidden_meal_heat", oil.ignite(Vector3.UP))
	var dt: float = oil.settings.damage_tick_s
	family.step_companion_heat(child, dt, Vector3.INF, 0.0)
	volume = family.settings.initial_limit - oil.settings.loss_per_tick
	_check("adult_after_loss", child.adult and child.thermal.cold_limit == -INF and oil.burn_elapsed == dt
			and is_equal_approx(child.volume, volume) and family.next_diner() != child)
	# A meal request retained across the maturity transition is no longer valid.
	garden.feed(child, family.settings.initial_limit)
	_check("skip_shrunken_adult", is_equal_approx(child.volume, volume) and garden.nutrition == 5)


func _touches(lower: Node3D, upper: Node3D) -> bool:
	var gap: Vector3 = upper.position - lower.position
	return absf(gap.y - lower._body.scale.y - upper._body.scale.y) < 0.002 and absf(gap.x) < 0.12
