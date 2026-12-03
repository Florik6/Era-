extends UIScreen
## «Искусства шиноби»: seven disciplines (more come with the rest of the
## directive). For each discipline the hero's energy control level; for
## each technique what it does, its price and preparation, special
## conditions, the class affinity and exactly why it cannot be trained yet.
## Training costs game hours and mana and is done outside of combat; after
## enough sessions the technique is mastered and goes into the skill slots.

var _tabs: HBoxContainer
var _list: VBoxContainer
var _group := 0
var _journal := false

func build() -> void:
	make_frame("Искусства шиноби")
	_tabs = HBoxContainer.new()
	var ts := ScrollContainer.new()
	ts.custom_minimum_size = Vector2(0, 64)
	ts.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	ts.add_child(_tabs)
	content.add_child(ts)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 8)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sc := UITheme.scroll(_list)
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(sc)
	refresh()

func refresh() -> void:
	clear(_tabs)
	var d: CharData = Profile.char
	for gi in DBShinobi.GROUPS.size():
		var g: Dictionary = DBShinobi.GROUPS[gi]
		var gidx := gi
		var b := UITheme.button("%s · контроль %d" % [str(g.name), DBShinobi.ctrl_level(d, gi)], func():
			_group = gidx
			_journal = false
			refresh(), 52, 0)
		b.modulate = Color(1, 1, 1) if gi == _group and not _journal else Color(0.75, 0.75, 0.75)
		_tabs.add_child(b)
	var jb := UITheme.button("Журнал", func():
		_journal = true
		refresh(), 52, 0)
	_tabs.add_child(jb)
	clear(_list)
	if d == null:
		return
	if _journal:
		var j: Array = Profile.legacy.get("shinobi_journal", [])
		if j.is_empty():
			_list.add_child(UITheme.wrap_label("Ни одно искусство ещё не освоено.", 17, UITheme.TEXT_DIM))
		for x in j:
			var e := DBShinobi.get_t(str(x.id))
			if not e.is_empty():
				_list.add_child(UITheme.wrap_label("%s — эпоха «%s», день %.1f · применений: %d" % [str(e.name), str(DBEras.era(int(x.get("era", 0))).get("name", "?")), float(x.get("day", 0.0)), int(x.get("uses", 0))], 16, UITheme.TEXT))
		return
	var g2: Dictionary = DBShinobi.GROUPS[_group]
	var cl := DBShinobi.ctrl_level(d, _group)
	var cx := float(d.shinobi_ctrl.get(str(_group), 0.0))
	var nx: float = float(DBShinobi.CTRL_XP[mini(cl + 1, DBShinobi.CTRL_XP.size() - 1)])
	_list.add_child(UITheme.label("Контроль энергии: %d / 10  (%d / %d опыта)" % [cl, int(cx), int(nx)], 19, UITheme.GOLD))
	var aff: Array = (g2.aff as Array).map(func(c): return DBSkills.CLASSES.get(c, {}).get("name", c))
	_list.add_child(UITheme.wrap_label("Сродство: %s. Вне сродства нужен контроль на 2 выше и в полтора раза больше тренировок. Тренировка: %d ч игрового времени и %d%% маны, вне боя." % [", ".join(PackedStringArray(aff)), int(DBShinobi.TRAIN_HOURS), int(DBShinobi.TRAIN_MANA * 100.0)], 15, UITheme.TEXT_DIM))
	for e in DBShinobi.of_group(_group):
		_list.add_child(_card(d, e))

func _card(d: CharData, e: Dictionary) -> Control:
	var id: String = e.id
	var known: bool = id in d.shinobi
	var why := "" if known else DBShinobi.block_train(d, id)
	var p := UITheme.panel(Color(0.08, 0.08, 0.11, 0.94), e.vis.col if known else UITheme.GOLD_DIM, 10, 12)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	p.add_child(vb)
	var head := HBoxContainer.new()
	vb.add_child(head)
	var t := UITheme.label("%d. %s%s" % [int(e.n), "✓ " if known else "", str(e.name)], 19, UITheme.GOOD if known else UITheme.TEXT, "bold")
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	var a = Game.player if Game.player != null and is_instance_valid(Game.player) else null
	var mana_now: float = AbilityExec.mana_cost(a, e) if a != null else float(e.mana)
	head.add_child(UITheme.label("мана %d · КД %d с · подготовка %.1f с" % [int(mana_now), int(e.cd), float(e.cast)], 15, UITheme.ACCENT))
	vb.add_child(UITheme.wrap_label(str(e.desc), 16, UITheme.TEXT))
	if str(e.hit) != "":
		vb.add_child(UITheme.wrap_label("Попадание: " + str(e.hit), 15, UITheme.TEXT_DIM))
	if str(e.after) != "":
		vb.add_child(UITheme.wrap_label("Ограничения: " + str(e.after), 15, UITheme.TEXT_DIM))
	var need := ctrl_text(d, e)
	vb.add_child(UITheme.wrap_label(need, 15, UITheme.TEXT_DIM))
	if not known:
		var row := HBoxContainer.new()
		vb.add_child(row)
		var done := int(d.shinobi_train.get(id, 0))
		var lab := UITheme.wrap_label(why if why != "" else "Тренировки: %d / %d" % [done, DBShinobi.train_needed(d, e)], 16, UITheme.BAD if why != "" else UITheme.GOOD)
		lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lab)
		var b := UITheme.button("Тренировать", func():
			var r := DBShinobi.train(a, id) if a != null else "нет героя"
			if r != "":
				show_toast(r, UITheme.BAD)
			elif id in d.shinobi:
				show_toast("Освоено: %s" % str(e.name), UITheme.GOOD)
				Audio.play_sfx("mastery_up")
				if a != null:
					d.auto_slots(a.mastery_cat())
			else:
				show_toast("Тренировка: %d / %d" % [int(d.shinobi_train.get(id, 0)), DBShinobi.train_needed(d, e)], UITheme.ACCENT)
			refresh(), 48, 170)
		b.disabled = why != "" or a == null
		row.add_child(b)
	return p

static func ctrl_text(d: CharData, e: Dictionary) -> String:
	var parts: Array = ["уровень %d" % int(e.req.lvl), "контроль %d" % DBShinobi.ctrl_needed(d, e)]
	if int(e.req.group_known) > 0:
		parts.append("%d техн. направления" % int(e.req.group_known))
	if bool(e.req.know):
		parts.append("наставник или свиток")
	var nd := str(e.get("needs", ""))
	if nd != "":
		parts.append({"eye_shatter": "активный «Глаз расколотого зеркала»", "eye_ring": "активный «Глаз кольцевых путей»", "spirit": "активный страж-дух",
			"spirit_armored": "латный страж-дух и 60% маны", "storm": "гроза или грозовой заряд", "black_fire": "чёрное пламя рядом", "eye_light": "«свет глаза» (раз в сутки)"}.get(nd, nd))
	if not DBShinobi.has_affinity(d, e):
		parts.append("вне сродства класса")
	return "Требования: " + ", ".join(PackedStringArray(parts))
