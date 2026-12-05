class_name WMCores
extends RefCounted
## WORLD MIND 2.0 — the mechanics behind the scenarios and the reactions of
## ordinary people to a strong hero:
##
##  * era cores           — duel / hunt / defend / search / clear / activate /
##                          expedition run through EraActivities with a
##                          dynamic definition (real foes, objects, rewards);
##  * trial               — a special challenge with an adaptive foe (limited
##                          breakable shields, partial resistance to the
##                          hero's element, anti-magic with cooldowns,
##                          telegraphed blows, objectives, reaction to the
##                          mythic staff) — WMAdaptive;
##  * parley              — bandits who know the hero talk instead of dying;
##  * watch               — an observer follows the hero; confront or ignore;
##  * service             — healer, informant, apprentice, mirror, black
##                          market, forest judge, mysterious passenger…;
##  * demonstrate         — the hero shows his power on a test target: the
##                          scholars MEASURE it (known power becomes exact);
##  * offer               — faction strategic responses (study, alliance,
##                          dispute, amnesty, bounty, artifact bidding…);
##  * ambush              — a prepared tactical ambush (reason, place,
##                          leader, composition, conditions, plan, retreat);
##  * reactions (§21)     — hostile humanoids near the hero weigh what they
##                          KNOW of him against their courage and character:
##                          commit as a group, parley, gather information,
##                          avoid — or attack recklessly; once a group commits
##                          it does not scatter a second later; morale breaks
##                          only for a reason (leader down, half lost).

static var stats := {"commit": 0, "parley": 0, "watch": 0, "avoid": 0, "reckless": 0, "morale_break": 0, "surrender": 0,
	"ambush_planned": 0, "ambush_aborted": 0, "trials": 0, "demos": 0, "services": 0, "offers": 0}

const COMMIT_SECS := 8.0
const REACT_R := 30.0

var wm
var world
var live := {}          # ev.id -> runtime
var groups := {}        # group id -> {members, leader, stance, t, n0, know}
var _react_t := 0.0
var _gseq := 0

func _init(m) -> void:
	wm = m
	world = m.world
	Events.actor_killed.connect(_on_killed)
	Events.player_died.connect(_on_player_died)

func pl():
	return wm.pl()

func _era() -> int:
	return Profile.current_era

func _lvl(add := 0) -> int:
	return world.spawner.level_near_player(add)

func _ground(p: Vector3) -> Vector3:
	if world.terrain and world.terrain.has_method("force_load_around"):
		world.terrain.force_load_around(p)
	p.y = world.ground_height(p)
	return p

func _cam_dir() -> Vector3:
	if world.get("cam") != null:
		return Vector3(sin(world.cam.yaw), 0, cos(world.cam.yaw))
	return Vector3(0, 0, 1)

## Inside the playable map (the world ends at ±world_half).
func in_bounds(p: Vector3, margin := 40.0) -> bool:
	var half = world.get("world_half")
	if half == null:
		return true
	var lim: float = float(half) - margin
	return absf(p.x) <= lim and absf(p.z) <= lim

## A spot in the wild (not inside a town, inside the map) at a distance from `from`.
func wild_spot(from: Vector3, rmin: float, rmax: float) -> Vector3:
	for i in 16:
		var a := randf() * TAU
		var p := from + Vector3(cos(a), 0, sin(a)) * randf_range(rmin, rmax)
		if not in_bounds(p):
			continue
		if CityPeace.inst == null or CityPeace.inst.city_at(p, 25.0) == null:
			return _ground(p)
	# at the edge of the map: towards its centre
	var to_c := Vector3(-from.x, 0, -from.z)
	to_c = to_c.normalized() if to_c.length() > 1.0 else Vector3(1, 0, 0)
	return _ground(from + to_c * rmax)

func _poi(from: Vector3, kind: String, maxd: float) -> Vector3:
	if EraActivities.inst != null and EraActivities.inst.world == world:
		return EraActivities.inst._poi_near(from, kind, maxd)
	return Vector3.INF

func _ring(c: Vector3, r: float, col: Color) -> Node3D:
	if EraActivities.inst != null and EraActivities.inst.world == world:
		return EraActivities.inst._ring(c, r, col)
	return null

func _obj_at(p: Vector3, kind: String, label: String, cb: Callable) -> EventObject:
	var o := EventObject.new()
	o.kind = kind
	o.label = label
	o.on_use = cb
	world.poi_root.add_child(o)
	o.global_position = p + Vector3(0, 0.05, 0)
	return o

func _ids_of_era(humanoid_only := true) -> Array:
	var pool: Array = []
	for id in DBEras.era(_era()).enemies:
		var d: Dictionary = DBActors.ENEMIES.get(id, {})
		if d.is_empty():
			continue
		if humanoid_only and str(d.get("rig", "")) != "humanoid":
			continue
		if str(d.get("team", "")) != "bandit":
			continue
		pool.append(id)
	return pool if not pool.is_empty() else ["bandit"]

func has_live(id: String) -> bool:
	for k in [id, id + "_ally"]:
		if live.has(k) and str(live[k].get("kind", "")) != "done":
			return true
	return false

func climax_live() -> bool:
	for id in live:
		var L: Dictionary = live[id]
		if str(L.get("kind", "")) == "trial" and L.get("foe") != null and is_instance_valid(L.foe) and not L.foe.is_dead and bool(L.get("engaged", false)):
			return true
	return false

# =================================================================== dispatch
func run(ev: Dictionary) -> bool:
	var s := DBWorldMind.scen(str(ev.sid))
	match str(s.core):
		"duel", "hunt", "defend", "search", "clear", "activate", "expedition":
			return _era_core(ev)
		"trial":
			return start_trial(ev)
		"service":
			return service(ev)
		"demonstrate":
			return demonstrate(ev)
		"offer":
			return offer(ev)
		"ambush":
			return plan_ambush(ev)
		"hunt_contract":
			var ok: bool = wm.hunt.open_contract(str(s.p.get("kind", "mercs")), str(s.p.get("reason", "fame")), str(ev.sid))
			wm._ev_finished(str(ev.id), "started")
			return ok or true
		"ally":
			return ally(ev)
		"divine":
			return wm.divine.open(ev)
		"cross":
			var ok2: bool = wm.hunt.open_cross(str(ev.sid))
			wm._ev_finished(str(ev.id), "started")
			return ok2 or true
		"rival", "watch", "parley":
			return true
	return false

## The era-activity definition of a World Mind scenario (rebuilt from the DB
## after loading, so live content comes back).
static func act_def(sid: String) -> Dictionary:
	var s := DBWorldMind.scen(sid)
	if s.is_empty():
		return {}
	var df: Dictionary = s.p.duplicate(true)
	df["era"] = int(s.e)
	df["core"] = str(s.core)
	df["name"] = str(s.n)
	df["desc"] = str(s.d)
	var fac := str(s.p.get("fac", s.f))
	if fac == "":
		var fs: Array = DBEras.factions_of(int(s.e))
		fac = str(fs[0]) if not fs.is_empty() else ""
	df["fac"] = fac
	df["gold"] = int(s.gold)
	df["item"] = str(s.item)
	if str(s.core) == "duel":
		df["rounds"] = int(s.p.get("rounds", 1))
		df["unit"] = str(s.p.get("unit", "infantry"))
	df["wm"] = sid
	return df

func _era_core(ev: Dictionary) -> bool:
	var s := DBWorldMind.scen(str(ev.sid))
	if EraActivities.inst == null or EraActivities.inst.world != world:
		return false
	var df := act_def(str(ev.sid))
	var rep := {}
	if str(s.f) != "" and int(s.rep) != 0:
		rep[str(s.f)] = int(s.rep)
	if str(s.p.get("rival", "")) != "":
		rep[str(s.p.rival)] = -10
	var giver: String = ev.npc.display_name if ev.npc != null and is_instance_valid(ev.npc) else str(s.n)
	var q: Dictionary = EraActivities.inst.start_wm("wm:" + str(ev.sid), df, pl().global_position, giver, rep, {"wm_ev": str(ev.id), "wm_sid": str(ev.sid)})
	if q.is_empty():
		return false
	ev["qid"] = str(q.id)
	return true

func cleanup(ev: Dictionary) -> void:
	var L: Dictionary = live.get(str(ev.id), {})
	live.erase(str(ev.id))
	for o in L.get("objs", []):
		if is_instance_valid(o):
			o.queue_free()
	var foe = L.get("foe")
	if foe != null and is_instance_valid(foe) and not foe.is_dead and L.get("done", false):
		foe.set_meta("wm_leave", true)

# =================================================================== tick
func tick(dt: float) -> void:
	_react_t += dt
	if _react_t >= 1.0:
		_react_t = 0.0
		react_tick()
		_groups_tick()
	for id in live.keys():
		var L: Dictionary = live[id]
		match str(L.get("kind", "")):
			"trial":
				_tick_trial(str(id), L, dt)
			"watch":
				_tick_watch(str(id), L, dt)
			"demo":
				_tick_demo(str(id), L, dt)
			"ally":
				_tick_ally(str(id), L, dt)
			"ambush":
				_tick_ambush(str(id), L, dt)
			"study":
				_tick_study(str(id), L, dt)
	# people who finished their part leave the scene and disappear far away
	for a in Game.actors_near(pl().global_position, 120.0):
		if a.has_meta("wm_leave") and not a.is_dead and a.get("brain") != null:
			var away: Vector3 = a.global_position - pl().global_position
			away.y = 0
			if away.length() > 70.0:
				a.queue_free()
			elif a.brain.has_method("walk_to") and a.brain.goal != "travel":
				a.brain.walk_to(a.global_position + away.normalized() * 60.0, 20.0)

