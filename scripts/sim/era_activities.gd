class_name EraActivities
extends Node
## FACTIONS & RIFTS §9 — unique activities for every era, built on ONE core.
## Seven mechanics carry all 25 activities; every era only sets them up its own
## way (who fights, what is searched, which organisation pays):
##   duel       — bouts on a tourney ring to the opponent's yield (killing the
##                one who yielded is a disgrace, leaving the ring loses);
##   hunt       — tracks in a hidden area reveal the quarry (beast, gang, boss);
##                a rival hunter bot may race the hero for it;
##   defend     — keep the protected NPCs alive through waves for N seconds;
##                friendly bots nearby come to help;
##   search     — pick finds scattered over a guarded site (optional ambush);
##   clear      — beat every marked foe (spell-only / prototype-weapon rules);
##   activate   — gather parts, start the device(s) and stay near while it
##                charges under attack (unstable zones burn);
##   expedition — a portal to a rift, cleared to its end.
## A herald in every town offers the five activities of the current era; each
## can be done once a day. Rewards: gold, XP, items and reputation with the
## organisation of the era it serves (so activities feed faction ranks).

const CORE_NAMES := {"duel": "поединки", "hunt": "охота по следам", "defend": "оборона", "search": "поиск",
	"clear": "зачистка", "activate": "запуск устройства", "expedition": "экспедиция в разлом"}
const HERALD_TYPES := ["city", "town", "port", "castle", "fort", "village"]

const ACTS := {
	# ---------------------------------------------------------------- Medieval
	"tourney": {"era": 0, "core": "duel", "name": "Рыцарский турнир", "rounds": 3, "fac": "steel_lion", "unit": "infantry", "gold": 60, "item": "elite",
		"desc": "Три поединка на ристалище — до признания поражения. Добивать сдавшегося — позор; покинуть ристалище — проиграть."},
	"monster_hunt": {"era": 0, "core": "hunt", "name": "Охота на чудовище", "tracks": 3, "track": "Изучить следы когтей", "target": "beast", "ids": ["troll", "wolf"], "fac": "steel_lion", "gold": 50, "item": "elite",
		"desc": "Чудовище терзает округу. Следы в отмеченной области выведут к логову. Другие охотники тоже не прочь получить трофей."},
	"village_defense": {"era": 0, "core": "defend", "name": "Защита деревни", "protect": "Селянин", "protect_n": 3, "secs": 75, "ids": ["bandit", "deserter"], "fac": "steel_lion", "gold": 55, "item": "chest",
		"desc": "Разбойники идут на хутор. Держитесь рядом и не дайте им убить селян, пока не выйдет время."},
	"magic_trial": {"era": 0, "core": "clear", "name": "Магическое испытание", "n": 4, "ids": ["skeleton"], "spell_only": true, "fac": "ash_circle", "gold": 50, "item": "elite",
		"desc": "Маги Круга подняли стражей из пепла. Упокоить их можно только магией — сражённый оружием страж соберётся снова."},
	"relic_search": {"era": 0, "core": "search", "name": "Поиск древних реликвий", "n": 3, "label": "Поднять фрагмент реликвии", "ids": ["skeleton"], "place": "ruins", "fac": "ash_circle", "gold": 45, "item": "elite",
		"desc": "В руинах остались фрагменты древней реликвии. Соберите их — мёртвые стерегут своё."},
	# ---------------------------------------------------------------- Renaissance
	"honor_duel": {"era": 1, "core": "duel", "name": "Дуэль чести", "rounds": 1, "lvl_add": 2, "fac": "musketeers", "unit": "infantry", "gold": 70, "item": "elite",
		"desc": "Вызов брошен: поединок до первой просьбы о пощаде. Убить сдавшегося — бесчестие."},
	"alchemy": {"era": 1, "core": "activate", "name": "Алхимическое исследование", "parts": 3, "part": "Собрать реагент", "part_item": "herbs", "device": "Перегонный куб", "dev_n": 1, "secs": 25, "ids": ["homunculus"], "fac": "alchemists", "gold": 55, "item": "chest",
		"desc": "Соберите реагенты и проведите перегонку у полевого куба. Испарения привлекают тварей — держитесь рядом, пока процесс не завершится."},
	"materials": {"era": 1, "core": "search", "name": "Экспедиция за редкими материалами", "n": 4, "label": "Добыть редкий материал", "part_item": "gears", "ids": ["clockwork_golem", "homunculus"], "fac": "clockmakers", "gold": 50, "item": "chest",
		"desc": "Часовщикам нужны редкие материалы из дикой местности. Их стерегут одичавшие механизмы."},
	"smugglers": {"era": 1, "core": "hunt", "name": "Охота на контрабандистов", "tracks": 2, "track": "Осмотреть тайник контрабандистов", "target": "gang", "ids": ["smuggler", "pirate"], "fac": "musketeers", "rival": "smugglers", "gold": 65, "item": "elite",
		"desc": "Мушкетёры ищут банду контрабандистов. Тайники выведут к главарю — он не один."},
	"weapon_test": {"era": 1, "core": "clear", "name": "Испытание экспериментального оружия", "n": 5, "ids": ["smuggler", "pirate", "musketeer_rogue"], "prototype": "pistol_wheellock", "fac": "clockmakers", "gold": 50, "item": "",
		"desc": "Часовщики выдают опытный образец. Победите им врагов на полигоне — засчитываются только победы с образцом в руке. Образец останется у вас."},
	# ---------------------------------------------------------------- Industrial
	"factory": {"era": 2, "core": "search", "name": "Исследование заброшенного завода", "n": 3, "label": "Изучить журнал смены", "ids": ["automaton"], "ambush": true, "fac": "engineers", "gold": 55, "item": "chest",
		"desc": "На заброшенном заводе остались журналы смен. Автоматоны всё ещё охраняют цех, а последняя находка может разбудить охрану."},
	"mech_parts": {"era": 2, "core": "search", "name": "Поиск деталей механизмов", "n": 4, "label": "Снять деталь механизма", "part_item": "gears", "ids": ["steam_spider", "automaton"], "fac": "engineers", "gold": 50, "item": "chest",
		"desc": "Консорциуму нужны детали от разбитых машин. Снимите их с обломков в отмеченной зоне."},
	"plant_defense": {"era": 2, "core": "defend", "name": "Защита промышленного объекта", "protect": "Рабочий", "protect_n": 3, "secs": 80, "ids": ["gang_thug", "mercenary_rifle"], "fac": "iron_guard", "rival": "syndicate", "gold": 60, "item": "chest",
		"desc": "Банда идёт громить цех. Защитите рабочих, пока не подоспеет Железная Стража."},
	"automatons": {"era": 2, "core": "clear", "name": "Сражение с автономными машинами", "n": 5, "ids": ["automaton", "steam_spider"], "fac": "experimenters", "gold": 55, "item": "elite",
		"desc": "Сбежавшие автоматоны заняли пустырь. Уничтожьте их все."},
	"device": {"era": 2, "core": "activate", "name": "Ремонт и запуск экспериментального устройства", "parts": 3, "part": "Подобрать деталь", "part_item": "gears", "device": "Экспериментальный генератор", "dev_n": 1, "secs": 25, "ids": ["automaton", "steam_spider"], "fac": "experimenters", "gold": 60, "item": "elite",
		"desc": "Соберите детали, почините генератор и держитесь рядом, пока он не запустится. Шум привлечёт машины."},
	# ---------------------------------------------------------------- Modern
	"complex": {"era": 3, "core": "clear", "name": "Зачистка опасного комплекса", "n": 6, "ids": ["merc_soldier", "combat_drone", "experiment"], "fac": "chop", "gold": 60, "item": "chest",
		"desc": "Комплекс захвачен. Зачистите его полностью."},
	"guard_site": {"era": 3, "core": "defend", "name": "Охрана важного объекта", "protect": "Учёный", "protect_n": 2, "secs": 80, "ids": ["merc_soldier", "gang_shooter"], "fac": "chop", "gold": 65, "item": "chest",
		"desc": "Учёные выгружают данные. Защитите их от налёта, пока идёт выгрузка."},
	"tech": {"era": 3, "core": "search", "name": "Поиск экспериментальных технологий", "n": 3, "label": "Забрать прототип", "ids": ["combat_drone"], "fac": "institute", "gold": 55, "item": "elite",
		"desc": "Прототипы института разбросаны после аварии. Найдите их, пока их не подобрали дроны."},
	"armed_group": {"era": 3, "core": "clear", "name": "Противостояние вооружённой группировке", "n": 4, "ids": ["merc_soldier", "gang_shooter"], "commander": true, "fac": "pmc", "rival": "cartel", "gold": 70, "item": "elite",
		"desc": "Вооружённая группировка заняла дорогу. Разбейте бойцов — тогда выйдет их командир."},
	"anomaly_lab": {"era": 3, "core": "activate", "name": "Исследование аномальной лаборатории", "parts": 3, "part": "Взять пробу аномалии", "device": "Сканер аномалии", "dev_n": 1, "secs": 20, "zone_dmg": true, "ids": ["experiment"], "fac": "institute", "gold": 65, "item": "elite",
		"desc": "Возьмите пробы аномалии и запустите сканер. Аномалия жжёт всё живое рядом — держитесь, пока идёт сканирование."},
	# ---------------------------------------------------------------- Future
	"chrono_exp": {"era": 4, "core": "expedition", "name": "Хронологическая экспедиция", "theme": "chronos", "fac": "chronowalkers", "gold": 70, "item": "rift",
		"desc": "Хронопутники открыли проход в Пустоту Хроноса. Пройдите его до конца и вернитесь."},
	"synthetics": {"era": 4, "core": "clear", "name": "Борьба с синтетическими существами", "n": 6, "ids": ["synthetic", "android", "combat_robot"], "fac": "free_colonies", "rival": "synth_legion", "gold": 60, "item": "chest",
		"desc": "Враждебные синтеты заняли сектор. Уничтожьте их."},
	"ruined_tech": {"era": 4, "core": "search", "name": "Исследование разрушенного технологического объекта", "n": 4, "label": "Извлечь блок памяти", "ids": ["combat_robot"], "ambush": true, "fac": "nexus", "gold": 60, "item": "elite",
		"desc": "Нексусу нужны блоки памяти из руин станции. Охрана станции ещё работает."},
	"rift_boss": {"era": 4, "core": "hunt", "name": "Охота на межпространственного босса", "tracks": 2, "track": "Измерить разрыв пространства", "target": "boss", "fac": "chronowalkers", "gold": 120, "item": "boss",
		"desc": "Сквозь разрывы пространства в мир прорывается босс. Найдите разрывы — они укажут, где он выйдет."},
	"energy_zones": {"era": 4, "core": "activate", "name": "Контроль нестабильных энергетических зон", "parts": 0, "device": "Стабилизатор", "dev_n": 3, "secs": 10, "zone_dmg": true, "ids": ["chrono_anomaly"], "fac": "nexus", "gold": 70, "item": "elite",
		"desc": "Три стабилизатора сдерживают энергию разлома. Запустите каждый и стойте в его зоне, пока он не стабилизируется. Зона жжёт и рождает энергетических тварей."},
}

