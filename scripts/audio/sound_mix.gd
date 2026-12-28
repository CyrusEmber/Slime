extends Resource
## Project defaults live in GameAudio.tres. Local edits leave its imported assets intact.
const SAVE_PATH := "user://slime_audio.json"
const GROUPS := {
	"Combat": ["战斗", {
		"guard_brace": "Brace",
		"guard_block": "Guard impact",
		"guard_release": "Counter release",
		"pounce": "Pounce launch",
		"whip": "水鞭挥击", "marble": "水弹发射", "water_hit": "水花命中",
		"arrow": "弓箭离弦",
	}],
	"Life": ["生物", {
		"flee": "兔子受惊", "bite": "兔子啃食", "birth": "史莱姆分裂",
		"delivery": "同伴送果",
	}],
	"Weather": ["天气", {
		"rain": "落雨", "wind": "阵风", "snow": "飘雪",
		"thunder": "远雷", "canopy": "树林风声",
	}],
	"Build": ["建筑", {
		"build": "建造落成", "kiln": "窑炉点火", "ceramic": "陶壳出炉",
		"break_wall": "撞碎石墙",
	}],
	"Body": ["移动", {
		"air_rush": "Air rush",
		"move_grass": "Grass friction",
		"move_dirt": "Dirt friction",
		"move_sand": "Sand friction",
		"move_rock": "Rock friction",
		"move_wood": "Wood friction",
		"move_metal": "Metal friction",
		"move_water": "Water friction",
		"move_soft": "Soft friction",
		"move_gel": "Gel friction",
		"move_ice": "Ice friction",
		"crawl": "蠕动摩擦", "gel_press": "凝胶贴地", "gel_peel": "凝胶剥离",
		"roll": "滚石", "jump": "凝胶起跳",
		"squish": "凝胶落地", "water_jump": "水形态起跳", "water_land": "水形态落地",
		"fire_jump": "火形态起跳", "fire_land": "火形态落地", "stone_jump": "石甲起跳",
		"stone_land": "石甲落地", "rock_land": "岩石落地", "ice_land": "冰形态落地",
	}],
	"World": ["进食与营地", {
		"swallow": "吞入物品", "digest": "消化", "campfire": "篝火",
	}],
	"Interface": ["界面操作", {
		"ui_open": "打开菜单", "ui_close": "关闭菜单", "ui_select": "切换选项",
		"ui_accept": "确认操作", "ui_deny": "操作受阻",
	}],
	"Pack": ["背包", {
		"pack_open": "展开背包", "pack_close": "收起背包", "pack_move": "移动物品",
		"pack_swap": "交换位置", "pack_space": "空间背包转移", "pack_store": "存入储物囊",
		"pack_take": "取回物品", "spit": "吐出物品",
	}],
	"Gather": ["采集", {
		"pick_fruit": "摘取果实", "pick_grain": "采收谷物与种子", "pick_fungus": "采集野菌",
		"pick_stone": "拾起石块", "pick_clay": "挖取黏土",
	}],
	"Grow": ["种植", {
		"plant_bed": "铺设菌床", "sprout": "菌菇萌发", "ripe": "菌菇成熟",
		"harvest": "采收菌床",
	}],
	"Craft": ["制作", {
		"grind": "磨制面粉", "pulp": "碾压果浆", "soak": "浸泡成胶",
		"blend": "混合食糊", "substrate": "拌制培养基",
	}],
	"Water": ["水域", {
		"water_exit": "Leaving water",
		"swim": "水面划动", "dive": "水下移动",
		"splash": "入水", "surf": "海浪",
		"pile_slap": "浪拍桥墩", "sand_wash": "退浪冲沙",
	}],
	"Forms": ["形态切换", {
		"shift_primitive": "回归原始形态",
		"shift_water": "化水",
		"shift_fire": "化火",
		"shift_stone": "凝结石甲",
		"shift_rock": "岩石成形",
		"shift_ice": "凝冰",
		"shift_resonance": "共鸣",
	}],
	"Charge": ["蓄力", {
		"charge": "跳跃蓄力",
		"charged": "蓄力完成",
		"bow_draw": "守卫拉弓",
	}],
	"Impact": ["碰撞", {
		"impact_grass": "Grass contact",
		"impact_dirt": "Dirt contact",
		"impact_sand": "Sand contact",
		"impact_rock": "Rock contact",
		"impact_water": "Water contact",
		"impact_gel": "Gel contact",
		"impact_ice": "Ice contact",
		"impact_soft": "软组织受击", "impact_wood": "木材受击",
		"impact_metal": "金属受击", "impact_hard": "硬质表面受击",
		"soft_bump": "凝胶碰撞",
		"stone_hit": "石质碰撞",
		"ice_hit": "冰壳碰撞",
		"tree_fall": "树木倒地",
	}],
	"Burn": ["燃烧", {
		"ignite": "引燃",
		"blaze": "身上燃烧",
		"brush_fire": "草木燃烧",
		"snuff": "熄灭",
	}],
	"Damage": ["受伤", {
		"scald": "油膜灼伤",
		"fall_hurt": "摔伤",
		"companion_hurt": "同伴灼伤",
		"stagger": "守卫倒地",
		"hurt": "守卫击中玩家",
	}],
	"Death": ["死亡", {
		"death": "死亡",
		"revive": "重生",
	}],
}
const LOOPS := [
	"air_rush", "move_grass", "move_dirt", "move_sand", "move_rock", "move_wood",
	"move_metal", "move_water", "move_soft", "move_gel", "move_ice",
	"crawl", "roll", "surf", "campfire", "rain", "wind", "snow", "swim", "dive",
	"charge", "blaze", "brush_fire", "canopy",
]
const DEFAULT_DB := {
	"guard_brace": -9.0,
	"guard_block": -5.0,
	"guard_release": -5.0,
	"pounce": -7.0,
	"water_exit": -7.0,
	"air_rush": -18.0,
	"move_grass": -18.0,
	"impact_grass": -4.0,
	"move_dirt": -18.0,
	"impact_dirt": -4.0,
	"move_sand": -18.0,
	"impact_sand": -4.0,
	"move_rock": -18.0,
	"impact_rock": -4.0,
	"move_wood": -18.0,
	"move_metal": -22.0,
	"move_water": -18.0,
	"impact_water": -4.0,
	"move_soft": -18.0,
	"move_gel": -18.0,
	"impact_gel": -4.0,
	"move_ice": -18.0,
	"impact_ice": -4.0,
	"impact_soft": -4.0, "impact_wood": -4.0, "impact_metal": -5.0, "impact_hard": -4.0,
	"gel_press": -13.0, "gel_peel": -16.0,
	"shift_primitive": -4.0, "shift_water": -4.0, "shift_fire": -5.0, "shift_stone": -4.0,
	"shift_rock": -4.0, "shift_ice": -6.0, "shift_resonance": -6.0,
	"charge": -13.0, "charged": -9.0, "bow_draw": -7.0,
	"soft_bump": -4.0, "stone_hit": -3.0, "ice_hit": -5.0, "tree_fall": -2.0,
	"ignite": -5.0, "blaze": -12.0, "brush_fire": -9.0, "snuff": -6.0,
	"scald": -4.0, "fall_hurt": -4.0, "companion_hurt": -6.0, "stagger": -4.0,
	"death": -3.0, "revive": -5.0,
	"ui_open": -11.0, "ui_close": -12.0, "ui_select": -16.0, "ui_accept": -10.0,
	"ui_deny": -12.0,
	"pack_open": -9.0, "pack_close": -10.0, "pack_move": -11.0, "pack_swap": -10.0,
	"pack_space": -9.0, "pack_store": -9.0, "pack_take": -9.0, "spit": -5.0,
	"pick_fruit": -8.0, "pick_grain": -8.0, "pick_fungus": -7.0, "pick_stone": -7.0,
	"pick_clay": -7.0,
	"plant_bed": -6.0, "sprout": -10.0, "ripe": -8.0, "harvest": -7.0,
	"grind": -5.0, "pulp": -5.0, "soak": -6.0, "blend": -5.0,
	"substrate": -5.0,
	"swim": -10.0, "dive": -11.0,
	"whip": -4.0, "marble": -4.0, "water_hit": -3.0, "arrow": -3.0, "hurt": -1.0,
	"flee": -4.0, "bite": -7.0, "birth": -2.0, "delivery": -5.0,
	"rain": -11.0, "wind": -14.0, "snow": -18.0, "thunder": -5.0,
	"build": -2.0, "kiln": -3.0, "ceramic": -4.0, "break_wall": 0.0,
}

