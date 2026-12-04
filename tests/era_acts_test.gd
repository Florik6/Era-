extends Node
## FACTIONS & RIFTS §9 + §12 + §13: era activities on one core, bots using the
## new content, and the rift results screen.
##  * a herald offers today's five activities of the era;
##  * every one of the 25 activities starts and builds real content (smoke);
##  * duel: bouts to the yield, a local bot enters the lists, killing the
##    opponent is a disgrace, leaving the ring loses;
##  * hunt: tracks reveal the quarry; a rival hunter bot races for it — his kill
##    fails the quest; the hero's kill completes it; a boss hunt spawns a boss;
##  * defend: protected NPCs, waves on them, a friendly bot answers the call,
##    a death lowers the reward, everyone dead fails it;
##  * search: finds, guards, an ambush on the last one;
##  * clear: spell-only guardians re-form after a weapon kill; a prototype
##    weapon trial counts only kills made with it; a commander after the squad;
##  * activate: parts → device → stay in the zone (the zone burns), three
##    stabilizers one after another;
##  * expedition: a portal to a rift; cleared → the quest completes and the
##    results screen lists what was brought out;
##  * bots: one walks into a rift, vanishes, comes back (or not); background
##    characters do activities and join the organisation that offers them;
##  * everything is in the save.
## Prints ERA_ACTS_DONE pass=N fail=M.