const RING_R := 16.0          # tourney ring
const DEFEND_R := 32.0
const DEVICE_R := 8.0
const ZONE_GAP := 22.0        # distance between stabilizers

static var inst: EraActivities = null
## WORLD MIND scenarios run on the same cores with a dynamic definition
## ("wm:<scenario>"), rebuilt from the scenario database after a load.
static var DYN := {}

static func df_of(id: String) -> Dictionary:
	if ACTS.has(id):
		return ACTS[id]
	if DYN.has(id):
		return DYN[id]
	if id.begins_with("wm:"):
		var df: Dictionary = WMCores.act_def(id.substr(3))
		if not df.is_empty():
			DYN[id] = df
		return df
	return {}

var world
var d := {}                   # {last: {id: day}, stats: {id: {done, failed}}, done_total}
var live := {}                # qid -> runtime (actors, objs, timers)
var _t := 0.0

func setup(w) -> void:
	world = w
	inst = self
	if Game.mode != "world":
		return
	if not Game.world_state.has("era_acts"):
		Game.world_state["era_acts"] = {}
	d = Game.world_state.era_acts
	for k in ["last", "stats"]:
		if not d.has(k):
			d[k] = {}
	if not d.has("done_total"):
		d["done_total"] = 0
	Events.actor_killed.connect(_on_killed)
	Events.quest_completed.connect(_on_quest_completed)
	Events.chronicle.connect(_on_chronicle)
	Events.player_died.connect(_on_player_died)
	for sid in world.settlement_npcs.keys():
		var s = world._settlement(sid)
		if s != null:
			world.settlement_npcs[sid].append_array(spawn_herald(s))

func save_state() -> void:
	if Game.mode == "world":
		Game.world_state.era_acts = d

func pl():
	return world.player

func _lvl() -> int:
	return world.spawner.level_near_player(0)

static func of_era(era: int) -> Array:
	var out: Array = []
	for id in ACTS:
		if int(ACTS[id].era) == era:
			out.append(id)
	return out

func stat(id: String) -> Dictionary:
	if not d.stats.has(id):
		d.stats[id] = {"done": 0, "failed": 0}
	return d.stats[id]

func active_quest(id: String) -> Dictionary:
	for q in world.quests.active():
		if q.get("act", "") == id:
			return q
	return {}

## {ok, reason} — can the hero take activity `id` now?
func can_start(id: String) -> Dictionary:
	var df: Dictionary = df_of(id)
	if df.is_empty():
		return {"ok": false, "reason": "Нет такого занятия."}
	if int(df.era) != Profile.current_era:
		return {"ok": false, "reason": "Это занятие другой эпохи."}
	if world.dimension != "":
		return {"ok": false, "reason": "Сначала вернитесь в мир."}
	if not active_quest(id).is_empty():
		return {"ok": false, "reason": "Уже в журнале."}
	if int(d.last.get(id, -99)) == Game.day():
		return {"ok": false, "reason": "Сегодня уже выполнено — приходите завтра."}
	if world.quests.active().size() >= 8:
		return {"ok": false, "reason": "Журнал заданий переполнен."}
	return {"ok": true, "reason": ""}

