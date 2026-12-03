extends UIScreen
## «Хроники соперников»: every significant character the hero really met —
## name and title, a 3D portrait (the same body with its scars, bandages,
## prostheses and glow), affiliation, last known place, encounters, wins and
## losses, wounds, changes of appearance, known abilities, the relationship
## and the events between them. Only what the hero witnessed or learnt:
## no hidden plans, no future ambushes.

var _list: VBoxContainer
var _detail: VBoxContainer
var _sel := ""
var _filter := "all"

func build() -> void:
	make_frame("Хроники соперников")
	var tabs := HBoxContainer.new()
	content.add_child(tabs)
	for f in [["all", "Все"], ["enemy", "Соперники"], ["ally", "Союзники"], ["gone", "Павшие и история"]]:
		var key: String = f[0]
		tabs.add_child(UITheme.button(str(f[1]), func():
			_filter = key
			refresh(), 52, 170))
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 14)
	content.add_child(row)
	_list = VBoxContainer.new()
	var ls := UITheme.scroll(_list)
	ls.custom_minimum_size.x = 360
	row.add_child(ls)
	_detail = VBoxContainer.new()
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail.add_theme_constant_override("separation", 6)
	var ds := UITheme.scroll(_detail)
	ds.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(ds)
	refresh()

static func visible_records(filter := "all") -> Array:
	var out: Array = []
	for r in Rivals.all_recs():
		if int(r.get("met", 0)) <= 0 and str(r.get("heir_of", "")) == "":
			continue          # never met: the hero knows nothing about them
		var st := str(r.state)
		var gone: bool = st in ["dead", "historical"]
		match filter:
			"enemy":
				if gone or str(r.side) != "enemy":
					continue
			"ally":
				if gone or str(r.side) == "enemy":
					continue
			"gone":
				if not gone:
					continue
		out.append(r)
	out.sort_custom(func(a, b): return float(a.get("last_meet", 0.0)) > float(b.get("last_meet", 0.0)))
	return out

func refresh() -> void:
	clear(_list)
	var recs := visible_records(_filter)
	if recs.is_empty():
		_list.add_child(UITheme.wrap_label("Пока никто не запомнил встречи с вами — или вы не запомнили их.", 17, UITheme.TEXT_DIM))
	for r in recs:
		var rid: String = r.id
		var st := RivalLines.REL_NAMES.get(str(r.rel.state), str(r.rel.state)) as String
		var b := UITheme.button("%s\n%s · %s" % [Rivals.full_name(r), st, _state_word(r)], func():
			_sel = rid
			_show(), 64, 340)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_list.add_child(b)
	if _sel == "" and not recs.is_empty():
		_sel = str(recs[0].id)
	_show()

static func _state_word(r: Dictionary) -> String:
	return {"alive": "жив", "recovering": "залечивает раны", "fallen": "судьба неизвестна", "dead": "погиб", "historical": "в истории",
		"reconciled": "отказался от мести", "missing": "пропал"}.get(str(r.state), str(r.state)) as String

func _show() -> void:
	clear(_detail)
	var r := Rivals.get_rec(_sel)
	if r.is_empty():
		return
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	_detail.add_child(head)
	head.add_child(_portrait(r))
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(info)
	info.add_child(UITheme.label(Rivals.full_name(r).to_upper(), 24, UITheme.GOLD, "title"))
	var traits: Array = (r.traits as Array).map(func(t): return RivalLines.TRAITS.get(t, t))
	info.add_child(UITheme.wrap_label("Характер: %s" % ", ".join(PackedStringArray(traits)), 16, UITheme.TEXT))
	var aff := str(r.career.get("group", "")) if str(r.career.get("group", "")) != "" else str(r.career.get("faction", ""))
	if str(r.career.get("rank", "")) != "":
		aff = str(r.career.rank) + (" · " + aff if aff != "" else "")
	info.add_child(UITheme.wrap_label("Принадлежность: %s" % (aff if aff != "" else {"bandit": "разбойники", "boss": "чудовище", "mage": "маг-одиночка", "necromancer": "некромант", "guard": "стража", "ally": "свободный", "knight": "рыцарство", "order": "орден"}.get(str(r.kind), str(r.kind))), 16, UITheme.TEXT_DIM))
	info.add_child(UITheme.wrap_label("Последнее известное место: %s" % (str(r.known.location) if str(r.known.location) != "" else "неизвестно"), 16, UITheme.TEXT_DIM))
	info.add_child(UITheme.wrap_label("Состояние: %s" % _state_word(r), 16, UITheme.TEXT_DIM))
	info.add_child(UITheme.label("Отношение к вам: %s" % str(RivalLines.REL_NAMES.get(str(r.rel.state), str(r.rel.state))), 18, UITheme.ACCENT))
	info.add_child(UITheme.label("Встреч: %d · ваших побед: %d · его побед: %d · пощад: %d" % [int(r.encounters), int(r.losses), int(r.wins), int(r.spared)], 16, UITheme.TEXT))
	# wounds and appearance
	var wl: Array = []
	for w in r.wounds:
		wl.append("%s (%s%s)" % [str(Hardcore.ZONE_NAMES.get(str(w.zone), str(w.zone))), str(Hardcore.SEV_NAMES[clampi(int(w.sev), 0, 3)]), ", навсегда" if bool(w.get("permanent", false)) else ""])
	_detail.add_child(UITheme.label("Раны", 19, UITheme.GOLD, "title"))
	_detail.add_child(UITheme.wrap_label(", ".join(PackedStringArray(wl)) if not wl.is_empty() else "неизвестны", 16, UITheme.TEXT))
	var looks: Array = r.known.get("look", [])
	_detail.add_child(UITheme.label("Изменения облика", 19, UITheme.GOLD, "title"))
	_detail.add_child(UITheme.wrap_label(", ".join(PackedStringArray(looks)) if not looks.is_empty() else "вы не видели изменений", 16, UITheme.TEXT))
	var abl: Array = r.known.get("abilities", [])
	_detail.add_child(UITheme.label("Известные способности", 19, UITheme.GOLD, "title"))
	_detail.add_child(UITheme.wrap_label(", ".join(PackedStringArray(abl)) if not abl.is_empty() else "ничего особенного не замечено", 16, UITheme.TEXT))
	if str(r.heir_of) != "":
		var m := Rivals.get_rec(str(r.heir_of))
		if not m.is_empty():
			_detail.add_child(UITheme.wrap_label("Наследие: продолжает путь «%s»" % Rivals.full_name(m), 16, UITheme.ACCENT))
	# events — only witnessed memories
	_detail.add_child(UITheme.label("События", 19, UITheme.GOLD, "title"))
	var mem: Array = r.memory
	for i in range(mem.size() - 1, -1, -1):
		var line := event_line(mem[i])
		if line != "":
			_detail.add_child(UITheme.wrap_label(line, 15, UITheme.TEXT_DIM))

