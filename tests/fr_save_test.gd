extends Node
## FACTIONS & RIFTS §14 / control check 16: the new state survives a restart,
## and an older save (without any of the new keys) still loads and plays.
##  A) build state: faction membership + reputation + rank, an active era
##     activity, a finished one, a held control point, a won trial (+ title
##     achievement), a dug relic cache, a bot inside a rift, a rift results
##     log, a defeated unique boss, chronicle entries;
##  B) save → reload the profile and restart the world from disk → compare;
##     the active activity rebuilds its live content;
##  C) strip every new key from the world file (an «old» save) → restart →
##     the subsystems start with defaults, membership is kept, a new activity
##     can be taken and the world keeps running.
## Prints FR_SAVE_DONE pass=N fail=M.

const NEW_KEYS := ["era_acts", "ventures", "territory", "challenges", "relic_hunters", "rift_log", "faction_ops"]

func _ready() -> void:
	seed(6161)
	get_tree().root.theme = UITheme.make()
	SaveSys.delete_all()
	Chronicle.clear()
	Profile.new_character("Странник", "warrior", false, {"skin": 1, "hair": 1, "hair_color": 1, "beard": 1, "cloth": 0})
	Profile.world_seed = 616161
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
	func restart() -> void:
		SaveSys.load_profile()
		Game.start("world")
		await wait(1.0)
		var guard := 0
		while (Game.player == null or not is_instance_valid(Game.player) or Game.world == null or Game.world.get("quests") == null) and guard < 300:
			guard += 1
			await get_tree().process_frame
		await wait(3.0)
		w = Game.world
		pl = w.player
		pl.apply_status("invuln", 999999.0)
	func kill(a) -> void:
		if a == null or not is_instance_valid(a) or a.is_dead:
			return
		a.statuses.erase("invuln")
		a.hp = 1.0
		a.take_damage({"amount": 99999.0, "src": pl, "dtype": "fire", "school": "fire", "melee": false, "knock": 0.0, "status": {}})
		if not a.is_dead:
			a.die(pl)

	func _run() -> void:
		await wait(4.0)
		w = Game.world
		pl = w.player
		pl.apply_status("invuln", 999999.0)
		var ea = w.sys("era_acts")
		var bv = w.sys("ventures")
		var ter = w.sys("territory")
		var chs = w.sys("challenges")
		var rh = w.sys("relic_hunters")
		# ---------------------------------------------------------- A) build state
		w.factions.st["steel_lion"].trial_done = true
		w.factions.join("steel_lion")
		w.factions.add_rep("steel_lion", 140.0, "тест")
		var fo = w.sys("faction_ops")
		fo.fac("steel_lion").promoted = 1
		# finished activity (spells only)
		var qd: Dictionary = ea.start("magic_trial")
		await wait(0.6)
		for a in ea.live.get(qd.id, {}).get("actors", []).duplicate():
			if is_instance_valid(a) and str(a.get_meta("act_role", "")) == "marked":
				kill(a)
		await wait(0.5)
		# active activity
		var qa: Dictionary = ea.start("relic_search")
		await wait(0.5)
		# control point held
		var pid := ""
		for p in w.gen.pois:
			if p.type == "cp":
				pid = p.id
				break
		if pid != "":
			w.factions.capture_point(pid, "player", pl)
			ter.d.held[pid] = {"prev": "", "retake_t": 9999.0, "day": Game.day()}
		# trial won → title
		chs.on_result("waves", true, 5)
		# a relic cache dug by the hero
		var rpid := ""
		for p in w.gen.pois:
			if p.type == "ruins":
				rpid = p.id
				break
		rh.d.dug[rpid] = Game.day()
		# a bot inside a rift
		var rec: Dictionary = w.legends.new_record("Искатель Тарн", {"level": 9, "archetype": "treasure", "pos": [3000.0, 3000.0]})
		rec["in_rift"] = true
		bv.d.in_rift[rec.id] = {"until": Game.game_time + 5.0, "rift": "Забытое измерение", "pid": "", "x": 3000.0, "z": 3000.0}
		# a rift results log entry
		w._log_rift({"title": "Пустота Хроноса", "secs": 200, "kills": 11, "gold": 140, "xp": 300, "levels": 0, "items": ["Осколок Хроноса"], "day": 1})
		# a unique boss defeated
		Profile.boss_defeated("executioner")
		var chron_a: int = Chronicle.events.size()
		ck("A) state built: member, activity active + one done, point held, trial won, cache dug, bot in a rift", w.factions.member_of() == "steel_lion" and qa.state == "active" and qd.state == "done" and pid != "" and int(chs.rec("waves").wins) == 1 and rec.get("in_rift", false))
		# ---------------------------------------------------------- B) save → restart → compare
		var rep_a: float = w.factions.rep("steel_lion")
		var rank_a: String = w.factions.rank_name("steel_lion")
		ck("B) save written", SaveSys.save_game())
		await restart()
		ea = w.sys("era_acts")
		bv = w.sys("ventures")
		ter = w.sys("territory")
		chs = w.sys("challenges")
		rh = w.sys("relic_hunters")
		ck("…membership, reputation and rank survive the restart", w.factions.member_of() == "steel_lion" and absf(w.factions.rep("steel_lion") - rep_a) < 0.5 and w.factions.rank_name("steel_lion") == rank_a, "%s %.0f/%.0f" % [w.factions.rank_name("steel_lion"), w.factions.rep("steel_lion"), rep_a])
		var qa2: Dictionary = {}
		for q in w.quests.active():
			if q.get("act", "") == "relic_search":
				qa2 = q
		await wait(1.0)
		var objs: int = 0
		for o in ea.live.get(qa2.get("id", "-"), {}).get("objs", []):
			if is_instance_valid(o) and o is EventObject and not o.used:
				objs += 1
		ck("…the active activity is in the journal and its finds are back in the world", not qa2.is_empty() and objs == 3, "objs=%d" % objs)
		ck("…the finished activity is remembered (once a day)", int(ea.d.last.get("magic_trial", -1)) == Game.day() and int(ea.stat("magic_trial").done) == 1 and not ea.can_start("magic_trial").ok)
		ck("…the held control point is still ours", ter.d.held.has(pid) and w.factions.points[pid].owner == "player")
		ck("…the trial record and its title achievement are kept", int(chs.rec("waves").wins) == 1 and Profile.achievements.has("trial_waves") and Profile.achievements.has("faction_joined"))
		ck("…the dug relic cache stays dug", rh.d.dug.has(rpid) and not rh.cache_ready(rpid))
		var rec2: Dictionary = w.legends.record(rec.id)
		ck("…the bot is still inside the rift (not in the world)", rec2.get("in_rift", false) and bv.d.in_rift.has(rec.id) and not w.sim.active.has(rec.id))
		ck("…the rift results log is kept", (Game.world_state.get("rift_log", []) as Array).size() == 1 and int(Game.world_state.rift_log[0].kills) == 11)
		ck("…the defeated unique boss stays defeated", "executioner" in Profile.progress(0).bosses)
		ck("…the Chronicle is kept", Chronicle.events.size() >= chron_a)
		# ---------------------------------------------------------- C) an older save without the new keys
		var path: String = SaveSys.WORLD_FMT % 0
		var ws: Dictionary = SaveSys.read_json(path)
		for k in NEW_KEYS:
			ws.erase(k)
		var quests_kept: Array = []
		for q in ws.get("quests", {}).get("active", []):
			if not q.has("act"):
				quests_kept.append(q)
		if ws.has("quests") and ws.quests.has("active"):
			ws.quests.active = quests_kept
		SaveSys.write_json(path, ws)
		var stripped: Dictionary = SaveSys.read_json(path)
		ck("C) an «old» world save without any new key", NEW_KEYS.all(func(k): return not stripped.has(k)))
		await restart()
		ea = w.sys("era_acts")
		bv = w.sys("ventures")
		ck("…it loads: the world runs, the subsystems start with defaults", w != null and pl != null and ea != null and ea.d.has("last") and bv.d.has("in_rift") and w.sys("territory").d.has("held") and w.sys("challenges").d.has("rec"))
		ck("…older state is kept (membership)", w.factions.member_of() == "steel_lion")
		var qn: Dictionary = ea.start("monster_hunt")
		await wait(0.6)
		ck("…a new activity can be taken right away", not qn.is_empty() and qn.state == "active" and ea.live.has(qn.id))
		ck("…heralds are in the towns again", ea.markers().size() > 0)
		await wait(3.0)
		ck("…and it keeps running and saving", SaveSys.save_game())
		print("FR_SAVE_DONE pass=%d fail=%d" % [pass_n, fail_n])
		get_tree().quit()
