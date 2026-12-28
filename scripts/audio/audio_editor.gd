extends ColorRect
## In-game sound library. Preview shares the live mix but has no distance attenuation.

const Sounds := preload("res://data/GameAudio.tres")
const LocalizedText := preload("res://scripts/ui/localized_text.gd")
const GMTheme := preload("res://scripts/ui/gm_theme.gd")

var _panel := PanelContainer.new()
var _tabs := GridContainer.new()
var _list := VBoxContainer.new()
var _title := Label.new()
var _cue := Label.new()
var _info := Label.new()
var _source := Label.new()
var _status := Label.new()
var _gain := HSlider.new()
var _pitch := HSlider.new()
var _near := HSlider.new()
var _far := HSlider.new()
var _near_text := Label.new()
var _far_text := Label.new()
var _level := Label.new()
var _shift := Label.new()
var _audition: Button
var _preview := AudioStreamPlayer.new()
var _progress := ProgressBar.new()
var _picker := FileDialog.new()
var _category := ""
var _id := ""
var _mixer := preload("res://scripts/audio/mixer_panel.gd").new()
var _switch: Button
var _library: Array[Node]


func _ready() -> void:
	name = "AudioEditor"
	color = GMTheme.SHADE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	center.add_child(_panel)
	var content := VBoxContainer.new()
	_panel.add_child(content)
	var header := _row(content)
	_title.text = "音频编辑器"
	_title.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(_title)
	_switch = _button(header, "OpenMixer", "Bus mixer", _toggle_mixer)
	_button(header, "CloseAudio", "返回 GM", close)
	_tabs.columns = 6
	content.add_child(_tabs)
	for key: String in Sounds.GROUPS:
		var tab := _button(_tabs, "Tab" + key, Sounds.GROUPS[key][0], _browse.bind(key))
		tab.size_flags_horizontal = SIZE_EXPAND_FILL
	content.add_child(HSeparator.new())
	var body := _row(content)
	body.size_flags_vertical = SIZE_EXPAND_FILL
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = SIZE_EXPAND_FILL
	body.add_child(scroll)
	_list.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(_list)
	var detail := PanelContainer.new()
	detail.size_flags_horizontal = SIZE_EXPAND_FILL
	detail.size_flags_stretch_ratio = 2.4
	body.add_child(detail)
	var controls := VBoxContainer.new()
	detail.add_child(controls)
	var track := _row(controls)
	_cue.size_flags_horizontal = SIZE_EXPAND_FILL
	track.add_child(_cue)
	track.add_child(_info)
	var source := _row(controls)
	_source.clip_text = true
	_source.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_source.size_flags_horizontal = SIZE_EXPAND_FILL
	_source.add_theme_color_override("font_color", GMTheme.BLUE)
	source.add_child(_source)
	_button(source, "ReplaceAudio", "替换素材…", _choose_file)
	controls.add_child(HSeparator.new())
	_control(controls, "音量", _gain, _level, "CueGain", -60, 6, 0.5)
	_control(controls, "音高", _pitch, _shift, "CuePitch", -12, 12, 0.1)
	_control(controls, "满音距离", _near, _near_text, "CueNear", 0, 59.5, 0.5)
	_control(controls, "最远听距", _far, _far_text, "CueFar", 0.5, 60, 0.5)
	var playback := _row(controls)
	playback.size_flags_vertical = SIZE_EXPAND_FILL
	playback.alignment = BoxContainer.ALIGNMENT_CENTER
	_audition = _button(playback, "Audition", "试听", _play)
	_audition.theme_type_variation = "Primary"
	_progress.show_percentage = false
	_progress.size_flags_horizontal = SIZE_EXPAND_FILL
	_progress.size_flags_vertical = SIZE_SHRINK_CENTER
	_progress.add_theme_stylebox_override("background", GMTheme.box(GMTheme.LINE))
	_progress.add_theme_stylebox_override("fill", GMTheme.box(GMTheme.MINT))
	playback.add_child(_progress)
	_button(playback, "ResetCue", "还原此音效", _reset)
	var footer := _row(content)
	_status.size_flags_horizontal = SIZE_EXPAND_FILL
	_status.clip_text = true
	_status.text = "调音立即生效，保存后下次启动沿用。"
	footer.add_child(_status)
	_button(footer, "SaveAudio", "保存到本机", _save)
	_library = content.get_children().slice(1)
	_mixer.hide()
	content.add_child(_mixer)
	_preview.name = "Preview"
	add_child(_preview)
	_preview.finished.connect(_stop)
	_picker.title = "替换音效素材"
	_picker.access = FileDialog.ACCESS_FILESYSTEM
	_picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_picker.filters = PackedStringArray([tr("*.wav,*.ogg,*.mp3 ; 音频文件")])
	_picker.file_selected.connect(_replace)
	add_child(_picker)
	visibility_changed.connect(_on_visibility_changed)
	resized.connect(_fit.bind(detail))
	_fit(detail)
	_browse("Combat")


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_picker.filters = PackedStringArray([tr("*.wav,*.ogg,*.mp3 ; 音频文件")])


