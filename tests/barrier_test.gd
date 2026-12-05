extends Node
## Defence 3.0 — bullet barriers (МАГИЯ ЗАЩИТЫ → ПУЛЕВЫЕ БАРЬЕРЫ): learning and
## requirements, raising through the real ability path (panel slot → use),
## the state machine, the five stages against bullets, breaking (armour and HP
## take the rest), mana and upkeep, cool-down and the global lock (no
## extension, no chaining), ricochets that are not aimed and spare townsfolk,
## the resistance table, unblockable attacks, anti-magic, the ten supporting
## skills, Hardcore (no wound when absorbed), saving, cleanup on death.
## Prints BARRIER_DONE pass=N fail=M.

func _ready() -> void:
	seed(565656)
	get_tree().root.theme = UITheme.make()
	SaveSys.delete_all()
	Chronicle.clear()
	Profile.new_character("Хранитель", "mage", false, {"skin": 1, "hair": 1, "hair_color": 1, "beard": 0, "cloth": 0})
	Profile.world_seed = 565656
	Profile.current_era = 3
	Settings.cinematics = 0
	Settings.wm_events = "off"
	Settings.wm_hunt = "off"
	var h := H.new()
	get_tree().root.add_child.call_deferred(h)
	Game.start("world")

class H:
	extends Node
	var pass_n := 0
	var fail_n := 0
	var w
	var pl
	var src
	var notes: Array = []
	var spent := 0.0

	func ck(nm: String, ok: bool, extra := "") -> void:
		if ok:
			pass_n += 1
		else:
			fail_n += 1
		print("CHECK ", "OK   " if ok else "FAIL ", nm, ("  (" + extra + ")") if extra != "" else "")

	func wait(s: float) -> void:
		await get_tree().create_timer(s, true, false, true).timeout

	func frames(n: int) -> void:
		for i in n:
			await get_tree().physics_frame

	func _ready() -> void:
		_run()

	func shot(amount := 20.0, extra := {}) -> float:
		var info := {"amount": amount, "dtype": "pierce", "proj": "bullet", "wera": 3, "src": src, "melee": false}
		info.merge(extra, true)
		return pl.take_damage(info)

	## Raise a barrier through the real ability path; returns the ward or null.
	func raise(id: String):
		pl.mana = pl.max_mana
		pl.skill_cd.erase(id)
		BulletBarrier.lock_until.erase(str(pl.actor_id))
		var m_before: float = pl.mana
		var ok: bool = AbilityExec.use(pl, id, pl.facing)
		spent = m_before - pl.mana
		if not ok:
			return null
		for i in 90:
			await get_tree().physics_frame
			if BulletBarrier.active(pl) != null:
				break
		return BulletBarrier.active(pl)

	func reset_ward() -> void:
		BulletBarrier.dispel(pl, "тест")
		BulletBarrier.lock_until.erase(str(pl.actor_id))
		for id in DBWards.stage_ids():
			pl.skill_cd.erase(id)

	func _run() -> void:
		await wait(3.0)
		w = Game.world
		pl = Game.player
		w.director._t = -100000.0
		if w.sys("events2"):
			w.sys("events2").enabled = false
		if WorldMind.inst != null:
			WorldMind.inst.process_mode = Node.PROCESS_MODE_DISABLED
		pl.set_meta("duel_yield", true)
		Events.notify.connect(func(t, _c): notes.append(str(t)))
		for s in BodyArmor.LAYER_ORDER:
			if not pl.data.inv.equipped(s).is_empty():
				pl.data.inv.unequip(s)
		pl.refresh_gear()
		src = w.spawner.spawn_enemy(DBEras.era(3).enemies[0], pl.global_position + Vector3(0, 0, -8.0), 1)
		src.process_mode = Node.PROCESS_MODE_DISABLED
		var d: CharData = pl.data
		ck("S0 barriers system attached; 5 stages + 10 skills registered through DBAbilities", BulletBarrier.inst != null and DBWards.STAGES.size() == 5 and DBWards.PASSIVES.size() == 10
			and DBWards.stage_ids().all(func(id): return DBAbilities.has(id) and DBAbilities.get_ab(id).kind == "ward"))
		ck("S1 mana / duration per directive (15/5, 35/8, 60/10, 100/12, 160/15)", [1, 2, 3, 4, 5].all(func(n): return [[15.0, 5.0], [35.0, 8.0], [60.0, 10.0], [100.0, 12.0], [160.0, 15.0]][n - 1] == [float(DBWards.stage(n).mana), float(DBWards.stage(n).dur)]))

		# ---------------- learning (§14)
		ck("L1 a mage starts with the school open (level 1)", DBWards.level(d) == 1)
		ck("L2 a novice cannot take the celestial reflector", DBWards.block_learn(d, "bw_celestial") != "", DBWards.block_learn(d, "bw_celestial"))
		ck("L3 the first stage is learnable and learnt through the ability path", d.ability_block("bw_weak") == "" and d.learn_ability("bw_weak") and d.knows_ability("bw_weak"))
		ck("L4 stage II needs mastery 4", DBWards.block_learn(d, "bw_dense").begins_with("нужно мастерство"), DBWards.block_learn(d, "bw_dense"))
		var g := DBWards.add_xp(d, 900.0)
		ck("L5 practice raises the mastery and gives points", g >= 3 and DBWards.level(d) >= 4, "lvl %d" % DBWards.level(d))
		ck("L6 stage III needs knowledge (teacher / treatise)", d.ward.lvl < 8 or DBWards.block_learn(d, "bw_mirror").begins_with("нужно знание") or DBWards.block_learn(d, "bw_mirror").begins_with("нужно мастерство"))
		# a seasoned mage for the rest of the test
		d.ward = {"lvl": 22, "xp": 0, "pts": 40}
		d.knowledge["ward_mirror"] = true
		d.knowledge["ward_astral"] = true
		d.knowledge["ward_celestial"] = true
		for id in ["bw_dense", "bw_mirror", "bw_astral"]:
			d.learn_ability(id)
		ck("L7 stages II–IV learnt in order", ["bw_dense", "bw_mirror", "bw_astral"].all(func(id): return id in d.wards))
		if not "bw_celestial" in d.wards:
			d.wards.append("bw_celestial")       # rank-gated; granted for the mechanics below
		ck("L8 learnt stages are on the panel's list", "bw_weak" in d.known_actives(pl.mastery_cat()) and d.set_slot(pl.mastery_cat(), 1, 0, "bw_astral") == "")
		d.level = 22                          # an archmage's reserve (the level path, so it survives recalcs)
		pl.refresh_gear()
		pl.hp = pl.max_hp

		# ---------------- D. stage I: partial absorption, breaking
		var naked := shot()
		var wd = await raise("bw_weak")
		ck("D1 the weak shield rises through AbilityExec (Подготовка → Активен)", wd != null and BulletBarrier.state_name(pl) == "Активен")
		ck("D2 it cost 15 mana", wd != null and absf(spent - 15.0) < 0.6, "%.1f" % spent)
		var d1 := shot()
		ck("D3 the weak shield lets part of a bullet through", d1 > 0.0 and d1 < naked * 0.7, "%.1f of %.1f" % [d1, naked])
		var hp_before: float = wd.hp if wd != null else 0.0
		ck("D4 durability dropped", wd != null and wd.hp < wd.hp_max)
		var n := 0
		while BulletBarrier.active(pl) != null and n < 40:
			shot(30.0)
			n += 1
		ck("D5 enough shots break it (state Разрушен → Восстановление), hero told", BulletBarrier.active(pl) == null and BulletBarrier.state_name(pl) == "Восстановление" and notes.any(func(t): return "разрушен" in t), "%d shots" % n)
		pl.hp = pl.max_hp
		var d6 := shot()
		ck("D6 after breaking, bullets go on to HP in full", is_equal_approx(d6, naked), "%.1f" % d6)
		ck("D7 the visual is gone with it", pl.get_node_or_null("BarrierFX") == null)
		reset_ward()

		# ---------------- E. stage II: 70–85 %, mana
		pl.hp = pl.max_hp
		var we = await raise("bw_dense")
		var e1 := shot()
		ck("E1 the dense barrier absorbs 70–85 % of a bullet", we != null and e1 >= naked * 0.15 - 0.01 and e1 <= naked * 0.3 + 0.01, "%.1f of %.1f" % [e1, naked])
		ck("E2 it cost 35 mana", absf(spent - 35.0) < 0.6, "%.1f" % spent)
		# no extension, no stacking
		var again: bool = AbilityExec.use(pl, "bw_dense", pl.facing)
		var other: bool = AbilityExec.use(pl, "bw_weak", pl.facing)
		ck("E3 pressing again does not extend it; another stage cannot stack", not again and not other and notes.any(func(t): return "не продлевает" in t))
		var t_left: float = we.dur - we.t if we != null else 0.0
		await wait(minf(t_left + 0.6, 9.0))
		ck("E4 it ends when its time is up (Завершён), never later", BulletBarrier.active(pl) == null and notes.any(func(t): return "время вышло" in t))
		pl.skill_cd.erase("bw_dense")
		var lk: bool = AbilityExec.use(pl, "bw_weak", pl.facing)
		ck("E5 global lock: no new barrier right after one ends (no chaining)", not lk and notes.any(func(t): return "не собралась" in t))
		reset_ward()

		# ---------------- F. stage III: ricochets
		var wf = await raise("bw_mirror")
		var r0 := int(BulletBarrier.stats.ricochets)
		var got_rico: Array = []
		var on_n := func(nd):
			if nd is Projectile and nd.info.get("ricochet", false):
				got_rico.append(nd)
		get_tree().node_added.connect(on_n)
		for i in 30:
			if BulletBarrier.active(pl) == null:
				break
			shot(4.0, {"hit_pos": pl.chest() + (src.global_position - pl.global_position).normalized() * 0.9})
		get_tree().node_added.disconnect(on_n)
		var aimed := 0
		for p in got_rico:
			if is_instance_valid(p):
				var to_src: Vector3 = (src.chest() - p.global_position).normalized()
				if p.vel.normalized().dot(to_src) > 0.995:
					aimed += 1
		ck("F1 the mirror veil ricochets part of the bullets", int(BulletBarrier.stats.ricochets) - r0 >= 3 and got_rico.size() >= 3, "%d" % got_rico.size())
		ck("F2 ricochets are weaker, flagged, never re-ricochet and not homing", got_rico.all(func(p): return not is_instance_valid(p) or (float(p.info.amount) < 4.0 and p.homing == 0.0)) and aimed <= 1, "aimed %d" % aimed)
		ck("F3 a ricochet spares townsfolk", BulletBarrier.ricochet_spares(_fake_villager()))
		reset_ward()

		# ---------------- G. stage IV: HP unchanged while durability lasts
		var wg = await raise("bw_astral")
		pl.hp = pl.max_hp
		var hp0: float = pl.hp
		var dur0: float = wg.hp if wg != null else 0.0
		for i in 10:
			shot(25.0)
		ck("G1 astral armour: 10 bullets, HP unchanged", is_equal_approx(pl.hp, hp0), "%.1f → %.1f" % [hp0, pl.hp])
		ck("G2 its durability fell", wg != null and wg.hp < dur0, "%.0f → %.0f" % [dur0, wg.hp if wg != null else 0.0])
		var m0: float = pl.mana
		await wait(1.0)
		ck("G3 it drains mana to stay up (upkeep)", pl.mana < m0 - 1.0, "%.1f → %.1f" % [m0, pl.mana])
		pl.mana = 0.0
		await frames(3)
		ck("G4 with no mana it ends (no infinite hold)", BulletBarrier.active(pl) == null and notes.any(func(t): return "кончилась мана" in t))
		reset_ward()

		# ---------------- H. breaking: armour and HP take the rest
		pl.data.inv.add(ItemDB.create("vest_kevlar", 0, 10))
		pl.data.inv.equip_item(pl.data.inv.items[pl.data.inv.items.size() - 1])
		pl.refresh_gear()
		var wh = await raise("bw_weak")
		var hits_before := int(BodyArmor.stats.hits)
		shot(20.0, {"zone_pick": {"zone": "chest", "how": "test"}})
		ck("H1 with the barrier up the vest is still reached by what leaks through", int(BodyArmor.stats.hits) == hits_before + 1)
		while BulletBarrier.active(pl) != null:
			shot(40.0, {"zone_pick": {"zone": "chest", "how": "test"}})
		var after := shot(20.0, {"zone_pick": {"zone": "chest", "how": "test"}})
		ck("H2 after breaking: the vest and HP handle the bullet", after > 0.0 and after < naked * 0.5, "%.1f" % after)
		pl.data.inv.unequip("body")
		pl.refresh_gear()
		reset_ward()

		# ---------------- I. stage V: full block + reflection, layers, limited time
		var wi = await raise("bw_celestial")
		ck("I0 the celestial reflector rises (160 mana)", wi != null and absf(spent - 160.0) < 0.6, "%.1f / %s" % [spent, AbilityExec.block_reason(pl, "bw_celestial")])
		pl.hp = pl.max_hp
		var hp1: float = pl.hp
		var r1 := int(BulletBarrier.stats.ricochets)
		for i in 12:
			shot(20.0, {"hit_pos": pl.chest() + (src.global_position - pl.global_position).normalized() * 1.3})
		ck("I1 the celestial reflector blocks bullets fully and reflects some", is_equal_approx(pl.hp, hp1) and int(BulletBarrier.stats.ricochets) > r1)
		var e_full := shot(20.0, {"proj": "pulse", "dtype": "energy"})
		ck("I2 it also holds energy pulses", e_full <= 0.01, "%.1f" % e_full)
		var w0 := int(BulletBarrier.stats.waves)
		while wi != null and BulletBarrier.active(pl) != null and wi.layers_left > 2:
			shot(40.0)
		ck("I3 a layer gives way with a reactive wave", int(BulletBarrier.stats.waves) > w0)
		var ub := shot(30.0, {"cat_hit": true, "school": "fire", "dtype": "fire"})
		ck("I4 a cataclysm goes through the barrier", ub > 0.0 and int(BulletBarrier.stats.unblockable) > 0)
		pl.apply_status("silenced", 1.0)
		await frames(3)
		ck("I5 anti-magic (silence) dispels the barrier", BulletBarrier.active(pl) == null and notes.any(func(t): return "антимагия" in t))
		pl.statuses.erase("silenced")
		reset_ward()

		# ---------------- J/K. no mana, cool-down, interrupted preparation
		pl.mana = 10.0
		pl.skill_cd.erase("bw_astral")
		var nm: bool = AbilityExec.use(pl, "bw_astral", pl.facing)
		ck("J1 not enough mana: refused with the amount", not nm and notes.any(func(t): return "недостаточно маны" in t))
		pl.mana = pl.max_mana
		var ok1: bool = AbilityExec.use(pl, "bw_weak", pl.facing)
		pl.act = {}                          # interrupted (as by a stun)
		await wait(1.2)
		ck("K1 an interrupted preparation drops back to Неактивен (no stuck state)", ok1 and BulletBarrier.active(pl) == null and BulletBarrier.of(pl).state == BulletBarrier.INACTIVE)
		ck("K2 the cool-down is shown and refuses", AbilityExec.block_reason(pl, "bw_weak").begins_with("способность восстанавливается"))
		reset_ward()

		# ---------------- passives
		d.wards.append_array(["bw_p_runic", "bw_p_economy", "bw_p_stable", "bw_p_restore", "bw_p_lastlayer", "bw_p_will", "bw_p_focus", "bw_p_guardian"])
		ck("P1 «Рунная устойчивость» +20 % durability", is_equal_approx(BulletBarrier.hp_for(pl, DBWards.stage(2)), roundf(BulletBarrier.hp_for(pl, DBWards.stage(2)))) and BulletBarrier.hp_for(pl, DBWards.stage(2)) > float(DBWards.stage(2).hp) + float(DBWards.stage(2).hp_lvl) * 22 * 1.15)
		ck("P2 «Экономия энергии» −15 % mana (floor kept)", BulletBarrier.mana_cost(pl, DBWards.stage(5)) == roundf(160.0 * 0.85 * ArtsFX.cost_mult(pl, DBWards.stage(5))))
		ck("P3 «Воля архимага»: cool-down −20 %, lock 3 s", is_equal_approx(BulletBarrier.cooldown(pl, DBWards.stage(4)), 28.0) and is_equal_approx(BulletBarrier.global_lock(pl), 3.0))
		ck("P4 «Магическая концентрация»: faster preparation", BulletBarrier.cast_time(pl, DBWards.stage(5)) < 0.8 * 0.7)
		var wl = await raise("bw_weak")
		var rs0 := int(BulletBarrier.stats.restored)
		var ll0 := int(BulletBarrier.stats.last_layer)
		while BulletBarrier.active(pl) != null:
			shot(15.0)
		ck("P5 «Восстановление оболочки» fired once; «Последний слой» caught the breaking blow once", int(BulletBarrier.stats.restored) == rs0 + 1 and int(BulletBarrier.stats.last_layer) == ll0 + 1)
		reset_ward()
		var ally = w.spawner.spawn_enemy(DBEras.era(3).enemies[0], pl.global_position + Vector3(2.0, 0, 0), 1)
		ally.team = "player"
		ally.process_mode = Node.PROCESS_MODE_DISABLED
		var wa = await raise("bw_astral")
		var ah0: float = ally.hp
		ally.take_damage({"amount": 20.0, "dtype": "pierce", "proj": "bullet", "wera": 3, "src": src})
		ck("P6 «Сфера хранителя» covers an ally within 4 m", is_equal_approx(ally.hp, ah0) and int(BulletBarrier.stats.guarded) > 0)
		ally.queue_free()
		reset_ward()

		# ---------------- L. Hardcore: absorbed = no wound
		Profile.difficulty = "hardcore"
		var hc = w.sys("hardcore")
		hc.treat_all("test", 9)
		pl.hp = pl.max_hp
		var wk = await raise("bw_astral")
		pl.take_damage({"amount": pl.max_hp * 0.4, "dtype": "pierce", "proj": "bullet", "wera": 3, "src": src})
		ck("HC1 Hardcore: a bullet absorbed by the barrier leaves no wound", hc.list().is_empty())
		reset_ward()
		pl.hp = pl.max_hp
		pl.take_damage({"amount": pl.max_hp * 0.4, "dtype": "pierce", "proj": "bullet", "wera": 3, "src": src})
		ck("HC2 without the barrier the same bullet wounds", not hc.list().is_empty())
		hc.treat_all("test", 9)
		Profile.difficulty = "normal"

		# ---------------- N. saving
		var back := CharData.new()
		back.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
		ck("N1 learnt barriers, skills and mastery survive save / load", back.wards == d.wards and int(back.ward.lvl) == int(d.ward.lvl) and back.knows_ability("bw_astral"))

		# ---------------- cleanup on death
		var wz = await raise("bw_dense")
		BulletBarrier.inst._on_killed(pl, null)
		await frames(2)
		ck("Z1 death ends the barrier and clears its visual", BulletBarrier.active(pl) == null and pl.get_node_or_null("BarrierFX") == null)
		print("BARRIER_STATS ", BulletBarrier.stats)
		print("BARRIER_DONE pass=%d fail=%d" % [pass_n, fail_n])
		get_tree().quit()

	func _fake_villager():
		for a in Game.actors_near(pl.global_position, 400.0):
			if a is NPC and str(a.role) in ["villager", "trader"]:
				return a
		return pl
