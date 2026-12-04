class_name FactionOps
extends Node
## FACTIONS & RIFTS §2–§4 — life inside an organization, on top of
## FactionSystem (reputation, relations, territory):
##  * representatives stand in towns (every faction of the era in towns and
##    castles, the owner's one in villages) and are marked on the map;
##  * joining = talk to a representative → a real entry trial in the world
##    (duel with a champion, infiltration of a guarded camp, samples from an
##    anomaly zone, a timed purge) → report back → membership;
##  * promotion needs reputation AND completed faction quests AND a deed
##    (a boss or a conquered rift, a captured control point, the Magister
##    trial); ranks unlock real things: veteran gear, a squad of soldiers that
##    follows the hero, the Magister trial, leadership income;
##  * the faction board gives quests with live content: investigation by
##    clues (the culprit is hidden until the clues are found), infiltration
##    with sentries that can spot the hero, a skirmish with a rival faction,
##    an artifact cache revealed by clues, a bounty on a rival officer,
##    holding a position against waves; several have a time limit.
## Live content (NPCs, clue objects, chests) is rebuilt after loading.

static var inst: FactionOps = null

const PROMO := [
	{},
	{"rep": 120, "quests": 1, "deed": ""},
	{"rep": 350, "quests": 3, "deed": "hero"},
	{"rep": 800, "quests": 6, "deed": "capture"},
	{"rep": 1600, "quests": 10, "deed": "magister"},
]
const DEED_TEXT := {"hero": "победить босса, покорить разлом или пройти испытание арбитра", "capture": "захватить контрольную точку для организации", "magister": "пройти Испытание Магистра"}
const RANK_UNLOCKS := ["Задания и торговец организации", "+5% к урону и броне", "Снаряжение ветерана (подарок и редкие товары), скидка 15%",
	"Командир: вызов отряда из 3 соратников", "Магистр: отряд из 5 соратников, доход с территорий, управление"]
const SQUAD_CD := 420.0
const SQUAD_TIME := 210.0
const TOWN_TYPES := ["city", "town", "port", "castle", "fort"]
const BOARD_TYPES := ["investigation", "infiltration", "conflict", "artifact", "bounty", "hold"]
const TYPE_NAMES := {"investigation": "расследование", "infiltration": "проникновение", "conflict": "конфликт группировок",
	"artifact": "поиск артефакта", "bounty": "охота за головой", "hold": "оборона", "trial": "испытание", "magister": "испытание магистра", "meet": "встреча"}

var world
var d := {}
var squad: Array = []
var squad_t := 0.0
var live := {}            # quest id -> {actors, objs, chest, alarm, wave, ...}
var _t := 0.0
var _rep_said := {}

func setup(w) -> void:
	world = w
	inst = self
	if Game.mode != "world":
		return
	if not Game.world_state.has("faction_ops"):
		Game.world_state["faction_ops"] = {}
	d = Game.world_state.faction_ops
	if not d.has("fac"):
		d["fac"] = {}
	if not d.has("deeds"):
		d["deeds"] = {"boss": 0, "rift": 0, "capture": 0, "magister": false}
	d["squad_cd"] = float(d.get("squad_cd", 0.0))
	# migration: a member of an older save keeps the rank reputation gave him,
	# and earlier faction quests count towards promotion
	var fs = world.factions
	for fid in fs.list():
		if not d.fac.has(fid):
			var f := fac(fid)
			f["promoted"] = DBEras.rank_for_rep(fs.rep(fid)) if fs.member_of() == fid else 0
			var n := 0
			for q in world.quests.completed():
				if q.get("faction", "") == fid and q.get("state", "") == "done" and not q.has("faction_trial"):
					n += 1
			f["quests"] = n
	Events.actor_killed.connect(_on_killed)
	Events.point_captured.connect(_on_captured)
	Events.chronicle.connect(_on_chronicle)
	Events.quest_completed.connect(_on_quest_completed)
	# towns populated before this subsystem was set up get their representatives now
	for sid in world.settlement_npcs.keys():
		var s = world._settlement(sid)
		if s != null:
			world.settlement_npcs[sid].append_array(spawn_reps(s))

func save_state() -> void:
	if Game.mode == "world":
		Game.world_state.faction_ops = d

func fac(fid: String) -> Dictionary:
	if not d.has("fac"):
		d["fac"] = {}
	if not d.fac.has(fid):
		d.fac[fid] = {"promoted": 0, "quests": 0, "vet": false, "board": [], "board_day": -1}
	return d.fac[fid]

func promoted(fid: String) -> int:
	return int(fac(fid).get("promoted", 0))

func pl():
	return world.player

func lvl() -> int:
	return world.player.level if world.player else 1

func gold_k() -> int:
	return 30 * (Profile.current_era + 1)

# ================================================================ representatives
func spawn_reps(s: Dictionary) -> Array:
	var out: Array = []
	if Game.mode != "world" or world.factions == null:
		return out
	var fids: Array = []
	var owner_f: String = world.factions.settlement_owner(s.id)
	if str(s.get("type", "")) in TOWN_TYPES:
		fids = world.factions.list().duplicate()
	elif owner_f != "":
		fids = [owner_f]
	var c := Vector3(s.pos.x, 0, s.pos.y)
	var base_a := float(hash(s.id) % 628) / 100.0
	for i in fids.size():
		var fid: String = fids[i]
		var f: Dictionary = DBEras.faction(fid)
		var a := base_a + TAU * i / maxf(1.0, float(fids.size()))
		var p := c + Vector3(cos(a), 0, sin(a)) * 8.0
		p.y = world.ground_height(p)
		var n = world.spawner.spawn_villager({"id": s.id, "owner": fid}, p, "villager")
		if n == null:
			continue
		n.set_meta("faction_rep", fid)
		n.set_meta("talk_cb", rep_dialog)
		n.home = p
		if n.has_meta("job"):
			n.remove_meta("job")
		n.display_name = "%s · %s" % [n.display_name, f.get("name", fid)]
		world.spawner.name_tag(n, f.get("color", Color.WHITE))
		out.append(n)
	return out

func reps_near(p: Vector3, r: float) -> Array:
	var out: Array = []
	for a in Game.actors_near(p, r):
		if is_instance_valid(a) and not a.is_dead and a.has_meta("faction_rep"):
			out.append(a)
	return out

## Where to meet a representative of fid: the nearest town (or the faction's own village).
func rep_site(fid: String, from: Vector3) -> Dictionary:
	var best := {}
	var bd := INF
	if world.gen == null:
		return best
	for s in world.gen.settlements:
		var ok: bool = str(s.type) in TOWN_TYPES or world.factions.settlement_owner(s.id) == fid
		if not ok:
			continue
		var dd: float = Vector2(from.x, from.z).distance_to(s.pos)
		if dd < bd:
			bd = dd
			best = s
	return best

