class_name WMHunt
extends RefCounted
## WORLD MIND 2.0 §8–§9, §15, §28 — the Player Hunt.
##
## A hunt needs a REASON (a crime, a hostile faction, a defeated leader, a
## rare artifact, unusual magic, loud fame…); strength alone earns respect,
## not hunters. Every hunt goes through ten stages, kept in the save:
##   1 Причина → 2 Слухи → 3 Оценка угрозы → 4 Назначен охотник →
##   5 Подготовка → 6 Поиск следов → 7 Перехват → 8 Столкновение →
##   9 Последствия → 10 Завершение.
## The hunter is a person with a name and a body; he travels abstractly
## (4000 m a day) from his employer's town along the hero's REAL trail and
## appears only when close: at least 55 m away, outside towns, out of the
## blue — never behind the hero's back out of thin air. The employer's
## estimate of the hero (known power, which can be wrong) decides who is
## sent: an underestimated hero gets an ordinary hunter, a feared one gets a
## specialist — or nobody agrees to take the contract. Counter-mechanics
## (anti-magic, resistance, mobility, shields) instead of inflated health.
## Hunters are never duplicated: one record per hunter, one body at a time.

static var stats := {"opened": 0, "declined": 0, "upgraded": 0, "materialized": 0, "won": 0, "lost": 0, "escaped": 0, "spared": 0, "cross": 0, "omens": 0}

const ALIAS := {"stalker": "antimage", "squad": "mercs", "quantum": "temporal"}
## what an employer believes each kind of hunter can handle (known tier)
const CAP := {"mercs": 2.5, "tracker": 2.0, "antimage": 3.6, "battlemage": 3.4, "duelist": 4.0, "artifact": 3.0, "necro": 3.5, "mech": 4.0, "temporal": 4.6, "divine": 5.2}
const UPGRADE := {"mercs": "duelist", "tracker": "antimage", "artifact": "duelist", "battlemage": "antimage", "necro": "antimage", "antimage": "temporal", "duelist": "temporal", "mech": "temporal"}
## game days spent in each stage before the next one (6 and 7 depend on distance)
const STAGE_DAYS := [0.0, 0.03, 0.08, 0.08, 0.04, 0.08, 0.0, 0.0, 0.0, 0.05, 0.0]
const TRAVEL_M_PER_DAY := 4000.0
const SPAWN_MIN := 55.0
const INTERCEPT_R := 320.0
const MAX_ACTIVE := {"on": 2, "limited": 1, "off": 0}

var wm
var world
var live := {}          # hunt id -> {actors, leader, t, far_t, talked}
var _omen_t := {}

func _init(m) -> void:
	wm = m
	world = m.world
	Events.actor_killed.connect(_on_killed)
	Events.player_died.connect(_on_player_died)

func pl():
	return wm.pl()

func hunts() -> Dictionary:
	return wm.g.hunts

func setting() -> String:
	return wm.setting("wm_hunt", "on")

func active_list() -> Array:
	var out: Array = []
	for hid in hunts():
		var h: Dictionary = hunts()[hid]
		if str(h.get("status", "")) == "active":
			out.append(h)
	return out

func active_count() -> int:
	return active_list().size()

## Pace: an intercept close by makes the world tense.
func tension() -> bool:
	for h in active_list():
		if int(h.stage) in [6, 7] and int(h.era) == Profile.current_era and _dist_to_hero(h) < 900.0:
			return true
		if int(h.stage) == 8:
			return true
	return false

func _dist_to_hero(h: Dictionary) -> float:
	var p: Vector3 = pl().global_position
	return Vector2(float(h.pos[0]), float(h.pos[1])).distance_to(Vector2(p.x, p.z))

static func kind_of(k: String) -> String:
	return str(ALIAS.get(k, k))

## May a contract of this kind be opened now? {ok, why}
func can_contract(kind: String, c: Dictionary) -> Dictionary:
	var k := kind_of(kind)
	var st := setting()
	if st == "off":
		return {"ok": false, "why": "личная охота отключена в настройках"}
	if active_count() >= int(MAX_ACTIVE.get(st, 2)):
		return {"ok": false, "why": "охот уже достаточно"}
	if st == "limited" and Game.game_time - float(wm.g.get("hunt_last", -99.0)) < 2.0:
		return {"ok": false, "why": "ограниченная охота: перерыв"}
	var d: Dictionary = DBWorldMind.HUNTERS.get(k, {})
	if d.is_empty():
		return {"ok": false, "why": "нет такого охотника"}
	var era: int = int(c.get("era", Profile.current_era))
	if era < int(d.eras[0]) or era > int(d.eras[1]):
		return {"ok": false, "why": "в этой эпохе таких нет"}
	for h in active_list():
		if str(h.kind) == k:
			return {"ok": false, "why": "такой охотник уже идёт"}
	return {"ok": true, "why": ""}