func _fit(detail: PanelContainer) -> void:
	var px := clampi(floori(minf(size.x / 65.0, size.y / 39.0)), 12, 40)
	theme = GMTheme.build(px)
	_mixer.fit(px)
	_panel.custom_minimum_size = Vector2(px * 56, px * 36)
	for axis in ["h_separation", "v_separation"]:
		_tabs.add_theme_constant_override(axis, roundi(px * 0.32))
	# Keep the longer inventory list readable without shrinking the text.
	_list.theme = GMTheme.build(mini(px, 17))
	_list.theme.default_font_size = px
	_list.add_theme_constant_override("separation", roundi(px * 0.3))
	_panel.add_theme_stylebox_override("panel", GMTheme.frame(px, px))
	detail.add_theme_stylebox_override("panel", GMTheme.box(GMTheme.INK, px, px, 6, GMTheme.LINE))
	GMTheme.title(_title, roundi(px * 1.48))
	GMTheme.heading(_cue, roundi(px * 1.25), GMTheme.MINT)
	_audition.custom_minimum_size.x = px * 6
	_progress.custom_minimum_size.y = px * 0.28
	for label in [_level, _shift, _near_text, _far_text]:
		label.custom_minimum_size.x = px * 6


func _row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	parent.add_child(row)
	return row


