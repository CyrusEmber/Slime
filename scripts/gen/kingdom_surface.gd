extends "res://scripts/gen/kingdom_parts.gd"

## The entire town shares one batch per mesh/material. The north terrace overlooks
## the merchants' street. South of the barbican the paved road becomes a dirt track.
enum Goods { PRODUCE, BREAD, CLOTH, FEED }
enum Doorstep { CASK, CAT, WASH }

const Vault = preload("res://scripts/gen/kingdom_depths.gd")
const Room = preload("res://scripts/pcg/ember/commoners_plan.gd")
const House = preload("res://scripts/pcg/ember/house.gd")
const WaypostMesh := preload("res://scripts/pcg/waypost_mesh.gd")
const TERRACE := 2.45
const WEST_RAMP_X := -2.24
const WEST_RAMP_WIDTH := 1.48
const STALL_WIDTH := 2.72
const AWNING_OFFSET := 0.49
const AWNING_LENGTH := 1.14
const ABBEY := Vector2(-12.88, -12.95)
const CRYPT_X := ABBEY.x + 1.62
const CRYPT_START := ABBEY.y - 1.35
# Carry the slope across the turn at the crystal, ending flush on
# the top step. The whole belly can reverse on one support surface.
const CRYPT_END := 1.28
const LANDING_Y := -3.9
const CRYPT_FOOT := LANDING_Y + Vault.DAIS_TOP * Vault.VAULT_SCALE
# A gentler final course lets the main flight clear the street soffit.
const CRYPT_CREST := Vector3(CRYPT_X, TERRACE, CRYPT_START)
const CRYPT_BASE := Vector3(CRYPT_X, CRYPT_FOOT, CRYPT_END)
const CRYPT_KNEE := CRYPT_BASE + Vector3(0, 0.27, -1.5)
const CRYPT_WIDTH := 1.76
const CRYPT_OPENING := Rect2(CRYPT_X - CRYPT_WIDTH / 2, CRYPT_START, CRYPT_WIDTH, 4.0)
const CRYPT_SHAFT := Rect2(CRYPT_OPENING.position, Vector2(CRYPT_WIDTH, -4.375 - CRYPT_START))
const CRYPT_DECK := Rect2(CRYPT_OPENING.position, Vector2(CRYPT_WIDTH, -3.15 - CRYPT_START))
const DAIS := TERRACE + 1.08
const STREET := 0.078
const COURT_CENTER := Vector3(-43, STREET, 4)
const COURT_HALF := Vector2(19, 16.5)
const COURT_GATE := 2.8
const LIFT := 4.25
const THRESHOLD := -4.6
const LANDING := -16.4
const BRIDGE_RUN := 15.0
const BRIDGE_START := 19.5
var bridge_drop := LIFT
var courtyard_enabled := false
var pool: Room.Furniture
var plans := {}
var houses: Array[House] = []
var samples: Array[Dictionary] = []
var indoor_bunks := {}
var _resident_batches := {}
var porch_contacts: Array[PackedVector3Array] = []
var forge: Transform3D
var lanterns := PackedVector3Array()
var hearths := PackedVector3Array()
var ramps := PackedVector3Array()
var stairs := PackedVector3Array()
var _waypost_labels: Array[Dictionary] = []
const FOUNTAIN := Vector2(1.84, 2.04)
const WAYPOST := Vector2(2.07, 12.26)
const GATE := Vector2(0, 9.1)
# +Z leads out of town. Keep the bridge and throat of the barbican in line.
const APPROACH := [Vector2(0, 19.5), Vector2(0.9, 16.2), Vector2(0.56, 14.1),
		Vector2(-0.4, 11.74), Vector2(0, 9.72)]
const HIGH_STREET := [Vector2(0, 9.83), Vector2(0, 8.04), Vector2(-0.96, 5.23),
		Vector2(-0.88, 2.69), Vector2(-0.38, 0.95), Vector2(0, -1.08)]
const INN_LANE := [HIGH_STREET[3], Vector2(-3.23, 2.83), Vector2(-6.44, 3.74),
		Vector2(-9.03, 3.25), Vector2(-12.5, 3.93), Vector2(-14.5, 4.19), Vector2(-17.97, 3.53)]
const CART_LANE := [HIGH_STREET[2], Vector2(1.64, 4.33), Vector2(4.12, 3.26),
		Vector2(7.41, 1.97), Vector2(9.72, 2.05), Vector2(12.79, 2.85), Vector2(15.72, 1.88)]
const MILL_PATH := [APPROACH[3], Vector2(-2.3, 11.12), Vector2(-5.72, 10.975), Vector2(-7.59, 11.21),
		Vector2(-8.046, 13.33), Vector2(-9.13, 15.48), Vector2(-11.41, 16.13)]
const CAMP_PATH := [APPROACH[2], Vector2(2.47, 14.505), Vector2(4.51, 14.589), Vector2(5.41, 14.88)]


func _lantern(at: Vector3) -> void:
	super(at)
	lanterns.append(frame * at)


func _hearth(at: Vector3, diameter: float) -> void:
	_fire(at, diameter)
	hearths.append(frame * (at + Vector3.UP * (0.68 * diameter)))


func build(seed_value: int, with_depths := false) -> void:
	playable = with_depths
	buildings.pool = pool
	pool = buildings.library()
	if not pool:
		return
	_random.seed = seed_value
	_land()
	_walls()
	_palace()
	_abbey()
	_east_court()
	_market()
	_trades()
	_lane_homes(seed_value)
	_stockyard()
	_farms(seed_value)
	_camp()
	_graves()
	_watchtower()
	if playable:
		_undercroft()
	_plan_housing()


func _land() -> void:
	_ramp_sites.clear()
	_wheel_slots.clear()
	_approach_outline.clear()
	if playable:
		# Split the deck round the ramp. The old solid plinth filled the rooms.
		for side in [-1, 1]:
			_slab(Vector3(side * 12.425, -0.13, 0), Vector3(21.85, 0.24, 39.0), STONE, CRYPT_DECK)
			_slab(Vector3(side * 12.425, -0.02, 0), Vector3(21.85, 0.031, 39.0), MOSS, CRYPT_DECK)
			_box(Vector3(side * 22.7, -3, 0), Vector3(1.1, 5.9, 39), STONE)
			_box(Vector3(0, -3, side * 18.95), Vector3(45, 5.9, 1.1), STONE)
		_box(Vector3(0, -0.13, 7.45), Vector3(3, 0.24, 24.1), STONE)
		_box(Vector3(0, -0.02, 7.45), Vector3(3, 0.031, 24.1), MOSS)
	else:
		_box(Vector3(0, -1.91, 0), Vector3(46.4, 3.55, 38.45), STONE)
		_box(Vector3(0, -0.21, 0), Vector3(46.7, 0.40, 39.0), MOSS)
	# A broken rock course masks the sea-facing foundation below the plateau.
	for side: int in [-1, 1]:
		for i in 20:
			var p := Vector3(side * 23.05, -1.88, (i - 9.5) * 1.9)
			if courtyard_enabled and side < 0 and absf(p.z - COURT_CENTER.z) < 3.0:
				p.y -= 2.2
			_rock(p, Vector3(2.65, 4.6 + 0.45 * sin(i), 3.9), STONE)
			var tuft := p + Vector3.UP * (1.52 + 0.26 * sin(i * 2.11 + side))
			_rock(tuft, Vector3(2.32, 1.6, 3.6), MOSS)
		for i in 24:
			if side > 0 and i in [11, 12]:
				continue
			# Leave room for a rotated rock's longest axis inside the north edge.
			var p := Vector3((i - 11.5) * 1.91, -1.9, 19.08 if side > 0 else -18.73)
			_rock(p, Vector3(3.65, 4.6, 2.6), STONE)
			_rock(p + Vector3.UP * (1.54 + 0.19 * cos(i * 3.77)), Vector3(3.2, 1.38, 1.68), MOSS)
	# Compacted earth shows at the ragged edges of the two lanes. The busiest
	# route has larger, paler setts with a continuous bond through the arch.
	_slab(Vector3(0, -0.06, 2.28), Vector3(38.75, 0.254, 13.8), Color("765c49"), CRYPT_DECK if playable else Rect2())
	if playable:
		_box(Vector3(CRYPT_X, 0.022, -3.885), Vector3(CRYPT_WIDTH, 0.09, 1.47), Color("765c49"))
	# Reserve the grades first. Emit the stone after the wheel strips so
	# only their exposed footprints are cut into the courses.
	var foot := Vector3(0, -0.01, MILL_PATH[0].y)
	var finish_depth := TRACK_Y - foot.y
	if playable:
		_ramp_sites.append(Grade.new(Vector3(0, 0.067, 9.18), foot, 2.44, finish_depth))
		_ramp_sites.append(Grade.new(Vector3(WEST_RAMP_X, TERRACE + 0.006, -4.36),
				Vector3(WEST_RAMP_X, 0.065, 2.64), WEST_RAMP_WIDTH, finish_depth))
	var road := lane(APPROACH)
	var mill := lane(MILL_PATH)
	var camp := lane(CAMP_PATH)
	_track(road, 2.98, [mill, camp], true)
	for site in _ramp_sites:
		_ramp(site.start, site.end, site.width, site.finish)
	_track(mill, 0.828, [road])
	_track(camp, 1.19, [road])
	_pave(INN_LANE, 1.43)
	_pave(CART_LANE, 1.69)
	_pave(HIGH_STREET, 2.65, true)
	if playable:
		for side in [-1, 1]:
			_slab(Vector3(side * 10.825, 1.18, -11.5), Vector3(18.65, 2.48, 14.25), STONE, CRYPT_SHAFT)
		var roof_run := CRYPT_SHAFT.end.y - CRYPT_OPENING.end.y
		_box(Vector3(CRYPT_X, TERRACE - 0.14, CRYPT_OPENING.end.y + roof_run / 2),
				Vector3(CRYPT_WIDTH, 0.2, roof_run), STONE)
		_box(Vector3(0, 2.31, -11.5), Vector3(3.0, 0.2, 14.25), STONE)
	else:
		for i in 7:
			_wood(Vector3(0, -0.052 - i * 0.021, 19.58 + i * 0.33), Vector3(3.8, 0.16, 0.308), EDGE)
		_box(Vector3(0, TERRACE * 0.5 - 0.04, -11.5), Vector3(40.3, TERRACE + 0.03, 14.25), STONE)
	_path(Vector3(0, TERRACE - 0.01, -11.5), 40.3, 14.25, 1.55, ASH, CRYPT_OPENING if playable else Rect2())
	if playable:
		_stairs(Vector3(1.91, 0.095, -4.47), 1.14, TERRACE - 0.09, 12, 0.29)
	else:
		_stairs(Vector3(0, 0.095, -4.47), 4.85, TERRACE - 0.09, 12, 0.29)
	for side: int in [-1, 1]:
		var inset := 0.35 if playable and side < 0 else 0.0
		_lot((11.15 + inset) * side, -4.25)
		_wall(Vector3(0, 1.21, 0), 17.22, 2.49, 0.47, 4)
		_box(Vector3(0, 2.49, 0), Vector3(17.28, 0.21, 0.67), ASH)
		for j in 13:
			_box(Vector3((j - 6) * 1.35, 2.86, 0), Vector3(0.82, 0.61, 0.51), STONE)
		# Leave both playable approaches clear of the tower collars.
		_lot(3.86 * side, -4.16)
		_tower(1.53, 4.34, 2.04, false, STONE, 0, Vector3.BACK)
		_standard(Vector3(0, 1.79, 0.804), 0.79)
		_lot(-3.25 if playable and side < 0 else 2.414 * side, -1.34, 0.43)
		_put("block", Vector3.UP * 0.354, Vector3(0.49, 0.764, 0.47), STONE)
		_put("block", Vector3.UP * 0.773, Vector3(0.581, 0.141, 0.59), ASH)
		_round(Vector3.UP * 1.009, 0.249, 0.372, BRONZE, "cap")
		_put("shaft", Vector3.UP * 1.38, Vector3(0.343, 0.411, 0.343), EMBER, LAMP)
		_round(Vector3.UP * 1.69, 0.543, 0.28, LEAD, "bell")
		_round(Vector3.UP * 1.864, 0.104, 0.119, GOLD)
		_lot(0, 0, TERRACE)
		for j in 4:
			_cypress(side * (5 + j * 1.42), -5.39, 2.2 + (j % 3) * 0.57)
		_lot(0, 0)
		for j in 6:
			var z := 5 - j * 4
			if courtyard_enabled and side < 0 and absf(z - COURT_CENTER.z) < 2.0:
				# Keep the same nine canopy draws as _cypress.
				for i in 9:
					_random.randf()
			else:
				_cypress(side * 22.15, z, 3 + 1.35 * cos(j))
	_lot(0, 0)