func _employer(fac: String) -> String:
	if fac != "":
		return fac
	var hf: String = wm._hostile_faction()
	if hf != "":
		return hf
	var fs: Array = DBEras.factions_of(Profile.current_era)
	for f in fs:
		if str(DBEras.faction(f).get("style", "")) == "rogue":
			return f
	return str(fs[0]) if not fs.is_empty() else ""

func _home_of(fac: String) -> Vector2:
	# the employer's town: one of its settlements, else the farthest known town
	if world.gen != null:
		var best = null
		var bd := -1.0
		for s in world.gen.settlements:
			var own: String = world.factions.settlement_owner(str(s.id)) if world.factions else ""
			var d: float = Vector2(s.pos.x, s.pos.y).distance_to(Vector2(pl().global_position.x, pl().global_position.z))
			if own == fac and d > bd:
				bd = d
				best = s
		if best == null:
			for s in world.gen.settlements:
				var d2: float = Vector2(s.pos.x, s.pos.y).distance_to(Vector2(pl().global_position.x, pl().global_position.z))
				if d2 > bd:
					bd = d2
					best = s
		if best != null:
			return Vector2(best.pos.x, best.pos.y)
	return Vector2(pl().global_position.x + 1500.0, pl().global_position.z)

## Stage 1: a contract is opened for a reason.
func open_contract(kind: String, reason: String, sid: String, fac := "") -> bool:
	var k := kind_of(kind)
	var c: Dictionary = wm.context()
	var ok: Dictionary = can_contract(k, c)
	if not ok.ok:
		return false
	if not DBWorldMind.HUNT_REASONS.has(reason):
		reason = "fame"
	wm.g.hunt_seq = int(wm.g.hunt_seq) + 1
	var hid := "hunt_%d" % int(wm.g.hunt_seq)
	var emp := _employer(fac)
	var home := _home_of(emp)
	var h := {"id": hid, "kind": k, "reason": reason, "sid": sid, "fac": emp, "era": Profile.current_era, "stage": 1, "since": Game.game_time,
		"pos": [home.x, home.y], "status": "active", "rec": "", "name": "", "lvl": 0, "est": 0.0, "notes": [], "escalated": 0, "day0": Game.game_time}
	hunts()[hid] = h
	wm.g.hunt_last = Game.game_time
	stats.opened += 1
	_note(h, "Причина: %s." % DBWorldMind.HUNT_REASONS[reason])
	wm.consequence(sid, "Открыта охота: %s (%s)." % [DBWorldMind.HUNTERS[k].name, DBWorldMind.HUNT_REASONS[reason]], "hunt")
	return true

## Cross-era threat (§15): a time traveller follows the hero's trace through
## the eras. It skips the rumours — it arrives through a visible rift.
func open_cross(sid: String) -> bool:
	if setting() == "off":
		return false
	for h in active_list():
		if str(h.kind) == "temporal":
			return false
	var ok := open_contract("temporal", "balance", sid, "chronowalkers" if "chronowalkers" in DBEras.factions_of(Profile.current_era) else "")
	if not ok:
		return false
	var h: Dictionary = hunts()["hunt_%d" % int(wm.g.hunt_seq)]
	h.stage = 4
	h.cross = true
	h.since = Game.game_time
	var p: Vector3 = pl().global_position
	h.pos = [p.x + 900.0, p.z + 900.0]      # «somewhere in the seams of time» — no road to walk
	stats.cross += 1
	_note(h, "След силы героя виден сквозь эпохи.")
	_assign(h)                              # stage 4: a named traveller, one record
	return true