func markers() -> Array:
	var out: Array = []
	var seen := {}
	if world.player == null:
		return out
	for sid in world.settlement_npcs:
		for n in world.settlement_npcs[sid]:
			if is_instance_valid(n) and not n.is_dead and n.has_meta("faction_rep"):
				var fid: String = str(n.get_meta("faction_rep"))
				var key: String = str(sid) + fid
				if seen.has(key):
					continue
				seen[key] = true
				out.append({"pos": Vector2(n.global_position.x, n.global_position.z), "kind": "faction_rep",
					"name": "Представитель: " + DBEras.faction(fid).get("name", fid), "color": DBEras.faction(fid).get("color", Color.WHITE)})
	return out

# ================================================================ dialogs
func rep_dialog(n) -> void:
	var fid: String = str(n.get_meta("faction_rep", ""))
	var fs = world.factions
	var f: Dictionary = DBEras.faction(fid)
	var mine: bool = fs.member_of() == fid
	var opts: Array = []
	var text := ""
	# a meeting arranged from the factions screen counts as soon as we talk
	for q in world.quests.active().duplicate():
		if q.get("faction", "") == fid and world.quests.current_obj(q).get("kind", "") == "talk_rep":
			world.quests.advance(q, "talk_rep")
			_build_live(q)
	var rq := _report_quest(fid)
	if not rq.is_empty():
		opts.append({"text": "Доложить: " + rq.title, "cb": func(): report(fid, rq)})
	if not mine:
		if fs.rep(fid) <= -30.0:
			text = "«%s не забывает обид. Вам здесь не рады»." % f.name
			var price := amends_price()
			opts.append({"text": "Загладить вину (%d %s)" % [price, DBEras.era(Profile.current_era).currency], "cb": func(): make_amends(fid)})
		else:
			text = "«%s». %s\n\nЧтобы вступить, нужно пройти испытание организации." % [f.name, f.get("desc", "")]
			var tq := _trial_quest(fid)
			if not tq.is_empty():
				var o: Dictionary = world.quests.current_obj(tq)
				text += "\n\n[color=#ffd36b]Ваше испытание:[/color] %s%s" % [o.get("text", ""), (" (%d/%d)" % [o.cur, o.need]) if int(o.get("need", 1)) > 1 else ""]
			elif fs.st.get(fid, {}).get("trial_done", false):
				opts.append({"text": "Вернуться в ряды «%s»" % f.name, "cb": func(): fs.complete_trial(fid)})
			else:
				opts.append({"text": "Хочу вступить", "cb": func(): offer_trial(n, fid), "close": false})
		opts.append({"text": "Расскажите об организации", "cb": func(): _about(n, fid), "close": false})
	else:
		var r: int = fs.rank(fid)
		text = "«Рады видеть, %s %s». Репутация: %d, заданий выполнено: %d." % [fs.rank_name(fid).to_lower(), Profile.char.name, int(fs.rep(fid)), int(fac(fid).quests)]
		var board_n := board(fid).size()
		opts.append({"text": "Задания организации (%d)" % board_n, "cb": func(): _board_dialog(n, fid), "close": false})
		var ps := promo_status(fid)
		if ps.get("ok", false):
			opts.append({"text": "Просить о повышении: «%s»" % ps.rank_name, "cb": func(): promote(fid)})
		elif not ps.is_empty():
			opts.append({"text": "Что нужно для повышения?", "cb": func(): _promo_info(n, fid), "close": false})
		if can_start_magister(fid):
			opts.append({"text": "Испытание Магистра", "cb": func(): start_magister(fid, n.global_position)})
		if r >= 2 and not fac(fid).get("vet", false):
			opts.append({"text": "Получить снаряжение ветерана", "cb": func(): give_veteran(fid)})
		if r >= 3:
			opts.append({"text": "Вызвать отряд соратников", "cb": func(): call_squad()})
		opts.append({"text": "Покинуть организацию", "cb": func(): _confirm_leave(n, fid), "close": false})
	opts.append({"text": "Торговец организации", "cb": func(): fs.open_vendor(fid)})
	opts.append({"text": "Уйти", "cb": func(): pass})
	world.ui.open("dialog", {"title": n.display_name, "text": text, "portrait_color": f.get("color", Color.WHITE), "options": opts})

func _about(n, fid: String) -> void:
	var f: Dictionary = DBEras.faction(fid)
	var lines: Array = []
	var ranks: Array = f.get("ranks", DBEras.FACTION_RANKS)
	for i in ranks.size():
		var req := ""
		if i > 0:
			var p: Dictionary = PROMO[i]
			req = " — репутация %d, заданий %d%s" % [p.rep, p.quests, (", " + DEED_TEXT[p.deed]) if p.deed != "" else ""]
		lines.append("· [b]%s[/b]%s\n   %s" % [ranks[i], req, RANK_UNLOCKS[i]])
	var en: Array = []
	for e in f.get("enemies", []):
		en.append(DBEras.faction(e).get("name", e))
	var t := "%s\n\n[color=#ffd36b]Звания и привилегии:[/color]\n%s%s" % [f.get("desc", ""), "\n".join(lines), ("\n\n[color=#ff8a7a]Враги:[/color] " + ", ".join(en)) if not en.is_empty() else ""]
	world.ui.open("dialog", {"title": f.name, "text": t, "portrait_color": f.color, "options": [{"text": "Назад", "cb": func(): rep_dialog(n)}]})

func offer_trial(n, fid: String) -> void:
	var f: Dictionary = DBEras.faction(fid)
	var why: Dictionary = world.factions.can_join(fid)
	var t := "«%s»\n\n%s%s" % [trial_brief(fid), trial_text(fid), ("\n\n[color=#ff9a6b]%s[/color]" % why.reason) if why.get("reason", "") != "" else ""]
	world.ui.open("dialog", {"title": "Испытание: " + f.name, "text": t, "portrait_color": f.color, "options": [
		{"text": "Принять испытание", "cb": func(): start_trial(fid, n.global_position), "disabled": not why.get("ok", false)},
		{"text": "Не сейчас", "cb": func(): rep_dialog(n)}]})

func trial_kind(fid: String) -> String:
	match str(DBEras.faction(fid).get("style", "guard")):
		"knight", "guard": return "duel"
		"rogue": return "infiltration"
		"mage": return "samples"
	return "purge"

func trial_brief(fid: String) -> String:
	match trial_kind(fid):
		"duel": return "Наш боец ждёт вас за городом. Покажите, чего стоите, — до первой крови, не до смерти"
		"infiltration": return "В лагере за городом лежит печать, которая нам нужна. Возьмите её так, чтобы вас не заметили"
		"samples": return "Рядом открылась аномалия. Принесите три образца — и не дайте тварям себя сожрать"
	return "Очистите округу от врагов. У вас мало времени"

