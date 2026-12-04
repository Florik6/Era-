class_name WMDivine
extends RefCounted
## WORLD MIND 2.0 §16–§17 — six divine entities. Not stronger copies of
## bosses: each one tests a different skill and changes its rules per phase.
##
##  * Судья Первой Эры        — in each phase accepts only one kind of damage
##                              in full (steel → elemental magic → anything
##                              but the hero's favourite element);
##  * Владыка Пепельных Звёзд — fire waves and spheres, pylons feeding its shield;
##  * Повелитель Глубин       — quakes, a LIMITED number of helpers, arena changes;
##  * Архонт Времени          — short visible slowing anomalies (never a lasting
##                              stop of time), quick side-steps;
##  * Хранитель Разломов      — it walks through VISIBLE rifts that open 1,5 s
##                              in advance in front of the hero (never behind
##                              his back), seals that silence;
##  * Судья Пяти Эпох         — five stages, one per era, each a different test.
##
## Opened only by conditions (bosses of the era beaten, earlier divine wins,
## the hero's real power, the «Адаптивные испытания» setting). The arena is a
## far wild place marked on the map; the entity waits there. Losing does not
## make it stronger next time. Victory leaves a unique title, a relic and a
## permanent mark on the world (every faction knows; the eras remember).

static var stats := {"opened": 0, "engaged": 0, "phases": 0, "won": 0, "lost": 0, "rifts": 0, "anomalies": 0, "summons": 0}

const SCHOOL_PHASES := [
	{"name": "Сталь", "full": ["slash", "pierce", "blunt", "crush", "physical"], "text": "Судья принимает в полную силу только удары оружием"},
	{"name": "Стихии", "full": ["fire", "ice", "lightning", "air", "earth"], "text": "Судья принимает в полную силу только магию стихий"},
	{"name": "Равновесие", "full": [], "text": "Судья принимает всё, кроме вашей любимой стихии"}]
const ALL_TYPES := ["slash", "pierce", "blunt", "crush", "physical", "fire", "ice", "lightning", "dark", "time", "energy", "light", "arcane", "earth", "air", "poison"]

var wm
var world
var cur := {}          # the live divine trial: {id, ev, spot, boss, phase, phases, t, ad, summons, ...}

func _init(m) -> void:
	wm = m
	world = m.world
	Events.boss_defeated.connect(_on_boss_defeated)
	Events.player_died.connect(_on_player_died)

func pl():
	return wm.pl()

func dv() -> Dictionary:
	return wm.g.divine

func live() -> bool:
	return not cur.is_empty() and cur.get("boss") != null and is_instance_valid(cur.boss) and not cur.boss.is_dead and bool(cur.get("engaged", false))

## {ok, why}: the entity's own conditions on top of the scenario's.
func can_open(id: String, c: Dictionary) -> Dictionary:
	var d: Dictionary = DBWorldMind.DIVINE.get(id, {})
	if d.is_empty():
		return {"ok": false, "why": "нет сущности"}
	if id in dv().wins:
		return {"ok": false, "why": "уже побеждена"}
	if not cur.is_empty():
		return {"ok": false, "why": "другое испытание уже идёт"}
	var era: int = int(d.era)
	if era >= 0 and era != int(c.get("era", Profile.current_era)):
		return {"ok": false, "why": "сущность другой эпохи"}
	var need: Dictionary = d.need
	if need.has("boss") and int(c.get("boss", 0)) < int(need.boss):
		return {"ok": false, "why": "мало побед над боссами эпохи (%d/%d)" % [int(c.get("boss", 0)), int(need.boss)]}
	if need.has("divine_wins") and dv().wins.size() < int(need.divine_wins):
		return {"ok": false, "why": "нужно больше побед над сущностями (%d/%d)" % [dv().wins.size(), int(need.divine_wins)]}
	var trials: String = wm.setting("wm_trials", "normal")
	var min_tier: int = {"normal": 4, "hard": 3, "legendary": 3}.get(trials, 4)
	if int(c.get("tier", 1)) < min_tier:
		return {"ok": false, "why": "сила героя ниже категории %s" % WMPower.TIER_SHORT[min_tier]}
	return {"ok": true, "why": ""}