## Deeds that can become a REASON for a hunt (§8) — strength alone is not one.
##   crime  — innocents killed: the town's faction puts a price on the hero;
##   leader — repeated humiliating victories over the era's great foes draw
##            duelists who want that fame for themselves.
func on_deed(kind: String, at: Vector3) -> void:
	if not wm.g.has("deed_n"):
		wm.g["deed_n"] = {}
	var dc: Dictionary = wm.g.deed_n
	dc[kind] = int(dc.get(kind, 0)) + 1
	if setting() == "off" or Game.game_time - float(wm.g.get("hunt_last", -99.0)) < 1.5:
		return
	var c: Dictionary = wm.context()
	match kind:
		"crime":
			if int(dc.crime) >= 2:
				var owner := ""
				var near: Array = wm._nearest_settlements(at, 1)
				if not near.is_empty() and world.factions:
					owner = world.factions.settlement_owner(str(near[0][1].id))
				if can_contract("mercs", c).ok and open_contract("mercs", "hostile_rep", "crime", owner):
					dc.crime = 0
		"leader":
			if int(dc.leader) >= 3 and can_contract("duelist", c).ok and open_contract("duelist", "leader", "leader"):
				dc.leader = 0

func _note(h: Dictionary, t: String) -> void:
	h.notes.append({"day": snappedf(Game.game_time, 0.01), "stage": int(h.stage), "text": t})
	while h.notes.size() > 14:
		h.notes.pop_front()

func stage_name(h: Dictionary) -> String:
	return DBWorldMind.HUNT_STAGES[clampi(int(h.stage), 0, 10)]

# =================================================================== world tick
func tick_world(dt: float) -> void:
	if pl() == null or not is_instance_valid(pl()):
		return
	var now := Game.game_time
	for h in active_list():
		if int(h.era) != Profile.current_era:
			continue           # a hunter of another era waits there (or crosses as a temporal one)
		var stage := int(h.stage)
		if stage < 6 and stage >= 1:
			if now - float(h.since) >= float(STAGE_DAYS[stage]):
				_advance(h)
		elif stage == 6:
			_travel(h)
		elif stage == 7:
			_try_intercept(h)
		elif stage == 8:
			_tick_encounter(h, dt)
		elif stage == 9:
			if now - float(h.since) >= float(STAGE_DAYS[9]):
				_set_stage(h, 10)
				h.status = str(h.get("result", "done"))
				_note(h, "Охота завершена.")

func _set_stage(h: Dictionary, s: int) -> void:
	h.stage = s
	h.since = Game.game_time

func _advance(h: Dictionary) -> void:
	var stage := int(h.stage)
	var d: Dictionary = DBWorldMind.HUNTERS[str(h.kind)]
	match stage:
		1:
			_set_stage(h, 2)
			_note(h, "Слухи о контракте разошлись по тавернам.")
			wm.say("Ходят слухи: за вами объявлена охота (%s)." % DBWorldMind.HUNT_REASONS.get(str(h.reason), "?"), Color(1.0, 0.6, 0.45), true)
		2:
			_set_stage(h, 3)
			# what the employer KNOWS — it can be wrong either way
			var est: float = wm.known_by_faction(str(h.fac))
			if est <= 0.01:
				est = wm.known_here()
			h.est = snappedf(est, 0.1)
			_note(h, "Заказчик оценивает угрозу: %s." % WMPower.tier_name(clampi(roundi(est), 1, 5)))
		3:
			var k := str(h.kind)
			var est2 := float(h.est)
			if est2 > float(CAP.get(k, 3.0)) + 0.8:
				var up := str(UPGRADE.get(k, ""))
				var upd: Dictionary = DBWorldMind.HUNTERS.get(up, {})
				if up != "" and not upd.is_empty() and Profile.current_era >= int(upd.eras[0]) and Profile.current_era <= int(upd.eras[1]) and est2 <= float(CAP.get(up, 4.0)) + 0.8:
					_note(h, "%s отказались: слишком опасно. Нанят специалист: %s." % [DBWorldMind.HUNTERS[k].name, upd.name])
					h.kind = up
					stats.upgraded += 1
				else:
					_note(h, "Никто не взялся за контракт: о герое рассказывают страшное.")
					h.status = "declined"
					stats.declined += 1
					wm.consequence(str(h.sid), "Охота сорвалась: наёмники отказались от контракта на вас.", "hunt")
					return
			_set_stage(h, 4)
			_assign(h)
		4:
			_set_stage(h, 5)
			_note(h, "Подготовка: %s." % _counter_text(h))
		5:
			_set_stage(h, 6)
			_note(h, "Охотник вышел на след.")