# =================================================================== trial
func start_trial(ev: Dictionary) -> bool:
	var s := DBWorldMind.scen(str(ev.sid))
	var p: Dictionary = s.p
	var from: Vector3 = pl().global_position
	var spot := Vector3.INF
	if str(p.get("place", "")) != "":
		spot = _poi(from, str(p.place), 420.0)
	if spot == Vector3.INF:
		spot = wild_spot(from, 45.0, 80.0)
	var qs = world.quests
	var L0 := _lvl(0)
	var rep := {}
	if str(s.f) != "" and int(s.rep) != 0:
		rep[str(s.f)] = int(s.rep)
	var reward := {"gold": int(s.gold) * (_era() + 1) + 8 * L0, "xp": 220 + L0 * 25, "item": str(s.item), "rep": rep}
	var title := str(p.get("title", "Противник"))
	var txt := ("Победить (до сдачи): " if p.get("yield", false) else "Победить: ") + title
	var objs: Array = [qs._obj("wm_kill", txt, 1, {"pos": [spot.x, spot.z]})]
	var giver: String = ev.npc.display_name if ev.npc != null and is_instance_valid(ev.npc) else "Знамение"
	var q: Dictionary = qs._q("wm", str(s.n), str(s.d), objs, reward, {"wm_ev": str(ev.id), "wm_sid": str(ev.sid), "abandonable": true, "giver": giver, "wm_spot": [spot.x, spot.z]})
	qs.accept(q)
	if q.get("state", "") != "active" or qs.by_id(q.id).is_empty():
		return false
	qs.track(q.id)
	ev["qid"] = str(q.id)
	var L := {"kind": "trial", "spot": spot, "foe": null, "objs": [], "scouted": bool(ev.get("scouted", false)), "sid": str(ev.sid), "engaged": false, "far_t": 0.0}
	var r := _ring(spot, 14.0, Color(0.85, 0.6, 1.0))
	if r != null:
		L.objs.append(r)
	live[str(ev.id)] = L
	stats.trials += 1
	wm.say("Место испытания отмечено на карте.", Color(0.85, 0.7, 1.0), true)
	return true

func restore_trial(ev: Dictionary, q: Dictionary) -> void:
	var sp: Array = q.get("wm_spot", [])
	if sp.size() < 2:
		return
	var spot := _ground(Vector3(float(sp[0]), 0, float(sp[1])))
	var L := {"kind": "trial", "spot": spot, "foe": null, "objs": [], "scouted": false, "sid": str(ev.sid), "engaged": false, "far_t": 0.0}
	var r := _ring(spot, 14.0, Color(0.85, 0.6, 1.0))
	if r != null:
		L.objs.append(r)
	live[str(ev.id)] = L

func _spawn_trial_foe(L: Dictionary) -> Actor:
	var s := DBWorldMind.scen(str(L.sid))
	var p: Dictionary = s.p
	var lv := _lvl(int(p.get("lvl_add", 2)))
	var foe: Actor = null
	var at: Vector3 = L.spot
	var fid := str(p.get("foe", "dark_mage"))
	if fid == "mage_bot":
		var rec: Dictionary = world.legends.new_record("%s %s" % [str(p.get("title", "Магистр")).get_slice(" ", 0), DBActors.rand_name(_era(), false, Game.rng)],
			{"level": lv, "class_id": "mage", "archetype": "ambitious", "role": "bot", "faction": str(s.f)})
		rec.pos = [at.x, at.z]
		foe = world.spawner.spawn_bot(rec, at)
		if foe != null:
			world.sim.active[rec.id] = foe
			foe.set_meta("wm_trial_bot", true)
	elif bool(p.get("boss", false)):
		foe = world.spawner.spawn_boss(fid, at, lv)
		if foe != null:
			foe.set("can_escape", false)
	else:
		foe = world.spawner.spawn_enemy(fid, at, lv)
		if foe != null:
			foe.elite = true
	if foe == null:
		return null
	foe.display_name = "%s · %s" % [str(p.get("title", "Противник")), foe.display_name] if not str(foe.display_name).begins_with(str(p.get("title", ""))) else foe.display_name
	foe.home = at
	foe.set_meta("wm_trial", str(L.sid))
	world.spawner.name_tag(foe, Color(0.85, 0.55, 1.0))
	var ad := WMAdaptive.new()
	ad.setup(foe, p.get("mech", []), bool(L.scouted), {"yield": bool(p.get("yield", false))})
	foe.add_child(ad)
	L.foe = foe
	return foe

func _tick_trial(id: String, L: Dictionary, dt: float) -> void:
	var ev: Dictionary = wm.ev_by_id(id)
	var q: Dictionary = world.quests.by_id(str(ev.get("qid", ""))) if not ev.is_empty() else {}
	if q.is_empty():
		return
	var spot: Vector3 = L.spot
	var d: float = pl().global_position.distance_to(spot)
	var foe = L.foe
	if foe == null or not is_instance_valid(foe):
		if d < 70.0:
			foe = _spawn_trial_foe(L)
		return
	if foe.is_dead:
		return
	if not bool(L.engaged):
		if d < 24.0:
			L.engaged = true
			var s := DBWorldMind.scen(str(L.sid))
			Events.banner.emit(str(foe.display_name).to_upper(), str(s.n), Color(0.85, 0.6, 1.0))
			if foe is NPC:
				foe.team = "duel"
				foe.hunting_player = true
			foe.add_aggro(pl(), 900.0)
			if foe.has_method("set") and foe.get("brain") != null and foe.brain.get("think_t") != null:
				foe.brain.think_t = 0.0
		else:
			foe.aggro.clear()
		return
	# the hero walked away: the foe returns to its place and waits (no fail —
	# preparation is allowed), but it does not chase him across the world
	if d > 140.0:
		L.far_t = float(L.far_t) + dt
		if float(L.far_t) > 6.0:
			L.engaged = false
			L.far_t = 0.0
			foe.aggro.clear()
			if foe is NPC:
				foe.hunting_player = false
			foe.heal(foe.max_hp)
			if foe.get("brain") != null and foe.brain.has_method("walk_to"):
				foe.brain.walk_to(spot, 20.0)
			wm.say("Противник вернулся на место испытания и ждёт.", Color(0.85, 0.7, 1.0))
	else:
		L.far_t = 0.0

## The adaptive foe yielded (trials «до сдачи»).
func trial_yielded(foe) -> void:
	for id in live:
		var L: Dictionary = live[id]
		if L.get("foe") == foe:
			L.done = true
			var ev: Dictionary = wm.ev_by_id(str(id))
			var q: Dictionary = world.quests.by_id(str(ev.get("qid", ""))) if not ev.is_empty() else {}
			foe.aggro.clear()
			if foe is NPC:
				foe.hunting_player = false
				foe.team = "bot" if foe.get("record") is Dictionary and not foe.record.is_empty() else foe.team
			pl().aggro.erase(foe.actor_id)
			VFX.text(foe.chest() + Vector3(0, 0.8, 0), "Довольно! Признаю — вы сильнее.", Color(1.0, 0.9, 0.6))
			Chronicle.record("duel", [pl(), foe], {"pos_v3": foe.global_position, "extra": {"winner": Profile.char.name}})
			if not q.is_empty():
				world.quests.advance(q, "wm_kill")
			foe.set_meta("wm_leave", true)
			return

func _on_killed(victim, killer) -> void:
	if victim == null or not is_instance_valid(victim):
		return
	if victim.has_meta("wm_trial"):
		var k = killer
		if k != null and is_instance_valid(k) and k.get("owner_actor") != null and is_instance_valid(k.owner_actor):
			k = k.owner_actor
		for id in live:
			var L: Dictionary = live[id]
			if L.get("foe") == victim:
				L.done = true
				var ev: Dictionary = wm.ev_by_id(str(id))
				var q: Dictionary = world.quests.by_id(str(ev.get("qid", ""))) if not ev.is_empty() else {}
				if not q.is_empty():
					if k == pl():
						world.quests.advance(q, "wm_kill")
					else:
						world.quests._fail(q, "Испытание сорвано: противника сразил другой.")
				return
	# group morale (§10, §21)
	if victim.has_meta("wm_group"):
		var gid := str(victim.get_meta("wm_group"))
		var gr: Dictionary = groups.get(gid, {})
		if not gr.is_empty():
			gr.lost = int(gr.get("lost", 0)) + 1
			if victim == gr.get("leader"):
				gr.leader_down = true

func _on_player_died() -> void:
	# a trial is lost if the hero falls; the foe remembers (Chronicles of Rivals)
	for id in live.keys():
		var L: Dictionary = live[id]
		if str(L.get("kind", "")) != "trial" or not bool(L.get("engaged", false)):
			continue
		var ev: Dictionary = wm.ev_by_id(str(id))
		var q: Dictionary = world.quests.by_id(str(ev.get("qid", ""))) if not ev.is_empty() else {}
		var foe = L.get("foe")
		if foe != null and is_instance_valid(foe) and not foe.is_dead:
			var r: Dictionary = Rivals.track(foe)
			if not r.is_empty():
				Rivals.remember(r, "beat_hero", {"text": "одолел героя на испытании"})
			foe.aggro.clear()
		if not q.is_empty():
			world.quests._fail(q, "Вы проиграли испытание. Противник запомнил вашу встречу.")

func scout_text(s: Dictionary) -> String:
	var p: Dictionary = s.p
	var lines: Array = ["[b]%s[/b]" % str(p.get("title", s.n))]
	var mech: Array = p.get("mech", [])
	for m in mech:
		lines.append("• " + WMAdaptive.MECH_TEXT.get(str(m), str(m)))
	lines.append("\n[color=#9ab]Разведка помогла: противник не сможет застать вас врасплох — его защита от вашей стихии слабее вдвое.[/color]")
	return "\n".join(lines)

# =================================================================== watch (observer)
func start_watch(ev: Dictionary) -> void:
	var s := DBWorldMind.scen(str(ev.sid))
	var w: Dictionary = DBWorldMind.WHO.get(str(s.who), DBWorldMind.WHO.stranger)
	var pos: Vector3 = _ground(pl().global_position - _cam_dir() * 34.0)
	var npc = world.spawner.spawn_villager({"id": "", "owner": ""}, pos, "villager")
	if npc == null:
		wm._ev_finished(str(ev.id), "missed")
		return
	var masked: bool = bool(s.p.get("masked", false))
	npc.display_name = ("Человек в маске" if masked else "%s · %s" % [str(w.title), npc.display_name])
	if npc.has_meta("job"):
		npc.remove_meta("job")
	npc.set_meta("wm_ev", str(ev.id))
	npc.set_meta("wm_spawned", true)
	world.spawner.name_tag(npc, Color(0.75, 0.75, 0.85))
	ev.npc = npc
	ev.state = "watch"
	live[str(ev.id)] = {"kind": "watch", "npc": npc, "t": 0.0, "secs": float(s.p.get("secs", 150.0)), "sid": str(ev.sid), "seen": false}
	stats.watch += 1

