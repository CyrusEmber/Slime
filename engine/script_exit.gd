extends SceneTree

## Each child holds itself until GDScriptLanguage clears static members.
## Dropping the last child reference also releases its base. A stale next
## pointer can skip the other pairs, leak their resources or crash on exit.
func _initialize() -> void:
	var valid := true
	for i in 8:
		var path := "res://exit_base_%d.gd" % i
		var base: GDScript = load(path)
		var derived := GDScript.new()
		derived.source_code = 'extends "%s"\nstatic var hold: Script\n' % path
		var ok := base != null and derived.reload() == OK
		if ok:
			derived.set("hold", derived)
			ok = derived.get("hold") == derived and derived.get_base_script() == base
		valid = valid and ok
	print("SCRIPT_EXIT valid ", valid)
	quit(0 if valid else 1)