func _grip_surface(a: Vector3, b: Vector3, width: float) -> void:
	var side := Vector3.RIGHT * width * 0.5
	ramps.append_array(PackedVector3Array([a - side, a + side, b + side, b + side, b - side, a - side]))


## One walkable face beneath the stone courses, with no lips between tiles.
func _ramp(a: Vector3, b: Vector3, width: float, finish_depth := 0.0) -> void:
	# Both the collision faces and the visible courses use city coordinates.
	var base := frame
	frame = Transform3D.IDENTITY
	_grip_surface(a, b, width)
	# Streets meet the visible finish above the structural deck. Underground
	# flights carry no road finish and do not reserve space on the street.
	if finish_depth > 0:
		a.y += finish_depth
		b.y += finish_depth
	var tilt := Basis(Vector3.RIGHT, atan2(a.y - b.y, b.z - a.z))
	var count := ceili(a.distance_to(b) / 0.44)
	for i in count:
		var p := a.lerp(b, (i + 0.5) / count)
		_road_piece("block", p - tilt.y * 0.07, Vector3(width, 0.14, a.distance_to(b) / count - 0.01),
				COBBLE if i % 2 else ASH, tilt, _wheel_slots if finish_depth > 0 else [])
	frame = base


func _undercroft() -> void:
	_lot(0, 0)
	var run := THRESHOLD - LANDING
	var drop := STREET - LANDING_Y
	var slope := Basis(Vector3.RIGHT, -atan2(drop, run))
	var span := Vector2(drop, run).length()
	var mid := Vector3(0, (STREET + LANDING_Y) / 2.0, (THRESHOLD + LANDING) / 2.0)
	_ramp(Vector3(0, LANDING_Y, LANDING), Vector3(0, STREET, THRESHOLD), 3)
	_box(Vector3(0, LANDING_Y - 0.12, -17.4), Vector3(8.4, 0.24, 2.1), STONE)
	for side in [-1, 1]:
		_box(Vector3(side * 3.33, LANDING_Y - 0.12, -16), Vector3(1.74, 0.24, 1.1), STONE)
	for side in [-1, 1]:
		_box(mid + Vector3(side * 1.53, 1.1, 0), Vector3(0.24, 2.8, span), STONE, slope)
		_box(mid + Vector3(side * 1.29, 0.04, 0), Vector3(0.17, 0.16, span), ASH, slope)
		for i in 4:
			var p := mid + slope.z * (span * 0.5 - 0.35 - i * 3.12)
			var post := p + Vector3(side * 1.22, 0, 0)
			_box(post + Vector3.UP, Vector3(0.29, 2.1, 0.43), ASH)
			_fire(post + Vector3(-side * 0.21, 0.73, 0.11), 0.54)
			if side == 1:
				_arch(p + Vector3.UP * 0.82, 1.13, 0.24, 0.38, ASH)
	# A continuous walking surface under the planks connects the raised gate to the island.
	var pitch := Basis(Vector3.RIGHT, atan2(bridge_drop, BRIDGE_RUN))
	var length := Vector2(BRIDGE_RUN, bridge_drop).length()
	var center := Vector3(0, -bridge_drop / 2, BRIDGE_START + BRIDGE_RUN / 2)
	_grip_surface(Vector3(0, 0, BRIDGE_START), Vector3(0, -bridge_drop, BRIDGE_START + BRIDGE_RUN), 3.7)
	_wood(center - pitch.y * 0.14, Vector3(3.7, 0.24, length + 0.12), OAK, pitch)
	for i in 46:
		var p := center + pitch.z * ((i + 0.5) / 46.0 - 0.5) * length
		_wood(p - pitch.y * 0.034, Vector3(3.84, 0.068, length / 46.0 - 0.012), _tone(EDGE), pitch)
		if i % 6 == 0:
			for side in [-1, 1]:
				_wood(Vector3(side * 1.75, p.y - 2.5, p.z), Vector3(0.23, 6.55, 0.23))
	for side in [-1, 1]:
		_wood(center + Vector3(side * 1.75, 0.69, 0), Vector3(0.15, 0.16, length), EDGE, pitch)


func _stairs(at: Vector3, width: float, rise: float, count: int, run: float,
		landing_depth := 0.0) -> void:
	if playable:
		# Join the tread noses and keep the top tread level with the landing.
		var crest := at + Vector3(0, rise + 0.0025, run)
		var first := at + Vector3(0, rise / count + 0.0025, count * run)
		var foot := at + Vector3(0, -0.04, count * run + 0.55)
		_collision_ramp(first, foot, width)
		_collision_ramp(crest, first, width)
		_collision_ramp(crest - Vector3.BACK * (run + landing_depth), crest, width)
	for step in count:
		var h := rise * (count - step) / count
		var center := at + Vector3(0, h * 0.5 - 0.03, (step + 0.5) * run)
		if playable:
			_put("step", center, Vector3(width, h + 0.065, run + 0.013), _tone(ASH, 0.065))
		else:
			_box(center, Vector3(width, h + 0.065, run + 0.013), _tone(ASH, 0.065))
		for side: int in [-1, 1]:
			_box(center + Vector3(width * 0.5 * side, h * 0.5 + 0.1, 0), Vector3(0.23, 0.28, run), STONE)


func _collision_ramp(a: Vector3, b: Vector3, width: float) -> void:
	var side := Vector3.RIGHT * width * 0.5
	stairs.append_array(frame * PackedVector3Array([
			a - side, a + side, b + side, b + side, b - side, a - side]))


func _curtain(a: Vector2, b: Vector2, h: float, west_gate := false) -> void:
	var delta := b - a
	var length := delta.length()
	var center := (a + b) * 0.5
	_lot(center.x, center.y, 0, -rad_to_deg(delta.angle()))
	var opening := Rect2()
	if west_gate:
		var x := center.y - COURT_CENTER.z
		opening = Rect2(x - COURT_GATE / 2, -1, COURT_GATE, 2)
		_box(Vector3(x, h * 5 / 6, 0), Vector3(COURT_GATE, h / 3, 0.88), STONE)
		weather_cover.append(frame * AABB(Vector3(opening.position.x, h, -0.55), Vector3(COURT_GATE, 0, 1.1)))
	_slab(Vector3(0, h * 0.5, 0), Vector3(length, h, 0.88), _tone(STONE), opening)
	# Bond courses on both sides, leaving narrow shadow lines at the joints.
	for row in 6:
		var n := ceili(length / 1.56) + row % 2
		for i in n:
			var p := Vector3(((i + 0.5) / n - 0.5) * length, (row + 0.5) * h / 6, 0)
			_slab(p, Vector3(length / n - 0.023, h / 6 - 0.02, 0.96), _tone(COBBLE),
					opening if row < 4 else Rect2())
	for y in [0.21, h - 0.26, h]:
		_slab(Vector3(0, y, 0), Vector3(length, 0.19, 1.14), ASH, opening if y < 1 else Rect2())
	var merlons := ceili(length / 1.31)
	for i in merlons:
		var x := ((i + 0.5) / merlons - 0.5) * length
		_box(Vector3(x, h + 0.35, 0.22), Vector3(0.74, 0.67, 0.6), STONE)
		_box(Vector3(x, h + 0.7, 0.22), Vector3(0.81, 0.11, 0.69), ASH)
		if i % 3 == 1 and not (west_gate and absf(x - opening.get_center().x) < COURT_GATE / 2 + 0.21):
			_box(Vector3(x, h * 0.48, 0), Vector3(0.41, h, 1.32), STONE)
			_box(Vector3(x, h * 0.68, 0), Vector3(0.13, 0.78, 1.34), IRON)