func _tick_watch(id: String, L: Dictionary, dt: float) -> void:
	var ev: Dictionary = wm.ev_by_id(id)
	var npc = L.npc
	if ev.is_empty() or npc == null or not is_instance_valid(npc) or npc.is_dead:
		if not ev.is_empty():
			wm._ev_finished(id, "failed")
		return
	if str(ev.state) != "watch" or npc.get("brain") == null:
		return
	L.t = float(L.t) + dt
	var p: Vector3 = pl().global_position
	var d: float = npc.global_position.distance_to(p)
	# keeps 14–22 m away, stops when the hero stops; never walks into him
	if d > 22.0:
		npc.brain.walk_to(p + (npc.global_position - p).normalized() * 17.0, 1.2)
	elif d < 10.0 and d > 3.6:
		npc.brain.walk_to(npc.global_position + (npc.global_position - p).normalized() * 6.0, 1.0)
	else:
		npc.brain.hold(1.0)
	if not bool(L.seen) and d < 26.0 and Combat.line_of_sight(pl().chest(), npc.chest()):
		L.seen = true
		wm.say("Кажется, за вами кто-то следит…", Color(0.85, 0.85, 0.95))
	# the hero walks up to the watcher: confrontation
	if d <= 4.0 and wm.busy_reason() == "":
		ev.state = "offer"
		ev.offer_t = ev.t
		watch_dialog(ev)
		return
	if float(L.t) >= float(L.secs):
		# leaves and reports what it saw
		var s := DBWorldMind.scen(str(L.sid))
		if str(s.f) != "":
			wm._learn_faction(str(s.f), float(wm.actual_tier()), 0.35, str(pl().weapon().get("mythic", "")) != "", "наблюдатель")
		wm.consequence(str(L.sid), "Наблюдатель ушёл с донесением.", "watch")
		npc.set_meta("wm_leave", true)
		wm._ev_finished(id, "done")

func watch_dialog(ev: Dictionary) -> void:
	var s := DBWorldMind.scen(str(ev.sid))
	var masked: bool = bool(s.p.get("masked", false))
	var id := str(ev.id)
	var fac := str(s.f)
	var fname: String = DBEras.faction(fac).get("name", "") if fac != "" else ""
	var text := ("Человек в маске замирает. «Вы меня заметили… Я лишь передаю, что вижу. Мне платят те, кто хочет знать о вас больше.»" if masked
		else "«Не сердитесь. %s хочет знать, кто вы и откуда такая сила. Я лишь смотрю.»" % (fname if fname != "" else "Мои наниматели"))
	var opts: Array = [
		{"text": "Представиться и поговорить", "cb": func(): _watch_result(id, "talk")},
		{"text": "Прогнать", "cb": func(): _watch_result(id, "chase")},
	]
	if masked:
		opts.append({"text": "Сорвать маску", "cb": func(): _watch_result(id, "unmask")})
		opts.append({"text": "Заплатить за имя заказчика", "cb": func(): _watch_result(id, "bribe"), "disabled": pl().data.gold < 30 * (_era() + 1)})
	opts.append({"text": "Не обращать внимания", "cb": func(): _watch_result(id, "ignore")})
	world.ui.open("dialog", {"title": ev.npc.display_name if ev.npc != null and is_instance_valid(ev.npc) else "Наблюдатель", "text": text,
		"portrait_color": Color(0.75, 0.75, 0.85), "options": opts})

func _watch_result(id: String, how: String) -> void:
	var ev: Dictionary = wm.ev_by_id(id)
	if ev.is_empty():
		return
	var s := DBWorldMind.scen(str(ev.sid))
	var fac := str(s.f)
	var npc = ev.npc
	match how:
		"talk":
			if fac != "":
				wm.reveal_to(fac)
				world.factions.add_rep(fac, float(s.rep), "знакомство")
				wm.g.fplan[fac] = {"plan": "recruit" if wm.karma() >= -2.0 else "observe", "day": Game.game_time}
			wm.consequence(str(ev.sid), "Вы представились наблюдателю. %s знает о вас из первых рук." % (DBEras.faction(fac).get("name", "Его наниматель") if fac != "" else "Его наниматель"), "watch")
			wm.set_flag("guild_noticed", Game.game_time)
			wm._ev_finished(id, "done")
		"chase":
			if fac != "":
				world.factions.add_rep(fac, -3.0, "прогнали наблюдателя")
				wm.g.fplan[fac] = {"plan": "observe", "day": Game.game_time}
			if npc != null and is_instance_valid(npc):
				npc.set_meta("wm_leave", true)
			wm._ev_finished(id, "refused")
		"unmask":
			# behind the mask: an assassin of the hostile side — a real fight
			if npc != null and is_instance_valid(npc):
				var pos: Vector3 = npc.global_position
				npc.queue_free()
				var e = world.spawner.spawn_enemy(_ids_of_era()[0] if _era() != 1 else "assassin", pos, _lvl(2))
				if e != null:
					e.elite = true
					e.display_name = "Разоблачённый шпион · " + e.display_name
					e.add_aggro(pl(), 60.0)
			wm.consequence(str(ev.sid), "Под маской оказался шпион.", "watch")
			wm._ev_finished(id, "done")
		"bribe":
			var price: int = 30 * (_era() + 1)
			pl().data.gold -= price
			var who: String = DBEras.faction(fac).get("name", "неизвестный заказчик") if fac != "" else "неизвестный заказчик"
			Events.notify.emit("Наблюдатель: «Мне платит %s.»" % who, Color(0.9, 0.9, 0.6))
			if npc != null and is_instance_valid(npc):
				npc.set_meta("wm_leave", true)
			wm._ev_finished(id, "done")
		_:
			ev.state = "watch"

# =================================================================== parley (§7, §21)
func start_parley(ev: Dictionary, members: Array = []) -> void:
	var grp: Array = members
	if grp.is_empty():
		var ids := _ids_of_era()
		var fwd := _cam_dir() * -1.0
		var c: Vector3 = _ground(pl().global_position + fwd * 26.0)
		var n: int = int(DBWorldMind.scen(str(ev.sid)).get("p", {}).get("n", 4))
		for i in n:
			var e = world.spawner.spawn_enemy(str(ids[randi() % ids.size()]), _ground(c + Vector3(randf_range(-3, 3), 0, randf_range(-3, 3))), _lvl(0))
			if e != null:
				grp.append(e)
	if grp.is_empty():
		wm._ev_finished(str(ev.id), "missed")
		return
	var leader = grp[0]
	leader.display_name = "Главарь · " + str(leader.display_name)
	world.spawner.name_tag(leader, Color(1.0, 0.6, 0.4))
	var gid := _new_group(grp, "parley")
	ev.npc = leader
	ev.state = "approach"
	ev["group"] = gid
	leader.set_meta("wm_ev", str(ev.id))
	for m in grp:
		m.aggro.erase("player")
		m.aggro.erase(pl().actor_id)
		if m != leader and m.get("brain") != null:
			m.brain.walk_to(pl().global_position + (m.global_position - pl().global_position).normalized() * 9.0, 4.0)
	stats.parley += 1
	VFX.text(leader.global_position + Vector3(0, 2.4, 0), "Стой! Поговорим!", Color(1.0, 0.7, 0.5), 1.0)

func parley_dialog(ev: Dictionary) -> void:
	var id := str(ev.id)
	var leader = ev.npc
	var lname: String = leader.display_name if leader != null and is_instance_valid(leader) else "Главарь"
	var k: float = wm.known_here()
	var tale := ""
	if k >= 4.0:
		tale = "Про тебя рассказывают такое, что у меня волосы дыбом."
	elif k >= 3.0:
		tale = "Слыхали мы, как ты разделался с теми, кто посильнее нас."
	else:
		tale = "Ты, говорят, не из простых."
	var toll: int = (12 + randi() % 15) * (_era() + 1)
	world.ui.open("dialog", {"title": lname, "portrait_color": Color(1.0, 0.6, 0.4),
		"text": "[i]«%s Нам не нужна резня. Разойдёмся миром?»[/i]" % tale,
		"options": [
			{"text": "Пропустить их с миром", "cb": func(): _parley_result(id, "spare", 0)},
			{"text": "Потребовать откуп (%d)" % toll, "cb": func(): _parley_result(id, "toll", toll)},
			{"text": "Расспросить о новостях", "cb": func(): _parley_result(id, "info", 0)},
			{"text": "Атаковать", "cb": func(): _parley_result(id, "attack", 0)}]})

func _parley_result(id: String, how: String, toll: int) -> void:
	var ev: Dictionary = wm.ev_by_id(id)
	if ev.is_empty():
		return
	var gid := str(ev.get("group", ""))
	var gr: Dictionary = groups.get(gid, {})
	var leader = ev.npc
	var reckless := false
	if leader != null and is_instance_valid(leader) and str(leader.get("archetype")) in ["aggressive", "vengeful"] and randf() < 0.35:
		reckless = true
	var sid := str(ev.sid)
	match how:
		"spare":
			wm.add_karma(1.0, "отпустил разбойников")
			world.factions.add_rep(DBEras.factions_of(_era())[0] if false else _rogue_faction(), 3.0, "милость к шайке")
			_group_stance(gid, "leave")
			wm.consequence(sid, "Шайка ушла, запомнив вашу милость.", "parley")
			wm._ev_finished(id, "done")
		"toll":
			if reckless:
				VFX.text(leader.global_position + Vector3(0, 2.4, 0), "Обойдёшься!", Color(1.0, 0.5, 0.4), 1.0)
				stats.reckless += 1
				_group_stance(gid, "commit")
				wm.consequence(sid, "Главарь не стерпел требования и бросился в бой.", "parley")
				wm._ev_finished(id, "done")
				return
			pl().data.gold += toll
			wm.add_karma(-1.0, "взял откуп с разбойников")
			_group_stance(gid, "leave")
			Events.notify.emit("Разбойники отдали %d и убрались." % toll, Color(1.0, 0.85, 0.4))
			wm.consequence(sid, "Шайка откупилась.", "parley")
			wm._ev_finished(id, "done")
		"info":
			var info := tell_news()
			world.ui.open("dialog", {"title": "Главарь шайки", "text": "[i]«%s»[/i]" % info, "portrait_color": Color(1.0, 0.6, 0.4), "options": [{"text": "Уйти"}]})
			_group_stance(gid, "leave")
			wm.consequence(sid, "Разбойники поделились сведениями: " + info, "parley")
			wm._ev_finished(id, "done")
		"attack":
			wm.add_karma(-0.5, "напал на сдавшихся переговорщиков")
			_break_parley(gid)
			wm._ev_finished(id, "done")
	if not gr.is_empty():
		gr.t = 0.0

