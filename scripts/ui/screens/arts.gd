extends UIScreen
## «Легендарные техники» (Персонаж → Способности → Легендарные техники).
## Ten categories × ten techniques, plus «Изученные» (every learnt art, they
## never disappear), «Панель» (the four cells of the HUD panel «Техники»,
## replace / clear / saved sets) and the journal.
## Each card: icon, name, learning status, mana, cool-down, preparation,
## how it is applied, weapon and class requirements, whether it can be used
## right now (and why not), its place on the panel and the button
## «НАЗНАЧИТЬ НА ПАНЕЛЬ», which asks for the cell. Learning puts an active art
## into the first free cell by itself; the ⇄ button on the HUD switches
## Набор 1 → Набор 2 → Техники.

const TAB_LEARNT := 100
const TAB_PANEL := 101
const TAB_JOURNAL := 102

var _tabs: HFlowContainer
var _list: VBoxContainer
var _tab := 0

func build() -> void:
	make_frame("Легендарные техники")
	content.add_child(UITheme.wrap_label("Путь: Персонаж → Способности → Легендарные техники. Изученная техника встаёт на панель «Техники» (кнопка ⇄ у кнопок умений переключает Набор 1 → Набор 2 → Техники).", 15, UITheme.TEXT_DIM))
	_tabs = HFlowContainer.new()
	_tabs.add_theme_constant_override("h_separation", 6)
	_tabs.add_theme_constant_override("v_separation", 6)
	content.add_child(_tabs)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 8)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sc := UITheme.scroll(_list)
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(sc)
	if args.has("tab"):
		_tab = int(args.tab)
	refresh()

func _player():
	return Game.player if Game.player != null and is_instance_valid(Game.player) else null

func refresh() -> void:
	clear(_tabs)
	var d: CharData = Profile.char
	for gi in DBTechniques.GROUPS.size():
		var g: Dictionary = DBTechniques.GROUPS[gi]
		var n := DBTechniques.known_in_group(d, gi) if d != null else 0
		_add_tab("%s %d/10" % [str(g.name), n], gi)
	_add_tab("Изученные (%d)" % (d.techniques.size() if d != null else 0), TAB_LEARNT)
	_add_tab("Панель «Техники»", TAB_PANEL)
	_add_tab("Журнал", TAB_JOURNAL)
	clear(_list)
	if d == null:
		return
	_list.add_child(UITheme.label("Очки техник: %d из %d  ·  изучено: %d / 100" % [maxi(0, DBTechniques.art_points(d)), DBTechniques.art_points_total(d), d.techniques.size()], 18, UITheme.GOLD))
	match _tab:
		TAB_JOURNAL:
			_build_journal(d)
		TAB_PANEL:
			_build_panel(d)
		TAB_LEARNT:
			if d.techniques.is_empty():
				_list.add_child(UITheme.wrap_label("Ещё ни одна техника не изучена. Выберите направление и нажмите «Изучить».", 17, UITheme.TEXT_DIM))
			for id in DBTechniques.ordered():
				if id in d.techniques:
					_list.add_child(_card(d, DBTechniques.get_t(id)))
		_:
			var g2: Dictionary = DBTechniques.GROUPS[_tab]
			_list.add_child(UITheme.wrap_label("%s — школа: %s. Высшие техники (7–10) требуют наставника или редкого свитка, десятая — испытания направления." % [str(g2.name), DBAbilities.school_info(str(g2.school)).get("name", "любая сильнейшая")], 16, UITheme.TEXT_DIM))
			for e in DBTechniques.of_group(_tab):
				_list.add_child(_card(d, e))

func _add_tab(text: String, idx: int) -> void:
	var b := UITheme.button(text, func():
		_tab = idx
		refresh(), 52, 0)
	b.modulate = Color(1, 1, 1) if idx == _tab else Color(0.72, 0.72, 0.72)
	_tabs.add_child(b)

## A round icon of the technique (the same picture as on the HUD button).
class ArtIcon:
	extends Control
	var icon := "star"
	var col := Color.WHITE
	var known := false
	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5 - 2.0
		draw_circle(c, r, Color(0.06, 0.07, 0.1, 0.9))
		draw_arc(c, r, 0, TAU, 40, col if known else Color(0.5, 0.5, 0.5, 0.8), 3.0, true)
		Icons.draw(self, icon, c, r * 0.56, Color(1, 1, 1, 0.95) if known else Color(0.75, 0.75, 0.75, 0.8))

static func requirement_text(e: Dictionary) -> String:
	var r: Dictionary = e.req
	var req: Array = ["уровень %d" % int(r.lvl)]
	req.append("класс: " + (", ".join((r.cls as Array).map(func(c): return str(DBSkills.CLASSES.get(c, {}).get("name", c)))) if not (r.cls as Array).is_empty() else "любой"))
	if r.has("mast"):
		req.append("оружие: ближнего боя, мастерство %d" % int(r.mast))
	else:
		req.append("оружие: любое")
	if r.has("slvl"):
		req.append("школа %d, ранг «%s»" % [int(r.slvl), DBAbilities.RANK_NAMES[int(r.rank)]])
	if int(r.group_known) > 0:
		req.append("%d техн. направления" % int(r.group_known))
	if str(r.get("prev", "")) != "":
		req.append("сначала «%s»" % DBTechniques.name_of(str(r.prev)))
	if bool(r.know):
		req.append("наставник или свиток")
	if bool(r.trial):
		req.append("испытание")
	req.append("очков: %d" % int(r.pts))
	return "Требования: " + ", ".join(PackedStringArray(req))

