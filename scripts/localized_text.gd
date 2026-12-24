extends RefCounted

## A binding lives with its Label, Button or Label3D. StringName values are
## translation keys. String values (paths, player input, etc.) remain literal.
class Binding extends Node:
	var template: StringName
	var values: Array

	func _notification(what: int) -> void:
		if what == NOTIFICATION_TRANSLATION_CHANGED or what == NOTIFICATION_ENTER_TREE:
			render()

	func render() -> void:
		var target := get_parent()
		if not target:
			return
		var message := "" if template.is_empty() else tr(template)
		if not values.is_empty():
			var args := values.duplicate()
			for i in args.size():
				if args[i] is StringName:
					args[i] = tr(args[i])
			message = message % args
		target.set("text", message)


static func bind_text(target: Node, template: StringName, values: Array = []) -> void:
	var binding := target.get_node_or_null("LocalizedText") as Binding
	if not binding:
		binding = Binding.new()
		binding.name = "LocalizedText"
		target.add_child(binding)
	binding.template = template
	binding.values = values.duplicate()
	binding.render()


static func unbind(target: Node) -> void:
	var binding := target.get_node_or_null("LocalizedText") as Binding
	if binding:
		binding.free()