## Stage 4: a named person takes the contract (one record, never duplicated).
func _assign(h: Dictionary) -> void:
	var d: Dictionary = DBWorldMind.HUNTERS[str(h.kind)]
	var est := float(h.est)
	# matched to what the employer believes, not to the hero's real power
	var add: int = clampi(roundi(est - 2.0), 0, 4)
	h.lvl = world.spawner.level_near_player(add)
	var nm: String = DBActors.rand_name(Profile.current_era, false, Game.rng)
	h.name = nm
	var body: String = str(d.body[clampi(Profile.current_era, 0, 4)])
	var r := Rivals.create("%s %s" % [{"duelist": "Дуэлянт", "temporal": "Странник времени"}.get(str(h.kind), "Охотник"), nm], "hunter", body,
		{"level": int(h.lvl), "class_id": "mage" if str(d.style) == "caster" else "warrior", "faction": str(h.fac), "pos": h.pos.duplicate(), "max_returns": 2})
	r.side = "enemy"
	r.hunt = str(h.id)
	h.rec = str(r.id)
	wm.g.hunters[str(r.id)] = str(h.id)
	_note(h, "Назначен охотник: %s, %s ур. %d." % [Rivals.full_name(r), str(d.name).to_lower(), int(h.lvl)])

func _counter_text(h: Dictionary) -> String:
	var d: Dictionary = DBWorldMind.HUNTERS[str(h.kind)]
	var magic: bool = int(wm.g.magic_uses) > 20 or WMPower.weapon_dps(pl()).cat == "staff"
	var t: String = {"anti_magic": "антимагические печати", "resist": "защита от вашей стихии", "mobile": "лёгкая броня и ловкость",
		"shield": "переносной барьер", "stealth": "скрытность", "summon": "запас костей для призыва"}.get(str(d.counter), "обычное снаряжение")
	if magic and str(d.counter) != "anti_magic":
		t += " и амулет против магии"
	if wm.cores != null and wm.cores.ward_known():
		t += ", щитоломные пули против ваших барьеров"
	return t

## Stage 6: travel along the hero's trail (abstract while far away).
func _travel(h: Dictionary) -> void:
	var now := Game.game_time
	if now < float(h.get("rest_until", 0.0)):
		h.last_step = now          # still healing: he stays where he is
		return
	var dt_days: float = clampf(now - float(h.get("last_step", now)), 0.0, 2.0)
	h.last_step = now
	var tgt := Vector2(pl().global_position.x, pl().global_position.z)
	var tr: Array = Rivals.meta().trail
	var cur := Vector2(float(h.pos[0]), float(h.pos[1]))
	if not bool(h.get("cross", false)) and not tr.is_empty() and _dist_to_hero(h) > 1200.0:
		var last: Dictionary = tr.back()
		var seen := Vector2(float(last.x), float(last.z))   # the last place the hero was SEEN
		# once there, the hunter asks around and picks up the fresh trail
		if cur.distance_to(seen) > 60.0 and not bool(h.get("at_seen", false)):
			tgt = seen
		else:
			if not bool(h.get("at_seen", false)):
				h.at_seen = true
				_note(h, "На месте, где героя видели в последний раз, охотник расспросил людей и взял свежий след.")
	var speed: float = TRAVEL_M_PER_DAY * (3.0 if bool(h.get("cross", false)) else 1.0)
	cur = cur.move_toward(tgt, speed * dt_days)
	h.pos = [cur.x, cur.y]
	if _dist_to_hero(h) < INTERCEPT_R:
		_set_stage(h, 7)
		_note(h, "Охотник рядом. Ищет место для перехвата.")

## Stage 7: appear — far, outside towns, never during a cutscene, a menu, a
## boss fight or right after another climax; no second body of a hunter.
func _try_intercept(h: Dictionary) -> void:
	if setting() == "off":
		return
	if _dist_to_hero(h) > INTERCEPT_R * 2.5:
		_set_stage(h, 6)
		return
	if intercept_block(h) != "":
		return
	if CityPeace.inst != null and CityPeace.inst.city_at(pl().global_position, 40.0) != null:
		if not bool(h.get("waits", false)):
			h.waits = true
			_note(h, "Охотник ждёт за городской стеной.")
		return
	if bool(h.get("cross", false)) and not _omen_t.has(str(h.id)):
		_omen_t[str(h.id)] = Time.get_ticks_msec()
		stats.omens += 1
		var at := _spawn_point(h)
		if at == Vector3.INF:
			return
		h.portal = [at.x, at.z]
		VFX.ring(at + Vector3(0, 0.2, 0), 4.0, Color(0.4, 0.9, 1.0), 8.0)
		VFX.flash(at + Vector3(0, 1.5, 0), Color(0.4, 0.9, 1.0), 1.5, 6.0)
		Events.banner.emit("Воздух дрожит", "Вдали открывается разлом — из него кто-то выходит.", Color(0.4, 0.9, 1.0))
		return
	if bool(h.get("cross", false)) and Time.get_ticks_msec() - int(_omen_t[str(h.id)]) < 8000:
		return
	materialize(h)