func _tower(d: float, h: float, roof: float, flag := false, tint := STONE,
		base_y := 0.0, exposure := Vector3.ZERO) -> void:
	# Turrets on inhabited buildings spring from the arcade or roof, above
	# the occupied volume. Freestanding towers still stand on the ground.
	var bottom := base_y - (h - base_y) * 0.01 - 0.07
	var sill := h - 1.66
	_round(Vector3.UP * ((bottom + sill) / 2), d, sill - bottom, tint)
	_round(Vector3.UP * (h - 0.38), d, 0.76, tint)
	var lantern := buildings.shell(frame.translated_local(Vector3.UP * (h - 1.21)), "turret")
	lantern.turret(d, tint, exposure.normalized())
	for y in [base_y + 0.19, h - 1.97, h - 0.38, h]:
		_round(Vector3.UP * y, d + 0.21, 0.19, ASH)
	_round(Vector3.UP * (h - 0.17), d * 1.13, 0.22, STONE)
	if roof <= 0.0:
		for i in 10:
			var turn := Basis(Vector3.UP, i * TAU / 10)
			_box(turn * Vector3(0, h + 0.37, d * 0.47), Vector3(d * 0.166, 0.69, 0.43), ASH, turn)
		return
	_round(Vector3.UP * (h + 0.33), d * 1.31, 0.54, LEAD, "cap")
	_round(Vector3.UP * (h + roof * 0.5 + 0.32), d * 1.05, roof, COOL, "spire")
	for j in 3:
		var t := j * 0.24
		_round(Vector3.UP * (h + 0.41 + roof * t), d * (1.11 - t), 0.108, LEAD)
	_round(Vector3.UP * (h + roof + 0.3), 0.21, 0.37, GOLD, "cap")
	if flag:
		_pennant(Vector3.UP * (h + roof + 0.39), d * 0.59)


func _walls() -> void:
	for side: int in [-1, 1]:
		var a := Vector2(3.5 * side, 9.1)
		# Each stretch follows the yards on its inner side.
		var bend := Vector2(-8.4, 9.68) if side < 0 else Vector2(9.82, 10.04)
		var b := Vector2(-17.1, 8.99) if side < 0 else Vector2(16.79, 8.57)
		var c := Vector2(20.1 * side, 5.9)
		var d := Vector2(20.1 * side, -17.45)
		_curtain(a, bend, 3.36)
		_curtain(bend, b, 3.36)
		_curtain(b, c, 3.36)
		_curtain(c, d, 4.22, courtyard_enabled and side < 0)
		for p in [b, Vector2(c.x, -4.3), d]:
			_lot(p.x, p.y)
			var outside := Vector3.BACK if p == b else Vector3.RIGHT * side
			_tower(2.74, 5.02 if p == b else 6.12, 0.0 if p == b else 3.7, false, STONE, 0, outside)
		_lot(a.x, a.y)
		_tower(2.91, 5.95, 3.8, true, STONE, 0, Vector3.BACK)
		_standard(Vector3(0, 2.87, 1.5), 1.04)
	_curtain(Vector2(-20, -17.45), Vector2(20, -17.45), 5.2)
	_lot(GATE.x, GATE.y)
	frame.basis = frame.basis.scaled_local(Vector3(1.52, 1.21, 1.52))
	gate()
	_lot(0, 0)


## Gable front faces +Z. Overlapping courses catch grazing light on both slopes.
func _gable(w: float, d: float, y: float, rise: float, tint: Color, wall: Color,
		rose := Vector2.ZERO) -> void:
	var half := w * 0.5 + 0.29
	var slope := Vector2(half, rise).length()
	weather_cover.append(frame * AABB(Vector3(-half, y + 0.11, -d * 0.5 - 0.32),
			Vector3(2.0 * half, 0, d + 0.64)))
	var rows := ceili(slope / 0.49)
	var pitch := atan2(rise, half)
	if rose == Vector2.ZERO:
		_put("gable", Vector3.UP * (y + rise * 0.5), Vector3(2.0 * half, rise, d), wall)
	else:
		var front := buildings.shell(frame.translated_local(Vector3.BACK * d/2), "rose")
		front.rose_head(half, y, rise, rose.x, rose.y, wall)
		_put("gable", Vector3(0, y + rise/2, -d/2 + 0.1), Vector3(2*half, rise, 0.2), wall)
		var end: Transform3D = _groups[MASONRY + "_gable"].poses[-1]
		porch_contacts.append(end * _shapes.gable.get_faces())
	for side: int in [-1, 1]:
		var tilt := Basis(Vector3.BACK, -side * pitch)
		var center := Vector3(side * half * 0.5, y + 0.5 * rise, 0)
		for i in rows:
			var p := center + tilt * Vector3(side * slope * (0.5 - (i + 0.5) / rows), 0.06, 0)
			_box(p, Vector3(slope / rows + 0.07, 0.138, d + 0.64), _tone(tint, 0.085),
					Basis(Vector3.BACK, -side * (pitch - 0.105)))
		for end: int in [-1, 1]:
			var z: float = end * (d * 0.5 + 0.32)
			_beam(Vector3(side * half, y, z), Vector3(0, y + rise, z), 0.235, 0.15)
			_beam(Vector3(side * half, y + 0.135, z), Vector3(0, y + rise + 0.135, z), 0.07, 0.18, EDGE)
		_wood(Vector3(half * side, y - 0.08, 0), Vector3(0.14, 0.19, d + 0.71))
	_wood(Vector3(0, y + rise + 0.1, 0), Vector3(0.22, 0.22, d + 0.97))


func _rose(at: Vector3, radius: float) -> void:
	# Scale the whole rosette together. A thicker glass disc alone would hide the tracery.
	var base := frame
	frame = frame.translated_local(at)
	frame.basis = frame.basis.scaled_local(Vector3.ONE * (radius / 0.4))
	_round_window(Vector3.ZERO, 0.4, true)
	for i in 8:
		var turn := Basis(Vector3.BACK, i * PI / 4)
		var tip := turn * Vector3(0, 0.395, 0.052)
		for side: int in [-1, 1]:
			var mid := turn * Vector3(0.076 * side, 0.217, 0.052)
			_beam(tip, mid, 0.023, 0.042, IRON, MASONRY)
			_beam(mid, turn * Vector3(0, 0.084, 0.052), 0.021, 0.042, IRON, MASONRY)
	_put("shaft", Vector3.BACK * 0.067, Vector3(0.158, 0.052, 0.158), BRONZE, MASONRY, Basis(Vector3.RIGHT, PI / 2))
	frame = base


func _palace() -> void:
	_lot(0, -13.15, TERRACE)
	_wall(Vector3(0, 0.49, 0), 14.8, 1.08, 7.7, 2)
	_box(Vector3(0, 1.018, 0), Vector3(14.74, 0.124, 7.7), ASH)
	_stairs(Vector3(0, 0, 3.85), 4.0, 1.08, 6, 0.33, 7.7 * 0.06)
	# Stop the paving at the terrace edge across both the ramp and stairs.
	_path(Vector3(0, 0.029, 7.35), 3.94, 5.2, 0.72, COBBLE,
			Rect2(-1.97, 8.68, 3.94, 1.3) if playable else Rect2())
	# Raised keep, recessed arcades, a pair of lower wings and a crown of spires.
	for side: int in [-1, 1]:
		_lot(4.56 * side, -13.36, DAIS)
		var wing := _building("wing", 4.26, 5.15, 5.73, LIME, 1 if side < 0 else 3)
		_pitch(wing, 2.57, ASH, COOL)
		_box(Vector3(0, 2.94, 2.77), Vector3(4.86, 0.29, 1.27), STONE)
		frame.origin.z += 3.16
		_gallery(4.46, 1, 1.73, ASH)
		_lot(6.69 * side, -10.3, DAIS)
		_tower(2.6, 7.4, 4.85, true, LIME, 2.81, Vector3(side, 0, 1))
		_standard(Vector3(0, 4.03, 1.35), 1.17)
		_lot(3.26 * side, -15.47, DAIS)
		_tower(3.3, 9.15, 5.84, false, ASH, 5.61, Vector3.FORWARD)
		_lot(2.23 * side, -10.42, DAIS)
		_tower(1.76, 8.78, 4.13, false, LIME, 2.83, Vector3.BACK)
	_lot(0, -14.84, DAIS)
	_tower(4.1, 11.48, 6.07, true, ASH, 7.81, Vector3.FORWARD)
	_lot(0, -12.35, DAIS)
	var keep := _building("hall", 4.86, 4.65, 8.02, ASH)
	_pitch(keep, 3.96, LIME, LEAD)
	_box(Vector3(0, 4.46, 2.57), Vector3(4.43, 0.27, 0.9), STONE)
	_arch(Vector3(0, 2.06, 2.57), 1.23, 0.36, 0.47, ASH)
	_arch(Vector3(0, 2.06, 2.7), 1.1, 0.09, 0.36, GOLD)
	for side: int in [-1, 1]:
		_round(Vector3(side * 1.24, 1.04, 2.61), 0.38, 2.09, ASH)
		_lantern(Vector3(side * 1.52, 2.08, 2.9))
		keep.add("folded_door", Vector3(side * 1.47, 1.35, 2.417), Vector3(1.67, 1.25, 1), WINE)
	_pennant(Vector3(0, 12.16, 2.6), 1.35)


func _abbey() -> void:
	_lot(ABBEY.x, ABBEY.y, TERRACE)
	_sanctuary(LEAD, true, 5.96 - TERRACE)
	_lot(-17.51, -10.41, TERRACE)
	_building("bell", 2.03 * 1.21, 2.31 * 1.21, 3.9 * 1.21, STONE)
	frame.basis = frame.basis.scaled_local(Vector3.ONE * 1.21)
	_belfry(3.9)