# ================================================================== herald
func spawn_herald(s: Dictionary) -> Array:
	if Game.mode != "world" or not str(s.get("type", "")) in HERALD_TYPES:
		return []
	var c := Vector3(s.pos.x, 0, s.pos.y)
	var a := float(hash(s.id + "herald") % 628) / 100.0
	var p := c + Vector3(cos(a), 0, sin(a)) * 8.0
	p.y = world.ground_height(p)
	var n = world.spawner.spawn_villager({"id": s.id, "owner": world.factions.settlement_owner(s.id) if world.factions else ""}, p, "villager")
	if n == null:
		return []
	n.set_meta("herald", true)
	n.set_meta("talk_cb", herald_dialog)
	n.home = p
	if n.has_meta("job"):
		n.remove_meta("job")
	n.display_name = "%s · Глашатай" % n.display_name
	world.spawner.name_tag(n, Color(0.55, 0.85, 1.0))
	return [n]

func markers() -> Array:
	var out: Array = []
	for sid in world.settlement_npcs:
		for n in world.settlement_npcs[sid]:
			if is_instance_valid(n) and not n.is_dead and n.has_meta("herald"):
				out.append({"pos": Vector2(n.global_position.x, n.global_position.z), "kind": "herald", "name": "Глашатай: занятия эпохи", "color": Color(0.55, 0.85, 1.0)})
	return out

func herald_dialog(n = null) -> void:
	var lines: Array = []
	var opts: Array = []
	var from: Vector3 = n.global_position if n != null and is_instance_valid(n) else pl().global_position
	for id in of_era(Profile.current_era):
		var df: Dictionary = ACTS[id]
		var cs := can_start(id)
		var st := stat(id)
		lines.append("[b]%s[/b] [color=#9ab]· %s · «%s»[/color]\n   %s\n   [color=#aaaaaa]Выполнено %d раз[/color]%s" % [df.name, CORE_NAMES[df.core], DBEras.faction(df.fac).get("name", ""), df.desc, int(st.done),
			("" if cs.ok else "  [color=#ff8a7a]%s[/color]" % cs.reason)])
		var aid: String = id
		opts.append({"text": df.name, "cb": func(): start(aid, from), "disabled": not cs.ok})
	opts.append({"text": "Уйти", "cb": func(): pass})
	world.ui.open("dialog", {"title": "Глашатай: занятия эпохи «%s»" % DBEras.era(Profile.current_era).name,
		"text": "Каждое занятие можно выполнить раз в день. Награда — золото, опыт, добыча и репутация организации.\n\n" + "\n".join(lines),
		"portrait_color": Color(0.55, 0.85, 1.0), "options": opts})

# ================================================================== start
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

func _poi_near(from: Vector3, ptype: String, maxd: float) -> Vector3:
	var best := Vector3.INF
	var bd := maxd
	if world.gen == null:
		return best
	for p in world.gen.pois:
		if p.type != ptype:
			continue
		var pp := Vector3(p.pos.x, 0, p.pos.y)
		var dd: float = from.distance_to(pp)
		if dd < bd:
			bd = dd
			best = pp
	if best != Vector3.INF:
		best += Vector3(4.0, 0, 4.0)
		if world.terrain and world.terrain.has_method("force_load_around"):
			world.terrain.force_load_around(best)
		best.y = world.ground_height(best)
	return best

func _place_for(df: Dictionary, from: Vector3) -> Vector3:
	if df.core == "duel":
		var t := _poi_near(from, "tourney", 260.0)
		if t != Vector3.INF:
			return t
		return _spot(from, 30.0, 60.0)
	if str(df.get("place", "")) != "":
		var r := _poi_near(from, str(df.place), 420.0)
		if r != Vector3.INF:
			return r
	if df.get("near", false):
		return _spot(from, 25.0, 45.0)
	return _spot(from, 70.0, 140.0)

func start(id: String, from = null) -> Dictionary:
	var cs := can_start(id)
	if not cs.ok:
		Events.notify.emit(cs.reason, Color(1.0, 0.6, 0.4))
		return {}
	if world.ui and world.ui.top_name() != "":
		world.ui.close_top()
	var df: Dictionary = ACTS[id]
	var at: Vector3 = from if from != null else pl().global_position
	var rep0 := {str(df.fac): 20}
	if str(df.get("rival", "")) != "":
		rep0[str(df.rival)] = -10
	return _launch(id, df, at, "Глашатай", rep0, {})

## A World Mind scenario on an era core: real foes, objects and rewards; the
## quest carries the scenario id so the World Mind learns how it ended.
func start_wm(id: String, df: Dictionary, from: Vector3, giver: String, rep: Dictionary, extra_q: Dictionary) -> Dictionary:
	if world.dimension != "" or world.quests.active().size() >= 8 or not active_quest(id).is_empty():
		return {}
	DYN[id] = df
	return _launch(id, df, from, giver, rep, extra_q)

func _launch(id: String, df: Dictionary, at: Vector3, giver: String, rep: Dictionary, extra_q: Dictionary) -> Dictionary:
	var spot := _place_for(df, at)
	var L := _lvl()
	var era := Profile.current_era
	var qs = world.quests
	var objs: Array = []
	var sp := [spot.x, spot.z]
	match str(df.core):
		"duel":
			objs = [qs._obj("duel", "Победить соперников на ристалище (до сдачи)", int(df.rounds), {"pos": sp, "radius": RING_R})]
		"hunt":
			objs = [qs._obj("clue", str(df.track), int(df.tracks), {"area": [spot.x, spot.z, 28.0]}),
				qs._obj("act_kill", "Цель ещё не найдена — сначала следы", 1, {"hidden": true})]
		"defend":
			objs = [qs._obj("protect", "Защитить: %s ×%d (держитесь рядом)" % [df.protect, int(df.protect_n)], int(df.secs), {"pos": sp, "radius": DEFEND_R})]
		"search":
			objs = [qs._obj("parts", str(df.label), int(df.n), {"area": [spot.x, spot.z, 30.0]})]
			if df.get("ambush", false):
				objs.append(qs._obj("kill_marked", "Отбиться от проснувшейся охраны", 2, {"pos": sp}))
		"clear":
			objs = [qs._obj("kill_marked", "Победить: %s" % ("стражей пепла (только магией)" if df.get("spell_only", false) else "врагов в отмеченной зоне"), int(df.n), {"pos": sp})]
			if df.get("commander", false):
				objs.append(qs._obj("act_kill", "Победить командира группировки", 1, {"pos": sp}))
		"activate":
			if int(df.get("parts", 0)) > 0:
				objs.append(qs._obj("parts", str(df.part), int(df.parts), {"area": [spot.x, spot.z, 26.0]}))
			objs.append(qs._obj("activate", "%s: запустить и держаться рядом" % df.device, int(df.dev_n) * int(df.secs), {"pos": sp, "radius": DEVICE_R}))
		"expedition":
			objs = [qs._obj("portal", "Войти в портал экспедиции", 1, {"pos": sp}), qs._obj("act_rift", "Пройти разлом до конца и вернуться", 1)]
	var reward := {"gold": int(df.gold) * (era + 1) + 8 * L, "xp": 160 + L * 20, "item": str(df.get("item", "")), "rep": rep}
	var extra := {"act": id, "spot": sp, "abandonable": true, "giver": giver}
	for k in extra_q:
		extra[k] = extra_q[k]
	if df.core == "hunt":
		extra["time_left"] = 900.0
	var q: Dictionary = qs._q("era_act", df.name, str(df.desc), objs, reward, extra)
	q["base_gold"] = int(reward.gold)
	qs.accept(q)
	if q.get("state", "") != "active" or qs.by_id(q.id).is_empty():
		return {}
	qs.track(q.id)
	if df.has("prototype"):
		_give_prototype(q, str(df.prototype))
	_build_live(q)
	return q

