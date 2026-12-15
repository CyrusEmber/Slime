class_name SlimeFormTable
extends Resource

const Form := preload("res://scripts/slime_forms/form_data.gd")

@export var forms: Array[Form]


func find_form(id: String) -> Form:
	var match_row: Form
	var seen := {}
	for form in forms:
		if form == null or form.id.is_empty() or seen.has(form.id):
			push_error("SlimeFormTable requires unique, non-empty form IDs")
			return null
		seen[form.id] = true
		if form.id == id:
			match_row = form
	return match_row