## Why the hunter does not step out right now ("" = nothing stops him): one scene at a time.
func intercept_block(h: Dictionary) -> String:
	if setting() == "off":
		return "охоты выключены"
	if live.has(str(h.id)) or _materialized_count() > 0:
		return "уже идёт встреча с охотником"
	var why: String = wm.busy_reason()
	if why != "":
		return why
	if wm.pace in ["climax", "danger"]:
		return "мир в напряжённой фазе (%s)" % str(wm.pace)
	if wm.since_climax < 90.0:
		return "недавно была кульминация"
	if wm._pending_interest():
		return "к герою уже идут с другим делом"
	return ""

func _materialized_count() -> int:
	var n := 0
	for hid in live:
		n += 1
	return n

## Out of sight: at least 55 m away, in the direction the hunter came from,
## not inside a town, preferably behind cover from the camera.
func _spawn_point(h: Dictionary) -> Vector3:
	var p: Vector3 = pl().global_position
	if h.has("portal"):
		var pp := Vector3(float(h.portal[0]), 0, float(h.portal[1]))
		pp.y = world.ground_height(pp)
		return pp
	var from := Vector3(float(h.pos[0]), 0, float(h.pos[1]))
	var dir: Vector3 = (from - p)
	dir.y = 0
	if dir.length() < 1.0:
		dir = Vector3(1, 0, 0).rotated(Vector3.UP, randf() * TAU)
	dir = dir.normalized()
	for i in 16:
		var d2: Vector3 = dir.rotated(Vector3.UP, randf_range(-0.7, 0.7) * float(i) / 3.0)
		var pos: Vector3 = p + d2 * randf_range(SPAWN_MIN + 5.0, SPAWN_MIN + 25.0)
		if not wm.cores.in_bounds(pos):
			continue
		if CityPeace.inst != null and CityPeace.inst.city_at(pos, 20.0) != null:
			continue
		if world.terrain and world.terrain.has_method("force_load_around"):
			world.terrain.force_load_around(pos)
		pos.y = world.ground_height(pos)
		return pos
	return Vector3.INF

## Stage 8: the hunter (and his group) become real actors.
func materialize(h: Dictionary) -> Array:
	var d: Dictionary = DBWorldMind.HUNTERS[str(h.kind)]
	var at := _spawn_point(h)
	if at == Vector3.INF:
		return []
	var r := Rivals.get_rec(str(h.rec))
	if r.is_empty():
		_assign(h)
		r = Rivals.get_rec(str(h.rec))
	if Rivals.inst != null and Rivals.inst.active.has(str(h.rec)) and is_instance_valid(Rivals.inst.active[str(h.rec)]):
		return []          # already in the world: no duplicate
	var era: int = clampi(Profile.current_era, 0, 4)
	var body: String = str(d.body[era])
	var actors: Array = []
	var leader = world.spawner.spawn_enemy(body, at, int(h.lvl))
	if leader == null:
		return []
	Rivals.bind_light(leader, r)
	leader.display_name = Rivals.full_name(r)
	if Rivals.inst != null:
		Rivals.inst.active[str(r.id)] = leader
	actors.append(leader)
	for i in int(d.group) - 1:
		var m = world.spawner.spawn_enemy(body if str(d.style) != "caster" else _ids_minion(), at + Vector3(randf_range(-3, 3), 0, randf_range(-3, 3)), maxi(1, int(h.lvl) - 2))
		if m != null:
			actors.append(m)
	for a in actors:
		a.team = "hunter"
		a.set_meta("wm_hunter", str(h.id))
		a.home = at
		if a is NPC:
			a.hunting_player = str(d.style) != "scout"
		a.set_meta("wm_commit_until", Time.get_ticks_msec() + 30000)
		# he came to speak first (an offer, a challenge, a warning): no shot
		# before that — unless the hero strikes first
		a.set_meta("wm_talk_first", true)
	world.spawner.name_tag(leader, Color(1.0, 0.45, 0.35))
	leader.elite = true
	var mech: Array = []
	match str(d.counter):
		"anti_magic":
			mech = ["anti_magic", "staff_aware"]
		"resist":
			mech = ["resist"]
		"mobile":
			mech = ["mobile"]
		"shield":
			mech = ["shield"]
	if str(d.style) in ["duel", "caster"]:
		mech.append("telegraph")
	# DEFENCE 3.0: a hunter sent after a barrier mage comes prepared: shield-breaking
	# rounds for the whole group, anti-magic for the leader (it dispels a barrier)
	if wm.cores != null and wm.cores.ward_known():
		for a in actors:
			a.set_meta("ward_breaker", true)
		if not "anti_magic" in mech:
			mech.append("anti_magic")
	if not mech.is_empty():
		var ad := WMAdaptive.new()
		ad.setup(leader, mech, false, {})
		leader.add_child(ad)
	live[str(h.id)] = {"actors": actors, "leader": leader, "t": 0.0, "far_t": 0.0, "talked": false, "style": str(d.style)}
	_set_stage(h, 8)
	h.waits = false
	stats.materialized += 1
	r.encounters = int(r.get("encounters", 0)) + 1
	_note(h, "Перехват: %s появился в %d м." % [leader.display_name, roundi(at.distance_to(pl().global_position))])
	wm.say("%s вышел на вас: %s." % [leader.display_name, str(d.name).to_lower()], Color(1.0, 0.5, 0.4), true)
	return actors

