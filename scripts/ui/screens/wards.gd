extends UIScreen
## «Магия защиты · пулевые барьеры» (Defence 3.0 §13): the book of the
## school. Mastery, points and the state of the barrier now; five stages with
## their real numbers for this hero (mana, duration, cool-down, preparation,
## durability, absorption, ricochet, upkeep), what each holds by damage class,
## why a stage cannot be learnt yet; the ten supporting skills; where the
## knowledge comes from. Learning spends ward points; a learnt stage is put
## on the ability panel from here (out of combat). Big touch targets.

const TABS := ["Барьеры", "Навыки", "Защита по типам урона", "Где учиться"]
var _tab := 0
var _tabs: HBoxContainer
var _head: VBoxContainer
var _list: VBoxContainer

func build() -> void:
	make_frame("Магия защиты · пулевые барьеры")
	_head = VBoxContainer.new()
	content.add_child(_head)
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
	if args.has("tab"):
		_tab = clampi(int(args.tab), 0, TABS.size() - 1)
	refresh()

func _hero():
	return Game.player if has_player() else null

func refresh() -> void:
	var d := player_data()
	if d == null:
		return
	clear(_head)
	var w := DBWards.ward_of(d)
	var lvl := int(w.get("lvl", 0))
	if lvl < 1:
		_head.add_child(UITheme.wrap_label("Школа не открыта. Её открывают наставник-архимаг в городе или трактат «Основы защитной магии» (у торговцев и в сундуках). Маги начинают с открытой школой.", 17, UITheme.BAD))
	else:
		var need := DBSkills.mastery_xp_needed(lvl)
		var best := DBWards.best_stage(d)
		_head.add_child(UITheme.label("Мастерство %d · опыт %d / %d · очков: %d · ранг: %s" % [lvl, int(w.get("xp", 0)), need, int(w.get("pts", 0)),
			DBWards.RANKS[clampi(best, 1, 5) - 1] if best > 0 else "—"], 19, UITheme.GOLD))
	var a = _hero()
	if a != null:
		var chip: Array = BulletBarrier.hud_chip(a)
		_head.add_child(UITheme.label("Сейчас: " + (str(chip[0]) if not chip.is_empty() else "барьера нет"), 16, chip[1] if not chip.is_empty() else UITheme.TEXT_DIM))
		var lore = world_sys("wardlore")
		if lore != null and not lore.trial.is_empty():
			_head.add_child(UITheme.label("Идёт испытание: поймано %d%% нужного" % roundi(lore.trial_progress() * 100.0), 16, UITheme.ACCENT))
	clear(_tabs)
	for i in TABS.size():
		var idx := i
		var b := UITheme.button(TABS[i], func():
			_tab = idx
			refresh(), 52, 0)
		b.name = "tab_%d" % i
		b.modulate = Color(1, 1, 1) if i == _tab else Color(0.72, 0.72, 0.72)
		_tabs.add_child(b)
	clear(_list)
	match _tab:
		0:
			for s in DBWards.STAGES:
				_list.add_child(_stage_card(d, DBWards.get_w(str(s.id))))
		1:
			for p in DBWards.PASSIVES:
				_list.add_child(_passive_card(d, DBWards.get_w(str(p.id))))
		2:
			_resist_table()
		3:
			_sources(d)

