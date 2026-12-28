@tool
extends EditorPlugin

## One debugger tab per session. No editor singleton in the game, no polling.
class Inspector extends EditorDebuggerPlugin:
	const Presets := preload("res://scripts/activity/presets.gd")
	var panels := {}

	func _has_capture(capture: String) -> bool:
		return capture == "slime_activity"

	func _setup_session(id: int) -> void:
		var tab := VBoxContainer.new()
		tab.name = "World Activity"
		var line := LineEdit.new()
		line.text = JSON.stringify(Presets.DEFAULTS)
		var row := HBoxContainer.new()
		var info := Label.new()
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tab.add_child(line)
		tab.add_child(row)
		var scroll := ScrollContainer.new()
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.add_child(scroll)
		scroll.add_child(info)
		var actions := {"inspect": "刷新 / Refresh", "preview": "预览 / Preview", "undo": "撤销 / Undo"}
		for action in actions:
			var button := Button.new()
			button.text = actions[action]
			row.add_child(button)
			button.pressed.connect(_send.bind(id, action))
		panels[id] = {"tab": tab, "input": line, "info": info, "shown": line.text}
		var session := get_session(id)
		session.add_session_tab(tab)
		session.stopped.connect(_clear.bind(id))
		_clear(id)

	func _clear(id: int) -> void:
		if panels.has(id):
			panels[id].info.text = "等待游戏连接 / Waiting for game"

	func _send(id: int, action: String) -> void:
		var session := get_session(id)
		if not session or not session.is_active():
			_clear(id)
			return
		var args := []
		if action == "preview":
			var raw: String = panels[id].input.text
			var json := JSON.new()
			var problem := "JSON"
			if raw.to_utf8_buffer().size() <= 8192 and json.parse(raw) == OK:
				problem = Presets.problem(json.data)
			if not problem.is_empty():
				panels[id].info.text = "无效字段 / Invalid field · %s" % problem
				return
			args.append(json.data)
		session.send_message("slime_activity:" + action, args)

	func _capture(message: String, data: Array, id: int) -> bool:
		if message != "slime_activity:stats" or not panels.has(id) or data.size() != 2:
			return false
		if not data[0] is Dictionary or not data[1] is String:
			return false
		if not data[1].is_empty():
			panels[id].info.text = "未应用 / Rejected · %s" % data[1]
			return true
		var s: Dictionary = data[0]
		if not s.has_all(["pending", "preview", "world", "version", "profile", "deferred", "max_wait", "over_budget"]):
			return false
		var line := panels[id].input as LineEdit
		var settings := JSON.stringify(s.profile)
		# Refresh a clean editor, but never overwrite a half-written preset.
		if not line.has_focus() and line.text == panels[id].shown:
			line.text = settings
			panels[id].shown = settings
		var state := "等待下一步 / Pending" if s.pending else ("预览 / Preview" if s.preview else "")
		var rows := PackedStringArray([
			"%s   v%d   %s" % [s.world, s.version, state],
			"延后 / Deferred %d    最长等待 / Max wait %d    超支 / Over budget %d" % [s.deferred, s.max_wait, s.over_budget],
		])
		if s.get("budget") is Dictionary and not s.budget.is_empty():
			rows.append("队列 / Queue    延后 / Deferred    最长等待帧 / Max frames    强制 / Forced    超时 / Late")
			for channel in s.budget:
				var stats: Dictionary = s.budget[channel]
				rows.append("%s    %d    %d    %d    %d" % [
						channel, stats.deferred, stats.max_wait, stats.forced, stats.late])
		if s.has_all(["residency", "poses", "particles", "voices"]):
			rows.append("登记驻留 / Tracked MiB   CPU %.1f    GPU %.1f    在途 / Reserved %.1f / %.1f" % [
				s.residency.cpu / 1048576.0, s.residency.gpu / 1048576.0,
				s.residency.reserved_cpu / 1048576.0, s.residency.reserved_gpu / 1048576.0])
			rows.append("姿态 / Poses %d/%d    粒子 / Particles %d/%d    发声 / Voices %d    虚拟 / Virtual %d" % [
				s.poses.in_use, s.poses.capacity, s.particles.used, s.particles.limit, s.voices.physical, s.voices.virtual])
		if s.get("audit") is Dictionary and s.audit.has_all(["steps", "routine", "growth", "owners"]):
			var ai: Dictionary = s.audit.routine
			rows.append("采样步 / Steps %d    访问 / Visits %d    到期 / Due %d" % [
					s.audit.steps, ai.visits, ai.due])
			rows.append("重选 / Selected %d    其中计划外 / Unscheduled %d    紧急 / Urgent %d" % [
					ai.delivered, ai.get("extra", 0), ai.urgent])
			rows.append("调度 / Schedule %.2f ms    执行 / Run %.2f ms    唤醒 / Wakes %d    最长间隔 / Gap %d" % [
					ai.schedule_us * 0.001, ai.run_us * 0.001, ai.wakes, ai.max_gap])
			for owner in s.audit.owners:
				var r: Dictionary = s.audit.owners[owner]
				rows.append("%s   L0…4 %s    %d / %d    计划外 / Extra %d    %.2f ms" % [
						owner, str(r.levels), r.delivered, r.visits, r.get("extra", 0), r.run_us * 0.001])
		rows.append(settings)
		panels[id].info.text = "\n".join(rows)
		return true

	func detach() -> void:
		for id in panels:
			var session := get_session(id)
			if not session:
				continue
			if session.is_active():
				_send(id, "detach")
			session.stopped.disconnect(_clear.bind(id))
			var tab: Control = panels[id].tab
			if is_instance_valid(tab):
				session.remove_session_tab(tab)
				tab.queue_free()
		panels.clear()


var _inspector: Inspector


func _enter_tree() -> void:
	_inspector = Inspector.new()
	add_debugger_plugin(_inspector)


func _exit_tree() -> void:
	_inspector.detach()
	remove_debugger_plugin(_inspector)
	_inspector = null