func trial_text(fid: String) -> String:
	match trial_kind(fid):
		"duel": return "Поединок с чемпионом организации. Если он сдастся — испытание пройдено. Убийство чемпиона организация не простит (−15 репутации)."
		"infiltration": return "Проберитесь в охраняемый лагерь, заберите печать и уйдите на 70 м. Часовые видят перед собой (ночью хуже) и замечают вплотную. Если поднимут тревогу — испытание провалено."
		"samples": return "Соберите 3 образца в зоне аномалии (точное место не отмечено — ищите в круге на карте), затем вернитесь."
	return "Победите %d врагов за 6 минут." % (6 + Profile.current_era)

# ================================================================ trials
func start_trial(fid: String, rep_pos) -> Dictionary:
	var q0 := _trial_quest(fid)
	if not q0.is_empty():
		Events.notify.emit("Испытание уже начато: " + q0.title, Color(1, 0.85, 0.4))
		return q0
	var f: Dictionary = DBEras.faction(fid)
	var objs: Array = []
	var site_pos: Vector3
	if rep_pos == null:
		# started from the factions screen: first meet a representative
		var s := rep_site(fid, pl().global_position)
		if s.is_empty():
			site_pos = pl().global_position
		else:
			site_pos = Vector3(s.pos.x, 0, s.pos.y)
			objs.append(world.quests._obj("talk_rep", "Поговорить с представителем «%s» в %s" % [f.name, s.name], 1, {"pos": [s.pos.x, s.pos.y]}))
	else:
		site_pos = rep_pos
	var spot := _spot(site_pos, 70.0, 120.0)
	var kind := trial_kind(fid)
	var extra := {"faction": fid, "faction_trial": fid, "abandonable": true, "fo": kind, "spot": [spot.x, spot.z], "rep_pos": [site_pos.x, site_pos.z]}
	match kind:
		"duel":
			objs.append(world.quests._obj("duel", "Победить чемпиона организации в поединке", 1, {"pos": [spot.x, spot.z]}))
		"infiltration":
			objs.append(world.quests._obj("steal", "Незаметно забрать печать из лагеря", 1, {"pos": [spot.x, spot.z]}))
			objs.append(world.quests._obj("escape", "Уйти от лагеря на 70 м", 1, {"pos": [site_pos.x, site_pos.z]}))
		"samples":
			objs.append(world.quests._obj("clue", "Собрать образцы аномалии", 3, {"area": [spot.x, spot.z, 26.0]}))
		_:
			objs.append(world.quests._obj("kill_team", "Победить врагов округи", 6 + Profile.current_era, {"team": ["bandit", "monster"]}))
			extra["time_left"] = 360.0
	objs.append(world.quests._obj("report", "Доложить представителю «%s»" % f.name, 1, {"pos": [site_pos.x, site_pos.z], "faction": fid}))
	var q: Dictionary = world.quests._q("trial", "Испытание: %s" % f.name, trial_brief(fid) + ". " + trial_text(fid), objs,
		{"gold": gold_k() * 2, "xp": 150 + lvl() * 10, "rep": {fid: 20}}, extra)
	_accept_tracked(q)
	_build_live(q)
	return q

func _accept_tracked(q: Dictionary) -> void:
	world.quests.accept(q)
	if q in world.quests.active():
		world.quests.track(q.id)

func _trial_quest(fid: String) -> Dictionary:
	for q in world.quests.active():
		if q.get("faction_trial", "") == fid:
			return q
	return {}

## A quest of this faction whose current objective is «report to the representative».
func _report_quest(fid: String) -> Dictionary:
	for q in world.quests.active():
		if q.get("faction", "") == fid and world.quests.current_obj(q).get("kind", "") == "report":
			return q
	return {}

func report(_fid: String, q: Dictionary) -> void:
	world.quests.advance(q, "report")
	_clear_live(q.id)

func amends_price() -> int:
	return 120 * (Profile.current_era + 1)

func make_amends(fid: String) -> void:
	var price := amends_price()
	if pl().data.gold < price:
		Events.notify.emit("Не хватает денег, чтобы загладить вину", Color(1, 0.5, 0.4))
		return
	pl().data.gold -= price
	world.factions.add_rep(fid, 20.0, "выплата за обиды")

func _confirm_leave(n, fid: String) -> void:
	world.ui.open("dialog", {"title": "Покинуть «%s»?" % DBEras.faction(fid).name,
		"text": "Вы потеряете звание и 50 репутации, отряд уйдёт, задания организации будут провалены. Бывшие соратники могут прислать мстителей.",
		"options": [{"text": "Покинуть", "cb": func(): world.factions.leave()}, {"text": "Остаться", "cb": func(): rep_dialog(n)}]})

# ================================================================ membership hooks
func on_joined(fid: String) -> void:
	var f := fac(fid)
	f["promoted"] = 0
	_refresh_board(fid, true)

func on_left(fid: String) -> void:
	dismiss_squad("Отряд покинул вас вместе со званием.")
	fac(fid)["promoted"] = 0
	for q in world.quests.active().duplicate():
		if q.get("faction", "") == fid and not q.has("faction_trial"):
			world.quests._fail(q, "Вы покинули организацию.")

func on_rep_gained(fid: String) -> void:
	var ps := promo_status(fid)
	var key := "%s_%d" % [fid, int(ps.get("rank", 0))]
	if ps.get("rep_ok", false) and not _rep_said.has(key):
		_rep_said[key] = true
		Events.notify.emit("«%s»: репутации хватает для звания «%s»%s." % [DBEras.faction(fid).name, ps.get("rank_name", ""),
			" — доложите представителю" if ps.get("ok", false) else ", осталось: " + ps.get("missing", "")], DBEras.faction(fid).color)

func on_quest_failed(q: Dictionary) -> void:
	_clear_live(q.get("id", ""))
	var fid: String = q.get("faction", "")
	if fid != "" and q.has("fo") and not q.has("faction_trial") and world.factions.member_of() == fid:
		world.factions.add_rep(fid, -10.0, "проваленное задание")

func _on_quest_completed(q: Dictionary) -> void:
	_clear_live(q.get("id", ""))
	var fid: String = q.get("faction", "")
	if fid == "" or q.has("faction_trial"):
		return
	if q.get("fo", "") == "magister":
		d.deeds.magister = true
	if world.factions.member_of() == fid:
		fac(fid).quests = int(fac(fid).get("quests", 0)) + 1
		on_rep_gained(fid)

# ================================================================ promotion
func deed_ok(deed: String) -> bool:
	match deed:
		"": return true
		"hero": return int(d.deeds.get("boss", 0)) + int(d.deeds.get("rift", 0)) + int(d.deeds.get("trial", 0)) > 0
		"capture": return int(d.deeds.get("capture", 0)) > 0
		"magister": return bool(d.deeds.get("magister", false))
	return false