# ------------------------------------------------------------------ cards
func _stage_card(d: CharData, e: Dictionary) -> Control:
	var id: String = e.id
	var known := DBWards.knows(d, id)
	var n := int(e.n)
	var col: Color = BarrierFX.COLORS[n - 1]
	var p := UITheme.panel(Color(0.07, 0.08, 0.11, 0.95), col if known else UITheme.GOLD_DIM, 10, 12)
	p.name = "card_" + id
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	p.add_child(vb)
	var head := HBoxContainer.new()
	vb.add_child(head)
	var t := UITheme.label("%s. %s%s" % [["I", "II", "III", "IV", "V"][n - 1], "✓ " if known else "", str(e.name)], 20, UITheme.GOOD if known else UITheme.TEXT, "bold")
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	head.add_child(UITheme.label(str(e.rank), 15, col))
	var a = _hero()
	var mana: float = BulletBarrier.mana_cost(a, e) if a != null else float(e.mana)
	var cd: float = BulletBarrier.cooldown(a, e) if a != null else float(e.cd)
	var ct: float = BulletBarrier.cast_time(a, e) if a != null else float(e.cast)
	var hp: float = BulletBarrier.hp_for(a, e) if a != null else float(e.hp)
	var ab: float = BulletBarrier.absorb_for(a, e) if a != null else float(e.absorb)
	var rc: float = BulletBarrier.rico_for(a, e) if a != null else float(e.rico)
	var nums := "мана %d · %d с · перезарядка %d с · подготовка %.1f с · прочность %d%s · поглощает %d%%" % [int(mana), int(e.dur), int(cd), ct, int(hp),
		(" (%d слоя)" % int(e.layers)) if int(e.get("layers", 1)) > 1 else "", roundi(ab * 100.0)]
	if rc > 0.0:
		nums += " · рикошет %d%%" % roundi(rc * 100.0)
	if float(e.upkeep) > 0.0:
		nums += " · поддержание %d маны/с" % int(e.upkeep)
	vb.add_child(UITheme.wrap_label(nums, 15, UITheme.ACCENT))
	vb.add_child(UITheme.wrap_label(str(e.desc), 16, UITheme.TEXT))
	vb.add_child(UITheme.wrap_label("Держит: " + _holds(n), 14, UITheme.TEXT_DIM))
	var row := HBoxContainer.new()
	vb.add_child(row)
	if known:
		var lab := UITheme.wrap_label("Изучено. Повторное нажатие не продлевает барьер; после окончания — пауза %d с перед любым новым барьером." % int(BulletBarrier.global_lock(a) if a != null else DBWards.GLOBAL_LOCK), 15, UITheme.GOOD)
		lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lab)
		var pb := UITheme.button("На панель", func(): _to_panel(d, id), 52, 170)
		pb.name = "panel_" + id
		pb.disabled = a == null or a.combat_t < 5.0
		row.add_child(pb)
	else:
		var why := DBWards.block_learn(d, id)
		var lab2 := UITheme.wrap_label(("Требования: мастерство %d, %d очк.%s" % [int(e.wlvl), int(e.pts), _know_txt(e)]) + ("\nНельзя: " + why if why != "" else "\nМожно изучить"), 15, UITheme.BAD if why != "" else UITheme.GOOD)
		lab2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lab2)
		var lb := UITheme.button("Изучить", func(): _learn(d, id), 52, 150)
		lb.name = "learn_" + id
		lb.disabled = why != ""
		row.add_child(lb)
	return p

func _passive_card(d: CharData, e: Dictionary) -> Control:
	var id: String = e.id
	var known := DBWards.knows(d, id)
	var p := UITheme.panel(Color(0.07, 0.08, 0.11, 0.95), Color(0.6, 0.85, 1.0) if known else UITheme.GOLD_DIM, 10, 12)
	p.name = "card_" + id
	var vb := VBoxContainer.new()
	p.add_child(vb)
	var head := HBoxContainer.new()
	vb.add_child(head)
	var t := UITheme.label(("✓ " if known else "") + str(e.name), 19, UITheme.GOOD if known else UITheme.TEXT, "bold")
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	head.add_child(UITheme.label("пассивно", 14, UITheme.TEXT_DIM))
	vb.add_child(UITheme.wrap_label(str(e.desc), 16, UITheme.TEXT))
	if not known:
		var row := HBoxContainer.new()
		vb.add_child(row)
		var why := DBWards.block_learn(d, id)
		var req := "мастерство %d, %d очк., «%s»" % [int(e.wlvl), int(e.pts), DBWards.get_w(str(e.req)).get("name", "")]
		var lab := UITheme.wrap_label("Требования: " + req + ("\nНельзя: " + why if why != "" else "\nМожно изучить"), 15, UITheme.BAD if why != "" else UITheme.GOOD)
		lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lab)
		var lb := UITheme.button("Изучить", func(): _learn(d, id), 52, 150)
		lb.name = "learn_" + id
		lb.disabled = why != ""
		row.add_child(lb)
	return p

static func _know_txt(e: Dictionary) -> String:
	var k := str(e.get("know", ""))
	var out := ""
	if k != "":
		out += ", знание (%s)" % DBWards.KNOW_SOURCES.get(k, k)
	if int(e.get("n", 0)) == 5:
		out += ", ранг мага «%s»" % DBAbilities.RANK_NAMES[5]
	return out

## What a stage holds: full / most / part / nothing, by damage class.
static func _holds(n: int) -> String:
	var full: Array = []
	var part: Array = []
	var none: Array = []
	for c in DBWards.CLASSES:
		var v: float = float(DBWards.COVER[c][n - 1])
		var nm: String = DBWards.CLASS_NAMES[c]
		if v >= 0.99:
			full.append(nm)
		elif v > 0.0:
			part.append("%s %d%%" % [nm, roundi(v * 100.0)])
		else:
			none.append(nm)
	var s := "полностью — " + ", ".join(PackedStringArray(full))
	if not part.is_empty():
		s += "; частично — " + ", ".join(PackedStringArray(part))
	if not none.is_empty():
		s += "; не держит — " + ", ".join(PackedStringArray(none))
	return s + ". Антимагию, удары титанов и катаклизмы не держит ни одна стадия."