func _sanctuary(roof := LEAD, cross := true, parapet := 0.0) -> void:
	# The abbey backs onto the north parapet. Its upper lights sit above
	# the battlements. The free-standing cathedral has a full-height bay.
	var rear_y := (parapet + 5.26) / 2 if parapet > 0 else 2.41
	var rear_height := minf(2.42, 5.26 - parapet - 0.54)
	var rose_y := rear_y if parapet > 0 else 3.64
	var rose_size := minf(2.36, 5.26 - parapet - 0.42)
	var nave := buildings.shell(frame, "nave")
	nave.render = ASH
	nave.light = "arched_light"
	for side: int in [-1, 1]:
		var turn := Basis(Vector3.UP, side * PI/2)
		nave.frame = Transform3D(turn, turn.z * 2.78)
		nave._strip(-3.85, 3.85, 0, 5.26, [-2.88, -0.96, 0.96, 2.88], 2.91, Vector2(0.7, 2.51))
		nave.frame = Transform3D(Basis.IDENTITY, Vector3.BACK * 3.87)
		nave._strip(minf(side*1.02, side*2.78), maxf(side*1.02, side*2.78), 0, 4.17,
				[side*1.93], 2.78, Vector2(0.54, 2.25))
		nave._panel(minf(side*1.36, side*2.78), maxf(side*1.36, side*2.78), 4.17, 5.26)
		nave.frame = Transform3D(Basis(Vector3.UP, PI), Vector3.FORWARD * 3.87)
		nave._strip(minf(side*1.18, side*2.78), maxf(side*1.18, side*2.78), 0, 5.26,
				[side*1.83], rear_y, Vector2(0.59, rear_height))
	nave.light = "rose_light"
	nave._strip(-1.18, 1.18, 0, 5.26, [0.0], rose_y, Vector2.ONE * rose_size)
	nave.frame = Transform3D(Basis.IDENTITY, Vector3.BACK * 3.87)
	nave._panel(-1.02, 1.02, 3.68, 4.17)
	nave.frame = Transform3D.IDENTITY
	_gable(5.54, 7.74, 5.26, 3.57, roof, LIME, Vector2(5.53, 2.72))
	_arch(Vector3(0, 1.94, 4.03), 1.19, 0.29, 0.61, STONE)
	_arch(Vector3(0, 1.94, 4.28), 1.06, 0.12, 0.26, ASH)
	var seed_state := _random.state
	_nave(nave)
	_random.state = seed_state
	if cross:
		_box(Vector3(0, 8.96, 4.02), Vector3(0.15, 1.66, 0.14), GOLD)
		_box(Vector3(0, 9.19, 4.02), Vector3(0.93, 0.16, 0.14), GOLD)
	for side: int in [-1, 1]:
		_round(Vector3(side * 1.18, 0.99, 4.08), 0.34, 2.03, STONE)
		_lantern(Vector3(side * 1.38, 1.5, 4.37))
		_pinnacle(Vector3(side * 2.67, 5.72, 3.92), 1.65)
		var base := frame
		var turn := Basis(Vector3.UP, side * PI / 2)
		frame *= Transform3D(turn, turn.z * 2.81)
		for i in 5:
			_box(Vector3((i - 2) * 1.92, 2.79, 0), Vector3(0.43, 5.62, 0.64), STONE)
			_box(Vector3((i - 2) * 1.92, 0.94, 0.21), Vector3(0.61, 1.91, 0.69), COBBLE)
		frame = base


func _nave(nave: Buildings.House) -> void:
	# Keep a straight aisle and a turning bay on the right of the altar.
	_box(Vector3(0, 0.019, 0.73), Vector3(1.32, 0.022, 5.91), WINE)
	_box(Vector3(0, 0.46, -3.06), Vector3(1.78, 0.91, 0.75), STONE)
	_box(Vector3(0, 0.94, -3.06), Vector3(2.04, 0.14, 0.89), LIME)
	_box(Vector3(0, 0.56, -2.66), Vector3(0.09, 0.55, 0.06), GOLD)
	_box(Vector3(0, 0.65, -2.66), Vector3(0.41, 0.09, 0.06), GOLD)
	for i in 3:
		nave.add("pew", Vector3(-1.68, 0.012, 2.43 - i * 1.29), Vector3.ONE, EDGE)
	for side: int in [-1, 1]:
		_box(Vector3(0.61 * side, 0.032, 0.73), Vector3(0.04, 0.012, 5.91), GOLD)
		_lantern(Vector3(side * 0.74, 1.23, -3.05))
		for z in [-2.55, 0.0, 2.55]:
			_wood(Vector3(side * 2.48, 2.55, z), Vector3(0.17, 5.1, 0.19))
			_beam(Vector3(side * 2.48, 3.48, z), Vector3(side * 0.93, 5, z), 0.19, 0.2)
			_wood(Vector3(side * 1.28, 4.98, z), Vector3(2.56, 0.19, 0.21))
	if not playable:
		return
	var base := frame
	_lot(CRYPT_X, CRYPT_START, TERRACE)
	var descent := CRYPT_KNEE - CRYPT_CREST
	var slope := Basis(Vector3.RIGHT, atan2(-descent.y, descent.z))
	var mid := descent / 2
	_ramp(CRYPT_CREST, CRYPT_KNEE, CRYPT_WIDTH)
	_ramp(CRYPT_KNEE, CRYPT_BASE, CRYPT_WIDTH)
	var span := CRYPT_OPENING.size.y
	_box(Vector3(-0.94, 0.34, span / 2), Vector3(0.12, 0.68, span), STONE)
	_wood(Vector3(-0.94, 0.71, span / 2), Vector3(0.16, 0.1, span), EDGE)
	_box(Vector3(0, 0.36, span + 0.08), Vector3(2, 0.72, 0.16), STONE)
	_lantern(Vector3(-0.94, 0.94, 0.12))
	for i in 3:
		_lantern(mid + slope.z * (i - 1) * 3.1 + Vector3(0.76, 1.03, 0))
	frame = base


func _gallery(length: float, side_bays: int, h: float, tint: Color) -> void:
	# Reserve a wider central arch. The other bays share the remaining span.
	var pitch := (length/2 - 1.08) / side_bays
	_arch(Vector3.UP * (h - 0.18), 1.08, 0.196, 0.38, tint)
	for side: int in [-1, 1]:
		for i in side_bays + 1:
			var x := (1.08 + i*pitch) * side
			_round(Vector3(x, h/2, 0), 0.332, h, tint)
			for y in [0.14, h - 0.14]:
				_box(Vector3(x, y, 0), Vector3(0.444, 0.28, 0.442), ASH)
			if i < side_bays:
				_arch(Vector3(x + side*pitch/2, h - 0.08, 0), pitch/2, 0.212, 0.4, tint, 6)


func _east_court() -> void:
	# A manor with a loggia, a hedge-lined court and two small turrets.
	var rise := 1.34
	_lot(13.6, -13.96, TERRACE)
	_wall(Vector3.UP * (rise * 0.5), 10.62, rise, 5.75, 3, COBBLE)
	_box(Vector3(0, rise - 0.06, 0.13), Vector3(10.64, 0.12, 6.01), ASH)
	_stairs(Vector3(2.68, 0, 2.88), 1.79, rise, 6, 0.244, 2.88 - 5.75 * 0.44)
	_lot(13.6, -14.74, TERRACE + rise)
	var manor := _building("manor", 8.25, 3.95, 4.8, PARCHMENT)
	_pitch(manor, 2.17, LIME, Color("854736"))
	_box(Vector3(0, 2.68, 2.31), Vector3(8.6, 0.26, 1.22), ASH)
	frame.origin.z += 2.447
	_gallery(7.85, 2, 1.56, STONE)
	for side: int in [-1, 1]:
		_lot(13.6 + side * 4.15, -12.85, TERRACE + rise)
		_tower(1.95, 5.61, 2.94, false, LIME, 2.65)
	# The hedge terminates before the central arch. Leave the right side
	# entirely open to the return from the stair landing.
	_lot(10.91, -11.59, TERRACE + rise)
	_box(Vector3.UP * 0.22, Vector3(2.44, 0.43, 0.81), STONE)
	for i in 4:
		_rock(Vector3((i - 1.5) * 0.51, 0.62, 0), Vector3(1.01, 0.91, 0.79), MOSS)
	_lot(11.25, -7.74, TERRACE)
	var armoury := _building("armoury", 5.26, 3.39, 3.68, STONE)
	_pitch(armoury, 2.47, ASH, SLATE)
	for side: int in [-1, 1]:
		_standard(Vector3(side * 1.76, 2.38, 1.87), 1.16, LEAD)
		_beam(Vector3(side * 0.85, 3.79, 1.86), Vector3(-side * 1.05, 5.38, 1.86), 0.16, 0.2, IRON, MASONRY)
		_beam(Vector3(side * 1.08, 4.33, 1.91), Vector3(side * 0.45, 3.52, 1.91), 0.095, 0.13, GOLD, MASONRY)
	_shield(Vector3(0, 4.36, 2.04))
	_lot(15.82, -7.27, TERRACE)
	for j in 6:
		var x := 0.41 * (j - 2.5)
		_wood(Vector3(x, 1.29, 0), Vector3(0.08, 2.56, 0.08))
		_round(Vector3(x, 2.84, 0), 0.22, 0.62, ASH, "spire")
		if j % 2:
			_shield(Vector3(x - 0.2, 0.83, 0.17))
	_wood(Vector3(0, 1.56, 0), Vector3(2.8, 0.16, 0.21), OAK)
	for x in [-1.32, 1.32]:
		_wood(Vector3(x, 0.89, 0), Vector3(0.2, 1.78, 0.21), OAK)


func _shield(p: Vector3) -> void:
	for i in 7:
		var x := (i - 3) * 0.113
		_box(p + Vector3(x, absf(x) * 0.58, 0), Vector3(0.115, 1.09 - absf(x) * 1.22, 0.086),
				GOLD if i in [0, 3, 6] else WINE)
	_box(p + Vector3(0, 0.15, 0.055), Vector3(0.8, 0.09, 0.06), GOLD)


func _record_home(id: String, plan: Room) -> void:
	plan.pose = frame
	var home := House.new()
	home.id = id
	houses.append(home)
	plans[id] = plan
	for item in plan.furniture:
		var sample: Dictionary = item.duplicate()
		sample.lot = id
		sample.transform = frame * item.transform
		sample.box = frame * item.box
		samples.append(sample)


## Spare bunks belong to furnished interiors. A clear patch of pavement
## cannot establish that a location is a room.
func _room_bunks(room: Room, lot: String, inventory: Array[Dictionary], slots: Dictionary) -> void:
	if not room or room.role in ["kitchen", "croft", "granary", "mill", "beacon", "studio"]:
		return
	var half := room.width / 2 - 0.2
	var back := room.depth / 2 - 0.2
	var size := Vector3(0.91, 0.47, 1.65)
	if half < 1.64 or back < 0.86:
		return
	for wall: int in [-1, 1]:
		for end: int in [-1, 1]:
			if end == 1 and back < 1.74:
				continue
			var center := Vector3(wall * (half - 0.5), Room.FLOOR, end * (back - 0.86))
			var basis := Basis(Vector3.UP, PI if wall < 0 else 0.0)
			for lift: float in [0.0, 1.16]:
				var low := center + Vector3.UP * lift - Vector3(size.x, 0, size.z) / 2
				if not room._fits(AABB(low, Vector3(size.x, 1.02, size.z)), half, wall):
					continue
				var pose := room.pose * Transform3D(basis, center + Vector3.UP * (lift + size.y / 2))
				var inverse := pose.affine_inverse()
				var occupied := false
				for point in _workstations:
					var local := inverse * point
					if absf(local.x) < 0.455 + 0.30 and absf(local.z) < 0.825 + 0.30:
						occupied = true
						break
				if not occupied:
					slots[pose] = {"lift": lift, "lot": lot, "inventory": inventory}