func _ready() -> void:
	seed(5151)
	get_tree().root.theme = UITheme.make()
	SaveSys.delete_all()
	Chronicle.clear()
	Profile.new_character("Странник", "warrior", false, {"skin": 1, "hair": 1, "hair_color": 1, "beard": 1, "cloth": 0})
	Profile.world_seed = 515151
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
	var ea
	var bv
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
	func spot(q: Dictionary) -> Vector3:
		var p := Vector3(float(q.spot[0]), 0, float(q.spot[1]))
		p.y = w.ground_height(p)
		return p
	func L(q: Dictionary) -> Dictionary:
		return ea.live.get(q.get("id", ""), {})
	func cur(q: Dictionary) -> Dictionary:
		return w.quests.current_obj(q)
	func marked(q: Dictionary, role: String) -> Array:
		var out: Array = []
		for a in L(q).get("actors", []):
			if is_instance_valid(a) and not a.is_dead and str(a.get_meta("act_role", "")) == role and str(a.get_meta("act_q", "")) == q.id:
				out.append(a)
		return out
	func objs_of(q: Dictionary, kind: String) -> Array:
		var out: Array = []
		for o in L(q).get("objs", []):
			if is_instance_valid(o) and o is EventObject and o.kind == kind and not o.used:
				out.append(o)
		return out
	func use_all(q: Dictionary, kind: String) -> int:
		var n := 0
		for o in objs_of(q, kind):
			o.interact(pl)
			n += 1
		return n
	func kill(a, by, school := "") -> void:
		if a == null or not is_instance_valid(a) or a.is_dead:
			return
		a.statuses.erase("invuln")
		a.blocking = false
		a.last_hit_school = school
		a.hp = 1.0
		a.take_damage({"amount": 99999.0, "src": by, "dtype": "fire" if school != "" else "slash", "school": school, "melee": school == "", "knock": 0.0, "status": {}})
		if not a.is_dead:
			a.die(by)
	func clear_hostiles(c: Vector3, r: float) -> void:
		for a in Game.actors_near(c, r):
			if a != pl and is_instance_valid(a) and not a.is_dead and Game.is_enemy(pl, a) and not a.has_meta("act_q"):
				a.queue_free()
	func bot(nm: String, arche: String, p: Vector3, lvl: int = -1):
		var rec: Dictionary = w.legends.new_record(nm, {"level": lvl if lvl > 0 else int(pl.level), "archetype": arche, "class_id": "warrior"})
		rec.pos = [p.x, p.z]
		var n = w.spawner.spawn_bot(rec, p)
		if n:
			w.sim.active[rec.id] = n
		return n
	func era(e: int) -> void:
		Profile.current_era = e

	func _run() -> void:
		await wait(4.0)
		w = Game.world
		pl = w.player
		ea = w.sys("era_acts")
		bv = w.sys("ventures")
		pl.apply_status("invuln", 999999.0)
		pl.data.gold = 2000
		ck("era activities and bot ventures are attached", ea != null and bv != null)
		ck("25 activities: five per era on seven mechanics", EraActivities.ACTS.size() == 25 and EraActivities.of_era(0).size() == 5 and EraActivities.of_era(4).size() == 5)
		# ---------------------------------------------------------- herald
		ck("a herald stands in town (map marker)", ea.markers().size() > 0)
		var hn = null
		for sid in w.settlement_npcs:
			for n in w.settlement_npcs[sid]:
				if is_instance_valid(n) and n.has_meta("herald"):
					hn = n
		if hn != null:
			w.dialogs.open_npc(hn)
			await wait(0.2)
		ck("talking to the herald opens today's activities", w.ui.top_name() == "dialog")
		await close_ui()
		# ---------------------------------------------------------- 1. all 25 start and build content
		var smoke_ok := 0
		var smoke_bad: Array = []
		for e in 5:
			era(e)
			for id in EraActivities.of_era(e):
				var q: Dictionary = ea.start(id)
				await wait(0.35)
				var lv: Dictionary = L(q)
				var content: int = lv.get("objs", []).size() + lv.get("actors", []).size()
				if not q.is_empty() and q.state == "active" and content > 0:
					smoke_ok += 1
				else:
					smoke_bad.append(id)
				if not q.is_empty():
					w.quests.abandon(q.id)
				await wait(0.1)
		era(0)
		await wait(0.5)
		ck("1) all 25 activities start with real content (%d/25)" % smoke_ok, smoke_ok == 25, str(smoke_bad))
		ck("…abandoned ones leave no live content behind", ea.live.is_empty())
		# ---------------------------------------------------------- 2. tourney (duel core)
		var q2: Dictionary = ea.start("tourney")
		var s2 := spot(q2)
		put(s2 + Vector3(2, 0, 0))
		clear_hostiles(s2, 60.0)
		var opp = null
		for i in 20:
			await wait(0.5)
			opp = L(q2).get("opp")
			if opp != null and is_instance_valid(opp):
				break
		ck("2) the tourney: a ring and the first opponent", opp != null and is_instance_valid(opp) and opp.team == "duel" and L(q2).objs.size() > 0)
		opp.hp = opp.max_hp * 0.2
		await wait(0.6)
		ck("…brought to 25%% HP he yields (alive) and the bout counts", int(cur(q2).get("cur", 0)) == 1 and is_instance_valid(opp) and not opp.is_dead,
			"cur=%d paused=%s ui=«%s» opp hp %.0f/%.0f yielding=%s role=%s q=%s" % [int(cur(q2).get("cur", 0)), str(get_tree().paused), w.ui.top_name(), opp.hp if is_instance_valid(opp) else -1.0, opp.max_hp if is_instance_valid(opp) else -1.0, str(opp.get("yielding")) if is_instance_valid(opp) else "-", str(opp.get_meta("act_role", "")) if is_instance_valid(opp) else "-", str(q2.state)])
		# a local fighter enters the lists for round 2
		var entrant = bot("Сэр Годрик", "ambitious", s2 + Vector3(-25, 0, 6))
		var o2 = null
		for i in 40:
			await wait(0.5)
			o2 = L(q2).get("opp")
			if o2 != null and is_instance_valid(o2) and o2.team == "duel":
				break
		ck("…round 2: a local bot walks into the ring as the opponent (§12)", o2 != null and is_instance_valid(o2) and o2.get("role") == "bot" and o2.has_meta("act_bot") and o2.team == "duel" and noted("известный боец"), "entrant=%s" % (o2.display_name if o2 != null and is_instance_valid(o2) else "-"))
		if o2 != null and is_instance_valid(o2):
			o2.hp = o2.max_hp * 0.2
		await wait(0.6)
		ck("…he yields too; the duel is in the Chronicle", int(cur(q2).get("cur", 0)) == 2 and Chronicle.recent(60).any(func(ev): return ev.type == "duel"),
			"cur=%d chronicle duel=%s · o2 hp %.0f/%.0f yielding=%s role=«%s» team=%s" % [int(cur(q2).get("cur", 0)), str(Chronicle.recent(60).any(func(ev): return ev.type == "duel")),
			o2.hp if o2 != null and is_instance_valid(o2) else -1.0, o2.max_hp if o2 != null and is_instance_valid(o2) else -1.0, str(o2.get("yielding")) if o2 != null and is_instance_valid(o2) else "-",
			str(o2.get_meta("act_role", "")) if o2 != null and is_instance_valid(o2) else "-", str(o2.team) if o2 != null and is_instance_valid(o2) else "-"])
		var o3 = null
		for i in 20:
			await wait(0.5)
			o3 = L(q2).get("opp")
			if o3 != null and is_instance_valid(o3) and o3.team == "duel":
				break
		var rep0: float = w.factions.rep("steel_lion")
		kill(o3, pl)
		await wait(0.5)
		ck("…killing the last opponent instead of a yield: counted, but a disgrace", q2.state == "done" and noted("Бесчестная победа"))
		ck("…tourney reward incl. reputation; once a day", w.factions.rep("steel_lion") > rep0 - 15.0 + 10.0 and not ea.can_start("tourney").ok)
		# ---------------------------------------------------------- 3. leaving the ring loses (Renaissance duel)
		era(1)
		var q3: Dictionary = ea.start("honor_duel")
		var s3 := spot(q3)
		put(s3 + Vector3(1, 0, 1))
		var o4 = null
		# a bot entrant first walks to the ring (up to 30 s by the rules, then it
		# is replaced): the duel, and so the «left the ring» rule, starts after that
		for i in 76:
			await wait(0.5)
			o4 = L(q3).get("opp")
			if o4 != null and is_instance_valid(o4) and o4.team == "duel":
				break
		var o4_info: String = "opp=%s team=%s bot=%s" % [o4.display_name if o4 != null and is_instance_valid(o4) else "-", str(o4.team) if o4 != null and is_instance_valid(o4) else "-", str(o4.has_meta("act_bot")) if o4 != null and is_instance_valid(o4) else "-"]
		put(s3 + Vector3(40, 0, 0))
		await wait(8.0)
		ck("3) a duel is lost when the hero leaves the ring", q3.state == "failed" and noted("покинули ристалище"), "%s state=%s" % [o4_info, str(q3.state)])
		era(0)
		# ---------------------------------------------------------- 4. monster hunt: a rival hunter steals it
		var q4: Dictionary = ea.start("monster_hunt")
		var s4 := spot(q4)
		put(s4)
		clear_hostiles(s4, 80.0)
		await wait(0.6)
		var rival = bot("Охотница Ирма", "hunter", s4 + Vector3(5, 0, 5))
		ck("4) the hunt: tracks in a hidden area, the quarry not yet on the map", objs_of(q4, "clue").size() == 3 and cur(q4).has("area") and not q4.objectives[1].has("target_id"))
		use_all(q4, "clue")
		await wait(0.6)
		var tgt = L(q4).get("target")
		ck("…the tracks reveal the beast (elite, on the map)", tgt != null and is_instance_valid(tgt) and tgt.elite and q4.objectives[1].has("pos"))
		var rv = L(q4).get("rival")
		ck("…a rival hunter bot goes for the same quarry (§12)", rv != null and is_instance_valid(rv) and noted("Соперник-охотник"), "spawned=%s got=%s · spawned valid=%s role=%s arch=%s enemy=%s d=%.0f metas=%s" % [rival.display_name if is_instance_valid(rival) else "-", rv.display_name if rv != null and is_instance_valid(rv) else "-",
			str(is_instance_valid(rival)), str(rival.get("role")) if is_instance_valid(rival) else "-", str(rival.record.get("archetype", "")) if is_instance_valid(rival) and rival.get("record") is Dictionary else "-",
			str(Game.is_enemy(rival, pl)) if is_instance_valid(rival) else "-", rival.global_position.distance_to(tgt.global_position) if is_instance_valid(rival) and tgt != null and is_instance_valid(tgt) else -1.0,
			str(rival.get_meta_list()) if is_instance_valid(rival) else "-"])
		kill(tgt, rv if rv != null and is_instance_valid(rv) else rival)
		await wait(0.4)
		ck("…his kill fails the hunt for the hero", q4.state == "failed" and noted("Добычу перехватил"))
		var q4b: Dictionary = ea.start("monster_hunt")
		put(spot(q4b))
		await wait(0.5)
		use_all(q4b, "clue")
		await wait(0.6)
		kill(L(q4b).get("target"), pl)
		await wait(0.4)
		ck("…a second hunt: the hero's own kill completes it", q4b.state == "done")
		# ---------------------------------------------------------- 5. village defense
		var q5: Dictionary = ea.start("village_defense")
		var s5 := spot(q5)
		put(s5)
		clear_hostiles(s5, 80.0)
		var helper = bot("Страж Бран", "defender", s5 + Vector3(30, 0, -10))
		var prot: Array = []
		for i in 6:
			await wait(0.5)
			prot = marked(q5, "protect")
			if prot.size() == 3:
				break
		ck("5) defense: three villagers to protect, they stay put", prot.size() == 3 and prot[0].brain.goal == "hold")
		var raiders: Array = []
		for i in 20:
			await wait(0.5)
			raiders = marked(q5, "raider")
			if not raiders.is_empty():
				break
		var on_prot := false
		for r in raiders:
			for v in prot:
				if r.aggro.has(v.actor_id):
					on_prot = true
		ck("…a wave of raiders goes for the villagers", raiders.size() >= 2 and on_prot)
		ck("…a friendly bot answers the call (§12)", helper in L(q5).get("helpers", []) and noted("спешит на помощь"))
		var g5: int = int(q5.reward.gold)
		kill(prot[0], raiders[0])
		await wait(0.3)
		ck("…a villager killed: the reward drops (2/3)", int(q5.reward.gold) < g5 and noted("Осталось: 2"))
		cur(q5).cur = int(cur(q5).need) - 2
		await wait(3.0)
		ck("…held out for the full time: the defense succeeds", q5.state == "done")
		# all protected dead → fail (Industrial)
		era(2)
		var q5b: Dictionary = ea.start("plant_defense")
		put(spot(q5b))
		await wait(1.0)
		for v in marked(q5b, "protect"):
			kill(v, null)
		await wait(0.4)
		ck("…every worker dead: the defense fails", q5b.state == "failed" and noted("Погибли все"))
		era(0)
		# ---------------------------------------------------------- 6. magic trial: spell only
		var q6: Dictionary = ea.start("magic_trial")
		var s6 := spot(q6)
		put(s6)
		clear_hostiles(s6, 80.0)
		await wait(0.6)
		var gs: Array = marked(q6, "marked")
		ck("6) the magic trial: four ash guardians", gs.size() == 4)
		kill(gs[0], pl, "")
		await wait(3.6)
		ck("…a weapon kill does not count and the guardian re-forms", int(cur(q6).cur) == 0 and marked(q6, "marked").size() == 4 and noted("только магия"))
		for g in marked(q6, "marked"):
			kill(g, pl, "fire")
		await wait(0.5)
		ck("…spells lay them to rest: done", q6.state == "done")
		# ---------------------------------------------------------- 7. relic search at ruins
		var q7: Dictionary = ea.start("relic_search")
		var s7 := spot(q7)
		var near_ruin := false
		for p in w.gen.pois:
			if p.type == "ruins" and Vector2(p.pos).distance_to(Vector2(s7.x, s7.z)) < 12.0:
				near_ruin = true
		put(s7)
		await wait(0.6)
		ck("7) relic search happens at real ruins, finds and guards there", near_ruin and objs_of(q7, "item").size() == 3 and L(q7).actors.size() > 0,
			"ruin=%s items=%d guards=%d state=%s" % [str(near_ruin), objs_of(q7, "item").size(), L(q7).get("actors", []).size(), str(q7.get("state", "-"))])
		use_all(q7, "item")
		await wait(0.4)
		ck("…all fragments picked: done", q7.state == "done")
		# ---------------------------------------------------------- 8. factory: ambush on the last find (Industrial)
		era(2)
		var q8: Dictionary = ea.start("factory")
		put(spot(q8))
		await wait(0.6)
		use_all(q8, "item")
		await wait(0.6)
		var amb: Array = marked(q8, "marked")
		ck("8) the last log wakes the guard: an ambush to fight off", amb.size() == 2 and cur(q8).kind == "kill_marked" and noted("Охрана проснулась"))
		for a in amb:
			kill(a, pl)
		await wait(0.4)
		ck("…ambush beaten: done", q8.state == "done")
		# ---------------------------------------------------------- 9. prototype weapon trial (Renaissance)
		era(1)
		var q9: Dictionary = ea.start("weapon_test")
		await wait(0.4)
		ck("9) the prototype is in the hero's hand", int(pl.weapon().get("uid", -1)) == int(q9.get("proto_uid", -2)))
		var f9: Array = marked(q9, "marked")
		kill(f9[0], pl)
		await wait(0.3)
		ck("…a kill with it counts", int(cur(q9).cur) == 1)
		var spare: Dictionary = ItemDB.create("sword_iron", 0, 1)
		pl.data.inv.add(spare)
		pl.data.inv.equip_item(spare)
		pl.refresh_gear()
		kill(marked(q9, "marked")[0], pl)
		await wait(3.5)
		ck("…a kill with another weapon does not; a replacement comes", int(cur(q9).cur) == 1 and noted("без опытного образца") and marked(q9, "marked").size() == 4)
		var puid: int = int(q9.proto_uid)
		w.quests.abandon(q9.id)
		await wait(0.3)
		ck("…abandoned: the workshop takes the prototype back", pl.data.inv.find(puid).is_empty())
		# ---------------------------------------------------------- 10. alchemy: parts → device → stay near
		var q10: Dictionary = ea.start("alchemy")
		put(spot(q10))
		await wait(0.5)
		var h0: int = pl.data.inv.count("herbs")
		use_all(q10, "item")
		await wait(0.5)
		ck("10) reagents gathered (real herbs in the bag), the still appears", pl.data.inv.count("herbs") > h0 and cur(q10).kind == "activate" and objs_of(q10, "generator").size() == 1)
		var dev: EventObject = objs_of(q10, "generator")[0]
		put(dev.global_position + Vector3(20, 0, 0))
		dev.interact(pl)
		await wait(2.5)
		var c_out: int = int(cur(q10).cur)
		put(dev.global_position + Vector3(2, 0, 0))
		await wait(3.2)
		ck("…charging only while the hero stands by the device", c_out == 0 and int(cur(q10).cur) >= 2 and noted("Вернитесь в зону"))
		cur(q10).cur = int(cur(q10).need) - 1
		await wait(1.6)
		ck("…distilled: done", q10.state == "done")
		# ---------------------------------------------------------- 11. energy zones: three stabilizers, the zone burns (Future)
		era(4)
		var q11: Dictionary = ea.start("energy_zones")
		await wait(0.5)
		var d1: EventObject = objs_of(q11, "generator")[0]
		var p1: Vector3 = d1.global_position
		put(p1 + Vector3(1.5, 0, 0))
		d1.interact(pl)
		pl.statuses.erase("invuln")
		pl.max_hp = maxf(pl.max_hp, 2000.0)
		pl.hp = pl.max_hp
		await wait(4.5)
		var burned: bool = pl.hp < pl.max_hp
		pl.apply_status("invuln", 999999.0)
		pl.hp = pl.max_hp
		ck("11) the unstable zone burns whoever stands in it", burned)
		cur(q11).cur = 9
		await wait(1.6)
		var d2s: Array = objs_of(q11, "generator")
		ck("…stabilizer 1/3 done → the next one appears elsewhere", int(cur(q11).cur) >= 10 and d2s.size() == 1 and d2s[0].global_position.distance_to(p1) > 10.0 and noted("1/3 стабилизирован"))
		w.quests.abandon(q11.id)
		# ---------------------------------------------------------- 12. armed group: squad then commander (Modern)
		era(3)
		var q12: Dictionary = ea.start("armed_group")
		put(spot(q12))
		await wait(0.6)
		for a in marked(q12, "marked"):
			kill(a, pl)
		await wait(0.5)
		var cmd = L(q12).get("target")
		ck("12) the squad beaten → their commander comes out", cmd != null and is_instance_valid(cmd) and cur(q12).kind == "act_kill" and noted("Выходит командир"))
		kill(cmd, pl)
		await wait(0.4)
		ck("…commander down: done; PMC up, Midnight cartel down in the reward", q12.state == "done" and int(q12.reward.rep.get("pmc", 0)) > 0 and int(q12.reward.rep.get("cartel", 0)) < 0)
		# ---------------------------------------------------------- 13. interdimensional boss hunt (Future)
		era(4)
		var q13: Dictionary = ea.start("rift_boss")
		put(spot(q13))
		await wait(0.5)
		use_all(q13, "clue")
		await wait(0.6)
		var boss = L(q13).get("target")
		ck("13) boss hunt: the rifts reveal a real boss", boss != null and is_instance_valid(boss) and boss is Boss)
		kill(boss, pl)
		await wait(0.5)
		ck("…boss beaten: done with a legendary reward", q13.state == "done" and q13.reward.item == "boss")
		# ---------------------------------------------------------- 14. chrono expedition → results screen (§13)
		var q14: Dictionary = ea.start("chrono_exp")
		var s14 := spot(q14)
		put(s14 + Vector3(1.5, 0, 0))
		await wait(0.5)
		objs_of(q14, "machine")[0].interact(pl)
		await wait(1.0)
		ck("14) the expedition portal leads into the Chronos rift", w.dimension == "chronos" and str(w.dim_node.opts.get("act_q", "")) == q14.id)
		var shard: Dictionary = ItemDB.create("chrono_shard", 0, 1)
		pl.data.inv.add(shard)
		w._track_rift_pick(pl, shard)
		pl.data.gold += 77
		w.dim_node.done = true
		w.dim_node.finish_and_leave()
		await wait(1.2)
		ck("…cleared and back: the expedition is done", w.dimension == "" and q14.state == "done")
		ck("…the rift results screen lists what was brought out", w.ui.top_name() == "dialog" and (Game.world_state.get("rift_log", []) as Array).size() > 0 and int(Game.world_state.rift_log[-1].gold) >= 77 and (Game.world_state.rift_log[-1].items as Array).size() >= 1)
		await close_ui()
		era(0)
		# ---------------------------------------------------------- 15. bots walk into a rift (§12)
		var rn = null
		var bd := INF
		for pid in w.poi_nodes:
			var n = w.poi_nodes[pid]
			if n != null and is_instance_valid(n) and n.type == "rift" and n.global_position.distance_to(pl.global_position) < bd:
				bd = n.global_position.distance_to(pl.global_position)
				rn = n
		if rn == null:
			for p in w.gen.pois:
				if p.type == "rift":
					put(Vector3(p.pos.x + 12.0, 0, p.pos.y))
					await wait(1.5)
					rn = w.poi_nodes.get(p.id)
					break
		ck("15) a rift is on the map", rn != null and is_instance_valid(rn))
		put(rn.global_position + Vector3(14, 0, 0))
		clear_hostiles(rn.global_position, 60.0)
		await wait(0.5)
		var seeker = bot("Искатель Тарн", "treasure", rn.global_position + Vector3(10, 0, -4), w.spawner.era_level_range().x + 8)
		var srec: Dictionary = seeker.record
		seeker.set_meta("venture_rift", rn)
		for i in 40:
			await wait(0.5)
			if srec.get("in_rift", false):
				break
		ck("…a bold bot walks into the rift and leaves the world", srec.get("in_rift", false) and not is_instance_valid(seeker) and Chronicle.recent(30).any(func(ev): return ev.type == "rift_entered"))
		await wait(2.5)
		ck("…while inside it is not simulated or respawned", not w.sim.active.has(srec.id) and srec.get("in_rift", false))
		var inv0: int = 0
		if srec.data.size() > 0:
			var cd := CharData.new()
			cd.from_dict(srec.data)
			inv0 = cd.inv.items.size()
		bv.d.in_rift[srec.id].until = Game.game_time - 0.001
		await wait(1.5)
		var back: bool = srec.get("alive", true)
		var inv1: int = 0
		if srec.data.size() > 0:
			var cd2 := CharData.new()
			cd2.from_dict(srec.data)
			inv1 = cd2.inv.items.size()
		ck("…time up: he comes back with a real item — or the rift keeps him", not srec.get("in_rift", false) and ((back and inv1 > inv0 and Chronicle.recent(30).any(func(ev): return ev.type == "rift_returned")) or (not back and Chronicle.recent(30).any(func(ev): return ev.type == "rift_lost"))), "returned" if back else "lost")
		# ---------------------------------------------------------- 16. background: activities build standing → joining
		var free: Dictionary = w.legends.new_record("Вольный Ратко", {"level": 10, "archetype": "defender", "pos": [5000.0, 5000.0]})
		var tries := 0
		while str(free.faction) == "" and tries < 30:
			bv.do_activity(free, "village_defense")
			tries += 1
		ck("16) a background character does era activities and joins the organisation they serve", free.faction == "steel_lion" and float(free.standing.steel_lion) >= 30.0 and Chronicle.recent(60).any(func(ev): return ev.type == "activity_done"))
		# ---------------------------------------------------------- 17. HUD (§13)
		var hud = w.hud
		hud._update_cards(pl)
		var has_journal := false
		for b in hud.find_children("*", "Button", true, false):
			if b.get("kind") == "journal":
				has_journal = true
		ck("17) HUD: a journal button", has_journal)
		if w.factions.member_of() == "":
			w.factions.st["steel_lion"].trial_done = true
			w.factions.join("steel_lion")
		hud._update_cards(pl)
		ck("…a faction card appears for a member (name + rank)", hud.fac_card.visible and "Стального Льва" in hud.fac_lbl.text)
		var ev := InputEventMouseButton.new()
		ev.pressed = true
		ev.button_index = MOUSE_BUTTON_LEFT
		hud._card_tap(ev, "my_faction")
		await wait(0.3)
		ck("…tapping it opens «Моя группировка»", w.ui.top_name() == "my_faction")
		await close_ui()
		# ---------------------------------------------------------- 18. save
		var ok_save: bool = SaveSys.save_game()
		var ws: Dictionary = SaveSys.load_world_state(0)
		ck("18) activities, bot ventures and the rift log are in the save", ok_save and ws.get("era_acts", {}).get("last", {}).has("tourney") and ws.get("ventures", {}).get("stats", {}).get("entered", 0) >= 1 and (ws.get("rift_log", []) as Array).size() >= 1)
		print("ERA_ACTS_DONE pass=%d fail=%d" % [pass_n, fail_n])
		get_tree().quit()