func _rogue_faction() -> String:
	for f in DBEras.factions_of(_era()):
		if str(DBEras.faction(f).get("style", "")) == "rogue":
			return f
	var fs: Array = DBEras.factions_of(_era())
	return str(fs[0]) if not fs.is_empty() else ""

## Real news: an active hunt, a returning rival, what towns say about the hero.
func tell_news() -> String:
	if wm.hunt != null:
		var h: String = wm.hunt.reveal_nearest()
		if h != "":
			return h
	var rid: String = wm._rival_ready()
	if rid != "":
		var r := Rivals.get_rec(rid)
		return "%s ищет тебя. Говорят, он уже близко и готов к встрече." % Rivals.full_name(r)
	var near: Array = wm._nearest_settlements(pl().global_position, 3)
	for x in near:
		var e: Dictionary = wm.known_entry(x[1].id)
		if not e.is_empty():
			var est: float = wm.est_of(e, x[1].id)
			var real := float(wm.actual_tier())
			var how := "верно" if absf(est - real) < 0.6 else ("преувеличивают" if est > real else "недооценивают")
			return "В «%s» о тебе судачат: будто ты %s. По-моему, %s." % [str(x[1].name), WMPower.tier_name(clampi(roundi(est), 1, 5)).to_lower(), how]
	return "Ничего особенного. Дороги нынче тихие — пока."

func _break_parley(gid: String) -> void:
	var gr: Dictionary = groups.get(gid, {})
	if gr.is_empty():
		return
	for m in gr.members:
		if not is_instance_valid(m) or m.is_dead:
			continue
		var pp: Dictionary = DBActors.ARCHETYPES.get(str(m.get("archetype")), DBActors.ARCHETYPES.explorer)
		if float(pp.caution) >= 0.7:
			m.set_meta("wm_stance", "flee")
			m.brain.flee_from(pl().global_position, 8.0)
		else:
			m.set_meta("wm_stance", "commit")
			m.set_meta("wm_commit_until", Time.get_ticks_msec() + int(COMMIT_SECS * 1000.0))
			m.add_aggro(pl(), 60.0)
			m.brain.think_t = 0.0
	gr.stance = "commit"

# =================================================================== reactions of ordinary foes (§21)
func _new_group(members: Array, stance: String) -> String:
	_gseq += 1
	var gid := "g%d" % _gseq
	var leader = members[0]
	var best := -1.0
	for m in members:
		var lv := float(m.level) + (5.0 if m.elite else 0.0)
		if lv > best:
			best = lv
			leader = m
	groups[gid] = {"members": members, "leader": leader, "stance": stance, "t": 0.0, "n0": members.size(), "lost": 0, "leader_down": false, "broken": false}
	var p = pl()
	for m in members:
		m.set_meta("wm_group", gid)
		m.set_meta("wm_stance", stance)
		if stance == "commit":
			m.set_meta("wm_commit_until", Time.get_ticks_msec() + int(COMMIT_SECS * 1000.0))
		elif p != null and m.last_attacker != p:
			# they decided not to fight: the first glance's grudge is dropped
			m.aggro.erase(p.actor_id)
			if m.get("brain") != null and m.brain.get("target") == p:
				m.brain.target = null
				m.brain.goal = "idle"
				m.brain.think_t = 0.0
	return gid

func _group_stance(gid: String, stance: String) -> void:
	var gr: Dictionary = groups.get(gid, {})
	if gr.is_empty():
		return
	gr.stance = stance
	for m in gr.members:
		if not is_instance_valid(m) or m.is_dead:
			continue
		m.set_meta("wm_stance", stance)
		match stance:
			"leave":
				m.aggro.clear()
				m.set_meta("wm_leave", true)
			"commit":
				m.set_meta("wm_commit_until", Time.get_ticks_msec() + int(COMMIT_SECS * 1000.0))
				m.add_aggro(pl(), 60.0)
				m.brain.think_t = 0.0

## What does this group know of the hero? Its region's rumours — or the
## truth, if they just saw him fight.
func group_knowledge(at: Vector3) -> float:
	var k: float = wm.known_here(at)
	for d in wm.g.deeds:
		if Game.game_time - float(d.day) > 0.05:
			continue
		if Vector2(float(d.pos[0]), float(d.pos[1])).distance_to(Vector2(at.x, at.z)) < 45.0:
			k = maxf(k, float(d.tier))
	return k

func react_tick() -> void:
	var p = pl()
	if p == null or p.is_dead or world.dimension != "":
		return
	var seen := {}
	for a in Game.actors_near(p.global_position, REACT_R):
		if a == p or a.is_dead or seen.has(a) or a.has_meta("wm_group"):
			continue
		if a.get("role") != "enemy" or a.get("kind") != "humanoid" or a.get("brain") == null or not (a.brain is BotBrain):
			continue
		if a.has_meta("act_q") or a.has_meta("hired_by") or a.has_meta("rival_id") or a.has_meta("wm_hunter") or a.has_meta("wm_trial") or a.has_meta("road_ambush"):
			continue
		if not Game.is_enemy(a, p):
			continue
		# the group: comrades within 12 m
		var members: Array = []
		for b in Game.actors_near(a.global_position, 12.0):
			if b.is_dead or b.has_meta("wm_group") or b.get("role") != "enemy" or b.get("kind") != "humanoid" or b.get("team") != a.get("team"):
				continue
			if b.has_meta("act_q") or b.has_meta("hired_by") or b.has_meta("rival_id") or b.has_meta("wm_hunter") or b.has_meta("road_ambush"):
				continue
			members.append(b)
			seen[b] = true
		if members.is_empty():
			continue
		decide_group(members)

## Courage vs. knowledge, shaped by character (§21). Returns the stance.
func decide_group(members: Array, forced_know := -1.0) -> String:
	var p = pl()
	var leader = members[0]
	for m in members:
		if float(m.level) + (5.0 if m.elite else 0.0) > float(leader.level) + (5.0 if leader.elite else 0.0):
			leader = m
	var know: float = forced_know if forced_know >= 0.0 else group_knowledge(leader.global_position)
	var pp: Dictionary = DBActors.ARCHETYPES.get(str(leader.get("archetype")), DBActors.ARCHETYPES.explorer)
	var n: int = members.size()
	var courage: float = 1.6 + 0.3 * float(n - 1) + float(pp.aggr) * 1.2 - float(pp.caution) * 1.0 + float(int(leader.level) - int(p.level)) * 0.05
	var stance := "commit"
	var why := ""
	if know < 1.5:
		stance = "commit"
		why = "о герое ничего не знают"
	else:
		var margin: float = courage - know
		if float(pp.aggr) >= 0.8 and margin < 0.5 and randf() < 0.35:
			stance = "reckless"
			why = "безрассудство"
		elif margin > 0.5:
			stance = "commit"
			why = "уверены в силах"
		elif margin > 0.0:
			stance = "watch" if float(pp.ambition) >= 0.6 or float(pp.greed) >= 0.7 else "commit"
			why = "сомневаются"
		elif margin > -1.0:
			stance = "parley"
			why = "боятся, но хотят договориться"
		else:
			stance = "avoid" if float(pp.caution) >= 0.4 else "parley"
			why = "слишком опасен"
	wm.log_decision({"group": n, "know": snappedf(know, 0.1), "courage": snappedf(courage, 0.1), "stance": stance, "why": why, "leader": str(leader.display_name)})
	match stance:
		"commit", "reckless":
			stats.commit += 1
			if stance == "reckless":
				stats.reckless += 1
				VFX.text(leader.global_position + Vector3(0, 2.4, 0), ["Да плевать, кто ты!", "Сейчас проверим, какой ты герой!"][randi() % 2], Color(1.0, 0.5, 0.4), 0.9)
			_new_group(members, "commit")
		"parley":
			if not wm._pending_interest() and wm.hunt.live.is_empty() and not climax_live() and wm.world.ui.top_name() == "" and know >= 2.5:
				var ev := {"id": Game.new_uid("wm"), "sid": "_parley", "state": "approach", "t": 0.0, "npc": null, "data": {}, "far_t": 0.0, "wait_t": 0.0}
				wm.events.append(ev)
				start_parley(ev, members)
			else:
				_new_group(members, "avoid")
				stats.avoid += 1
		"watch":
			stats.watch += 1
			var gid := _new_group(members, "watch")
			groups[gid]["watch_t"] = 0.0
		"avoid":
			stats.avoid += 1
			_new_group(members, "avoid")
	return stance