func _resist_table() -> void:
	_list.add_child(UITheme.wrap_label("Какую долю удара барьер может поймать (остальное идёт в броню и здоровье). Из пойманного он поглощает долю своей стадии, остаток проходит.", 16, UITheme.TEXT_DIM))
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 6)
	_list.add_child(grid)
	grid.add_child(UITheme.label("Тип урона", 15, UITheme.GOLD, "bold"))
	for r in ["I", "II", "III", "IV", "V"]:
		grid.add_child(UITheme.label(r, 15, UITheme.GOLD, "bold"))
	for c in DBWards.CLASSES:
		grid.add_child(UITheme.label(str(DBWards.CLASS_NAMES[c]), 15, UITheme.TEXT))
		for i in 5:
			var v: float = float(DBWards.COVER[c][i])
			grid.add_child(UITheme.label("%d%%" % roundi(v * 100.0), 15, UITheme.GOOD if v >= 0.99 else (UITheme.ACCENT if v > 0.0 else UITheme.BAD)))
	_list.add_child(UITheme.wrap_label("Не блокируются никогда: антимагия (снимает барьер), удары титанов, божественные кары, катаклизмы. Спецбоеприпасы, плазма и тёмная магия изнашивают барьер быстрее.", 15, UITheme.TEXT_DIM))

func _sources(d: CharData) -> void:
	var lines := [
		["Наставники", "Архимаги школ в городах: основы школы, тренировка раз в день (2 игровых часа, мастерство), знание «Зеркальной завесы» с мастерства 6, испытание магии защиты с мастерства 12."],
		["Трактаты", "«Основы защитной магии» — у некоторых торговцев и в сундуках; «Зеркальная завеса» — редкая находка."],
		["Практика", "Каждое поглощённое попадание и каждый поднятый барьер дают мастерство. Долгая практика (мастерство 12) сама открывает «Зеркальную завесу»."],
		["Древние барьеры", "В безопасной или тайной комнате подземелий Зверей. С мастерства 10 древний барьер учит «Астральной броне»."],
		["Испытания", "Испытание магии защиты: продержаться под огнём стрелков-испытателей, поймав барьерами нужный урон. Легендарное испытание у древнего барьера: мастерство 20 и фокус."],
		["Артефакт-фокус", "«Фокус Небесного отражателя» — иногда у хранителя глубин (босса подземелья)."],
	]
	for l in lines:
		_list.add_child(UITheme.label(str(l[0]), 18, UITheme.GOLD, "bold"))
		_list.add_child(UITheme.wrap_label(str(l[1]), 16, UITheme.TEXT))
	var got: Array = []
	for k in ["ward_mirror", "ward_astral", "ward_celestial"]:
		got.append("%s %s" % ["✓" if d.knowledge.has(k) else "✗", {"ward_mirror": "Зеркальная завеса", "ward_astral": "Астральная броня", "ward_celestial": "Небесный отражатель"}[k]])
	_list.add_child(UITheme.wrap_label("Знания: " + ", ".join(PackedStringArray(got)) + " · фокус: " + ("есть" if d.inv.count("ward_focus") > 0 else "нет"), 16, UITheme.ACCENT))

# ------------------------------------------------------------------ actions
func _learn(d: CharData, id: String) -> void:
	var why := DBWards.block_learn(d, id)
	if why != "":
		show_toast(why, UITheme.BAD)
		return
	if d.learn_ability(id):
		Audio.play_sfx("mastery_up")
		show_toast("Изучено: %s" % DBWards.get_w(id).name, UITheme.GOOD)
	refresh()

## Put a learnt stage on the prepared panel: the first empty cell of the
## current set (or the last one), out of combat only.
func _to_panel(d: CharData, id: String) -> void:
	var a = _hero()
	if a == null:
		return
	if a.combat_t < 5.0:
		show_toast("Набор меняют только вне боя", UITheme.BAD)
		return
	var cat: String = a.mastery_cat()
	var page := d.ab_page if d.ab_page != CharData.ARTS_PAGE else 0
	var arr: Array = d.page_slots(cat, page) if page == 1 else d.slots_for(cat)
	if id in arr:
		show_toast("Уже на панели", UITheme.ACCENT)
		return
	var idx := -1
	for i in d.slot_count():
		if arr[i] == "" or DBWards.has(str(arr[i])):
			idx = i
			break
	if idx < 0:
		idx = d.slot_count() - 1
	var why := d.set_slot(cat, page, idx, id)
	if why != "":
		show_toast(why, UITheme.BAD)
		return
	show_toast("На панели: ячейка %d" % (idx + 1), UITheme.GOOD)
	UITheme.click()
	refresh()