func _button(parent: Control, key: String, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = key
	button.text = title
	button.focus_mode = FOCUS_NONE
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	button.size_flags_vertical = SIZE_SHRINK_CENTER
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _control(parent: Control, caption: String, slider: HSlider, value: Label, key: String,
		low: float, high: float, step: float) -> void:
	var row := _row(parent)
	row.size_flags_vertical = SIZE_EXPAND_FILL
	var label := Label.new()
	label.text = caption
	row.add_child(label)
	slider.name = key
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.size_flags_horizontal = SIZE_EXPAND_FILL
	slider.size_flags_vertical = SIZE_SHRINK_CENTER
	if slider == _near or slider == _far:
		slider.value_changed.connect(_tune_distance.bind(slider))
	else:
		slider.value_changed.connect(_tune)
	row.add_child(slider)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value.add_theme_color_override("font_color", GMTheme.TEXT)
	row.add_child(value)


func _toggle_mixer() -> void:
	_stop()
	_mixer.visible = not _mixer.visible
	for row: Control in _library:
		row.visible = not _mixer.visible
	_title.text = "Bus mixer" if _mixer.visible else "音频编辑器"
	_switch.text = "Sound library" if _mixer.visible else "Bus mixer"


func open() -> void:
	if _mixer.visible:
		_toggle_mixer()
	get_parent().get_node("Center").hide()
	show()


func close() -> void:
	hide()
	get_parent().get_node("Center").show()


func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		_stop()
		_picker.hide()
		hide()


func _highlight(row: Control, key: String) -> void:
	for item: Button in row.get_children():
		item.disabled = item.name == key
		item.theme_type_variation = "ActiveForm" if item.disabled else ""


func _browse(category: String) -> void:
	_category = category
	_highlight(_tabs, "Tab" + category)
	for old in _list.get_children():
		_list.remove_child(old)
		old.queue_free()
	var cues: Dictionary = Sounds.GROUPS[category][1]
	for id: String in cues:
		var item := _button(_list, id, cues[id], _select.bind(id))
		item.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_list.get_parent().scroll_vertical = 0
	_select(cues.keys()[0])


func _select(id: String) -> void:
	_stop()
	_id = id
	_highlight(_list, id)
	_cue.text = Sounds.GROUPS[_category][1][id]
	_gain.set_value_no_signal(Sounds.db(id))
	_pitch.set_value_no_signal(Sounds.semitones(id))
	var spatial := id in Sounds.DISTANCE_CUES
	_near.get_parent().visible = spatial
	_far.get_parent().visible = spatial
	if spatial:
		var bounds := Sounds.distances(id)
		_near.set_value_no_signal(bounds.x)
		_far.set_value_no_signal(bounds.y)
	_status.text = "距离实时影响场景，试听播放原声。" if spatial else "调音立即生效，保存后下次启动沿用。"
	_values()
	Sounds.bind_voice(_preview, id)
	_preview.volume_db = Sounds.db(id)
	_describe()


func _describe() -> void:
	var clip := Sounds.sample(_id)
	_audition.disabled = clip == null
	var path := Sounds.filename(_id)
	if path.is_empty() and clip:
		path = clip.resource_path
	_source.text = path.get_file() if path else "程序合成"
	_source.tooltip_text = path
	if clip is AudioStreamRandomizer:
		LocalizedText.bind_text(_info, "随机  ·  %d 个变体", [clip.streams_count])
	elif clip:
		var mode := &"循环" if _id in Sounds.LOOPS else &"单次"
		LocalizedText.bind_text(_info, "%s  ·  %.2f 秒", [mode, clip.get_length()])
	else:
		LocalizedText.bind_text(_info, "缺少素材")


func _play() -> void:
	if _preview.playing:
		_stop()
		return
	_preview.play()
	_audition.text = "停止"
	set_process(true)


func _process(_delta: float) -> void:
	var clip := _preview.stream
	# Randomizers report zero duration. The generated takes share a length.
	if clip is AudioStreamRandomizer and clip.streams_count > 0:
		clip = clip.get_stream(0)
	var length := clip.get_length() if clip else 0.0
	if length > 0.0:
		_progress.ratio = fposmod(_preview.get_playback_position() / length, 1.0)


func _stop() -> void:
	_preview.stop()
	_progress.ratio = 0.0
	_audition.text = "试听"
	set_process(false)


func _values() -> void:
	_level.text = "%.1f dB" % _gain.value
	LocalizedText.bind_text(_shift, "%+.1f 半音", [_pitch.value])
	LocalizedText.bind_text(_near_text, "%.1f 米", [_near.value])
	LocalizedText.bind_text(_far_text, "%.1f 米", [_far.value])


func _tune_distance(value: float, slider: HSlider) -> void:
	if slider == _near:
		_far.set_value_no_signal(maxf(_far.value, value + 0.5))
	else:
		_near.set_value_no_signal(minf(_near.value, value - 0.5))
	Sounds.tune_distance(_id, _near.value, _far.value)
	_values()
	_status.text = "距离已应用到场景，尚未保存。"


func _tune(_value: float) -> void:
	Sounds.tune(_id, _gain.value, _pitch.value)
	_values()
	_status.text = "已应用到游戏，尚未保存。"


func _choose_file() -> void:
	_picker.popup_centered_ratio(0.72)


func _replace(path: String) -> void:
	if Sounds.replace_file(_id, path):
		_describe()
		_status.text = "已替换当前音效。保存后请保留源文件。"
	else:
		_status.text = "无法读取音频，已保留当前素材。"


func _reset() -> void:
	Sounds.reset_cue(_id)
	_select(_id)
	_status.text = "已还原当前音效，尚未保存。"


func _save() -> void:
	var error := Sounds.save_mix()
	if not _preview.playing:
		Sounds.play_ui(self, "ui_accept" if error == OK else "ui_deny")
	_status.text = "已保存到本机。" if error == OK else tr("保存失败  ·  ") + error_string(error)