func _ids_minion() -> String:
	return ["skeleton", "skeleton", "experiment", "experiment", "synthetic"][clampi(Profile.current_era, 0, 4)]

func _tick_encounter(h: Dictionary, dt: float) -> void:
	var L: Dictionary = live.get(str(h.id), {})
	if L.is_empty():
		# loaded from a save mid-encounter: the hunter withdrew and will intercept again
		_set_stage(h, 7)
		return
	L.t = float(L.t) + dt
	var leader = L.leader
	var alive: Array = []
	for a in L.actors:
		if is_instance_valid(a) and not a.is_dead:
			alive.append(a)
	if leader == null or not is_instance_valid(leader) or leader.is_dead:
		# a wounded hunter (a rival underneath) withdrew out of sight — hurt by the hero or by
		# whoever he ran into on the way: he will lick his wounds and pick up the trail again
		var r0 := Rivals.get_rec(str(h.rec))
		if (leader == null or not is_instance_valid(leader)) and str(r0.get("state", "")) == "recovering":
			_end(h, "withdrew")
			return
		if alive.is_empty() or (leader != null and is_instance_valid(leader) and leader.is_dead):
			_end(h, "won")
			return
		# gone some other way: the next in line leads the group
		leader = alive[0]
		L.leader = leader
	if is_instance_valid(leader) and leader.get("yielding") == true:
		_spared_or_yield(h, leader)
		return
	var d: float = leader.global_position.distance_to(pl().global_position)
	# the hero struck first: no words any more
	if not bool(L.talked):
		for a in alive:
			var src = a.get("last_attacker")
			var by_hero: bool = src != null and is_instance_valid(src) and (src == pl() or src.get("owner_actor") == pl())
			if a.hp < a.max_hp - 0.5 and by_hero:
				L.talked = true
				_fight(str(h.id))
				break
	# the hunter speaks before the fight (challenge / offer)
	if not bool(L.talked) and d < 14.0 and wm.busy_reason() in ["", "идёт бой"]:
		L.talked = true
		_talk(h, L)
	elif not bool(L.talked) and d > 14.0:
		for a in alive:
			var spot: Vector3 = pl().global_position + (a.global_position - pl().global_position).normalized() * 10.0
			if a.get("brain") == null:
				continue
			if a.brain.has_method("walk_to"):
				a.brain.walk_to(spot, 2.0)
			elif a.brain.get("returning") != null:
				# a creature (drone, construct, sentinel) walks up the same way
				a.home = spot
				a.brain.returning = true
	# the hero slipped away
	if d > 220.0:
		L.far_t = float(L.far_t) + dt
		if float(L.far_t) > 25.0:
			_end(h, "escaped")
	else:
		L.far_t = 0.0

