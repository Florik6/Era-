extends Node
## FACTIONS & RIFTS §2–§4 + control checks 1–5: an organization from the
## inside, played in the living world through the touch button and dialogs.
##  * every era has its organizations (incl. the Clockmakers, Experimenters,
##    the private security company);
##  * representatives stand in a town and are on the map;
##  * talk → entry trial in the world (a duel with a champion who yields)
##    → report back → membership; the rival organization turns hostile;
##  * faction board quests with live content: investigation (hidden culprit
##    revealed by clues), infiltration (unseen = success, spotted = fail),
##    conflict (kill the rival commander), artifact cache by clues, holding
##    a position against waves, a time limit that fails a quest;
##  * promotion needs reputation + quests + a deed; rank 2 gives veteran gear,
##    rank 3 a squad that follows and fights, the Magister trial leads to rank 4;
##  * leaving has consequences; the state survives saving, an old save
##    without it keeps its rank.
## Prints FACTIONS_DONE pass=N fail=M.

func _ready() -> void:
	seed(5151)
	get_tree().root.theme = UITheme.make()
	SaveSys.delete_all()
	Chronicle.clear()
	Profile.new_character("Новобранец", "warrior", false, {"skin": 1, "hair": 1, "hair_color": 1, "beard": 1, "cloth": 0})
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
	var tc
	var w
	var pl
	var fo
	var fs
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
	func tap(nm: String, hold := 0.0) -> void:
		var p: Vector2 = tc.buttons[nm].pos
		var e := InputEventScreenTouch.new()
		e.index = 5
		e.position = p
		e.pressed = true
		tc._input(e)
		await get_tree().physics_frame
		await get_tree().physics_frame
		if hold > 0.0:
			await wait(hold)
		var r := InputEventScreenTouch.new()
		r.index = 5
		r.position = p
		r.pressed = false
		tc._input(r)
	func put(p: Vector3) -> void:
		if w.terrain and w.terrain.has_method("force_load_around"):
			w.terrain.force_load_around(p)
		p.y = w.ground_height(p) + 0.3
		pl.global_position = p
		pl.velocity = Vector3.ZERO
	func top():
		return w.ui.stack.back() if not w.ui.stack.is_empty() else null
	func dialog_opts() -> Array:
		var t = top()
		if t == null or w.ui.top_name() != "dialog":
			return []
		return t.args.get("options", [])
	func has_opt(prefix: String) -> bool:
		for o in dialog_opts():
			if str(o.text).begins_with(prefix):
				return true
		return false
	## press a dialog option the way the dialog screen does
	func choose(prefix: String) -> bool:
		for o in dialog_opts():
			if str(o.text).begins_with(prefix):
				if o.get("close", true):
					w.ui.close(top())
				var cb: Callable = o.get("cb", Callable())
				if cb.is_valid():
					cb.call()
				await get_tree().process_frame
				return true
		print("  no option ", prefix, " in ", dialog_opts().map(func(x): return x.text))
		return false
	func close_ui() -> void:
		for i in 6:
			if w.ui.top_name() != "":
				w.ui.close_top()
				await get_tree().process_frame
	## town NPCs are streamed: when the hero walks far away (a hold point, a
	## bounty) the town's people are freed and spawned anew on return — so the
	## representative is looked up again instead of keeping a stale reference
	var town_id := ""
	var town_c := Vector3.ZERO
	var rep_fid := "steel_lion"
	var rep_node = null
	func REP():
		if rep_node != null and is_instance_valid(rep_node) and not rep_node.is_dead:
			return rep_node
		for n in w.settlement_npcs.get(town_id, []):
			if is_instance_valid(n) and not n.is_dead and str(n.get_meta("faction_rep", "")) == rep_fid:
				rep_node = n
				return n
		return null
	func rp() -> Vector3:
		var r = REP()
		return r.global_position if r != null else town_c
	func talk(_rep = null) -> void:
		await close_ui()
		var rep = REP()
		if rep == null:
			put(town_c)
			for i in 30:
				await wait(0.25)
				rep = REP()
				if rep != null:
					break
		for i in 5:
			put(rep.global_position + Vector3(1.3, 0, 0.3))
			await wait(0.3)
			if pl.interact_target == rep:
				break
		if pl.interact_target != rep:
			print("  talk: the touch target is not the representative — rep=", rep.display_name if rep != null and is_instance_valid(rep) else "-", " fr=", rep.get_meta("faction_rep", "") if rep != null and is_instance_valid(rep) else "-", " target=", pl.interact_target.display_name if pl.interact_target != null and is_instance_valid(pl.interact_target) and pl.interact_target.get("display_name") != null else str(pl.interact_target), " member=", fs.member_of() if fs != null else "?")
		await tap("interact")
		await wait(0.3)
	func q_of(fid: String, fo_kind: String) -> Dictionary:
		for q in w.quests.active():
			if q.get("faction", "") == fid and q.get("fo", "") == fo_kind:
				return q
		return {}
	func board_q(fid: String, kind: String) -> Dictionary:
		var q: Dictionary = fo.make_quest(fid, kind, pl.global_position)
		return q

	func _run() -> void:
		await wait(4.0)
		w = Game.world
		pl = w.player
		tc = w.touch
		fo = w.sys("faction_ops")
		fs = w.factions
		pl.apply_status("invuln", 999999.0)
		# ---------------------------------------------------------- 1. organizations per era
		var per_era: Array = []
		for e in 5:
			per_era.append(DBEras.factions_of(e).size())
		ck("1) organizations in every era %s, incl. Часовые Мастера, Экспериментаторы, ЧОП, наёмники" % str(per_era),
			"clockmakers" in DBEras.factions_of(1) and "experimenters" in DBEras.factions_of(2) and "chop" in DBEras.factions_of(3) and "pmc" in DBEras.factions_of(3) and per_era.min() >= 3)
		ck("…the faction subsystem is running", fo != null and FactionOps.inst == fo)
		# ---------------------------------------------------------- 2. representatives in a town
		var town: Dictionary = {}
		var bd := INF
		for s in w.gen.settlements:
			if str(s.type) in FactionOps.TOWN_TYPES:
				var dd: float = Vector2(pl.global_position.x, pl.global_position.z).distance_to(s.pos)
				if dd < bd:
					bd = dd
					town = s
		ck("there is a town on the map", not town.is_empty())
		put(Vector3(town.pos.x, 0, town.pos.y) + Vector3(3, 0, 3))
		await wait(3.0)
		var reps := {}
		for n in w.settlement_npcs.get(town.id, []):
			if is_instance_valid(n) and n.has_meta("faction_rep"):
				reps[str(n.get_meta("faction_rep"))] = n
		ck("2) every organization of the era has a representative in «%s» (%d)" % [town.name, reps.size()], reps.size() == fs.list().size())
		var mk: Array = fo.markers()
		ck("…representatives are marked on the map", mk.size() >= reps.size() and mk[0].kind == "faction_rep")
		var fid := "steel_lion"
		var rep = reps.get(fid)
		rep_node = rep
		town_id = str(town.id)
		town_c = Vector3(town.pos.x, w.ground_height(Vector3(town.pos.x, 0, town.pos.y)) + 0.5, town.pos.y)
		var rival: String = fo.rival_of(fid)
		# ---------------------------------------------------------- 3. talk → trial → join
		await talk()
		ck("3) the touch button opens the representative's dialog", w.ui.top_name() == "dialog" and has_opt("Хочу вступить"), str(dialog_opts().map(func(x): return x.text)))
		await choose("Хочу вступить")
		ck("…the trial is explained before accepting", w.ui.top_name() == "dialog" and has_opt("Принять испытание"))
		await choose("Принять испытание")
		var tq: Dictionary = fo._trial_quest(fid)
		ck("…a real trial quest starts and is tracked", not tq.is_empty() and tq.tracked and tq.fo == "duel", str(tq.get("fo", "")))
		ck("…not a member yet", fs.member_of() == "")
		var L: Dictionary = fo.live.get(tq.get("id", ""), {})
		var champ = L.get("champion")
		ck("…a champion waits outside the town", champ != null and is_instance_valid(champ) and CityPeace.inst.city_at(champ.global_position, 10.0) == null)
		var tgt = w.quest_target()
		ck("…the minimap target points at the duel", tgt != null and Vector2(tgt.x, tgt.z).distance_to(Vector2(champ.global_position.x, champ.global_position.z)) < 15.0)
		await close_ui()
		put(champ.global_position + Vector3(0, 0, 2.2))
		await wait(0.5)
		ck("…the champion fights the hero", Game.is_enemy(champ, pl))
		champ.hp = champ.max_hp * 0.33
		for i in 30:
			if champ.yielding:
				break
			pl.facing = (champ.global_position - pl.global_position).normalized()
			if champ.global_position.distance_to(pl.global_position) > 2.6:
				put(champ.global_position + pl.facing * -1.8)
			await tap("attack", 0.4)
			await wait(0.35)
		ck("…beaten by the attack button, the champion yields instead of dying", champ.yielding and not champ.is_dead, "hp %.0f/%.0f" % [champ.hp, champ.max_hp])
		ck("…the duel objective is done, next: report", w.quests.current_obj(tq).get("kind", "") == "report")
		await talk()
		ck("…the representative accepts the report", has_opt("Доложить"))
		var rival_rep0: float = fs.rep(rival)
		await choose("Доложить")
		ck("4) joined: membership after the report", fs.member_of() == fid)
		ck("…the rival «%s» turns hostile" % DBEras.faction(rival).name, fs.rep(rival) < rival_rep0 and fs.rep(rival) <= -30.0, "%.0f→%.0f" % [rival_rep0, fs.rep(rival)])
		ck("…the trial quest is completed in the journal", tq.state == "done")
		# ---------------------------------------------------------- 4. board: investigation
		await talk()
		ck("5) members get the organization's quest board", has_opt("Задания организации"))
		await choose("Задания организации")
		await close_ui()
		var qi: Dictionary = board_q(fid, "investigation")
		fo.accept_board(fid, qi, rp())
		await wait(0.4)
		var Li: Dictionary = fo.live.get(qi.id, {})
		ck("…investigation: clues are real objects in the world (%d)" % Li.get("objs", []).size(), Li.get("objs", []).size() == 3)
		ck("…the culprit is hidden: only a search area on the map (r %.0f)" % w.quest_area(), w.quest_area() > 0.0 and qi.objectives[1].get("hidden", false))
		for o in Li.objs.duplicate():
			put(o.global_position + Vector3(1.2, 0, 0))
			await wait(0.2)
			o.interact(pl)
			await wait(0.1)
		var oc: Dictionary = w.quests.current_obj(qi)
		ck("…three clues reveal the culprit with a map target", oc.kind == "kill_target" and oc.has("target_id") and w.quest_area() == 0.0 and w.quest_target() != null, str(oc.get("text", "")))
		var culprit = null
		for a in Game.actors:
			if is_instance_valid(a) and a.actor_id == oc.get("target_id", "-"):
				culprit = a
		ck("…the culprit is a real enemy in the world", culprit != null and not culprit.is_dead)
		var rep_before: float = fs.rep(fid)
		if culprit:
			culprit.die(pl)
		await wait(0.2)
		await talk()
		await choose("Доложить")
		ck("…reported: completed, reputation rises (control check 2)", qi.state == "done" and fs.rep(fid) > rep_before, "%.0f→%.0f" % [rep_before, fs.rep(fid)])
		ck("…counts as a faction quest (1)", int(fo.fac(fid).quests) == 1)
		# ---------------------------------------------------------- 5. promotion 0 → 1
		ck("6) reputation alone does not promote", fs.rank(fid) == 0)
		fs.add_rep(fid, 120.0 - fs.rep(fid) + 1.0, "тест")
		await talk()
		ck("…with 120 reputation and a quest the representative offers promotion", has_opt("Просить о повышении"))
		await choose("Просить о повышении")
		ck("…new rank: %s (control check 3)" % fs.rank_name(fid), fs.member_of() == fid and fs.rank(fid) == 1)
		# ---------------------------------------------------------- 6. infiltration: unseen and seen
		await close_ui()
		var qn: Dictionary = board_q(fid, "infiltration")
		fo.accept_board(fid, qn, rp())
		await wait(0.3)
		var Ln: Dictionary = fo.live.get(qn.id, {})
		var spot: Vector3 = fo._v3(qn.spot)
		var sentries: Array = Ln.get("actors", [])
		ck("7) infiltration: sentries guard the papers (%d) and do not attack on sight" % sentries.size(), sentries.size() >= 3 and not Game.is_enemy(sentries[0], pl))
		for s in sentries:
			var away: Vector3 = s.global_position - spot
			away.y = 0
			if away.length() < 0.5:
				away = Vector3(1, 0, 0)
			# a sentry posted right at the papers would see the hero whatever its facing
			# (< 3.2 m) — this check is about sneaking behind their backs
			if away.length() < 6.5:
				var np: Vector3 = spot + away.normalized() * 6.5
				np.y = s.global_position.y
				s.global_position = np
				s.home = np          # its post is here now: it must not walk back toward the papers (and the hero)
			s.facing = away.normalized()
			s.move_input = Vector3.ZERO
			s.move_vel = Vector3.ZERO
			s.velocity = Vector3.ZERO
			if s.brain:
				s.brain.think_t = 9999.0
				s.brain.goal = "idle"
				if s.brain.get("path") != null:
					s.brain.path = []
				# a gunman also glances around on his own (Firearm AI 3.0): this check
				# is about their backs, so they keep looking where they were turned
				if s.brain.has_method("_fp_on") and s.brain._fp_on():
					s.brain.fp._scan_t = 9999.0
		put(spot + Vector3(0.8, 0, 0))
		await wait(0.4)
		var sdbg: Array = []
		for s in sentries:
			if is_instance_valid(s):
				var to: Vector3 = pl.global_position - s.global_position
				to.y = 0
				sdbg.append("d=%.1f dot=%.2f" % [to.length(), s.facing.normalized().dot(to.normalized())])
		if not Ln.alarm and not Ln.objs.is_empty() and is_instance_valid(Ln.objs[0]):
			Ln.objs[0].interact(pl)
		await wait(0.3)
		print("  sentries: ", sdbg, " alarm=", Ln.alarm)
		ck("…papers taken unseen", w.quests.current_obj(qn).get("kind", "") == "escape" and not Ln.alarm)
		put(spot + Vector3(80, 0, 0))
		await wait(0.6)
		ck("…leaving 70 m completes the escape", w.quests.current_obj(qn).get("kind", "") == "report")
		var qn2: Dictionary = board_q(fid, "infiltration")
		fo.accept_board(fid, qn2, rp())
		await wait(0.3)
		var Ln2: Dictionary = fo.live.get(qn2.id, {})
		var s0 = Ln2.actors[0]
		if s0.brain:
			s0.brain.think_t = 9999.0
		var rep_f: float = fs.rep(fid)
		put(s0.global_position + s0.facing.normalized() * 6.0)
		await wait(0.8)
		ck("…walking in front of a sentry raises the alarm: the quest fails", qn2.state == "failed", qn2.state)
		ck("…the alarmed sentries attack", is_instance_valid(s0) and Game.is_enemy(s0, pl))
		ck("…a failed faction quest costs reputation", fs.rep(fid) < rep_f)
		for s in Ln2.get("actors", []) + sentries:
			if is_instance_valid(s) and not s.is_dead:
				s.queue_free()
		await talk()
		await choose("Доложить")
		ck("…the successful infiltration is reported (quests 2)", qn.state == "done" and int(fo.fac(fid).quests) == 2)
		# ---------------------------------------------------------- 7. conflict
		await close_ui()
		var qc: Dictionary = board_q(fid, "conflict")
		fo.accept_board(fid, qc, rp())
		await wait(0.3)
		var Lc: Dictionary = fo.live.get(qc.id, {})
		var cmd = null
		var allies := 0
		var foes := 0
		for a in Lc.get("actors", []):
			if not is_instance_valid(a):
				continue
			if a.actor_id == w.quests.current_obj(qc).get("target_id", "-"):
				cmd = a
			if a.faction_id == fid:
				allies += 1
			elif Game.is_enemy(a, pl):
				foes += 1
		ck("8) conflict: a rival squad with a commander (%d foes) and our soldiers (%d) — control check 5" % [foes, allies], cmd != null and foes >= 3 and allies >= 2)
		var r_rival0: float = fs.rep(rival)
		if cmd:
			cmd.die(pl)
		await wait(0.2)
		await talk()
		await choose("Доложить")
		ck("…commander beaten → completed (quests 3), the rival dislikes it", qc.state == "done" and int(fo.fac(fid).quests) == 3 and fs.rep(rival) < r_rival0)
		# ---------------------------------------------------------- 8. rank 2: deed + veteran gear
		fs.add_rep(fid, 351.0 - fs.rep(fid), "тест")
		var ps: Dictionary = fo.promo_status(fid)
		ck("9) rank 2 needs a deed too", not ps.get("ok", false) and "Подвиг" in ps.get("missing", ""), ps.get("missing", ""))
		var bid: String = DBActors.BOSSES.keys()[0]
		var boss = w.spawner.spawn_boss(bid, pl.global_position + Vector3(6, 0, 0)) if w.spawner.has_method("spawn_boss") else null
		if boss:
			boss.die(pl)
		await wait(0.2)
		ck("…a boss beaten counts as the deed", fo.promo_status(fid).get("ok", false), fo.promo_status(fid).get("missing", ""))
		var inv0: int = pl.data.inv.items.size() if pl.data.inv.get("items") != null else 0
		fo.promote(fid)
		var vet := false
		for it in pl.data.inv.items:
			if it is Dictionary and it.get("vet_of", "") == fid:
				vet = true
		ck("…rank 2 «%s» gives veteran gear" % fs.rank_name(fid), fs.rank(fid) == 2 and vet, "inv %d→%d" % [inv0, pl.data.inv.items.size()])
		# ---------------------------------------------------------- 9. hold + artifact + bounty
		var qh: Dictionary = board_q(fid, "hold")
		fo.accept_board(fid, qh, rp())
		qh.objectives[0].need = 8
		var hc: Vector3 = Vector3(qh.objectives[0].pos[0], 0, qh.objectives[0].pos[1])
		put(hc)
		await wait(6.5)
		var Lh: Dictionary = fo.live.get(qh.id, {})
		ck("10) holding a position: waves of enemies come (%d)" % fo._alive(Lh.get("actors", [])), fo._alive(Lh.get("actors", [])) >= 2)
		put(hc + Vector3(40, 0, 0))
		var held: int = int(qh.objectives[0].cur)
		await wait(1.5)
		ck("…leaving the circle stops the count", int(qh.objectives[0].cur) == held)
		put(hc)
		await wait(4.0)
		ck("…staying in the circle finishes it", w.quests.current_obj(qh).get("kind", "") == "report", "%d/8" % int(qh.objectives[0].cur))
		for a in Lh.get("actors", []):
			if is_instance_valid(a) and not a.is_dead:
				a.die(pl)
		await talk()
		await choose("Доложить")
		var qa: Dictionary = board_q(fid, "artifact")
		fo.accept_board(fid, qa, rp())
		await wait(0.3)
		var La: Dictionary = fo.live.get(qa.id, {})
		for o in La.get("objs", []).duplicate():
			if is_instance_valid(o):
				o.interact(pl)
		await wait(0.2)
		var chest = fo.live.get(qa.id, {}).get("chest")
		ck("11) artifact: the clues reveal a real cache", chest != null and is_instance_valid(chest) and w.quests.current_obj(qa).get("kind", "") == "loot_chest")
		if chest:
			put(chest.global_position + Vector3(1.2, 0, 0))
			await wait(0.3)
			chest.interact(pl)
		await wait(0.2)
		ck("…opening it advances the quest", w.quests.current_obj(qa).get("kind", "") == "report")
		await talk()
		await choose("Доложить")
		ck("…quests 5", int(fo.fac(fid).quests) == 5, str(fo.fac(fid).quests))
		# ---------------------------------------------------------- 10. a time limit
		var qt2: Dictionary = board_q(fid, "conflict")
		fo.accept_board(fid, qt2, rp())
		ck("12) some quests have a time limit shown in the tracker", qt2.has("time_left") and "⏱" in w.quests.tracked_text())
		qt2.time_left = 1.0
		await wait(1.6)
		ck("…when it runs out the quest fails", qt2.state == "failed")
		# ---------------------------------------------------------- 11. rank 3: capture + squad
		fo.fac(fid).quests = 6
		fs.add_rep(fid, 801.0 - fs.rep(fid), "тест")
		ck("13) rank 3 needs a captured point", not fo.promo_status(fid).get("ok", false))
		var cps: Array = w.gen.pois.filter(func(x): return x.type == "cp")
		var cpp: Vector3 = Vector3(cps[0].pos.x, 0, cps[0].pos.y)
		put(cpp + Vector3(3, 0, 0))
		await wait(0.3)
		fs.capture_point(cps[0].id, fid, pl)
		await wait(0.2)
		ck("…capturing a point for the organization counts", fo.promo_status(fid).get("ok", false), fo.promo_status(fid).get("missing", ""))
		fo.promote(fid)
		ck("…rank 3 «%s»" % fs.rank_name(fid), fs.rank(fid) == 3)
		await wait(1.0)
		var called: bool = fo.call_squad()
		ck("…the squad answers the call (%d soldiers)" % fo.squad.size(), called and fo.squad.size() == 3)
		var far := 0.0
		for s in fo.squad:
			far = maxf(far, s.global_position.distance_to(pl.global_position))
		ck("…they arrive on foot from behind, not next to the hero (%.0f m)" % far, far > 12.0)
		# they walk up on foot (a load-dependent number of AI ticks): poll up to 14 s
		var near := 0
		for k in 28:
			await wait(0.5)
			near = 0
			for s in fo.squad:
				if is_instance_valid(s) and s.global_position.distance_to(pl.global_position) < 9.0:
					near += 1
			if k >= 13 and near >= 2:
				break
		ck("…and follow the hero (%d of 3 within 9 m)" % near, near >= 2)
		var foe = w.spawner.spawn_enemy(DBEras.era(0).enemies[0], pl.global_position + Vector3(0, 0, 5), 1)
		var fhp: float = foe.hp
		await wait(5.0)
		ck("…the squad fights the hero's enemies", (not is_instance_valid(foe)) or foe.is_dead or foe.hp < fhp, "%.0f→%.0f" % [fhp, foe.hp if is_instance_valid(foe) else -1.0])
		ck("…a second call waits for the cooldown", not fo.call_squad())
		# ---------------------------------------------------------- 12. Magister trial → rank 4
		fo.fac(fid).quests = 10
		fs.add_rep(fid, 1601.0 - fs.rep(fid), "тест")
		ck("14) rank 4 needs the Magister trial", not fo.promo_status(fid).get("ok", false) and fo.can_start_magister(fid))
		var qm: Dictionary = fo.start_magister(fid, rp())
		var mc: Vector3 = fo._v3(qm.spot)
		put(mc + Vector3(2, 0, 0))
		var waves_seen := 0
		for i in 60:
			await wait(0.5)
			var Lm: Dictionary = fo.live.get(qm.id, {})
			if fo._alive(Lm.get("actors", [])) > 0:
				waves_seen = maxi(waves_seen, int(Lm.get("wave", 0)))
				for a in Lm.actors:
					if is_instance_valid(a) and not a.is_dead and a.faction_id != fid and not a.has_meta("fo_squad"):
						a.die(pl)
			if w.quests.current_obj(qm).get("kind", "") == "report":
				break
		ck("…three waves and the enemy champion are fought (waves %d)" % waves_seen, waves_seen == 3 and w.quests.current_obj(qm).get("kind", "") == "report", w.quests.current_obj(qm).get("text", ""))
		await talk()
		await choose("Доложить")
		ck("…the trial is reported, the deed is recorded", fo.d.deeds.magister and fo.promo_status(fid).get("ok", false))
		fo.promote(fid)
		ck("…rank 4 «%s»: leader of the organization" % fs.rank_name(fid), fs.rank(fid) == 4 and fs.st[fid].leader == "player")
		# ---------------------------------------------------------- 13. «Моя группировка»
		await close_ui()
		var scr = w.ui.open("my_faction")
		await wait(0.2)
		var txt := ""
		if scr != null:
			for nd in scr.find_children("*", "", true, false):
				if nd is Label or nd is RichTextLabel:
					txt += str(nd.text) + "\n"
				elif nd is Button:
					txt += str(nd.text) + "\n"
		ck("15) «Моя группировка» opens with the membership card", scr != null and w.ui.top_name() == "my_faction" and DBEras.faction(fid).name in txt and fs.rank_name(fid) in txt and "Покинуть организацию" in txt and "Удерживаемые точки" in txt, txt.substr(0, 160).replace("\n", " | "))
		await close_ui()
		# ---------------------------------------------------------- 14. save + old save
		var ok_save: bool = SaveSys.save_game()
		var ws: Dictionary = SaveSys.load_world_state(0)
		ck("16) saved: membership, promotion, quests count and deeds are in the save", ok_save and ws.get("faction_ops", {}).get("fac", {}).get(fid, {}).get("promoted", -1) == 4 and ws.get("faction_ops", {}).get("deeds", {}).get("magister", false))
		# ---------------------------------------------------------- 15. leaving
		var qx: Dictionary = board_q(fid, "bounty")
		fo.accept_board(fid, qx, rp())
		var rx: float = fs.rep(fid)
		fs.leave()
		await wait(0.2)
		ck("17) leaving: no membership, the squad leaves", fs.member_of() == "" and fo.squad_alive() == 0)
		ck("…active quests of the organization fail", qx.state == "failed")
		ck("…reputation drops and the rank is lost", fs.rep(fid) < rx - 40.0 and fo.promoted(fid) == 0)
		# old save migration: a member with high reputation and no faction_ops state
		Game.world_state.erase("faction_ops")
		fs.st._player.member = "ash_circle"
		fs.st["ash_circle"].member = true
		fs.st["ash_circle"].rep = 900.0
		var fo2 = FactionOps.new()
		w.add_child(fo2)
		fo2.setup(w)
		ck("18) an old save without the new state keeps its rank (900 rep → %d)" % fo2.promoted("ash_circle"), fo2.promoted("ash_circle") == 3 and fs.rank("ash_circle") == 3)
		print("FACTIONS_DONE pass=%d fail=%d" % [pass_n, fail_n])
		get_tree().quit()
