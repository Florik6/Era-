extends Node
## WORLD MIND 2.0 — the §36 prototype, played in the living world:
##  1. a hero with the mythic staff: actual power vs. an ordinary hero of a
##     much higher level, practice (bosses in 2–3 blows) raises the category;
##  2. an NPC notices fame: only witnessed deeds spread, rumours travel to the
##     nearest town, traders carry them on, every town has its own bias;
##  3. a person offers a task: walks up on foot, explains why THIS hero, the
##     four answers of §11; accepting creates a real quest with live content
##     (completed through the world), refusing / redirecting has consequences;
##  4. bandits assess the danger by what THEY know: an unknown hero is
##     attacked by a committed group that does not scatter; morale breaks for
##     a reason; a feared hero is avoided or offered a parley; characters
##     differ (not everyone is a coward);
##  5. a powerful hunter with a real contract: ten stages, the employer's
##     (wrong) estimate decides who comes, upgrade / decline, travel along the
##     trail, interception ≥ 55 m outside towns, a talk, the fight and its
##     consequences, no duplicates;
##  6. a special trial unlocked by conditions (tier, fame, magic): scouting,
##     limited breakable shield, counterspell vs the mythic staff, telegraphs,
##     shield recharge that can be interrupted, partial resistance (never
##     immunity), anti-magic one can step out of, pylons; the foe yields;
##  7. the consequences survive saving and loading (the hunt keeps its stage,
##     the hunter is not duplicated, the open trial comes back);
##  plus the settings «Разум мира», pacing and the explainable decision log.
## Prints WM_DONE pass=N fail=M.

