extends Node
## FACTIONS & RIFTS §11: the five rare trials, played through the arbiter.
##  * an arbiter stands in a town and is on the map; his dialog lists the
##    trials with requirements and records;
##  * Арена Пяти Волн: five growing waves, the fifth with an elite → reward,
##    first-win title, a heroic deed for promotion;
##  * Испытание Чемпиона: no potions (a potion is refused), the champion is an
##    elite fighter, a 3-minute limit fails the trial;
##  * Проклятая Сокровищница: chests feed the curse and wake guardians, the
##    seal weakens it once, a strong curse hurts, walking out scores the chests;
##  * Разлом Выживания: the safe circle shrinks, enemies keep coming, outside
##    hurts, 90 s survived = win;
##  * Испытание Мастера: needs weapon mastery 3, magic is refused, three masters;
##  * one rewarded attempt a day, surrender = failed attempt, death fails the
##    trial and returns the hero; records are saved.
## Prints CHALLENGES_DONE pass=N fail=M.

func _ready() -> void:
	seed(9191)
	get_tree().root.theme = UITheme.make()
	SaveSys.delete_all()
	Chronicle.clear()
	Profile.new_character("Претендент", "warrior", false, {"skin": 1, "hair": 1, "hair_color": 1, "beard": 1, "cloth": 0})
	Profile.world_seed = 919191
	Profile.current_era = 0
	Settings.cinematics = 0
	var h := H.new()
	get_tree().root.add_child.call_deferred(h)
	Game.start("world")