func scout_text(id: String) -> String:
	var d: Dictionary = DBWorldMind.DIVINE.get(id, {})
	if d.is_empty():
		return "Сведений нет."
	var lines: Array = ["[b]%s[/b]" % str(d.name), str(d.desc), "Фаз: %d." % int(d.phases)]
	for m in d.mech:
		var t: String = {"schools": "в каждой фазе принимает в полную силу лишь один вид урона",
			"waves": "огненные волны по площади", "spheres": "астральные сферы", "pylons": "пилоны питают защиту — разрушьте их",
			"quake": "удары, сотрясающие землю", "summon": "ограниченное число помощников", "anomaly": "короткие зоны замедления",
			"rifts": "переходит через видимые разломы", "seals": "печати, гасящие магию", "stages": "пять этапов — по одному на эпоху"}.get(str(m), WMAdaptive.MECH_TEXT.get(str(m), str(m)))
		lines.append("• " + t)
	if str(d.elem) != "":
		lines.append("Частично противостоит стихии: %s." % WMAdaptive._dname(str(d.elem)))
	lines.append("\n[color=#9ab]Разведка: её защита от вашей основной стихии будет слабее.[/color]")
	return "\n".join(lines)

# =================================================================== opening
func open(ev: Dictionary) -> bool:
	var s := DBWorldMind.scen(str(ev.sid))
	var id := str(s.p.get("id", ""))
	var d: Dictionary = DBWorldMind.DIVINE.get(id, {})
	if d.is_empty():
		return false
	var spot: Vector3 = wm.cores.wild_spot(pl().global_position, 110.0, 170.0)
	var qs = world.quests
	var lv: int = world.spawner.level_near_player(3)
	var reward := {"gold": 400 * (Profile.current_era + 1), "xp": 1200 + 60 * lv, "item": "", "rep": {}}
	var objs: Array = [qs._obj("wm_kill", "Победить: " + str(d.name), 1, {"pos": [spot.x, spot.z]})]
	var q: Dictionary = qs._q("wm", str(s.n), str(d.desc), objs, reward, {"wm_ev": str(ev.id), "wm_sid": str(ev.sid), "abandonable": true, "giver": "Знамение", "wm_divine": id})
	qs.accept(q)
	if qs.by_id(q.id).is_empty():
		return false
	qs.track(q.id)
	ev["qid"] = str(q.id)
	cur = {"id": id, "ev": str(ev.id), "spot": spot, "boss": null, "phase": 0, "phases": int(d.phases), "t": 0.0, "engaged": false,
		"scouted": bool(ev.get("scouted", false)), "summons": 0, "anom_t": 6.0, "rift_t": 9.0, "rift": {}, "zones": [], "objs": [], "lvl": lv}
	var r = wm.cores._ring(spot, 18.0, d.col)
	if r != null:
		cur.objs.append(r)
	dv().open[id] = Game.game_time
	stats.opened += 1
	Events.banner.emit(str(d.name), "Место испытания отмечено на карте. Сущность ждёт.", d.col)
	return true

func restore(ev: Dictionary, q: Dictionary) -> void:
	var id := str(q.get("wm_divine", ""))
	var d: Dictionary = DBWorldMind.DIVINE.get(id, {})
	var objs: Array = q.get("objectives", [])
	if d.is_empty() or objs.is_empty() or not objs[0].has("pos"):
		return
	var pos: Array = objs[0].pos
	var spot := Vector3(float(pos[0]), 0, float(pos[1]))
	spot.y = world.ground_height(spot)
	cur = {"id": id, "ev": str(ev.id), "spot": spot, "boss": null, "phase": 0, "phases": int(d.phases), "t": 0.0, "engaged": false,
		"scouted": false, "summons": 0, "anom_t": 6.0, "rift_t": 9.0, "rift": {}, "zones": [], "objs": [], "lvl": world.spawner.level_near_player(3)}
	var r = wm.cores._ring(spot, 18.0, d.col)
	if r != null:
		cur.objs.append(r)

