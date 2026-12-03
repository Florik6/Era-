extends UIScreen
## «Легендарные техники»: ten disciplines × ten techniques. Each card shows
## what the art does, its cost, cool-down, preparation, hit state and
## consequences, and — for the hero — exactly why it cannot be learnt yet
## (level, class, weapon mastery or school, rank, the discipline's mastery,
## a mentor / scroll, a trial, art points, the mana pool). A learnt art goes
## into the skill slots like any active ability. The journal lists learnt
## techniques with the era, the day and the source (kept across eras).

var _tabs: HBoxContainer
var _list: VBoxContainer
var _group := 0
var _journal := false

func build() -> void:
	make_frame("Легендарные техники")
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	content.add_child(top)
	_tabs = HBoxContainer.new()
	var ts := ScrollContainer.new()
	ts.custom_minimum_size = Vector2(0, 64)
	ts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ts.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	ts.add_child(_tabs)
	top.add_child(ts)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 8)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sc := UITheme.scroll(_list)
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(sc)
	refresh()

func refresh() -> void:
	clear(_tabs)
	for gi in DBTechniques.GROUPS.size():
		var g: Dictionary = DBTechniques.GROUPS[gi]
		var n := DBTechniques.known_in_group(Profile.char, gi)
		var gidx := gi
		var b := UITheme.button("%s %d/10" % [str(g.name), n], func():
			_group = gidx
			_journal = false
			refresh(), 52, 0)
		b.modulate = Color(1, 1, 1) if gi == _group and not _journal else Color(0.75, 0.75, 0.75)
		_tabs.add_child(b)
	var jb := UITheme.button("Журнал техник", func():
		_journal = true
		refresh(), 52, 0)
	jb.modulate = Color(1, 1, 1) if _journal else Color(0.75, 0.75, 0.75)
	_tabs.add_child(jb)
	clear(_list)
	var d: CharData = Profile.char
	if d == null:
		return
	_list.add_child(UITheme.label("Очки техник: %d из %d  ·  изучено: %d / 100" % [maxi(0, DBTechniques.art_points(d)), DBTechniques.art_points_total(d), d.techniques.size()], 18, UITheme.GOLD))
	if _journal:
		_build_journal(d)
		return
	var g: Dictionary = DBTechniques.GROUPS[_group]
	_list.add_child(UITheme.wrap_label("%s — школа: %s. Высшие техники (7–10) требуют наставника или редкого свитка, десятая — испытания направления." % [str(g.name), DBAbilities.school_info(str(g.school)).get("name", "любая сильнейшая")], 16, UITheme.TEXT_DIM))
	for e in DBTechniques.of_group(_group):
		_list.add_child(_card(d, e))

func _card(d: CharData, e: Dictionary) -> Control:
	var known: bool = str(e.id) in d.techniques
	var a = Game.player if Game.player != null and is_instance_valid(Game.player) else null
	var why := "" if known else DBTechniques.block_learn(d, str(e.id), a)
	var col: Color = e.vis.col
	var p := UITheme.panel(Color(0.08, 0.08, 0.11, 0.94), col if known else UITheme.GOLD_DIM, 10, 12)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	p.add_child(vb)
	var head := HBoxContainer.new()
	vb.add_child(head)
	var t := UITheme.label("%d. %s%s" % [int(e.n), "✓ " if known else "", str(e.name)], 19, UITheme.GOOD if known else UITheme.TEXT, "bold")
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	var cost := "мана %d" % int(e.mana) if float(e.mana) > 0.0 else "особая цена"
	if float(e.get("stamina", 0.0)) > 0.0:
		cost += ", выносл. %d" % int(e.stamina)
	head.add_child(UITheme.label("%s · КД %d с · подготовка %.1f с" % [cost, int(e.cd), float(e.cast)], 15, UITheme.ACCENT))
	vb.add_child(UITheme.wrap_label(str(e.desc), 16, UITheme.TEXT))
	if str(e.hit) != "":
		vb.add_child(UITheme.wrap_label("Попадание: " + str(e.hit), 15, UITheme.TEXT_DIM))
	if str(e.after) != "":
		vb.add_child(UITheme.wrap_label("Последствия: " + str(e.after), 15, UITheme.TEXT_DIM))
	var r: Dictionary = e.req
	var req: Array = ["уровень %d" % int(r.lvl)]
	if r.has("mast"):
		req.append("мастерство оружия %d" % int(r.mast))
	if r.has("slvl"):
		req.append("школа %d, ранг «%s»" % [int(r.slvl), DBAbilities.RANK_NAMES[int(r.rank)]])
	if int(r.group_known) > 0:
		req.append("%d техн. направления" % int(r.group_known))
	if bool(r.know):
		req.append("наставник или свиток")
	if bool(r.trial):
		req.append("испытание")
	req.append("очков: %d" % int(r.pts))
	vb.add_child(UITheme.wrap_label("Требования: " + ", ".join(PackedStringArray(req)), 15, UITheme.TEXT_DIM))
	if not known:
		var row := HBoxContainer.new()
		vb.add_child(row)
		var lab := UITheme.wrap_label(why if why != "" else "Можно изучить", 16, UITheme.BAD if why != "" else UITheme.GOOD)
		lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lab)
		var id: String = e.id
		var b := UITheme.button("Изучить", func():
			if DBTechniques.learn(d, id, a, "self"):
				show_toast("Изучено: %s" % DBTechniques.name_of(id), UITheme.GOOD)
				Audio.play_sfx("mastery_up")
				if a != null:
					d.auto_slots(a.mastery_cat())
			else:
				show_toast(DBTechniques.block_learn(d, id, a), UITheme.BAD)
			refresh(), 48, 140)
		b.disabled = why != ""
		row.add_child(b)
		if bool(r.trial) and why.contains("испытание") and Game.world != null and a != null:
			row.add_child(UITheme.button("Испытание", func():
				close()
				ArtsTrial.start(int(e.group), a), 48, 150))
	return p

func _build_journal(d: CharData) -> void:
	var j: Array = Profile.legacy.get("arts_journal", [])
	if j.is_empty():
		_list.add_child(UITheme.wrap_label("Ни одной легендарной техники ещё не изучено.", 17, UITheme.TEXT_DIM))
		return
	_list.add_child(UITheme.wrap_label("Журнал сохраняется между историческими эпохами.", 16, UITheme.TEXT_DIM))
	for x in j:
		var e := DBTechniques.get_t(str(x.id))
		if e.is_empty():
			continue
		var src: String = {"self": "самостоятельно", "mentor": "у наставника", "scroll": "по свитку", "trial": "после испытания", "test": "тренировка"}.get(str(x.get("source", "")), str(x.get("source", "")))
		var line := "%s — %s · эпоха «%s», день %.1f · %s · применений: %d" % [str(e.name), str(DBTechniques.GROUPS[int(e.group)].name), str(DBEras.era(int(x.get("era", 0))).get("name", "?")), float(x.get("day", 0.0)), src, int(x.get("uses", 0))]
		_list.add_child(UITheme.wrap_label(line, 16, UITheme.GOOD if str(e.id) in d.techniques else UITheme.TEXT_DIM))