func _ready() -> void:
	seed(3636)
	get_tree().root.theme = UITheme.make()
	SaveSys.delete_all()
	Chronicle.clear()
	Profile.new_character("Хранитель Посоха", "mage", false, {"skin": 1, "hair": 1, "hair_color": 1, "beard": 0, "cloth": 0})
	Profile.world_seed = 363636
	Profile.current_era = 0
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
	var ea
	var notes: Array = []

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
		Events.notify.connect(func(t, _c = null): notes.append(str(t)))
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

	## a place in the wild: inside the map, as far from settlements as can be found
	func wild_point(min_d: float, avoid := Vector3.INF) -> Vector3:
		var lim: float = float(w.world_half) - 160.0
		var best := Vector3.INF
		var best_d := -1.0
		for i in 300:
			var p := Vector3(randf_range(-lim, lim), 0, randf_range(-lim, lim))
			if avoid != Vector3.INF and p.distance_to(avoid) < 300.0:
				continue
			if CityPeace.inst != null and CityPeace.inst.city_at(p, 80.0) != null:
				continue
			var dmin := 1.0e9
			for s in w.gen.settlements:
				dmin = minf(dmin, Vector2(s.pos.x, s.pos.y).distance_to(Vector2(p.x, p.z)))
			if dmin > best_d:
				best_d = dmin
				best = p
			if dmin >= min_d:
				break
		return ground(best)

	func clear_hostiles(c: Vector3, r: float) -> void:
		for a in Game.actors_near(c, r):
			if a == pl or not is_instance_valid(a) or a.is_dead:
				continue
			if a.has_meta("act_q") or a.has_meta("wm_trial") or a.has_meta("wm_hunter") or a.has_meta("wm_ev"):
				continue
			if Game.is_enemy(pl, a) or a.get("kind") == "beast":
				a.queue_free()

	## the test's own blow must land: no dodge, block or deflection at that instant
	func open_up(a) -> void:
		if a == null or not is_instance_valid(a):
			return
		a.dodge_t = 0.0
		a.blocking = false
		a.statuses.erase("deflect")
		a.statuses.erase("invuln")

	func free_all(arr: Array) -> void:
		for a in arr:
			if a != null and is_instance_valid(a):
				a.queue_free()

	func kill(a, by) -> void:
		if a == null or not is_instance_valid(a) or a.is_dead:
			return
		a.statuses.erase("invuln")
		a.blocking = false
		a.hp = 1.0
		a.take_damage({"amount": 99999.0, "src": by, "dtype": "slash", "melee": true, "knock": 0.0, "status": {}})
		if not a.is_dead:
			a.die(by)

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

	## press a dialog option the way the dialog screen does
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

	## no other conversation going on (a spontaneous gang parley, an old offer)
	func quiet() -> void:
		await close_ui()
		clear_hostiles(pl.global_position, 150.0)
		_drop_pending()
		await wait(0.3)
		_drop_pending()          # (a road gang may have offered a parley in the meantime)
		calm()

	func _drop_pending() -> void:
		for ev in wm.events.duplicate():
			if str(ev.state) in ["approach", "offer", "omen", "linger"]:
				if str(ev.get("group", "")) != "":
					wm.cores._group_stance(str(ev.group), "leave")
				wm._ev_finished(str(ev.id), "missed")

	func set_level(lv: int) -> void:
		pl.level = lv
		pl.data.level = lv
		pl.refresh_gear()

	func last_cons() -> Dictionary:
		return wm.g.cons.back() if not wm.g.cons.is_empty() else {}

	func hunter_bodies(hid: String) -> int:
		var n := 0
		for a in Game.actors_near(pl.global_position, 400.0):
			if is_instance_valid(a) and not a.is_dead and str(a.get_meta("wm_hunter", "")) == hid:
				n += 1
		return n

	func recs_of_hunt(hid: String) -> int:
		var n := 0
		for r in Rivals.all_recs():
			if str(r.get("hunt", "")) == hid:
				n += 1
		return n

	func adaptive_of(a) -> WMAdaptive:
		if a == null or not is_instance_valid(a):
			return null
		for c in a.get_children():
			if c is WMAdaptive:
				return c
		return null

	func restart() -> void:
		SaveSys.load_profile()
		Game.start("world")
		await wait(1.0)
		var guard := 0
		while (Game.player == null or not is_instance_valid(Game.player) or Game.world == null or Game.world.get("quests") == null or WorldMind.inst == null) and guard < 400:
			guard += 1
			await get_tree().process_frame
		await wait(3.0)
		w = Game.world
		pl = w.player
		wm = WorldMind.inst
		ea = EraActivities.inst
		wm.director_on = false
		pl.apply_status("invuln", 999999.0)

	## walk a hunt through its abstract stages
	func run_hunt(h: Dictionary, until_stage: int, max_steps := 60) -> Array:
		var seen: Array = [int(h.stage)]
		for i in max_steps:
			if int(h.stage) >= until_stage or str(h.status) != "active":
				break
			Game.game_time += 0.05
			wm.hunt.tick_world(2.0)
			if seen.back() != int(h.stage):
				seen.append(int(h.stage))
		return seen

	# ================================================================== the run
	func _run() -> void:
		await wait(1.0)
		while Game.world == null or Game.world.player == null or WorldMind.inst == null:
			await wait(0.2)
		w = Game.world
		pl = w.player
		await wait(2.0)
		wm = WorldMind.inst
		ea = EraActivities.inst
		ck("0) World Mind runs as a world system, offline (no network calls)", wm != null and w.sys("world_mind") == wm and wm.cores != null and wm.hunt != null and wm.divine != null)
		wm.director_on = false
		pl.apply_status("invuln", 999999.0)
		await _power()
		await _fame()
		var only: String = OS.get_environment("WM_ONLY")      # debugging: run a subset ("trial,adaptive")
		if only == "" or "offer" in only:
			await _offer()
		if only == "" or "bandits" in only:
			await _bandits()
		if only == "" or "hunt" in only:
			await _hunt()
		if only == "" or "trial" in only:
			await _trial()
		if only == "" or "adaptive" in only:
			await _adaptive()
		if only == "" or "settings" in only:
			await _settings_and_pace()
		if only == "" or "persist" in only:
			await _persist()
		print("WM_STATS ", WorldMind.stats, " cores=", WMCores.stats, " hunt=", WMHunt.stats, " adaptive=", WMAdaptive.stats)
		print("WM_DONE pass=%d fail=%d" % [pass_n, fail_n])
		get_tree().quit()

	# ------------------------------------------------------------------ 1) power
	func _power() -> void:
		var base_id := ""
		for id in ItemDB.BASES:
			var b: Dictionary = ItemDB.BASES[id]
			if int(b.get("era", -1)) == 0 and str(b.get("slot", "")) == "main" and str(b.get("cat", "")) == "sword":
				base_id = id
				break
		set_level(20)
		var common := ItemDB.create(base_id, 1, 20, null, false)
		pl.data.inv.add(common)
		pl.data.inv.equip_item(common)
		pl.refresh_gear()
		var p20: Dictionary = WMPower.evaluate(pl, {})
		set_level(6)
		var staff := ItemDB.create_unique("u_distortion_staff", 6)
		pl.data.inv.add(staff)
		pl.data.inv.equip_item(staff)
		pl.refresh_gear()
		var p6: Dictionary = WMPower.evaluate(pl, {})
		print("  lvl20 common: score=%.2f tier=%d off=%.2f def=%.2f %s" % [p20.score, p20.tier, p20.r_off, p20.r_def, str(p20.reasons)])
		print("  lvl6 staff:   score=%.2f tier=%d off=%.2f def=%.2f %s" % [p6.score, p6.tier, p6.r_off, p6.r_def, str(p6.reasons)])
		ck("1) a lvl-6 hero with the mythic staff deals more real damage than a lvl-20 hero in common gear", float(p6.weapon.dps) > float(p20.weapon.dps), "dps %.0f vs %.0f" % [float(p6.weapon.dps), float(p20.weapon.dps)])
		ck("…and is rated far above him (actual power, not level): ×%.1f vs ×%.1f an ordinary hero of the same level" % [float(p6.ratio), float(p20.ratio)], float(p6.score) >= float(p20.score) + 0.75, "score %.2f (%s) vs %.2f (%s)" % [float(p6.score), WMPower.TIER_SHORT[int(p6.tier)], float(p20.score), WMPower.TIER_SHORT[int(p20.tier)]])
		ck("…the evaluation explains itself (damage ratio, the mythic weapon)", str(p6.reasons).contains("мифическое оружие") and str(p6.reasons).contains("урон ×"))
		ck("…the lvl-20 hero in common gear is an ordinary traveller", int(p20.tier) <= 2)
		# practice: bosses that fall in two or three blows
		var before: int = int(wm.evaluate_power().tier)
		for bid in ["executioner", "necro_lord"]:
			var bp := ground(pl.global_position + Vector3(7, 0, 0))
			var b = w.spawner.spawn_boss(bid, bp, 6)
			await wait(0.4)
			Events.boss_engaged.emit(b)
			Combat.deal(pl, b, {"amount": float(ItemDB.stat(staff, "dmg")) * 3.0, "dtype": "time", "src": pl, "cat": "staff", "melee": false, "proj": "magic"})
			await wait(0.3)
			kill(b, pl)
			await wait(0.6)
			clear_hostiles(pl.global_position, 40.0)
		var ev: Dictionary = wm.evaluate_power()
		print("  practice: %s  tier %d → %d  reasons %s" % [str(wm.g.practice.boss_kills), before, int(ev.tier), str(ev.reasons)])
		ck("…two bosses beaten in a few blows raise the category (real practice)", int(wm.g.practice.bosses_total) == 2 and int(ev.tier) > before and str(ev.reasons).contains("боссы падают"), "%d → %d" % [before, int(ev.tier)])
		ck("…the staff hero is now at least «Известный герой»", wm.actual_tier() >= 3, WMPower.tier_name(wm.actual_tier()))
		await close_ui()

	# ------------------------------------------------------------------ 2) fame
	func _fame() -> void:
		var W := wild_point(320.0)
		put(W)
		clear_hostiles(W, 90.0)
		await wait(1.0)
		# nobody at all around (a wandering bandit or traveller would be a witness too)
		# (and the deed comes right after: a passer-by walking in later would be a real witness)
		for a in Game.actors_near(W, 45.0):
			if a != pl and is_instance_valid(a) and not a.has_meta("wm_hunter"):
				a.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame
		wm.loc.rumours.clear()
		wm.loc.known_s.clear()
		wm.deed("boss", W, 1.5, "тест: без свидетелей")
		ck("2) a deed nobody saw starts no rumour", wm.loc.rumours.is_empty(), "wit %d" % int(wm.g.deeds.back().get("wit", -1)) if not wm.g.deeds.is_empty() else "")
		wm.loc.rumours.clear()
		var wit: Array = []
		for i in 3:
			var v = w.spawner.spawn_villager({"id": "", "owner": ""}, ground(W + Vector3(3.0 * i - 3.0, 0, 4.0)), "villager")
			if v != null:
				wit.append(v)
		await wait(0.3)
		wm.deed("boss", W, 1.5, "тест: при свидетелях")
		ck("…the same deed before three witnesses starts a rumour", wm.loc.rumours.size() == 1, "%d" % wm.loc.rumours.size())
		if wm.loc.rumours.is_empty():
			free_all(wit)
			await wait(0.3)
			return
		var r: Dictionary = wm.loc.rumours[0]
		ck("…the news travels: the nearest town hears it later, not at once", float(r.at) > Game.game_time and wm.known_here() < 0.3, "in %.3f days" % (float(r.at) - Game.game_time))
		Game.game_time = float(r.at) + 0.001
		wm._deliver_rumours()
		var e: Dictionary = wm.known_entry(str(r.s))
		ck("…the town learns of the hero (tier and confidence)", not e.is_empty() and float(e.conf) >= 0.2 and absf(float(e.tier) - float(r.tier)) < 0.01, str(e))
		var own: String = w.factions.settlement_owner(str(r.s))
		ck("…the town's guard tells its faction", own == "" or wm.g.known_f.has(own), own)
		var n0: int = wm.loc.known_s.size()
		wm.loc.spread_day = -99.0
		wm._deliver_rumours()
		var nb_conf := 1.0
		for sid in wm.loc.known_s:
			if sid != str(r.s):
				nb_conf = minf(nb_conf, float(wm.loc.known_s[sid].conf))
		ck("…traders carry it to the neighbouring towns, less sure", wm.loc.known_s.size() > n0 and nb_conf < float(e.conf), "%d → %d towns" % [n0, wm.loc.known_s.size()])
		var ests := {}
		for sid in wm.loc.known_s:
			ests[snappedf(wm.est_of({"tier": 3.0, "conf": 0.3}, str(sid)), 0.05)] = true
		ck("…every town tells the story its own way (exaggerates / underestimates)", ests.size() >= 2, str(ests.keys()))
		free_all(wit)
		await wait(0.2)

	# ------------------------------------------------------------------ 3) offer
	func _offer() -> void:
		await quiet()
		var ev: Dictionary = wm.start_scenario("m06", true)
		var npc = ev.get("npc")
		var d0: float = npc.global_position.distance_to(pl.global_position) if npc != null and is_instance_valid(npc) else 0.0
		ck("3) the initiator comes from out of sight — not created at the hero's side", npc != null and d0 >= 20.0, "%.0f m" % d0)
		var max_step := 0.0
		var last: Vector3 = npc.global_position if npc != null else Vector3.ZERO
		var t := 0.0
		while t < 45.0 and w.ui.top_name() != "dialog":
			await wait(0.25)
			t += 0.25
			calm()
			if npc != null and is_instance_valid(npc):
				max_step = maxf(max_step, npc.global_position.distance_to(last))
				last = npc.global_position
		var dn: float = npc.global_position.distance_to(pl.global_position) if npc != null and is_instance_valid(npc) else 99.0
		ck("…walks up on foot (no jumps) and speaks to the hero", w.ui.top_name() == "dialog" and max_step < 3.5 and dn < 5.0, "%.1f s, step %.2f m, at %.1f m" % [t, max_step, dn])
		ck("…the four answers of §11: agree / refuse / details / suggest another", has_opt("Согласиться") and has_opt("Отказаться") and has_opt("Подробнее") and has_opt("Предложить другого"), str(dialog_opts().map(func(x): return x.text)))
		var other_now = wm._other_candidate()
		ck("…«Предложить другого» is open only when a free fighter is really nearby (else shown as impossible)", bool(opt("Предложить другого").get("disabled", false)) == (other_now == null),
			"disabled %s, free fighter: %s" % [str(opt("Предложить другого").get("disabled", false)), other_now.display_name if other_now != null else "нет"])
		await choose("Подробнее")
		var dt := dialog_text()
		ck("…details: danger for THIS hero, reward, what happens on refusal", dt.contains("Опасность") and dt.contains("Награда") and dt.contains("Если откажетесь"))
		await choose("Согласиться")
		await wait(0.5)
		var q: Dictionary = w.quests.by_id(str(ev.get("qid", "")))
		var L: Dictionary = ea.live.get(str(q.get("id", "")), {}) if not q.is_empty() else {}
		var clues: Array = []
		for o in L.get("objs", []):
			if is_instance_valid(o) and o is EventObject and o.kind == "clue" and not o.used:
				clues.append(o)
		ck("…accepting creates a real quest with live content in the world (tracks)", not q.is_empty() and str(q.get("wm_ev", "")) == str(ev.id) and clues.size() == 3, "q=%s clues=%d" % [str(q.get("title", "-")), clues.size()])
		ck("…the initiator is released and goes about his business", npc == null or not is_instance_valid(npc) or not npc.has_meta("wm_ev"))
		var fame0: float = float(pl.data.fame)
		var karma0: float = wm.karma()
		if not q.is_empty():
			put(Vector3(float(q.spot[0]), 0, float(q.spot[1])))
			clear_hostiles(pl.global_position, 80.0)
			await wait(0.6)
			for o in clues:
				if is_instance_valid(o):
					o.interact(pl)
			await wait(0.8)
			var tgt = ea.live.get(str(q.id), {}).get("target")
			kill(tgt, pl)
			await wait(0.6)
		var st: Dictionary = wm.g.scen.get("m06", {})
		ck("…the task is done through the world: tracks → beast → the World Mind counts it", str(q.get("state", "")) == "done" and wm.ev_by_id(str(ev.id)).is_empty() and int(st.get("done", 0)) == 1, "state=%s" % str(q.get("state", "-")))
		ck("…consequences: fame, karma and a journal entry", float(pl.data.fame) > fame0 and wm.karma() > karma0 and str(last_cons().get("text", "")).contains("выполнено"), str(last_cons()))
		# refusal: the NPC goes on with its own plan
		var sid_r := ""
		for sid in DBWorldMind.of_era(0):
			var s := DBWorldMind.scen(sid)
			if str(s.alt) in ["alone", "guards"] and str(s.who) in ["villager", "merchant", "scholar", "priest", "healer", "stranger"] and str(s.core) in ["hunt", "defend", "search", "clear", "activate"]:
				sid_r = sid
				break
		await quiet()
		var ev2: Dictionary = wm.start_scenario(sid_r, true)
		var ok2: bool = await wait_dialog(45.0)
		ck("…a second person comes with another matter (%s)" % sid_r, ok2 and dialog_text().contains(str(DBWorldMind.scen(sid_r).get("n", "?"))))
		var cons0: int = wm.g.cons.size()
		await choose("Отказаться")
		await wait(0.3)
		ck("…refusing has a consequence: the NPC acts on its own plan (§11–§12)", wm.g.cons.size() > cons0 and str(last_cons().get("kind", "")) == "alt" and int(wm.g.scen.get(sid_r, {}).get("refused", 0)) == 1 and wm.ev_by_id(str(ev2.get("id", ""))).is_empty(), str(last_cons().get("text", "")))
		# suggest another: a free fighter nearby takes the job
		var rec: Dictionary = w.legends.new_record("Наёмница Ольха", {"level": 8, "class_id": "warrior", "archetype": "hunter", "role": "bot"})
		var bot = w.spawner.spawn_bot(rec, ground(pl.global_position + Vector3(-25, 0, 10)))
		if bot != null:
			w.sim.active[rec.id] = bot
		await quiet()
		var ev3: Dictionary = wm.start_scenario("m06", true)
		var ok3: bool = await wait_dialog(45.0)
		ck("…with a free fighter nearby «Предложить другого» is available", ok3 and has_opt("Предложить другого") and not bool(opt("Предложить другого").get("disabled", false)))
		await choose("Предложить другого")
		await wait(0.3)
		ck("…the job goes to the other fighter — with its own outcome", str(last_cons().get("text", "")).contains("нанял") and wm.ev_by_id(str(ev3.get("id", ""))).is_empty(), str(last_cons().get("text", "")))
		await close_ui()
		if bot != null and is_instance_valid(bot):
			w.sim.active.erase(rec.id)
			bot.queue_free()

	# ------------------------------------------------------------------ 4) bandits
	func gang(at: Vector3, n: int, arche := "") -> Array:
		var out: Array = []
		for i in n:
			var e = w.spawner.spawn_enemy("bandit", ground(at + Vector3(2.0 * i - 3.0, 0, randf_range(-1.5, 1.5))), pl.level)
			if e != null:
				if arche != "" and e.get("archetype") != null:
					e.archetype = arche
				out.append(e)
		return out

	func _bandits() -> void:
		var W2 := wild_point(320.0, pl.global_position)
		put(W2)
		clear_hostiles(W2, 100.0)
		wm.loc.known_s.clear()
		wm.g.deeds.clear()
		await wait(1.0)
		calm()
		# A) nobody here has heard of the hero
		var g1 := gang(W2 + Vector3(0, 0, 22), 4)
		await wait(1.6)
		var grouped := 0
		for m in g1:
			if is_instance_valid(m) and str(m.get_meta("wm_stance", "")) == "commit":
				grouped += 1
		var dl: Dictionary = wm.decisions.back() if not wm.decisions.is_empty() else {}
		ck("4) bandits who know nothing of the hero attack together as one group", grouped == g1.size() and str(dl.get("stance", "")) == "commit" and str(dl.get("why", "")).contains("ничего не знают"), "%d/%d %s" % [grouped, g1.size(), str(dl)])
		var dist0 := 0.0
		for m in g1:
			dist0 += m.global_position.distance_to(pl.global_position)
		await wait(4.0)
		var fled := 0
		var fighting := 0
		var dist1 := 0.0
		for m in g1:
			if is_instance_valid(m) and not m.is_dead:
				if str(m.get_meta("wm_stance", "")) == "flee" or (m.get("brain") != null and str(m.brain.get("goal")) == "flee"):
					fled += 1
				var tg0 = m.brain.get("target") if m.get("brain") != null else null
				# the hero — or a passer-by who struck them first (they answer him, they do not scatter)
				if m.get("brain") != null and str(m.brain.get("goal")) == "fight" and (tg0 == pl or (tg0 != null and is_instance_valid(tg0) and m.last_attacker == tg0)):
					fighting += 1
				dist1 += m.global_position.distance_to(pl.global_position)
		var gd: Array = []
		for m in g1:
			if is_instance_valid(m) and m.get("brain") != null:
				var tg = m.brain.get("target")
				gd.append("%s→%s %.0fm %s" % [str(m.brain.goal), (tg.display_name if tg != null and is_instance_valid(tg) else "-"), m.global_position.distance_to(pl.global_position), m.weapon_cat()])
		ck("…a committed group does not scatter a second later — all of them fight the hero", fled == 0 and fighting == g1.size(), "fled=%d fighting=%d dist %.0f → %.0f %s" % [fled, fighting, dist0, dist1, str(gd)])
		var gid := str(g1[0].get_meta("wm_group", "")) if is_instance_valid(g1[0]) else ""
		var gr: Dictionary = wm.cores.groups.get(gid, {})
		var mb0: int = int(WMCores.stats.morale_break)
		if not gr.is_empty():
			kill(gr.leader, pl)
		await wait(2.2)
		var broke := 0
		var left := 0
		var fierce := 0           # an aggressive bandit may fight on (personality, by design — half the time)
		for m in g1:
			if is_instance_valid(m) and not m.is_dead:
				left += 1
				if float(DBActors.ARCHETYPES.get(str(m.get("archetype")), DBActors.ARCHETYPES.explorer).aggr) >= 0.8:
					fierce += 1
				if str(m.get_meta("wm_stance", "")) == "flee" or m.get("yielding") == true:
					broke += 1
		ck("…morale breaks for a reason (the leader fell): some flee or surrender", int(WMCores.stats.morale_break) == mb0 + 1 and bool(gr.get("broken", false)) and (broke >= 1 or fierce == left),
			"broke=%d of %d (aggressive %d)" % [broke, left, fierce])
		free_all(g1)
		await wait(0.3)
		# B) the region tells terrible stories about the hero
		for s in w.gen.settlements:
			wm._learn_settlement(str(s.id), 5.0, 1.0, true, "тест: слава")
		var W3 := W2 + Vector3(60, 0, 0)
		put(W3)
		clear_hostiles(W3, 100.0)
		calm()
		await wait(0.5)
		var g2 := gang(W3 + Vector3(0, 0, 22), 4, "explorer")
		await wait(1.6)
		var dl2: Dictionary = wm.decisions.back() if not wm.decisions.is_empty() else {}
		var aggro_n := 0
		for m in g2:
			if is_instance_valid(m) and m.aggro.has(pl.actor_id):
				aggro_n += 1
		ck("…a gang that heard of the hero's power does NOT attack: it avoids him", str(dl2.get("stance", "")) in ["avoid", "parley"] and float(dl2.get("know", 0.0)) >= 3.5 and aggro_n == 0, str(dl2))
		await wait(3.0)
		var near_n := 0
		var dd: Array = []
		for m in g2:
			if is_instance_valid(m) and not m.is_dead:
				dd.append("%.0fm %s %s" % [m.global_position.distance_to(pl.global_position), str(m.get_meta("wm_stance", "")), str(m.brain.get("goal")) if m.get("brain") != null else "-"])
				if m.global_position.distance_to(pl.global_position) < 12.0 or (m.get("brain") != null and str(m.brain.get("goal")) == "fight" and m.brain.get("target") == pl):
					near_n += 1
		ck("…and keeps its distance (nobody closes in to fight)", near_n == 0, str(dd))
		free_all(g2)
		await wait(0.3)
		# C) rumours say «strong, but maybe beatable»: they want to talk
		var W4 := W2 + Vector3(-60, 0, 30)
		for tv in [3.5, 3.2, 3.0, 2.8]:
			wm.loc.known_s.clear()
			for s in w.gen.settlements:
				wm._learn_settlement(str(s.id), float(tv), 1.0, true, "тест: слухи")
			if wm.known_here(W4) <= 3.1:
				break
		put(W4)
		clear_hostiles(W4, 100.0)
		calm()
		await wait(0.5)
		var g3 := gang(W4 + Vector3(0, 0, 18), 4, "explorer")
		await wait(1.6)
		var dl3: Dictionary = wm.decisions.back() if not wm.decisions.is_empty() else {}
		ck("…a gang that is unsure of its chances offers a parley", str(dl3.get("stance", "")) == "parley", str(dl3))
		var okp: bool = await wait_dialog(30.0)
		ck("…the leader walks up and talks: spare / toll / news / attack", okp and has_opt("Пропустить") and has_opt("Потребовать откуп") and has_opt("Расспросить о новостях") and has_opt("Атаковать"), dialog_text().left(80))
		await choose("Расспросить о новостях")
		var news := dialog_text()
		ck("…they share real news (what the towns say of the hero)", news.contains("судачат") or news.contains("охот") or news.contains("ищет"), news.left(120))
		await close_ui()
		await wait(0.5)
		var leaving := 0
		for m in g3:
			if is_instance_valid(m) and m.has_meta("wm_leave"):
				leaving += 1
		ck("…then the gang leaves in peace", leaving >= 3 and wm.events.is_empty(), "leaving %d, events %s" % [leaving, str(wm.events.map(func(e): return "%s/%s" % [str(e.sid), str(e.state)]))])
		free_all(g3)
		# D) characters differ: the same knowledge, different leaders
		var spot := W4 + Vector3(0, 0, -40)
		var ga := gang(spot, 3, "aggressive")
		var gc := gang(spot + Vector3(30, 0, 0), 3, "cautious")
		for m in ga + gc:
			m.set_meta("wm_group", "manual")       # out of the automatic reaction
		var sa: Dictionary = {}
		var sc: Dictionary = {}
		for i in 12:
			sa[wm.cores.decide_group(ga, 2.6)] = true
			sc[wm.cores.decide_group(gc, 2.6)] = true
		print("  aggressive leader: %s · cautious leader: %s" % [str(sa.keys()), str(sc.keys())])
		ck("…not all NPCs are equally cowardly: an aggressive gang fights, a cautious one does not", (sa.has("commit") or sa.has("reckless")) and not sc.has("commit") and not sc.has("reckless"))
		free_all(ga + gc)
		for gid2 in wm.cores.groups.keys():
			wm.cores.groups.erase(gid2)
		await wait(0.3)

	# ------------------------------------------------------------------ 5) hunt
	func _hunt() -> void:
		calm()
		var hs: Dictionary = wm.hunt.hunts()
		ck("5) a hunt needs a reason: an artifact hunt opens", wm.hunt.open_contract("artifact", "artifact", "m04"))
		var h: Dictionary = hs["hunt_%d" % int(wm.g.hunt_seq)]
		ck("…the same kind of hunter is never sent twice at once", not wm.hunt.open_contract("artifact", "artifact", "m04"))
		wm.g.known_f[str(h.fac)] = {"tier": 2.0, "conf": 1.0, "mythic": true, "src": ["тест"]}
		var seen := run_hunt(h, 6)
		print("  hunt stages: %s · notes: %s" % [str(seen), str(h.notes.map(func(x): return x.text))])
		ck("…stages: reason → rumours → threat estimate → hunter assigned → preparation → on the trail", seen.slice(0, 6) == [1, 2, 3, 4, 5, 6], str(seen))
		var rec := Rivals.get_rec(str(h.rec))
		ck("…the hunter is a person with a name, a record and a body type", not rec.is_empty() and str(rec.kind) == "hunter" and str(rec.side) == "enemy" and str(h.name) != "" and recs_of_hunt(str(h.id)) == 1)
		ck("…the employer misjudges: it believes in a «%s» and sends an ordinary hunter" % WMPower.tier_name(clampi(roundi(float(h.est)), 1, 5)), absf(float(h.est) - 2.0) < 0.3 and float(h.est) < float(wm.actual_tier()) and str(h.kind) == "artifact", "est %.1f real %d" % [float(h.est), wm.actual_tier()])
		# a feared hero: the hirelings refuse, a specialist comes
		h.era = -1          # (the first hunter waits while the others are assessed)
		var up0: int = int(WMHunt.stats.upgraded)
		wm.hunt.open_contract("mercs", "conflict", "m19")
		var h2: Dictionary = hs["hunt_%d" % int(wm.g.hunt_seq)]
		wm.g.known_f[str(h2.fac)] = {"tier": 4.0, "conf": 1.0, "mythic": true, "src": ["тест"]}
		run_hunt(h2, 4)
		ck("…an employer who fears the hero: the mercenaries refuse, a legendary duelist takes the contract", str(h2.kind) == "duelist" and int(WMHunt.stats.upgraded) == up0 + 1, str(h2.kind))
		h2.status = "done"
		wm.g.known_f[str(h2.fac)] = {"tier": 5.0, "conf": 1.0, "mythic": true, "src": ["тест"]}
		wm.hunt.open_contract("tracker", "fame", "m19")
		var h3: Dictionary = hs["hunt_%d" % int(wm.g.hunt_seq)]
		run_hunt(h3, 4)
		ck("…a hero feared by everybody: nobody agrees to take the contract", str(h3.status) == "declined" and str(last_cons().get("text", "")).contains("отказались"), str(h3.status))
		wm.g.known_f[str(h.fac)] = {"tier": 2.0, "conf": 1.0, "mythic": true, "src": ["тест"]}
		h.era = Profile.current_era
		# travel along the trail and interception in the wild
		var W5 := wild_point(320.0, pl.global_position)
		put(W5)
		clear_hostiles(W5, 120.0)
		await wait(1.0)
		var d_start: float = wm.hunt._dist_to_hero(h)
		var steps := 0
		while int(h.stage) == 6 and steps < 200:
			Game.game_time += 0.02
			wm.hunt._travel(h)
			steps += 1
		ck("…the hunter travels along the hero's trail and comes close", int(h.stage) == 7 and wm.hunt._dist_to_hero(h) < WMHunt.INTERCEPT_R, "%.0f m → %.0f m in %d steps" % [d_start, wm.hunt._dist_to_hero(h), steps])
		calm()
		await close_ui()
		clear_hostiles(pl.global_position, 200.0)
		var t := 0.0
		while int(h.stage) == 7 and t < 10.0:
			calm()
			wm.hunt._try_intercept(h)
			await wait(0.25)
			t += 0.25
		var L: Dictionary = wm.hunt.live.get(str(h.id), {})
		var leader = L.get("leader")
		var dlead: float = leader.global_position.distance_to(pl.global_position) if leader != null and is_instance_valid(leader) else 0.0
		ck("…interception: the hunter appears far away (≥ 55 m), not behind the hero's back", int(h.stage) == 8 and dlead >= 55.0, "%.0f m" % dlead)
		ck("…it is the named hunter with his group", leader != null and is_instance_valid(leader) and str(leader.display_name) == Rivals.full_name(rec) and str(leader.team) == "hunter" and hunter_bodies(str(h.id)) == int(DBWorldMind.HUNTERS.artifact.group))
		ck("…no duplicate: a second materialization does nothing", wm.hunt.materialize(h).is_empty() and hunter_bodies(str(h.id)) == int(DBWorldMind.HUNTERS.artifact.group))
		# the test watches the hunter walk up and speak — not a brawl with whatever locals the
		# wild spawns around his group meanwhile (that case: wm_test2 15b, the hunter withdraws)
		var okd := false
		var tw := 0.0
		while tw < 40.0:
			if w.ui.top_name() == "dialog":
				okd = true
				break
			calm()
			clear_hostiles(pl.global_position, 160.0)
			await wait(0.25)
			tw += 0.25
		var why_not := dialog_text().left(100)
		if not okd:
			var lg = L.get("leader")
			var lv: bool = lg != null and is_instance_valid(lg)
			why_not = "no dialog: stage %d talked %s d %.1f goal %s hp %.0f/%.0f last_att %s busy '%s' top '%s'" % [int(h.stage), str(L.get("talked")),
				lg.global_position.distance_to(pl.global_position) if lv else -1.0, str(lg.brain.goal) if lv and lg.get("brain") != null else "-",
				lg.hp if lv else 0.0, lg.max_hp if lv else 0.0, (lg.last_attacker.display_name if lv and lg.last_attacker != null and is_instance_valid(lg.last_attacker) else "-"), wm.busy_reason(), w.ui.top_name()]
		ck("…he walks up and talks first: offers to buy the staff", okd and has_opt("Продать оружие") and dialog_text().contains("зол."), why_not)
		await choose("Отказаться")
		await wait(0.5)
		ck("…refused, he fights", leader != null and is_instance_valid(leader) and leader.aggro.has(pl.actor_id))
		kill(leader, pl)
		await wait(2.6)
		var r2 := Rivals.get_rec(str(h.rec))
		ck("…the outcome is remembered: stage «Последствия», the hunter's record, the journal", int(h.stage) == 9 and str(r2.get("state", "")) == "dead" and str(last_cons().get("text", "")).contains("повержен"), "stage %d %s" % [int(h.stage), str(last_cons().get("text", ""))])
		Game.game_time += 0.06
		wm.hunt.tick_world(2.0)
		ck("…and the hunt is completed (10 stages)", int(h.stage) == 10 and str(h.status) == "done")
		clear_hostiles(pl.global_position, 150.0)

	# ------------------------------------------------------------------ 6) trial
	func _trial() -> void:
		calm()
		await close_ui()
		clear_hostiles(pl.global_position, 200.0)
		await wait(0.4)
		for s in w.gen.settlements:
			wm._learn_settlement(str(s.id), 4.5, 1.0, true, "тест: слава")
		var c: Dictionary = wm.context()
		var e: Dictionary = wm.eligible("m14", c)
		ck("6) the forbidden tournament opens by real conditions (tier ≥ III, fame ≥ 3, magic)", e.ok, "%s ctx %s" % [str(e.why), wm._ctx_brief(c)])
		var cw := c.duplicate()
		cw.tier = 1
		var ck_ = c.duplicate()
		ck_.known = 0.5
		var cm := c.duplicate()
		cm.magic = false
		ck("…and stays closed for a weak hero / an unknown one / one without magic", not wm.eligible("m14", cw).ok and not wm.eligible("m14", ck_).ok and not wm.eligible("m14", cm).ok,
			"%s · %s · %s" % [wm.eligible("m14", cw).why, wm.eligible("m14", ck_).why, wm.eligible("m14", cm).why])
		await quiet()
		var ev: Dictionary = wm.start_scenario("m14")
		if OS.get_environment("WM_TRACE") != "":
			for i in 15:
				var n = ev.get("npc")
				print("  m14 t=%d state=%s npc=%s brain=%s goal=%s d=%.1f top=%s busy=%s" % [i * 3, str(ev.get("state")), (n.display_name if n != null and is_instance_valid(n) else "-"),
					str(n.get("brain") != null) if n != null and is_instance_valid(n) else "-", str(n.brain.goal) if n != null and is_instance_valid(n) and n.get("brain") != null else "-",
					n.global_position.distance_to(pl.global_position) if n != null and is_instance_valid(n) else -1.0, w.ui.top_name(), wm.busy_reason()])
				if w.ui.top_name() == "dialog":
					break
				await wait(3.0)
		var okd: bool = await wait_dialog(45.0)
		ck("…a mage of the Circle walks up and says why he came to THIS hero", okd and dialog_text().contains("Почему вы") and dialog_text().contains("магию"), dialog_text().left(120))
		ck("…the trial can be prepared for and the foe scouted", has_opt("Подготовиться") and has_opt("Разузнать о противнике"))
		await choose("Разузнать о противнике")
		ck("…scouting tells the foe's real mechanics", dialog_text().contains("Ограниченный щит") and dialog_text().contains("мифические посохи"))
		await choose("Принять вызов")
		await wait(0.4)
		var q: Dictionary = w.quests.by_id(str(ev.get("qid", "")))
		var L: Dictionary = wm.cores.live.get(str(ev.id), {})
		ck("…a real quest with a place on the map", not q.is_empty() and str(q.objectives[0].kind) == "wm_kill" and str(L.get("kind", "")) == "trial")
		if q.is_empty() or L.is_empty():
			return
		var spot: Vector3 = L.spot
		var away: Vector3 = (pl.global_position - spot)
		away.y = 0
		away = away.normalized() if away.length() > 1.0 else Vector3(1, 0, 0)
		put(spot + away * 55.0)
		clear_hostiles(spot, 120.0)
		await wait(1.2)
		var foe = L.get("foe")
		ck("…the foe waits at its place and does not rush the hero from afar", foe != null and is_instance_valid(foe) and not bool(L.engaged) and not foe.aggro.has(pl.actor_id))
		if foe == null or not is_instance_valid(foe):
			return
		var crec: Dictionary = w.legends.new_record("Контрольный маг", {"level": int(foe.level), "class_id": "mage", "role": "bot"})
		var ctrl = w.spawner.spawn_bot(crec, ground(spot + away * 120.0))
		var hp_ratio: float = float(foe.max_hp) / maxf(1.0, float(ctrl.max_hp)) if ctrl != null else 1.0
		print("  trial foe %s lvl %d hp %.0f (ordinary mage bot %.0f)" % [foe.display_name, foe.level, foe.max_hp, ctrl.max_hp if ctrl != null else -1.0])
		ck("…its health is NOT inflated (compared with an ordinary mage of its level)", hp_ratio < 1.35, "×%.2f" % hp_ratio)
		if ctrl != null:
			ctrl.queue_free()
		put(foe.global_position + away * 8.0)
		await wait(0.8)
		var ad = adaptive_of(foe)
		ck("…engaged at close range, with its mechanics (shield ¼ hp, counterspell, telegraphs)", bool(L.engaged) and ad != null and absf(ad.shield_max - foe.max_hp * 0.25) < 1.0 and foe.shield_hp > 0.0)
		if ad == null:
			return
		var sb0: int = int(WMAdaptive.stats.shield_breaks)
		var hp0: float = foe.hp
		var sh0: float = foe.shield_hp
		open_up(foe)
		Combat.deal(pl, foe, {"amount": foe.max_hp * 0.35, "dtype": "time", "src": pl, "prescaled": true, "cat": "staff", "melee": false, "proj": "magic"})
		await wait(0.3)
		ck("…the limited shield takes the blow and BREAKS — the foe is stunned and open", int(WMAdaptive.stats.shield_breaks) == sb0 + 1 and foe.statuses.has("stun") and foe.hp > hp0 - foe.max_hp * 0.25, "hp %.0f → %.0f, shield %.0f → %.0f, breaks +%d, stun %s" % [hp0, foe.hp, sh0, foe.shield_hp, int(WMAdaptive.stats.shield_breaks) - sb0, str(foe.statuses.has("stun"))])
		# counterspell against the mythic staff
		var cs0: int = int(WMAdaptive.stats.counterspells)
		ad.cs_cd = 0.0
		put(foe.global_position + away * 6.0)
		open_up(foe)
		Combat.deal(pl, foe, {"amount": foe.max_hp * 0.02, "dtype": "time", "src": pl, "prescaled": true, "cat": "staff", "melee": false, "proj": "magic"})
		var tcs := 0.0
		var silenced := false
		while tcs < 2.0:
			put(foe.global_position + away * 6.0)
			await wait(0.1)
			tcs += 0.1
			silenced = silenced or pl.statuses.has("silenced")
		ck("…it knows the staff: a telegraphed counterspell breaks the echoes and silences briefly", int(WMAdaptive.stats.counterspells) == cs0 + 1 and silenced)
		var tg0: int = int(WMAdaptive.stats.telegraphs)
		ad.tg_cd = 0.1
		await wait(0.5)
		ck("…heavy blows come with a visible warning (telegraph)", int(WMAdaptive.stats.telegraphs) > tg0 and not ad.tg_pending.is_empty())
		# the shield comes back only through an interruptible channel
		if not is_instance_valid(ad) or not is_instance_valid(foe) or foe.is_dead:
			ck("…the foe survived the opening of the fight", false)
			return
		ad.shield_cd = 0.1
		await wait(0.4)
		var channel: bool = ad.channel_t > 0.0
		var ri0: int = int(WMAdaptive.stats.recharge_interrupted)
		var ch_t: float = ad.channel_t
		open_up(foe)
		foe.shield_hp = 0.0                 # (a mage's own spell-shield is not what is tested here)
		Combat.deal(pl, foe, {"amount": foe.max_hp * 0.08, "dtype": "slash", "src": pl, "prescaled": true, "melee": true})
		await wait(0.2)
		ck("…the shield is raised again only by a channel that the hero can interrupt (charges left: %d)" % ad.shield_charges, channel and int(WMAdaptive.stats.recharge_interrupted) == ri0 + 1 and ad.shield_charges == 1 and ad.shield_broken,
			"channel %.2f, interrupted +%d, broken %s, ui '%s', engaged %s" % [ch_t, int(WMAdaptive.stats.recharge_interrupted) - ri0, str(ad.shield_broken), w.ui.top_name(), str(ad.engaged)])
		# fight to the yield
		var guard := 0
		while is_instance_valid(foe) and not foe.is_dead and not ad.yielded and guard < 40:
			guard += 1
			foe.statuses.erase("magic_shield")
			foe.shield_hp = 0.0
			open_up(foe)
			Combat.deal(pl, foe, {"amount": foe.max_hp * 0.06, "dtype": "slash", "src": pl, "prescaled": true, "melee": true})
			await wait(0.25)
		await wait(0.6)
		ck("…at a quarter of its health the magister yields — alive", is_instance_valid(foe) and not foe.is_dead and ad.yielded,
			"valid %s dead %s hp %.0f/%.0f yielded %s hits %d killer %s" % [str(is_instance_valid(foe)), str(foe.is_dead) if is_instance_valid(foe) else "-", foe.hp if is_instance_valid(foe) else 0.0, foe.max_hp if is_instance_valid(foe) else 0.0,
				str(ad.yielded) if is_instance_valid(ad) else "ad freed", guard, (foe.last_attacker.display_name if is_instance_valid(foe) and foe.last_attacker != null and is_instance_valid(foe.last_attacker) else "-")])
		var st: Dictionary = wm.g.scen.get("m14", {})
		ck("…the trial quest is completed and remembered", str(q.get("state", "")) == "done" and int(st.get("done", 0)) == 1 and str(last_cons().get("text", "")).contains("Запретный турнир"), str(q.get("state", "-")))
		await close_ui()
		clear_hostiles(pl.global_position, 120.0)

	# ------------------------------------------------------------------ 6b) adaptive mechanics
	func _adaptive() -> void:
		calm()
		await close_ui()
		clear_hostiles(pl.global_position, 200.0)
		var base: Vector3 = pl.global_position + Vector3(0, 0, 30)
		# partial resistance — never immunity
		var d1 = w.spawner.spawn_enemy("bandit", ground(base), pl.level)
		await wait(0.3)
		if d1.brain != null and d1.brain.has_method("shutdown"):
			d1.brain.shutdown()
		d1.brain = null
		d1.max_hp = 2000.0
		d1.hp = 2000.0
		var a1 = WMAdaptive.new()
		a1.setup(d1, ["resist"], false, {})
		d1.add_child(a1)
		var r0: float = float(d1.resist.get("fire", 0.0))
		var lastdmg := 0.0
		for i in 30:
			d1.hp = d1.max_hp
			lastdmg = Combat.deal(pl, d1, {"amount": 160.0, "dtype": "fire", "src": pl, "melee": false})
		pl._echo_queue.clear()
		d1.statuses.clear()
		d1.hp = d1.max_hp
		var r1: float = float(d1.resist.get("fire", 0.0))
		ck("6b) partial adaptation: the element it is hit with most is resisted a little more — capped at 45 %, never immunity", absf((r1 - r0) - 0.45) < 0.01 and lastdmg > 0.0, "fire resist %.2f → %.2f, last hit %.0f" % [r0, r1, lastdmg])
		var d2 = w.spawner.spawn_enemy("bandit", ground(base + Vector3(6, 0, 0)), pl.level)
		await wait(0.3)
		if d2.brain != null and d2.brain.has_method("shutdown"):
			d2.brain.shutdown()
		d2.brain = null
		d2.max_hp = 2000.0
		d2.hp = 2000.0
		var a2 = WMAdaptive.new()
		a2.setup(d2, ["resist", "anti_magic"], true, {})
		d2.add_child(a2)
		var r20: float = float(d2.resist.get("fire", 0.0))
		for i in 30:
			d2.hp = d2.max_hp
			Combat.deal(pl, d2, {"amount": 160.0, "dtype": "fire", "src": pl, "melee": false})
		pl._echo_queue.clear()
		d2.statuses.clear()
		for d in [d1, d2]:
			d.max_hp = 1.0e6       # (the dummies must outlive the rest of the checks)
			d.hp = d.max_hp
		ck("…scouting halves it: at most 25 % against a prepared hero", absf(float(d2.resist.get("fire", 0.0)) - r20 - 0.25) < 0.01)
		# anti-magic: warned, short, one can step out
		put(d2.global_position + Vector3(0, 0, -4))
		a2.am_cd = 0.05
		pl.statuses.erase("silenced")
		for i in 19:
			put(d2.global_position + Vector3(0, 0, -4))      # the hero stays inside the circle
			await wait(0.1)
		var am_on: bool = a2.anti_magic_active() and pl.statuses.has("silenced") and d2.statuses.has("wm_antimagic")
		ck("…anti-magic field after a 1.5 s warning: spells inside are silenced, magic hurts it less", am_on,
			"engaged %s cd %.2f warn %.2f active %.2f ui '%s' d %.1f silenced %s field %s" % [str(a2.engaged), a2.am_cd, a2.am_warn, a2.am_active, w.ui.top_name(),
			d2.global_position.distance_to(pl.global_position), str(pl.statuses.has("silenced")), str(d2.statuses.has("wm_antimagic"))])
		put(d2.global_position + Vector3(0, 0, -14))
		await wait(1.0)
		ck("…the hero can step out of the field (not silenced outside it)", not pl.statuses.has("silenced") and a2.anti_magic_active())
		await wait(3.5)
		ck("…the field ends after 4 s and has a cooldown", not a2.anti_magic_active() and a2.am_cd > 5.0)
		# objective: pylons feed the foe
		var d3 = w.spawner.spawn_enemy("bandit", ground(base + Vector3(-20, 0, 10)), pl.level)
		await wait(0.3)
		if d3.brain != null and d3.brain.has_method("shutdown"):
			d3.brain.shutdown()
		d3.brain = null
		var a3 = WMAdaptive.new()
		a3.setup(d3, ["objective", "shield"], false, {})
		d3.add_child(a3)
		await wait(0.4)
		var pyl := 0
		for o in a3.pylons:
			if is_instance_valid(o) and not o.used:
				pyl += 1
		ck("…objective: three pylons stand around it and protect it", pyl == 3 and d3.statuses.has("wm_pylons"))
		var pb0: int = int(WMAdaptive.stats.pylons_broken)
		for o in a3.pylons:
			if is_instance_valid(o):
				put(o.global_position + Vector3(1, 0, 0))
				await wait(0.1)
				o.interact(pl)
		await wait(0.3)
		ck("…breaking all three strips the protection and stuns it", int(WMAdaptive.stats.pylons_broken) == pb0 + 3 and not d3.statuses.has("wm_pylons") and d3.statuses.has("stun"))
		free_all([d1, d2, d3])
		await wait(0.3)

	# ------------------------------------------------------------------ 8) settings, pacing, decisions
	func _settings_and_pace() -> void:
		calm()
		await close_ui()
		Settings.wm_hunt = "off"
		var c: Dictionary = wm.context()
		var hc: Dictionary = wm.hunt.can_contract("mercs", c)
		ck("8) «Личная охота: Отключена» — no hunts at all", not hc.ok and str(hc.why).contains("отключена") and not wm.hunt.open_contract("mercs", "fame", "m19"))
		Settings.wm_hunt = "limited"
		wm.g.hunt_last = -99.0            # no recent hunt: the limit tested is «one at a time», not the pause
		wm.hunt.open_contract("necro", "magic", "m19")
		var hl: Dictionary = wm.hunt.can_contract("mercs", c)
		ck("…«Ограниченная» — one hunt at a time", wm.hunt.active_count() == 1 and not hl.ok, str(hl.why))
		for h in wm.hunt.active_list():
			h.status = "done"
		Settings.wm_hunt = "on"
		Settings.wm_events = "calm"
		var g_calm: float = wm.gap()
		Settings.wm_events = "active"
		var g_act: float = wm.gap()
		Settings.wm_events = "balanced"
		ck("…«Динамические события»: calm / balanced / active change how often the world acts", g_calm > wm.gap() and wm.gap() > g_act, "%.0f / %.0f / %.0f s" % [g_calm, wm.gap(), g_act])
		Settings.wm_notify = "min"
		var n0 := notes.size()
		wm.say("тест: мелкое уведомление", Color(0.6, 0.8, 1.0))
		wm.say("тест: значимое уведомление", Color(1.0, 0.6, 0.4), true)
		Settings.wm_notify = "all"
		ck("…«Уведомления: Минимальные» keep only the significant ones", notes.size() == n0 + 1 and notes.back().contains("значимое"))
		Settings.wm_trials = "normal"
		var cdv: Dictionary = c.duplicate()
		cdv.boss = 2
		cdv.tier = 3
		var dv_n: Dictionary = wm.divine.can_open("first_judge", cdv)
		Settings.wm_trials = "hard"
		var dv_h: Dictionary = wm.divine.can_open("first_judge", cdv)
		Settings.wm_trials = "normal"
		cdv.boss = 0
		var dv_b: Dictionary = wm.divine.can_open("first_judge", cdv)
		ck("…«Адаптивные испытания» and divine conditions: a III-tier hero meets the Judge only on «Сложные»; without boss victories never", not dv_n.ok and dv_h.ok and not dv_b.ok, "%s · %s" % [dv_n.why, dv_b.why])
		# the settings screen has the section
		w.ui.open("settings", {})
		await wait(0.4)
		var found := {}
		var stack: Array = [w.ui]
		while not stack.is_empty():
			var n = stack.pop_back()
			if n is Label or n is Button:
				for k in ["Разум мира", "Динамические события", "Личная охота", "Адаптивные испытания", "Уведомления"]:
					if str(n.text).contains(k):
						found[k] = true
			for ch in n.get_children():
				stack.append(ch)
		ck("…НАСТРОЙКИ → РАЗУМ МИРА has its four settings", found.size() == 5, str(found.keys()))
		await close_ui()
		# pacing: nothing starts during a menu or a fight
		wm.director_on = true
		wm.since_event = 9999.0
		w.ui.open("dialog", {"title": "Меню", "text": "тест", "options": [{"text": "Закрыть"}]})
		await get_tree().process_frame
		var busy1: String = wm.busy_reason()
		var ev_n: int = wm.events.size()
		wm.director_tick()
		var none1: bool = wm.events.size() == ev_n
		await close_ui()
		pl.combat_t = 0.0
		var busy2: String = wm.busy_reason()
		wm.director_tick()
		var none2: bool = wm.events.size() == ev_n
		wm.director_on = false
		calm()
		ck("…pacing: no new matter while a menu is open or a fight goes on", busy1 == "открыто меню" and busy2 == "идёт бой" and none1 and none2)
		# the director explains its choice
		wm.pace = "calm"
		var pick: String = wm.choose()
		var dl: Dictionary = wm.decisions.back()
		ck("…every decision is explained: context, top candidates with utility, rejected count", pick != "" and str(dl.get("pick", "")) == pick and str(dl.get("ctx", "")).contains("сила") and (dl.get("top", []) as Array).size() >= 1 and int(dl.get("rejected", 0)) > 0, str(dl))
		ck("…the pick satisfies its own conditions", wm.eligible(pick, wm.context()).ok)
		var cw: Dictionary = wm.context()
		cw.tier = 1
		cw.known = 0.0
		cw.magic = false
		cw.mythic = false
		var weak_picks := {}
		for i in 20:
			var pk: String = wm.choose(cw)
			if pk != "":
				weak_picks[str(DBWorldMind.scen(pk).cat)] = true
		ck("…a weak, unknown hero is offered no legendary matters", not weak_picks.has("legend"), str(weak_picks.keys()))
		# data: 100 scenarios, 20 per era, every one with a real mechanic
		var per := [0, 0, 0, 0, 0]
		var bad: Array = []
		var cores := ["duel", "hunt", "defend", "search", "clear", "activate", "expedition", "trial", "parley", "watch", "service", "demonstrate", "offer", "ambush", "hunt_contract", "rival", "ally", "divine", "cross"]
		for sid in DBWorldMind.SCEN:
			var s := DBWorldMind.scen(sid)
			per[int(s.e)] += 1
			if not str(s.core) in cores or not DBWorldMind.WHO.has(str(s.who)) or not str(s.alt) in WorldMind.ALT_TEXT:
				bad.append(sid)
			elif str(s.core) in ["duel", "hunt", "defend", "search", "clear", "activate", "expedition"]:
				var df: Dictionary = EraActivities.df_of("wm:" + sid)
				if df.is_empty() or str(df.core) != str(s.core) or str(df.get("wm", "")) != sid:
					bad.append(sid)
		ck("…100 scenarios, 20 per era, each bound to a real mechanic", DBWorldMind.SCEN.size() == 100 and per == [20, 20, 20, 20, 20] and bad.is_empty(), "%s bad=%s" % [str(per), str(bad)])

	# ------------------------------------------------------------------ 7) persistence
	func _persist() -> void:
		calm()
		await close_ui()
		var W6 := wild_point(320.0, pl.global_position)
		put(W6)
		clear_hostiles(W6, 120.0)
		await wait(0.8)
		# an open trial (prepared for later)
		await quiet()
		var ev: Dictionary = wm.start_scenario("m05", true)
		var okd: bool = await wait_dialog(10.0)
		if okd:
			await choose("Подготовиться")
		await wait(0.4)
		var q: Dictionary = w.quests.by_id(str(ev.get("qid", "")))
		ck("7) an omen opens a trial; the hero chooses to prepare first", okd and not q.is_empty() and str(q.get("wm_ev", "")) == str(ev.id))
		var qid: String = str(q.get("id", ""))
		var spot0: Vector3 = wm.cores.live.get(str(ev.id), {}).get("spot", Vector3.ZERO)
		# an active hunt on the trail
		wm.hunt.open_contract("battlemage", "magic", "m11")
		var hid := "hunt_%d" % int(wm.g.hunt_seq)
		var h: Dictionary = wm.hunt.hunts()[hid]
		wm.g.known_f[str(h.fac)] = {"tier": 2.5, "conf": 1.0, "mythic": true, "src": ["тест"]}
		run_hunt(h, 6)
		var rid: String = str(h.rec)
		var cons_n: int = wm.g.cons.size()
		var known_n: int = wm.loc.known_s.size()
		var karma0: float = wm.karma()
		var scen_done: int = int(wm.g.scen.get("m14", {}).get("done", 0))
		var fame0: float = float(pl.data.fame)
		ck("…state before saving: hunt on the trail (stage %d), %d consequences, %d towns know the hero" % [int(h.stage), cons_n, known_n], int(h.stage) == 6 and rid != "" and cons_n > 5 and known_n > 3)
		ck("…saved", SaveSys.save_game())
		var old_wm = wm
		await restart()
		var h2: Dictionary = wm.hunt.hunts().get(hid, {})
		ck("…after loading: World Mind is rebuilt", wm != null and wm != old_wm)
		ck("…consequences, karma, fame and scenario memory survive", wm.g.cons.size() == cons_n and absf(wm.karma() - karma0) < 0.01 and int(wm.g.scen.get("m14", {}).get("done", 0)) == scen_done and absf(float(pl.data.fame) - fame0) < 0.01)
		ck("…what towns know of the hero survives (the world's memory)", wm.loc.known_s.size() == known_n, "%d / %d" % [wm.loc.known_s.size(), known_n])
		ck("…the hunt keeps its stage and its one hunter record", not h2.is_empty() and int(h2.stage) == 6 and str(h2.rec) == rid and recs_of_hunt(hid) == 1)
		var q2: Dictionary = w.quests.by_id(qid)
		await wait(0.5)
		var L2: Dictionary = wm.cores.live.get(str(q2.get("wm_ev", "")), {})
		ck("…the prepared trial is back: in the journal and at its place in the world", not q2.is_empty() and str(L2.get("kind", "")) == "trial" and (L2.spot as Vector3).distance_to(spot0) < 3.0)
		# the hunter catches up again — exactly one body
		var W7 := wild_point(320.0, pl.global_position)
		put(W7)
		clear_hostiles(W7, 120.0)
		await wait(0.8)
		var p: Vector3 = pl.global_position
		h2.pos = [p.x + 250.0, p.z]
		h2.stage = 7
		var t := 0.0
		while int(h2.stage) == 7 and t < 8.0:
			calm()
			wm.hunt._try_intercept(h2)
			await wait(0.25)
			t += 0.25
		ck("…the hunter intercepts: one body", int(h2.stage) == 8 and hunter_bodies(hid) == 1)
		ck("…saved during the encounter", SaveSys.save_game())
		await restart()
		var h3: Dictionary = wm.hunt.hunts().get(hid, {})
		var st_load: int = int(h3.get("stage", -1))
		var bodies_load: int = hunter_bodies(hid)
		await wait(2.5)
		# right after loading the hunter is back on the road (stage 7, no body); a moment later he may legitimately
		# intercept again — but never as a second body or a second record
		ck("…loaded mid-encounter: the hunter withdrew and will intercept again — no duplicate body or record", not h3.is_empty() and st_load == 7 and bodies_load == 0
			and int(h3.stage) in [7, 8] and hunter_bodies(hid) <= 1 and recs_of_hunt(hid) == 1, "load: stage %d bodies %d → stage %d bodies %d recs %d" % [st_load, bodies_load, int(h3.get("stage", -1)), hunter_bodies(hid), recs_of_hunt(hid)])
		var W8 := wild_point(320.0, pl.global_position)
		put(W8)
		clear_hostiles(W8, 120.0)
		await wait(0.8)
		var p2: Vector3 = pl.global_position
		h3.pos = [p2.x + 250.0, p2.z]
		t = 0.0
		while int(h3.stage) == 7 and t < 8.0:
			calm()
			wm.hunt._try_intercept(h3)
			await wait(0.25)
			t += 0.25
		wm.hunt.materialize(h3)
		await wait(0.3)
		ck("…he comes back once, and only once", int(h3.stage) == 8 and hunter_bodies(hid) == 1 and recs_of_hunt(hid) == 1)