func _give_prototype(q: Dictionary, base: String) -> void:
	var it: Dictionary = ItemDB.create(base, 2, _lvl())
	if it.is_empty():
		return
	it["name"] = "Опытный образец · %s" % ItemDB.display_name(it)
	if not it.has("history"):
		it["history"] = []
	it.history.append("Выдан Обществом Часовых Мастеров для полевых испытаний")
	q["proto_uid"] = it.get("uid", -1)
	var pd: CharData = pl().data
	pd.inv.add(it)
	pd.inv.equip_item(it)
	pl().refresh_gear()
	var fam: String = Ammo.family_for(ItemDB.base(base))
	if fam != "" and Ammo.has(fam):
		var am: Dictionary = ItemDB.create(fam, 0, 1)
		am.qty = 40
		pd.inv.add(am)
	Events.notify.emit("Опытный образец у вас в руке. Победы засчитываются только с ним.", Color(0.9, 0.85, 0.5))

# ================================================================== live content
func _alive(arr: Array) -> int:
	var n := 0
	for a in arr:
		if is_instance_valid(a) and not a.is_dead:
			n += 1
	return n

func _ids(df: Dictionary) -> Array:
	var pool: Array = []
	for x in df.get("ids", []):
		if DBActors.ENEMIES.has(x):
			pool.append(x)
	if pool.is_empty():
		pool = DBEras.era(Profile.current_era).enemies.duplicate()
	var s: Array = world.spawner.suitable(pool)
	return s if not s.is_empty() else pool

func _foe(df: Dictionary, p: Vector3, lv_add: int = 0) -> Actor:
	var pool := _ids(df)
	if pool.is_empty():
		return null
	var a = world.spawner.spawn_enemy(pool[randi() % pool.size()], p, _lvl() + lv_add)
	if a:
		a.home = p
	return a

func _around(c: Vector3, rmin: float, rmax: float) -> Vector3:
	var a := randf() * TAU
	var p := c + Vector3(cos(a), 0, sin(a)) * randf_range(rmin, rmax)
	p.y = world.ground_height(p)
	return p

func _obj_at(p: Vector3, kind: String, label: String, cb: Callable) -> EventObject:
	var o := EventObject.new()
	o.kind = kind
	o.label = label
	o.on_use = cb
	world.poi_root.add_child(o)
	o.global_position = p + Vector3(0, 0.05, 0)
	return o

func _mark(a: Actor, qid: String, role: String) -> void:
	a.set_meta("act_q", qid)
	a.set_meta("act_role", role)

func _ring(c: Vector3, r: float, col: Color) -> Node3D:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = r - 0.25
	tm.outer_radius = r
	tm.rings = 48
	tm.ring_segments = 6
	mi.mesh = tm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = 0.7
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.poi_root.add_child(mi)
	mi.global_position = c + Vector3(0, 0.12, 0)
	return mi

func _build_live(q: Dictionary) -> void:
	if q.is_empty() or q.get("state", "") != "active" or not q.has("act") or live.has(q.id) or Game.mode != "world" or world.dimension != "":
		return
	var df: Dictionary = df_of(str(q.act))
	if df.is_empty():
		return
	var L := {"actors": [], "objs": [], "t": 0.0, "wave_t": 6.0, "waves": 0, "out_t": 0.0, "acc": 0.0}
	live[q.id] = L
	var spot := _v3(q.spot)
	var qid: String = q.id
	var o: Dictionary = world.quests.current_obj(q)
	var kind: String = o.get("kind", "")
	match str(df.core):
		"duel":
			L.objs.append(_ring(spot, RING_R, Color(1.0, 0.8, 0.35)))
			L["next_t"] = 3.0
		"hunt":
			if kind == "clue":
				_spawn_clues(q, df, o, L)
			elif kind == "act_kill":
				_reveal(q, df, L)
		"defend":
			L.objs.append(_ring(spot, DEFEND_R, Color(0.5, 0.9, 1.0)))
			var lost: int = int(q.get("lost", 0))
			var prot: Array = []
			for i in maxi(0, int(df.protect_n) - lost):
				var p := _around(spot, 1.5, 4.0)
				var n = world.spawner.spawn_villager({"id": "", "owner": ""}, p, "villager")
				if n == null:
					continue
				n.display_name = str(df.protect)
				n.home = p
				if n.has_meta("job"):
					n.remove_meta("job")
				_mark(n, qid, "protect")
				world.spawner.name_tag(n, Color(0.55, 1.0, 0.7))
				prot.append(n)
				L.actors.append(n)
			L["protect"] = prot
			L.wave_t = 5.0
		"search":
			if kind == "parts":
				_spawn_parts(q, df, o, L, "parts")
			elif kind == "kill_marked":
				_ambush(q, df, L)
		"clear":
			if kind == "kill_marked":
				L.objs.append(_ring(spot, 18.0, Color(1.0, 0.45, 0.35)))
				for i in int(o.need) - int(o.cur):
					_spawn_marked(q, df, _around(spot, 3.0, 12.0), L)
			elif kind == "act_kill":
				_spawn_commander(q, df, L)
		"activate":
			if kind == "parts":
				_spawn_parts(q, df, o, L, "parts")
			elif kind == "activate":
				_spawn_device(q, df, L)
		"expedition":
			if kind == "portal":
				var po := _obj_at(spot, "machine", "Войти в портал экспедиции", func(_a = null): _enter_expedition(qid))
				L.objs.append(po)
				L.objs.append(_ring(spot, 2.6, Color(0.7, 0.45, 1.0)))

func _clear_live(qid: String) -> void:
	if not live.has(qid):
		return
	var L: Dictionary = live[qid]
	for o in L.get("objs", []):
		if is_instance_valid(o):
			o.queue_free()
	for a in L.get("actors", []):
		if not is_instance_valid(a) or a.is_dead:
			continue
		var role: String = str(a.get_meta("act_role", ""))
		if role == "protect" or role == "duel":
			a.remove_meta("act_q")
			a.remove_meta("act_role")
			if role == "duel" and not a.has_meta("act_bot"):
				a.queue_free()
		if a.has_meta("act_bot"):
			# a local fighter whose bout was cut short goes back to its own side
			a.team = str(a.get_meta("act_team", a.team))
			a.hunting_player = false
			a.aggro.erase(pl().actor_id if pl() != null else "")
			a.remove_meta("act_bot")
			a.remove_meta("act_q")
	# the rival hunter is free again (escorts, rift ventures, the next hunt)
	var rv = L.get("rival")
	if rv != null and is_instance_valid(rv) and rv.has_meta("act_rival"):
		rv.remove_meta("act_rival")
	live.erase(qid)

# ------------------------------------------------------------------ hunt
func _spawn_clues(q: Dictionary, df: Dictionary, o: Dictionary, L: Dictionary) -> void:
	var area: Array = o.area
	var c := _v3(area)
	var qid: String = q.id
	for i in int(o.need) - int(o.cur):
		var p := _around(c, 4.0, float(area[2]) * 0.8)
		L.objs.append(_obj_at(p, "clue", str(df.track), func(_a = null): _clue(qid)))
		if df.target == "beast":
			L.objs.append(BeastWorld.claw_mark(world.poi_root, p + Vector3(0.8, 0.02, 0.4), randf() * TAU, 1.2))

