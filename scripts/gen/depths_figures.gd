extends RefCounted

## Small articulated dungeon inhabitants. Local +Z faces the player.
const IRON := Color("414154")
const BONE := Color("ead8ad")
const GOLD := Color("d29853")
const DARK := Color("221e33")
const EYE := Color("ff693d")
var _materials := {}
var _sphere := SphereMesh.new()
var _box := BoxMesh.new()


func _init() -> void:
	_sphere.radial_segments = 10
	_sphere.rings = 5


func piece(parent: Node3D, p: Vector3, size: Vector3, tint: Color, box := false) -> MeshInstance3D:
	if not _materials.has(tint):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = tint
		if tint == EYE:
			mat.emission_enabled = true
			mat.emission = tint
			mat.emission_energy_multiplier = 2.6
		_materials[tint] = mat
	var part := MeshInstance3D.new()
	part.mesh = _box if box else _sphere
	part.material_override = _materials[tint]
	part.position = p
	part.scale = size
	parent.add_child(part)
	return part


func rod(parent: Node3D, a: Vector3, b: Vector3, width: float, tint: Color) -> MeshInstance3D:
	var part := piece(parent, (a + b) / 2, Vector3(width, a.distance_to(b), width), tint, true)
	part.quaternion = Quaternion(Vector3.UP, (b - a).normalized())
	return part


func _eyes(parent: Node3D, y: float, z: float, spacing: float) -> void:
	for side in [-1, 1]:
		piece(parent, Vector3(side * spacing, y, z), Vector3(.067,.061,.05), EYE)


func creature(parent: Node3D, kind: String) -> Array[Node3D]:
	var legs: Array[Node3D] = []
	match kind:
		"rat":
			var fur := Color("96655a")
			piece(parent, Vector3(0,.17,-.04), Vector3(.34,.32,.51), fur)
			piece(parent, Vector3(0,.2,.21), Vector3(.28,.26,.3), fur)
			piece(parent, Vector3(0,.16,.35), Vector3(.14,.12,.16), BONE)
			piece(parent, Vector3(0,.17,.43), Vector3.ONE*.068, DARK)
			for s in [-1,1]:
				piece(parent, Vector3(.116*s,.31,.17), Vector3(.16,.17,.07), fur)
				piece(parent, Vector3(.116*s,.31,.2), Vector3(.106,.11,.04), Color("ed9880"))
				legs.append(piece(parent, Vector3(.106*s,.053,.08), Vector3(.1,.09,.22), DARK))
			rod(parent,Vector3(0,.14,-.25),Vector3(.15,.06,-.58),.036,Color("ed9880"))
			_eyes(parent,.23,.322,.077)
		"mud":
			piece(parent,Vector3(0,.23,0),Vector3(.88,.57,.74),Color("745644"))
			for i in 7:
				var offset := Vector3(.36,.12,0).rotated(Vector3.UP, i*TAU/7)
				piece(parent,offset,Vector3(.34,.24,.36),Color("513d39"))
			for i in 3:
				piece(parent,Vector3(.17*i-.17,.46,-.09),Vector3(.23,.17,.23),Color("9b8047"))
			_eyes(parent,.32,.346,.14)
		"spider":
			piece(parent,Vector3(0,.46,-.27),Vector3(.67,.63,.78),Color("55345d"))
			piece(parent,Vector3(0,.4,.2),Vector3(.54,.42,.52),DARK)
			for s in [-1,1]:
				for i in 4:
					var hip := Node3D.new()
					parent.add_child(hip)
					legs.append(hip)
					hip.position = Vector3(s*.13,.38,.23-i*.14)
					var knee := Vector3(s*(.42+.06*sin(i)),.25,(1.5-i)*.24)
					rod(hip,Vector3.ZERO,knee,.091,DARK)
					rod(hip,knee,Vector3(s*.62,-.37,(1.5-i)*.36),.065,Color("422841"))
					piece(hip,knee,Vector3.ONE*.126,Color("b15d4f"))
				rod(parent,Vector3(s*.13,.31,.39),Vector3(s*.095,.17,.48),.051,BONE)
			_eyes(parent,.45,.43,.09)
			_eyes(parent,.41,.385,.187)
		"guard":
			piece(parent,Vector3(0,1.32,0),Vector3(.47,.45,.43),BONE)
			piece(parent,Vector3(0,1.17,.08),Vector3(.28,.16,.26),BONE,true)
			piece(parent,Vector3(0,1.49,-.02),Vector3(.54,.29,.5),IRON)
			piece(parent,Vector3(0,1.445,0),Vector3(.54,.048,.49),GOLD,true)
			rod(parent,Vector3(0,.48,0),Vector3(0,1.19,0),.11,BONE)
			for i in 3:
				piece(parent,Vector3(0,.79+i*.11,0),Vector3(.43+i*.044,.072,.29),BONE)
			for s in [-1,1]:
				piece(parent,Vector3(s*.094,1.32,.19),Vector3(.146,.134,.07),DARK)
				piece(parent,Vector3(s*.3,1.04,0),Vector3(.29,.19,.35),IRON)
				rod(parent,Vector3(s*.29,1,0),Vector3(s*.44,.68,.22),.093,BONE)
				legs.append(rod(parent,Vector3(s*.13,.58,0),Vector3(s*.18,.06,0),.112,BONE))
				piece(parent,Vector3(s*.18,.079,.06),Vector3(.17,.14,.28),IRON,true)
			piece(parent,Vector3(0,.58,0),Vector3(.46,.18,.29),IRON,true)
			_eyes(parent,1.32,.222,.094)
			piece(parent,Vector3(-.44,.73,.28),Vector3(.49,.64,.1),GOLD)
			piece(parent,Vector3(-.44,.73,.32),Vector3(.41,.55,.09),IRON)
			rod(parent,Vector3(.44,.52,.22),Vector3(.44,1.41,.42),.082,BONE)
			rod(parent,Vector3(.24,.8,.28),Vector3(.64,.8,.28),.068,GOLD)
	return legs