func _talk(h: Dictionary, L: Dictionary) -> void:
	var d: Dictionary = DBWorldMind.HUNTERS[str(h.kind)]
	var leader = L.leader
	var hid := str(h.id)
	var line := str(d.line)
	if str(h.kind) == "artifact":
		var it: Dictionary = pl().weapon()
		var price: int = (150 + 60 * int(it.get("rarity", 0))) * (Profile.current_era + 1)
		world.ui.open("dialog", {"title": leader.display_name, "portrait_color": Color(1.0, 0.5, 0.4),
			"text": "[i]«%s»[/i]\nОн предлагает %d зол. за «%s»." % [line, price, ItemDB.display_name(it)],
			"options": [{"text": "Продать оружие", "cb": func(): _sell(hid, it, price)},
				{"text": "Отказаться (бой)", "cb": func(): _fight(hid)}]})
		return
	if str(h.kind) == "temporal":
		world.ui.open("dialog", {"title": leader.display_name, "portrait_color": Color(0.4, 0.9, 1.0),
			"text": "[i]«%s Ваша сила искажает ход эпох. Я должен вернуть равновесие — или убедиться, что вы его не нарушите.»[/i]" % line,
			"options": [{"text": "Объясниться", "cb": func(): _explain(hid)}, {"text": "Сражаться", "cb": func(): _fight(hid)}]})
		return
	if str(d.style) == "duel":
		world.ui.open("dialog", {"title": leader.display_name, "portrait_color": Color(1.0, 0.5, 0.4),
			"text": "[i]«%s»[/i]\n%s" % [line, "Причина охоты: %s." % DBWorldMind.HUNT_REASONS.get(str(h.reason), "?")],
			"options": [{"text": "Принять бой", "cb": func(): _fight(hid)}, {"text": "Спросить, кто заказчик", "cb": func(): _who_paid(hid)}]})
		return
	VFX.text(leader.global_position + Vector3(0, 2.4, 0), line, Color(1.0, 0.55, 0.45), 1.0)
	_fight(hid)

func _fight(hid: String) -> void:
	var L: Dictionary = live.get(hid, {})
	for a in L.get("actors", []):
		if is_instance_valid(a) and not a.is_dead:
			a.remove_meta("wm_talk_first")
			a.add_aggro(pl(), 9999.0)
			if a.get("brain") != null and a.brain.get("think_t") != null:
				a.brain.think_t = 0.0

func _who_paid(hid: String) -> void:
	var h: Dictionary = hunts().get(hid, {})
	var fname: String = DBEras.faction(str(h.fac)).get("name", "неизвестный заказчик")
	Events.notify.emit("Охотник: «Мне платит %s. Остальное узнаешь, если выживешь.»" % fname, Color(1.0, 0.7, 0.5))
	_fight(hid)

func _sell(hid: String, it: Dictionary, price: int) -> void:
	var h: Dictionary = hunts().get(hid, {})
	pl().data.inv.remove(int(it.get("uid", -1)))
	pl().refresh_gear()
	pl().data.gold += price
	_note(h, "Герой продал оружие охотнику.")
	_end(h, "bought")

func _explain(hid: String) -> void:
	var h: Dictionary = hunts().get(hid, {})
	if wm.karma() >= 2.0 or wm.flag("chrono_ally"):
		wm.set_flag("time_warned", Game.game_time)
		Events.notify.emit("Временной охотник: «Ваши дела говорят за вас. Я ухожу — но эпохи будут смотреть.»", Color(0.5, 0.9, 1.0))
		_end(h, "parley")
	else:
		Events.notify.emit("Временной охотник: «Слова ничего не весят. Только поступки.»", Color(0.5, 0.9, 1.0))
		_fight(hid)

func _spared_or_yield(h: Dictionary, leader) -> void:
	var r := Rivals.get_rec(str(h.rec))
	if not r.is_empty():
		Rivals.remember(r, "yielded", {"text": "сдался герою во время охоты"})
		r.rel.respect = float(r.rel.get("respect", 0.0)) + 1.0
	stats.spared += 1
	_end(h, "yielded")

func _on_killed(victim, _killer) -> void:
	if victim == null or not is_instance_valid(victim) or not victim.has_meta("wm_hunter"):
		return
	var hid := str(victim.get_meta("wm_hunter"))
	var L: Dictionary = live.get(hid, {})
	if not L.is_empty() and victim == L.leader:
		var r := Rivals.get_rec(str(hunts().get(hid, {}).get("rec", "")))
		if not r.is_empty():
			r.state = "dead"

func _on_player_died() -> void:
	for hid in live.keys():
		var h: Dictionary = hunts().get(hid, {})
		if not h.is_empty():
			_end(h, "lost")