## {rank, rank_name, ok, rep_ok, lines:[{text, ok}], missing} for the next rank ({} at the top).
func promo_status(fid: String) -> Dictionary:
	var fs = world.factions
	if fs.member_of() != fid:
		return {}
	var nxt := promoted(fid) + 1
	if nxt >= PROMO.size():
		return {}
	var p: Dictionary = PROMO[nxt]
	var ranks: Array = DBEras.faction(fid).get("ranks", DBEras.FACTION_RANKS)
	var rep_ok: bool = fs.rep(fid) >= float(p.rep)
	var q_ok: bool = int(fac(fid).get("quests", 0)) >= int(p.quests)
	var dd_ok := deed_ok(p.deed)
	var lines := [{"text": "Репутация %d / %d" % [int(fs.rep(fid)), p.rep], "ok": rep_ok},
		{"text": "Задания организации %d / %d" % [int(fac(fid).get("quests", 0)), p.quests], "ok": q_ok}]
	if p.deed != "":
		lines.append({"text": "Подвиг: " + DEED_TEXT[p.deed], "ok": dd_ok})
	var miss: Array = []
	for l in lines:
		if not l.ok:
			miss.append(l.text)
	return {"rank": nxt, "rank_name": ranks[clampi(nxt, 0, ranks.size() - 1)], "ok": rep_ok and q_ok and dd_ok, "rep_ok": rep_ok, "lines": lines, "missing": "; ".join(miss)}

func promote(fid: String) -> bool:
	var ps := promo_status(fid)
	if not ps.get("ok", false):
		Events.notify.emit("Для повышения не хватает: " + ps.get("missing", "—"), Color(1, 0.6, 0.4))
		return false
	fac(fid).promoted = int(ps.rank)
	world.factions.rank_up_effects(fid)
	match int(ps.rank):
		2:
			give_veteran(fid)
		3:
			Events.notify.emit("Звание командира: теперь вы можете вызывать отряд (кнопка «Отряд» в «Моя группировка»).", DBEras.faction(fid).color)
		4:
			Events.notify.emit("Вы — магистр «%s»: отряд из 5 бойцов и доход с территорий." % DBEras.faction(fid).name, DBEras.faction(fid).color)
	return true

func _promo_info(n, fid: String) -> void:
	var ps := promo_status(fid)
	var t := "[b]Следующее звание: %s[/b]\n" % ps.get("rank_name", "")
	for l in ps.get("lines", []):
		t += "\n%s %s" % ["[color=#7dff9a]✔[/color]" if l.ok else "[color=#ff8a7a]✘[/color]", l.text]
	t += "\n\n[color=#cccccc]Открывает:[/color] " + RANK_UNLOCKS[clampi(int(ps.get("rank", 1)), 0, RANK_UNLOCKS.size() - 1)]
	world.ui.open("dialog", {"title": "Повышение", "text": t, "options": [{"text": "Назад", "cb": func(): rep_dialog(n)}]})

func give_veteran(fid: String) -> Dictionary:
	if fac(fid).get("vet", false) or world.factions.rank(fid) < 2:
		return {}
	var gear: Array = []
	for b in DBEras.faction(fid).get("vendor", []):
		if ItemDB.base(b).get("slot", "") in ItemDB.SLOTS:
			gear.append(b)
	if gear.is_empty():
		return {}
	var it := ItemDB.create(gear[randi() % gear.size()], 3, lvl(), null, false)
	it["vet_of"] = fid
	if not pl().data.inv.add(it):
		world.loot.spawn_drop(it, pl().global_position)
	fac(fid).vet = true
	Events.banner.emit("Снаряжение ветерана", ItemDB.display_name(it), ItemDB.rarity_color(it))
	return it

# ================================================================ squad
func squad_size() -> int:
	var fs = world.factions
	var m: String = fs.member_of()
	if m == "":
		return 0
	var r: int = fs.rank(m)
	return 5 if r >= 4 else (3 if r >= 3 else 0)

func squad_alive() -> int:
	var n := 0
	for s in squad:
		if is_instance_valid(s) and not s.is_dead:
			n += 1
	return n

func call_squad() -> bool:
	var fs = world.factions
	var fid: String = fs.member_of()
	var cnt := squad_size()
	if cnt == 0:
		Events.notify.emit("Отряд можно вызывать со звания командира.", Color(1, 0.6, 0.4))
		return false
	if world.dimension != "":
		Events.notify.emit("Отряд не может последовать за вами в другое измерение.", Color(1, 0.6, 0.4))
		return false
	if squad_alive() > 0:
		Events.notify.emit("Отряд уже с вами.", Color(0.9, 0.9, 0.6))
		return false
	if float(d.get("squad_cd", 0.0)) > 0.0:
		Events.notify.emit("Отряд будет готов через %d с." % int(d.squad_cd), Color(1, 0.7, 0.4))
		return false
	squad.clear()
	var p0: Vector3 = pl().global_position
	var back: Vector3 = -pl().facing
	back.y = 0
	back = back.normalized() if back.length() > 0.1 else Vector3(0, 0, 1)
	var units := ["infantry", "archer", "heavy", "infantry", "scout"]
	for i in cnt:
		# soldiers arrive on foot from behind the hero, they do not appear at his side
		var p := p0 + back * (18.0 + i * 1.5) + back.cross(Vector3.UP) * (i - cnt * 0.5) * 2.0
		p.y = world.ground_height(p) + 0.2
		var s = world.spawner.spawn_soldier(fid, units[i % units.size()], p, lvl())
		if s == null:
			continue
		s.team = "player"
		s.owner_actor = pl()
		s.squad = {"faction": fid, "order": "follow", "pos": p0}
		s.set_meta("fo_squad", true)
		squad.append(s)
	squad_t = SQUAD_TIME
	d.squad_cd = SQUAD_CD
	Events.banner.emit("Отряд вызван", "%d бойцов «%s» спешат к вам" % [squad.size(), DBEras.faction(fid).name], DBEras.faction(fid).color)
	Audio.play_sfx("ui_open")
	return true

func dismiss_squad(msg: String = "") -> void:
	var had := squad_alive() > 0
	for s in squad:
		if is_instance_valid(s) and not s.is_dead:
			s.queue_free()
	squad.clear()
	squad_t = 0.0
	if had and msg != "":
		Events.notify.emit(msg, Color(0.8, 0.9, 1.0))

func _tick_squad(delta: float) -> void:
	if float(d.get("squad_cd", 0.0)) > 0.0:
		d.squad_cd = maxf(0.0, float(d.squad_cd) - delta)
	if squad.is_empty():
		return
	squad_t -= delta
	if squad_t <= 0.0 or world.dimension != "" or world.factions.member_of() == "":
		dismiss_squad("Отряд вернулся в расположение.")
		return
	var p0: Vector3 = pl().global_position
	var i := 0
	for s in squad:
		if is_instance_valid(s) and not s.is_dead:
			var a := TAU * i / maxf(1.0, float(squad.size())) + 2.4
			s.squad.pos = p0 + Vector3(cos(a), 0, sin(a)) * 3.5
			i += 1