func _groups_tick() -> void:
	var p = pl()
	for gid in groups.keys():
		var gr: Dictionary = groups[gid]
		gr.t = float(gr.t) + 1.0
		var alive: Array = []
		for m in gr.members:
			if is_instance_valid(m) and not m.is_dead and m.get("brain") != null:     # a frozen member (scene-owned) sits this out
				alive.append(m)
		if alive.is_empty() or float(gr.t) > 240.0:
			groups.erase(gid)
			continue
		match str(gr.stance):
			"commit":
				# morale breaks only for a reason: the leader fell or half are lost
				if not bool(gr.broken) and (bool(gr.leader_down) or int(gr.lost) * 2 >= int(gr.n0)) and int(gr.n0) >= 2:
					gr.broken = true
					stats.morale_break += 1
					for m in alive:
						var pp: Dictionary = DBActors.ARCHETYPES.get(str(m.get("archetype")), DBActors.ARCHETYPES.explorer)
						if float(pp.aggr) >= 0.8 and randf() < 0.5:
							continue           # some fight on
						if float(pp.greed) >= 0.7 and m.hp < m.max_hp * 0.6 and m.has_method("start_yield"):
							m.start_yield()
							stats.surrender += 1
						else:
							m.set_meta("wm_stance", "flee")
							m.remove_meta("wm_commit_until")
							m.brain.flee_from(p.global_position, 10.0)
					if alive.size() > 0:
						VFX.text(alive[0].global_position + Vector3(0, 2.4, 0), "Отходим!" if bool(gr.leader_down) else "Нас перебьют! Назад!", Color(1.0, 0.8, 0.5), 0.9)
			"avoid":
				for m in alive:
					var d: float = m.global_position.distance_to(p.global_position)
					if m.last_attacker == p:
						m.set_meta("wm_stance", "commit" if randf() < 0.5 else "flee")
						continue
					if d < 26.0 and m.brain.goal != "travel":
						var away: Vector3 = m.global_position - p.global_position
						away.y = 0
						m.brain.walk_to(m.global_position + away.normalized() * 22.0, 4.0)
					if d < 7.0 and m.has_method("start_yield") and randf() < 0.3:
						m.start_yield()
						stats.surrender += 1
			"watch":
				gr.watch_t = float(gr.get("watch_t", 0.0)) + 1.0
				for m in alive:
					var d2: float = m.global_position.distance_to(p.global_position)
					if m.last_attacker == p:
						m.set_meta("wm_stance", "commit")
						continue
					if d2 > 24.0:
						m.brain.walk_to(p.global_position + (m.global_position - p.global_position).normalized() * 18.0, 2.0)
					elif d2 < 12.0:
						m.brain.walk_to(m.global_position + (m.global_position - p.global_position).normalized() * 8.0, 2.0)
				if float(gr.watch_t) > 35.0:
					# they saw enough: they leave and the region learns
					wm.deed("seen", alive[0].global_position, 0.6, "разведчики шайки")
					_group_stance(gid, "leave")

# =================================================================== services
func service(ev: Dictionary) -> bool:
	var s := DBWorldMind.scen(str(ev.sid))
	var kind := str(s.p.get("kind", ""))
	stats.services += 1
	var id := str(ev.id)
	var gold_k: int = _era() + 1
	match kind:
		"healer":
			var price: int = 15 * gold_k
			var opts: Array = [
				{"text": "Лечение ран и травм (%d)" % price, "cb": func(): _heal_service(id, price), "disabled": pl().data.gold < price},
				{"text": "Сведения о дорогах впереди", "cb": func(): _info_service(id)},
				{"text": "Уйти", "cb": func(): wm._ev_finished(id, "refused")}]
			world.ui.open("dialog", {"title": "Странствующий целитель", "text": "«Я помогаю всем, кто в пути. Чем могу?»", "portrait_color": Color(0.6, 1.0, 0.7), "options": opts})
		"informant":
			var price2: int = 25 * gold_k
			world.ui.open("dialog", {"title": "Информатор", "text": "«За вами идут. Плати — скажу кто, сколько и откуда.»", "portrait_color": Color(0.85, 0.8, 0.6), "options": [
				{"text": "Заплатить (%d)" % price2, "cb": func(): _informant(id, price2), "disabled": pl().data.gold < price2},
				{"text": "Отказаться", "cb": func(): wm._ev_finished(id, "refused")}]})
		"apprentice":
			world.ui.open("dialog", {"title": "Ученик", "text": "«Я буду помогать вам в пути и учиться, глядя на вас. Позволите?»", "portrait_color": Color(0.75, 0.55, 1.0), "options": [
				{"text": "Взять ученика с собой", "cb": func(): _apprentice(id, true)},
				{"text": "Дать совет и отпустить", "cb": func(): _apprentice(id, false)}]})
		"forest_judge":
			_forest_judge(id)
		"mirror":
			_mirror(id)
		"black_market":
			_black_market(id)
		"passenger":
			wm.set_flag("chrono_contact", Game.game_time)
			world.ui.open("dialog", {"title": "Таинственный пассажир", "text": "«Хронопутники следят за разломами. Вы оставляете след, видный сквозь эпохи. Однажды по нему придут — и не все с добром. Когда увидите странные огни, вспомните меня.»",
				"portrait_color": Color(0.7, 0.8, 0.9), "options": [{"text": "Запомнить", "cb": func(): wm._ev_finished(id, "done")}]})
		"past_traveler":
			var ref: String = wm._past_reference()
			var gift: Dictionary = ItemDB.random_for_era(_era(), int(pl().level), "elite", 0.1)
			if not gift.is_empty():
				pl().data.inv.add(gift)
			world.ui.open("dialog", {"title": "Путешественник из прошлого", "text": "«Я помню %s — и вас рядом с этим именем. Время сохранило мне эту вещь для вас.»" % (ref if ref != "" else "ваши дела"),
				"portrait_color": Color(0.8, 0.8, 0.7), "options": [{"text": "Поблагодарить", "cb": func(): wm._ev_finished(id, "done")}]})
		_:
			return false
	return true

func _heal_service(id: String, price: int) -> void:
	pl().data.gold -= price
	pl().heal(pl().max_hp)
	if Hardcore.active() and Hardcore.inst != null and Hardcore.inst.has_method("treat_all"):
		Hardcore.inst.treat_all("healer", 2)
	Events.notify.emit("Целитель перевязал раны.", Color(0.6, 1.0, 0.7))
	wm._ev_finished(id, "done")

func _info_service(id: String) -> void:
	var info := tell_news()
	world.ui.open("dialog", {"title": "Странствующий целитель", "text": "«%s»" % info, "portrait_color": Color(0.6, 1.0, 0.7), "options": [{"text": "Спасибо", "cb": func(): wm._ev_finished(id, "done")}]})

func _informant(id: String, price: int) -> void:
	pl().data.gold -= price
	var txt: String = wm.hunt.reveal_nearest(true) if wm.hunt != null else ""
	if txt == "":
		txt = "Похоже, охота пока не началась. Деньги я верну."
		pl().data.gold += price
	world.ui.open("dialog", {"title": "Информатор", "text": "«%s»" % txt, "portrait_color": Color(0.85, 0.8, 0.6), "options": [{"text": "Уйти", "cb": func(): wm._ev_finished(id, "done")}]})

func _apprentice(id: String, take: bool) -> void:
	var ev: Dictionary = wm.ev_by_id(id)
	if take:
		var npc = ev.get("npc")
		var pos: Vector3 = npc.global_position if npc != null and is_instance_valid(npc) else pl().global_position + Vector3(3, 0, 0)
		if npc != null and is_instance_valid(npc):
			npc.queue_free()
		var rec: Dictionary = world.legends.new_record(DBActors.rand_name(_era(), randf() < 0.4, Game.rng), {"level": maxi(1, int(pl().level) - 3), "class_id": "mage", "archetype": "defender", "role": "bot"})
		rec.rel.gratitude = 2.0
		rec.title = "Ученик"
		rec.pos = [pos.x, pos.z]
		var b = world.spawner.spawn_bot(rec, pos)
		if b != null:
			world.sim.active[rec.id] = b
			b.brain.r_of("player").gratitude = 2.0
			var r := Rivals.note_ally(b, "apprentice")
			if not r.is_empty():
				r.side = "ally"
			live[id + "_ally"] = {"kind": "ally", "npc": b, "t": 0.0, "secs": 900.0, "ev": id}
		wm.consequence(str(ev.sid), "Ученик пошёл с вами.", "service")
	else:
		wm.add_karma(1.0, "совет ученику")
	wm._ev_finished(id, "done")

func _forest_judge(id: String) -> void:
	var k: float = wm.karma()
	if k >= 2.0:
		pl().apply_status("forest_blessing", 600.0, {"mods": {"regen": 2.0, "res_fire": 0.1, "res_ice": 0.1}})
		world.ui.open("dialog", {"title": "Лесной судья", "text": "«Ты берёг живое. Лес помнит. Ступай под его защитой.»\n\n[color=#9f9]Благословение леса: регенерация и защита на 10 минут.[/color]",
			"portrait_color": Color(0.5, 0.9, 0.5), "options": [{"text": "Поклониться", "cb": func(): wm._ev_finished(id, "done")}]})
	elif k <= -2.0:
		var spot: Vector3 = wild_spot(pl().global_position, 14.0, 20.0)
		var e = world.spawner.spawn_enemy("ancient_guardian", spot, _lvl(2))
		if e != null:
			e.elite = true
			e.display_name = "Гнев леса · " + e.display_name
			e.add_aggro(pl(), 90.0)
			var ad := WMAdaptive.new()
			ad.setup(e, ["telegraph"], false, {})
			e.add_child(ad)
		world.ui.open("dialog", {"title": "Лесной судья", "text": "«Ты лил кровь без нужды. Лес ответит тем же.»", "portrait_color": Color(0.4, 0.6, 0.3), "options": [{"text": "Защищаться", "cb": func(): wm._ev_finished(id, "done")}]})
	else:
		world.ui.open("dialog", {"title": "Лесной судья", "text": "«Чаши весов пока ровны. Я буду смотреть.»", "portrait_color": Color(0.5, 0.7, 0.5), "options": [{"text": "Уйти", "cb": func(): wm._ev_finished(id, "done")}]})

## The mirror shows the paths the director is weighing — and lets the hero choose (§19).
func _mirror(id: String) -> void:
	var c: Dictionary = wm.context()
	c["pace"] = "calm"
	var opts: Array = []
	var lines: Array = []
	var cands: Array = []
	for sid in DBWorldMind.of_era(_era()):
		if sid == "r35":
			continue
		var e: Dictionary = wm.eligible(sid, c)
		if not e.ok:
			continue
		var u: Dictionary = wm.utility(sid, c)
		cands.append([float(u.u), sid])
	cands.sort_custom(func(a, b): return a[0] > b[0])
	for x in cands.slice(0, 3):
		var sid2: String = x[1]
		lines.append("• %s — %s" % [DBWorldMind.scen(sid2).n, DBWorldMind.scen(sid2).d])
		opts.append({"text": "Пойти этой дорогой: " + str(DBWorldMind.scen(sid2).n), "cb": func(): _mirror_pick(id, sid2)})
	opts.append({"text": "Отвернуться", "cb": func(): wm._ev_finished(id, "done")})
	world.ui.open("dialog", {"title": "Запретное зеркало", "text": ("В зеркале — три дороги:\n" + "\n".join(lines)) if not lines.is_empty() else "Зеркало мутнеет: дорог пока нет.",
		"portrait_color": Color(0.7, 0.6, 1.0), "options": opts})

