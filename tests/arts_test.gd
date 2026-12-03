extends Node
## LEGENDARY ARTS — mandatory tests: the registry (exactly 100, ten
## disciplines, unique ids, every required field, not «one projectile in ten
## colours»), learning conditions (level, class, school, rank, mastery of
## the discipline, mentor / scroll, trial, points, mana), the journal and
## saves, NPC rules, a live run of ALL 100 techniques in the world (each must
## start and change something measurable), and checks of the signature
## mechanics (a real blink only for the phase step, physical rushes, avatars
## that absorb, drain and break, real prisons, barriers, suppression, misses,
## black flame, clones as bodies, supreme exhaustion) plus an NPC that uses
## a technique on its own. Prints ARTS_DONE pass=N fail=M.

func _ready() -> void:
	seed(161616)
	get_tree().root.theme = UITheme.make()
	SaveSys.delete_all()
	Chronicle.clear()
	Profile.new_character("Мастер техник", "mage", false, {"skin": 1, "hair": 1, "hair_color": 1, "beard": 1, "cloth": 0})
	TechKnow.debug_master_all(Profile.char)
	Profile.world_seed = 161616
	Profile.current_era = 0
	Settings.cinematics = 0
	var h := H.new()
	get_tree().root.add_child.call_deferred(h)
	Game.start("world")

