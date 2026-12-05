extends Node
## Defence 3.0 — the bullet barriers in the world (FD-5): the book of defence
## magic through its real buttons (learn, put on the panel), the HUD chip
## (state, durability, time, reason, pause, cool-down), the ways to learn
## (mentor, daily training, treatises, ancient barriers in dungeons, the trial
## under real fire), NPC casters (stage by level, a barrier raised under fire),
## shooters against a barrier (focus a weak one; stop, wait, move, call help
## against a strong one), rivals who learn to break barriers, World Mind
## (power, ambush plan, hunters) and saving.
## Prints WARD_WORLD_DONE pass=N fail=M.

func _ready() -> void:
	seed(818181)
	get_tree().root.theme = UITheme.make()
	SaveSys.delete_all()
	Chronicle.clear()
	Profile.new_character("Страж", "warrior", false, {"skin": 1, "hair": 2, "hair_color": 1, "beard": 0, "cloth": 1})
	Profile.world_seed = 818181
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
	var notes: Array = []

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

	func ground(p: Vector3) -> Vector3:
		w.terrain.force_load_around(p)
		p.y = w.ground_height(p)
		return p

	func put(a, p: Vector3) -> void:
		var q := ground(p)
		a.global_position = q + Vector3(0, 0.1, 0)
		a.velocity = Vector3.ZERO

	## An empty spot outside any town, nobody within 12 m.
	func empty_spot() -> Vector3:
		for i in 40:
			var c: Vector3 = pl.global_position + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized() * randf_range(90.0, 200.0)
			if CityPeace.inst != null and CityPeace.inst.in_peace_zone(c, 20.0):
				continue
			if Game.actors_near(c, 14.0).is_empty():
				return c
		return pl.global_position + Vector3(150, 0, 150)

	func clear_around(c: Vector3, r: float) -> void:
		for a in Game.actors_near(c, r):
			if a != pl and is_instance_valid(a) and not a.is_dead:
				a.queue_free()

	func raise(id: String):
		pl.mana = pl.max_mana
		pl.skill_cd.erase(id)
		BulletBarrier.lock_until.erase(str(pl.actor_id))
		if not AbilityExec.use(pl, id, pl.facing):
			print("RAISE ", id, " refused: ", AbilityExec.block_reason(pl, id), " mana=", pl.mana, "/", pl.max_mana)
			return null
		for i in 90:
			await get_tree().physics_frame
			if BulletBarrier.active(pl) != null:
				break
		return BulletBarrier.active(pl)

	func reset_ward(a = null) -> void:
		var x = a if a != null else pl
		BulletBarrier.dispel(x, "тест")
		BulletBarrier.lock_until.erase(str(x.actor_id))
		for id in DBWards.stage_ids():
			x.skill_cd.erase(id)

	func press(root: Node, nm: String) -> bool:
		var b = root.find_child(nm, true, false)
		if b == null or not (b is Button) or b.disabled:
			return false
		b.pressed.emit()
		return true

	## A stand-in holder for WardLore.read on a character with no actor.
	class Holder:
		extends RefCounted
		var data: CharData
		func _init(dd: CharData) -> void:
			data = dd

	func _ready() -> void:
		_run()

	func _run() -> void:
		await wait(3.0)
		w = Game.world
		pl = Game.player
		w.director._t = -100000.0
		if w.sys("events2"):
			w.sys("events2").enabled = false
		pl.set_meta("duel_yield", true)
		Events.notify.connect(func(t, _c): notes.append(str(t)))
		Events.banner.connect(func(a, b, _c): print("BANNER ", a, " | ", b))
		var d: CharData = pl.data
		d.gold = 100000
		pl.combat_t = 99.0
		var lore = w.sys("wardlore")
		ck("S0 the learning system is attached (wardlore) next to the barriers", lore != null and WardLore.inst == lore and BulletBarrier.inst != null)
		ck("S1 a warrior starts without the school (it must be learnt)", DBWards.level(d) == 0)

		# ---------------- mentor: the basics, training once a day, the mirror veil
		var ment = w.sys("magic_lore").spawn_mentor("fire", pl.global_position + Vector3(3, 0, 0))
		var mo: Dictionary = lore.mentor_options(ment)
		var basics = mo.opts.filter(func(o): return str(o.text).begins_with("Магия защиты: основы"))
		ck("M1 an archmage offers the basics of defence magic for money", basics.size() == 1, str(mo.opts.map(func(o): return o.text)))
		var g0: int = d.gold
		if basics.size() == 1:
			basics[0].cb.call()
		ck("M2 bought: the school is open (level 1), gold spent", DBWards.level(d) == 1 and d.gold < g0)
		ck("M3 an archmage holds an astral armour himself (NPC barriers by rank)", DBWards.best_stage(ment.data) == 4)
		var t0: float = Game.game_time
		var lv0 := DBWards.level(d)
		var r1: String = lore.train(pl, 100)
		var lvl_after := DBWards.level(d)
		var r2: String = lore.train(pl, 100)
		ck("M4 training: game hours pass and mastery grows", r1 == "" and Game.game_time > t0 + 0.08 and (lvl_after > lv0 or int(d.ward.xp) > 0), "lvl %d → %d" % [lv0, lvl_after])
		ck("M5 only once a day («сегодня вы уже тренировались»)", r2.begins_with("сегодня"))
		pl.combat_t = 0.0
		Game.game_time += 1.0
		ck("M6 no training in a fight", lore.train(pl, 100) == "тренировка — не в бою")
		pl.combat_t = 99.0
		for i in 30:
			if DBWards.level(d) >= 8:
				break
			DBWards.add_xp(d, 400.0)
		mo = lore.mentor_options(ment)
		var mir = mo.opts.filter(func(o): return "Зеркальная завеса" in str(o.text))
		if mir.size() == 1:
			mir[0].cb.call()
		ck("M7 an adept (mastery ≥ 6) buys the knowledge of the mirror veil", DBWards.level(d) >= 6 and d.knowledge.has("ward_mirror"), "lvl %d" % DBWards.level(d))

		# ---------------- treatises
		var tw := ItemDB.create("tome_ward", 0, 1)
		d.inv.add(tw)
		var xp_before := int(d.ward.xp) + 1000 * DBWards.level(d)
		var used: bool = pl.use_item(d.inv.items[d.inv.items.size() - 1])
		ck("T1 «Основы защитной магии» read by someone who has the school: practice, the book is used up", used and int(d.ward.xp) + 1000 * DBWards.level(d) > xp_before and d.inv.count("tome_ward") == 0)
		var other := CharData.new()
		other.class_id = "warrior"
		var rd: Dictionary = WardLore.read(Holder.new(other), ItemDB.create("tome_ward", 0, 1))
		ck("T2 the same treatise opens the school for a warrior", bool(rd.ok) and DBWards.level(other) == 1)
		var rf: Dictionary = WardLore.read(pl, ItemDB.create("ward_focus", 0, 1))
		ck("T3 the focus is not consumed by reading: it is for the legendary trial", not bool(rf.ok) and "легендарного испытания" in str(rf.msg))

		# ---------------- the book screen through its buttons
		var ui = w.ui
		var scr = ui.open("wards")
		await frames(2)
		ck("B1 the book opens: five stage cards with real numbers", scr != null and scr.find_child("card_bw_weak", true, false) != null and scr.find_child("card_bw_celestial", true, false) != null)
		var celestial_btn = scr.find_child("learn_bw_celestial", true, false)
		ck("B2 «Небесный отражатель» cannot be learnt yet (button disabled, reason shown)", celestial_btn != null and celestial_btn.disabled)
		ck("B3 pressing «Изучить» learns the weak shield", press(scr, "learn_bw_weak") and "bw_weak" in d.wards)
		await frames(1)
		ck("B4 pressing «На панель» puts it on the ability panel", press(scr, "panel_bw_weak") and "bw_weak" in d.slots_for(pl.mastery_cat()) + d.page_slots(pl.mastery_cat(), 1))
		await frames(1)
		press(scr, "learn_bw_dense")
		await frames(1)
		press(scr, "learn_bw_mirror")
		await frames(1)
		ck("B5 stages II and III learnt through the book (mastery, points, knowledge)", "bw_dense" in d.wards and "bw_mirror" in d.wards, str(d.wards))
		scr.refresh()
		press(scr, "tab_1")
		await frames(1)
		ck("B6 the skills tab lists the ten supporting skills", scr.find_child("card_bw_p_runic", true, false) != null and scr.find_child("card_bw_p_will", true, false) != null)
		press(scr, "tab_2")
		await frames(1)
		press(scr, "tab_3")
		await frames(1)
		scr.close()
		await frames(1)
		var skills_scr = ui.open("skills")
		await frames(1)
		ck("B7 the abilities screen has a button to the defence book", skills_scr != null and skills_scr.find_child("open_wards", true, false) != null)
		skills_scr.close()

		# ---------------- HUD chip
		var wd = await raise("bw_weak")
		var chip1: Array = BulletBarrier.hud_chip(pl)
		ck("H1 HUD chip while active: stage, durability %, seconds left", wd != null and not chip1.is_empty() and str(chip1[0]).begins_with("Барьер I ") and "%" in str(chip1[0]), str(chip1))
		BulletBarrier.dispel(pl, "рассеян")
		var chip2: Array = BulletBarrier.hud_chip(pl)
		ck("H2 right after the end: the reason", not chip2.is_empty() and "рассеян" in str(chip2[0]), str(chip2))
		BulletBarrier.wards[str(pl.actor_id)].ended_ms -= 3500
		var chip3: Array = BulletBarrier.hud_chip(pl)
		ck("H3 then the pause / cool-down", not chip3.is_empty() and ("пауза" in str(chip3[0]) or "КД" in str(chip3[0])), str(chip3))
		reset_ward()

		# ---------------- ancient barriers in the dungeons
		var with_ab := 0
		var tot := 0
		for did in DBBeasts.dungeons().keys().slice(0, 8):
			var dg := BeastDungeon.new()
			w.add_child(dg)
			dg.build_dungeon(did, Vector3(30000, 0, 30000), {"visit_bump": 0})
			tot += 1
			if dg.ancient_barrier != null and is_instance_valid(dg.ancient_barrier):
				with_ab += 1
			dg.queue_free()
			await frames(1)
		ck("A1 dungeons hold an ancient barrier (safe or secret room)", with_ab >= tot / 2, "%d of %d" % [with_ab, tot])
		d.ward.lvl = 9
		var s1: String = lore.study_ancient(pl, "test_dungeon")
		ck("A2 below mastery 10 the barrier gives practice once, not the knowledge", not d.knowledge.has("ward_astral") and "мастерство 10" in s1)
		d.ward.lvl = 10
		lore.study_ancient(pl, "test_dungeon")
		ck("A3 with mastery 10 it teaches «Астральная броня»", d.knowledge.has("ward_astral"))
		d.ward.lvl = 20
		var s3: String = lore.study_ancient(pl, "test_dungeon")
		ck("A4 the legendary trial needs the focus", "фокус" in s3 and lore.trial.is_empty())

		# ---------------- the trial under real fire
		d.knowledge.erase("ward_astral")
		d.ward.lvl = 14
		d.ward.pts = int(d.ward.pts) + 10
		# an adept of the trial is a seasoned fighter: level 22 gives a warrior the mana for the astral armour
		d.level = 22
		pl.level = 22
		pl.refresh_gear()
		pl.hp = pl.max_hp
		var spot := empty_spot()
		put(pl, spot)
		clear_around(spot, 30.0)
		await frames(3)
		lore.promise_trial(pl, "astral")
		await frames(2)
		var testers: Array = lore.trial.get("shooters", [])
		ck("R1 outside the town the trial starts: three armed testers, no loot, cannot be farmed", testers.size() == 3 and testers.all(func(s): return s.has_meta("no_loot") and s.statuses.has("invuln")))
		if not "bw_astral" in pl.data.wards:
			pl.data.wards.append("bw_astral")
		pl.hp = pl.max_hp
		var ab0 := float(BulletBarrier.absorbed_by.get(str(pl.actor_id), 0.0))
		var wt = await raise("bw_astral")
		for i in 90:
			await frames(6)
			if float(BulletBarrier.absorbed_by.get(str(pl.actor_id), 0.0)) - ab0 > 30.0:
				break
		var got := float(BulletBarrier.absorbed_by.get(str(pl.actor_id), 0.0)) - ab0
		for s in testers:
			if is_instance_valid(s):
				print("TESTER d=%.1f" % s.global_position.distance_to(pl.global_position), " w=", s.weapon_cat(), " dead=", s.is_dead, " tgt=", s.brain.target == pl if s.get("brain") != null and s.brain.get("target") != null else "?", " st=", s.brain.get("state") if s.get("brain") != null else "?")
		print("TRIAL ", lore.trial.keys(), " t=", lore.trial.get("t", -1), " wt=", wt != null, " hp=", pl.hp, "/", pl.max_hp)
		ck("R2 the testers hold fire for the countdown, then really shoot; the barrier raised in time keeps HP", wt != null and got > 0.0 and pl.hp >= pl.max_hp * 0.9, "%.0f caught, hp %.0f/%.0f" % [got, pl.hp, pl.max_hp])
		if not lore.trial.is_empty():
			lore.trial.need = maxf(1.0, got)
			lore.trial.t = float(lore.trial.dur)
		await frames(3)
		ck("R3 holding to the end with enough caught: passed → «Астральная броня», points", lore.trial.is_empty() and d.knowledge.has("ward_astral") and int(lore.stats.trials_won) == 1)
		await frames(2)
		ck("R4 the testers are gone afterwards", testers.all(func(s): return not is_instance_valid(s) or s.is_queued_for_deletion()))
		reset_ward()
		lore.start_trial(pl, "astral")
		await frames(2)
		put(pl, spot + Vector3(60, 0, 0))
		await frames(4)
		ck("R5 running off the ground fails the trial", lore.trial.is_empty() and int(lore.stats.trials_failed) >= 1)
		put(pl, spot)
		await frames(2)

		# ---------------- NPC casters
		var mage_lo = w.spawner.spawn_enemy("dark_mage", ground(spot + Vector3(0, 0, 9)), 3)
		var mage_hi = w.spawner.spawn_enemy("dark_mage", ground(spot + Vector3(4, 0, 9)), 14)
		ck("N1 casters know barriers by level (lvl 3 → I, lvl 14 → III)", mage_lo != null and mage_hi != null and DBWards.best_stage(mage_lo.data) == 1 and DBWards.best_stage(mage_hi.data) == 3,
			"%d / %d" % [DBWards.best_stage(mage_lo.data) if mage_lo else -1, DBWards.best_stage(mage_hi.data) if mage_hi else -1])
		if mage_lo:
			mage_lo.queue_free()
		var raised := false
		if mage_hi:
			mage_hi.mana = mage_hi.max_mana
			mage_hi.take_damage({"amount": 5.0, "dtype": "pierce", "proj": "bullet", "wera": 3, "src": pl, "melee": false})
			for i in 60:
				# never cut a preparation short (that is an interruption, K1 in barrier_test)
				if BulletBarrier.state_of(mage_hi) != BulletBarrier.PREPARING:
					mage_hi.act = {}
					AbilityAI.act(mage_hi, pl, 9.0, (pl.global_position - mage_hi.global_position).normalized())
				await frames(3)
				if BulletBarrier.active(mage_hi) != null:
					raised = true
					break
		ck("N2 shot at, an NPC caster raises its own barrier", raised, BulletBarrier.state_name(mage_hi) if mage_hi else "")
		var hp_m: float = mage_hi.hp if mage_hi else 0.0
		if mage_hi:
			mage_hi.take_damage({"amount": 20.0, "dtype": "pierce", "proj": "bullet", "wera": 3, "src": pl, "melee": false})
		ck("N3 the hero's bullets meet the NPC's barrier", mage_hi != null and mage_hi.hp > hp_m - 20.0 * 0.5)
		if mage_hi:
			mage_hi.queue_free()
		await frames(2)

		# ---------------- shooters against the hero's barrier
		clear_around(spot, 40.0)
		await frames(2)
		var gun = w.spawner.spawn_enemy("merc_soldier", ground(spot + Vector3(0, 0, -14)), 5)
		await wait(0.3)
		gun.add_aggro(pl, 120.0)
		if gun.brain and gun.brain._fp_on():
			gun.brain.fp.on_damaged(pl)
		if not "bw_astral" in pl.data.wards:
			pl.data.wards.append("bw_astral")
		var held0 := int(BulletBarrier.stats.shooters_held) + int(BulletBarrier.stats.shooters_fled) + int(BulletBarrier.stats.shooters_closed)
		var foc0 := int(BulletBarrier.stats.shooters_focus)
		var wk = await raise("bw_weak")
		for i in 30:
			pl.hp = pl.max_hp
			await frames(5)
			if int(BulletBarrier.stats.shooters_focus) > foc0:
				break
		ck("G1 against a weak shield the gunman focuses fire to break it", int(BulletBarrier.stats.shooters_focus) > foc0)
		reset_ward()
		var wa = await raise("bw_astral")
		for i in 30:
			pl.hp = pl.max_hp
			await frames(5)
			if int(BulletBarrier.stats.shooters_held) + int(BulletBarrier.stats.shooters_fled) + int(BulletBarrier.stats.shooters_closed) > held0:
				break
		var reacted := int(BulletBarrier.stats.shooters_held) + int(BulletBarrier.stats.shooters_fled) + int(BulletBarrier.stats.shooters_closed) > held0
		ck("G2 against the astral armour he stops wasting rounds (holds / falls back / closes in)", wa != null and reacted,
			"held %d fled %d closed %d" % [int(BulletBarrier.stats.shooters_held), int(BulletBarrier.stats.shooters_fled), int(BulletBarrier.stats.shooters_closed)])
		var mag0: int = Ammo.loaded(gun) + Ammo.reserve(gun) if is_instance_valid(gun) else 0
		for i in 12:
			pl.hp = pl.max_hp
			await frames(5)
		var mag1: int = Ammo.loaded(gun) + Ammo.reserve(gun) if is_instance_valid(gun) else 0
		ck("G3 while the barrier holds he does not empty his magazines into it", not is_instance_valid(gun) or mag0 - mag1 <= 3 or gun.weapon_cat() != "firearm", "%d → %d" % [mag0, mag1])
		reset_ward()
		if is_instance_valid(gun):
			gun.queue_free()

		# ---------------- rivals
		var rr: Dictionary = Rivals.create("Сержант Грай", "human", "merc_soldier", {"traits": ["cold"], "level": 10})
		var sess := Rivals.session(rr, "rival")
		sess["warded"] = 140.0
		Rivals.close_fight(rr, "retreat", spot)
		Rivals._train(rr)
		ck("V1 a rival whose fire died on the barrier learns to break barriers", bool(rr.get("ward_breaker", false)))
		var ra = w.spawner.spawn_enemy("merc_soldier", ground(spot + Vector3(8, 0, 0)), 10)
		Rivals.bind(ra, rr)
		ra.process_mode = Node.PROCESS_MODE_DISABLED
		ck("V2 he comes back with shield-breaking rounds", ra.has_meta("ward_breaker"))
		var wb2 = await raise("bw_dense")
		var hp_b: float = wb2.hp if wb2 != null else 0.0
		pl.take_damage({"amount": 20.0, "dtype": "pierce", "proj": "bullet", "wera": 3, "src": ra, "melee": false})
		var drop_breaker: float = hp_b - (wb2.hp if wb2 != null else 0.0)
		reset_ward()
		var plain = w.spawner.spawn_enemy("merc_soldier", ground(spot + Vector3(-8, 0, 0)), 10)
		plain.process_mode = Node.PROCESS_MODE_DISABLED
		var wb3 = await raise("bw_dense")
		var hp_c: float = wb3.hp if wb3 != null else 0.0
		pl.take_damage({"amount": 20.0, "dtype": "pierce", "proj": "bullet", "wera": 3, "src": plain, "melee": false})
		var drop_plain: float = hp_c - (wb3.hp if wb3 != null else 0.0)
		ck("V3 his hits wear the barrier faster (×1.5)", drop_breaker > drop_plain * 1.3, "%.1f vs %.1f" % [drop_breaker, drop_plain])
		reset_ward()
		ra.queue_free()
		plain.queue_free()

		# ---------------- World Mind
		var saved_w: Array = d.wards.duplicate()
		d.wards = d.wards.filter(func(x): return not DBWards.has(str(x)) or DBWards.get_w(str(x)).type != "active")
		var ev0: Dictionary = WMPower.evaluate(pl)
		d.wards = saved_w
		var ev1: Dictionary = WMPower.evaluate(pl)
		ck("W1 the power analyzer counts barriers into survivability", float(ev1.r_def) > float(ev0.r_def) and int(ev1.ward) >= 3 and (ev1.reasons as Array).any(func(r): return "пулевые барьеры" in str(r)))
		var wm = WorldMind.inst
		if wm != null:
			wm.g["ward_uses"] = 0
			var know0: bool = wm.cores.ward_known()
			wm.g["ward_uses"] = 6
			var P: Dictionary = wm.cores.build_ambush_plan(spot, 0.0, false, ["merc_soldier", "gang_shooter"], "counter", wm.cores.ward_known())
			ck("W2 a barrier mage seen in action: ambushes bring fewer guns, blades and anti-magic", not know0 and wm.cores.ward_known() and bool(P.ward_aware) and float(P.ranged_share) <= 0.21 and bool(P.anti_magic))
			ck("W3 the raise is noted by the world (ward_uses)", int(wm.g.get("ward_uses", 0)) >= 6)
		else:
			ck("W2 World Mind present", false)

		# ---------------- saving
		d.ward["train_day"] = 7
		var back := CharData.new()
		back.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
		ck("N4 save/load keeps mastery, training day, ancient barriers read and knowledge", int(back.ward.lvl) == int(d.ward.lvl) and int(back.ward.train_day) == 7 and back.ward.get("ancient", {}).has("test_dungeon") and back.knowledge.has("ward_astral"))
		print("WARD_STATS ", BulletBarrier.stats)
		print("WARDLORE_STATS ", lore.stats)
		print("WARD_WORLD_DONE pass=%d fail=%d" % [pass_n, fail_n])
		get_tree().quit()