func _clue(qid: String) -> void:
	var q: Dictionary = world.quests.by_id(qid)
	if q.is_empty() or world.quests.current_obj(q).get("kind", "") != "clue":
		return
	var df: Dictionary = df_of(str(q.act))
	var o: Dictionary = world.quests.current_obj(q)
	var lines := {"beast": ["Глубокие следы когтей — зверь тяжёлый.", "Клочья шерсти на ветвях: он шёл к оврагу.", "Обглоданные кости — логово рядом."],
		"gang": ["Ящики с порохом без клейма таможни.", "Записка: «встреча у старой мельницы»."],
		"boss": ["Пространство дрожит: разрыв расширяется.", "Энергетический след сходится в одну точку."]}
	var arr: Array = lines.get(str(df.target), ["След найден."])
	Events.notify.emit(str(arr[clampi(int(o.cur), 0, arr.size() - 1)]), Color(0.9, 0.9, 0.6))
	world.quests.advance(q, "clue")
	if q.get("state", "") == "active" and world.quests.current_obj(q).get("kind", "") == "act_kill" and live.has(qid):
		_reveal(q, df, live[qid])

## The tracks are read: the quarry appears at a revealed place.
func _reveal(q: Dictionary, df: Dictionary, L: Dictionary) -> void:
	var o: Dictionary = world.quests.current_obj(q)
	if o.get("kind", "") != "act_kill":
		return
	var c := _v3(q.spot)
	var p: Vector3 = _v3(o.rpos) if o.has("rpos") else _spot(c, 35.0, 55.0)
	o["rpos"] = [p.x, p.z]
	o["pos"] = [p.x, p.z]
	o.erase("hidden")
	var t: Actor = null
	match str(df.target):
		"beast":
			t = _foe(df, p, 2)
			if t:
				t.elite = true
				t.display_name = "Чудовище · " + t.display_name
				o["text"] = "Убить чудовище: " + t.display_name
		"gang":
			t = _foe(df, p, 2)
			if t:
				t.elite = true
				t.display_name = "Главарь контрабандистов · " + t.display_name
				o["text"] = "Победить главаря банды"
				for i in 3:
					var g := _foe(df, _around(p, 2.0, 5.0))
					if g:
						g.add_aggro(pl(), 40.0)
						L.actors.append(g)
		"boss":
			var bids: Array = DBEras.era(Profile.current_era).get("bosses", [])
			if not bids.is_empty():
				t = world.spawner.spawn_boss(str(bids[randi() % bids.size()]), p, _lvl() + 1)
				if t:
					t.set("can_escape", false)
					o["text"] = "Победить межпространственного босса: " + t.display_name
					VFX.ring(p, 6.0, Color(0.7, 0.4, 1.0), 1.0)
	if t == null:
		return
	o["target_id"] = t.actor_id
	_mark(t, q.id, "target")
	world.spawner.name_tag(t, Color(1.0, 0.55, 0.3))
	L.actors.append(t)
	L["target"] = t
	Events.notify.emit("Следы сошлись: цель отмечена на карте.", Color(1.0, 0.85, 0.4))
	Events.quest_updated.emit(q)
	_rival_hunter(q, t, L)

## §12: a hunter bot nearby races the hero for the same quarry.
func _rival_hunter(q: Dictionary, t: Actor, L: Dictionary) -> void:
	# the nearest free hunter: a far one may be streamed out by the simulation
	# on its way, and the hunt would be left with a rival that no longer exists
	var cands: Array = Game.actors_near(t.global_position, 160.0)
	cands.sort_custom(func(x, y): return x.global_position.distance_squared_to(t.global_position) < y.global_position.distance_squared_to(t.global_position))
	for a in cands:
		if not is_instance_valid(a) or a.is_dead or a == pl() or a.get("brain") == null or not a.brain.has_method("walk_to"):
			continue
		if a.get("role") != "bot" or Game.is_enemy(a, pl()):
			continue
		if a.has_meta("act_q") or a.has_meta("act_rival") or a.has_meta("act_bot") or a.has_meta("venture_rift") or a.has_meta("escorting"):
			continue      # already busy elsewhere
		var rec: Dictionary = a.get("record") if a.get("record") is Dictionary else {}
		if not (a.get("relic_hunter") == true or str(rec.get("archetype", "")) in ["hunter", "treasure", "ambitious"]):
			continue
		a.brain.walk_to(t.global_position, 40.0)
		a.add_aggro(t, 50.0)
		a.set_meta("act_rival", q.id)
		L["rival"] = a
		Events.notify.emit("Соперник-охотник %s тоже идёт по следу!" % a.display_name, Color(1.0, 0.7, 0.4))
		return

# ------------------------------------------------------------------ search / parts
func _spawn_parts(q: Dictionary, df: Dictionary, o: Dictionary, L: Dictionary, kind: String) -> void:
	var area: Array = o.area
	var c := _v3(area)
	var qid: String = q.id
	var label: String = str(df.get("label", df.get("part", "Подобрать")))
	for i in int(o.need) - int(o.cur):
		var p := _around(c, 3.0, float(area[2]) * 0.85)
		L.objs.append(_obj_at(p, "item", label, func(_a = null): _pick(qid, kind)))
		if i % 2 == 0 and not df.get("no_foes", false):
			var g := _foe(df, _around(p, 2.5, 4.5))
			if g:
				L.actors.append(g)

func _pick(qid: String, kind: String) -> void:
	var q: Dictionary = world.quests.by_id(qid)
	if q.is_empty() or world.quests.current_obj(q).get("kind", "") != kind:
		return
	var df: Dictionary = df_of(str(q.act))
	if str(df.get("part_item", "")) != "":
		var it: Dictionary = ItemDB.create(str(df.part_item), 0, 1)
		it.qty = 2
		pl().data.inv.add(it)
	var o0: Dictionary = world.quests.current_obj(q)
	var need: int = int(o0.get("need", 1))
	var got: int = int(o0.get("cur", 0)) + 1
	world.quests.advance(q, kind)
	Events.notify.emit("%s — %d/%d" % [str(df.get("label", df.get("part", "Найдено"))), got, need], Color(0.85, 1.0, 0.7))
	if q.get("state", "") != "active" or not live.has(qid):
		return
	var nk: String = world.quests.current_obj(q).get("kind", "")
	if nk == "kill_marked" and df.core == "search":
		_ambush(q, df, live[qid])
	elif nk == "activate":
		_spawn_device(q, df, live[qid])

func _ambush(q: Dictionary, df: Dictionary, L: Dictionary) -> void:
	var o: Dictionary = world.quests.current_obj(q)
	for i in int(o.need) - int(o.cur):
		var e := _foe(df, _around(pl().global_position, 9.0, 13.0), 1)
		if e:
			_mark(e, q.id, "marked")
			e.add_aggro(pl(), 80.0)
			L.actors.append(e)
	Events.banner.emit("Охрана проснулась!", "Отбейтесь, чтобы уйти с находками.", Color(1.0, 0.55, 0.35))

# ------------------------------------------------------------------ clear
func _spawn_marked(q: Dictionary, df: Dictionary, p: Vector3, L: Dictionary) -> Actor:
	var e := _foe(df, p)
	if e == null:
		return null
	_mark(e, q.id, "marked")
	if df.get("spell_only", false):
		e.display_name = "Страж пепла"
		world.spawner.name_tag(e, Color(1.0, 0.55, 0.25))
	L.actors.append(e)
	return e