## Can the hero use the art right now? "" = yes, otherwise the reason.
static func usable_now(a, id: String) -> String:
	if a == null:
		return "герой не в мире"
	var why := AbilityExec.block_reason(a, id, a.facing)
	return why

func _card(d: CharData, e: Dictionary) -> Control:
	var id: String = e.id
	var known: bool = id in d.techniques
	var a = _player()
	var why := "" if known else DBTechniques.block_learn(d, id, a)
	var col: Color = e.vis.col
	var p := UITheme.panel(Color(0.08, 0.08, 0.11, 0.94), col if known else UITheme.GOLD_DIM, 10, 12)
	p.name = "card_" + id
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	p.add_child(vb)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	vb.add_child(head)
	var ic := ArtIcon.new()
	ic.icon = Icons.for_skill(id)
	ic.col = col
	ic.known = known
	ic.custom_minimum_size = Vector2(58, 58)
	head.add_child(ic)
	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(tv)
	tv.add_child(UITheme.label("%d. %s" % [int(e.n), str(e.name)], 19, UITheme.GOOD if known else UITheme.TEXT, "bold"))
	var status := "✓ Изучено" if known else ("Можно изучить" if why == "" else "Не изучено")
	tv.add_child(UITheme.label("%s · %s" % [status, str(DBTechniques.GROUPS[int(e.group)].name)], 15, UITheme.GOOD if known else (UITheme.ACCENT if why == "" else UITheme.TEXT_DIM)))
	var cost := "мана %d" % int(AbilityExec.mana_cost(a, e) if a != null else float(e.mana)) if float(e.mana) > 0.0 else "особая цена"
	if float(e.get("stamina", 0.0)) > 0.0:
		cost += ", выносл. %d" % int(e.stamina)
	head.add_child(UITheme.label("%s\nКД %d с · подготовка %.1f с" % [cost, int(e.cd), float(e.cast)], 15, UITheme.ACCENT))
	vb.add_child(UITheme.wrap_label(str(e.desc), 16, UITheme.TEXT))
	vb.add_child(UITheme.wrap_label("Применение: " + DBTechniques.use_mode(e), 15, UITheme.ACCENT))
	if str(e.hit) != "":
		vb.add_child(UITheme.wrap_label("Попадание: " + str(e.hit), 15, UITheme.TEXT_DIM))
	if str(e.after) != "":
		vb.add_child(UITheme.wrap_label("Последствия: " + str(e.after), 15, UITheme.TEXT_DIM))
	vb.add_child(UITheme.wrap_label(requirement_text(e), 15, UITheme.TEXT_DIM))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	vb.add_child(row)
	if known:
		var place := d.art_place(id)
		var now := usable_now(a, id)
		var info := "На панели: %s, ячейка %d" % [CharData.PAGE_NAMES[int(place[0])], int(place[1]) + 1] if not place.is_empty() else "Не назначена на панель"
		var lab := UITheme.wrap_label("%s · %s" % [info, "готова к применению" if now == "" else "сейчас: " + now], 16, UITheme.GOOD if now == "" and not place.is_empty() else UITheme.GOLD)
		lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lab)
		var ab := UITheme.button("НАЗНАЧИТЬ НА ПАНЕЛЬ", func(): _pick_cell(d, id), 52, 250)
		ab.name = "assign_" + id
		row.add_child(ab)
		if not place.is_empty() and int(place[0]) == CharData.ARTS_PAGE:
			row.add_child(UITheme.button("Убрать", func():
				d.assign_art("", int(place[1]))
				show_toast("Убрано с панели")
				refresh(), 52, 120))
		if id == "lt_flesh_mend" and Hardcore.active():
			vb.add_child(UITheme.wrap_label("Лечение выбранной раны: Способности → Лечение (или кнопка на панели — лечит худшую рану).", 15, UITheme.ACCENT))
	else:
		var lab2 := UITheme.wrap_label(why if why != "" else "Можно изучить", 16, UITheme.BAD if why != "" else UITheme.GOOD)
		lab2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lab2)
		var b := UITheme.button("Изучить", func():
			if DBTechniques.learn(d, id, a, "self"):
				Audio.play_sfx("mastery_up")
				var pl2 := d.art_place(id)
				if not pl2.is_empty():
					show_toast("Изучено: %s → панель «Техники», ячейка %d" % [DBTechniques.name_of(id), int(pl2[1]) + 1], UITheme.GOOD)
				else:
					show_toast("Изучено: %s. Панель занята — выберите ячейку" % DBTechniques.name_of(id), UITheme.GOOD)
					refresh()
					_pick_cell(d, id)
					return
			else:
				show_toast(DBTechniques.block_learn(d, id, a), UITheme.BAD)
			refresh(), 52, 150)
		b.name = "learn_" + id
		b.disabled = why != ""
		row.add_child(b)
		if bool(e.req.trial) and why.contains("испытание") and Game.world != null and a != null:
			row.add_child(UITheme.button("Испытание", func():
				close()
				ArtsTrial.start(int(e.group), a), 52, 150))
	return p

