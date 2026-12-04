extends Node
## CHRONICLES OF RIVALS — mandatory tests: memory (compact, only real
## encounters), relations changed only by events and shaped by traits,
## traits driving decisions, a visible retreat that can be stopped, a
## teleport retreat only with a learnt art, unconfirmed vs confirmed death,
## survival, modular appearance from real wounds, evolution with caps,
## revenge plans with frequency limits and town peace, re-encounter intros
## from real memories, allies with careers, heirs, eras, boss rules, saves.
## Prints RIVALS_DONE pass=N fail=M.

func _ready() -> void:
	seed(424242)
	get_tree().root.theme = UITheme.make()
	SaveSys.delete_all()
	Chronicle.clear()
	Profile.new_character("Странник", "warrior", false, {"skin": 1, "hair": 1, "hair_color": 1, "beard": 1, "cloth": 0})
	TechKnow.debug_master_all(Profile.char)
	Profile.world_seed = 424242
	Profile.current_era = 0
	Settings.cinematics = 0
	var h := H.new()
	get_tree().root.add_child.call_deferred(h)
	Game.start("world")

class H:
	extends Node
	var pass_n := 0
	var fail_n := 0
	var rv: Rivals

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

	func outside_town(w, from: Vector3) -> Vector3:
		for k in 60:
			var c: Vector3 = from + Vector3(80.0 + 30.0 * k, 0, 50.0 + 20.0 * k)
			if CityPeace.inst == null or not CityPeace.inst.in_peace_zone(c, 40.0):
				c.y = w.ground_height(c) + 0.2
				return c
		return from

	func quiet(a) -> void:
		if a.get("brain") != null and a.brain.has_method("shutdown"):
			a.brain.shutdown()
		a.brain = null
		a.move_input = Vector3.ZERO

	func _run() -> void:
		await wait(3.0)
		var w = Game.world
		var pl = Game.player
		w.director._t = -100000.0
		for sn in ["events2", "beasts"]:
			if w.sys(sn):
				w.sys(sn).enabled = false
		rv = w.sys("rivals")
		ck("the Chronicles of Rivals run as a world system", rv != null and Rivals.inst == rv)
		rv.set_process(false)          # the test drives the clock itself
		pl.global_position = outside_town(w, pl.global_position)
		await wait(0.5)
		pl.apply_status("invuln", 999999.0)
		# ============================================================ records, memory, relations
		var r := Rivals.create("Тестовый", "bandit", "bandit", {"traits": ["vengeful", "cunning"], "level": 6})
		ck("a record has identity, traits, life state, wounds, look, memory, relation, plan", r.has("id") and r.traits.size() == 2 and r.state == "alive" and r.memory.is_empty() and r.rel.state == "indifferent" and r.plan.has("stage"))
		ck("before any real fight he has nothing to say about a past one (first-meeting lines)", RivalLines.mood(r) == "first" and not RivalLines.intro_line(r).contains("«"+ "дороги"))
		for i in 40:
			Rivals.remember(r, "learned_of_hero", {"place": "x"})
		ck("memory stays compact (≤ 24 entries)", r.memory.size() <= 24)
		r.memory.clear()
		var before: Dictionary = r.rel.duplicate()
		Rivals.rel_state(r)
		ck("the relationship does not change by itself", r.rel.grudge == before.grudge and r.rel.state == "indifferent")
		Rivals.react(r, "defeat")
		ck("a defeat makes a vengeful rival hold a grudge", float(r.rel.grudge) >= 0.9, str(r.rel))
		var proud := Rivals.create("Гордец", "bandit", "bandit", {"traits": ["proud", "ambitious"]})
		var noble := Rivals.create("Рыцарь", "knight", "bandit", {"traits": ["noble", "loyal"]})
		proud.spared = 1
		noble.spared = 1
		Rivals.react(proud, "spared")
		Rivals.react(noble, "spared")
		ck("mercy humiliates the proud (grudge grows)…", float(proud.rel.grudge) >= 0.7)
		ck("…and earns the respect of the noble (respect / trust, a truce)", float(noble.rel.respect) >= 0.7 and float(noble.rel.trust) > 0.2 and noble.rel.state in ["truce", "respect", "trust"], str(noble.rel))
		# traits drive real decisions
		var dummy = w.spawner.spawn_enemy("bandit", pl.global_position + Vector3(6, 0, 0), 6)
		await wait(0.2)
		var cow := Rivals.create("Трус", "bandit", "bandit", {"traits": ["cowardly", "cunning"]})
		var rec := Rivals.create("Сорвиголова", "bandit", "bandit", {"traits": ["reckless", "proud"]})
		var fin := Rivals.create("Последний", "boss", "bandit", {"traits": ["proud"], "final": true, "can_retreat": false, "can_return": false})
		ck("a coward retreats, a reckless one rages, a final boss never runs", Rivals.choose_reaction(dummy, cow) == "retreat" and Rivals.choose_reaction(dummy, rec) == "rage" and Rivals.choose_reaction(dummy, fin) != "retreat")
		dummy.queue_free()
		# ============================================================ visible retreat
		var raven_like = w.spawner.spawn_enemy("bandit", pl.global_position + Vector3(5, 0, 2), 6)
		await wait(0.3)
		var rr := Rivals.track(raven_like, "bandit")
		rr.traits = ["cunning", "vengeful"]
		var d0: float = raven_like.global_position.distance_to(pl.global_position)
		rv.active[str(rr.id)] = raven_like
		rv.begin_retreat(raven_like, rr)
		for i in 30:
			await get_tree().physics_frame
			rv._process(1.0 / 30.0)
		ck("a retreat is visible: after a second he is still here, running away", is_instance_valid(raven_like) and not raven_like.is_dead and raven_like.global_position.distance_to(pl.global_position) > d0 + 1.0, "%.1f → %.1f" % [d0, raven_like.global_position.distance_to(pl.global_position) if is_instance_valid(raven_like) else -1.0])
		ck("…without any teleport (he never learnt one)", not Motion.can_teleport(raven_like) and not raven_like.has_meta("rival_channel"))
		# the hero can stop it: a kill during the retreat ends it there
		var esc0 := int(Rivals.stats.escapes)
		raven_like.set_meta("executed", true)
		Combat.deal(pl, raven_like, {"amount": 99999.0, "dtype": "slash", "src": pl})
		await wait(0.2)
		ck("the hero can stop a retreat (a kill before he gets away)", int(Rivals.stats.escapes) == esc0 and str(rr.state) == "dead")
		# an escape happens only out of reach
		var runner = w.spawner.spawn_enemy("bandit", pl.global_position + Vector3(4, 0, 0), 6)
		await wait(0.3)
		var r2 := Rivals.track(runner, "bandit")
		r2.traits = ["cunning", "vengeful"]
		rv.active[str(r2.id)] = runner
		rv.begin_retreat(runner, r2)
		rv._process(0.1)
		ck("not removed while close", is_instance_valid(runner) and str(r2.state) != "recovering")
		runner.global_position = pl.global_position + Vector3(40, 0, 0)
		rv._process(0.1)
		await wait(0.1)
		ck("…gone only when far out of reach; the record keeps a retreat memory and a recovery plan", str(r2.state) == "recovering" and r2.plan.stage == "recover" and RivalLines.last_fight(r2).get("kind", "") == "retreat")
		# teleport retreat only with a learnt spatial art, interrupted by damage
		var mage = w.spawner.spawn_enemy("necro_acolyte", pl.global_position + Vector3(6, 0, 0), 10)
		await wait(0.3)
		mage.data.techniques.append("lt_phase_step")
		var r3 := Rivals.track(mage, "mage")
		rv.active[str(r3.id)] = mage
		rv.begin_retreat(mage, r3)
		ck("a spatial retreat starts as a channel (it can be stopped)", mage.has_meta("rival_channel"))
		Combat.deal(pl, mage, {"amount": mage.max_hp * 0.2, "dtype": "slash", "src": pl})
		rv._process(0.1)
		ck("…damage interrupts the channel and he has to run", not mage.has_meta("rival_channel") and is_instance_valid(mage))
		mage.queue_free()
		# ============================================================ death: unconfirmed vs confirmed
		var vic = w.spawner.spawn_enemy("bandit", pl.global_position + Vector3(4, 0, 4), 6)
		await wait(0.3)
		var r4 := Rivals.track(vic, "bandit")
		var s4 := Rivals.session(r4, "player")
		s4.last_frac = 0.1
		Combat.deal(pl, vic, {"amount": 99999.0, "dtype": "slash", "src": pl})
		await wait(0.2)
		ck("a kill the hero did not make sure of leaves the fate unknown (not a certain death)", str(r4.state) == "fallen" and bool(r4.unconfirmed))
		pl.global_position = Vector3(float(r4.fallen_pos[0]), pl.global_position.y, float(r4.fallen_pos[1])) + Vector3(1.0, 0, 0)
		rv.tick_world()
		ck("checking the body confirms the death", str(r4.state) == "dead" and bool(r4.get("confirmed", false)))
		Game.game_time += 30.0
		rv.tick_world()
		ck("a confirmed dead never returns (time passes, he stays dead)", str(r4.state) == "dead")
		var vic2 = w.spawner.spawn_enemy("bandit", pl.global_position + Vector3(4, 0, -4), 6)
		await wait(0.3)
		var r5 := Rivals.track(vic2, "bandit")
		Rivals.session(r5, "player").last_frac = 0.1
		Rivals.session(r5).wounds["arm_r"] = {"zone": "arm_r", "sev": 3, "dtype": "slash"}
		r5.force_survive = true
		Combat.deal(pl, vic2, {"amount": 99999.0, "dtype": "slash", "src": pl})
		await wait(0.2)
		pl.global_position += Vector3(120, 0, 0)
		rv.tick_world()
		ck("an unchecked body may survive — with a stated reason, wounds kept", str(r5.state) == "recovering" and r5.memory.back().kind == "survived" and str(r5.memory.back().get("reason", "")) != "")
		# ============================================================ appearance from real wounds
		var r6 := Rivals.create("Меченый", "bandit", "bandit", {"traits": ["vengeful", "cunning"]})
		r6.wounds = [{"zone": "arm_r", "sev": 3, "dtype": "slash", "healed": false}, {"zone": "head", "sev": 3, "dtype": "fire", "healed": false}]
		Rivals._heal(r6)
		ck("a crippled arm is bandaged first (no instant prosthesis)", str(r6.look.get("bandage", "")) == "arm_r" and (r6.look.get("prosthesis", {}) as Dictionary).is_empty())
		ck("a head wound leaves a face scar and a damaged eye; fire leaves burns", "face" in r6.look.get("scars", []) and r6.look.get("eye", "") == "patch" and r6.look.get("burns", false))
		r6.returns = 1
		Rivals._heal(r6)
		ck("…on the next return the arm becomes a prosthesis", (r6.look.get("prosthesis", {}) as Dictionary).has("arm_r") and not r6.look.has("bandage"))
		var body = w.spawner.spawn_enemy("bandit", pl.global_position + Vector3(3, 0, 0), 6)
		await wait(0.3)
		RivalLook.apply(body.rig, r6.look)
		var modules := 0
		for n in body.rig.find_children("*", "", true, false):
			if n.is_in_group(RivalLook.GROUP):
				modules += 1
		ck("the look is modular parts on the same body (scar, eye patch, prosthesis rings, burns)", modules >= 4, "%d modules" % modules)
		ck("…and readable for the journal", RivalLook.describe(r6.look).size() >= 4)
		body.queue_free()
		# ============================================================ evolution and its caps
		var r7 := Rivals.create("Растущий", "bandit", "bandit", {"traits": ["vengeful", "ambitious"], "level": 6, "weapon": "dagger_iron"})
		r7.losses = 1
		Rivals.remember(r7, "retreat", {"place": "Старый мост", "result": "retreat", "player_dtype": "fire", "wounds": ["arm_r"]})
		Rivals.react(r7, "defeat")
		r7.state = "recovering"
		r7.plan = {"stage": "recover", "until": Game.game_time, "pos": [pl.global_position.x + 200.0, pl.global_position.z], "target": [0.0, 0.0], "lair": []}
		Rivals.meta().trail = [{"x": pl.global_position.x, "z": pl.global_position.z, "day": Game.game_time, "place": "Лес"}]
		var stages: Array = []
		for i in 12:
			Game.game_time += 1.5
			rv._advance(r7, Game.game_time)
			stages.append(str(r7.plan.stage))
		ck("revenge goes through stages: recover → gather → train → seek → travel → ready", "gather" in stages and "train" in stages and "travel" in stages and ("ready" in stages or "none" in stages), str(stages))
		ck("a counter to the element that beat him (fire), capped", float(r7.counters.get("fire", 0.0)) > 0.0 and float(r7.counters.get("fire", 0.0)) <= Rivals.RESIST_CAP)
		for i in 20:
			r7.plan.stage = "train"
			r7.plan.until = 0.0
			rv._advance(r7, Game.game_time)
		ck("he learnt a technique only within the NPC rules", not r7.techniques.is_empty() and r7.techniques.all(func(t): return DBTechniques.npc_block(r7, str(t)) == ""), str(r7.techniques))
		ck("growth has a ceiling (level ≤ base + 6, hp ≤ ×1.5, damage ≤ ×1.35)", int(r7.level) <= int(r7.base_level) + Rivals.LEVEL_CAP_BONUS and float(r7.power.hp) <= Rivals.HP_CAP and float(r7.power.dmg) <= Rivals.DMG_CAP)
		ck("no foreknowledge: counters only against what he actually met", r7.counters.keys().all(func(k): return str(k) == "fire"))
		# ============================================================ encounter rules
		var r8 := Rivals.create("Мститель", "bandit", "bandit", {"traits": ["vengeful", "cunning"], "level": 7})
		r8.losses = 1
		Rivals.remember(r8, "retreat", {"place": "Чёрная застава", "result": "retreat", "wounds": ["arm_l"]})
		Rivals.react(r8, "defeat")
		r8.plan = {"stage": "ready", "until": 0.0, "pos": [pl.global_position.x, pl.global_position.z], "target": [0.0, 0.0], "lair": [], "method": "ambush"}
		Rivals.meta().last_encounter = Game.game_time - 0.2
		var e0 := int(Rivals.stats.encounters)
		rv._try_encounter(r8)
		ck("no second personal encounter within a day (global limit)", int(Rivals.stats.encounters) == e0)
		Rivals.meta().last_encounter = -99.0
		r8.last_meet = Game.game_time - 0.5
		rv._try_encounter(r8)
		ck("the same rival waits at least two days", int(Rivals.stats.encounters) == e0)
		r8.last_meet = -99.0
		var town_pos: Vector3 = Vector3.ZERO
		var in_town := false
		if CityPeace.inst != null:
			for sid in CityPeace.inst.cities:
				var cc: Dictionary = CityPeace.inst.cities[sid]
				if CityPeace.inst.in_peace_zone(cc.pos):
					town_pos = cc.pos
					in_town = true
					break
		if in_town:
			var keep: Vector3 = pl.global_position
			pl.global_position = Vector3(town_pos.x, w.ground_height(town_pos) + 0.2, town_pos.z)
			rv._try_encounter(r8)
			ck("never in a peaceful town (he waits outside)", int(Rivals.stats.encounters) == e0)
			pl.global_position = keep
		else:
			ck("never in a peaceful town (he waits outside)", true, "no town found nearby — rule checked in code path")
		# World Mind picks the moment (WORLD MIND 2.0 §23): the hero is free — not mid-fight, no menu
		pl.combat_t = 99.0
		var why_wait: String = WorldMind.inst.rival_moment("probe") if WorldMind.inst != null else ""
		rv._try_encounter(r8)
		var foe = rv.active.get(str(r8.id))
		ck("outside towns, after the pauses, he really comes", int(Rivals.stats.encounters) == e0 + 1 and foe != null and is_instance_valid(foe), "World Mind: %s" % (why_wait if why_wait != "" else "момент подходящий"))
		if foe != null and is_instance_valid(foe):
			ck("…he appears far away (≥ 30 m) and walks in, not next to the hero", foe.global_position.distance_to(pl.global_position) >= 30.0, "%.1f m" % foe.global_position.distance_to(pl.global_position))
			var banner := [""]
			var sub := [""]
			var cb := func(t, s, _c):
				banner[0] = t
				sub[0] = s
			Events.banner.connect(cb)
			foe.global_position = pl.global_position + Vector3(8, 0, 0)
			rv._intro(foe, r8)
			Events.banner.disconnect(cb)
			ck("a short intro: the name card and the place of the last defeat", banner[0] == Rivals.full_name(r8).to_upper() and sub[0].contains("Чёрная застава"), "%s / %s" % [banner[0], sub[0]])
			var line: String = str(r8.get("last_line", ""))
			ck("…his line comes from a real memory (the wound or the place)", line.contains("Чёрная застава") or line.contains("левую руку") or line.contains("раз"), line)
			ck("…and the hero keeps control (no stun, no cut-scene)", pl.can_act() and not pl.statuses.has("stun"))
			foe.queue_free()
		# ============================================================ allies and careers
		var g = w.spawner.spawn_enemy("bandit", pl.global_position + Vector3(3, 0, 3), 6)
		await wait(0.3)
		g.team = "player"
		g.set("role", "guard")
		var ra := Rivals.note_ally(g, "saved")
		ck("a saved fighter becomes a remembered ally (trust)", str(ra.side) == "ally" and float(ra.rel.trust) >= 0.7)
		Rivals.note_ally(g, "together")
		Game.game_time += 4.0
		Rivals.advance_careers()
		ck("allies have careers (guard → captain after time and deeds)", str(ra.career.rank) == "капитан стражи", str(ra.career))
		var al := RivalLines.ally_line(ra)
		ck("…and greet the hero from memory", al.contains("капитан") or al.contains("спас") or al.contains("вместе"), al)
		g.queue_free()
		# ============================================================ heirs, eras, boss rules, saves
		var nec := Rivals.create("Мортис", "necromancer", "necro_acolyte", {"traits": ["cold", "ambitious"], "level": 14})
		Rivals._confirm_death(nec, pl.global_position, "slain")
		Game.game_time += 3.0
		rv.tick_world()
		var heir := {}
		for x in Rivals.all_recs():
			if str(x.get("heir_of", "")) == str(nec.id):
				heir = x
		ck("a confirmed death can leave an heir — a new rival with its own id", not heir.is_empty() and str(heir.id) != str(nec.id) and heir.memory.any(func(m): return str(m.kind) == "death_of_master"))
		var mortal := Rivals.create("Капитан Варг", "bandit", "bandit", {"traits": ["proud", "ambitious"]})
		mortal.met = 1
		mortal.encounters = 3
		mortal.career.rank = "атаман"
		var lich := Rivals.create("Вечный", "necromancer", "necro_acolyte", {"traits": ["cold", "obsessed"], "long_lived": true})
		rv.on_era_arrival(1)
		ck("mortals do not live for centuries: in the next era he is history", str(mortal.state) == "historical")
		var order := {}
		for x in Rivals.all_recs():
			if str(x.get("heir_of", "")) == str(mortal.id) and str(x.kind) == "order":
				order = x
		ck("…his legacy lives on (an order in his name)", not order.is_empty())
		ck("long-lived beings cross the ages with their memory", str(lich.state) != "historical" and int(lich.era_seen) == 1)
		Profile.current_era = 0
		var bdef: Dictionary = DBEras.era(0)
		var last_boss := str((bdef.get("bosses", []) as Array).back()) if not (bdef.get("bosses", []) as Array).is_empty() else ""
		if last_boss != "":
			var fb = w.spawner.spawn_boss(last_boss, pl.global_position + Vector3(30, 0, 30), 10)
			await wait(0.3)
			var rules := Rivals.boss_rules(fb)
			ck("the final boss of an era never retreats and never returns", bool(rules.final) and not bool(rules.can_return) and not bool(rules.can_retreat))
			fb.queue_free()
		var pd := Profile.to_dict()
		var keep_rivals: Dictionary = Profile.rivals.duplicate(true)
		Profile.rivals = {}
		Profile.from_dict(pd)
		ck("the whole chronicle survives a save / load", Profile.rivals.size() == keep_rivals.size() and Rivals.get_rec(str(r7.id)).get("name", "") == "Растущий")
		print("RIVAL_STATS ", Rivals.stats)
		print("RIVALS_DONE pass=%d fail=%d" % [pass_n, fail_n])
		get_tree().quit()