class H:
	extends Node
	var pass_n := 0
	var fail_n := 0
	var notes: Array = []
	var w
	var pl
	var ch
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
		Events.banner.connect(func(t, s, _c = null): notes.append(str(t) + " " + str(s)))
		_run()
	func noted(sub: String) -> bool:
		for n in notes:
			if sub in n:
				return true
		return false
	func put(p: Vector3) -> void:
		if w.terrain and w.terrain.has_method("force_load_around"):
			w.terrain.force_load_around(p)
		p.y = w.ground_height(p) + 0.3
		pl.global_position = p
		pl.velocity = Vector3.ZERO
	func close_ui() -> void:
		for i in 6:
			if w.ui.top_name() != "":
				w.ui.close_top()
				await get_tree().process_frame
	func run() -> ChallengeRun:
		return w.dim_node.challenge if w.dim_node != null and w.dim_node.get("challenge") != null else null
	func kill_all(r: ChallengeRun) -> void:
		for a in r._alive():
			a.die(pl)
	func back_to_world() -> void:
		if w.dimension != "":
			w.dim_node.finish_and_leave()
			await wait(1.0)
		while Time.get_ticks_msec() < int(w.portal_block_until) + 100:
			await wait(0.2)
	func fresh_day(id: String) -> void:
		ch.d.last_day.erase(id)

	func _run() -> void:
		await wait(4.0)
		w = Game.world
		pl = w.player
		ch = w.sys("challenges")
		pl.apply_status("invuln", 999999.0)
		ck("challenges subsystem is attached", ch != null and Challenges.inst == ch)
		# ---------------------------------------------------------- 1. arbiter in a town
		var town = null
		for s in w.gen.settlements:
			if str(s.get("type", "")) in Challenges.ARBITER_TYPES:
				town = s
				break
		ck("1) the world has a town for the arbiter", town != null)
		put(Vector3(town.pos.x + 6.0, 0, town.pos.y + 6.0))
		var arb = null
		for i in 30:
			await wait(0.3)
			for a in Game.actors_near(pl.global_position, 60.0):
				if a.has_meta("arbiter"):
					arb = a
					break
			if arb != null:
				break
		ck("…an arbiter of trials stands there", arb != null and "Арбитр" in arb.display_name)
		var mk := false
		for m in w.map_markers():
			if m.kind == "arbiter":
				mk = true
		ck("…and is on the map", mk)
		if arb != null and w.dialogs.has_method("open_npc"):
			w.dialogs.open_npc(arb)
		else:
			ch.arbiter_dialog(arb)
		await wait(0.3)
		ck("…talking opens the list of five trials", w.ui.top_name() == "dialog")
		await close_ui()
		var cs: Dictionary = ch.can_start("waves")
		ck("2) requirements: a level-1 hero is refused («%s»)" % cs.reason, not cs.ok and "уровень" in cs.reason)
		pl.data.level = 12
		pl.level = 12
		# ---------------------------------------------------------- 3. five waves
		ck("3) Арена Пяти Волн starts in its own arena", ch.start("waves") and w.dimension == "challenge" and run() != null and run().id == "waves")
		await wait(0.5)
		var r := run()
		ck("…wave 1: %d enemies" % r._alive().size(), r.stage == 1 and r._alive().size() >= 3)
		var counts: Array = []
		var elite := false
		for n in 5:
			for i in 30:
				await wait(0.3)
				if r.stage == n + 1 and not r._alive().is_empty():
					break
			counts.append(r._alive().size())
			for a in r._alive():
				if a.elite:
					elite = true
			kill_all(r)
			await wait(0.5)
		for i in 20:
			await wait(0.3)
			if r.finished:
				break
		ck("…the waves grow %s and the fifth has an elite" % str(counts), counts.size() == 5 and int(counts[3]) > int(counts[0]) and elite)
		var g0: int = pl.data.gold
		ck("…five waves beaten: success, exit, record", r.finished and r.success and w.dim_node.done and int(ch.rec("waves").wins) == 1 and int(ch.rec("waves").best) == 5)
		ck("…first win: a title and a reward", noted("Титул") and noted("Награда за «Арена Пяти Волн»"))
		ck("…a won trial is a heroic deed for promotion", FactionOps.inst != null and int(FactionOps.inst.d.deeds.get("trial", 0)) >= 1 and FactionOps.inst.deed_ok("hero"))
		await back_to_world()
		ck("…back in the world; the same trial is closed for today", w.dimension == "" and not ch.can_start("waves").ok)
		# ---------------------------------------------------------- 4. champion
		notes.clear()
		ck("4) Испытание Чемпиона starts", ch.start("champion") and run() != null and run().id == "champion")
		await wait(0.5)
		r = run()
		var champ = r._alive()[0] if not r._alive().is_empty() else null
		ck("…an elite champion, hostile", champ != null and champ.elite and Game.is_enemy(pl, champ))
		var pot := ItemDB.create("potion_hp", 0, 1)
		pl.data.inv.add(pot)
		var used: bool = pl.use_item(pot)
		ck("…a potion is refused by the rules", not used and noted("Зелья запрещены"))
		r.t = ChallengeRun.CHAMPION_TIME + 0.1
		await wait(0.8)
		ck("…3 minutes passed: the trial fails", r.finished and not r.success and noted("Время вышло"))
		await back_to_world()
		fresh_day("champion")
		ch.start("champion")
		await wait(0.5)
		r = run()
		kill_all(r)
		await wait(0.8)
		ck("…the champion beaten: success", r.finished and r.success and int(ch.rec("champion").wins) == 1)
		ck("…the rule is lifted after the trial", not ChallengeRun.rule("no_potions"))
		await back_to_world()
		# ---------------------------------------------------------- 5. vault
		notes.clear()
		ck("5) Проклятая Сокровищница starts", ch.start("vault") and run() != null and run().id == "vault")
		await wait(0.5)
		r = run()
		ck("…five chests, a seal and an open exit", r.chests.size() == 5 and r.seal != null)
		var c0: float = r.curse
		r.chests[0].interact(pl)
		await wait(0.3)
		ck("…a chest feeds the curse (+%d%%) and wakes guardians (%d)" % [int(r.curse - c0), r._alive().size()], r.curse >= c0 + 17.0 and r._alive().size() >= 2 and r.score == 1)
		kill_all(r)
		r.curse = 70.0
		var cb: float = r.curse
		r.seal.interact(pl)
		var c1: float = r.curse
		r.seal.on_use.call(pl)
		ck("…the seal weakens the curse once (%.0f → %.0f, second use %.0f)" % [cb, c1, r.curse], c1 < cb - 30.0 and r.seal.used and absf(r.curse - c1) < 2.0)
		r.curse = 100.0
		pl.statuses.erase("invuln")
		var hp0: float = pl.hp
		await wait(1.3)
		ck("…a full curse hurts (%.0f → %.0f)" % [hp0, pl.hp], pl.hp < hp0)
		pl.hp = pl.max_hp
		pl.apply_status("invuln", 999999.0)
		r.curse = 0.0
		r.chests[1].interact(pl)
		kill_all(r)
		var gv: int = pl.data.gold
		w.dim_node.finish_and_leave()
		await wait(1.0)
		ck("…walking out scores the chests (2): success and gold for each", int(ch.rec("vault").wins) == 1 and int(ch.rec("vault").best) == 2 and pl.data.gold > gv and w.dimension == "")
		await back_to_world()
		# ---------------------------------------------------------- 6. survival
		ck("6) Разлом Выживания starts", ch.start("survival") and run() != null and run().id == "survival")
		await wait(0.5)
		r = run()
		var r0: float = r.safe_r
		await wait(3.0)
		ck("…the safe circle shrinks (%.1f → %.1f) and enemies keep coming (%d)" % [r0, r.safe_r, r._alive().size()], r.safe_r < r0 and r._alive().size() >= 1)
		pl.statuses.erase("invuln")
		pl.hp = pl.max_hp
		kill_all(r)
		var edge: Vector3 = w.dim_node.center + Vector3(r.safe_r + 4.0, 0.3, 0)
		pl.global_position = edge
		var hp1: float = pl.hp
		await wait(1.2)
		ck("…outside the circle hurts (%.0f → %.0f)" % [hp1, pl.hp], pl.hp < hp1)
		pl.hp = pl.max_hp
		pl.apply_status("invuln", 999999.0)
		pl.global_position = w.dim_node.center + Vector3(0, 0.3, 0)
		r.t = ChallengeRun.SURVIVE_TIME - 0.2
		await wait(0.8)
		ck("…90 seconds survived: success", r.finished and r.success and int(ch.rec("survival").best) == 90)
		await back_to_world()
		# ---------------------------------------------------------- 7. master
		var cat: String = pl.weapon_cat()
		pl.data.add_mastery_xp(cat, 0.0)
		if pl.data.mastery.has(cat):
			pl.data.mastery[cat].lvl = 1
			pl.data.mastery[cat].xp = 0
		var ms: Dictionary = ch.can_start("master")
		ck("7) Испытание Мастера needs weapon mastery 3 («%s»)" % ms.reason, not ms.ok and "владение" in ms.reason)
		for i in 40:
			if pl.data.mastery_level(cat) >= 3:
				break
			pl.data.add_mastery_xp(cat, 500.0)
		ck("…mastery reached (%s %d)" % [cat, pl.data.mastery_level(cat)], ch.can_start("master").ok)
		notes.clear()
		ch.start("master")
		await wait(0.5)
		r = run()
		var spell_ok: bool = pl.use_ability("fireball", Vector3(0, 0, -1))
		ck("…magic is refused by the rules", not spell_ok and noted("Магия запрещена"))
		var names: Array = []
		for n in 3:
			for i in 20:
				await wait(0.3)
				if r.stage == n + 1 and not r._alive().is_empty():
					break
			for a in r._alive():
				names.append(a.display_name)
			kill_all(r)
			await wait(0.4)
		for i in 15:
			await wait(0.3)
			if r.finished:
				break
		ck("…three masters in a row %s → success" % str(names), names.size() >= 3 and r.finished and r.success)
		await back_to_world()
		# ---------------------------------------------------------- 8. surrender and death
		fresh_day("waves")
		ch.start("waves")
		await wait(0.5)
		r = run()
		var wins0: int = int(ch.rec("waves").wins)
		var tries0: int = int(ch.rec("waves").tries)
		var ex = null
		for c in w.dim_node.get_children():
			if c is Dimension.DimensionExit and c.retreat:
				ex = c
		ck("8) a trial has a surrender portal", ex != null)
		r.on_leave()
		var fin: bool = r.finished and not r.success
		w.leave_dimension(false)
		await wait(1.0)
		ck("…surrender: a failed attempt, back in the world", fin and int(ch.rec("waves").wins) == wins0 and int(ch.rec("waves").tries) == tries0 and w.dimension == "")
		await back_to_world()
		fresh_day("champion")
		ch.start("champion")
		await wait(0.5)
		r = run()
		pl.statuses.erase("invuln")
		pl.die(null)
		await wait(0.5)
		ck("…death fails the trial", r.finished and not r.success)
		await wait(2.0)
		await close_ui()
		w._respawn()
		await wait(1.0)
		ck("…and the hero returns to the world", w.dimension == "" and not pl.is_dead)
		pl.apply_status("invuln", 999999.0)
		# ---------------------------------------------------------- 9. save
		var ok_save: bool = SaveSys.save_game()
		var ws: Dictionary = SaveSys.load_world_state(0)
		ck("9) records are in the save", ok_save and int(ws.get("challenges", {}).get("rec", {}).get("waves", {}).get("wins", 0)) >= 1 and int(ws.get("challenges", {}).get("rec", {}).get("vault", {}).get("best", 0)) == 2)
		print("CHALLENGES_DONE pass=%d fail=%d" % [pass_n, fail_n])
		get_tree().quit()