func _mirror_pick(id: String, sid: String) -> void:
	wm._ev_finished(id, "done")
	wm.since_event = wm.gap()
	wm.start_scenario(sid)

func _black_market(id: String) -> void:
	var best: Dictionary = {}
	var worn: Array = pl().data.inv.all_equipped()
	for it in pl().data.inv.items:
		if int(it.get("rarity", 0)) >= 3 and not it in worn:
			if best.is_empty() or int(it.get("rarity", 0)) > int(best.get("rarity", 0)):
				best = it
	var price: int = (60 + 40 * int(best.get("rarity", 0))) * (_era() + 1) if not best.is_empty() else 0
	var buy_price: int = 120 * (_era() + 1)
	var opts: Array = []
	if not best.is_empty():
		opts.append({"text": "Продать «%s» за %d" % [ItemDB.display_name(best), price], "cb": func(): _bm_sell(id, best, price)})
	opts.append({"text": "Купить редкую вещь (%d)" % buy_price, "cb": func(): _bm_buy(id, buy_price), "disabled": pl().data.gold < buy_price})
	opts.append({"text": "Уйти", "cb": func(): wm._ev_finished(id, "refused")})
	world.ui.open("dialog", {"title": "Чёрный рынок", "text": "«Всё тихо. Никаких вопросов.»", "portrait_color": Color(0.6, 0.45, 0.4), "options": opts})

func _bm_sell(id: String, it: Dictionary, price: int) -> void:
	pl().data.inv.remove(int(it.get("uid", -1)))
	pl().data.gold += price
	wm.add_karma(-1.0, "сделка на чёрном рынке")
	wm._ev_finished(id, "done")

func _bm_buy(id: String, price: int) -> void:
	pl().data.gold -= price
	var it: Dictionary = ItemDB.random_for_era(_era(), int(pl().level), "elite", 0.25)
	if not it.is_empty():
		pl().data.inv.add(it)
		Events.notify.emit("Куплено: " + ItemDB.display_name(it), ItemDB.rarity_color(it))
	wm._ev_finished(id, "done")

# =================================================================== demonstrate (measured power)
func demonstrate(ev: Dictionary) -> bool:
	var s := DBWorldMind.scen(str(ev.sid))
	var at: Vector3 = _ground(pl().global_position + _cam_dir() * -7.0)
	var dummy = world.spawner.spawn_enemy("stone_golem", at, _lvl(0))
	if dummy == null:
		return false
	if dummy.get("brain") != null and dummy.brain.has_method("shutdown"):
		dummy.brain.shutdown()
	dummy.brain = null
	dummy.team = "duel"
	dummy.max_hp = 999999.0
	dummy.hp = dummy.max_hp
	dummy.display_name = "Испытательная мишень"
	dummy.set_meta("wm_dummy", true)
	world.spawner.name_tag(dummy, Color(0.6, 0.9, 1.0))
	live[str(ev.id)] = {"kind": "demo", "dummy": dummy, "t": 0.0, "secs": float(s.p.get("secs", 12.0)), "dmg": 0.0, "started": false, "objs": [], "sid": str(ev.sid)}
	stats.demos += 1
	Events.banner.emit("Демонстрация", "Бейте мишень изо всех сил: %d секунд после первого удара." % int(s.p.get("secs", 12.0)), Color(0.6, 0.9, 1.0))
	if not Events.actor_damaged.is_connected(_on_demo_hit):
		Events.actor_damaged.connect(_on_demo_hit)
	return true

func _on_demo_hit(target, amount: float, src, _dtype: String) -> void:
	if target == null or not is_instance_valid(target) or not target.has_meta("wm_dummy"):
		return
	var s = src
	if s != null and is_instance_valid(s) and s.get("owner_actor") != null and is_instance_valid(s.owner_actor):
		s = s.owner_actor
	if s != pl():
		return
	for id in live:
		var L: Dictionary = live[id]
		if L.get("dummy") == target:
			L.started = true
			L.dmg = float(L.dmg) + amount

func _tick_demo(id: String, L: Dictionary, dt: float) -> void:
	var dummy = L.dummy
	if dummy == null or not is_instance_valid(dummy):
		wm._ev_finished(id, "failed")
		return
	dummy.hp = dummy.max_hp
	if not bool(L.started):
		L.wait = float(L.get("wait", 0.0)) + dt
		if float(L.wait) > 90.0:
			dummy.queue_free()
			wm._ev_finished(id, "refused")
		return
	L.t = float(L.t) + dt
	if float(L.t) < float(L.secs):
		return
	var dps: float = float(L.dmg) / maxf(1.0, float(L.secs))
	var ref: Dictionary = WMPower.ref_hero(_era(), int(pl().level))
	var ratio: float = dps / maxf(1.0, float(ref.dps))
	var s := DBWorldMind.scen(str(L.sid))
	# the scholars now KNOW: the faction's estimate becomes exact
	if str(s.f) != "":
		wm.reveal_to(str(s.f))
	wm.g["measured"] = {"dps": snappedf(dps, 0.1), "ratio": snappedf(ratio, 0.01), "day": Game.game_time, "era": _era()}
	var verdict := "обычный уровень" if ratio < 1.5 else ("впечатляюще" if ratio < 4.0 else "за пределами всех шкал")
	world.ui.open("dialog", {"title": "Результаты замеров", "text": "Урон в секунду: [b]%.0f[/b] — в %.1f раза выше, чем у обычного бойца вашего уровня.\nВывод учёных: %s." % [dps, ratio, verdict],
		"portrait_color": Color(0.6, 0.9, 1.0), "options": [{"text": "Забрать плату", "cb": func(): _demo_pay(id)}]})
	dummy.queue_free()
	L.erase("dummy")
	L.kind = "done"

func _demo_pay(id: String) -> void:
	var ev: Dictionary = wm.ev_by_id(id)
	if ev.is_empty():
		return
	var s := DBWorldMind.scen(str(ev.sid))
	pl().data.gold += int(s.gold) * (_era() + 1)
	wm._ev_finished(id, "done")

# =================================================================== offers (Faction Strategic Response §25)
func offer(ev: Dictionary) -> bool:
	var s := DBWorldMind.scen(str(ev.sid))
	var kind := str(s.p.get("kind", ""))
	var id := str(ev.id)
	var fac := str(s.f)
	var fname: String = DBEras.faction(fac).get("name", "Организация") if fac != "" else "Организация"
	stats.offers += 1
	match kind:
		"study":
			_study(id)
		"hunter_pact":
			world.ui.open("dialog", {"title": "Королевский охотник", "text": "«Союз — или поединок?»", "portrait_color": Color(1.0, 0.65, 0.35), "options": [
				{"text": "Союз на время охоты", "cb": func(): _pact(id, true)},
				{"text": "Поединок до сдачи", "cb": func(): _pact(id, false)}]})
		"guild_dispute":
			var a := str(s.p.get("a", ""))
			var b := str(s.p.get("b", ""))
			world.ui.open("dialog", {"title": "Спор гильдий", "text": "«Решайте: патент получит одна сторона. Вторая этого не забудет.»", "portrait_color": Color(0.8, 0.85, 1.0), "options": [
				{"text": "За «%s»" % DBEras.faction(a).get("name", a), "cb": func(): _dispute(id, a, b)},
				{"text": "За «%s»" % DBEras.faction(b).get("name", b), "cb": func(): _dispute(id, b, a)},
				{"text": "Примирить стороны", "cb": func(): _dispute(id, "", "")}]})
		"amnesty":
			var hf: String = wm._hostile_faction()
			if hf == "":
				return false
			world.ui.open("dialog", {"title": "Предложение амнистии", "text": "«%s предлагает мир. Отбейте у наших врагов один груз — и вражда забудется.»" % DBEras.faction(hf).get("name", hf),
				"portrait_color": Color(0.8, 0.85, 1.0), "options": [
				{"text": "Согласиться на услугу", "cb": func(): _amnesty(id, hf, true)},
				{"text": "Отказаться", "cb": func(): _amnesty(id, hf, false)}]})
		"wanted":
			world.ui.open("dialog", {"title": "Разыскивается легенда", "text": "«За сведения о герое платят. Скажете, где его искать?»", "portrait_color": Color(0.8, 0.85, 1.0), "options": [
				{"text": "Солгать и взять деньги", "cb": func(): _wanted(id, "lie")},
				{"text": "Назваться самому", "cb": func(): _wanted(id, "reveal")},
				{"text": "Промолчать", "cb": func(): _wanted(id, "silent")}]})
		"artifact_bid":
			var fs: Array = DBEras.factions_of(_era()).slice(0, 3)
			var opts: Array = []
			for f in fs:
				var ff: String = f
				opts.append({"text": "Отдать «%s»" % DBEras.faction(ff).get("name", ff), "cb": func(): _bid(id, ff, fs)})
			opts.append({"text": "Оставить себе", "cb": func(): _bid(id, "", fs)})
			world.ui.open("dialog", {"title": "Могущественный артефакт", "text": "«Три организации хотят эту находку. Ваше решение изменит баланс сил.»", "portrait_color": Color(0.8, 0.85, 1.0), "options": opts})
		"ai_talk":
			world.ui.open("dialog", {"title": "Искусственный разум", "text": "«Ваши решения меняют вероятности для миллионов. Я предлагаю координацию.»", "portrait_color": Color(0.5, 1.0, 0.95), "options": [
				{"text": "Сотрудничать", "cb": func(): _ai(id, 1)},
				{"text": "Держаться порознь", "cb": func(): _ai(id, 0)},
				{"text": "Пригрозить отключением", "cb": func(): _ai(id, -1)}]})
		"chrono_order":
			world.ui.open("dialog", {"title": "Посланник Хронопутников", "text": "«Мы следим за швами эпох. Станьте нашим союзником — и разломы перестанут быть для вас тайной.»", "portrait_color": Color(0.4, 0.9, 1.0), "options": [
				{"text": "Заключить союз", "cb": func(): _chrono(id, true)},
				{"text": "Отказаться", "cb": func(): _chrono(id, false)}]})
		_:
			return false
	if fac != "":
		wm.g.fplan[fac] = {"plan": "negotiate", "day": Game.game_time, "name": fname}
	return true