# =================================================================== tick
func tick(dt: float) -> void:
	if cur.is_empty():
		return
	var ev: Dictionary = wm.ev_by_id(str(cur.ev))
	var q: Dictionary = world.quests.by_id(str(ev.get("qid", ""))) if not ev.is_empty() else {}
	if ev.is_empty() or q.is_empty():
		_clear()
		return
	var d: Dictionary = DBWorldMind.DIVINE[str(cur.id)]
	var spot: Vector3 = cur.spot
	var dist: float = pl().global_position.distance_to(spot)
	var b = cur.boss
	if b == null or not is_instance_valid(b):
		if dist < 75.0 and wm.busy_reason() in ["", "идёт бой"]:
			_spawn(d)
		return
	if b.is_dead:
		return
	if not bool(cur.engaged):
		if dist < 32.0:
			cur.engaged = true
			stats.engaged += 1
			Events.banner.emit(str(d.name).to_upper(), "Фаза 1 из %d. %s" % [int(cur.phases), _phase_text(d, 0)], d.col)
			_apply_phase(d, 0)
		return
	cur.t = float(cur.t) + dt
	# the hero walked away: the entity returns to its place, whole, and waits
	if dist > 150.0:
		cur.engaged = false
		b.aggro.clear()
		b.heal(b.max_hp)
		cur.phase = 0
		return
	var frac: float = b.hp / maxf(1.0, b.max_hp)
	var ph: int = mini(int(cur.phases) - 1, int(floor((1.0 - frac) * float(cur.phases))))
	if ph > int(cur.phase):
		cur.phase = ph
		stats.phases += 1
		# the cost of a phase change: a short visible transition, not a heal
		b.apply_status("stun", 1.2)
		VFX.shock(b.global_position, 8.0, d.col, 0.8)
		Events.banner.emit("Фаза %d из %d" % [ph + 1, int(cur.phases)], _phase_text(d, ph), d.col)
		_apply_phase(d, ph)
	_tick_mechanics(d, b, dt)

func _phase_text(d: Dictionary, ph: int) -> String:
	if "schools" in d.mech:
		return str(SCHOOL_PHASES[clampi(ph, 0, 2)].text) + "."
	if "stages" in d.mech:
		return ["Эпоха меча: только сталь.", "Эпоха пороха: зоны замедления.", "Эпоха пара: пилоны питают его.", "Эпоха электричества: антимагия.", "Эпоха будущего: всё сразу."][clampi(ph, 0, 4)]
	return ["Сущность изучает вас.", "Сущность меняет поле боя.", "Сущность в ярости — но её силы на исходе."][clampi(ph, 0, 2)]

func _spawn(d: Dictionary) -> void:
	var b = world.spawner.spawn_boss(str(d.body), cur.spot, int(cur.lvl))
	if b == null:
		return
	b.display_name = str(d.name)
	b.can_escape = false
	b.set_meta("wm_divine", str(cur.id))
	world.spawner.name_tag(b, d.col)
	cur.boss = b
	# partial resistance to its element and to the hero's favourite one (less if scouted)
	var fav := _hero_favourite()
	var k: float = 0.25 if bool(cur.scouted) else 0.4
	if str(d.elem) != "":
		b.resist[str(d.elem)] = float(b.resist.get(str(d.elem), 0.0)) + 0.35
	if fav != "" and fav != str(d.elem):
		b.resist[fav] = float(b.resist.get(fav, 0.0)) + k
	var mech: Array = []
	for m in d.mech:
		if str(m) in ["telegraph", "anti_magic", "mobile"]:
			mech.append(str(m))
		elif str(m) == "shield" and b.get("shield") == null:
			mech.append("shield")
		elif str(m) in ["pylons", "objective"]:
			mech.append("objective")
		elif str(m) == "seals":
			mech.append("anti_magic")
	if wm.setting("wm_trials", "normal") == "legendary" and not "mobile" in mech:
		mech.append("mobile")
	if "staff" == WMPower.weapon_dps(pl()).cat and str(pl().weapon().get("mythic", "")) != "":
		mech.append("staff_aware")
	if "stages" in d.mech:
		mech.erase("objective")          # five_ages raises its pylons in stage III
		mech.erase("anti_magic")         # and its anti-magic in stage IV
	var ad := WMAdaptive.new()
	ad.setup(b, mech, bool(cur.scouted), {})
	b.add_child(ad)
	cur.ad = ad

