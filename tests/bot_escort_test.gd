extends Node
## FACTIONS & RIFTS §12 — a bot escorts an ally (a caravan on the road):
##  * a fitting bot nearby (defender) joins the caravan's guard; a cautious one
##    does not;
##  * it keeps beside the merchant while the caravan travels;
##  * attackers on the merchant are fought by the escort;
##  * badly hurt, it falls back; healed, it can take the post again;
##  * the caravan arrives → the escort is paid in experience and renown, the
##    Chronicle tells about it, the bot is free again.
## Prints ESCORT_DONE pass=N fail=M.

func _ready() -> void:
	seed(8181)
	get_tree().root.theme = UITheme.make()
	SaveSys.delete_all()
	Chronicle.clear()
	Profile.new_character("Странник", "warrior", false, {"skin": 1, "hair": 1, "hair_color": 1, "beard": 1, "cloth": 0})
	Profile.world_seed = 818181
	Profile.current_era = 0
	Settings.cinematics = 0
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
	func noted(sub: String) -> bool:
		for n in notes:
			if sub in n:
				return true
		return false
	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		Events.notify.connect(func(t, _c = null): notes.append(str(t)))
		_run()
	func put(p: Vector3) -> void:
		if w.terrain and w.terrain.has_method("force_load_around"):
			w.terrain.force_load_around(p)
		p.y = w.ground_height(p) + 0.3
		pl.global_position = p
		pl.velocity = Vector3.ZERO
	func bot(nm: String, arche: String, p: Vector3):
		var rec: Dictionary = w.legends.new_record(nm, {"level": int(pl.level) + 2, "archetype": arche, "class_id": "warrior"})
		rec.pos = [p.x, p.z]
		var n = w.spawner.spawn_bot(rec, p)
		if n:
			w.sim.active[rec.id] = n
		return n

	func _run() -> void:
		await wait(4.0)
		w = Game.world
		pl = w.player
		pl.apply_status("invuln", 999999.0)
		var bv = w.sys("ventures")
		var wild: Vector3 = w.director._wild_pos(pl.global_position, 160.0, 240.0)
		if wild == Vector3.INF:
			wild = pl.global_position + Vector3(220, 0, 0)
		put(wild)
		await wait(2.0)
		for a in Game.actors_near(pl.global_position, 90.0):
			if a != pl and is_instance_valid(a) and not a.is_dead and (Game.is_enemy(pl, a) or a.get("role") == "bot"):
				a.queue_free()
		await wait(0.3)
		var p0: Vector3 = pl.global_position + Vector3(6, 0, 0)
		var timid = bot("Робкий Сава", "cautious", p0 + Vector3(-4, 0, 6))
		var guard = bot("Страж Ольгерд", "defender", p0 + Vector3(-8, 0, -6))
		ck("bots placed (a defender and a cautious one)", guard != null and timid != null)
		var dest := Vector3(p0.x + 70.0, 0, p0.z)
		var q := {"id": "", "objectives": [{"pos": [dest.x, dest.z], "from": [p0.x, p0.z]}]}
		w.director.start_caravan(q, false)
		var e: Dictionary = w.director.active_events()[-1]
		e.data.ambush_at = 2.0        # no scripted ambush: this test brings its own attacker
		var leader = e.data.leader
		for i in 12:
			await wait(0.25)
			if e.data.get("bot_escort") != null:
				break
		ck("a defender bot nearby joins the caravan's guard", e.data.get("bot_escort") == guard and guard.has_meta("escorting") and noted("присоединяется к охране каравана"), str(notes))
		ck("…the cautious one does not", not timid.has_meta("escorting"))
		var far := 0.0
		await wait(3.5)           # it walks up to the merchant first (it starts ~10 m away; the join tick is once a second)
		for i in 8:
			await wait(0.5)
			far = maxf(far, guard.global_position.distance_to(leader.global_position))
		var moved: float = Vector2(leader.global_position.x - p0.x, leader.global_position.z - p0.z).length()
		ck("…it keeps beside the merchant on the road (caravan moved %.0f m, escort at most %.1f m away)" % [moved, far], moved > 4.0 and far < 6.5)
		# an attacker on the merchant
		var foe = w.spawner.spawn_enemy(DBEras.era(0).enemies[0], leader.global_position + Vector3(-5, 0, 3), 1)
		var hp0: float = foe.hp if foe else 0.0
		if foe:
			foe.add_aggro(leader, 60.0)
		var fought := false
		for i in 30:
			await wait(0.25)
			if foe == null or not is_instance_valid(foe) or foe.is_dead or foe.hp < hp0:
				fought = true
				break
		ck("an attacker on the merchant is fought by the escort", fought and (guard.brain.goal == "fight" or foe == null or not is_instance_valid(foe) or foe.is_dead or foe.hp < hp0), "goal=%s" % guard.brain.goal)
		if foe and is_instance_valid(foe) and not foe.is_dead:
			foe.die(guard)
		await wait(0.5)
		# badly hurt → falls back
		notes.clear()
		guard.hp = guard.max_hp * 0.2
		bv._tick_escorts()          # the same tick, before the bot can drink a potion
		await wait(0.2)
		ck("badly hurt, the escort falls back", not guard.has_meta("escorting") and e.data.get("bot_escort") == null and noted("отходит от каравана") and int(bv.d.stats.escorts_fled) == 1, str(notes))
		guard.hp = guard.max_hp
		guard.brain.goal = "idle"
		guard.global_position = leader.global_position + Vector3(4, 0, 0)
		for i in 12:
			await wait(0.25)
			if e.data.get("bot_escort") != null:
				break
		ck("…healed, it takes the post again", e.data.get("bot_escort") == guard,
			"wants=%s goal=%s hp=%.0f/%.0f metas=%s active=%s d=%.1f" % [str(bv.wants_escort(guard)), str(guard.brain.goal), guard.hp, guard.max_hp, str(guard.get_meta_list()),
			str(w.sim.active.values().has(guard)), guard.global_position.distance_to(leader.global_position)])
		# arrival
		var r: Dictionary = guard.record
		var xp0: int = int(guard.data.xp)
		var lvl0: int = int(r.level)
		var ren0: float = float(r.get("renown", 0.0))
		var ch0: int = Chronicle.events.size()
		var at := Vector3(dest.x - 6.0, 0, dest.z)
		at.y = w.ground_height(at) + 0.3
		leader.global_position = at
		guard.global_position = at + Vector3(2, 0, 0)
		for i in 12:
			await wait(0.25)
			if not w.director.active_events().has(e):
				break
		var told := false
		for ev in Chronicle.events.slice(ch0):
			if str(ev.get("type", "")) == "activity_done" and "охрана каравана" in str(ev.get("extra", {}).get("activity", "")):
				told = true
		ck("the caravan arrives", not w.director.active_events().has(e))
		ck("…the escort is paid in experience and renown", (int(guard.data.xp) > xp0 or int(r.level) > lvl0) and int(r.data.get("xp", -1)) == int(guard.data.xp) and float(r.get("renown", 0.0)) > ren0 and int(bv.d.stats.escorts_done) == 1, "xp %d→%d lvl %d→%d renown %.0f→%.0f" % [xp0, int(guard.data.xp), lvl0, int(r.level), ren0, float(r.get("renown", 0.0))])
		ck("…the Chronicle tells about it, the bot is free again", told and not guard.has_meta("escorting"))
		ck("…escort stats are in the save state", int(bv.d.stats.escorts) >= 2)
		print("ESCORT_DONE pass=%d fail=%d" % [pass_n, fail_n])
		get_tree().quit()