var mixer := preload("res://scripts/audio/bus_mixer.gd").new()
var _edits := {}
var _files := {}
var _loaded := false


func default_db(id: String) -> float:
	if id in DEFAULT_DB:
		return DEFAULT_DB[id]
	if id.ends_with("jump"):
		return get("jump_db")
	if id.ends_with("_land") or id == "squish":
		return get("land_db")
	return get(id + "_db")


func db(id: String) -> float:
	return _edits.get(id, {}).get("db", default_db(id))


func semitones(id: String) -> float:
	return _edits.get(id, {}).get("pitch", 0.0)


func pitch(id: String) -> float:
	return pow(2.0, semitones(id) / 12.0)


func sample(id: String) -> AudioStream:
	return _files.get(id, get(id))


func filename(id: String) -> String:
	return _edits.get(id, {}).get("path", "")


func bus_for(id: String) -> StringName:
	if id in GROUPS.Weather[1] or id in ["campfire", "brush_fire", "surf", "pile_slap", "sand_wash"]:
		return &"Ambience"
	if id in GROUPS.Interface[1] or (id in GROUPS.Pack[1] and id != "spit"):
		return &"UI"
	if id in GROUPS.Life[1] or id == "companion_hurt":
		return &"Creature"
	if id in GROUPS.Body[1] or id in GROUPS.Water[1]:
		return &"Motion" if id in LOOPS or id in ["gel_press", "gel_peel"] else &"Action"
	if id in GROUPS.Forms[1] or (id in GROUPS.Charge[1] and id != "bow_draw"):
		return &"Action"
	if id in GROUPS.Combat[1] or id in GROUPS.Damage[1] or id in GROUPS.Death[1] \
			or id in ["bow_draw", "blaze"] or (id in GROUPS.Impact[1] and id != "tree_fall"):
		return &"Combat"
	return &"Interaction"


