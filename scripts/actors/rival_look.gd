class_name RivalLook
## Modular appearance of a rival who survived: scars, a bandage, prostheses
## (bone / magic / mechanical), a mask, an eye patch, burn marks, crystal
## growths and a changed glow — small parts and material changes on the
## existing procedural body, never a separate heavy model per combination.
## The modules follow the real wounds of the previous fights (Rivals).

const GROUP := "rival_look"
const LIMB_NAMES := {"arm_l": "левая рука", "arm_r": "правая рука", "leg_l": "левая нога", "leg_r": "правая нога"}
const PROSTHESIS_COLORS := {"bone": Color(0.86, 0.82, 0.7), "magic": Color(0.35, 0.65, 1.0), "mech": Color(0.55, 0.57, 0.6)}

static func apply(rig, look: Dictionary) -> void:
	if rig == null or not (rig is HumanoidRig) or look.is_empty():
		return
	clear(rig)
	var j: Dictionary = rig.j
	# prostheses: the arm / leg that was lost is rebuilt in another material
	var pro: Dictionary = look.get("prosthesis", {})
	for zone in pro:
		var kind := str(pro[zone])
		var col: Color = PROSTHESIS_COLORS.get(kind, Color(0.6, 0.6, 0.6))
		var mat := MeshLib.mat(col, 0.8 if kind == "mech" else 0.0, 0.35 if kind == "mech" else 0.7, 1.6 if kind == "magic" else 0.0)
		var root_name: String = ("arm_" if zone.begins_with("arm") else "leg_") + zone.substr(4)
		var jn: Node3D = j.get(root_name)
		if jn == null:
			continue
		for mi in jn.find_children("*", "MeshInstance3D", true, false):
			var m: MeshInstance3D = mi
			if m.is_in_group("weapon") or m.get_parent().name.begins_with("Weapon"):
				continue
			m.set_meta("rl_old_mat", m.material_override)
			m.material_override = mat
			m.add_to_group("rival_recolored")
		# joint rings show the construction
		var ring_mat := MeshLib.mat(col.darkened(0.35), 0.6, 0.4, 0.8 if kind == "magic" else 0.0)
		var elbow: Node3D = j.get(("elbow_" if zone.begins_with("arm") else "knee_") + zone.substr(4))
		if elbow:
			_tag(MeshLib.part(elbow, MeshLib.torus(0.05, 0.085), ring_mat, Vector3.ZERO, Vector3(0, 0, 90)))
		if kind == "magic":
			var l := OmniLight3D.new()
			l.light_color = col
			l.light_energy = 0.7
			l.omni_range = 1.6
			_tag(l)
			jn.add_child(l)
	# a bandage on a wounded limb that is healing
	var band := str(look.get("bandage", ""))
	if band != "":
		var bj: Node3D = j.get(("elbow_" if band.begins_with("arm") else "knee_") + band.substr(4))
		if bj:
			var wm := MeshLib.mat(Color(0.9, 0.88, 0.8))
			_tag(MeshLib.part(bj, MeshLib.cyl(0.075, 0.075, 0.16), wm, Vector3(0, -0.08, 0)))
			_tag(MeshLib.part(bj, MeshLib.cyl(0.07, 0.07, 0.05), MeshLib.mat(Color(0.7, 0.15, 0.12)), Vector3(0, -0.02, 0.01)))
	var head: Node3D = j.get("head")
	if head:
		if "face" in look.get("scars", []):
			_tag(MeshLib.part(head, MeshLib.box(Vector3(0.02, 0.14, 0.01)), MeshLib.mat(Color(0.55, 0.12, 0.12)), Vector3(0.05, 0.1, 0.125), Vector3(0, 0, 18)))
		if str(look.get("eye", "")) == "patch":
			_tag(MeshLib.part(head, MeshLib.box(Vector3(0.06, 0.045, 0.012)), MeshLib.mat(Color(0.05, 0.05, 0.06)), Vector3(0.045, 0.13, 0.128)))
			_tag(MeshLib.part(head, MeshLib.box(Vector3(0.26, 0.012, 0.012)), MeshLib.mat(Color(0.05, 0.05, 0.06)), Vector3(0, 0.15, 0.1)))
		if bool(look.get("mask", false)):
			_tag(MeshLib.part(head, MeshLib.box(Vector3(0.2, 0.1, 0.03)), MeshLib.mat(Color(0.18, 0.17, 0.2), 0.5, 0.5), Vector3(0, 0.06, 0.12)))
	if bool(look.get("burns", false)):
		var bm := MeshLib.mat(Color(0.16, 0.08, 0.05), 0.0, 1.0)
		for nm in ["chest", "arm_l", "neck"]:
			var bn: Node3D = j.get(nm)
			if bn:
				_tag(MeshLib.part(bn, MeshLib.sphere(0.07, 6, 4), bm, Vector3(0.06, 0.02, 0.1), Vector3.ZERO, Vector3(1.0, 0.6, 0.3)))
	if bool(look.get("crystals", false)):
		var cm := MeshLib.mat(Color(0.5, 0.9, 1.0), 0.2, 0.2, 1.2)
		var ch: Node3D = j.get("chest")
		if ch:
			for i in 3:
				_tag(MeshLib.part(ch, MeshLib.prism(Vector3(0.05, 0.16, 0.05)), cm, Vector3(-0.16 + 0.05 * i, 0.32, -0.05), Vector3(0, 0, -20 + 15 * i)))
	var glow := str(look.get("glow", ""))
	if glow != "" and j.get("hand_r") != null:
		var gl := OmniLight3D.new()
		gl.light_color = Color.html(glow)
		gl.light_energy = 0.9
		gl.omni_range = 2.0
		_tag(gl)
		(j.hand_r as Node3D).add_child(gl)

static func _tag(n: Node) -> Node:
	n.add_to_group(GROUP)
	return n

static func clear(rig) -> void:
	for n in rig.find_children("*", "", true, false):
		if n.is_in_group(GROUP):
			n.queue_free()
		elif n.is_in_group("rival_recolored") and n is MeshInstance3D:
			(n as MeshInstance3D).material_override = n.get_meta("rl_old_mat") if n.has_meta("rl_old_mat") else null
			n.remove_from_group("rival_recolored")

## Modules the player can see (journal).
static func describe(look: Dictionary) -> Array:
	var out: Array = []
	for zone in look.get("prosthesis", {}):
		var k := str(look.prosthesis[zone])
		var kind_w: String = str({"bone": "костяной", "magic": "магический", "mech": "механический"}.get(k, k))
		out.append("%s протез: %s" % [kind_w.capitalize(), str(LIMB_NAMES.get(zone, zone))])
	if str(look.get("bandage", "")) != "":
		out.append("повязка: %s" % str(LIMB_NAMES.get(str(look.bandage), str(look.bandage))))
	if "face" in look.get("scars", []):
		out.append("шрам на лице")
	if str(look.get("eye", "")) == "patch":
		out.append("повреждённый глаз (повязка)")
	if bool(look.get("mask", false)):
		out.append("защитная маска")
	if bool(look.get("burns", false)):
		out.append("следы ожогов")
	if bool(look.get("crystals", false)):
		out.append("кристаллические наросты")
	if str(look.get("glow", "")) != "":
		out.append("изменённое свечение магии")
	if int(look.get("armor_tier", 0)) > 0:
		out.append("новая броня")
	return out