func _study(id: String) -> void:
	var ev: Dictionary = wm.ev_by_id(id)
	var at: Vector3 = _ground(pl().global_position + _cam_dir() * -5.0)
	var L := {"kind": "study", "spot": at, "t": 0.0, "objs": [], "need": 20.0}
	var r := _ring(at, 4.0, Color(0.5, 1.0, 0.7))
	if r != null:
		L.objs.append(r)
	live[id] = L
	ev.state = "active"
	Events.banner.emit("Исследование", "Стойте в круге резонатора 20 секунд.", Color(0.5, 1.0, 0.7))

func _tick_study(id: String, L: Dictionary, dt: float) -> void:
	var d: float = Vector2(pl().global_position.x, pl().global_position.z).distance_to(Vector2(L.spot.x, L.spot.z))
	if d <= 4.5:
		L.t = float(L.t) + dt
	if float(L.t) >= float(L.need):
		var ev: Dictionary = wm.ev_by_id(id)
		var s := DBWorldMind.scen(str(ev.get("sid", "")))
		if str(s.get("f", "")) != "":
			wm.reveal_to(str(s.f))
		pl().data.gold += int(s.get("gold", 0)) * (_era() + 1)
		pl().gain_xp(120 + 10 * int(pl().level))
		L.kind = "done"
		wm._ev_finished(id, "done")

func _pact(id: String, ally_mode: bool) -> void:
	var ev: Dictionary = wm.ev_by_id(id)
	if ally_mode:
		var npc = ev.get("npc")
		var pos: Vector3 = npc.global_position if npc != null and is_instance_valid(npc) else pl().global_position + Vector3(3, 0, 0)
		var rec: Dictionary = world.legends.new_record(npc.display_name.get_slice("· ", 1) if npc != null and is_instance_valid(npc) else "Охотник", {"level": int(pl().level), "class_id": "archer", "archetype": "hunter", "role": "bot", "hunter": true})
		rec.pos = [pos.x, pos.z]
		if npc != null and is_instance_valid(npc):
			npc.queue_free()
		var b = world.spawner.spawn_bot(rec, pos)
		if b != null:
			world.sim.active[rec.id] = b
			b.brain.r_of("player").gratitude = 1.5
			live[id + "_ally"] = {"kind": "ally", "npc": b, "t": 0.0, "secs": 600.0, "ev": id}
		wm.consequence(str(ev.sid), "Королевский охотник идёт с вами.", "offer")
		wm._ev_finished(id, "done")
	else:
		var df := {"era": _era(), "core": "duel", "name": "Поединок с королевским охотником", "desc": "Поединок до сдачи.", "rounds": 1, "unit": "scout", "lvl_add": 3,
			"fac": str(DBWorldMind.scen(str(ev.sid)).f), "gold": 60, "item": "elite", "wm": str(ev.sid)}
		if EraActivities.inst != null:
			var q: Dictionary = EraActivities.inst.start_wm("wm:" + str(ev.sid), df, pl().global_position, "Королевский охотник", {}, {"wm_ev": id, "wm_sid": str(ev.sid)})
			if not q.is_empty():
				ev.state = "active"
				ev["qid"] = str(q.id)
				return
		wm._ev_finished(id, "failed")

func _dispute(id: String, win: String, lose: String) -> void:
	var ev: Dictionary = wm.ev_by_id(id)
	if win != "":
		world.factions.add_rep(win, 20.0, "решение спора")
		world.factions.add_rep(lose, -15.0, "решение спора")
		wm.g.fplan[lose] = {"plan": "grudge", "day": Game.game_time}
		wm.set_flag("dispute_" + lose, Game.game_time)
		wm.consequence(str(ev.sid), "Спор решён в пользу «%s». «%s» затаила обиду." % [DBEras.faction(win).get("name", win), DBEras.faction(lose).get("name", lose)], "offer")
	else:
		var s := DBWorldMind.scen(str(ev.sid))
		world.factions.add_rep(str(s.p.get("a", "")), 5.0, "примирение")
		world.factions.add_rep(str(s.p.get("b", "")), 5.0, "примирение")
		wm.add_karma(1.0, "примирил гильдии")
		wm.consequence(str(ev.sid), "Гильдии примирены.", "offer")
	wm._ev_finished(id, "done")

func _amnesty(id: String, hf: String, yes: bool) -> void:
	var ev: Dictionary = wm.ev_by_id(id)
	if not yes:
		world.factions.add_rep(hf, -5.0, "отказ от амнистии")
		wm._ev_finished(id, "refused")
		return
	var rival := ""
	for f in DBEras.factions_of(_era()):
		if f != hf and world.factions.at_war(hf, f):
			rival = f
			break
	var df := {"era": _era(), "core": "clear", "name": "Услуга ради амнистии", "desc": "Разбейте отряд, мешающий %s." % DBEras.faction(hf).get("name", hf),
		"n": 4, "ids": _ids_of_era(), "fac": hf, "gold": 40, "item": "chest", "wm": str(ev.sid)}
	var rep := {hf: maxi(20, int(-world.factions.rep(hf)))}
	if rival != "":
		rep[rival] = -10
	if EraActivities.inst != null:
		var q: Dictionary = EraActivities.inst.start_wm("wm:" + str(ev.sid), df, pl().global_position, "Посланник", rep, {"wm_ev": id, "wm_sid": str(ev.sid)})
		if not q.is_empty():
			ev.state = "active"
			ev["qid"] = str(q.id)
			wm.g.fplan[hf] = {"plan": "truce", "day": Game.game_time}
			return
	wm._ev_finished(id, "failed")

func _wanted(id: String, how: String) -> void:
	var ev: Dictionary = wm.ev_by_id(id)
	var s := DBWorldMind.scen(str(ev.sid))
	var fac := str(s.f)
	match how:
		"lie":
			pl().data.gold += 40 * (_era() + 1)
			wm.add_karma(-1.0, "ложь ради денег")
			# the organisation is misled: its estimate drops and the hunt looks elsewhere
			if fac != "":
				var e: Dictionary = wm.g.known_f.get(fac, {})
				e["tier"] = maxf(0.0, float(e.get("tier", 0.0)) - 1.5)
				e["conf"] = float(e.get("conf", 0.0)) * 0.5
				wm.g.known_f[fac] = e
			wm.consequence(str(ev.sid), "Организация получила ложный след.", "offer")
		"reveal":
			if fac != "":
				wm.reveal_to(fac)
			if wm.karma() >= 0.0:
				if fac != "":
					world.factions.add_rep(fac, 15.0, "открытая встреча")
					wm.g.fplan[fac] = {"plan": "recruit", "day": Game.game_time}
				wm.consequence(str(ev.sid), "Вы назвались — организация предлагает работу, а не охоту.", "offer")
			else:
				if wm.hunt != null:
					wm.hunt.open_contract("mercs", "hostile_rep", str(ev.sid), fac)
				wm.consequence(str(ev.sid), "Вы назвались — и за вашу голову объявили награду.", "offer")
		_:
			pass
	wm._ev_finished(id, "done")

func _bid(id: String, to: String, fs: Array) -> void:
	var ev: Dictionary = wm.ev_by_id(id)
	if to == "":
		pl().data.inv.add(ItemDB.random_for_era(_era(), int(pl().level), "elite", 0.3))
		for f in fs:
			world.factions.add_rep(f, -8.0, "артефакт оставлен себе")
		wm.consequence(str(ev.sid), "Артефакт остался у вас. Все три стороны недовольны.", "offer")
	else:
		world.factions.add_rep(to, 25.0, "получили артефакт")
		pl().data.gold += 150 * (_era() + 1)
		for f in fs:
			if f != to:
				world.factions.add_rep(f, -10.0, "артефакт ушёл к другим")
				if world.factions.rep(f) <= -20.0 and wm.hunt != null:
					wm.hunt.open_contract("artifact", "artifact", str(ev.sid), f)
		wm.consequence(str(ev.sid), "Артефакт достался «%s»." % DBEras.faction(to).get("name", to), "offer")
	wm._ev_finished(id, "done")

func _ai(id: String, stance: int) -> void:
	var ev: Dictionary = wm.ev_by_id(id)
	var fac := str(DBWorldMind.scen(str(ev.sid)).f)
	match stance:
		1:
			world.factions.add_rep(fac, 20.0, "сотрудничество с ИИ")
			world.factions.add_rep("synth_legion", -10.0, "союз с Нексусом")
		-1:
			world.factions.add_rep(fac, -15.0, "угроза ИИ")
			wm.g.fplan[fac] = {"plan": "contain", "day": Game.game_time}
		_:
			pass
	wm.consequence(str(ev.sid), ["Вы пригрозили ИИ.", "Вы держитесь порознь с ИИ.", "Вы согласились на координацию с ИИ."][stance + 1], "offer")
	wm._ev_finished(id, "done")

func _chrono(id: String, yes: bool) -> void:
	var ev: Dictionary = wm.ev_by_id(id)
	if yes:
		world.factions.add_rep("chronowalkers", 25.0, "союз")
		wm.set_flag("chrono_ally", Game.game_time)
		wm.consequence(str(ev.sid), "Союз с Хронопутниками заключён.", "offer")
		wm._ev_finished(id, "done")
	else:
		wm._ev_finished(id, "refused")

# =================================================================== ally
func ally(ev: Dictionary) -> bool:
	var rid: String = wm._ally_record()
	if rid == "":
		return false
	var r := Rivals.get_rec(rid)
	var pos: Vector3 = _ground(pl().global_position - _cam_dir() * 30.0)
	var rec: Dictionary = world.legends.new_record(str(r.get("name", "Союзник")), {"level": maxi(int(r.get("level", 1)), int(pl().level) - 1), "class_id": str(r.get("class_id", "warrior")), "archetype": "defender", "role": "bot"})
	rec.pos = [pos.x, pos.z]
	var b = world.spawner.spawn_bot(rec, pos)
	if b == null:
		return false
	world.sim.active[rec.id] = b
	Rivals.bind_light(b, r)
	b.brain.r_of("player").gratitude = 2.0
	live[str(ev.id) + "_ally"] = {"kind": "ally", "npc": b, "t": 0.0, "secs": 900.0, "ev": str(ev.id)}
	Rivals.remember(r, "together", {"place": Rivals.place_at(pos)})
	Events.notify.emit("%s идёт к вам на помощь." % str(r.get("name", "")), Color(0.7, 1.0, 0.7))
	wm._ev_finished(str(ev.id), "done")
	return true