func _spawn_commander(q: Dictionary, df: Dictionary, L: Dictionary) -> void:
	var o: Dictionary = world.quests.current_obj(q)
	if o.get("kind", "") != "act_kill":
		return
	var c := _foe(df, _v3(q.spot), 3)
	if c == null:
		return
	c.elite = true
	c.display_name = "Командир · " + c.display_name
	c.hunting_player = true
	c.add_aggro(pl(), 90.0)
	world.spawner.name_tag(c, Color(1.0, 0.4, 0.3))
	o["target_id"] = c.actor_id
	_mark(c, q.id, "target")
	L.actors.append(c)
	L["target"] = c
	Events.banner.emit("Выходит командир", c.display_name, Color(1.0, 0.5, 0.4))

# ------------------------------------------------------------------ activate
func _device_pos(q: Dictionary, idx: int) -> Vector3:
	var c := _v3(q.spot)
	if int(df_of(str(q.act)).dev_n) <= 1:
		return c
	var a := TAU * float(idx) / 3.0 + 0.4
	var p := c + Vector3(cos(a), 0, sin(a)) * ZONE_GAP
	p.y = world.ground_height(p)
	return p

func _dev_index(q: Dictionary) -> int:
	var df: Dictionary = df_of(str(q.act))
	var o: Dictionary = world.quests.current_obj(q)
	return clampi(int(o.get("cur", 0)) / int(df.secs), 0, int(df.dev_n) - 1)

func _spawn_device(q: Dictionary, df: Dictionary, L: Dictionary) -> void:
	var o: Dictionary = world.quests.current_obj(q)
	if o.get("kind", "") != "activate":
		return
	var idx := _dev_index(q)
	var p := _device_pos(q, idx)
	o["pos"] = [p.x, p.z]
	var qid: String = q.id
	var dev := _obj_at(p, "generator", "Запустить: %s" % df.device, func(_a = null): _start_device(qid))
	L.objs.append(dev)
	L["device"] = dev
	L["dev_idx"] = idx
	L["charging"] = false
	var zone := _ring(p, DEVICE_R, Color(0.45, 0.85, 1.0) if not df.get("zone_dmg", false) else Color(0.85, 0.5, 1.0))
	L.objs.append(zone)
	L["zone"] = zone
	if int(df.dev_n) > 1:
		o["text"] = "%s %d/%d: запустить и стоять в зоне" % [df.device, idx + 1, int(df.dev_n)]
	Events.quest_updated.emit(q)

func _start_device(qid: String) -> void:
	var q: Dictionary = world.quests.by_id(qid)
	if q.is_empty() or not live.has(qid):
		return
	var L: Dictionary = live[qid]
	if L.get("charging", false):
		return
	L.charging = true
	L.wave_t = 3.0
	var df: Dictionary = df_of(str(q.act))
	VFX.ring(L.device.global_position if is_instance_valid(L.device) else pl().global_position, DEVICE_R, Color(0.6, 0.9, 1.0), 0.8)
	Audio.play_sfx("portal_open", pl().global_position)
	Events.notify.emit("%s запущен — держитесь в зоне!" % df.device, Color(0.6, 0.9, 1.0))

# ------------------------------------------------------------------ expedition
func _enter_expedition(qid: String) -> void:
	var q: Dictionary = world.quests.by_id(qid)
	if q.is_empty() or world.dimension != "":
		return
	var df: Dictionary = df_of(str(q.act))
	world.quests.advance(q, "portal")
	var ret: Vector3 = pl().global_position + Vector3(4, 0, 0)
	world.enter_dimension(str(df.theme), {"expedition": true, "return_pos": ret, "act_q": qid, "portal_name": df.name})

# ================================================================== ticking
func _process(delta: float) -> void:
	if Game.mode != "world" or world == null or pl() == null or not is_instance_valid(pl()) or d.is_empty():
		return
	_t += delta
	if _t < 0.25:
		return
	var dt := _t
	_t = 0.0
	# finished / abandoned / failed quests lose their live content
	for qid in live.keys():
		var qq: Dictionary = world.quests.by_id(qid)
		if qq.is_empty():
			_clear_live(qid)
	if world.dimension != "":
		return
	for q in world.quests.active().duplicate():
		if not q.has("act"):
			continue
		if not live.has(q.id):
			_build_live(q)
		if live.has(q.id):
			_tick(q, live[q.id], dt)

func _tick(q: Dictionary, L: Dictionary, dt: float) -> void:
	var df: Dictionary = df_of(str(q.act))
	var o: Dictionary = world.quests.current_obj(q)
	var kind: String = o.get("kind", "")
	match str(df.core):
		"duel":
			_tick_duel(q, df, L, o, dt)
		"defend":
			_tick_defend(q, df, L, o, dt)
		"activate":
			if kind == "activate":
				_tick_device(q, df, L, o, dt)
		"clear":
			if kind == "kill_marked" and _alive(L.actors) == 0 and int(o.cur) < int(o.need):
				# lost track (despawned): bring back the rest
				for i in int(o.need) - int(o.cur):
					_spawn_marked(q, df, _around(_v3(q.spot), 3.0, 12.0), L)
	if kind == "act_kill" and str(df.core) == "hunt" and L.get("target") != null and not is_instance_valid(L.target):
		L.erase("target")       # despawned with the chunk: rebuild it at the revealed place
		_reveal(q, df, L)

func _tick_duel(q: Dictionary, df: Dictionary, L: Dictionary, o: Dictionary, dt: float) -> void:
	var spot := _v3(q.spot)
	var p: Vector3 = pl().global_position
	var opp = L.get("opp")
	var fighting: bool = opp != null and is_instance_valid(opp) and not opp.is_dead and opp.get_meta("act_role", "") == "duel" and not opp.get("yielding")
	if fighting:
		# a bot entrant walks in first
		if opp.has_meta("act_bot") and opp.team != "duel":
			if opp.global_position.distance_to(spot) < RING_R - 2.0:
				_arm_opponent(opp)
			else:
				L.bot_wait = float(L.get("bot_wait", 0.0)) + dt
				if float(L.bot_wait) > 30.0:
					opp.remove_meta("act_role")
					L.erase("opp")
					L.next_t = 1.0
				elif opp.brain.goal != "travel":
					opp.brain.walk_to(spot, 20.0)
			return
		if opp.hp <= opp.max_hp * 0.25:
			_yield(q, df, L, opp)
			return
		if Vector2(p.x, p.z).distance_to(Vector2(spot.x, spot.z)) > RING_R + 3.0:
			L.out_t = float(L.out_t) + dt
			if float(L.out_t) > 1.0 and int(float(L.out_t) * 4.0) % 8 == 0:
				Events.notify.emit("Вернитесь на ристалище! (%d с)" % maxi(0, 6 - int(L.out_t)), Color(1.0, 0.6, 0.4))
			if float(L.out_t) > 6.0:
				world.quests._fail(q, "Вы покинули ристалище — поражение.")
		else:
			L.out_t = 0.0
		return
	if int(o.get("cur", 0)) >= int(o.get("need", 1)) or o.get("kind", "") != "duel":
		return
	if Vector2(p.x, p.z).distance_to(Vector2(spot.x, spot.z)) > RING_R + 25.0:
		return          # the next bout starts when the hero is at the ring
	L.next_t = float(L.get("next_t", 3.0)) - dt
	if float(L.next_t) > 0.0:
		return
	L.next_t = 4.0
	L.bot_wait = 0.0
	var rnd: int = int(o.cur) + 1
	var bot = _bot_entrant(q, spot) if rnd == 2 or int(df.rounds) == 1 else null
	if bot != null:
		_mark(bot, q.id, "duel")
		bot.set_meta("act_bot", true)
		bot.set_meta("act_team", bot.team)
		bot.brain.walk_to(spot, 20.0)
		L.opp = bot
		L.actors.append(bot)
		Events.notify.emit("На ристалище выходит %s — известный боец округи!" % bot.display_name, Color(1.0, 0.85, 0.4))
		return
	var op := _around(spot, 5.0, 7.0)
	var ch = world.spawner.spawn_soldier(str(df.fac), str(df.unit), op, _lvl() + rnd - 1 + int(df.get("lvl_add", 0)))
	if ch == null:
		return
	ch.display_name = "%s · %s (%d/%d)" % [("Дуэлянт" if int(df.rounds) == 1 else "Рыцарь турнира"), ch.display_name, rnd, int(df.rounds)]
	ch.home = spot
	_mark(ch, q.id, "duel")
	world.spawner.name_tag(ch, Color(1.0, 0.75, 0.3))
	_arm_opponent(ch)
	L.opp = ch
	L.actors.append(ch)
	Events.notify.emit("Поединок %d из %d!" % [rnd, int(df.rounds)], Color(1.0, 0.85, 0.4))