## The damage type the hero has used most (from his fights so far).
func _hero_favourite() -> String:
	var w: Dictionary = pl().weapon()
	var base: Dictionary = ItemDB.base(str(w.get("base", "")))
	var dt := str(base.get("dtype", ""))
	if dt == "" and str(base.get("cat", "")) == "staff":
		dt = str(w.get("element", "fire"))
	return dt

func _apply_phase(d: Dictionary, ph: int) -> void:
	var b = cur.boss
	if "schools" in d.mech:
		var full: Array = SCHOOL_PHASES[clampi(ph, 0, 2)].full
		var vuln := {}
		if full.is_empty():
			var fav := _hero_favourite()
			if fav != "":
				vuln[fav] = -0.6
		else:
			for t in ALL_TYPES:
				if not t in full:
					vuln[t] = -0.6
		b.apply_status("wm_judge", 9999.0, {"vuln": vuln})
	if "stages" in d.mech:
		var ad = cur.get("ad")
		match ph:
			0:
				var vuln2 := {}
				for t in ALL_TYPES:
					if not t in ["slash", "pierce", "blunt", "crush", "physical"]:
						vuln2[t] = -0.6
				b.apply_status("wm_judge", 9999.0, {"vuln": vuln2})
			1:
				b.statuses.erase("wm_judge")
			2:
				if ad != null and is_instance_valid(ad):
					ad.mech.append("objective")
					ad.call_deferred("_place_pylons")
			3:
				if ad != null and is_instance_valid(ad):
					ad.mech.append("anti_magic")
			4:
				if ad != null and is_instance_valid(ad) and not "shield" in ad.mech:
					ad.mech.append("shield")
					ad.shield_max = b.max_hp * 0.12
					b.shield_hp = ad.shield_max
	if "summon" in d.mech and ph >= 1:
		_summon(2)

func _summon(n: int) -> void:
	var b = cur.boss
	for i in n:
		if int(cur.summons) >= 4:
			return
		var pos: Vector3 = b.global_position + Vector3(randf_range(-6, 6), 0, randf_range(-6, 6))
		var m = world.spawner.spawn_enemy("stone_golem" if Profile.current_era >= 2 else "skeleton", pos, maxi(1, int(cur.lvl) - 4))
		if m != null:
			m.add_aggro(pl(), 120.0)
			cur.summons = int(cur.summons) + 1
			stats.summons += 1

func _tick_mechanics(d: Dictionary, b, dt: float) -> void:
	var p = pl()
	var anomalies: bool = "anomaly" in d.mech or ("stages" in d.mech and int(cur.phase) in [1, 4])
	if anomalies:
		cur.anom_t = float(cur.anom_t) - dt
		if float(cur.anom_t) <= 0.0:
			cur.anom_t = 10.0
			var at: Vector3 = p.global_position
			VFX.telegraph(at, 4.0, 2.0, Color(0.4, 1.0, 0.9))
			cur.zones.append({"pos": at, "warn": 2.0, "t": 5.0})
			stats.anomalies += 1
		for i in range(cur.zones.size() - 1, -1, -1):
			var z: Dictionary = cur.zones[i]
			if float(z.warn) > 0.0:
				z.warn = float(z.warn) - dt
				if float(z.warn) <= 0.0:
					VFX.ring(z.pos + Vector3(0, 0.1, 0), 4.0, Color(0.4, 1.0, 0.9), 5.0)
				continue
			z.t = float(z.t) - dt
			if p.global_position.distance_to(z.pos) <= 4.0:
				p.apply_status("slow", 0.5, {"mods": {"move_pct": -0.45}})
			if float(z.t) <= 0.0:
				cur.zones.remove_at(i)
	if "rifts" in d.mech:
		_tick_rifts(b, p, dt)