# ================================================================ quest board
func board(fid: String) -> Array:
	_refresh_board(fid, false)
	return fac(fid).board

func _refresh_board(fid: String, force: bool) -> void:
	var f := fac(fid)
	if not force and int(f.get("board_day", -1)) == Game.day() and not f.board.is_empty():
		return
	f.board_day = Game.day()
	var types := BOARD_TYPES.duplicate()
	types.shuffle()
	var out: Array = []
	for t in types.slice(0, 3):
		var q := make_quest(fid, t, null)
		if not q.is_empty():
			out.append(q)
	f.board = out

func _board_dialog(n, fid: String) -> void:
	var opts: Array = []
	for q in board(fid):
		opts.append({"text": "%s — %s" % [q.title, q.reward_text], "cb": func(): accept_board(fid, q, n.global_position)})
	opts.append({"text": "Назад", "cb": func(): rep_dialog(n)})
	var lines: Array = []
	for q in board(fid):
		lines.append("[b]%s[/b] (%s)%s\n%s" % [q.title, TYPE_NAMES.get(q.fo, q.fo), world.quests.time_text(q), q.desc])
	world.ui.open("dialog", {"title": "Задания: " + DBEras.faction(fid).name, "text": "\n\n".join(lines) if not lines.is_empty() else "«Сейчас поручений нет»." , "options": opts})

func accept_board(fid: String, q: Dictionary, rep_pos: Vector3) -> void:
	if world.quests.active().size() >= 8:
		Events.notify.emit("Слишком много активных заданий", Color(1, 0.5, 0.4))
		return
	fac(fid).board.erase(q)
	# the report goes to the representative who gave the job
	for o in q.objectives:
		if o.kind == "report":
			o.pos = [rep_pos.x, rep_pos.z]
	_accept_tracked(q)
	_build_live(q)

## Rival faction for conflicts / bounties ("" if the faction has no enemies).
func rival_of(fid: String) -> String:
	var fs = world.factions
	var cands: Array = []
	for o in fs.list():
		if o != fid and (fs.at_war(fid, o) or o in DBEras.faction(fid).get("enemies", [])):
			cands.append(o)
	return cands[randi() % cands.size()] if not cands.is_empty() else ""

func make_quest(fid: String, t: String, at) -> Dictionary:
	var f: Dictionary = DBEras.faction(fid)
	var from: Vector3 = at if at != null else (pl().global_position if pl() else Vector3.ZERO)
	var spot := _spot(from, 90.0, 180.0)
	var rival := rival_of(fid)
	var rn: String = DBEras.faction(rival).get("name", "разбойники") if rival != "" else "разбойники"
	var g := gold_k()
	var L := lvl()
	var rep_obj: Dictionary = world.quests._obj("report", "Доложить представителю «%s»" % f.name, 1, {"pos": [from.x, from.z], "faction": fid})
	var base := {"faction": fid, "fo": t, "spot": [spot.x, spot.z], "abandonable": true}
	var objs: Array = []
	var title := ""
	var desc := ""
	var reward := {"gold": g * 3, "xp": 180 + L * 18}
	match t:
		"investigation":
			title = "Расследование: пропавший груз"
			desc = "Со склада «%s» исчез груз. Найдите улики в округе (место отмечено кругом), вычислите виновного и разберитесь с ним." % f.name
			objs = [world.quests._obj("clue", "Найти улики", 3, {"area": [spot.x, spot.z, 28.0]}),
				world.quests._obj("kill_target", "Виновный ещё не известен — сначала улики", 1, {"hidden": true}), rep_obj]
			reward.item = "elite"
		"infiltration":
			title = "Проникновение: тайные бумаги"
			desc = "В охраняемом лагере (%s) хранятся бумаги, которые нужны «%s». Заберите их незаметно и уйдите. Если поднимут тревогу — задание провалено." % [rn, f.name]
			objs = [world.quests._obj("steal", "Незаметно забрать бумаги", 1, {"pos": [spot.x, spot.z]}),
				world.quests._obj("escape", "Уйти от лагеря на 70 м", 1, {"pos": [from.x, from.z]}), rep_obj]
			base["time_left"] = 600.0
			reward.gold = g * 4
			reward.item = "chest"
		"conflict":
			title = "Стычка: %s" % rn
			desc = "Отряд «%s» занял позицию у дороги. Наши бойцы уже там — помогите им и победите командира." % rn
			objs = [world.quests._obj("kill_target", "Победить командира отряда «%s»" % rn, 1, {"pos": [spot.x, spot.z]}), rep_obj]
			base["rival"] = rival
			base["time_left"] = 540.0
			reward.gold = g * 4
			if rival != "":
				reward["rep"] = {rival: -15}
		"artifact":
			title = "Поиск артефакта"
			desc = "Старые записи говорят о тайнике с реликвией. Где-то в круге на карте остались следы — по ним найдите тайник."
			objs = [world.quests._obj("clue", "Найти следы тайника", 3, {"area": [spot.x, spot.z, 30.0]}),
				world.quests._obj("loot_chest", "Тайник ещё не найден — сначала следы", 1, {"hidden": true}), rep_obj]
			reward.item = "elite"
			reward["shards"] = 1
		"bounty":
			var rec := _rival_officer(rival)
			if rec.is_empty():
				title = "Охота за головой: дезертир"
				desc = "Дезертир «%s» продаёт наши тайны. Он прячется за городом." % f.name
				objs = [world.quests._obj("kill_target", "Найти и победить дезертира", 1, {"pos": [spot.x, spot.z]}), rep_obj]
				base["deserter"] = true
			else:
				title = "Охота за головой: %s" % rec.name
				desc = "%s — офицер «%s». Победите его." % [rec.name, rn]
				objs = [world.quests._obj("kill_target", "Победить %s" % rec.name, 1, {"target_id": rec.id}), rep_obj]
				if rival != "":
					reward["rep"] = {rival: -10}
			reward.item = "normal"
		"hold":
			title = "Оборона позиции"
			desc = "Наш дозор у дороги ждёт нападения. Удержите позицию: стойте в круге, пока не отобьёте все волны (выход из круга останавливает отсчёт)."
			objs = [world.quests._obj("hold", "Удержать позицию (секунды в круге)", 75, {"pos": [spot.x, spot.z], "radius": 14.0}), rep_obj]
			base["time_left"] = 420.0
			reward.item = "chest"
		_:
			return {}
	var q: Dictionary = world.quests._q("faction", title, desc, objs, reward, base)
	q.state = "offer"
	return q

func _rival_officer(rival: String) -> Dictionary:
	if rival == "" or world.legends == null:
		return {}
	var cands: Array = []
	for r in world.legends.records():
		if r.get("faction", "") == rival and r.get("alive", true) and not r.get("dead", false):
			cands.append(r)
	return cands[randi() % cands.size()] if not cands.is_empty() else {}

