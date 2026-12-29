# 多语言系统设计

## 接入规范

新增或修改界面和玩家可见文本时，默认支持简体中文和英文实时切换。切换时保持面板打开，保留选择和数值。存档、玩法判断和节点查找使用稳定 ID，译文只用于显示。

| 文本类型 | 接入方式 | 示例 |
| --- | --- | --- |
| 固定标题、按钮、提示 | 给支持自动翻译的控件直接赋原文键，如 `title.text = "Build"` | [建造菜单](../../scripts/slime_forms/build_menu.gd) |
| 按键和鼠标提示 | 在原文和两份译文中使用相同的动作占位符，例如 `{key.cargo_collect}`。启动时按 Inspector 配置填入键名，切换语言时自动更新。 | [按键配置](../../scripts/core/player_bindings.gd) |
| 持续显示的动态文本 | 用 `LocalizedText.bind_text()` 绑定模板和参数，数据变化时重新绑定 | [路牌](../../scripts/pcg/waypost_mesh.gd)、[音频编辑器](../../scripts/audio/audio_editor.gd) |
| 每帧更新的读数 | 在刷新时先用 `tr()` 翻译模板，再填入数值 | [天气面板](../../scripts/debug/weather_panel.gd) |
| 手绘文字、组合选项 | 切换语言时重新翻译并重绘或更新选项，按 ID 或索引恢复选择 | [区域编辑器](../../scripts/debug/poi_editor.gd) |

## 使用示例

```gdscript
const LocalizedText := preload("res://scripts/ui/localized_text.gd")


func update_sign(label: Label3D, metres: int) -> void:
	LocalizedText.bind_text(label, "%s  %d m", [&"Kilns", metres])
```

距离为 42 时，路牌可在「窑场 42 米」和「Kilns 42 m」之间切换。`StringName` 参数按键翻译，普通 `String` 原样显示，适合玩家输入和文件名。数值保留原类型。

绑定保存参数快照。距离变化时再次调用 `update_sign()`，改为直接赋值前先调用 `LocalizedText.unbind(label)`，避免切换语言时旧模板覆盖新文字。

## 翻译资源维护

1. 优先复用已有键，包括历史中文键。新增文案用英文原文作 `msgid`，在 [zh_CN.po](../../localization/zh_CN.po) 和 [en.po](../../localization/en.po) 中都填好 `msgstr`，即使译文与原文相同。改键时同步更新调用处。
2. 整句使用一个模板，保留参数顺序、类型、宽度、精度和转义百分号，如 `%02d`、`%%`。保留拼接片段首尾的换行和多行模板中各行的参数。普通说明文字可按语言调整分行。
3. 新增界面辅助函数时，在[检查器](../../tools/check_localization.py)的 `DISPLAY_ARGS` 登记显示参数的位置，从 0 起算。常量表在 `UI_TABLES` 登记。间接显示的变量和函数返回值按脚本分别登记到 `UI_ASSIGNMENTS` 和 `UI_RETURNS`。由数据生成的键在 `data_keys()` 中按游戏规则推导。无法静态识别的动态键用运行时测试覆盖。

## 验证与漏翻检查

- **静态检查**　运行 `python -B tools/check_localization.py`，快速验证和完整验证也会自动执行。检查项目注册、英文回退、语言头、两份词表的键是否一致、重复键、空译文、模糊译文、格式参数和换行。
- **漏翻检查**　检查器会扫描条件表达式两侧的文案、`bind_text()` 参数数组中的字面量翻译键、任务提示、组合选项和试验场整段操作说明。天气名称、加工方式、建筑名和收获物组合从数据推导。两份 PO 同时缺少识别出的键也会报错。
- **覆盖核对**　默认列出最多 5 个未找到静态引用的键，运行 `python -B tools/check_localization.py --unreferenced` 查看完整清单。`static keys` 统计能从代码或数据推导的不同词条数。未找到引用仅提示复核，仍会检查中英文一致性和格式。清理时核对动态拼接、大小写转换和实际显示字段。例如背包将 `Treasure` 转为 `TREASURE` 后显示。确认已停用后，同步删除两份 PO 中的旧键。
- **按改动回归**　只核对清单时无需重跑游戏测试。改动检查器后运行 `python -B -m unittest discover -s tests -p test_localization.py`。词表或语言系统有改动时运行 `./verify.ps1 language`，验证[词表加载、语言偏好与动态绑定](../../tests/test_language.gd)。涉及建造预览、工坊或区域编辑器时，按影响范围追加 `build_menu`、`valley_crafts` 或 `valley_editor`。
- **人工验收**　保持目标界面打开，从中文切到英文再切回。检查译意、截断、换行、悬浮提示、手绘文字和路牌，确认选择和数值不变。

## 系统设计

[Language 单例](../../scripts/core/language.gd)读取 `user://language.cfg` 中的 `[display] language`。偏好缺失或无效时默认使用 `zh_CN`。[项目设置](../../project.godot)注册两份 PO，缺词时回退到英文。Godot 4.7.2 的 `locale/fallback` 默认值是 `en`，项目文件可以省略该项。

按 F10 或点击建造、背包、F3 菜单的「中文 / EN」时，单例调用 `TranslationServer.set_locale()`。重复设置当前语言时跳过全局刷新，仍可保存偏好。[LocalizedText](../../scripts/ui/localized_text.gd) 在进入场景树、重新绑定和切换语言时刷新，只在文字变化时写入，随控件释放。偏好保存失败时发出警告，本次切换仍有效。测试可用 `set_language("en", false)` 临时切换。

增加语言时同步调整资源注册、偏好校验、切换入口、检查器的语言列表和字符规则，补充切换测试。当前检查器只支持单数词条，使用复数、翻译上下文或参数重排前需扩展检查规则。