## A visible rift opens at the entity AND in front of the hero (never behind
## him); 1,5 s later the entity steps through. Spatial magic of a divine
## being — announced and seen, unlike an ordinary fighter's movement.
func _tick_rifts(b, p, dt: float) -> void:
	var rf: Dictionary = cur.rift
	if rf.is_empty():
		cur.rift_t = float(cur.rift_t) - dt
		if float(cur.rift_t) > 0.0 or b.statuses.has("stun"):
			return
		var fwd: Vector3 = p.facing
		fwd.y = 0
		if fwd.length() < 0.1:
			fwd = (b.global_position - p.global_position).normalized()
		var exit: Vector3 = p.global_position + fwd.normalized() * 10.0
		exit.y = world.ground_height(exit)
		VFX.ring(b.global_position + Vector3(0, 0.2, 0), 2.0, Color(0.7, 0.45, 1.0), 1.6)
		VFX.ring(exit + Vector3(0, 0.2, 0), 2.0, Color(0.7, 0.45, 1.0), 1.6)
		VFX.telegraph(exit, 2.5, 1.5, Color(0.7, 0.45, 1.0))
		cur.rift = {"exit": exit, "t": 1.5}
		return
	rf.t = float(rf.t) - dt
	if float(rf.t) <= 0.0:
		var ex: Vector3 = rf.exit
		Motion.blink(b, ex, "time")
		VFX.shock(ex, 3.0, Color(0.7, 0.45, 1.0), 0.5)
		stats.rifts += 1
		cur.rift = {}
		cur.rift_t = 12.0

# =================================================================== outcome
func _on_boss_defeated(boss) -> void:
	if cur.is_empty() or boss != cur.get("boss"):
		return
	var id := str(cur.id)
	var d: Dictionary = DBWorldMind.DIVINE[id]
	var ev: Dictionary = wm.ev_by_id(str(cur.ev))
	var q: Dictionary = world.quests.by_id(str(ev.get("qid", ""))) if not ev.is_empty() else {}
	dv().wins.append(id)
	stats.won += 1
	# a unique title, a relic and a mark on the world
	if not dv().has("titles"):
		dv()["titles"] = []
	dv().titles.append(str(d.title))
	var relic: Dictionary = ItemDB.random_for_era(Profile.current_era, int(pl().level), "boss", 0.6)
	if not relic.is_empty():
		relic.name = "%s (%s)" % [str(relic.get("name", "Реликвия")), str(d.name)]
		pl().data.inv.add(relic)
		Events.notify.emit("Получено: " + str(relic.name), Color(1.0, 0.9, 0.5))
	wm.set_flag("divine_" + id, Game.game_time)
	for f in DBEras.factions_of(Profile.current_era):
		wm._learn_faction(f, 5.0, 0.8, str(pl().weapon().get("mythic", "")) != "", "весть о божественной победе")
	Profile.hall_of_legends.append({"name": "%s — %s" % [Profile.char.name, str(d.title)], "era": Profile.current_era, "day": Game.game_time, "kind": "divine", "id": id})
	wm.consequence(str(ev.get("sid", "divine")), "%s повержен. Новый титул: «%s»." % [str(d.name), str(d.title)], "divine")
	Chronicle.record("story", [pl()], {"text": "%s одолел %s" % [Profile.char.name, str(d.name)], "extra": {"divine": id}})
	if not q.is_empty():
		world.quests.advance(q, "wm_kill")
	_clear(false)

func _on_player_died() -> void:
	if not live():
		return
	stats.lost += 1
	var ev: Dictionary = wm.ev_by_id(str(cur.ev))
	var q: Dictionary = world.quests.by_id(str(ev.get("qid", ""))) if not ev.is_empty() else {}
	var b = cur.boss
	if b != null and is_instance_valid(b):
		b.aggro.clear()
		b.queue_free()          # it waits for the next attempt — NOT stronger
	if not q.is_empty():
		world.quests._fail(q, "Сущность оказалась сильнее. Испытание можно будет повторить позже — она не станет сильнее.")
	_clear()

func _clear(free_boss := true) -> void:
	for o in cur.get("objs", []):
		if is_instance_valid(o):
			o.queue_free()
	var b = cur.get("boss")
	if free_boss and b != null and is_instance_valid(b) and not b.is_dead:
		b.queue_free()
	cur = {}