## Stage 9: consequences — the outcome is remembered by everyone involved.
func _end(h: Dictionary, result: String) -> void:
	var L: Dictionary = live.get(str(h.id), {})
	live.erase(str(h.id))
	_omen_t.erase(str(h.id))
	var r := Rivals.get_rec(str(h.rec))
	var leader = L.get("leader")
	var leader_alive: bool = leader != null and is_instance_valid(leader) and not leader.is_dead
	for a in L.get("actors", []):
		if is_instance_valid(a) and not a.is_dead:
			a.aggro.clear()
			if a is NPC:
				a.hunting_player = false
			a.remove_meta("wm_talk_first")
			a.set_meta("wm_leave", true)
	if Rivals.inst != null and str(h.rec) != "":
		Rivals.inst.active.erase(str(h.rec))
	var fname: String = DBEras.faction(str(h.fac)).get("name", "заказчик")
	var txt := ""
	var escalate := false
	match result:
		"won":
			stats.won += 1
			txt = "Охотник %s повержен. %s теряет интерес — пока." % [Rivals.full_name(r) if not r.is_empty() else "", fname]
			wm.deed("hunt_won", pl().global_position, 1.0, txt)
			if int(h.escalated) < 1 and str(h.reason) in ["hostile_rep", "conflict", "revenge", "ban"] and str(UPGRADE.get(str(h.kind), "")) != "":
				h.escalated = int(h.escalated) + 1
				escalate = true
				txt += " Но заказчик ищет охотника посильнее."
		"lost":
			stats.lost += 1
			txt = "Охотник одолел героя и забрал награду."
			if not r.is_empty():
				Rivals.remember(r, "beat_hero", {"text": "одолел героя по контракту"})
		"escaped":
			stats.escaped += 1
			txt = "Герой ушёл от охотника. Тот снова идёт по следу."
			_set_stage(h, 6)
			h.last_step = Game.game_time
			_note(h, txt)
			for a in L.get("actors", []):
				if is_instance_valid(a):
					a.queue_free()
			return
		"withdrew":
			stats.withdrew = int(stats.get("withdrew", 0)) + 1
			txt = "Охотник отступил раненым. Залечив раны, он снова пойдёт по следу."
			_set_stage(h, 6)
			h.rest_until = Game.game_time + (Rivals.recover_days(r) if not r.is_empty() else 0.6)
			h.last_step = Game.game_time
			_note(h, txt)
			return
		"yielded":
			txt = "Охотник сдался и отказался от контракта."
		"bought":
			txt = "Охотник получил желаемое и ушёл."
		"parley":
			txt = "Временной охотник ушёл, выслушав героя."
	h.result = "done" if result in ["won", "yielded", "bought", "parley"] else result
	_set_stage(h, 9)
	_note(h, txt)
	wm.consequence(str(h.sid), txt, "hunt")
	Chronicle.record("story", [pl()], {"text": txt, "extra": {"hunt": str(h.id)}})
	if escalate:
		# the escalation is a NEW hunt with its own stages; this one is over
		h.status = "done"
		open_contract(str(UPGRADE.get(str(h.kind), "")), str(h.reason), str(h.sid), str(h.fac))
	if leader_alive and not r.is_empty() and result in ["yielded", "lost"]:
		r.plan.stage = "recover"
		r.plan.until = Game.game_time + 1.0

## What informants and bandits can tell about the nearest hunt.
func reveal_nearest(detailed := false) -> String:
	var best: Dictionary = {}
	var bd := 1.0e9
	for h in active_list():
		if int(h.era) != Profile.current_era or int(h.stage) < 2:
			continue
		var d := _dist_to_hero(h)
		if d < bd:
			bd = d
			best = h
	if best.is_empty():
		return ""
	var hd: Dictionary = DBWorldMind.HUNTERS[str(best.kind)]
	var fname: String = DBEras.faction(str(best.fac)).get("name", "кто-то")
	if not detailed:
		return "За тобой охотятся. Платит %s. Говорят, %s." % [fname, "охотник уже близко" if bd < 1200.0 else "охотник ещё далеко"]
	var who: String = best.name if str(best.name) != "" else "ещё не назначен"
	return "%s платит за вашу голову (%s). Охотник: %s — %s, ур. %d, отряд %d. Стадия: %s. Сейчас примерно в %d м от вас, %s." % [
		fname, DBWorldMind.HUNT_REASONS.get(str(best.reason), "?"), who, str(hd.name).to_lower(), int(best.lvl), int(hd.group), stage_name(best),
		roundi(bd), _dir_word(best)]

func _dir_word(h: Dictionary) -> String:
	var p: Vector3 = pl().global_position
	var v := Vector2(float(h.pos[0]) - p.x, float(h.pos[1]) - p.z)
	var a := rad_to_deg(atan2(v.x, -v.y))
	var dirs := ["с севера", "с северо-востока", "с востока", "с юго-востока", "с юга", "с юго-запада", "с запада", "с северо-запада"]
	return dirs[int(posmod(roundi(a / 45.0), 8))]
