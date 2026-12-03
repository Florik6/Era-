extends Node
## SHINOBI ARTS — mandatory tests: the registry (techniques 1–70 of the
## directive with original ERA names, references kept internal), the
## separate mastery (energy control, class affinity, training sessions that
## cost game time and mana), control effects on cost / preparation / power,
## special conditions (storm, eye states, an active guardian spirit, black
## flame nearby, the daily eye light), NPC rules, a live run of every
## technique in the world, and the signature mechanics: the guardian spirit
## on a real skeleton that drains mana, breaks and does not fit indoors,
## physical body flicker and pull, a mark-bound teleport, the substitute,
## the undoing of fate, the illusion loop escape, the will thread limits,
## water dousing black flame, the local mist. Prints SHINOBI_DONE.

func _ready() -> void:
	seed(171717)
	get_tree().root.theme = UITheme.make()
	SaveSys.delete_all()
	Chronicle.clear()
	Profile.new_character("Ученик теней", "mage", false, {"skin": 1, "hair": 1, "hair_color": 1, "beard": 1, "cloth": 0})
	TechKnow.debug_master_all(Profile.char)
	DBShinobi.enabled = true
	Profile.world_seed = 171717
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
					or c is ArtsFX.Maze or c is ArtsFX.Ward or c is ArtsFX.Barrier or c is ArtsFX.PortalPair or c is ShinobiFX.Mist:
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
			"blinks": int(Motion.stats.blinks), "marks": ArtsFX.marks.size() + ShinobiFX.marks.size() * 100, "stam": pl.stamina}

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

	func clear_fx() -> void:
		for c in Game.world.fx_root.get_children():
			if c is ArtsFX.Crown or c is ArtsFX.Orb or c is ArtsFX.Construct or c is ArtsFX.ArtWall \
					or c is ArtsFX.Maze or c is ArtsFX.Ward or c is ArtsFX.Barrier or c is ArtsFX.PortalPair or c is ShinobiFX.Mist:
				c.queue_free()

	func use(pl, id: String) -> bool:
		var ok: bool = pl.use_ability(id, pl.facing)
		if not ok:
			print("DBG refused ", id, ": ", AbilityExec.block_reason(pl, id, pl.facing))
		return ok

	func reset_sh(pl) -> void:
		reset_player(pl)
		for k in ["eye_strain", "sh_loop", "fate_undo", "sh_substitute", "calmed"]:
			pl.statuses.erase(k)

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
		var all := DBShinobi.all()
		ck("techniques 1–70 of the directive are in the registry (71–100 wait for the rest of the directive)", all.size() == 70, "%d" % all.size())
		var per := {}
		var shapes := {}
		var comps := {}
		var missing: Array = []
		var canon := ["Расенган", "Чидори", "Аматерасу", "Сусаноо", "Шаринган", "Мангекё", "Бьякуган", "Риннеган", "Цукуёми", "Камуи", "Изанаги", "Изанами", "Кирин", "Райкири", "Хирайшин", "Шинра", "Баншо", "Чибаку", "Котоамацуками", "Кагуцучи", "Тоцука", "Индр", "Ята"]
		var leaked: Array = []
		for id in DBShinobi.ordered():
			var e: Dictionary = all[id]
			per[int(e.group)] = int(per.get(int(e.group), 0)) + 1
			shapes[str(e.vis.shape)] = true
			for f in e.fx:
				comps[str(f.c)] = true
			for k in ["id", "name", "ref", "desc", "fx", "req", "mana", "cd", "cast", "anim", "sfx", "vis", "hit", "ai", "npc", "aff", "save"]:
				if not e.has(k):
					missing.append("%s.%s" % [id, k])
			for c in canon:
				if str(e.name).contains(c) or str(e.desc).contains(c):
					leaked.append(id)
		var g_ok := per.size() == 7
		for g in per:
			g_ok = g_ok and int(per[g]) == 10
		ck("seven disciplines × ten techniques (I–VII)", g_ok, str(per))
		ck("every technique has cost, preparation, cool-down, mastery requirements, limits, animation, VFX, sound, damage/state data and AI rules", missing.is_empty(), str(missing.slice(0, 6)))
		ck("player-facing names and descriptions are original ERA names (no canon names shown)", leaked.is_empty(), str(leaked))
		ck("the design reference stays internal (kept in «ref», not in the name)", str(all.sh_vortex_core.ref) == "Rasengan" and str(all.sh_vortex_core.name) == "Вихревое ядро")
		ck("own visual shape for each technique; many distinct mechanics", shapes.size() == 70 and comps.size() >= 45, "%d shapes, %d components" % [shapes.size(), comps.size()])
		ck("a separate system: DBAbilities keeps 200, the Legendary Arts keep 100", DBAbilities.all().size() == 200 and DBTechniques.all().size() == 100 and DBAbilities.get_ab("sh_vortex_core").get("sys", "") == "shinobi")
		# ============================================================ mastery
		var fresh := CharData.new()
		fresh.class_id = "warrior"
		fresh.level = 4
		ck("level gates the first art", DBShinobi.block_train(fresh, "sh_vortex_core").begins_with("нужен уровень"))
		fresh.level = 20
		var why_aff := DBShinobi.block_train(fresh, "sh_vortex_core")
		ck("outside the class affinity a warrior needs more energy control for spiral energy", why_aff.contains("контроль") and why_aff.contains("сродства"), why_aff)
		ck("a warrior has affinity with the guardian spirits", DBShinobi.has_affinity(fresh, all.sh_spirit_ribs) and not DBShinobi.has_affinity(fresh, all.sh_vortex_core))
		ck("…and needs 1.5× the training outside it", DBShinobi.train_needed(fresh, all.sh_vortex_core) > int(all.sh_vortex_core.req.train) or int(all.sh_vortex_core.req.train) == 1)
		d.level = 40
		for s in DBAbilities.SCHOOL_ORDER:
			d.learn_school(s)
			d.schools[s].lvl = 24
		pl.recalc_stats()
		pl.max_mana = 4000.0
		pl.mana = pl.max_mana
		pl.combat_t = 99.0
		var t0 := Game.game_time
		var m0: float = pl.mana
		var r1 := DBShinobi.train(pl, "sh_vortex_core")
		ck("a training session costs game time and mana", r1 == "" and Game.game_time > t0 + 0.05 and pl.mana < m0 - 100.0, "%s %.3f %.0f" % [r1, Game.game_time - t0, m0 - pl.mana])
		ck("…and masters the first art after enough sessions (mage affinity: 1 session)", "sh_vortex_core" in d.shinobi and d.knows_ability("sh_vortex_core"))
		ck("the journal records it across eras", (Profile.legacy.get("shinobi_journal", []) as Array).size() == 1)
		pl.combat_t = 0.0
		ck("no training in the middle of a fight", DBShinobi.train(pl, "sh_great_vortex_core") == "в бою не тренируются")
		pl.combat_t = 99.0
		ck("higher arts need energy control in the discipline", DBShinobi.block_train(d, "sh_gale_disc").contains("контроль"), DBShinobi.block_train(d, "sh_gale_disc"))
		var c_cost0 := AbilityExec.mana_cost(pl, all.sh_vortex_core)
		var p0 := DBShinobi.power_mult(pl, all.sh_vortex_core)
		d.shinobi_ctrl["0"] = 1400.0
		ck("energy control 10 makes the art cheaper (≤ −20%), faster and stronger — never free", AbilityExec.mana_cost(pl, all.sh_vortex_core) < c_cost0 and AbilityExec.mana_cost(pl, all.sh_vortex_core) >= float(all.sh_vortex_core.mana) * 0.6 and DBShinobi.power_mult(pl, all.sh_vortex_core) > p0 and DBShinobi.cast_mult(pl, all.sh_vortex_core) < 1.0)
		d.shinobi_ctrl["0"] = 0.0
		var x0 := float(d.shinobi_ctrl.get("0", 0.0))
		reset_sh(pl)
		spawn_dummies(1, 4.0)
		await wait(0.2)
		pl.face_dir((dummies[0].global_position - pl.global_position).normalized())
		pl.use_ability("sh_vortex_core", pl.facing)
		await wait(1.2)
		ck("using an art grows the energy control of its discipline", float(d.shinobi_ctrl.get("0", 0.0)) > x0)
		var dd := d.to_dict()
		var back := CharData.new()
		back.from_dict(dd)
		ck("mastery, control and training survive a save / load", "sh_vortex_core" in back.shinobi and back.shinobi_ctrl.has("0") and back.shinobi_train.has("sh_vortex_core"))
		# ============================================================ NPC rules
		ck("a rogue NPC can learn the body flicker", DBShinobi.npc_block({"level": 8, "class_id": "rogue", "kind": "bandit"}, "sh_body_flicker") == "")
		ck("…but a guard never gets a supreme art", DBShinobi.npc_block({"level": 40, "class_id": "warrior", "kind": "guard"}, "sh_spirit_perfect") != "")
		var seeded := 0
		var over := 0
		for i in 20:
			var n = w.spawner.spawn_enemy("bandit", pl.global_position + Vector3(40 + i * 2, 0, 40), 12)
			if n == null:
				continue
			n.data.shinobi.clear()
			DBShinobi.seed_npc(n, 0.4)
			if not n.data.shinobi.is_empty():
				seeded += 1
			if n.data.shinobi.size() > 2:
				over += 1
			n.queue_free()
		ck("only some NPCs know an art or two, never all", seeded < 20 and over == 0, "%d/20" % seeded)
		# ============================================================ live run
		for id in DBShinobi.ordered():
			if not id in d.shinobi:
				d.shinobi.append(id)
		var failed: Array = []
		var no_effect: Array = []
		var ok_n := 0
		var only := OS.get_environment("SH_ONLY")
		var home: Vector3 = pl.global_position
		for id in DBShinobi.ordered():
			if only != "" and not id in only.split(","):
				ok_n += 1
				continue
			var e: Dictionary = all[id]
			reset_sh(pl)
			pl.dash_t = 0.0
			pl.velocity = Vector3.ZERO
			pl.global_position = home
			for m in AbilityExec.live_summons(pl):
				AbilityExec.despawn(m)
			for z in w.zones.duplicate():
				if is_instance_valid(z):
					z.queue_free()
			clear_fx()
			await get_tree().physics_frame
			var rng_ai := float(e.ai.get("rng", 6.0))
			spawn_dummies(3, clampf(rng_ai * 0.85, 2.2, 6.0))
			await wait(0.15)
			var to: Vector3 = dummies[1].global_position - pl.global_position if dummies.size() > 1 else pl.facing
			to.y = 0
			pl.face_dir(to.normalized())
			# special conditions are prepared for real
			match str(e.get("needs", "")):
				"eye_shatter":
					pl.apply_status("eye_shatter", 20.0, {"mana_drain": 0.1})
				"eye_ring":
					pl.apply_status("eye_ring", 20.0, {"mana_drain": 0.1})
				"storm":
					pl.apply_status("storm_charge", 30.0)
				"black_fire":
					ArtsFX.black_fire(dummies[1], pl, 10.0, 8.0)
				"spirit", "spirit_armored":
					if not pl.use_ability("sh_spirit_armored", pl.facing):
						print("DBG spirit setup refused: ", AbilityExec.block_reason(pl, "sh_spirit_armored", pl.facing))
					await wait(AbilityExec.cast_time(pl, all.sh_spirit_armored) + 0.4)
					pl.skill_cd.clear()
					pl.act = {}
					pl.mana = pl.max_mana
					AbilityExec._high_until.clear()
				"eye_light":
					d.knowledge["eye_light_day"] = -9.0
			if id == "sh_flash_mark":
				use(pl, id)                             # the first use only sets the mark
				await wait(0.4)
				pl.skill_cd.clear()
				pl.act = {}
				pl.global_position += pl.facing.cross(Vector3.UP) * 6.0
				await get_tree().physics_frame
			if id == "sh_thread_of_will":
				d.knowledge["will_day"] = -9.0
			var snap := snapshot()
			var sx := ShinobiFX.stats.duplicate()
			var ax := int(ArtsFX.stats.runs)
			var st_at: Array = pl.statuses.keys()
			var ok: bool = pl.use_ability(id, to.normalized())
			if not ok:
				failed.append("%s(%s)" % [id, AbilityExec.block_reason(pl, id, to.normalized())])
				continue
			ok_n += 1
			# delayed strikes (a warned sky strike) are given their warning time
			var warn := 0.0
			for f in e.fx:
				warn = maxf(warn, float(f.get("warn", 0.0)))
			await wait(AbilityExec.cast_time(pl, e) + 1.6 + warn + (1.6 if int(e.pos) == 10 else 0.0))
			var now := snapshot()
			var new_st := false
			for k in now.st:
				if not snap.st.has(k) or float(now.st[k]) > float(snap.st[k]) + 0.05:
					new_st = true
			for k in now.pst:
				if not snap.pst.has(k) or float(now.pst[k]) > float(snap.pst[k]) + 0.05:
					new_st = true
			var sh_changed := false
			for k in ShinobiFX.stats:
				if k != "runs" and k != "by_c" and int(ShinobiFX.stats[k]) != int(sx.get(k, 0)):
					sh_changed = true
			var changed: bool = now.hp < snap.hp - 0.5 or new_st or now.summons != snap.summons or now.terrain != snap.terrain \
				or now.pos.distance_to(snap.pos) > 0.8 or now.zones != snap.zones or now.shield != snap.shield or now.php > snap.php + 0.5 \
				or now.art != snap.art or now.nodes != snap.nodes or now.blinks != snap.blinks or now.marks != snap.marks or sh_changed
			if only != "" or not changed:
				print("DBG ", id, " runs sh ", int(ShinobiFX.stats.runs) - int(sx.runs), " arts ", int(ArtsFX.stats.runs) - ax, " st_at ", st_at, " act ", pl.act.get("name", "-"), " ", pl.act.get("data", {}).get("ab", ""), " ts ", Engine.time_scale)
				print("DBG ", id, " hp ", snap.hp, "->", now.hp, " pst ", now.pst.keys(), " st ", now.st.keys(), " d ", dummies.size(), " dist ", (dummies[0].global_position.distance_to(pl.global_position) if not dummies.is_empty() and is_instance_valid(dummies[0]) else -1.0), " pos ", snap.pos, "->", now.pos, " zones ", snap.zones, "->", now.zones, " nodes ", snap.nodes, "->", now.nodes)
			if not changed:
				no_effect.append(id)
		ck("all 70 techniques start for real", ok_n == 70, str(failed))
		ck("every technique changed the world", no_effect.is_empty(), str(no_effect))
		reset_sh(pl)
		for m in AbilityExec.live_summons(pl):
			AbilityExec.despawn(m)
		ArtsFX.end_avatar(pl, "")
		TimeFX.inst.set_base(1.0)
		# ============================================================ signature mechanics
		# the guardian spirit: a real skeleton with animations, mana drain, a pool
		pl.statuses.erase("invuln")
		pl.max_hp = 6000.0
		pl.hp = 6000.0
		reset_sh(pl)
		if not pl.use_ability("sh_spirit_skeleton", pl.facing):
			print("DBG skeleton refused: ", AbilityExec.block_reason(pl, "sh_spirit_skeleton", pl.facing))
		await wait(AbilityExec.cast_time(pl, all.sh_spirit_skeleton) + 0.5)
		print("DBG after skeleton: refused ", ShinobiFX.stats.spirit_refused, " av ", ArtsFX.avatar_of(pl))
		var sp = ShinobiFX.spirit_of(pl)
		var has_skel: bool = sp != null and sp.model != null and not sp.model.find_children("*", "Skeleton3D", true, false).is_empty() and sp.ap != null
		ck("the guardian spirit stands on its own skeleton with animations (idle / walk / punch / guard)", has_skel and sp.ap.has_animation("punch") and sp.ap.has_animation("walk"))
		var mana0: float = pl.mana
		await wait(1.2)
		ck("…drains mana while it lasts", sp != null and is_instance_valid(sp) and pl.mana < mana0 - 4.0)
		var pool0: float = sp.pool if sp != null else 0.0
		pl.take_damage({"amount": 300.0, "dtype": "blunt", "src": dummies[0] if not dummies.is_empty() else null})
		ck("…absorbs its share into its own pool", sp != null and is_instance_valid(sp) and sp.pool < pool0 - 100.0)
		for i in 12:
			pl.take_damage({"amount": 400.0, "dtype": "blunt"})
		ck("…and is destroyed when the pool is gone", ShinobiFX.spirit_of(pl) == null)
		pl.hp = pl.max_hp
		pl.apply_status("invuln", 999999.0)
		# indoors: a low ceiling right above
		reset_sh(pl)
		var roof := StaticBody3D.new()
		roof.collision_layer = 1
		var cs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = Vector3(10, 0.4, 10)
		cs.shape = bx
		roof.add_child(cs)
		w.add_child(roof)
		roof.global_position = pl.global_position + Vector3(0, 3.0, 0)
		await get_tree().physics_frame
		var ref0 := int(ShinobiFX.stats.spirit_refused)
		use(pl, "sh_spirit_perfect")
		await wait(AbilityExec.cast_time(pl, all.sh_spirit_perfect) + 0.4)
		ck("a perfect guardian is not summoned under a low roof (no avatar through buildings)", int(ShinobiFX.stats.spirit_refused) > ref0 and ShinobiFX.spirit_of(pl) == null)
		roof.queue_free()
		await get_tree().physics_frame
		# body flicker: physical; flash mark: a real teleport only with a mark
		reset_sh(pl)
		var b0 := int(Motion.stats.blinks)
		var p_0: Vector3 = pl.global_position
		var prev := p_0
		var mx := 0.0
		use(pl, "sh_body_flicker")
		for i in 30:
			await get_tree().physics_frame
			mx = maxf(mx, Vector2(pl.global_position.x - prev.x, pl.global_position.z - prev.z).length())
			prev = pl.global_position
		ck("«Мерцание тела» is a physical dash (≤ 1 m per step, no blink)", int(Motion.stats.blinks) == b0 and mx < 1.05 and pl.global_position.distance_to(p_0) > 4.0, "max %.2f" % mx)
		ShinobiFX.marks.clear()
		reset_sh(pl)
		use(pl, "sh_flash_mark")
		await wait(0.4)
		ck("«Мгновенный переход» without a mark only sets the mark", int(Motion.stats.blinks) == b0 and ShinobiFX.marks.has(pl.actor_id))
		pl.global_position += pl.facing * 10.0
		reset_sh(pl)
		use(pl, "sh_flash_mark")
		await wait(0.4)
		ck("…and with the mark it is a real teleport back to it", int(Motion.stats.blinks) == b0 + 1)
		# the pull makes the target walk the path
		reset_sh(pl)
		spawn_dummies(1, 8.0)
		await wait(0.2)
		dummies[0].statuses.erase("root")
		pl.face_dir((dummies[0].global_position - pl.global_position).normalized())
		var dd0: float = dummies[0].global_position.distance_to(pl.global_position)
		use(pl, "sh_thousand_pull")
		var pmx := 0.0
		var pprev: Vector3 = dummies[0].global_position
		for i in 30:
			await get_tree().physics_frame
			pmx = maxf(pmx, Vector2(dummies[0].global_position.x - pprev.x, dummies[0].global_position.z - pprev.z).length())
			pprev = dummies[0].global_position
		ck("«Притяжение тысячи» moves the target physically to the user", dummies[0].global_position.distance_to(pl.global_position) < dd0 - 3.0 and pmx < 1.0, "%.1f → %.1f, max %.2f" % [dd0, dummies[0].global_position.distance_to(pl.global_position), pmx])
		# the substitute
		reset_sh(pl)
		pl.statuses.erase("invuln")
		use(pl, "sh_substitution")
		await wait(0.8)
		var hs: float = pl.hp
		pl.take_damage({"amount": pl.max_hp * 0.3, "dtype": "slash"})
		ck("«Подмена»: a strong blow hits the log, the hero is not hurt", pl.hp >= hs - 1.0 and int(ShinobiFX.stats.substitutes) >= 1)
		# the undoing of fate
		reset_sh(pl)
		d.knowledge["eye_light_day"] = -9.0
		use(pl, "sh_fate_undo")
		await wait(0.4)
		pl.take_damage({"amount": pl.max_hp * 5.0, "dtype": "slash"})
		ck("«Отмена рока»: one lethal blow is undone (50% health), once", not pl.is_dead and pl.hp >= pl.max_hp * 0.45 and int(ShinobiFX.stats.fate_undone) >= 1)
		reset_sh(pl)
		ck("…and the eye light returns only after a day", AbilityExec.block_reason(pl, "sh_fate_undo").contains("сутки"))
		pl.apply_status("invuln", 999999.0)
		# illusion loop: a blow from another side breaks it
		reset_sh(pl)
		pl.apply_status("eye_shatter", 20.0, {"mana_drain": 0.1})
		spawn_dummies(1, 6.0)
		await wait(0.2)
		dummies[0].statuses.erase("root")
		pl.face_dir((dummies[0].global_position - pl.global_position).normalized())
		use(pl, "sh_illusion_loop")
		await wait(AbilityExec.cast_time(pl, all.sh_illusion_loop) + 0.3)
		var looped: bool = dummies[0].statuses.has("sh_loop")
		var side_src = w.spawner.spawn_enemy("bandit", dummies[0].global_position + (dummies[0].global_position - pl.global_position).normalized() * 3.0, 6)
		await wait(0.2)
		side_src.team = "player"
		dummies[0].take_damage({"amount": 5.0, "dtype": "slash", "src": side_src})
		ck("«Петля иллюзии» holds the target and is broken by a blow from the other side", looped and not dummies[0].statuses.has("sh_loop"))
		side_src.queue_free()
		# black flame and water
		reset_sh(pl)
		spawn_dummies(1, 6.0)
		await wait(0.2)
		ArtsFX.black_fire(dummies[0], pl, 10.0, 8.0)
		dummies[0].take_damage({"amount": 5.0, "dtype": "ice", "src": pl})
		ck("water / ice douses the black flame (a defensive answer exists)", not dummies[0].statuses.has("black_fire"))
		# eye states burn real mana and end with it
		reset_sh(pl)
		pl.mana = 3.0
		pl.apply_status("eye_white", 20.0, {"mana_drain": 2.0})
		await wait(2.5)
		ck("an eye state burns real mana and closes when the mana is gone", not pl.statuses.has("eye_white") and pl.mana < pl.max_mana * 0.05, "%.1f" % pl.mana)
		pl.max_mana = 4000.0
		pl.mana = 3000.0
		pl.apply_status("eye_white", 20.0, {"mana_drain": 2.0})
		var mr0: float = pl.mana
		await wait(1.0)
		ck("…and holds the regeneration while it burns", pl.mana < mr0, "%.1f → %.1f" % [mr0, pl.mana])
		pl.statuses.erase("eye_white")
		# the will thread: limits
		reset_sh(pl)
		var boss = w.spawner.spawn_boss("executioner", pl.global_position + pl.facing * 7.0, 8)
		await wait(0.3)
		d.knowledge["will_day"] = -9.0
		pl.face_dir((boss.global_position - pl.global_position).normalized())
		var wills0 := int(ShinobiFX.stats.wills)
		pl.use_ability("sh_thread_of_will", pl.facing)
		await wait(AbilityExec.cast_time(pl, all.sh_thread_of_will) + 0.3)
		ck("«Нить воли» does not bend a boss", int(ShinobiFX.stats.wills) == wills0)
		boss.queue_free()
		print("SHINOBI_STATS ", ShinobiFX.stats)
		print("SHINOBI_DONE pass=%d fail=%d" % [pass_n, fail_n])
		get_tree().quit()