func bind_voice(sound: Node, id: String) -> void:
	if sound.bus in mixer.BUSES:
		sound.bus = bus_for(id)
	if not sound.is_in_group(&"game_audio"):
		sound.add_to_group(&"game_audio")
	sound.set_meta(&"cue", id)
	sound.set_meta(&"mix_db", db(id))
	sound.stream = sample(id)
	sound.pitch_scale = pitch(id)
	sound.volume_linear = 0.0 if id in LOOPS else db_to_linear(db(id))


func _apply(id: String, edit: Dictionary, replacement: AudioStream) -> void:
	var old_db := db(id)
	var old_pitch := pitch(id)
	if edit.is_empty():
		_edits.erase(id)
	else:
		_edits[id] = edit
	if replacement:
		_files[id] = replacement
	else:
		_files.erase(id)
	# Keep spatial attenuation, impact strength and motion modulation separate from the trim.
	var tree := Engine.get_main_loop() as SceneTree
	for sound in tree.get_nodes_in_group(&"game_audio"):
		if sound.get_meta(&"cue") != id:
			continue
		sound.set_meta(&"mix_db", db(id))
		sound.volume_db += db(id) - old_db
		if sound.has_meta(&"limit_near_gain"):
			sound.max_db = sound.volume_db
		sound.pitch_scale *= pitch(id) / old_pitch
		var replaced: bool = sound.stream != sample(id)
		if replaced:
			var active: bool = sound.playing
			var held: bool = sound.stream_paused
			sound.stream = sample(id)
			if active:
				sound.play()
				sound.stream_paused = held
		const Voices := preload("res://scripts/audio/virtual_voices.gd")
		if sound.has_meta(Voices.KEY):
			sound.get_meta(Voices.KEY).retune(sound, replaced)