func _arm_opponent(ch) -> void:
	ch.team = "duel"
	ch.hunting_player = true
	ch.add_aggro(pl(), 900.0)       # a personal duel, whatever the relations

## §12: a known fighter of the area (a legend bot near the ring) enters the lists.
func _bot_entrant(q: Dictionary, spot: Vector3):
	for a in Game.actors_near(spot, 90.0):
		if not is_instance_valid(a) or a.is_dead or a.get("role") != "bot" or a.get("brain") == null or not a.brain.has_method("walk_to"):
			continue
		if Game.is_enemy(a, pl()) or a.has_meta("act_q") or a.get("hunting_player") or absi(int(a.level) - int(pl().level)) > 4:
			continue
		# a wounded fighter does not enter the lists: below the yield line (25 %)
		# it would give up on its first step into the ring — a free win
		if a.hp < a.max_hp * 0.7 or a.get("yielding") == true or a.has_meta("venture_rift") or a.has_meta("escorting"):
			continue
		return a
	return null

func _yield(q: Dictionary, df: Dictionary, L: Dictionary, opp) -> void:
	opp.hunting_player = false
	opp.aggro.clear()
	pl().aggro.erase(opp.actor_id)
	opp.team = str(opp.get_meta("act_team", "f_" + str(df.fac)))
	opp.heal(opp.max_hp * 0.3)
	if opp.has_method("start_yield"):
		opp.start_yield()
	VFX.text(opp.chest() + Vector3(0, 0.6, 0), "Сдаюсь! Ты сильнее.", Color(1.0, 0.9, 0.6))
	opp.remove_meta("act_role")
	if opp.has_meta("act_bot"):
		opp.remove_meta("act_bot")
		opp.remove_meta("act_q")
		Chronicle.record("duel", [pl(), opp], {"pos_v3": opp.global_position, "extra": {"winner": Profile.char.name}})
	L.erase("opp")
	L.out_t = 0.0
	world.quests.advance(q, "duel")

func _tick_defend(q: Dictionary, df: Dictionary, L: Dictionary, o: Dictionary, dt: float) -> void:
	var spot := _v3(q.spot)
	var p: Vector3 = pl().global_position
	var prot: Array = L.get("protect", [])
	for n in prot:
		if is_instance_valid(n) and not n.is_dead and n.get("brain") != null and n.brain.has_method("hold"):
			n.brain.hold(1.0)        # they hide behind the hero instead of scattering
	var inside: bool = Vector2(p.x, p.z).distance_to(Vector2(spot.x, spot.z)) <= DEFEND_R
	if not inside:
		return
	L.wave_t = float(L.wave_t) - dt
	if float(L.wave_t) <= 0.0 and _alive(L.actors) - _alive(prot) < 7:
		L.wave_t = 14.0
		L.waves = int(L.waves) + 1
		var foes: Array = []
		for i in 2 + mini(2, int(L.waves) / 2):
			var e := _foe(df, _around(spot, 24.0, 28.0))
			if e == null:
				continue
			var victim = prot[randi() % prot.size()] if not prot.is_empty() else pl()
			if is_instance_valid(victim) and not victim.is_dead:
				e.add_aggro(victim, 80.0)
			e.add_aggro(pl(), 40.0)
			_mark(e, q.id, "raider")
			L.actors.append(e)
			foes.append(e)
		Events.notify.emit("Волна %d идёт на %s!" % [int(L.waves), str(df.protect).to_lower() + "ей"], Color(1.0, 0.6, 0.4))
		_call_helpers(q, spot, foes, L)
	L.acc = float(L.acc) + dt
	if float(L.acc) >= 1.0:
		var s := int(L.acc)
		L.acc = float(L.acc) - s
		world.quests.advance(q, "protect", s)

## §12: friendly bots nearby come to defend.
func _call_helpers(q: Dictionary, spot: Vector3, foes: Array, L: Dictionary) -> void:
	var helpers: Array = L.get("helpers", [])
	if helpers.size() >= 2:
		for h in helpers:
			if is_instance_valid(h) and not h.is_dead:
				for e in foes:
					h.add_aggro(e, 30.0)
		return
	for a in Game.actors_near(spot, 110.0):
		if helpers.size() >= 2:
			break
		if not is_instance_valid(a) or a.is_dead or a.get("role") != "bot" or a.get("brain") == null or not a.brain.has_method("walk_to"):
			continue
		if Game.is_enemy(a, pl()) or a in helpers or a.has_meta("act_q"):
			continue
		var rec: Dictionary = a.get("record") if a.get("record") is Dictionary else {}
		if str(rec.get("archetype", "")) in ["cautious", "opportunist"] or a.hp < a.max_hp * 0.5:
			continue           # character and condition decide who answers the call
		a.brain.walk_to(spot, 25.0)
		for e in foes:
			a.add_aggro(e, 30.0)
		helpers.append(a)
		Events.notify.emit("%s спешит на помощь защитникам!" % a.display_name, Color(0.6, 1.0, 0.7))
	L["helpers"] = helpers