# ================================================================ magister trial
func can_start_magister(fid: String) -> bool:
	if world.factions.member_of() != fid or promoted(fid) != 3 or d.deeds.get("magister", false):
		return false
	for q in world.quests.active():
		if q.get("fo", "") == "magister":
			return false
	return world.factions.rep(fid) >= float(PROMO[4].rep) and int(fac(fid).get("quests", 0)) >= int(PROMO[4].quests)

func start_magister(fid: String, rep_pos: Vector3) -> Dictionary:
	var f: Dictionary = DBEras.faction(fid)
	var spot := _spot(rep_pos, 80.0, 140.0)
	var q: Dictionary = world.quests._q("faction", "Испытание Магистра", "Совет «%s» хочет увидеть вас в деле: выстойте против трёх волн и победите чемпиона врагов." % f.name,
		[world.quests._obj("waves", "Отбить волны врагов", 3, {"pos": [spot.x, spot.z]}),
		world.quests._obj("kill_target", "Победить вражеского чемпиона", 1, {"pos": [spot.x, spot.z]}),
		world.quests._obj("report", "Доложить совету «%s»" % f.name, 1, {"pos": [rep_pos.x, rep_pos.z], "faction": fid})],
		{"gold": gold_k() * 10, "xp": 900 + lvl() * 40, "item": "boss"}, {"faction": fid, "fo": "magister", "spot": [spot.x, spot.z], "abandonable": true})
	_accept_tracked(q)
	_build_live(q)
	return q

# ================================================================ live content
func _spot(from: Vector3, rmin: float, rmax: float) -> Vector3:
	var p: Vector3 = world.director._wild_or_ring(from, rmin, rmax) if world.director else from + Vector3(rmin, 0, 0)
	if world.terrain and world.terrain.has_method("force_load_around"):
		world.terrain.force_load_around(p)
	p.y = world.ground_height(p)
	return p

func _v3(a: Array) -> Vector3:
	var p := Vector3(float(a[0]), 0, float(a[1]))
	p.y = world.ground_height(p)
	return p

func _enemy_ids(team: String) -> Array:
	var era_d: Dictionary = DBEras.era(Profile.current_era)
	var ids: Array = era_d.enemies.filter(func(x): return DBActors.ENEMIES[x].team == team)
	if ids.is_empty():
		ids = era_d.enemies.duplicate()
	return world.spawner.suitable(ids)

func _foe(team: String, p: Vector3, lv: int = -1) -> Actor:
	var ids := _enemy_ids(team)
	if ids.is_empty():
		return null
	var a = world.spawner.spawn_enemy(ids[randi() % ids.size()], p, lv if lv > 0 else lvl())
	if a:
		a.home = p
	return a

func _obj_at(p: Vector3, kind: String, label: String, cb: Callable) -> EventObject:
	var o := EventObject.new()
	o.kind = kind
	o.label = label
	o.on_use = cb
	world.poi_root.add_child(o)
	o.global_position = p + Vector3(0, 0.05, 0)
	return o

func _build_live(q: Dictionary) -> void:
	if q.is_empty() or q.get("state", "") != "active" or not q.has("fo") or live.has(q.id) or Game.mode != "world":
		return
	var cur: Dictionary = world.quests.current_obj(q)
	if cur.get("kind", "") == "talk_rep":
		return          # the trial content waits until we have talked
	var L := {"actors": [], "objs": [], "alarm": false}
	live[q.id] = L
	var spot := _v3(q.spot)
	var qid: String = q.id
	match str(q.fo):
		"duel":
			if not _obj_done(q, "duel"):
				var fid: String = q.faction
				var ch = world.spawner.spawn_soldier(fid, "infantry", spot, lvl() + 1)
				if ch:
					ch.display_name = "Чемпион · " + ch.display_name
					ch.hunting_player = true
					ch.add_aggro(pl(), 900.0)       # a personal duel, whatever the relations
					ch.team = "duel"
					ch.home = spot
					ch.set_meta("fo_champion", qid)
					world.spawner.name_tag(ch, Color(1.0, 0.75, 0.3))
					L.actors.append(ch)
					L["champion"] = ch
					var o: Dictionary = world.quests.current_obj(q)
					if o.get("kind", "") == "duel":
						o["target_id"] = ch.actor_id
		"infiltration":
			if not _obj_done(q, "steal"):
				var rival: String = rival_of(q.faction)
				for i in 3 + mini(2, Profile.current_era / 2):
					var a := TAU * i / 4.0 + randf() * 0.6
					var p := spot + Vector3(cos(a), 0, sin(a)) * randf_range(5.0, 9.0)
					p.y = world.ground_height(p)
					var s: Actor = world.spawner.spawn_soldier(rival, "infantry", p, lvl()) if rival != "" else _foe("bandit", p)
					if s == null:
						continue
					# sentries do not attack on sight — they raise the alarm when they SEE the hero
					s.team = "neutral"
					s.faction_id = ""
					s.home = p
					s.set_meta("fo_sentry", qid)
					s.display_name = "Часовой"
					L.actors.append(s)
				var label := "Забрать печать" if q.has("faction_trial") else "Забрать бумаги"
				L.objs.append(_obj_at(spot, "item", label, func(a): _steal(qid, a)))
		"samples", "investigation", "artifact":
			var o2: Dictionary = world.quests.current_obj(q)
			if o2.get("kind", "") == "clue":
				var area: Array = o2.area
				var c := _v3(area)
				var left: int = int(o2.need) - int(o2.cur)
				var labels := {"samples": "Взять образец аномалии", "investigation": "Осмотреть улику", "artifact": "Изучить следы"}
				for i in left:
					var a2 := randf() * TAU
					var p2 := c + Vector3(cos(a2), 0, sin(a2)) * randf_range(4.0, float(area[2]) * 0.8)
					p2.y = world.ground_height(p2)
					L.objs.append(_obj_at(p2, "clue", labels[str(q.fo)], func(a): _clue(qid, a)))
					if str(q.fo) == "samples" or randf() < 0.5:
						var m := _foe("monster", p2 + Vector3(2.0, 0, 1.0))
						if m:
							L.actors.append(m)
			else:
				_reveal(q)
		"conflict":
			var rival2: String = q.get("rival", "")
			var lv := lvl()
			for i in 3:
				var p3 := spot + Vector3(randf_range(-5, 5), 0, randf_range(-5, 5))
				p3.y = world.ground_height(p3)
				var e: Actor = world.spawner.spawn_soldier(rival2, ["infantry", "archer", "heavy"][i], p3, lv) if rival2 != "" else _foe("bandit", p3)
				if e:
					e.hunting_player = true
					e.add_aggro(pl(), 900.0)
					L.actors.append(e)
			var cp := spot + Vector3(0, 0, -3)
			cp.y = world.ground_height(cp)
			var cmd: Actor = world.spawner.spawn_soldier(rival2, "commander", cp, lv + 2) if rival2 != "" else _foe("bandit", cp, lv + 2)
			if cmd:
				cmd.hunting_player = true
				cmd.add_aggro(pl(), 900.0)
				cmd.display_name = "Командир · " + cmd.display_name
				L.actors.append(cmd)
				var o3: Dictionary = world.quests.current_obj(q)
				if o3.get("kind", "") == "kill_target":
					o3["target_id"] = cmd.actor_id
			# our own soldiers already fight there
			var fid2: String = q.faction
			for i in 2:
				var p4 := spot + Vector3(randf_range(-9, -6), 0, randf_range(-4, 4))
				p4.y = world.ground_height(p4)
				var ally = world.spawner.spawn_soldier(fid2, "infantry", p4, lv)
				if ally:
					ally.squad = {"faction": fid2, "order": "attack", "pos": spot}
					L.actors.append(ally)
		"bounty":
			if q.get("deserter", false):
				var o4: Dictionary = world.quests.current_obj(q)
				if o4.get("kind", "") == "kill_target":
					var dz = world.spawner.spawn_soldier(q.faction, "scout", spot, lvl() + 1)
					if dz:
						dz.team = "bandit"
						dz.faction_id = ""
						dz.display_name = "Дезертир · " + dz.display_name
						dz.home = spot
						world.spawner.name_tag(dz, Color(1.0, 0.45, 0.35))
						L.actors.append(dz)
						o4["target_id"] = dz.actor_id
		"hold":
			L["wave_t"] = 4.0
			L["waves"] = 0
		"magister":
			L["wave"] = 0
			L["wave_t"] = 0.0

