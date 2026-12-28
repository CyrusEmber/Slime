@tool
extends EditorPlugin

const Board := preload("res://addons/species_board/board.gd")
var board: Board
const FIELD_NAMES := {
	"body_id": "复用身体标识",
	"accumulate_turns": "累计转向量",
	"id": "标识", "name_key": "名称键", "kind": "类型", "layer": "放置层",
	"variants": "变体", "model": "模型", "height_m": "身高", "radius_m": "半径",
	"scale_jitter": "体型浮动", "speed": "速度", "stride": "步幅",
	"toe": "脚尖", "ankle": "脚踝", "front_bend": "前腿弯曲", "rear_bend": "后腿弯曲",
	"lift": "抬脚高度", "neck_angle": "颈部角度", "head_angle": "头部角度",
	"lower_speed": "低头速度", "raise_speed": "抬头速度", "tail_angle": "尾巴角度",
	"habitat": "栖息位置", "predator": "天敌", "alert_m": "警戒距离", "safe_m": "安全距离",
	"seed": "种子", "terrain_seed": "地形种子", "regions": "布局区域", "pairs": "栖息地组合",
	"wildlife": "野生动物分组", "mainland": "大陆", "species": "物种", "biomes": "群系",
	"trees": "树木", "animals": "动物", "monsters": "怪物", "environment": "环境",
	"player_forms": "玩家形态", "forms": "形态", "body": "身体", "control": "操作",
	"camera": "相机", "visual": "外观", "material": "材质", "preset": "预设",
	"rest": "休息动作", "reaction": "反应动作", "gait": "步态", "hunt": "捕猎",
	"variant_count": "外观数量", "has_habitat": "使用栖息位置", "forest_actions": "森林动作",
	"traits/radius": "半径", "traits/height": "高度", "traits/actions": "动作",
	"traits/stride": "步幅", "traits/clearance": "净空", "traits/anchor": "锚点",
	"traits/supports": "支撑", "traits/zone": "区域", "traits/pivot": "轴心",
	"traits/hip": "髋部", "traits/contact": "接触", "traits/yield": "产物", "traits/band": "分带",
}


func _enter_tree() -> void:
	board = Board.new()
	board.hide()
	EditorInterface.get_editor_main_screen().add_child(board)
	board.inspect_requested.connect(_inspect)
	EditorInterface.get_inspector().property_edited.connect(_edited)
	get_undo_redo().version_changed.connect(_refresh)
	if board.chinese:
		EditorInterface.get_inspector().edited_object_changed.connect(_localize_fields)


func _localize_fields() -> void:
	await get_tree().process_frame
	var inspector := EditorInterface.get_inspector()
	if inspector.get_edited_object() in board.resources:
		for field in inspector.find_children("*", "EditorProperty", true, false):
			_localize_field(field)


func _localize_field(field: EditorProperty) -> void:
	if is_instance_valid(field) and field.get_edited_object() in board.resources:
		var key := String(field.get_edited_property())
		if FIELD_NAMES.has(key):
			field.set_label(FIELD_NAMES[key])


func _exit_tree() -> void:
	if board:
		board.queue_free()


func _has_main_screen() -> bool:
	return true


func _get_plugin_name() -> String:
	return "生物看板" if Board.chinese_editor() else "Species Board"


func _get_plugin_icon() -> Texture2D:
	return EditorInterface.get_base_control().get_theme_icon("Animation", "EditorIcons")


func _handles(object: Object) -> bool:
	return object is Resource and board != null and object in board.resources


func _edit(object: Object) -> void:
	if object and _handles(object) and board and board.selected != object:
		board.bind_resource(object)


func _make_visible(active: bool) -> void:
	if not board:
		return
	board.visible = active
	if active:
		if not board.selected:
			board.bind_resource(load("res://data/species/animals/sika_deer.tres"))
		_inspect.call_deferred()


func _inspect() -> void:
	if board and board.visible and EditorInterface.get_inspector().get_edited_object() != board.selected:
		EditorInterface.inspect_object(board.selected)
	if board and board.chinese:
		_localize_fields()


func _edited(_path: String) -> void:
	_refresh()


func _refresh() -> void:
	if board and board.visible:
		board.refresh_delay = 0.1