func _tick_device(q: Dictionary, df: Dictionary, L: Dictionary, o: Dictionary, dt: float) -> void:
	if L.get("device") == null or not is_instance_valid(L.device):
		if int(L.get("dev_idx", -1)) != _dev_index(q) or L.get("device") != null:
			L.erase("device")
			_spawn_device(q, df, L)
		return
	if not L.get("charging", false):
		return
	var dp: Vector3 = L.device.global_position
	var p: Vector3 = pl().global_position
	var inside: bool = Vector2(p.x, p.z).distance_to(Vector2(dp.x, dp.z)) <= DEVICE_R
	# waves come while the device works
	L.wave_t = float(L.wave_t) - dt
	if float(L.wave_t) <= 0.0 and _alive(L.actors) < 6:
		L.wave_t = 10.0
		for i in 2:
			var e := _foe(df, _around(dp, 16.0, 20.0))
			if e:
				e.add_aggro(pl(), 60.0)
				L.actors.append(e)
	# an unstable zone burns whoever stands in it
	if df.get("zone_dmg", false) and inside:
		L["burn_t"] = float(L.get("burn_t", 0.0)) + dt
		if float(L.burn_t) >= 2.0:
			L.burn_t = 0.0
			pl().take_damage({"amount": pl().max_hp * 0.025, "dtype": "lightning", "melee": false, "knock": 0.0, "status": {}})
			VFX.burst(p + Vector3(0, 1, 0), Color(0.8, 0.5, 1.0), 6, 0.3)
	if not inside:
		if not L.get("warned", false):
			L.warned = true
			Events.notify.emit("Вернитесь в зону устройства — без вас процесс стоит!", Color(1.0, 0.6, 0.4))
		return
	L.warned = false
	L.acc = float(L.acc) + dt
	if float(L.acc) < 1.0:
		return
	var s := int(L.acc)
	L.acc = float(L.acc) - s
	var before := _dev_index(q)
	world.quests.advance(q, "activate", s)
	if q.get("state", "") != "active":
		VFX.ring(dp, DEVICE_R + 2.0, Color(0.6, 1.0, 0.8), 1.0)
		return
	if _dev_index(q) != before:
		# this stabilizer is done: the next one appears
		VFX.ring(dp, DEVICE_R + 2.0, Color(0.6, 1.0, 0.8), 1.0)
		Events.notify.emit("%s %d/%d стабилизирован." % [df.device, before + 1, int(df.dev_n)], Color(0.6, 1.0, 0.8))
		if is_instance_valid(L.zone):
			L.zone.queue_free()
		L.device.queue_free()
		L.erase("device")
		_spawn_device(q, df, L)

# ================================================================== hooks
func _by_player(killer) -> bool:
	var k = killer
	if k != null and is_instance_valid(k) and k.get("owner_actor") != null and is_instance_valid(k.owner_actor):
		k = k.owner_actor
	return k != null and is_instance_valid(k) and k.is_player

func _on_killed(victim, killer) -> void:
	if victim == null or not is_instance_valid(victim) or not victim.has_meta("act_q"):
		return
	var qid: String = str(victim.get_meta("act_q"))
	var role: String = str(victim.get_meta("act_role", ""))
	var q: Dictionary = world.quests.by_id(qid)
	if q.is_empty() or q.get("state", "") != "active":
		return
	var df: Dictionary = df_of(str(q.act))
	var L: Dictionary = live.get(qid, {"actors": [], "objs": []})
	match role:
		"target":
			if _by_player(killer):
				world.quests.advance(q, "act_kill")
			else:
				var who: String = killer.display_name if killer != null and is_instance_valid(killer) else "кто-то другой"
				world.quests._fail(q, "Добычу перехватил %s." % who)
				if killer != null and is_instance_valid(killer) and killer.get("record") is Dictionary and killer.record.size() > 0:
					killer.record.renown = float(killer.record.get("renown", 0.0)) + 8.0
					Chronicle.record("hunt_won", [killer], {"pos_v3": victim.global_position, "extra": {"quarry": victim.display_name}})
		"marked":
			var ok := true
			if df.get("spell_only", false) and str(victim.get("last_hit_school")) == "":
				ok = false
				Events.notify.emit("Страж собирается из пепла — его упокоит только магия!", Color(1.0, 0.6, 0.35))
			elif df.has("prototype") and (not _by_player(killer) or int(pl().weapon().get("uid", -2)) != int(q.get("proto_uid", -1))):
				ok = false
				Events.notify.emit("Не засчитано: победа без опытного образца в руке.", Color(1.0, 0.7, 0.4))
			if ok:
				world.quests.advance(q, "kill_marked")
				if q.get("state", "") == "active" and world.quests.current_obj(q).get("kind", "") == "act_kill" and live.has(qid):
					_spawn_commander(q, df, live[qid])
			elif live.has(qid):
				var p: Vector3 = victim.global_position
				var vq: String = qid
				get_tree().create_timer(3.0, false).timeout.connect(func():
					var q2: Dictionary = world.quests.by_id(vq)
					if not q2.is_empty() and live.has(vq):
						var e := _spawn_marked(q2, df_of(str(q2.act)), p, live[vq])
						if e:
							e.add_aggro(pl(), 60.0)
							VFX.burst(e.chest(), Color(1.0, 0.5, 0.2), 14, 0.4))
		"protect":
			q["lost"] = int(q.get("lost", 0)) + 1
			var left: int = int(df.protect_n) - int(q.lost)
			q.reward.gold = int(float(q.get("base_gold", q.reward.gold)) * maxf(0.0, float(left)) / float(df.protect_n))
			q.reward_text = world.quests._reward_text(q.reward)
			if left <= 0:
				world.quests._fail(q, "Погибли все, кого вы защищали.")
			else:
				Events.notify.emit("%s погиб. Осталось: %d" % [str(df.protect), left], Color(1.0, 0.5, 0.4))
		"duel":
			if L.get("opp") == victim:
				L.erase("opp")
			world.quests.advance(q, "duel")
			world.factions.add_rep(str(df.fac), -15.0, "соперник убит, а не повержен")
			Events.notify.emit("Бесчестная победа: соперника полагалось довести до сдачи.", Color(1.0, 0.55, 0.4))

func _on_quest_completed(q: Dictionary) -> void:
	if not q.has("act"):
		return
	var id: String = str(q.act)
	d.last[id] = Game.day()
	stat(id).done = int(stat(id).done) + 1
	d.done_total = int(d.done_total) + 1
	_clear_live(str(q.id))
	if FactionOps.inst != null and FactionOps.inst.world == world:
		var m: String = world.factions.member_of()
		var df: Dictionary = df_of(id)
		if m != "" and m == str(df.get("fac", "")):
			FactionOps.inst.fac(m).quests = int(FactionOps.inst.fac(m).get("quests", 0)) + 1
			FactionOps.inst.on_rep_gained(m)
	Chronicle.record("activity_done", [pl()], {"extra": {"activity": df_of(id).get("name", id)}})
	if int(d.done_total) >= 10:
		Profile.unlock("era_activities_10")

func _on_chronicle(ev: Dictionary) -> void:
	if ev.get("type", "") != "rift_cleared" or not "player" in ev.get("actors", []):
		return
	if world.dim_node == null or not is_instance_valid(world.dim_node):
		return
	var qid: String = str(world.dim_node.opts.get("act_q", ""))
	if qid == "":
		return
	var q: Dictionary = world.quests.by_id(qid)
	if not q.is_empty():
		world.quests.advance(q, "act_rift")

func _on_player_died() -> void:
	# a duel is lost when the hero falls; other activities wait for the respawn
	for q in world.quests.active().duplicate():
		if q.has("act") and str(df_of(str(q.act)).get("core", "")) == "duel":
			world.quests._fail(q, "Вы пали на ристалище.")

## Abandoned / failed weapon trials take the prototype back.
func on_quest_gone(q: Dictionary) -> void:
	if q.has("proto_uid") and q.get("state", "") != "done":
		pl().data.inv.remove(int(q.proto_uid))
		pl().refresh_gear()
