extends UIScreen
## «Моя группировка»: membership card — rank and reputation, what the next
## promotion needs (reputation, faction quests, deed), unlocked privileges,
## the organization's active quests, and the actions the rank allows
## (call the squad, veteran gear, vendor, leave). Without membership it
## lists the era's organizations and arranges a meeting with a representative.

var _box: VBoxContainer

func build() -> void:
	make_frame("Моя группировка")
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 10)
	content.add_child(UITheme.scroll(_box))
	refresh()

func _fo():
	return world_sys("faction_ops")

func refresh() -> void:
	clear(_box)
	var fs = Game.world.factions if Game.world and Game.world.get("factions") else null
	var fo = _fo()
	if fs == null or fo == null:
		_box.add_child(UITheme.wrap_label("Сведения о группировке доступны в игровом мире.", 18, UITheme.TEXT_DIM))
		return
	var fid: String = fs.member_of()
	if fid == "":
		_not_member(fs, fo)
	else:
		_member(fs, fo, fid)
	_territory()

## Held control points (limit 2 + rank) — each can be given up to free a slot.
func _territory() -> void:
	var tr = world_sys("territory")
	if tr == null:
		return
	var hs: Array = tr.held()
	var p := UITheme.panel(Color(0.05, 0.06, 0.05, 0.92), Color(0.35, 0.7, 0.4), 10, 12)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	p.add_child(vb)
	var st: Dictionary = tr.d.get("stats", {})
	vb.add_child(UITheme.label("Удерживаемые точки: %d/%d" % [hs.size(), tr.limit()], 20, Color(0.6, 1.0, 0.65)))
	vb.add_child(UITheme.label("Захвачено %d · удержано при атаках %d · потеряно %d" % [int(st.get("captured", 0)), int(st.get("defended", 0)), int(st.get("lost", 0))], 15, UITheme.TEXT_DIM))
	if hs.is_empty():
		vb.add_child(UITheme.wrap_label("Нет точек. Захват: победите защитников, встаньте в круг, затем удержите точку против контратаки.", 15, UITheme.TEXT_DIM))
	for pid in hs:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var h: Dictionary = tr.d.held.get(pid, {})
		var l := UITheme.label("%s · следующая атака ≈ через %d мин" % [tr.point_name(pid), int(float(h.get("retake_t", 0.0)) / 60.0) + 1], 16, UITheme.TEXT)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		var id: String = pid
		row.add_child(UITheme.button("Оставить", func():
			tr.abandon(id)
			refresh(), 48, 150))
		vb.add_child(row)
	_box.add_child(p)

func _not_member(fs, fo) -> void:
	_box.add_child(UITheme.title_label("Вы не состоите в организации", 26))
	_box.add_child(UITheme.wrap_label("Вступление: поговорите с представителем в городе → пройдите испытание в мире → доложите о выполнении. Представители отмечены на карте.", 17, UITheme.TEXT))
	for fid in fs.list():
		var f: Dictionary = DBEras.faction(fid)
		var p := UITheme.panel(Color(0.06, 0.06, 0.08, 0.92), f.color.darkened(0.4), 10, 12)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		p.add_child(row)
		var vb := VBoxContainer.new()
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(vb)
		vb.add_child(UITheme.label(f.name, 22, f.color.lightened(0.35), "title"))
		var cj: Dictionary = fs.can_join(fid)
		var trial: Dictionary = fo._trial_quest(fid)
		var status := "Репутация %d · испытание: %s" % [int(fs.rep(fid)), "идёт" if not trial.is_empty() else ("пройдено" if fs.st.get(fid, {}).get("trial_done", false) else "не начато")]
		vb.add_child(UITheme.label(status, 16, UITheme.TEXT_DIM))
		if not cj.get("ok", false):
			vb.add_child(UITheme.wrap_label(cj.get("reason", ""), 15, UITheme.BAD))
		var b := UITheme.button("Найти представителя" if trial.is_empty() else "Испытание в журнале", func():
			if trial.is_empty():
				var q: Dictionary = fo.start_trial(fid, null)
				show_toast("Встреча с представителем отмечена на карте" if not q.is_empty() else "Не удалось начать")
			else:
				manager.open("journal")
			refresh(), 54, 230)
		b.disabled = not cj.get("ok", false)
		row.add_child(b)
		_box.add_child(p)
	_box.add_child(UITheme.button("Все группировки эпохи", func(): manager.open("factions"), 54, 300))