func _tick_ally(id: String, L: Dictionary, dt: float) -> void:
	var b = L.npc
	L.t = float(L.t) + dt
	if b == null or not is_instance_valid(b) or b.is_dead or float(L.t) > float(L.secs):
		if b != null and is_instance_valid(b) and not b.is_dead:
			VFX.text(b.global_position + Vector3(0, 2.4, 0), "Мне пора. Удачи!", Color(0.7, 1.0, 0.7), 0.8)
		live.erase(id)
		return
	var p = pl()
	var threat := false
	for a in Game.actors_near(p.global_position, 16.0):
		if is_instance_valid(a) and not a.is_dead and a != b and Game.is_enemy(p, a) and a.get("yielding") != true:
			b.add_aggro(a, 20.0)
			threat = true
	if b.get("brain") == null or b.brain.goal == "fight":
		return
	if threat:
		b.brain.think_t = 0.0
		return
	if b.global_position.distance_to(p.global_position) > 5.0:
		b.brain.walk_to(p.global_position + Vector3(2.0, 0, -2.0), 1.2)

# =================================================================== rival return (§23, §33)
func start_rival(ev: Dictionary) -> void:
	var rid: String = wm._rival_ready()
	if rid == "" or Rivals.inst == null:
		wm._ev_finished(str(ev.id), "missed")
		return
	var r := Rivals.get_rec(rid)
	var a = Rivals.inst.spawn_for_encounter(r)
	wm.consequence(str(ev.sid), "%s вернулся (возвращение №%d)." % [Rivals.full_name(r), int(r.get("returns", 0))], "rival")
	ev.npc = null
	wm._ev_finished(str(ev.id), "done" if a != null else "started")

# =================================================================== tactical ambush (§10)
## A prepared ambush: reason, place, leader, composition chosen against the
## hero's known style, spring conditions, an encircling plan and retreat rules.
func plan_ambush(ev: Dictionary) -> bool:
	var s := DBWorldMind.scen(str(ev.sid))
	var p: Dictionary = s.p
	var from: Vector3 = pl().global_position
	var place := Vector3.INF
	if str(p.get("place", "")) != "":
		place = _poi(from, str(p.place), 400.0)
	if place == Vector3.INF:
		place = wild_spot(from, 40.0, 70.0)
	var know: float = wm.known_here()
	var magic_hero: bool = int(wm.g.magic_uses) > 20 or WMPower.weapon_dps(pl()).cat == "staff"
	var plan := build_ambush_plan(place, know, magic_hero, p.get("ids", _ids_of_era()), str(p.get("plan", "")), ward_known())
	# the leader judges BEFORE springing: a target far too strong — call it off
	if bool(plan.abort):
		stats.ambush_aborted += 1
		var tr := _obj_at(place, "clue", "Брошенная засада", func(_a = null): Events.notify.emit("Здесь ждали вас — и передумали. Следы уходят прочь.", Color(0.9, 0.9, 0.7)))
		wm.consequence(str(ev.sid), "Засада отменена: главарь счёл вас слишком опасным.", "ambush")
		live[str(ev.id)] = {"kind": "ambush", "objs": [tr], "state": "aborted", "t": 0.0}
		wm._ev_finished(str(ev.id), "done")
		return true
	var actors: Array = []
	var leader = null
	for slot in plan.slots:
		var e = world.spawner.spawn_enemy(str(slot.id), slot.pos, _lvl(int(slot.get("lvl", 0))))
		if e == null:
			continue
		e.set_meta("road_ambush", true)
		e.apply_status("stealth", 999.0)
		if e.rig:
			e.rig.crouch = true
		e.brain.hold(9999.0)             # waits in place (an «idle» bot re-thinks after 2 s and wanders off)
		e.home = slot.pos
		if str(slot.role) == "ranged" and EraActivities.inst != null:
			var re = world.sys("road_encounters")
			if re != null and re.has_method("give_ranged"):
				re.give_ranged(e)
		if str(slot.role) == "leader":
			leader = e
			e.elite = true
			e.display_name = "Командир засады · " + e.display_name
			if bool(plan.anti_magic):
				var ad := WMAdaptive.new()
				ad.setup(e, ["anti_magic"], false, {})
				e.add_child(ad)
		actors.append(e)
	if actors.is_empty():
		return false
	stats.ambush_planned += 1
	var objs: Array = []
	if str(p.get("plan", "")) == "meeting":
		var q: Dictionary = world.quests._q("wm", str(s.n), str(s.d), [world.quests._obj("wm_reach", "Прийти на встречу (это может быть ловушка)", 1, {"pos": [place.x, place.z]})], {"gold": 0, "xp": 80}, {"wm_ev": str(ev.id), "wm_sid": str(ev.sid), "abandonable": true})
		world.quests.accept(q)
		ev["qid"] = str(q.id)
	live[str(ev.id)] = {"kind": "ambush", "plan": plan, "actors": actors, "leader": leader, "place": place, "state": "set", "t": 0.0, "objs": objs, "sid": str(ev.sid)}
	ev.state = "active"
	if str(p.get("plan", "")) != "meeting":
		wm.say(str(s.say), Color(1.0, 0.75, 0.55), true)
	return true

## The hero is known to fight behind bullet barriers (mirror veil or stronger, used often).
func ward_known() -> bool:
	var p = pl()
	if p == null or p.data == null:
		return false
	return DBWards.best_stage(p.data) >= 3 and int(wm.g.get("ward_uses", 0)) >= 5

## The plan itself (testable without spawning).
func build_ambush_plan(place: Vector3, know: float, magic_hero: bool, ids: Array, kind: String, ward_hero := false) -> Dictionary:
	var n: int = 4 + mini(2, int(know))
	var courage: float = 2.0 + 0.3 * float(n)
	var plan := {"reason": {"counter": "расчёт на прошлый бой", "steel": "перехват по приказу организации", "meeting": "назначенная встреча"}.get(kind, "засада на дороге"),
		"place": [place.x, place.z], "target": "герой", "n": n, "know": know, "abort": know >= courage + 1.2,
		"anti_magic": magic_hero or ward_hero, "ranged_share": 0.5 if magic_hero else 0.34, "spring_r": 15.0, "retreat": "командир пал или потеряна половина", "slots": [],
		"ward_aware": ward_hero}
	# DEFENCE 3.0: they know the hero stops bullets with barriers — fewer guns, more
	# blades that close in, and the leader brings anti-magic (it dispels a barrier)
	if ward_hero:
		plan.ranged_share = 0.2
		plan.reason = str(plan.reason) + "; знают о пулевых барьерах — больше клинков и антимагия"
	var dir := Vector3(1, 0, 0).rotated(Vector3.UP, randf() * TAU)
	var side := dir.cross(Vector3.UP).normalized()
	var ranged_n: int = maxi(1, roundi(float(n) * float(plan.ranged_share)))
	for i in n:
		var role := "melee"
		if i == 0:
			role = "leader"
		elif i <= ranged_n:
			role = "ranged"
		# an arc on both sides of the kill zone; archers further back on the flanks
		var sgn := 1.0 if i % 2 == 0 else -1.0
		var dist: float = 10.0 if role != "ranged" else 16.0
		var along: float = float(i / 2) * 3.0 - 3.0
		var pos: Vector3 = place + side * sgn * dist + dir * along
		plan.slots.append({"id": str(ids[i % ids.size()]), "role": role, "pos": _ground(pos), "lvl": 2 if role == "leader" else 0})
	return plan

func _tick_ambush(id: String, L: Dictionary, dt: float) -> void:
	if str(L.get("state", "")) == "aborted":
		L.t = float(L.t) + dt
		if float(L.t) > 300.0:
			live.erase(id)
		return
	var p = pl()
	var place: Vector3 = L.place
	var d: float = Vector2(p.global_position.x, p.global_position.z).distance_to(Vector2(place.x, place.z))
	var actors: Array = L.actors
	if str(L.state) == "set":
		var spotted := false
		for a in actors:
			if is_instance_valid(a) and not a.is_dead and a.global_position.distance_to(p.global_position) < 6.0:
				spotted = true
		if d < float(L.plan.spring_r) or spotted:
			L.state = "sprung"
			var ev: Dictionary = wm.ev_by_id(id)
			if not ev.is_empty() and str(ev.get("qid", "")) != "":
				var q: Dictionary = world.quests.by_id(str(ev.qid))
				if not q.is_empty():
					world.quests.advance(q, "wm_reach")
			var alive: Array = []
			for a in actors:
				if is_instance_valid(a) and not a.is_dead:
					a.statuses.erase("stealth")
					if a.rig:
						a.rig.crouch = false
					a.brain.think_t = 0.0
					a.add_aggro(p, 90.0)
					alive.append(a)
			if not alive.is_empty():
				var gid := _new_group(alive, "commit")
				if L.leader != null and is_instance_valid(L.leader):
					groups[gid].leader = L.leader
				L["group"] = gid
			Events.banner.emit("Засада!", "%s. Командир: %s." % [str(L.plan.reason).capitalize(), L.leader.display_name if L.leader != null and is_instance_valid(L.leader) else "?"], Color(1.0, 0.45, 0.3))
		elif d > 260.0:
			for a in actors:
				if is_instance_valid(a):
					a.queue_free()
			wm._ev_finished(id, "missed")
			live.erase(id)
		return
	var left := 0
	for a in actors:
		if is_instance_valid(a) and not a.is_dead and not a.get("yielding") and str(a.get_meta("wm_stance", "")) != "flee":
			left += 1
	if left == 0:
		var s := DBWorldMind.scen(str(L.sid))
		var fled := 0
		for a in actors:
			if is_instance_valid(a) and not a.is_dead:
				fled += 1
		if fled > 0:
			wm.deed("ambush", place, 0.9, "уцелевшие из засады")
		wm.consequence(str(L.sid), "Засада отбита%s." % (", уцелевшие разнесут весть" if fled > 0 else ""), "ambush")
		if str(s.f) != "" and int(s.rep) != 0:
			world.factions.add_rep(str(s.f), float(s.rep), "засада отбита")
		pl().data.gold += int(s.gold) * (_era() + 1)
		live.erase(id)
		wm._ev_finished(id, "done")