## Finish the static recipe before collision extraction, cache writes or
## deferred rendering. Only approved room slots can receive a bunk.
func _plan_housing() -> void:
	if _workstations.is_empty():
		return
	var slots := {}
	for house in buildings.models:
		_room_bunks(house.room, house.id, buildings.samples, slots)
	for id: String in plans:
		_room_bunks(plans[id], id, samples, slots)
	if slots.is_empty():
		return
	var library := buildings.library()
	var previous := frame
	var demand := _workstations.duplicate()
	if demand.size() > 1:
		demand.append(demand.front()) # Local watch starts near the first station.
	for point: Vector3 in demand:
		var nearest := INF
		var chosen := Transform3D.IDENTITY
		for pose: Transform3D in slots:
			var lift: float = slots[pose].lift
			var aisle := pose.origin - Vector3.UP * (0.235 + lift) - pose.basis.x * 0.90
			if absf(aisle.y - point.y) > 1.0:
				continue
			var distance := point.distance_to(aisle) + lift
			if distance < nearest:
				nearest = distance
				chosen = pose
		if not is_finite(nearest):
			continue
		var slot: Dictionary = slots[chosen]
		slots.erase(chosen)
		var sample := library.place("bed", 0, chosen.origin, chosen.basis)
		sample.lot = slot.lot
		slot.inventory.append(sample)
		indoor_bunks[Transform3D(chosen.basis, sample.box.get_center())] = slot.lift
		if slot.lift > 0:
			frame = chosen
			for z: float in [-0.77, 0.77]:
				_wood(Vector3(0.02, -0.25, z), Vector3(0.94, 0.08, 0.10), OAK)
	frame = previous


## Worker batches share materials with the scenery, but have a shorter range.
func _draw_groups() -> Dictionary:
	var batches := super._draw_groups()
	if motion.awaiting_workers:
		batches = batches.duplicate()
		_resident_batches = motion.extract_workers(batches)
	return batches


func attach_streamed(host: Node3D, library: RefCounted, scheduler: Node,
		prefix := "", layers := 0) -> void:
	motion.awaiting_workers = scheduler != null and not motion.workers.is_empty()
	attach(host)
	if not _resident_batches.is_empty():
		var radius := 0.0
		for worker in motion.workers:
			radius = maxf(radius, worker.frame.origin.length())
		scheduler.queue_actor(host, _publish_workers.bind(host, library, prefix, layers, motion,
				_resident_batches), radius)
		_resident_batches = {}


static func _publish_workers(host: Node3D, library: RefCounted, prefix: String, layers: int,
		rig: Motion, batches: Dictionary) -> void:
	attach_batches(host, batches, null)
	bind(host, library, prefix, layers)
	rig.bind(host, true)


func attach(host: Node3D) -> void:
	super.attach(host)
	if playable and not motion.workers.is_empty():
		var beds: Array[Transform3D] = []
		for inventory in [buildings.samples, samples]:
			for item: Dictionary in inventory:
				if item.asset == "bed":
					beds.append(Transform3D(item.transform.basis, item.box.get_center()))
		host.set_meta(&"resident_beds", beds)
		host.set_meta(&"indoor_bunks", indoor_bunks)
	if playable:
		_occlusion.houses(buildings.models)
		_occlusion.houses(houses)
		_occlusion.attach(host, "BuildingOcclusion")
	if not houses.is_empty():
		var glass := House.glazing()
		for home in houses:
			home.attach(host, pool.materials, glass)
	WaypostMesh.attach_labels(host, _waypost_labels)
	if not samples.is_empty():
		pool.attach(host, samples)


func solid_chunks() -> Array[PackedVector3Array]:
	var chunks := super.solid_chunks()
	chunks.append_array(buildings.solid_chunks())
	# The city collects box and shaft proxies in bulk. The carved post
	# has its own closed mesh. Its glass and fittings remain decorative.
	if _shapes.has("carving"):
		for pose: Transform3D in _groups[TIMBER + "_carving"].poses:
			chunks.append(pose * _shapes.carving.get_faces())
	for home in houses:
		chunks.append(home.pose * home.contacts)
	chunks.append_array(porch_contacts)
	if not samples.is_empty():
		chunks.append_array(pool.contacts(samples))
	return chunks


func _shell(plan: Room, tint: Color, roof: Color) -> void:
	var home := houses[-1]
	var w := plan.width
	var d := plan.depth
	home.build(plan, home.id, tint, roof)
	_frontage(w, d)
	var lamp := Vector3(1.09, 1.64, d * 0.5 + 0.34)
	_lantern(lamp)
	var cage := Transform3D(Basis.from_scale(Vector3(0.245, 0.367, 0.245)), lamp)
	porch_contacts.append(frame * cage * _shapes.box.get_faces())
	var half := w / 2 + 0.29
	weather_cover.append(frame * AABB(Vector3(-half, plan.height + 0.09, -d / 2 - 0.32),
			Vector3(2 * half, 0, d + 0.64)))
	# Preserve the original door plank and roof course draws for subsequent lots.
	var rows := ceili(Vector2(half, w * 0.57).length() / 0.49)
	for i in 6 + 2 * rows:
		_random.randf()


func _lane_homes(detail: int) -> void:
	# Keep a continuous alley between the uphill pair, aligned with the high house.
	const ALLEY := -15.27
	const GAP := 1.84
	var previous := _random
	_random = RandomNumberGenerator.new()
	_random.seed = hash([detail, "Inn Lane"])
	var cap_key := MASONRY + "_cap"
	var first_basin: int = _groups[cap_key].poses.size() if _groups.has(cap_key) else 0
	var pins := {}
	for id: String in ["uphill", "west", "east", "rear", "corner"]:
		var layout := RandomNumberGenerator.new()
		layout.seed = hash([detail, id, "shell"])
		var w := layout.randf_range(3.02, 3.08)
		var d := layout.randf_range(2.13, 2.21)
		var h := layout.randf_range(3.05, 3.32)
		var x := ALLEY
		var z := -2.42
		var angle := 0.0
		var roof := LEAD
		var doorstep := Doorstep.CASK
		match id:
			"uphill":
				w = layout.randf_range(3.78, 3.89)
				d = layout.randf_range(2.54, 2.65)
				h = layout.randf_range(4.02, 4.23)
			"west", "east":
				var side := -1 if id == "west" else 1
				x += side * (GAP + w) / 2
				z = 1.12 if side < 0 else 1.42
				if side > 0:
					d = layout.randf_range(2.63, 2.69)
				roof = OAK if side < 0 else STONE
				doorstep = Doorstep.CASK if side < 0 else Doorstep.CAT
			"rear":
				# Follow the splayed curtain. Keep the back wall ahead of the round tower.
				x = -16.58
				z = 5.95
				angle = 164.0
				w = layout.randf_range(3.72, 3.76)
				d = layout.randf_range(2.16, 2.2)
				roof = SLATE
				doorstep = Doorstep.WASH
			"corner":
				x = -12.43
				z = 6.98
				angle = 171.0
				w = layout.randf_range(3.49, 3.56)
				d = layout.randf_range(2.37, 2.49)
				roof = OAK
		_lot(x, z, STREET, angle + layout.randf_range(-1.4, 1.4))
		var plan := Room.new()
		if not plan.build(pool, detail, id, w, h, false, d):
			push_error("seed=%d Inn Lane lot=%s: cannot furnish room" % [detail, id])
			continue
		_record_home(id, plan)
		_shell(plan, _tone(LIME if id == "uphill" else EDGE), _tone(roof))
		if id != "uphill":
			pins[id] = _dress_cottage(w, d, h, doorstep)
	_lot(0, 0)
	if pins.size() == 4:
		_swag(pins.east, pins.corner, true)
		_swag(pins.west, pins.rear, true)
	_tub(Vector3(-10.72, STREET, 5.76), 0.438)
	# The street collision pass skips the tapered wash tubs and planters.
	if _groups.has(cap_key):
		var basins: Dictionary = _groups[cap_key]
		for i in range(first_basin, basins.poses.size()):
			porch_contacts.append(basins.poses[i] * basins.mesh.get_faces())
	_random = previous


func _shop(role: String, w: float, d: float, h: float, tint: Color, roof: Color) -> void:
	_frontage(w, d)
	var model := _building(role, w, d, h, tint)
	_pitch(model, w * 0.57, tint, roof)
	if role == "tavern":
		model.add("chimney", Vector3(w * 0.24, h + w * 0.4, -d * 0.28))
	_lantern(Vector3(1.069, 1.71, d * 0.5 + 0.32))
	# Keep the rest of the district independent of the replaced door and roof.
	for i in 6 + 2 * ceili(Vector2(w/2 + 0.29, w * 0.57).length() / 0.49):
		_random.randf()


func _market() -> void:
	# Set the awnings back against the wall. Leave room to cross from either lane.
	_lot(-5.28, 6.26, STREET, 67)
	_stall(WINE, Goods.PRODUCE)
	_lot(-3.78, 0.27, STREET, 26)
	if playable:
		# Reserve the whole west ramp before fitting the rotated bread stall.
		var depth := AWNING_OFFSET + AWNING_LENGTH * 0.5
		var overhang := absf(frame.basis.x.x) * STALL_WIDTH * 0.5 + absf(frame.basis.z.x) * depth
		frame.origin.x = minf(frame.origin.x, WEST_RAMP_X - WEST_RAMP_WIDTH * 0.5 - overhang)
	_stall(PINE, Goods.BREAD)
	_figure(Vector3(0.41, 0, 1.59), 173, COOL, Pose.SHOP, 0.96)
	_lot(3.55, 5.91, STREET, -104)
	_stall(COOL, Goods.CLOTH)
	_lot(4.42, -0.096, STREET, -12)
	_cart()
	_figure(Vector3(-1.23, 0, 0.361), 64, PINE, Pose.PORTER)
	_lot(0, 0, STREET)
	var ropes := [Vector3(-4.72, 4.28, 4.61), Vector3(3.83, 4.46, 4.39)]
	for top: Vector3 in ropes:
		_wood(top * Vector3(1, 0.5, 1), Vector3(0.104, top.y, 0.11), OAK)
		_round(top, 0.24, 0.27, GOLD, "cap")
	_swag(ropes[0], ropes[1])
	_lot(FOUNTAIN.x, FOUNTAIN.y, 0.098)
	frame.basis = frame.basis.scaled_local(Vector3.ONE * 0.9)
	for ring in 2:
		var count := 16 + 4 * ring
		for i in count:
			var turn := Basis(Vector3.UP, TAU * (i + ring * 0.5) / count)
			_put("block", turn.z * (1.18 + ring * 0.35), Vector3(0.44, 0.081, 0.36),
					_tone(ASH if ring else COBBLE), MASONRY, turn)
	_round(Vector3.UP * 0.16, 2.24, 0.28, STONE)
	_round(Vector3.UP * 0.39, 2.01, 0.35, ASH)
	_round(Vector3.UP * 0.57, 1.76, 0.033, WATER)
	_round(Vector3.UP * 0.91, 0.36, 1.24, STONE, "cap")
	_round(Vector3.UP * 1.39, 1.22, 0.23, ASH)
	_round(Vector3.UP * 1.52, 1.08, 0.045, WATER)
	_round(Vector3.UP * 1.82, 0.31, 0.67, GOLD, "spire")
	for i in 6:
		var turn := Basis(Vector3.UP, TAU * i / 6.0)
		_box(turn * Vector3(0, 0.98, 0.61), Vector3(0.055, 0.79, 0.06), WATER.lightened(0.32), turn)
	_shade_tree(-5.64, 1.731, 0.91, STREET)
	_shade_tree(4.69, -2.221, 1.167, STREET)
	_tavern()


