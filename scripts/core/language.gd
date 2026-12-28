extends Node

const DEFAULT := "zh_CN"
var settings_path := "user://language.cfg"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_language()


func load_language() -> void:
	var config := ConfigFile.new()
	var saved: Variant = DEFAULT
	if config.load(settings_path) == OK:
		saved = config.get_value("display", "language", DEFAULT)
	set_language("en" if saved is String and saved == "en" else DEFAULT, false)


func set_language(locale: String, persist := true) -> void:
	if locale not in [DEFAULT, "en"]:
		return
	if TranslationServer.get_locale() != locale:
		TranslationServer.set_locale(locale)
	if persist:
		var config := ConfigFile.new()
		config.set_value("display", "language", locale)
		var error := config.save(settings_path)
		if error != OK:
			push_warning("Could not save language preference: " + error_string(error))


func toggle() -> void:
	set_language(DEFAULT if TranslationServer.get_locale() == "en" else "en")
	load("res://data/GameAudio.tres").play_ui(self, "ui_accept")


func _input(event: InputEvent) -> void:
	if preload("res://scripts/core/player_bindings.gd").pressed(event, &"language_toggle"):
		toggle()
		get_viewport().set_input_as_handled()


func add_switch(parent: Control) -> void:
	var button := Button.new()
	button.name = "LanguageSwitch"
	button.text = "中文 / EN   " + preload("res://scripts/core/player_bindings.gd").key_name(&"language_toggle")
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(toggle)
	parent.add_child(button)
	if not parent is Container:
		button.position = Vector2(20, 20)
		var fit := func():
			button.visible = parent.size.x >= 480 and parent.size.y >= 240
		parent.resized.connect(fit)
		fit.call()
