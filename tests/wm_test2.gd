extends Node
## WORLD MIND 2.0 — tests §30 (stage VII), §31, §32, §33 and part of §34.
## The modern era: a weak hero (common gear, an injury) is offered local
## matters, never a titan; the city keeps its routines, a scholar walks up
## with a request and the incident lies OUTSIDE the town, a hunter waits
## outside the walls; the higher trial opens only by conditions and is a
## prepared quest, not an instant attack; a beaten rival recovers elsewhere,
## learns, changes, waits for the right moment, returns once and remembers.

func _ready() -> void:
	seed(7373)
	get_tree().root.theme = UITheme.make()
	SaveSys.delete_all()
	Chronicle.clear()
	Profile.new_character("Новичок", "warrior", false, {"skin": 1, "hair": 1, "hair_color": 1, "beard": 0, "cloth": 0})
	Profile.world_seed = 737373
	Profile.current_era = 3
	Settings.cinematics = 0
	Settings.wm_events = "balanced"
	Settings.wm_hunt = "on"
	Settings.wm_trials = "normal"
	Settings.wm_notify = "all"
	var h := H.new()
	get_tree().root.add_child.call_deferred(h)
	Game.start("world")

class H:
	extends Node
	var pass_n := 0
	var fail_n := 0
	var w
	var pl
	var wm
	var rv
	var cap: Dictionary = {}
	var civil_hits := 0
	var guard_defense := 0
	var civil_detail: Array = []

	func ck(nm: String, ok: bool, extra := "") -> void:
		if ok:
			pass_n += 1
		else:
			fail_n += 1
		print("CHECK ", "OK   " if ok else "FAIL ", nm, ("  (" + extra + ")") if extra != "" else "")

	func wait(s: float) -> void:
		await get_tree().create_timer(s, true, false, true).timeout

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		_run()

	# ------------------------------------------------------------------ helpers
	func ground(p: Vector3) -> Vector3:
		if w.terrain and w.terrain.has_method("force_load_around"):
			w.terrain.force_load_around(p)
		p.y = w.ground_height(p)
		return p

	func put(p: Vector3) -> void:
		var q := ground(p)
		q.y += 0.3
		pl.global_position = q
		pl.velocity = Vector3.ZERO

	func calm() -> void:
		pl.combat_t = 99.0
		wm.since_climax = 999.0

	func set_level(lv: int) -> void:
		pl.level = lv
		pl.data.level = lv
		pl.refresh_gear()

	func set_hour(hh: float) -> void:
		Game.game_time = floor(Game.game_time) + 1.0 + hh / 24.0

	func top():
		return w.ui.stack.back() if not w.ui.stack.is_empty() else null

	func dialog_opts() -> Array:
		var t = top()
		if t == null or w.ui.top_name() != "dialog":
			return []
		return t.args.get("options", [])

	func dialog_text() -> String:
		var t = top()
		if t == null or w.ui.top_name() != "dialog":
			return ""
		return str(t.args.get("title", "")) + "\n" + str(t.args.get("text", ""))

	func opt(prefix: String) -> Dictionary:
		for o in dialog_opts():
			if str(o.text).begins_with(prefix):
				return o
		return {}

	func has_opt(prefix: String) -> bool:
		return not opt(prefix).is_empty()

	func choose(prefix: String) -> bool:
		var o := opt(prefix)
		if o.is_empty():
			print("  no option ", prefix, " in ", dialog_opts().map(func(x): return x.text))
			return false
		if o.get("close", true):
			w.ui.close(top())
		var cb: Callable = o.get("cb", Callable())
		if cb.is_valid():
			cb.call()
		await get_tree().process_frame
		return true

	func close_ui() -> void:
		for i in 6:
			if w.ui.top_name() != "":
				w.ui.close_top()
				await get_tree().process_frame

	func wait_dialog(secs: float) -> bool:
		var t := 0.0
		while t < secs:
			if w.ui.top_name() == "dialog":
				return true
			calm()
			await wait(0.25)
			t += 0.25
		return w.ui.top_name() == "dialog"

	func clear_hostiles(c: Vector3, r: float) -> void:
		for a in Game.actors_near(c, r):
			if a == pl or not is_instance_valid(a) or a.is_dead:
				continue
			if a.has_meta("wm_ev") or a.has_meta("wm_hunter"):
				continue
			if Game.is_enemy(pl, a) or a.get("kind") == "beast":
				a.queue_free()

	func drop_pending() -> void:
		for ev in wm.events.duplicate():
			if str(ev.state) in ["approach", "offer", "omen", "linger"]:
				if str(ev.get("group", "")) != "":
					wm.cores._group_stance(str(ev.group), "leave")
				wm._ev_finished(str(ev.id), "missed")

	func quiet() -> void:
		await close_ui()
		clear_hostiles(pl.global_position, 150.0)
		drop_pending()
		await wait(0.3)
		drop_pending()
		calm()

	## a place in the wild: inside the map, far from settlements
	func wild_point(min_d: float) -> Vector3:
		var lim: float = float(w.world_half) - 160.0
		var best := Vector3.ZERO
		var best_d := -1.0
		for i in 300:
			var p := Vector3(randf_range(-lim, lim), 0, randf_range(-lim, lim))
			var dmin := 1.0e9
			for s in w.gen.settlements:
				dmin = minf(dmin, Vector2(s.pos.x, s.pos.y).distance_to(Vector2(p.x, p.z)))
			if dmin > best_d:
				best_d = dmin
				best = p
			if dmin >= min_d:
				break
		return ground(best)

	func hunter_bodies(hid: String) -> int:
		var n := 0
		for a in Game.actors_near(pl.global_position, 500.0):
			if is_instance_valid(a) and not a.is_dead and str(a.get_meta("wm_hunter", "")) == hid:
				n += 1
		return n

	func folk() -> Array:
		var out: Array = []
		for a in w.settlement_npcs.get(str(cap.get("id", "")), []):
			if is_instance_valid(a) and not a.is_dead:
				out.append(a)
		return out

	func _civil_hit(t, amount: float, src, _dt: String) -> void:
		if cap.is_empty() or t == null or src == null or not is_instance_valid(t) or not is_instance_valid(src):
			return
		if t == pl or src == pl:
			return
		# guards repelling a hostile creature that wandered in is the town defending itself, not anarchy
		if str(src.get("role")) in ["guard", "soldier"] and (CityPeace.hostile_kind(t) or Game.is_enemy(src, t) and str(t.get("team")) in ["monster", "bandit", "boss"]):
			guard_defense += 1
			return
		var c: Vector3 = Vector3(cap.pos.x, 0, cap.pos.y)
		if Vector2(t.global_position.x - c.x, t.global_position.z - c.z).length() < float(cap.get("radius", 40.0)) + 10.0:
			civil_hits += 1
			if civil_detail.size() < 6:
				civil_detail.append("%s → %s %.0f" % [str(src.display_name), str(t.display_name), amount])

	# ================================================================== the run
	func _run() -> void:
		await wait(1.0)
		while Game.world == null or Game.world.player == null or WorldMind.inst == null:
			await wait(0.2)
		w = Game.world
		pl = w.player
		await wait(2.0)
		wm = WorldMind.inst
		rv = Rivals.inst
		wm.director_on = false
		pl.apply_status("invuln", 999999.0)
		ck("0) World Mind runs in the modern era (IV), offline", wm != null and Profile.current_era == 3 and wm.cores != null and wm.hunt != null and wm.divine != null)
		var only: String = OS.get_environment("WM_ONLY")      # debugging: run a subset
		if only == "" or "weak" in only:
			await _weak_hero()
		if only == "" or "city" in only:
			await _city()
		if only == "" or "trial" in only:
			await _higher_trial()
		if only == "" or "rival" in only:
			await _rival_return()
		if only == "" or "ambush" in only:
			await _ambush()
		if only == "" or "cross" in only:
			await _cross_era()
		if only == "" or "cross" in only:
			await _hunter_withdraws()
		if only == "" or "logic" in only:
			_logic_checks()
		print("WM2_STATS ", WorldMind.stats, " cores=", WMCores.stats, " hunt=", WMHunt.stats, " rivals=", Rivals.stats)
		print("WM2_DONE pass=%d fail=%d" % [pass_n, fail_n])
		get_tree().quit()

	# ------------------------------------------------------------------ §31 weak hero
	func _weak_hero() -> void:
		var base_id := ""
		for id in ItemDB.BASES:
			var b: Dictionary = ItemDB.BASES[id]
			if int(b.get("era", -1)) == 3 and str(b.get("slot", "")) == "main" and float(b.get("dmg", 0.0)) > 0.0 and str(b.get("cat", "")) != "staff":
				base_id = id
				break
		var low: int = w.spawner.era_level_range().x      # the lowest level of the era: a newcomer here
		set_level(low)
		var common := ItemDB.create(base_id, 1, low, null, false)
		pl.data.inv.add(common)
		pl.data.inv.equip_item(common)
		pl.refresh_gear()
		var p0: Dictionary = WMPower.evaluate(pl, wm.practice())
		pl.data.injuries.append({"id": 900, "zone": "arm_r", "type": "cut", "sev": 2, "bleed": 0, "bandaged": true, "treated": false, "splinted": false,
			"infect": 0.0, "infected": false, "worsen": 0.0, "heal": 0.0, "clot": 0.0, "t": Game.game_time, "src": "тест"})
		var p1: Dictionary = WMPower.evaluate(pl, wm.practice())
		print("  weak hero: %s → injured %s  %s" % [str(p0.score), str(p1.score), str(p1.reasons)])
		ck("31) a lvl-%d hero (the era's lowest) with a common %s is rated an ordinary traveller (tier I)" % [low, str(common.get("name", ""))], int(p0.tier) == 1 and int(p1.tier) == 1, "score %.2f" % float(p0.score))
		ck("…a fresh injury lowers the evaluation (and is named as a reason)", float(p1.score) < float(p0.score) and str(p1.reasons).contains("травмы"), "%.2f → %.2f" % [float(p0.score), float(p1.score)])
		var c: Dictionary = wm.context()
		ck("…World Mind sees it: tier I, injured, nobody knows him here", int(c.tier) == 1 and bool(c.injured) and float(c.known) < 1.0, wm._ctx_brief(c))
		# nothing too big is even eligible
		var big: Array = []
		var big_closed := 0
		for sid in DBWorldMind.of_era(3):
			var s := DBWorldMind.scen(sid)
			if str(s.cat) == "legend" or str(s.core) in ["divine", "trial", "hunt_contract"] or int(s.c.get("tier", 0)) >= 3:
				big.append(sid)
				if not wm.eligible(sid, c).ok:
					big_closed += 1
		ck("…no titan, no trial, no hunters on his trail: every legend / trial / hunt scenario is closed for him", big.size() >= 4 and big_closed == big.size(), "%d of %d closed" % [big_closed, big.size()])
		ck("…the higher trial names the reason", str(wm.eligible("x80", c).why).contains("сила"), str(wm.eligible("x80", c).why))
		# what the director really offers him
		wm.pace = "calm"
		var picks := {}
		var cats := {}
		var mem0: Array = wm.g.memory.duplicate()
		for i in 60:
			wm.g.memory = mem0.duplicate()
			var sid: String = wm.choose(c)
			if sid != "":
				picks[sid] = int(picks.get(sid, 0)) + 1
				cats[str(DBWorldMind.scen(sid).cat)] = true
		wm.g.memory = mem0
		var too_big := 0
		for sid in picks:
			if sid in big:
				too_big += 1
		print("  weak hero picks: ", picks, " cats ", cats.keys())
		ck("…the director offers him real, smaller matters (search, local trouble, investigations)", picks.size() >= 3 and too_big == 0, str(picks))
		ck("…of more than one kind (variety without chaos)", cats.size() >= 2, str(cats.keys()))
		var u_low: Dictionary = wm.utility("x65", c)
		ck("…explorations are weighted up for a beginner (a stated reason)", str(u_low.why).contains("начинающему"), str(u_low.why))
		ck("…the enemies he meets are scaled to him (level ≤ hero + 1)", wm.cores._lvl(0) <= pl.level + 1 and wm.cores._lvl(2) <= pl.level + 2, "%d / %d vs hero %d" % [wm.cores._lvl(0), wm.cores._lvl(2), pl.level])
		var hunts0: int = wm.hunt.active_count()
		for i in 3:
			wm.hunt.on_deed("boss", pl.global_position)
		ck("…a few ordinary victories send no hunter after a nobody", wm.hunt.active_count() == hunts0)

	# ------------------------------------------------------------------ §32 the modern city
	func _city() -> void:
		cap = w.director.capital()
		if cap.is_empty():
			ck("32) a city exists", false)
			return
		var cpz = CityPeace.inst
		var cp := Vector3(cap.pos.x, 0, cap.pos.y)
		w.terrain.force_load_around(cp)
		await wait(1.0)
		set_hour(12.2)
		put(cp + Vector3(6, 0, 6))
		await wait(3.0)
		cpz.cities[cap.id].last_raid = Game.game_time
		var arr: Array = w.settlement_npcs.get(cap.id, [])
		var c_own: Dictionary = cap.duplicate()
		c_own.owner = w.factions.settlement_owner(cap.id)
		for i in 18:
			var p: Vector3 = cp + Vector3(randf_range(-22, 22), 0, randf_range(-22, 22))
			var v = w.spawner.spawn_villager(c_own, ground(p), "guard" if i % 6 == 0 else "villager")
			if v:
				arr.append(v)
		w.settlement_npcs[cap.id] = arr
		Events.actor_damaged.connect(_civil_hit)
		for a in folk():
			if a.get("brain") != null:
				a.brain.think_t = 0.0
		await wait(20.0)
		var acts := {}
		for a in folk():
			var pa: Dictionary = a.get_meta("plan", {})
			var act := str(pa.get("act", ""))
			if act != "":
				acts[act] = int(acts.get(act, 0)) + 1
		print("  city %s (%s): folk %d, activities %s" % [str(cap.get("name", "")), str(cap.get("type", "")), folk().size(), str(acts)])
		var trades := {}
		for a in w.settlement_npcs.get(str(cap.get("id", "")), []):
			if is_instance_valid(a) and str(a.get_meta("prof", "")) not in ["", "commoner", "guard"]:
				trades["%s/%s" % [str(a.get_meta("prof", "")), "dead" if a.is_dead else str(a.get_meta("plan", {}).get("act", "-"))]] = 1
		print("  city trades: ", trades.keys())
		ck("32) the modern city lives its routine: people work, trade, eat, keep posts", acts.size() >= 3 and (acts.has("work") or acts.has("trade")), str(acts))
		ck("…no shooting in the streets while the hero walks around", civil_hits == 0, "%s; guards repelled hostile creatures %d×" % [str(civil_detail), guard_defense])
		ck("…the city stays peaceful", cpz.state_of(cap.id) in ["peaceful", "tense"], cpz.state_of(cap.id))
		# a person walks up with a request
		await quiet()
		var c: Dictionary = wm.context()
		ck("…World Mind knows the hero is in town", str(c.at) == "town", str(c.at))
		var ev: Dictionary = wm.start_scenario("x65")
		var npc = ev.get("npc")
		var d0: float = npc.global_position.distance_to(pl.global_position) if npc != null and is_instance_valid(npc) else 0.0
		if OS.get_environment("WM_TRACE") != "":
			for i in 16:
				var n = ev.get("npc")
				print("  x65 t=%d state=%s npc=%s goal=%s d=%.1f pos=%s plan=%s top=%s busy=%s" % [i * 3, str(ev.get("state")), (n.display_name if n != null and is_instance_valid(n) else "-"),
					str(n.brain.goal) if n != null and is_instance_valid(n) and n.get("brain") != null else "-",
					n.global_position.distance_to(pl.global_position) if n != null and is_instance_valid(n) else -1.0, str(n.global_position) if n != null and is_instance_valid(n) else "-",
					str(n.get_meta("plan", {}).get("act", "")) if n != null and is_instance_valid(n) else "-", w.ui.top_name(), wm.busy_reason()])
				if w.ui.top_name() == "dialog":
					break
				await wait(3.0)
		var okd: bool = await wait_dialog(45.0)
		ck("…a scholar walks up through the street (from out of sight) and asks for help", okd and d0 >= 18.0 and dialog_text().contains("Учёный"), "%.0f m · %s" % [d0, dialog_text().left(60)])
		await choose("Согласиться")
		await wait(0.6)
		var q: Dictionary = w.quests.by_id(str(wm.ev_by_id(str(ev.id)).get("qid", ev.get("qid", ""))))
		var outside := 0
		var places := 0
		var L: Dictionary = wm.cores.live.get(str(ev.id), {})
		for o in L.get("objs", []):
			if o != null and is_instance_valid(o):
				places += 1
				if cpz.city_at(o.global_position, 0.0) == null:
					outside += 1
		if places == 0 and not q.is_empty():
			for ob in q.get("objectives", []):
				var xy: Array = ob.get("pos", ob.get("area", []))
				if xy.size() >= 2:
					places += 1
					if cpz.city_at(Vector3(float(xy[0]), 0, float(xy[1])), 0.0) == null:
						outside += 1
		ck("…the incident lies OUTSIDE the city: real places to go to", places >= 1 and outside == places, "%d of %d outside, quest %s" % [outside, places, str(q.get("title", "-"))])
		# omens of danger are weighted down in town (threats come outside)
		var fc: Dictionary = c.duplicate()
		fc.hostile_fac = true
		fc.pace = "calm"
		var u_town: float = float(wm.utility("x63", fc).u)
		fc.at = "wild"
		var u_wild: float = float(wm.utility("x63", fc).u)
		ck("…a danger omen is much less likely in town than in the wild", u_town < u_wild * 0.5, "%.2f vs %.2f" % [u_town, u_wild])
		# a hunter does not turn the town into a battlefield
		await close_ui()
		wm.g.hunt_last = -99.0
		var opened: bool = wm.hunt.open_contract("mercs", "fame", "x63")
		var h: Dictionary = wm.hunt.active_list().back() if not wm.hunt.active_list().is_empty() else {}
		ck("…(the test opens a contract on the hero)", opened and not h.is_empty())
		if h.is_empty():
			return
		var hid := str(h.id)
		h.pos = [pl.global_position.x + 200.0, pl.global_position.z]
		h.stage = 7
		for i in 16:
			calm()
			wm.hunt._try_intercept(h)
			await wait(0.25)
		ck("…a hunter waits outside the walls: no fight in the streets", int(h.stage) == 7 and hunter_bodies(hid) == 0 and bool(h.get("waits", false)), "stage %d bodies %d" % [int(h.stage), hunter_bodies(hid)])
		ck("…and still nobody fought in town", civil_hits == 0, "%s; guards repelled hostile creatures %d×" % [str(civil_detail), guard_defense])
		# one hunter encounter at a time: any other hunt the world opened meanwhile is set aside here
		for h0 in wm.hunt.active_list():
			if str(h0.id) != hid:
				h0.status = "done"
		var W := wild_point(300.0)
		put(W)
		await wait(1.0)
		if not wm.hunt.live.has(hid):
			# (the hero «moved» 300 m in a blink: the hunter is put back on his trail) — unless he
			# already stepped out during that second
			h.pos = [W.x + 200.0, W.z]
			h.stage = 7
		var t := 0.0
		var blocks := {}
		while int(h.stage) == 7 and t < 8.0:
			calm()
			var b: String = wm.hunt.intercept_block(h)
			if b != "":
				blocks[b] = int(blocks.get(b, 0)) + 1
			wm.hunt._try_intercept(h)
			await wait(0.25)
			t += 0.25
		var live_info: Array = []
		for k in wm.hunt.live.keys():
			var h1: Dictionary = wm.hunt.hunts().get(k, {})
			if not h1.is_empty():
				live_info.append("%s %s/%s st%d" % [str(h1.kind), str(h1.reason), str(h1.sid), int(h1.stage)])
		ck("…outside the town he does come", int(h.stage) == 8 and hunter_bodies(hid) >= 1, "stage %d, waited because: %s, events %s, live %s" % [int(h.stage), str(blocks), str(wm.events.map(func(e): return "%s/%s" % [e.sid, e.state])), str(live_info)])
		for a in Game.actors_near(pl.global_position, 500.0):
			if is_instance_valid(a) and str(a.get_meta("wm_hunter", "")) == hid:
				a.queue_free()
		h.status = "done"
		wm.hunt.live.erase(hid)
		Events.actor_damaged.disconnect(_civil_hit)
		await wait(0.5)

	# ------------------------------------------------------------------ §30 stage VII — the higher trial
	func _higher_trial() -> void:
		await quiet()
		var c: Dictionary = wm.context()
		wm.forced_ctx = {"tier": 5}          # (the power is forced; the conditions below are real)
		wm.g.bosses_era["3"] = 1
		c = wm.context()
		var e1: Dictionary = wm.eligible("x80", c)
		wm.g.bosses_era["3"] = 2
		c = wm.context()
		var e2: Dictionary = wm.eligible("x80", c)
		ck("30-VII) the higher trial needs real deeds: with one boss of the era beaten it stays closed", not e1.ok and str(e1.why).contains("мало"), str(e1.why))
		ck("…after the second boss it opens (tier V, two bosses)", e2.ok, str(e2.why))
		var ev: Dictionary = wm.start_scenario("x80")
		var okd: bool = await wait_dialog(20.0)
		ck("…it begins as an omen and an offer, not an attack", okd and str(wm.ev_by_id(str(ev.id)).get("state", "")) == "offer" and wm.divine.cur.is_empty(), dialog_text().left(70))
		ck("…the hero may prepare, scout, accept or refuse", has_opt("Согласиться") and has_opt("Подготовиться") and has_opt("Разузнать о противнике") and has_opt("Отказаться"))
		await choose("Разузнать о противнике")
		ck("…scouting tells phases and real mechanics", dialog_text().contains("Фаз") and dialog_text().length() > 80, dialog_text().left(90))
		await choose("Принять вызов")
		await wait(0.5)
		var q: Dictionary = w.quests.by_id(str(wm.ev_by_id(str(ev.id)).get("qid", "")))
		var cur: Dictionary = wm.divine.cur
		var spot: Vector3 = cur.get("spot", Vector3.ZERO)
		ck("…a real quest with a place far away; nothing has spawned at the hero", not q.is_empty() and not cur.is_empty() and spot.distance_to(pl.global_position) >= 100.0 and (cur.get("boss") == null),
			"%.0f m" % spot.distance_to(pl.global_position))
		put(spot + (pl.global_position - spot).normalized() * 60.0)
		var t := 0.0
		while (cur.get("boss") == null or not is_instance_valid(cur.get("boss"))) and t < 6.0:
			calm()
			await wait(0.25)
			t += 0.25
		var b = cur.get("boss")
		ck("…the entity waits at its place for the hero to come", b != null and is_instance_valid(b) and b.global_position.distance_to(spot) < 8.0 and b.global_position.distance_to(pl.global_position) > 30.0,
			"%.0f m from its place" % (b.global_position.distance_to(spot) if b != null and is_instance_valid(b) else -1.0))
		# leave it for another day (abandon cleanly)
		if not q.is_empty() and w.quests.has_method("abandon"):
			w.quests.abandon(str(q.id))
		wm.divine._clear()
		if not wm.ev_by_id(str(ev.id)).is_empty():
			wm._ev_finished(str(ev.id), "missed")
		wm.forced_ctx = {}
		wm.g.bosses_era["3"] = 0
		await wait(0.5)

	# ------------------------------------------------------------------ §33 the personal enemy returns
	func _rival_return() -> void:
		await quiet()
		var W := wild_point(300.0)
		put(W)
		await wait(1.0)
		rv.set_process(false)           # the test drives the rival's clock
		var far := [W.x + 700.0, W.z]
		if not wm.cores.in_bounds(Vector3(far[0], 0, far[1]), 0.0):
			far = [W.x - 700.0, W.z]
		var r := Rivals.create("Кассиан", "bandit", "bandit", {"traits": ["vengeful", "cunning"], "level": w.spawner.era_level_range().x + 2, "pos": far})
		var n_same0 := 0
		for x in Rivals.all_recs():
			if str(x.name) == "Кассиан":
				n_same0 += 1
		# the hero beat him (fire), he got away burnt and scarred
		var s := Rivals.session(r, "player")
		s.dmg["fire"] = 120.0
		s.wounds["head"] = {"zone": "head", "sev": 3, "dtype": "fire"}
		Rivals.close_fight(r, "retreat", W, {})
		Rivals.react(r, "defeat")
		var place: String = str(RivalLines.last_fight(r).get("place", ""))
		r.state = "recovering"
		r.plan = {"stage": "recover", "until": Game.game_time, "pos": far, "target": [0.0, 0.0], "lair": []}
		Rivals.meta().trail = [{"x": W.x, "z": W.z, "day": Game.game_time, "place": "у старого шоссе"}]
		var look0: Dictionary = (r.look as Dictionary).duplicate(true)
		var tech0: int = (r.techniques as Array).size()
		var stages: Array = []
		var enc0: int = int(Rivals.stats.encounters)
		# keep him from walking in on his own while he travels: another scene is on (a menu)
		w.ui.open("dialog", {"title": "тест", "text": "занят", "options": [{"text": "ок"}]})
		for i in 14:
			Game.game_time += 1.0
			rv._advance(r, Game.game_time)
			stages.append(str(r.plan.stage))
			if str(r.plan.stage) == "ready":
				break
		print("  rival stages %s look %s techniques %s counters %s" % [str(stages), str(RivalLook.describe(r.look)), str(r.techniques), str(r.counters)])
		ck("33) he recovers far away and prepares: recover → gather → train → seek → travel → ready", "gather" in stages and "train" in stages and "travel" in stages and "ready" in stages, str(stages))
		ck("…his body remembers the fight: a new look (scars / burns / eye)", RivalLook.describe(r.look).size() > RivalLook.describe(look0).size(), str(RivalLook.describe(r.look)))
		ck("…he learnt something new (a technique within NPC rules) and a counter to the hero's fire", (r.techniques as Array).size() > tech0 and float(r.counters.get("fire", 0.0)) > 0.0)
		ck("…he learnt where the hero is (from the real trail)", (r.memory as Array).any(func(m): return str(m.get("kind", "")) == "learned_of_hero"))
		r.last_meet = Game.game_time - 5.0
		Rivals.meta().last_encounter = Game.game_time - 5.0
		r.plan.pos = [W.x + 120.0, W.z]
		rv._try_encounter(r)
		ck("…World Mind picks the moment: not while another scene is on (a menu is open)", int(Rivals.stats.encounters) == enc0 and not rv.active.has(str(r.id)), wm.rival_moment(str(r.id)))
		await close_ui()
		var ev: Dictionary = wm.start_scenario("x65")
		rv._try_encounter(r)
		ck("…nor while someone is walking up to the hero with a request", int(Rivals.stats.encounters) == enc0 and not rv.active.has(str(r.id)), wm.rival_moment(str(r.id)))
		await quiet()
		rv._try_encounter(r)
		var a = rv.active.get(str(r.id))
		ck("…when the hero is free, he comes", int(Rivals.stats.encounters) == enc0 + 1 and a != null and is_instance_valid(a), "decision: %s" % str(wm.decisions.back() if not wm.decisions.is_empty() else {}))
		if a == null or not is_instance_valid(a):
			rv.set_process(true)
			return
		var n_same := 0
		for x in Rivals.all_recs():
			if str(x.name) == "Кассиан":
				n_same += 1
		var bodies := 0
		for o in Game.actors_near(pl.global_position, 200.0):
			if is_instance_valid(o) and not o.is_dead and str(Rivals.rec_of(o).get("id", "")) == str(r.id):
				bodies += 1
		ck("…the same record, one body — no duplicate", n_same == n_same0 and bodies == 1 and str(Rivals.rec_of(a).get("id", "")) == str(r.id), "records %d body %d" % [n_same, bodies])
		ck("…he walks in from a distance (no spawn at the hero's side)", a.global_position.distance_to(pl.global_position) >= 25.0, "%.0f m" % a.global_position.distance_to(pl.global_position))
		rv.set_process(true)
		var tt := 0.0
		while a.has_meta("rival_intro") and tt < 20.0:
			a.global_position = a.global_position.move_toward(pl.global_position + Vector3(0, 0, 10), 3.0)
			calm()
			await wait(0.25)
			tt += 0.25
		ck("…he remembers that very defeat (the place) and the hero sees how he changed", not a.has_meta("rival_intro") and RivalLines.mood(r) != "first" and place != "" and (r.known.look as Array).size() > 0,
			"place «%s» · line «%s»" % [place, str(r.get("last_line", ""))])
		var mem0: int = (r.memory as Array).size()
		var enc_rec0: int = int(r.encounters)
		a.statuses.erase("invuln")
		a.hp = 1.0
		a.take_damage({"amount": 9999.0, "src": pl, "dtype": "fire", "melee": false, "knock": 0.0, "status": {}})
		if not a.is_dead:
			a.die(pl)
		await wait(1.0)
		ck("…after the clash the story is updated (memory, encounters)", (r.memory as Array).size() > mem0 or int(r.encounters) > enc_rec0, "memory %d → %d, state %s" % [mem0, (r.memory as Array).size(), str(r.state)])
		var enc1: int = int(Rivals.stats.encounters)
		rv._try_encounter(r)
		await wait(0.3)
		ck("…and he does not pop up again at once (no endless return)", int(Rivals.stats.encounters) == enc1)

	# ------------------------------------------------------------------ §34 logic checks
	func kill(a, by) -> void:
		if a == null or not is_instance_valid(a) or a.is_dead:
			return
		a.statuses.erase("invuln")
		a.blocking = false
		a.hp = 1.0
		a.take_damage({"amount": 99999.0, "src": by, "dtype": "slash", "melee": true, "knock": 0.0, "status": {}})
		if not a.is_dead:
			a.die(by)

	func flat(v: Vector3) -> Vector3:
		return Vector3(v.x, 0, v.z)

	# ------------------------------------------------------------------ §10 / 34.8 a prepared ambush
	func _ambush() -> void:
		await quiet()
		var W := wild_point(300.0)
		put(W)
		await wait(1.0)
		await quiet()
		# the plan itself
		var ids: Array = ["merc_soldier", "gang_shooter"]
		var P: Dictionary = wm.cores.build_ambush_plan(W, 0.0, true, ids, "counter")
		var both := false
		var melee_far := 0.0
		var ranged_near := 999.0
		for i in P.slots.size():
			var oi: Vector3 = flat(P.slots[i].pos - W)
			for j in range(i + 1, P.slots.size()):
				if oi.dot(flat(P.slots[j].pos - W)) < 0.0:
					both = true
			if str(P.slots[i].role) == "ranged":
				ranged_near = minf(ranged_near, oi.length())
			elif str(P.slots[i].role) == "melee":
				melee_far = maxf(melee_far, oi.length())
		ck("34.8) an ambush is a plan: reason, place, a leader, half shooters against a magic hero, a spring radius, a retreat rule",
			str(P.reason) != "" and str(P.slots[0].role) == "leader" and is_equal_approx(float(P.ranged_share), 0.5) and float(P.spring_r) > 0.0 and str(P.retreat) != "",
			"%s, %d men, shooters %.2f, spring %.0f m, retreat «%s»" % [str(P.reason), int(P.n), float(P.ranged_share), float(P.spring_r), str(P.retreat)])
		ck("…an arc on both sides of the kill zone, shooters further back than the blades", both and ranged_near > melee_far, "blades ≤ %.1f m, shooters ≥ %.1f m" % [melee_far, ranged_near])
		var P2: Dictionary = wm.cores.build_ambush_plan(W, 5.0, true, ids, "counter")
		var P3: Dictionary = wm.cores.build_ambush_plan(W, 0.0, false, ids, "counter")
		ck("…the leader calls it off when the hero is known to be far too strong; fewer shooters against a swordsman", bool(P2.abort) and not bool(P.abort) and float(P3.ranged_share) < float(P.ranged_share))
		# live: a «meeting» that is a trap
		var ev: Dictionary = wm.start_scenario("x78", true)
		var got := await wait_dialog(30.0)
		if got:
			await choose("Согласиться")
		await wait(0.5)
		var L: Dictionary = wm.cores.live.get(str(ev.get("id", "")), {})
		var acts: Array = L.get("actors", [])
		var hidden := 0
		for a in acts:
			if is_instance_valid(a) and a.statuses.has("stealth"):
				hidden += 1
		var place: Vector3 = L.get("place", Vector3.INF)
		var qd: float = flat(place - pl.global_position).length() if place != Vector3.INF else -1.0
		ck("…accepting the «meeting» sets it up: men hidden at the place, a quest to go there", str(L.get("state", "")) == "set" and acts.size() >= 4 and hidden == acts.size() and str(ev.get("qid", "")) != "",
			"state %s, %d men, %d hidden, place %d m away" % [str(L.get("state", "-")), acts.size(), hidden, roundi(qd)])
		if acts.is_empty():
			return
		await wait(3.0)
		var moved := 0
		var hot := 0
		for a in acts:
			if is_instance_valid(a) and not a.is_dead:
				if flat(a.global_position - a.home).length() > 3.0:
					moved += 1
				if a.get("brain") != null and str(a.brain.get("goal")) == "fight":
					hot += 1
		var mv_d: Array = []
		for a in acts:
			if is_instance_valid(a) and not a.is_dead:
				mv_d.append("%.1f/%s/%.1f/tt%.0f/lod%d" % [flat(a.global_position - a.home).length(), str(a.brain.get("goal")), absf(a.global_position.y - a.home.y), float(a.brain.think_t), int(a.lod_tier)])
		ck("…while the hero is far, they wait hidden in place (nobody runs at him)", moved == 0 and hot == 0 and str(L.state) == "set", "moved %d, fighting %d %s" % [moved, hot, str(mv_d)])
		# the hero walks into the kill zone
		var dir: Vector3 = flat(pl.global_position - place).normalized()
		if dir.length() < 0.5:
			dir = Vector3(1, 0, 0)
		put(place + dir * 11.0)
		var t := 0.0
		while str(L.state) == "set" and t < 8.0:
			calm()
			await wait(0.25)
			t += 0.25
		var fighting := 0
		t = 0.0
		while t < 6.0:
			fighting = 0
			for a in acts:
				if is_instance_valid(a) and not a.is_dead and not a.statuses.has("stealth") and a.get("brain") != null and str(a.brain.get("goal")) == "fight" and a.brain.get("target") == pl:
					fighting += 1
			if fighting >= acts.size() - 1:
				break
			await wait(0.25)
			t += 0.25
		ck("…walking in springs it: they drop their cover and attack together", str(L.state) == "sprung" and fighting >= maxi(3, acts.size() - 1), "state %s, %d of %d fight the hero" % [str(L.state), fighting, acts.size()])
		# the retreat rule: the commander falls → the line breaks
		var gid := str(L.get("group", ""))
		var gr: Dictionary = wm.cores.groups.get(gid, {})
		var mb0: int = int(WMCores.stats.morale_break)
		kill(L.get("leader"), pl)
		t = 0.0
		while int(WMCores.stats.morale_break) == mb0 and t < 6.0:
			await wait(0.25)
			t += 0.25
		var broke := 0
		var fierce := 0
		for a in acts:
			if is_instance_valid(a) and not a.is_dead:
				if str(a.get_meta("wm_stance", "")) == "flee" or a.get("yielding") == true:
					broke += 1
				else:
					fierce += 1
		ck("…its own retreat rule: the commander fell — they fall back or give up (some may fight on)", not gr.is_empty() and bool(gr.get("broken", false)) and broke >= 1,
			"group %s broken %s, fell back / gave up %d, fight on %d" % [gid, str(gr.get("broken", false)), broke, fierce])
		for a in acts:
			if is_instance_valid(a):
				a.queue_free()
		wm.cores.live.erase(str(ev.get("id", "")))
		if str(ev.get("id", "")) != "":
			wm._ev_finished(str(ev.id), "missed")
		await quiet()

	# ------------------------------------------------------------------ §15 a threat from another era
	## a hunter wounded on the way (by the hero or by locals) withdraws out of sight as a rival
	## does: the hunt goes back on the trail after he heals; his men leave; nothing hangs
	func _hunter_withdraws() -> void:
		await quiet()
		var W := wild_point(300.0)
		put(W)
		await wait(1.0)
		await quiet()
		Settings.wm_hunt = "on"
		for h0 in wm.hunt.active_list():
			h0.status = "done"
		wm.g.hunt_last = -99.0
		var opened: bool = wm.hunt.open_contract("mercs", "fame", "x63")
		var h: Dictionary = wm.hunt.active_list().back() if opened and not wm.hunt.active_list().is_empty() else {}
		if h.is_empty():
			ck("15b) a wounded hunter withdraws and returns to the trail later", false, "no contract")
			return
		h.pos = [pl.global_position.x + 200.0, pl.global_position.z]
		h.stage = 7
		var t := 0.0
		var blocks := {}
		while int(h.stage) == 7 and t < 8.0:
			calm()
			var b: String = wm.hunt.intercept_block(h)
			if b != "":
				blocks[b] = int(blocks.get(b, 0)) + 1
			wm.hunt._try_intercept(h)
			await wait(0.25)
			t += 0.25
		var L: Dictionary = wm.hunt.live.get(str(h.id), {})
		var leader = L.get("leader")
		if leader == null or not is_instance_valid(leader):
			ck("15b) a wounded hunter withdraws and returns to the trail later", false, "no hunter came (stage %d), waited because %s, events %s, live %s" % [int(h.stage), str(blocks), str(wm.events.map(func(e): return "%s/%s" % [e.sid, e.state])), str(wm.hunt.live.keys())])
			return
		var men: Array = L.actors.filter(func(a): return a != leader and is_instance_valid(a))
		# the real rival path: badly hurt, he slips away and is removed from the scene
		var r := Rivals.get_rec(str(h.rec))
		leader.hp = leader.max_hp * 0.1
		Rivals.inst._escaped(leader, r)
		await get_tree().process_frame
		await get_tree().process_frame
		wm.hunt._tick_encounter(h, 0.25)
		var pos0: Array = (h.pos as Array).duplicate()
		Game.game_time += 0.05
		wm.hunt._travel(h)
		var still: bool = Vector2(float(h.pos[0]), float(h.pos[1])).distance_to(Vector2(float(pos0[0]), float(pos0[1]))) < 0.01
		ck("15b) a wounded hunter withdraws: the hunt goes back on the trail, his men leave, nothing hangs",
			int(h.stage) == 6 and wm.hunt.live.is_empty() and float(h.get("rest_until", 0.0)) > Game.game_time and men.all(func(a): return not is_instance_valid(a) or a.has_meta("wm_leave")) and str(h.notes.back()).contains("отступил"),
			"stage %d live %d rest %.2f now %.2f note %s" % [int(h.stage), wm.hunt.live.size(), float(h.get("rest_until", 0.0)), Game.game_time, str(h.notes.back())])
		Game.game_time = float(h.rest_until) + 0.02
		h.last_step = float(h.rest_until)
		var d0: float = wm.hunt._dist_to_hero(h)
		wm.hunt._travel(h)
		ck("…he stays put while healing and only then picks up the trail again", still and wm.hunt._dist_to_hero(h) < d0, "still %s, %.0f → %.0f m" % [str(still), d0, wm.hunt._dist_to_hero(h)])
		h.status = "done"
		for a in men:
			if is_instance_valid(a):
				a.queue_free()

	func _cross_era() -> void:
		await quiet()
		var W := wild_point(300.0)
		put(W)
		await wait(1.0)
		await quiet()
		Settings.wm_hunt = "on"
		for h0 in wm.hunt.active_list():
			h0.status = "done"
		wm.g.hunt_last = -99.0
		var om0: int = int(WMHunt.stats.omens)
		var ok: bool = wm.hunt.open_cross("i58")
		var h: Dictionary = {}
		for x in wm.hunt.active_list():
			if str(x.kind) == "temporal":
				h = x
		ck("15) a cross-era threat opens as a hunt with a reason: a time traveller follows the hero's trace", ok and not h.is_empty() and bool(h.get("cross", false)),
			str(h.get("notes", [])).left(160))
		if h.is_empty():
			return
		var r: Dictionary = Rivals.get_rec(str(h.get("rec", "")))
		ck("…he is a named person with a record (not a nameless bandit with a future gun)", not r.is_empty() and str(r.get("name", "")) != "", Rivals.full_name(r) if not r.is_empty() else "-")
		ck("…only one such traveller at a time", not wm.hunt.open_cross("i58"))
		var d0: float = wm.hunt._dist_to_hero(h)
		ck("…he starts far away, «in the seams of time», not near the hero", d0 > 1000.0, "%d m" % roundi(d0))
		# he crosses (3× a walker's pace — the machine), the clock runs
		h.stage = 6
		h.last_step = Game.game_time
		var steps := 0
		while int(h.stage) == 6 and steps < 40:
			Game.game_time += 0.01
			wm.hunt._travel(h)
			steps += 1
		ck("…he closes in over game time (no jump to the hero)", int(h.stage) == 7, "%d m → %d m in %d steps of 0.01 day" % [roundi(d0), roundi(wm.hunt._dist_to_hero(h)), steps])
		var hid := str(h.id)
		var t := 0.0
		while not h.has("portal") and t < 6.0:
			calm()
			wm.hunt._try_intercept(h)
			await wait(0.25)
			t += 0.25
		var portal := Vector3.INF
		if h.has("portal"):
			portal = ground(Vector3(float(h.portal[0]), 0, float(h.portal[1])))
		var pd: float = portal.distance_to(pl.global_position) if portal != Vector3.INF else 0.0
		ck("…first an omen: a rift opens far away (≥ 55 m) — nobody stands there yet", int(WMHunt.stats.omens) == om0 + 1 and pd >= 55.0 and hunter_bodies(hid) == 0,
			"omens +%d, rift at %d m, bodies %d" % [int(WMHunt.stats.omens) - om0, roundi(pd), hunter_bodies(hid)])
		var t_omen := Time.get_ticks_msec()
		t = 0.0
		while int(h.stage) == 7 and t < 14.0:
			calm()
			wm.hunt._try_intercept(h)
			await wait(0.25)
			t += 0.25
		var L: Dictionary = wm.hunt.live.get(hid, {})
		var leader = L.get("leader")
		var at_rift: float = leader.global_position.distance_to(portal) if leader != null and is_instance_valid(leader) and portal != Vector3.INF else 999.0
		ck("…then he steps out of that rift, seconds later (not behind the hero's back)", int(h.stage) == 8 and hunter_bodies(hid) >= 1 and at_rift < 8.0 and Time.get_ticks_msec() - t_omen >= 7000,
			"stage %d, %.1f s after the omen, %.1f m from the rift, %d m from the hero" % [int(h.stage), (Time.get_ticks_msec() - t_omen) / 1000.0, at_rift,
				roundi(leader.global_position.distance_to(pl.global_position)) if leader != null and is_instance_valid(leader) else -1])
		if leader == null or not is_instance_valid(leader):
			return
		# he walks up and speaks first — no shot before the words
		Rivals.inst.set_process(false)
		var fought_early := false
		var closest := 999.0
		t = 0.0
		while w.ui.top_name() != "dialog" and t < 45.0:
			calm()
			for a in L.get("actors", []):
				if is_instance_valid(a) and not a.is_dead and a.get("brain") != null and str(a.brain.get("goal")) == "fight" and a.brain.get("target") == pl:
					fought_early = true
			closest = minf(closest, leader.global_position.distance_to(pl.global_position))
			await wait(0.25)
			t += 0.25
		var txt := dialog_text()
		ck("…he walks up and speaks before any fight: the reason and a choice (talk / fight)", w.ui.top_name() == "dialog" and not fought_early and txt.contains("равновес") and has_opt("Объясниться") and has_opt("Сражаться"),
			"%.0f s, closest %.0f m, fought early %s, opts %s" % [t, closest, str(fought_early), str(dialog_opts().map(func(x): return x.text))])
		# a hero with good deeds can explain himself: the traveller leaves, the world remembers
		wm.g.karma = 4.0
		await choose("Объясниться")
		await wait(0.5)
		ck("…a hero with good deeds explains himself: the traveller leaves in peace and it is remembered", int(h.stage) == 9 and str(h.get("result", "")) == "done" and wm.flag("time_warned") and str(h.notes.back()).contains("выслушав"),
			"stage %d result %s flag %s" % [int(h.stage), str(h.get("result", "")), str(wm.flag("time_warned"))])
		ck("…no duplicate of him anywhere", hunter_bodies(hid) <= 1 and wm.hunt.live.is_empty())
		ck("…such a threat is rare: the scenario has a long cooldown and happens once per playthrough", int(DBWorldMind.scen("i58").cd) >= 14 and int(DBWorldMind.scen("i58").mx) == 1)
		Rivals.inst.set_process(true)
		for a in Game.actors_near(pl.global_position, 300.0):
			if is_instance_valid(a) and str(a.get_meta("wm_hunter", "")) == hid:
				a.queue_free()
		h.status = "done"
		await wait(0.5)

	func _logic_checks() -> void:
		var c: Dictionary = wm.context()
		ck("34.4) the era matters: a medieval scenario is not offered in the modern era", not wm.eligible("m14", c).ok and str(wm.eligible("m14", c).why).contains("эпох"))
		var cw: Dictionary = c.duplicate()
		cw.at = "town"
		var wild_only := ""
		for sid in DBWorldMind.SCEN:
			var s := DBWorldMind.scen(sid)
			if int(s.e) == 3 and str(s.c.get("at", "")) == "wild":
				wild_only = sid
		if wild_only != "":
			ck("34.5) the region matters: «%s» is not offered in a town" % wild_only, not wm.eligible(wild_only, cw).ok)
		else:
			var cx: Dictionary = c.duplicate()
			cx.hostile_fac = true
			cx.pace = "calm"
			cx.at = "town"
			var ut: float = float(wm.utility("x63", cx).u)
			cx.at = "wild"
			ck("34.5) the region matters: the same threat weighs differently in town and in the wild", ut < float(wm.utility("x63", cx).u))
		var bad := []
		for sid in DBWorldMind.SCEN:
			var s := DBWorldMind.scen(sid)
			if str(s.cat) == "legend":
				var cn: Dictionary = s.c
				if not (cn.has("tier") or cn.has("boss") or cn.has("divine") or cn.has("flag") or cn.has("known") or cn.has("rival")):
					bad.append(sid)
		ck("34.10) no legendary foe without a reason: every legend scenario has real conditions", bad.is_empty(), str(bad))
		var per_era := []
		for e in 5:
			var easy := 0
			var ecats := {}
			for sid in DBWorldMind.of_era(e):
				var s := DBWorldMind.scen(sid)
				if int(s.c.get("tier", 0)) <= 1 and not s.c.has("known") and str(s.cat) != "legend":
					easy += 1
					ecats[str(s.cat)] = true
			per_era.append("%d:%d/%d" % [e, easy, ecats.size()])
			if easy < 3 or ecats.size() < 2:
				per_era.append("!")
		ck("34.1/31) every era has matters for a beginner (≥ 3, of ≥ 2 kinds)", not "!" in per_era, str(per_era))
		var opened := 0
		Settings.wm_hunt = "on"
		wm.g.hunt_last = -99.0
		for k in ["mercs", "tracker", "antimage", "battlemage", "duelist"]:
			if wm.hunt.open_contract(k, "fame", "x63"):
				opened += 1
		ck("34.17) no endless pursuers: active hunts are capped", wm.hunt.active_count() <= int(WMHunt.MAX_ACTIVE.get("on", 2)), "opened %d, active %d" % [opened, wm.hunt.active_count()])
		for h in wm.hunt.active_list():
			h.status = "done"
		# the old «bounty hunters» path (avengers of a faction) no longer drops a squad at the hero:
		# it opens a World Mind contract with its stages and interception rules
		var ev_n0: int = w.director.events.size()
		var near0: int = 0
		for a in Game.actors_near(pl.global_position, 80.0):
			if is_instance_valid(a) and not a.is_dead and str(a.get("role")) == "hunter":
				near0 += 1
		var fid0: String = str(DBEras.factions_of(Profile.current_era)[0])
		w.director.queue_hunters("Мстители", fid0)
		w.director._check_hunters()
		var near1: int = 0
		for a in Game.actors_near(pl.global_position, 80.0):
			if is_instance_valid(a) and not a.is_dead and str(a.get("role")) == "hunter":
				near1 += 1
		var rv_h: Dictionary = {}
		for h in wm.hunt.active_list():
			if str(h.reason) == "revenge":
				rv_h = h
		ck("34.9/17) avengers of a faction come as a World Mind hunt (reason, stages), not as a squad dropped near the hero",
			not rv_h.is_empty() and int(rv_h.stage) == 1 and near1 == near0 and w.director.events.size() == ev_n0,
			"hunt %s stage %d, hunters near %d → %d, director events %d → %d" % [str(rv_h.get("id", "-")), int(rv_h.get("stage", 0)), near0, near1, ev_n0, w.director.events.size()])
		for h in wm.hunt.active_list():
			h.status = "done"
		ck("34.12) the world remembers: consequences and scenario stats are kept", wm.g.cons.size() > 0 and wm.g.scen.size() > 0, "%d consequences" % wm.g.cons.size())