func _tavern() -> void:
	# A two-storey tavern with a projecting mug sign and barrels outside.
	_lot(-8.6, -1.5, STREET, 12)
	_shop("tavern", 5.3, 3.76, 4.32, Color("c79567"), Color("884c39"))
	_wood(Vector3(1.82, 2.57, 2.66), Vector3(0.17, 0.18, 1.77))
	_wood(Vector3(1.82, 1.97, 3.36), Vector3(1.23, 1.14, 0.16), OAK)
	_box(Vector3(1.76, 1.98, 3.46), Vector3(0.52, 0.64, 0.087), GOLD)
	_box(Vector3(1.76, 2.26, 3.51), Vector3(0.62, 0.15, 0.085), PARCHMENT)
	_box(Vector3(2.06, 1.98, 3.47), Vector3(0.23, 0.38, 0.06), GOLD)
	_box(Vector3(2.065, 1.98, 3.51), Vector3(0.125, 0.24, 0.055), OAK)
	# Clear the threshold between the casks and the hanging sign.
	for j in 2:
		_barrel(Vector3(-2.21 + 0.767 * j, 0, 2.39))
	for i in 3:
		var x := (i - 1) * 1.386
		for side: int in [-1, 1]:
			buildings.models[-1].add("shutter", Vector3(x + side * 0.536, 3.19, 1.968),
					Vector3.ONE, PINE, Basis(Vector3.UP, side * -0.21))
		_planter(Vector3(x, 2.56, 2.141), 1.11, WINE.lightened(0.12) if i != 1 else GOLD)
	_wood(Vector3(-0.78, 2.292, 2.51), Vector3(3.57, 0.12, 1.47), WINE, Basis(Vector3.RIGHT, 0.26))
	for i in 13:
		_put("gable", Vector3(-0.78 + (i - 6) * 0.275, 2.031, 3.206), Vector3(0.275, 0.17, 0.061),
				WINE if i % 3 else GOLD, MASONRY, Basis(Vector3.BACK, PI))
	for x in [-2.45, 0.938]:
		_wood(Vector3(x, 1.057, 3.13), Vector3(0.11, 2.114, 0.11))
	_tub(Vector3(1.37, 0, 2.97), 0.53, true)
	_stack(Vector3(2.19, 0, 2.35))
	_lot(-9.12, 5.92, STREET, -20)
	_patio_table()
	_figure(Vector3(-0.919, 0, 0.607), 115, WINE, Pose.DRINK, 1.03)
	_figure(Vector3(0.82, 0, 0.78), -122, PINE, Pose.DRINK, 0.95)
	_lot(-8.32, 8.78, STREET, 177)
	for i in 2:
		_barrel(Vector3(1.33 + i * 0.65, 0, 0), 0.607)
	_planter(Vector3(0, 0.388, 0), 1.844, WINE.lightened(0.16))
	_wood(Vector3(0, 0.161, 0), Vector3(1.72, 0.31, 0.34), OAK)


func _patio_table() -> void:
	_round(Vector3.UP * 0.428, 0.412, 0.845, OAK)
	_round(Vector3.UP * 0.849, 1.53, 0.127, EDGE)
	_round(Vector3(0.25, 0.26, -1.04), 0.496, 0.51, OAK, "cap")
	_mug(Vector3(0.08, 1.036, -0.464))
	_round(Vector3.UP * 0.931, 0.553, 0.062, PARCHMENT)
	_rock(Vector3.UP * 1.047, Vector3(0.38, 0.201, 0.303), GOLD)


func _stall(color: Color, goods: Goods) -> void:
	var lean_to := goods in [Goods.CLOTH, Goods.FEED]
	var hem := 2.13 if goods == Goods.BREAD else 1.98
	for x in [-1.1, 1.1]:
		for side: int in [-1, 1]:
			var h := hem + (0.54 if lean_to and side < 0 else 0.11)
			_wood(Vector3(x, h * 0.5, side * 0.67), Vector3(0.12, h, 0.12), OAK)
		_wood(Vector3(x, hem - 0.036, 0), Vector3(0.12, 0.13, 1.68))
	var stripes := 5 if goods == Goods.BREAD else 9
	var w := STALL_WIDTH / stripes
	for i in stripes:
		var stripe := color if i % 2 == 0 else PARCHMENT
		var x := (i - (stripes - 1) * 0.5) * w
		if lean_to:
			_box(Vector3(x, hem + 0.32, 0), Vector3(w + 0.003, 0.079, 2.09),
					stripe if goods == Goods.CLOTH else MOSS, Basis(Vector3.RIGHT, 0.301))
		else:
			for side: int in [-1, 1]:
				_box(Vector3(x, hem + 0.26, side * AWNING_OFFSET), Vector3(w + 0.003, 0.078, AWNING_LENGTH),
						stripe, Basis(Vector3.RIGHT, 0.486 * side))
		_box(Vector3(x, hem - 0.086, 0.98), Vector3(w, 0.211, 0.058), stripe)
		if not lean_to:
			_put("gable", Vector3(x, hem - 0.241, 0.98), Vector3(w, 0.128, 0.058),
					stripe, MASONRY, Basis(Vector3.BACK, PI))
	_wood(Vector3(0, 0.39, 0.53), Vector3(2.23, 0.71, 0.62), OAK)
	_wood(Vector3(0, 0.76, 0.53), Vector3(2.48, 0.09, 0.77), EDGE)
	for x in [-1.03, 0, 1.03]:
		_wood(Vector3(x, 0.38, 0.87), Vector3(0.097, 0.72, 0.075))
	if goods != Goods.FEED:
		_figure(Vector3(-0.21, 0, -0.155), 12, [COOL, WINE, PINE][goods], Pose.SELL, 0.94)
	for j in 3:
		var x := (j - 1) * 0.717
		var tray := Vector3(x, 0.84, 0.569)
		_wood(tray, Vector3(0.674, 0.123, 0.65), BEAM)
		if goods == Goods.CLOTH:
			for k in 3:
				var hue: Color = [WINE, COOL, GOLD, PINE][(j + k) % 4]
				_box(tray + Vector3(k * 0.016, 0.111 + k * 0.104, 0), Vector3(0.59, 0.11, 0.558), hue)
				_box(tray + Vector3(k * 0.016, 0.111 + k * 0.104, 0.282), Vector3(0.314, 0.033, 0.022), GOLD)
			_box(tray + Vector3(0, -0.229, 0.39), Vector3(0.488, 0.69, 0.054), [WINE, COOL, PINE][j])
		elif goods == Goods.BREAD:
			for k in 3:
				var p := tray + Vector3(0.195 * (k - 1), 0.153, 0)
				_put("rock", p, Vector3(0.202, 0.187, 0.53), _tone(GOLD))
				for n in 3:
					_box(p + Vector3(0, 0.081, (n - 1) * 0.115), Vector3(0.095, 0.023, 0.039),
							PARCHMENT, Basis(Vector3.UP, 0.31))
		else:
			for i in 8:
				var p := Vector3((i % 3 - 1) * 0.181, 0.154, -0.115 + floorf((i % 6) / 3.0) * 0.214)
				if i > 5:
					p = Vector3((i - 6.5) * 0.177, 0.305, 0.016)
				_rock(tray + p, Vector3(0.212, 0.201, 0.223), [Color("b54027"), GOLD, MOSS][j])