func _obj_done(q: Dictionary, kind: String) -> bool:
	for o in q.objectives:
		if o.kind == kind:
			return o.done
	return true

func _clear_live(qid: String) -> void:
	if not live.has(qid):
		return
	var L: Dictionary = live[qid]
	for o in L.get("objs", []):
		if is_instance_valid(o):
			o.queue_free()
	for a in L.get("actors", []):
		# soldiers/creatures of a finished quest go back to their business; only
		# dead ones and quest-only props are removed
		if is_instance_valid(a) and not a.is_dead and (a.has_meta("fo_sentry") or a.has_meta("fo_champion")):
			a.queue_free()
	live.erase(qid)

func _steal(qid: String, _a) -> void:
	var q: Dictionary = world.quests.by_id(qid)
	if q.is_empty() or live.get(qid, {}).get("alarm", false):
		return
	if world.quests.advance(q, "steal"):
		Events.notify.emit("Бумаги у вас. Теперь уходите — тихо.", Color(0.8, 1.0, 0.8))

func _clue(qid: String, _a) -> void:
	var q: Dictionary = world.quests.by_id(qid)
	if q.is_empty():
		return
	var o: Dictionary = world.quests.current_obj(q)
	if o.get("kind", "") != "clue":
		return
	var texts := ["Следы волочения ведут прочь от дороги…", "Обрывок ткани с меткой — кто-то спешил.", "Свежий след сапога и капли смолы."]
	Events.notify.emit(texts[clampi(int(o.cur), 0, 2)] if str(q.fo) != "samples" else "Образец аномалии взят (%d/%d)." % [int(o.cur) + 1, int(o.need)], Color(0.9, 0.9, 0.6))
	world.quests.advance(q, "clue")
	if world.quests.current_obj(q).get("kind", "") != "clue" and q.get("state", "") == "active":
		_reveal(q)

## The clues are found: the hidden target appears on the map.
func _reveal(q: Dictionary) -> void:
	var o: Dictionary = world.quests.current_obj(q)
	if not o.get("hidden", false) and not o.has("revealed"):
		return
	if o.has("revealed") and (o.has("target_id") or o.has("pos")):
		# after loading: rebuild the culprit / cache at the revealed place
		if o.kind == "kill_target" and o.has("target_id"):
			var found := false
			for a in Game.actors:
				if is_instance_valid(a) and a.actor_id == o.target_id:
					found = true
			if found:
				return
		elif o.kind == "loot_chest":
			pass
	var L: Dictionary = live.get(q.id, {"actors": [], "objs": []})
	live[q.id] = L
	var spot := _v3(q.spot)
	var p := _spot(spot, 35.0, 60.0) if not o.has("rpos") else _v3(o.rpos)
	o["rpos"] = [p.x, p.z]
	o.erase("hidden")
	o["revealed"] = true
	if o.kind == "kill_target":
		var c: Actor = _foe("bandit", p, lvl() + 1)
		if c:
			c.display_name = "Виновный · " + c.display_name
			world.spawner.name_tag(c, Color(1.0, 0.5, 0.35))
			o["target_id"] = c.actor_id
			o["text"] = "Победить виновного: " + c.display_name
			L.actors.append(c)
			for i in 2:
				var h := _foe("bandit", p + Vector3(randf_range(-4, 4), 0, randf_range(-4, 4)))
				if h:
					L.actors.append(h)
		Events.notify.emit("Улики указали на виновного — он отмечен на карте.", Color(1.0, 0.85, 0.4))
	elif o.kind == "loot_chest":
		var ch = load("res://scripts/world/chest.gd").new()
		ch.set("tier", "rich")
		ch.set("lvl", lvl())
		world.poi_root.add_child(ch)
		ch.global_position = p
		L["chest"] = ch
		L.objs.append(ch)
		o["pos"] = [p.x, p.z]
		o["text"] = "Открыть найденный тайник"
		Events.notify.emit("Следы сошлись: тайник отмечен на карте.", Color(1.0, 0.85, 0.4))
	Events.quest_updated.emit(q)

# ================================================================ ticking
func _process(delta: float) -> void:
	if Game.mode != "world" or world == null or world.player == null or not is_instance_valid(world.player) or d.is_empty():
		return
	_tick_squad(delta)
	_t += delta
	if _t < 0.25:
		return
	var dt := _t
	_t = 0.0
	for q in world.quests.active().duplicate():
		if not q.has("fo"):
			continue
		if not live.has(q.id):
			_build_live(q)
		if not live.has(q.id):
			continue
		_tick_quest(q, live[q.id], dt)