func tune(id: String, level: float, shift: float) -> void:
	var edit: Dictionary = _edits.get(id, {}).duplicate()
	edit.db = clampf(level, -60.0, 6.0)
	edit.pitch = clampf(shift, -12.0, 12.0)
	_apply(id, edit, _files.get(id))


const DISTANCE_CUES := ["surf", "canopy"]


func distances(id: String) -> Vector2:
	var defaults: Vector2 = get(id + "_range")
	var edit: Dictionary = _edits.get(id, {})
	var near := clampf(edit.get("near", defaults.x), 0.0, 59.5)
	return Vector2(near, clampf(edit.get("far", defaults.y), near + 0.5, 60.0))


func tune_distance(id: String, near: float, far: float) -> void:
	if id not in DISTANCE_CUES:
		return
	var edit: Dictionary = _edits.get(id, {})
	edit.near = clampf(near, 0.0, 59.5)
	edit.far = clampf(far, edit.near + 0.5, 60.0)
	_edits[id] = edit


func attenuation(id: String, metres: float) -> float:
	var bounds := distances(id)
	return 1.0 - smoothstep(bounds.x, bounds.y, metres)


func reset_cue(id: String) -> void:
	_apply(id, {}, null)


func _decode(path: String, looping: bool) -> AudioStream:
	if not FileAccess.file_exists(path):
		return null
	var clip: AudioStream
	match path.get_extension().to_lower():
		"wav":
			clip = AudioStreamWAV.load_from_file(path)
			if clip:
				clip.loop_mode = AudioStreamWAV.LOOP_FORWARD if looping else AudioStreamWAV.LOOP_DISABLED
				clip.loop_begin = 0
				clip.loop_end = roundi(clip.get_length() * clip.mix_rate)
		"ogg":
			clip = AudioStreamOggVorbis.load_from_file(path)
			if clip:
				clip.loop = looping
		"mp3":
			clip = AudioStreamMP3.load_from_file(path)
			if clip:
				clip.loop = looping
	return clip if clip and clip.get_length() > 0.0 else null


func replace_file(id: String, path: String) -> bool:
	var clip := _decode(path, id in LOOPS)
	if not clip:
		return false
	var edit: Dictionary = _edits.get(id, {}).duplicate()
	edit.path = path
	_apply(id, edit, clip)
	return true


func save_mix(path := SAVE_PATH) -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not file:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(_edits, "\t"))
	file.flush()
	return file.get_error()


func load_mix(path := SAVE_PATH) -> void:
	if path == SAVE_PATH:
		mixer.restore()
	if _loaded or not FileAccess.file_exists(path):
		return
	_loaded = true
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary:
		push_warning("Unreadable audio mix: " + path)
		return
	for group: Array in GROUPS.values():
		for id: String in group[1]:
			var row = data.get(id)
			if not row is Dictionary:
				continue
			var level = row.get("db", default_db(id))
			var shift = row.get("pitch", 0.0)
			if (typeof(level) in [TYPE_FLOAT, TYPE_INT] and typeof(shift) in [TYPE_FLOAT, TYPE_INT]
					and is_finite(level) and is_finite(shift)):
				tune(id, level, shift)
			if id in DISTANCE_CUES and typeof(row.get("near")) in [TYPE_FLOAT, TYPE_INT] \
					and typeof(row.get("far")) in [TYPE_FLOAT, TYPE_INT] and is_finite(row.near) and is_finite(row.far):
				tune_distance(id, row.near, row.far)
			if row.get("path") is String and not replace_file(id, row.path):
				push_warning("Using original audio for " + id + ": " + row.path)