func _trades() -> void:
	# Open-sided smithy with a hooded furnace, charcoal, anvil and hammer.
	_lot(8.48, -1.51, STREET, -11)
	forge = frame.translated_local(Vector3(1.08, 0.21, 1.27))
	_frontage(5.28, 3.24)
	_gable(5.28, 3.24, 3.02, 1.91, LEAD, OAK)
	var smithy := _building("smithy", 4.86, 2.78, 3.02, STONE)
	_wall(Vector3(1.08, 1.22, 0), 2.1, 2.47, 1.95, 6)
	# This thin face must meet the opening even on rotated lots.
	smithy.add("block", Vector3(1.08, 1.16, 0.997), Vector3(1.32, 1.27, 0.08), DARK)
	_arch(Vector3(1.08, 1.17, 1.13), 0.76, 0.22, 0.25, STONE, 5)
	_box(Vector3(1.08, 0.43, 1.15), Vector3(1.85, 0.42, 1.21), IRON)
	_hearth(Vector3(1.08, 0.62, 1.29), 0.88)
	_round(Vector3(1.08, 3.02, 0), 2.13, 1.39, STONE, "bell")
	_round(Vector3(1.08, 4.84, 0), 0.91, 3.03, STONE)
	_round(Vector3(1.08, 6.28, 0), 1.12, 0.27, ASH)
	_round(Vector3(-0.83, 0.38, 1.85), 0.82, 0.7, OAK)
	_box(Vector3(-0.83, 0.84, 1.85), Vector3(0.54, 0.48, 0.41), IRON)
	_box(Vector3(-0.83, 1.12, 1.85), Vector3(1.09, 0.23, 0.48), LEAD)
	_put("spire", Vector3(-1.61, 1.15, 1.85), Vector3(0.3, 0.59, 0.37), IRON, MASONRY, Basis(Vector3.BACK, PI / 2))
	# At rest the hammer face meets the billet, just above the anvil.
	_figure(Vector3(-0.502, 0, 1.115), 0, SLATE, Pose.SMITH, 1.077)
	# Trussed roof, horseshoe sign and a rail of tools behind the anvil.
	_wood(Vector3(0, 3.06, 1.976), Vector3(5.86, 0.182, 0.154))
	for side: int in [-1, 1]:
		_beam(Vector3(0, 3.09, 1.969), Vector3(1.47 * side, 3.97, 1.969), 0.129, 0.155)
		_beam(Vector3(2.43 * side, 2.255, 1.39), Vector3(1.61 * side, 3.037, 1.39), 0.18, 0.177)
	_wood(Vector3(0, 3.93, 1.963), Vector3(0.197, 1.827, 0.195))
	_wood(Vector3(-1.927, 2.477, 1.81), Vector3(0.092, 1.208, 0.118), OAK)
	_wood(Vector3(-1.927, 1.49, 1.83), Vector3(0.892, 0.992, 0.15), EDGE)
	for i in 9:
		var turn := Basis(Vector3.BACK, (i - 4) * 0.54)
		_box(Vector3(-1.93, 1.508, 1.929) - turn.y * 0.296, Vector3(0.183, 0.106, 0.071), BRONZE, turn)
	_wood(Vector3(-1.228, 1.806, -1.18), Vector3(2.19, 0.13, 0.149))
	for i in 4:
		var p := Vector3(-2.016 + i * 0.429, 1.09, -1.04)
		_wood(p + Vector3.UP * 0.264, Vector3(0.073, 1.121, 0.066), EDGE)
		_put("block", p + Vector3.UP * 0.712, Vector3(0.336, 0.114 + i * 0.034, 0.143), IRON)
	_stack(Vector3(-1.86, 0, 0.526))
	_tub(Vector3(0.062, 0, 2.043), 0.628)
	_box(Vector3(-0.74, 1.252, 1.781), Vector3(0.14, 0.045, 0.62), BRONZE)
	_put("box", Vector3(-0.74, 1.253, 1.96), Vector3(0.125, 0.055, 0.327), EMBER, LAMP)
	# Warehouse doors, winch and loaded pallets.
	_lot(15.48, -1.47, STREET, 5)
	_shop("warehouse", 6.49, 4.32, 3.1, OAK, COOL)
	# Suspend the hoist over the pallets, outside the loading aisle.
	_wood(Vector3(-1.43, 4.72, 3.29), Vector3(0.19, 0.19, 2.49))
	_wood(Vector3(-1.43, 3.91, 4.4), Vector3(0.043, 1.62, 0.044), GOLD)
	_crate(Vector3(-1.43, 2.21, 4.4), 0.92)
	for i in 3:
		_crate(Vector3(-1.53 - (i % 2) * 0.82, floorf(i / 2.0) * 0.77, 2.72), 0.77)
	for x in [1.99, 2.86]:
		_barrel(Vector3(x, 0, 2.79))


func _dress_cottage(w: float, d: float, height: float, doorstep: Doorstep) -> Vector3:
	var side := 1 if frame.origin.z < 4.0 else -1
	var pitch := atan2(w * 0.57, w * 0.5 + 0.29)
	for j in 4:
		var u := w * (0.36 - j * 0.063)
		var p := Vector3(u * side, height + w * 0.57 - tan(pitch) * u + 0.145, 0.53)
		_wood(p, Vector3(0.53, 0.128, 0.27), _tone(EDGE), Basis(Vector3.BACK, -side * pitch))
	var corner := Vector3(-w * 0.34, 0, d * 0.5 + 0.34)
	match doorstep:
		Doorstep.WASH:
			_wash_tub(corner)
		Doorstep.CAT:
			_tabby(_barrel(corner, 0.54))
		Doorstep.CASK:
			_barrel(corner, 0.54)
	var box := Vector3(0, height + w * 0.16 - 0.49, d * 0.5 + 0.312)
	houses[-1].planter(box)
	_blooms(box + Vector3.UP * 0.095, 0.86, GOLD)
	if height > 2.3:
		_tub(Vector3(w * 0.33, 0, d * 0.5 + 0.29), 0.473, true)
	var pin := Vector3(w * 0.281, height + 0.392, d * 0.5 + 0.584)
	_wood(pin + Vector3.FORWARD * 0.26, Vector3(0.09, 0.096, 0.66), OAK)
	return frame * pin


func _stockyard() -> void:
	# A splayed fence follows Cart Lane. A short gate closes the western gap.
	_lot(0, 0, STREET)
	var pen := [Vector2(6.91, 4.81), Vector2(7.61, 3.36), Vector2(10.32, 3.4),
			Vector2(14.73, 4.16), Vector2(14.46, 7.53), Vector2(10.01, 8.57),
			Vector2(7.19, 8.08), Vector2(6.7, 6.08)]
	for i in pen.size() - 1:
		_fence(pen[i], pen[i + 1], 0.89)
	_fence(pen[-1], pen[0], 0.69)
	for i in 23:
		var angle := i * 2.4
		var r := sqrt(i / 23.0)
		var p := Vector3(10.71 + cos(angle) * r * 3.1, -0.022, 5.84 + sin(angle) * r * 1.7)
		_put("rock", p, Vector3(2.84, 0.11, 2.13), _tone(Color("815f3f"), 0.036))
		var tilt := Basis(Vector3.UP, angle)
		_box(p + Vector3.UP * 0.062, Vector3(0.249, 0.027, 0.029), _tone(GOLD), tilt)
	for post: Vector2 in pen:
		_tuft(Vector3(post.x, 0, post.y))
	# Each small lamb stays with an adult. Headings vary within the pen.
	for sheep: Vector4 in [Vector4(8.34, 4.67, 51, 1), Vector4(8.75, 6.72, 126, 0.69),
			Vector4(11.01, 6.99, -119, 1), Vector4(11.32, 4.83, -62, 0.68),
			Vector4(13.24, 5.62, -89, 1)]:
		_lot(sheep.x, sheep.y, 0.107, sheep.z + _random.randf_range(-16, 16))
		frame.basis = frame.basis.scaled_local(Vector3.ONE * sheep.w)
		_rock(Vector3(0, 0.64, 0), Vector3(0.94, 0.91, 1.35), PARCHMENT)
		for side: int in [-1, 1]:
			for leg in [-0.29, 0.29]:
				_wood(Vector3(0.23 * side, 0.253, leg), Vector3(0.122, 0.53, 0.129))
		var phase := sheep.x * 1.6 + sheep.y * 0.84
		_moving = motion.pivot(Action.FLICK, frame, Vector3(0, 0.733, -0.498), phase)
		_rock(Vector3(0, 0.63, -0.61), Vector3(0.22, 0.26, 0.19), PARCHMENT)
		_moving = motion.pivot(Action.GRAZE, frame, Vector3(0, 0.69, 0.31), phase)
		var head := Vector3(0, 0.683, 0.682)
		_put("rock", head, Vector3(0.49, 0.547, 0.55), BEAM)
		_put("rock", head + Vector3(0, -0.106, 0.198), Vector3(0.354, 0.283, 0.293), OAK)
		_put("rock", head + Vector3(0, 0.221, -0.016), Vector3(0.42, 0.162, 0.417), PARCHMENT)
		for side: int in [-1, 1]:
			_put("rock", head + Vector3(0.257 * side, 0.12, -0.023), Vector3(0.327, 0.126, 0.156), OAK,
					MASONRY, Basis(Vector3.BACK, -side * 0.25))
			_put("rock", head + Vector3(0.128 * side, 0.06, 0.185), Vector3.ONE * 0.077, DARK)
			_put("rock", head + Vector3(0.125 * side, 0.069, 0.22), Vector3.ONE * 0.026, PARCHMENT)
		_moving = null
	# A low hay rack leaves the gate and the cart's turn into the yard open.
	_lot(5.93, 5.29, STREET, 68)
	for side: int in [-1, 1]:
		_wood(Vector3(side * 0.81, 0.422, 0), Vector3(0.108, 0.89, 0.117))
		_wood(Vector3(0, 0.811, side * 0.362), Vector3(1.88, 0.086, 0.084), EDGE)
		for i in 7:
			var x := 0.262 * (i - 3)
			_rod(Vector3(x, 0.25, side * 0.145), Vector3(x, 0.85, side * 0.357), 0.064, EDGE)
	for i in 6:
		_rock(Vector3(0.249 * (i - 2.5), 0.753, 0), Vector3(0.471, 0.504, 0.521), GOLD)
	_tub(Vector3(1.29, 0, 0.211), 0.713)
	_lot(6.066, 6.901, STREET, 105)
	_figure(Vector3.ZERO, 0, WINE, Pose.HERD, 1.067)
	_lot(12.7, 7.45, STREET, 14)
	_wood(Vector3(0, 0.21, 0), Vector3(2.16, 0.41, 0.61), OAK)
	_box(Vector3(0, 0.42, 0), Vector3(1.93, 0.03, 0.43), WATER)
	for side: int in [-1, 1]:
		_wood(Vector3(0, 0.42, side * 0.27), Vector3(2.25, 0.13, 0.11), EDGE)
	_lot(17.27, 4.69, STREET, -36)
	_stall(MOSS, Goods.FEED)
	for i in 2:
		_bale(Vector3((i - 0.5) * 1.01, 0, 1.95))


## The valley subclass uses the same batches and collects collision at
## insertion time. Only the wood should contribute to either physics path.
func _mount_waypost(model: WaypostMesh) -> void:
	for item in model.labels:
		item.pose = frame * item.pose
		_waypost_labels.append(item)
	lanterns.append(frame * model.light)
	_post_piece("ironwork", model.metal, MASONRY)
	_post_piece("panes", model.glass, LAMP)
	_post_piece("carving", model.wood, TIMBER, WaypostMesh.STOCK)


func _post_piece(key: String, surface: SurfaceTool, family: String, size := Vector3.ONE) -> void:
	surface.index()
	_shapes[key] = surface.commit()
	_put(key, Vector3.ZERO, size, Color.WHITE, family)


func _gate_waypost(seed_value: int) -> void:
	# APPROACH starts at the south bridge and ends at the paved gate ramp.
	# Measure from the nearest station on the road, not across the verge.
	var road := lane(APPROACH)
	var station := road.get_closest_offset(WAYPOST)
	var tangent := road.sample_baked_with_rotation(station).x
	var to_gate: float = road.get_baked_length() - station + APPROACH[-1].distance_to(GATE)
	var model := WaypostMesh.new()
	model.build_milepost({"from": "bridge", "back_m": roundi(station),
			"to": "gate", "ahead_m": roundi(to_gate)}, seed_value)
	_lot(WAYPOST.x, WAYPOST.y, 0, -rad_to_deg(tangent.angle()))
	_mount_waypost(model)