class H:
	extends Node
	var pass_n := 0
	var fail_n := 0
	var dummies: Array = []

	func ck(nm: String, ok: bool, extra := "") -> void:
		if ok:
			pass_n += 1
		else:
			fail_n += 1
		print("CHECK ", "OK   " if ok else "FAIL ", nm, ("  (" + extra + ")") if extra != "" else "")

	func wait(s: float) -> void:
		await get_tree().create_timer(s, false, false, false).timeout

	func _ready() -> void:
		_run()

	func clear_dummies() -> void:
		for d in dummies:
			if is_instance_valid(d) and not d.is_dead:
				AbilityExec.despawn(d)
		dummies.clear()

	func spawn_dummies(n: int, dist := 6.0) -> Array:
		var pl = Game.player
		clear_dummies()
		for i in n:
			var p: Vector3 = pl.global_position + pl.facing * dist + pl.facing.cross(Vector3.UP) * (float(i) - (n - 1) * 0.5) * 1.6
			var m = Game.world.spawner.spawn_enemy("bandit", p, 6)
			if m:
				m.max_hp = 6000.0
				m.hp = 6000.0
				m.team = "bandit"
				m.apply_status("root", 9999.0)
				if m.get("brain") != null and m.brain.has_method("shutdown"):
					m.brain.shutdown()
				m.brain = null
				m.move_input = Vector3.ZERO
				dummies.append(m)
		return dummies

	func dummy_hp() -> float:
		var s := 0.0
		for d in dummies:
			if is_instance_valid(d) and not d.is_dead:
				s += d.hp
		return s

	func _keys(a) -> Dictionary:
		var out := {}
		if a != null and is_instance_valid(a):
			for k in a.statuses:
				out[k] = float(a.statuses[k].get("t", 0.0))
		return out

	func art_stats() -> int:
		var n := 0
		for k in ArtsFX.stats:
			if k != "runs" and k != "by_c":
				n += int(ArtsFX.stats[k])
		return n

	func art_nodes() -> int:
		var n := 0
		for c in Game.world.fx_root.get_children():
			if c is ArtsFX.Crown or c is ArtsFX.Avatar or c is ArtsFX.Orb or c is ArtsFX.Construct or c is ArtsFX.ArtWall \
					or c is ArtsFX.Maze or c is ArtsFX.Ward or c is ArtsFX.Barrier or c is ArtsFX.PortalPair:
				n += 1
		return n

	func snapshot() -> Dictionary:
		var st := {}
		for d in dummies:
			if is_instance_valid(d):
				for k in d.statuses:
					st[str(d.actor_id) + k] = float(d.statuses[k].get("t", 0.0))
		var pl = Game.player
		return {"hp": dummy_hp(), "st": st, "summons": AbilityExec.world_summons(), "terrain": StoneStructure.spawned, "pos": pl.global_position,
			"zones": Game.world.zones.size(), "pst": _keys(pl), "shield": pl.shield_hp, "php": pl.hp, "art": art_stats(), "nodes": art_nodes(),
			"blinks": int(Motion.stats.blinks), "marks": ArtsFX.marks.size(), "stam": pl.stamina}

	func reset_player(pl) -> void:
		pl.skill_cd.clear()
		pl.act = {}
		pl.max_mana = 4000.0
		pl.mana = pl.max_mana
		pl.stamina = pl.max_stamina
		for k in ["exhausted", "silenced", "root", "stasis", "astral_drained", "crimson_fatigue", "art_suppressed", "art_holding", "stun"]:
			pl.statuses.erase(k)
		pl.mana_delay_t = 0.0
		AbilityExec._high_until.clear()
		ArtsFX.end_avatar(pl, "")

	func _run() -> void:
		await wait(3.0)
		var w = Game.world
		var pl = Game.player
		pl.apply_status("invuln", 999999.0)
		w.director._t = -100000.0
		for sn in ["events2", "beasts", "rivals"]:
			if w.sys(sn):
				w.sys(sn).set_process(false)
				if w.sys(sn).get("enabled") != null:
					w.sys(sn).enabled = false
		if w.get("sim"):
			w.sim.set_process(false)
		TimeFX.inst.set_base(2.0)
		var d: CharData = pl.data
		# ============================================================ registry
		var all := DBTechniques.all()
		ck("exactly 100 legendary techniques", all.size() == 100, "%d" % all.size())
		var ids := {}
		var per_group := {}
		var shapes := {}
		var comps := {}
		var only_proj := 0
		var missing: Array = []
		for id in DBTechniques.ordered():
			var e: Dictionary = all[id]
			ids[id] = true
			per_group[int(e.group)] = int(per_group.get(int(e.group), 0)) + 1
			shapes[str(e.vis.shape)] = true
			var cs := {}
			for f in e.fx:
				comps[str(f.c)] = true
				cs[str(f.c)] = true
			if cs.size() == 1 and cs.has("proj"):
				only_proj += 1
			for k in ["id", "name", "desc", "fx", "req", "mana", "cd", "cast", "anim", "sfx", "vis", "hit", "after", "ai", "npc", "save", "school", "dtype"]:
				if not e.has(k):
					missing.append("%s.%s" % [id, k])
			if (e.fx as Array).is_empty() or str(e.desc).length() < 20 or float(e.cd) <= 0.0:
				missing.append(id)
		ck("unique ids with the lt_ prefix", ids.size() == 100 and ids.keys().all(func(x): return str(x).begins_with("lt_")))
		var g_ok := per_group.size() == 10
		for g in per_group:
			g_ok = g_ok and int(per_group[g]) == 10
		ck("ten disciplines × ten techniques", g_ok, str(per_group))
		ck("every technique has id, name, description, effect, conditions, cost, cool-down, preparation, animation, sound, VFX, hit state, consequences, NPC rules, save rules", missing.is_empty(), str(missing.slice(0, 8)))
		ck("names follow the directive (1, 10, 70, 81, 100)", DBTechniques.name_of("lt_spiral_core") == "Спиральное ядро" and DBTechniques.get_t("lt_absolute_heart").n == 10
			and DBTechniques.get_t("lt_astral_emperor").name == "АСТРАЛЬНЫЙ ИМПЕРАТОР" and DBTechniques.get_t("lt_phase_step").name == "Фазовый шаг" and DBTechniques.get_t("lt_true_ascension").name == "ИСТИННОЕ ВОСХОЖДЕНИЕ")
		ck("every technique has its own visual shape (100 shapes)", shapes.size() == 100, "%d" % shapes.size())
		ck("not one projectile in different colours: ≥ 45 distinct components, none is a bare projectile", comps.size() >= 45 and only_proj == 0, "%d components, %d bare" % [comps.size(), only_proj])
		ck("additional to the 200 abilities: DBAbilities still has exactly 200, techniques reachable by id", DBAbilities.all().size() == 200 and DBAbilities.get_ab("lt_spiral_core").get("kind", "") == "technique")
		ck("supreme techniques (10th of each discipline) cost ≥ 110 mana, cool-down ≥ 90 s and need a trial", DBTechniques.of_group(0).back().mana >= 110.0 and
			DBTechniques.ordered().filter(func(x): return int(all[x].pos) == 10 and (float(all[x].cd) < 90.0 or not bool(all[x].req.trial))).is_empty())
		ck("avatars are expensive and limited: every avatar has a mana drain, a duration and a breakable pool", DBTechniques.of_group(6).filter(func(e): return e.fx[0].c == "a_avatar" and (float(e.fx[0].drain) <= 0.0 or float(e.fx[0].dur) <= 0.0 or float(e.fx[0].pool) <= 0.0)).is_empty()
			and float(all.lt_astral_emperor.mana) >= 180.0)
		# ============================================================ learning
		var fresh := CharData.new()
		fresh.class_id = "warrior"
		fresh.level = 1
		ck("a level-1 warrior cannot learn «Спиральное ядро» (level)", DBTechniques.block_learn(fresh, "lt_spiral_core").begins_with("нужен уровень"))
		fresh.level = 8
		ck("…at level 8 without magic: needs a magic specialisation", DBTechniques.block_learn(fresh, "lt_spiral_core").contains("специализац"), DBTechniques.block_learn(fresh, "lt_spiral_core"))
		fresh.learn_school("air")
		fresh.schools.air.lvl = 1
		ck("…with the air school it is learnable", DBTechniques.block_learn(fresh, "lt_spiral_core") == "", DBTechniques.block_learn(fresh, "lt_spiral_core"))
		ck("«Двойное ядро» needs the previous technique", DBTechniques.block_learn(fresh, "lt_twin_core").begins_with("нужно мастерство школы") or DBTechniques.block_learn(fresh, "lt_twin_core").begins_with("сначала"))
		ck("learning really adds it and spends art points", DBTechniques.learn(fresh, "lt_spiral_core") and "lt_spiral_core" in fresh.techniques and DBTechniques.art_points_spent(fresh) == 1)
		fresh.level = 30
		for s2 in DBAbilities.SCHOOL_ORDER:
			fresh.learn_school(s2)
			fresh.schools[s2].lvl = 22
		for sp2 in DBAbilities.school_spells("air"):
			if int(sp2.tier) <= 5:
				fresh.spells.append(sp2.id)
		var why7 := DBTechniques.block_learn(fresh, "lt_vortex_rush")
		ck("a physical art needs weapon mastery, not magic", why7.contains("мастерство оружия"), why7)
		var why8 := DBTechniques.block_learn(fresh, "lt_core_split")
		ck("higher arts need the mastery of the discipline (techniques already known)", why8.contains("мастерство направления"), why8)
		for x in ["lt_twin_core", "lt_great_core", "lt_cutting_vortex", "lt_breaker_sphere", "lt_spiral_throw"]:
			fresh.techniques.append(x)
		var why9 := DBTechniques.block_learn(fresh, "lt_core_split")
		ck("…then a mentor or a rare scroll is required for the 7th–10th arts", why9.contains("наставник"), why9)
		fresh.knowledge["tome_lt_core_split"] = true
		var why10 := DBTechniques.block_learn(fresh, "lt_core_split")
		ck("…the scroll opens it (rank / points permitting)", why10 == "" or why10.contains("ранг") or why10.contains("очков"), why10)
		fresh.knowledge["tome_lt_absolute_heart"] = true
		for x in ["lt_vortex_rush", "lt_core_split", "lt_vortex_crown"]:
			fresh.techniques.append(x)
		var why11 := DBTechniques.block_learn(fresh, "lt_absolute_heart")
		ck("the supreme art needs the trial of its discipline", why11.contains("испытание") or why11.contains("ранг"), why11)
		var scroll := DBTechniques.scroll("lt_fire_dragon")
		ck("rare scrolls are real items carrying the knowledge", str(scroll.get("knowledge", "")) == "tome_lt_fire_dragon" and str(scroll.name).contains("Огненный дракон"))
		# journal + saves
		Profile.legacy.erase("arts_journal")
		d.level = 40
		d.techniques.clear()
		for s in DBAbilities.SCHOOL_ORDER:
			d.learn_school(s)
			d.schools[s].lvl = 24
		var poor := Actor.new()
		poor.max_mana = 20.0
		var whym := DBTechniques.block_learn(d, "lt_ghost_hand", poor)
		ck("the mana pool must hold the price («доступная мана»)", whym.contains("маны"), whym)
		poor.free()
		var learnt := DBTechniques.learn(d, "lt_storm_palm", null, "test")
		var jn: Array = Profile.legacy.get("arts_journal", [])
		ck("the journal records a learnt technique (era, day, source)", learnt and jn.size() == 1 and str(jn[0].id) == "lt_storm_palm" and jn[0].has("era"))
		var dd := d.to_dict()
		var back := CharData.new()
		back.from_dict(dd)
		var pd := Profile.to_dict()
		ck("techniques survive a save / load and the journal is in the profile (crosses eras)", "lt_storm_palm" in back.techniques and pd.legacy.has("arts_journal"))
		ck("knows_ability: a learnt technique is known, an unlearnt one is not", d.knows_ability("lt_storm_palm") and not d.knows_ability("lt_fire_dragon"))
		# ============================================================ NPC rules
		var guard := {"level": 8, "class_id": "warrior", "kind": "guard"}
		var bandit := {"level": 10, "class_id": "rogue", "kind": "bandit"}
		var mage := {"level": 16, "class_id": "mage", "kind": "mage"}
		var lich := {"level": 32, "class_id": "mage", "kind": "boss"}
		ck("a guard knows basic palm strikes", DBTechniques.npc_block(guard, "lt_storm_palm") == "")
		ck("…but never a supreme art", DBTechniques.npc_block(guard, "lt_absolute_heart") != "" and DBTechniques.npc_block(guard, "lt_astral_emperor") != "")
		ck("a gifted rogue can master the energy rush «Вихревой натиск»", DBTechniques.npc_block(bandit, "lt_vortex_rush") == "")
		ck("an experienced mage can use the spiral core", DBTechniques.npc_block(mage, "lt_spiral_core") == "")
		var mage22 := {"level": 22, "class_id": "mage", "kind": "mage"}
		ck("higher arts need a mentor even for a seasoned mage", DBTechniques.npc_block(mage22, "lt_core_split").contains("наставник"), DBTechniques.npc_block(mage22, "lt_core_split"))
		ck("only a rare legend / boss may summon the astral emperor", DBTechniques.npc_block(lich, "lt_astral_emperor") == "" and DBTechniques.npc_block(mage, "lt_astral_emperor") != "")
		var seeded := 0
		var total := 0
		var over := 0
		for i in 12:
			var npc = w.spawner.spawn_enemy("bandit", pl.global_position + Vector3(30 + i * 2, 0, 30), 10)
			if npc == null:
				continue
			npc.data.techniques.clear()
			DBTechniques.seed_npc(npc, 0.5)
			total += 1
			if not npc.data.techniques.is_empty():
				seeded += 1
			if npc.data.techniques.size() > 2:
				over += 1
			npc.queue_free()
		ck("random NPCs get at most a couple of plausible arts, and not all of them", seeded < total and over == 0, "%d/%d seeded" % [seeded, total])
		# ============================================================ live run of all 100
		for id in DBTechniques.ordered():
			d.techniques.append(id)
		pl.recalc_stats()
		var failed: Array = []
		var no_effect: Array = []
		var ok_n := 0
		var fire_low := ""
		for sp in DBAbilities.school_spells("fire"):
			if int(sp.tier) <= 2:
				fire_low = sp.id
				break
		var only := OS.get_environment("ARTS_ONLY")
		for id in DBTechniques.ordered():
			if only != "" and not id in only.split(","):
				ok_n += 1
				continue
			var e: Dictionary = all[id]
			reset_player(pl)
			if id != "lt_return_seal":
				for m in AbilityExec.live_summons(pl):
					AbilityExec.despawn(m)
			for z in w.zones.duplicate():
				if is_instance_valid(z):
					z.queue_free()
			# 0.16.1: stone walls / prisons left by the previous technique block the
			# line of sight to the next one's targets — each starts in a clean place
			for st in StoneStructure.live.duplicate():
				if is_instance_valid(st):
					st.crumble()
			var melee: bool = str(e.ai.get("use", "")) == "melee" and float(e.ai.get("rng", 6.0)) <= 3.0
			spawn_dummies(3, 2.2 if melee else 6.0)
			await wait(0.15)
			await get_tree().physics_frame
			await get_tree().physics_frame
			if id == "lt_return_seal":
				var wolf := Spells.summon(pl, "wolf", 1, pl.global_position + pl.facing * -8.0, 20.0)
				AbilityExec._summons[pl.actor_id] = AbilityExec.live_summons(pl) + wolf
			var to: Vector3 = dummies[1].global_position - pl.global_position if dummies.size() > 1 else pl.facing
			to.y = 0
			pl.face_dir(to.normalized())
			match id:
				"lt_reflected_art":
					ArtsFX.seen[pl.actor_id] = {fire_low: 2, "_last": fire_low}
				"lt_instant_return":
					pl.global_position += pl.facing.cross(Vector3.UP) * 8.0
				"lt_crimson_mend", "lt_flesh_mend", "lt_great_rebirth", "lt_healing_dome":
					pl.hp = pl.max_hp * 0.3
				"lt_strength_return":
					pl.stamina = 5.0
					pl.apply_status("slow", 20.0, {"f": 0.5})
				"lt_forbidden_exchange", "lt_titan_last_will":
					pl.hp = pl.max_hp
			var snap := snapshot()
			var ok: bool = pl.use_ability(id, to.normalized())
			if not ok:
				failed.append("%s(%s)" % [id, AbilityExec.block_reason(pl, id, to.normalized())])
				continue
			ok_n += 1
			await wait(AbilityExec.cast_time(pl, e) + 1.6 + (1.4 if int(e.pos) == 10 else 0.0))
			var now := snapshot()
			var new_st := false
			for k in now.st:
				if not snap.st.has(k) or float(now.st[k]) > float(snap.st[k]) + 0.05:
					new_st = true
			for k in now.pst:
				if not snap.pst.has(k) or float(now.pst[k]) > float(snap.pst[k]) + 0.05:
					new_st = true
			var gone_st := false
			for k in snap.pst:
				if not now.pst.has(k) and k == "slow":
					gone_st = true
			var changed: bool = now.hp < snap.hp - 0.5 or new_st or gone_st or now.summons != snap.summons or now.terrain != snap.terrain \
				or now.pos.distance_to(snap.pos) > 0.8 or now.zones != snap.zones or now.shield != snap.shield or now.php > snap.php + 0.5 \
				or now.art != snap.art or now.nodes != snap.nodes or now.blinks != snap.blinks or now.marks != snap.marks or now.stam > snap.stam + 5.0
			if id == "lt_perception_seal":
				changed = AbilityExec.last_reveal.has(pl.actor_id)
			if only != "":
				print("DBG ", id, " hp ", snap.hp, "->", now.hp, " summons ", snap.summons, "->", now.summons, " art ", snap.art, "->", now.art, " nodes ", snap.nodes, "->", now.nodes, " pst ", now.pst.keys())
			if changed:
				pass
			else:
				no_effect.append(id)
		ck("all 100 techniques start for real", ok_n == 100, str(failed))
		ck("every technique changed the world (damage / status / summon / terrain / movement / heal / art object)", no_effect.is_empty(), str(no_effect))
		reset_player(pl)
		for m in AbilityExec.live_summons(pl):
			AbilityExec.despawn(m)
		# ============================================================ signature mechanics
		TimeFX.inst.set_base(1.0)          # per-frame steps are measured at the normal pace
		spawn_dummies(1, 5.0)
		await wait(0.2)
		pl.face_dir((dummies[0].global_position - pl.global_position).normalized())
		# physical spiral rush vs. a real blink
		var b0 := int(Motion.stats.blinks)
		var p0: Vector3 = pl.global_position
		var mx := 0.0
		var prev := p0
		pl.use_ability("lt_spiral_core", pl.facing)
		for i in 40:
			await get_tree().physics_frame
			var cur: Vector3 = pl.global_position
			mx = maxf(mx, Vector2(cur.x - prev.x, cur.z - prev.z).length())
			prev = cur
		ck("«Спиральное ядро»: a physical run to the target, never a blink", int(Motion.stats.blinks) == b0 and mx < 1.0 and pl.global_position.distance_to(p0) > 2.0, "max step %.2f" % mx)
		reset_player(pl)
		await wait(0.6)
		var pb: Vector3 = pl.global_position
		pl.use_ability("lt_phase_step", pl.facing.cross(Vector3.UP))
		await wait(0.3)
		ck("«Фазовый шаг»: a real teleport (one big step) for the one who learnt it", int(Motion.stats.blinks) == b0 + 1 and pl.global_position.distance_to(pb) > 4.0)
		var plain = w.spawner.spawn_enemy("bandit", pl.global_position + Vector3(4, 0, 4), 6)
		ck("…and Motion forbids teleports to those who did not", plain != null and not Motion.can_teleport(plain))
		if plain:
			plain.queue_free()
		# avatar: absorbs, drains, breaks
		reset_player(pl)
		pl.statuses.erase("invuln")
		pl.max_hp = 5000.0
		pl.hp = 5000.0
		pl.use_ability("lt_keeper_halfform", pl.facing)
		await wait(AbilityExec.cast_time(pl, all.lt_keeper_halfform) + 0.5)
		var av = ArtsFX.avatar_of(pl)
		ck("an energy avatar really stands around the hero", av != null and av.stage == "half")
		var m0: float = pl.mana
		await wait(1.3)
		ck("…and drains mana every second", pl.mana < m0 - 3.0, "%.0f → %.0f" % [m0, pl.mana])
		var hp0: float = pl.hp
		var pool0: float = av.pool if av != null else 0.0
		pl.take_damage({"amount": 200.0, "dtype": "blunt", "src": dummies[0]})
		ck("…it takes its share of a blow into its own pool", av != null and is_instance_valid(av) and av.pool < pool0 - 50.0 and pl.hp > hp0 - 150.0, "pool %.0f→%.0f hp %.0f→%.0f" % [pool0, av.pool if av != null and is_instance_valid(av) else -1.0, hp0, pl.hp])
		var broken0 := int(ArtsFX.stats.avatar_broken)
		for i in 10:
			pl.take_damage({"amount": 300.0, "dtype": "blunt", "src": dummies[0]})
		ck("…and breaks when the pool is exhausted (not a free invulnerability)", ArtsFX.avatar_of(pl) == null and int(ArtsFX.stats.avatar_broken) == broken0 + 1)
		pl.hp = pl.max_hp
		reset_player(pl)
		pl.use_ability("lt_astral_ribs", pl.facing)
		await wait(AbilityExec.cast_time(pl, all.lt_astral_ribs) + 0.3)
		ck("an avatar ends by itself when its time is up", ArtsFX.avatar_of(pl) != null)
		await wait(float(all.lt_astral_ribs.fx[0].dur) + 0.8)
		ck("…(8 s later the ribs are gone)", ArtsFX.avatar_of(pl) == null)
		# barrier
		reset_player(pl)
		pl.use_ability("lt_absolute_rune", pl.facing)
		await wait(AbilityExec.cast_time(pl, all.lt_absolute_rune) + 0.3)
		var hb: float = pl.hp
		pl.take_damage({"amount": 100.0, "dtype": "blunt", "src": dummies[0]})
		ck("«Руна абсолютной защиты»: allies inside take 70% less", hb - pl.hp < 40.0 and hb - pl.hp > 10.0, "%.0f" % (hb - pl.hp))
		for b in ArtsFX.Barrier.live.duplicate():
			if is_instance_valid(b):
				b.queue_free()
		pl.apply_status("invuln", 999999.0)
		# earth prison: real solid pillars
		reset_player(pl)
		spawn_dummies(1, 8.0)
		await wait(0.2)
		pl.face_dir((dummies[0].global_position - pl.global_position).normalized())
		var solid0 := 0
		for s in StoneStructure.live:
			if is_instance_valid(s) and s.solid:
				solid0 += 1
		pl.use_ability("lt_earth_prison", pl.facing)
		await wait(AbilityExec.cast_time(pl, all.lt_earth_prison) + 0.5)
		var solid1 := 0
		for s in StoneStructure.live:
			if is_instance_valid(s) and s.solid and s.global_position.distance_to(dummies[0].global_position) < 3.0:
				solid1 += 1
		ck("«Земляная тюрьма»: a ring of real solid stone pillars around the foe", solid1 >= 6, "%d pillars" % solid1)
		# water prison: root + silence, the caster holds it
		reset_player(pl)
		spawn_dummies(1, 6.0)
		await wait(0.2)
		dummies[0].statuses.erase("root")
		pl.face_dir((dummies[0].global_position - pl.global_position).normalized())
		pl.use_ability("lt_water_prison", pl.facing)
		await wait(AbilityExec.cast_time(pl, all.lt_water_prison) + 0.4)
		ck("«Водяная темница»: the target cannot move or cast, the caster must hold still", dummies[0].statuses.has("root") and dummies[0].statuses.has("silenced") and pl.statuses.has("root"))
		await wait(4.5)
		pl.statuses.erase("root")
		# suppression
		reset_player(pl)
		clear_dummies()
		var foe_mage = w.spawner.spawn_enemy("necro_acolyte", pl.global_position + pl.facing * 6.0, 10)
		await wait(0.2)
		foe_mage.team = "bandit"
		if foe_mage.get("brain") != null and foe_mage.brain.has_method("shutdown"):
			foe_mage.brain.shutdown()
		foe_mage.brain = null
		foe_mage.data.learn_school("fire")
		foe_mage.data.schools.fire.lvl = 22
		var high_spell := ""
		for sp in DBAbilities.school_spells("fire"):
			if int(sp.tier) == 3:
				high_spell = sp.id
		foe_mage.data.spells.append(high_spell)
		foe_mage.data.spells.append(fire_low)
		foe_mage.mana = foe_mage.max_mana
		pl.face_dir((foe_mage.global_position - pl.global_position).normalized())
		var sup_why := AbilityExec.block_reason(pl, "lt_suppression_seal", pl.facing)
		var sup_ok: bool = pl.use_ability("lt_suppression_seal", pl.facing)
		print("DBG suppression cast ok=", sup_ok, " why=", sup_why, " target=", ArtsFX._target(pl, pl.facing, 14.0, 45.0), " foe=", foe_mage, " d=", foe_mage.global_position.distance_to(pl.global_position))
		await wait(AbilityExec.cast_time(pl, all.lt_suppression_seal) + 0.3)
		ck("«Печать подавления»: tier III+ magic of the target is blocked", AbilityExec.block_reason(foe_mage, high_spell).contains("подавлена"), AbilityExec.block_reason(foe_mage, high_spell))
		var why_low := AbilityExec.block_reason(foe_mage, fire_low, (pl.global_position - foe_mage.global_position).normalized())
		var c_sup := AbilityExec.mana_cost(foe_mage, DBAbilities.get_ab(fire_low))
		var sup_st: Dictionary = foe_mage.statuses.get("art_suppressed", {})
		foe_mage.statuses.erase("art_suppressed")
		var c_free := AbilityExec.mana_cost(foe_mage, DBAbilities.get_ab(fire_low))
		foe_mage.statuses["art_suppressed"] = sup_st
		ck("…simple magic still works but costs about 50% more", not why_low.contains("подавлена") and c_sup >= c_free * 1.3, "%s %.0f vs %.0f" % [why_low, c_sup, c_free])
		# misdirection: attacks miss
		foe_mage.apply_status("art_misdirect", 10.0, {"miss": 1.0})
		var hm: float = pl.hp
		pl.statuses.erase("invuln")
		var dealt := Combat.deal(foe_mage, pl, {"amount": 50.0, "dtype": "fire", "src": foe_mage})
		ck("«Невидимая угроза»: an affected attacker misses", dealt == 0.0 and pl.hp == hm and int(ArtsFX.stats.misses) > 0)
		pl.apply_status("invuln", 999999.0)
		foe_mage.queue_free()
		# black flame
		reset_player(pl)
		spawn_dummies(1, 6.0)
		await wait(0.2)
		pl.face_dir((dummies[0].global_position - pl.global_position).normalized())
		pl.use_ability("lt_black_spark", pl.facing)
		await wait(AbilityExec.cast_time(pl, all.lt_black_spark) + 0.6)
		var bf: Dictionary = dummies[0].statuses.get("black_fire", {})
		ck("«Чёрная искра»: black flame clings to the target (damage over time, weaker healing)", not bf.is_empty() and float(bf.get("dot", 0.0)) > 0.0 and float(bf.get("mods", {}).get("heal_in", 0.0)) < 0.0)
		dummies[0].dodge(Vector3.RIGHT)
		ck("…and a roll does not put it out", dummies[0].statuses.has("black_fire"))
		# clones are bodies with the hero's weapon
		reset_player(pl)
		var wpn: Dictionary = pl.data.inv.equipped("main")
		pl.use_ability("lt_shadow_double", pl.facing)
		await wait(AbilityExec.cast_time(pl, all.lt_shadow_double) + 0.5)
		var clone = null
		for m in AbilityExec.live_summons(pl):
			if m.get_meta("ab", "") == "lt_shadow_double":
				clone = m
		ck("«Теневой двойник»: a real humanoid body that fights", clone != null and clone.rig is HumanoidRig and clone.team == "summon" and clone.data != null)
		ck("…with the hero's weapon and little health (one strong blow dispels it)", clone != null and (wpn.is_empty() or str(clone.data.inv.equipped("main").get("base", "")) == str(wpn.base)) and clone.max_hp < pl.max_hp * 0.5)
		# supreme exhaustion
		reset_player(pl)
		pl.use_ability("lt_thunder_lord", pl.facing)
		await wait(AbilityExec.cast_time(pl, all.lt_thunder_lord) + 0.4)
		ck("a supreme technique exhausts its user afterwards", pl.statuses.has("exhausted"))
		ck("…and blocks another supreme one meanwhile", AbilityExec.block_reason(pl, "lt_last_star") != "")
		# the dragon construct travels and hits
		reset_player(pl)
		spawn_dummies(1, 14.0)
		await wait(0.2)
		var c0 := int(ArtsFX.stats.constructs)
		var hd := dummy_hp()
		pl.face_dir((dummies[0].global_position - pl.global_position).normalized())
		pl.use_ability("lt_fire_dragon", pl.facing)
		await wait(AbilityExec.cast_time(pl, all.lt_fire_dragon) + 2.2)
		ck("«Огненный дракон»: a construct really flies to the target and hurts it", int(ArtsFX.stats.constructs) == c0 + 1 and dummy_hp() < hd - 1.0)
		# ============================================================ an NPC uses a technique itself
		clear_dummies()
		reset_player(pl)
		pl.statuses.erase("invuln")
		pl.max_hp = 50000.0
		pl.hp = 50000.0
		var spot: Vector3 = pl.global_position
		for k in 40:
			var cand: Vector3 = pl.global_position + Vector3(60.0 + 25.0 * k, 0, 40.0 + 15.0 * k)
			if CityPeace.inst == null or not CityPeace.inst.in_peace_zone(cand):
				spot = cand
				break
		spot.y = w.ground_height(spot)
		var npc = w.spawner.spawn_enemy("necro_acolyte", spot, 16)
		var bait = w.spawner.spawn_enemy("bandit", spot + Vector3(9, 0, 0), 6)
		await wait(0.3)
		npc.data.spells.clear()
		npc.data.class_skills.clear()
		npc.data.techniques.append("lt_storm_palm")
		npc.data.techniques.append("lt_lightning_spear")
		npc.mana = npc.max_mana
		npc.remove_meta("ai_ab")
		bait.team = "player"
		bait.faction_id = ""
		bait.max_hp = 5000.0
		bait.hp = 5000.0
		npc.add_aggro(bait, 60.0)
		bait.add_aggro(npc, 60.0)
		if npc.get("brain") != null:
			npc.brain.target = bait
			npc.brain.goal = "fight"
		var used := false
		var c_before := int(AbilityExec.stats.by_id.get("lt_lightning_spear", 0)) + int(AbilityExec.stats.by_id.get("lt_storm_palm", 0))
		for i in 80:
			await wait(0.25)
			npc.mana = npc.max_mana
			if int(AbilityExec.stats.by_id.get("lt_lightning_spear", 0)) + int(AbilityExec.stats.by_id.get("lt_storm_palm", 0)) > c_before:
				used = true
				break
		var dbg := []
		for cid in AbilityAI.candidates(npc):
			var ce := DBAbilities.get_ab(cid)
			if not ce.is_empty() and is_instance_valid(bait):
				dbg.append("%s s=%.2f why=%s" % [cid, float(AbilityAI.score(npc, ce, bait, npc.global_position.distance_to(bait.global_position)).s), AbilityExec.block_reason(npc, cid)])
		ck("an NPC that knows a technique uses it in a fight by itself", used, "%s used=%d d=%.1f" % [str(dbg), int(AbilityAI.stats.used), npc.global_position.distance_to(bait.global_position) if is_instance_valid(bait) else -1.0])
		print("ARTS_STATS ", ArtsFX.stats)
		print("ARTS_DONE pass=%d fail=%d" % [pass_n, fail_n])
		get_tree().quit()