## «НАЗНАЧИТЬ НА ПАНЕЛЬ»: the four cells of the «Техники» panel with what
## sits there now; a tap puts the art in (replacing), the HUD switches to it.
func _pick_cell(d: CharData, id: String) -> void:
	var old := get_node_or_null("Modal")
	if old != null:
		old.name = "ModalOld"
		old.queue_free()
	var vb := modal(620.0)
	vb.add_theme_constant_override("separation", 8)
	vb.add_child(UITheme.label("Назначить «%s»" % DBTechniques.name_of(id), 22, UITheme.GOLD, "title"))
	vb.add_child(UITheme.wrap_label("Панель «Техники» (4 ячейки) не зависит от оружия. Выберите ячейку — техника в ней будет заменена.", 16, UITheme.TEXT_DIM))
	var panel := d.art_panel()
	for i in 4:
		var cur: String = str(panel[i])
		var idx := i
		var txt := "Ячейка %d — %s" % [i + 1, DBTechniques.name_of(cur) if cur != "" and DBTechniques.has(cur) else (str(DBAbilities.get_ab(cur).get("name", cur)) if cur != "" else "пусто")]
		var b := UITheme.button(txt, func():
			var r := d.assign_art(id, idx)
			close_modal()
			if r != "":
				show_toast(r, UITheme.BAD)
			else:
				d.ab_page = CharData.ARTS_PAGE
				show_toast("«%s» → панель «Техники», ячейка %d. Кнопка на экране готова." % [DBTechniques.name_of(id), idx + 1], UITheme.GOOD)
				UITheme.click()
			refresh(), 60, 0)
		b.name = "cell_%d" % i
		vb.add_child(b)
	vb.add_child(UITheme.button("Отмена", close_modal, 52, 0))

func _build_panel(d: CharData) -> void:
	_list.add_child(UITheme.wrap_label("Эти четыре ячейки — кнопки умений, когда на экране выбрана панель «Техники» (кнопка ⇄ показывает «Т»). Наборы сохраняются вместе с панелью.", 16, UITheme.TEXT_DIM))
	var panel := d.art_panel()
	var a = _player()
	for i in 4:
		var cur: String = str(panel[i])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_list.add_child(row)
		var ic := ArtIcon.new()
		ic.custom_minimum_size = Vector2(52, 52)
		ic.icon = Icons.for_skill(cur) if cur != "" else "star"
		ic.known = cur != ""
		ic.col = DBAbilities.get_ab(cur).get("vis", {}).get("col", Color.WHITE) if cur != "" else Color.WHITE
		row.add_child(ic)
		var nm := DBTechniques.name_of(cur) if cur != "" and DBTechniques.has(cur) else (str(DBAbilities.get_ab(cur).get("name", cur)) if cur != "" else "— пусто —")
		var st := ""
		if cur != "" and a != null:
			var w := usable_now(a, cur)
			st = " · готова" if w == "" else " · " + w
		var l := UITheme.label("Ячейка %d: %s%s" % [i + 1, nm, st], 18, UITheme.TEXT if cur != "" else UITheme.TEXT_DIM)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		if cur != "":
			var idx := i
			row.add_child(UITheme.button("Очистить", func():
				d.assign_art("", idx)
				refresh(), 52, 140))
	var show := UITheme.button("Показать панель «Техники» на экране", func():
		d.ab_page = CharData.ARTS_PAGE
		show_toast("На экране панель «Техники»"), 56, 0)
	_list.add_child(show)
	_list.add_child(UITheme.separator())
	_list.add_child(UITheme.label("Наборы", 20, UITheme.GOLD, "title"))
	var sv := HFlowContainer.new()
	_list.add_child(sv)
	var locked: bool = a != null and a.combat_t < 5.0
	for nm2 in ["Бой", "Защита", "Поддержка"]:
		var has := d.saved_sets.has(nm2)
		var bs := UITheme.button("Сохранить «%s»" % nm2, func():
			d.save_set(nm2)
			show_toast("Набор «%s» сохранён" % nm2)
			refresh(), 56, 0)
		bs.disabled = locked
		sv.add_child(bs)
		var bl := UITheme.button("Взять «%s»" % nm2, func():
			d.load_set(nm2)
			show_toast("Набор «%s»" % nm2)
			refresh(), 56, 0)
		bl.disabled = locked or not has
		sv.add_child(bl)
	if locked:
		_list.add_child(UITheme.label("Идёт бой — наборы не меняются (назначать по одной технике можно).", 16, UITheme.BAD))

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