func _farms(seed_value: int) -> void:
	_shade_tree(-2.68, 17.38, 0.933, 0.0)
	_lot(-2.55, 13.48, 0, -9)
	_cart(true)
	_lot(-1.017, 13.408, 0.018, 162)
	_figure(Vector3.ZERO, 0, COOL, Pose.COURIER)
	_gate_waypost(seed_value)
	_tuft(Vector3(0.144, 0, 0.126))
	_lot(0, 0)
	for field in [Vector2(-17.98, 14.43), Vector2(-5.692, 14.89), Vector2(-11.55, 17.85)]:
		var rows := 3 if field.y > 17 else (8 if field.x > -9 else 10)
		var cols := 9 if field.x < -14 else (6 if field.x > -9 else 7)
		_lot(field.x, field.y, 0.016, 5.6 if field.x < -14 else -7.0)
		_box(Vector3.ZERO, Vector3(cols * 0.53, 0.08, rows * 0.55), OAK)
		for i in cols:
			var x := (i - 0.5 * (cols - 1)) * 0.524
			_box(Vector3(x, 0.075, 0), Vector3(0.38, 0.14, rows * 0.55), EDGE)
			for j in rows:
				if (j == 0 or j == rows - 1) and _random.randf() < 0.18:
					continue
				var p := Vector3(x, 0.33, (j - (rows - 1) * 0.5) * 0.53)
				p.x += _random.randf_range(-0.052, 0.052)
				p.z += _random.randf_range(-0.043, 0.043)
				var h := _random.randf_range(0.53, 0.92)
				if field.x > -9:
					_rock(p, Vector3(0.49, h * 0.65, 0.47), MOSS)
					_rock(p + Vector3.UP * 0.16, Vector3(0.35, h * 0.41, 0.37), Color("95a354"))
				else:
					# Stems fork into narrow ears. Vary height and lean within every furrow.
					for k in 3:
						var root := p + Vector3((k - 1) * 0.147, -0.21, (j % 2 - 0.5) * 0.1 + (k % 2) * 0.16)
						var tilt := Basis(Vector3.BACK, (1 - k) * 0.16 + 0.09 * cos(i + j))
						var tip := tilt.y * h * (1.0 if k == 1 else 0.79)
						_box(root + tip * 0.5, Vector3(0.07, tip.length(), 0.086), _tone(Color("ba8f3f")), tilt)
						_put("rock", root + tip, Vector3(0.149, 0.386, 0.146), _tone(Color("e9b555")), MASONRY, tilt)
		_fence(Vector2(-cols * 0.27, rows * 0.28), Vector2(cols * 0.27, rows * 0.28), 0.77)
		for i in cols:
			if i % 3 != 1:
				_tuft(Vector3((i - cols * 0.5) * 0.52, -0.017, rows * 0.28 + 0.093))
	_lot(-10.86, 13.03, 0.03, -12)
	_windmill()
	_lot(-13.6, 15.99)
	for i in 3:
		_bale(Vector3(i % 2, floorf(i / 2.0) * 0.69, 0))
	for j in 3:
		_cypress(-8.34, 0.6 - j * 2.34, 2.76 + j * 0.82)


func _windmill() -> void:
	_building("mill", 4.67, 4.67, 5.04, LIME)
	weather_cover.append(frame * AABB(Vector3(-2.04, 5.04, -2.04), Vector3(4.08, 0, 4.08)))
	_round(Vector3.UP * 5.49, 3.48, 1.18, OAK)
	_round(Vector3.UP * 6.07, 3.96, 0.21, BEAM)
	for i in 12:
		var turn := Basis(Vector3.UP, (i + 0.5) * TAU / 12)
		_wood(turn * Vector3(0, 5.48, 1.7), Vector3(0.12, 1.08, 0.14), BEAM, turn)
	_round(Vector3.UP * 7.17, 4.01, 2.16, SLATE, "spire")
	_pennant(Vector3.UP * 8.23, 1.13)
	var base := frame
	# Radial sail frames with one-sided cloth and exposed lattice tips.
	var hub := Vector3(0, 5.86, 2.43)
	_moving = motion.pivot(Action.SAILS, base, hub)
	for i in 4:
		var turn := Basis(Vector3.BACK, 0.59 + i * PI / 2)
		# Keep the sail tips above the footpath, even at the bottom of the sweep.
		frame = base * Transform3D(turn.scaled_local(Vector3.ONE * 0.875), hub)
		_wood(Vector3(0, 2.13, 0), Vector3(0.16, 4.49, 0.17))
		_wood(Vector3(0.98, 2.72, 0), Vector3(0.088, 3.27, 0.119), OAK)
		_box(Vector3(0.48, 2.35, -0.058), Vector3(0.94, 2.55, 0.048), PARCHMENT)
		for j in 9:
			_wood(Vector3(0.49, 1.09 + j * 0.4, 0), Vector3(1.12, 0.067, 0.075), EDGE)
	_moving = null
	frame = base
	_put("shaft", hub - Vector3.BACK * 0.4, Vector3(0.67, 1.34, 0.67), OAK, TIMBER, Basis(Vector3.RIGHT, PI / 2))
	_put("shaft", hub + Vector3.BACK * 0.31, Vector3(0.35, 0.17, 0.35), GOLD, MASONRY, Basis(Vector3.RIGHT, PI / 2))


func _camp() -> void:
	for lot in [Vector3(8.81, 17.16, -45), Vector3(5.81, 12.11, 8), Vector3(10.03, 12.83, -46)]:
		_lot(lot.x, lot.y, 0.047, lot.z)
		var cloth := _tone(PARCHMENT if lot.x < 8 else Color("a8654b"))
		_gable(2.43, 2.48, 0.13, 2.01, cloth, cloth)
		_put("gable", Vector3(0, 0.84, 1.269), Vector3(1.37, 1.62, 0.06), DARK)
		_wood(Vector3(0, 1.17, 1.31), Vector3(0.071, 2.39, 0.081), OAK)
		for side: int in [-1, 1]:
			_beam(Vector3(0, 2.17, 1.53), Vector3(1.89 * side, 0.08, 1.54), 0.041, 0.043, OAK)
		for end: int in [-1, 1]:
			_box(Vector3(end * 1.47, 0.26, 1.61), Vector3(0.088, 0.576, 0.1), OAK, Basis(Vector3.BACK, -end * 0.17))
	_lot(6.68, 14.91, 0.037)
	_round(Vector3.ZERO, 1.72, 0.18, BEAM)
	for i in 10:
		_rock(Vector3(cos(i * TAU / 10), 0.17, sin(i * TAU / 10)) * 0.8, Vector3(0.51, 0.39, 0.42), STONE)
	_hearth(Vector3.ZERO, 0.87)
	# Cooking tripod, pot, kindling and provisions flank the common fire.
	var hook := Vector3.UP * 2.012
	for i in 3:
		var turn := Basis(Vector3.UP, 0.47 + i * TAU / 3)
		_rod(turn.z * 1.01, hook - turn.z * 0.139 + Vector3.UP * 0.272, 0.073)
	_rod(hook, Vector3.UP * 1.473, 0.041, IRON)
	for side: int in [-1, 1]:
		_rod(Vector3.UP * 1.491, Vector3(side * 0.314, 1.264, 0), 0.038, IRON)
	_round(Vector3.UP * 1.133, 0.732, 0.327, IRON, "cap")
	_round(Vector3.UP * 1.304, 0.601, 0.076, LEAD)
	_stack(Vector3(-2.79, 0, -1.474))
	_crate(Vector3(-3.58, 0, -1.358), 0.717)
	_barrel(Vector3(-3.761, 0, -2.094), 0.601)
	_tub(Vector3(0.022, 0, 1.537), 0.538)
	_figure(Vector3(-1.48, 0, 0.756), 111, EDGE, Pose.DRINK, 0.913)


func _graves() -> void:
	_lot(15.23, 14.54, 0, 6)
	_box(Vector3(0, 0.062, 0), Vector3(6.1, 0.17, 7.14), PINE)
	for side: int in [-1, 1]:
		_fence(Vector2(3.03 * side, -3.56), Vector2(3.03 * side, 3.56))
		_fence(Vector2(3.03 * side, 3.56), Vector2(0.7 * side, 3.56))
		_cypress(2.54 * side, -2.95, 4.2)
		_cypress(2.67 * side, 2.94, 2.41)
		for row in 3:
			for col in 2:
				var p := Vector3((0.81 + col * 1.26) * side, 0.14, row * 1.82 - 2.09)
				p.z += _random.randf_range(-0.116, 0.116)
				var old := (row + col + side) % 3 == 0
				var base := frame
				frame *= Transform3D(Basis(Vector3.UP, _random.randf_range(-0.117, 0.117)), p)
				frame.basis = frame.basis.scaled_local(Vector3(1, 0.718 if old else 1.0, 1))
				_put("block", Vector3(0, 0.101, 0.45), Vector3(0.85, 0.22, 1.48), _tone(STONE))
				_put("block", Vector3(0, 0.55, 0), Vector3(0.74, 1.08, 0.23), _tone(ASH))
				_box(Vector3(0, 0.87, 0.13), Vector3(0.13, 0.61, 0.07), LEAD)
				_box(Vector3(0, 0.94, 0.13), Vector3(0.44, 0.12, 0.07), LEAD)
				if old:
					_blooms(Vector3(0, 0.227, 0.41), 0.4, PARCHMENT)
				_tuft(Vector3(side * 0.44, 0.002, 0.11))
				frame = base
	_put("block", Vector3(0, 0.46, -2.94), Vector3(1.37, 0.66, 1.16), STONE)
	_box(Vector3(0, 1.78, -2.94), Vector3(0.39, 2.44, 0.41), ASH)
	_box(Vector3(0, 2.46, -2.94), Vector3(1.51, 0.37, 0.41), ASH)


func _watchtower() -> void:
	_lot(20.69, 12)
	for row in 11:
		for i in 12:
			var angle := TAU * (i + row % 2 * 0.5) / 12
			var turn := Basis(Vector3.UP, angle)
			if (row < 5 and cos(angle) > 0.84) or row > 7 - cos(angle) * 3.91 + sin(3 * angle):
				continue
			_box(turn * Vector3(0, row * 0.553 + 0.27, 1.82), Vector3(0.966, 0.533, 0.56), _tone(STONE), turn)
	for i in 4:
		_wood(Vector3(i * 0.74 - 1, 3.06 - i * 0.23, -0.61), Vector3(0.26, 0.29, 3.39),
				BEAM, Basis(Vector3.RIGHT, i * 0.26))
	for i in 21:
		var p := Vector3(_random.randf_range(-1.3, 1.38), 0.19, _random.randf_range(1.1, 4.37))
		_put("block", p, Vector3(0.73, 0.55, 0.67), _tone(STONE), MASONRY, Basis(Vector3.ONE.normalized(), i))