func _tick_quest(q: Dictionary, L: Dictionary, dt: float) -> void:
	var p: Vector3 = pl().global_position
	var o: Dictionary = world.quests.current_obj(q)
	var kind: String = o.get("kind", "")
	match str(q.fo):
		"duel":
			var ch = L.get("champion")
			if kind == "duel" and ch != null and is_instance_valid(ch) and not ch.is_dead and ch.hp <= ch.max_hp * 0.3:
				ch.hunting_player = false
				ch.aggro.clear()
				pl().aggro.erase(ch.actor_id)
				ch.team = "f_" + q.faction
				ch.heal(ch.max_hp * 0.4)
				ch.start_yield()
				VFX.text(ch.chest() + Vector3(0, 0.6, 0), "Довольно! Ты достоин.", Color(1.0, 0.9, 0.6))
				world.quests.advance(q, "duel")
		"infiltration":
			if kind == "steal" and not L.alarm:
				for s in L.actors:
					if is_instance_valid(s) and not s.is_dead and _sees(s, p):
						_raise_alarm(q, L)
						break
			elif kind == "escape":
				if Vector2(p.x, p.z).distance_to(Vector2(q.spot[0], q.spot[1])) > 70.0:
					world.quests.advance(q, "escape")
		"hold":
			if kind == "hold":
				var c := Vector2(o.pos[0], o.pos[1])
				var inside: bool = Vector2(p.x, p.z).distance_to(c) <= float(o.get("radius", 14.0))
				if inside:
					L["acc"] = float(L.get("acc", 0.0)) + dt
					if L.acc >= 1.0:
						var s2 := int(L.acc)
						L.acc -= s2
						world.quests.advance(q, "hold", s2)
					L.wave_t = float(L.wave_t) - dt
					if L.wave_t <= 0.0 and _alive(L.actors) < 6:
						L.wave_t = 18.0
						L.waves = int(L.waves) + 1
						for i in 2 + mini(2, int(L.waves) / 2):
							var a := randf() * TAU
							var sp := Vector3(c.x, 0, c.y) + Vector3(cos(a), 0, sin(a)) * 24.0
							sp.y = world.ground_height(sp)
							var e := _foe("bandit", sp)
							if e:
								e.add_aggro(pl(), 60.0)
								L.actors.append(e)
		"magister":
			if kind == "waves":
				var c2 := Vector2(o.pos[0], o.pos[1])
				if Vector2(p.x, p.z).distance_to(c2) < 45.0 and _alive(L.actors) == 0:
					L.wave_t = float(L.wave_t) - dt
					if L.wave_t <= 0.0:
						if int(L.wave) > 0:
							world.quests.advance(q, "waves")
						if world.quests.current_obj(q).get("kind", "") == "waves":
							L.wave = int(L.wave) + 1
							L.wave_t = 3.0
							for i in 3 + int(L.wave):
								var a2 := randf() * TAU
								var sp2 := Vector3(c2.x, 0, c2.y) + Vector3(cos(a2), 0, sin(a2)) * 14.0
								sp2.y = world.ground_height(sp2)
								var e2 := _foe("monster" if i % 2 == 0 else "bandit", sp2, lvl() + (1 if i == 0 else 0))
								if e2:
									e2.add_aggro(pl(), 60.0)
									L.actors.append(e2)
							Events.notify.emit("Испытание Магистра: волна %d из 3" % int(L.wave), Color(1.0, 0.8, 0.4))
						else:
							_spawn_magister_champion(q, L)
			elif kind == "kill_target" and not o.has("target_id"):
				_spawn_magister_champion(q, L)

func _spawn_magister_champion(q: Dictionary, L: Dictionary) -> void:
	var o: Dictionary = world.quests.current_obj(q)
	if o.get("kind", "") != "kill_target" or o.has("target_id"):
		return
	var rival := rival_of(q.faction)
	var p := _v3(q.spot)
	var ch: Actor = world.spawner.spawn_soldier(rival, "commander", p, lvl() + 3) if rival != "" else _foe("bandit", p, lvl() + 3)
	if ch == null:
		return
	ch.hunting_player = true
	ch.add_aggro(pl(), 900.0)
	ch.display_name = "Чемпион · " + ch.display_name
	world.spawner.name_tag(ch, Color(1.0, 0.4, 0.3))
	ch.max_hp *= 1.6
	ch.hp = ch.max_hp
	o["target_id"] = ch.actor_id
	L.actors.append(ch)
	Events.banner.emit("Вражеский чемпион", ch.display_name, Color(1.0, 0.5, 0.4))

## A sentry sees the hero: right next to him, or in front within its sight
## range (shorter at night), with nothing solid in between.
func _sees(s, p: Vector3) -> bool:
	var to: Vector3 = p - s.global_position
	to.y = 0
	var dist := to.length()
	if dist < 3.2:
		return true
	var rng := 9.0 if Game.is_night() else 14.0
	if dist > rng:
		return false
	var f: Vector3 = s.facing
	f.y = 0
	if f.length() < 0.1 or f.normalized().dot(to / dist) < 0.45:
		return false
	var space = s.get_world_3d().direct_space_state if s.is_inside_tree() else null
	if space:
		var qp := PhysicsRayQueryParameters3D.create(s.global_position + Vector3(0, 1.5, 0), p + Vector3(0, 1.2, 0))
		qp.collision_mask = 1
		qp.exclude = [s.get_rid(), pl().get_rid()]
		var hit: Dictionary = space.intersect_ray(qp)
		if not hit.is_empty():
			return false
	return true

func _raise_alarm(q: Dictionary, L: Dictionary) -> void:
	L.alarm = true
	for s in L.actors:
		if is_instance_valid(s) and not s.is_dead:
			s.remove_meta("fo_sentry")        # alarmed sentries stay and fight
			s.team = "bandit"
			s.add_aggro(pl(), 60.0)
			VFX.text(s.chest() + Vector3(0, 0.6, 0), "Тревога!", Color(1.0, 0.4, 0.3))
	world.quests._fail(q, "Вас заметили — часовые подняли тревогу.")

func _alive(arr: Array) -> int:
	var n := 0
	for a in arr:
		if is_instance_valid(a) and not a.is_dead:
			n += 1
	return n

# ================================================================ world hooks
func _on_killed(victim, killer) -> void:
	if not is_instance_valid(victim):
		return
	var k = killer
	if k != null and is_instance_valid(k) and k.get("owner_actor") != null and is_instance_valid(k.owner_actor):
		k = k.owner_actor
	var by_player: bool = k != null and is_instance_valid(k) and k.is_player
	if victim is Boss and by_player:
		d.deeds.boss = int(d.deeds.get("boss", 0)) + 1
	if victim.has_meta("fo_champion"):
		var q: Dictionary = world.quests.by_id(str(victim.get_meta("fo_champion")))
		if not q.is_empty() and world.quests.current_obj(q).get("kind", "") == "duel":
			world.quests.advance(q, "duel")
			world.factions.add_rep(q.faction, -15.0, "чемпион убит, а не повержен")
	if victim.has_meta("fo_squad"):
		squad.erase(victim)

func _on_captured(pid, owner_f) -> void:
	var m: String = world.factions.member_of()
	if (owner_f == "player" or (m != "" and owner_f == m)) and pl() and pl().global_position.distance_to(world.factions._poi_pos(pid)) < 40.0:
		d.deeds.capture = int(d.deeds.get("capture", 0)) + 1

func _on_chronicle(ev: Dictionary) -> void:
	if ev.get("type", "") == "rift_cleared" and "player" in ev.get("actors", []):
		d.deeds.rift = int(d.deeds.get("rift", 0)) + 1