## A memory as the hero can read it (nothing of the rival's private plans).
static func event_line(m: Dictionary) -> String:
	var day := "день %.1f" % float(m.get("day", 0.0))
	var place := str(m.get("place", ""))
	var at := (" у «%s»" % place) if place != "" else ""
	match str(m.get("kind", "")):
		"retreat":
			return "%s — бой%s: отступил%s." % [day, at, (", раны: " + ", ".join(PackedStringArray((m.get("wounds", []) as Array).map(func(z): return Hardcore.ZONE_NAMES.get(z, z))))) if not (m.get("wounds", []) as Array).is_empty() else ""]
		"spared":
			return "%s — бой%s: вы пощадили его." % [day, at]
		"defeat":
			return "%s — бой%s: повержен." % [day, at]
		"victory":
			return "%s — бой%s: он взял верх." % [day, at]
		"death":
			return "%s — гибель%s." % [day, at]
		"survived", "ritual":
			return "%s — вернулся: %s." % [day, str(m.get("reason", m.get("text", "")))]
		"saved":
			return "%s — вы спасли его%s." % [day, at]
		"together":
			return "%s — сражались плечом к плечу%s." % [day, at]
		"promotion":
			return "%s — новое звание: %s." % [day, str(m.get("rank", ""))]
		"truce", "gave_up_revenge":
			return "%s — %s." % [day, str(m.get("text", "перемирие"))]
		"death_of_master":
			return "%s — гибель наставника «%s»." % [day, str(m.get("master", ""))]
		"founded_by":
			return "основан в память о «%s»." % str(m.get("founder", ""))
		"crossed_ages":
			return "пережил смену эпох."
	return ""          # training, gathering news, preparing — not known to the hero

## A small 3D portrait: the rival's own body with its appearance modules.
func _portrait(r: Dictionary) -> Control:
	var bl: Dictionary = r.get("base_look", {})
	var box := PanelContainer.new()
	box.custom_minimum_size = Vector2(200, 250)
	if bl.is_empty():
		var l := UITheme.label({"boss": "☠", "beast": "🜨"}.get(str(r.kind), "?") as String, 64, UITheme.GOLD)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(l)
		return box
	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.custom_minimum_size = Vector2(200, 250)
	box.add_child(svc)
	var vp := SubViewport.new()
	vp.size = Vector2i(200, 250)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	svc.add_child(vp)
	var root := Node3D.new()
	vp.add_child(root)
	var rig := HumanoidRig.new()
	rig.setup(bl.duplicate(true))
	root.add_child(rig)
	if not (r.look as Dictionary).is_empty():
		RivalLook.apply(rig, r.look)
	rig.rotation.y = PI + 0.35
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.45, 2.1)
	cam.fov = 38.0
	root.add_child(cam)
	cam.look_at(Vector3(0, 1.25, 0), Vector3.UP)
	var li := DirectionalLight3D.new()
	li.rotation_degrees = Vector3(-35, 25, 0)
	root.add_child(li)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.6, 0.6, 0.65)
	e.background_mode = Environment.BG_CLEAR_COLOR
	env.environment = e
	root.add_child(env)
	return box