func _member(fs, fo, fid: String) -> void:
	var f: Dictionary = DBEras.faction(fid)
	var col: Color = f.color
	var head := UITheme.panel(Color(col.r * 0.1, col.g * 0.1, col.b * 0.1, 0.94), col, 12, 14)
	var hv := VBoxContainer.new()
	head.add_child(hv)
	hv.add_child(UITheme.label(f.name, 28, col.lightened(0.35), "title"))
	var r: int = fs.rank(fid)
	hv.add_child(UITheme.rich("[color=#cccccc]Звание:[/color] [b]%s[/b]   [color=#cccccc]Репутация:[/color] [b]%d[/b]   [color=#cccccc]Заданий выполнено:[/color] %d   [color=#cccccc]Территории:[/color] %d" % [
		fs.rank_name(fid), int(fs.rep(fid)), int(fo.fac(fid).get("quests", 0)), int(fs.territory(fid))]))
	hv.add_child(UITheme.bar(clampf(fs.rep(fid), 0, DBEras.RANK_REP[-1]), DBEras.RANK_REP[-1], col, 10))
	_box.add_child(head)
	# next promotion
	var ps: Dictionary = fo.promo_status(fid)
	var pp := UITheme.panel(Color(0.05, 0.05, 0.07, 0.92), UITheme.GOLD_DIM, 10, 12)
	var pv := VBoxContainer.new()
	pp.add_child(pv)
	if ps.is_empty():
		pv.add_child(UITheme.label("Высшее звание достигнуто", 20, UITheme.GOLD))
	else:
		pv.add_child(UITheme.label("Повышение до «%s»" % ps.rank_name, 20, UITheme.GOLD))
		var t := ""
		for l in ps.lines:
			t += "%s %s\n" % ["[color=#7dff9a]✔[/color]" if l.ok else "[color=#ff8a7a]✘[/color]", l.text]
		t += "[color=#aaaaaa]Открывает: %s[/color]" % FactionOps.RANK_UNLOCKS[clampi(int(ps.rank), 0, 4)]
		pv.add_child(UITheme.rich(t))
		if ps.ok:
			pv.add_child(UITheme.wrap_label("Требования выполнены — доложите представителю, чтобы получить звание.", 16, UITheme.GOOD))
		if fo.can_start_magister(fid):
			pv.add_child(UITheme.wrap_label("Совет ждёт вас на Испытании Магистра — его выдаёт представитель.", 16, UITheme.GOOD))
	_box.add_child(pp)
	# privileges
	var lines: Array = []
	for i in FactionOps.RANK_UNLOCKS.size():
		lines.append(("[color=#7dff9a]✔[/color] " if r >= i else "[color=#777777]·[/color] ") + FactionOps.RANK_UNLOCKS[i])
	_box.add_child(UITheme.rich("[color=#66ffcc]Привилегии[/color]\n" + "\n".join(lines)))
	# faction quests
	var qs: Array = []
	for q in Game.world.quests.active():
		if q.get("faction", "") == fid:
			qs.append(q)
	if qs.is_empty():
		_box.add_child(UITheme.wrap_label("Активных заданий организации нет — их выдаёт представитель.", 16, UITheme.TEXT_DIM))
	else:
		var qt := "[color=#ffd36b]Задания организации[/color]"
		for q in qs:
			var o: Dictionary = Game.world.quests.current_obj(q)
			qt += "\n· [b]%s[/b] — %s%s%s" % [q.title, o.get("text", ""), (" (%d/%d)" % [o.cur, o.need]) if int(o.get("need", 1)) > 1 else "", Game.world.quests.time_text(q)]
		_box.add_child(UITheme.rich(qt))
	var deeds: Dictionary = fo.d.get("deeds", {})
	_box.add_child(UITheme.label("Подвиги: боссов %d · разломов %d · точек захвачено %d · Испытание Магистра %s" % [int(deeds.get("boss", 0)), int(deeds.get("rift", 0)), int(deeds.get("capture", 0)), "пройдено" if deeds.get("magister", false) else "нет"], 15, UITheme.TEXT_DIM))
	# actions
	var grid := GridContainer.new()
	grid.columns = 2
	_box.add_child(grid)
	var sq := UITheme.button(_squad_label(fo), func():
		if fo.call_squad():
			close()
		else:
			refresh(), 56, 300)
	sq.disabled = fo.squad_size() == 0
	grid.add_child(sq)
	var vg := UITheme.button("Снаряжение ветерана", func():
		var it: Dictionary = fo.give_veteran(fid)
		show_toast("Получено: " + ItemDB.display_name(it) if not it.is_empty() else "Недоступно")
		refresh(), 56, 300)
	vg.disabled = r < 2 or fo.fac(fid).get("vet", false)
	grid.add_child(vg)
	grid.add_child(UITheme.button("Торговец организации", func(): fs.open_vendor(fid), 56, 300))
	grid.add_child(UITheme.button("Журнал заданий", func(): manager.open("journal"), 56, 300))
	grid.add_child(UITheme.button("Все группировки", func(): manager.open("factions"), 56, 300))
	grid.add_child(UITheme.button("Покинуть организацию", func(): _confirm_leave(fs), 56, 300))

func _squad_label(fo) -> String:
	var n: int = fo.squad_size()
	if n == 0:
		return "Отряд (со звания командира)"
	if fo.squad_alive() > 0:
		return "Отряд с вами (%d)" % fo.squad_alive()
	var cd := float(fo.d.get("squad_cd", 0.0))
	return "Вызвать отряд (%d)" % n if cd <= 0.0 else "Отряд готов через %d с" % int(cd)

func _confirm_leave(fs) -> void:
	var vb := modal(560)
	vb.add_child(UITheme.title_label("Покинуть организацию?", 26))
	vb.add_child(UITheme.wrap_label("Вы потеряете звание и 50 репутации, отряд уйдёт, задания организации будут провалены. Бывшие соратники могут прислать мстителей.", 18, UITheme.TEXT))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(row)
	row.add_child(UITheme.button("Покинуть", func():
		fs.leave()
		close_modal()
		refresh(), 56, 180))
	row.add_child(UITheme.button("Отмена", close_modal, 56, 160))
