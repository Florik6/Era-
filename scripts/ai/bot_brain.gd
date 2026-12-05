class_name BotBrain
extends RefCounted
## Utility AI for humanoid NPCs. Perception (sight, night, stealth, LOS),
## scored options (fight, flee, heal, orbs, loot, chests, explore, events,
## faction duty, schedules, patrol, assist, hunt, yield), personality weights
## and memory of other actors (fear, grudge, gratitude, respect, defeats by
## weapon type) that change tactics over time.

var n                      # NPC
var p: Dictionary          # personality weights
var think_t := 0.0
var goal := "idle"
var target = null
var obj = null             # chest / drop target
var dest := Vector3.ZERO
var path: Array = []
var threat = null
var stuck_t := 0.0
var last_pos := Vector3.ZERO
var side_t := 0.0
var side_dir := Vector3.ZERO
var strafe := 1.0
var strafe_t := 0.0
var block_t := 0.0
var cover_pos = null
var cover_t := 0.0
var swap_cd := 0.0
var idle_t := 0.0
var _sep_cache := Vector3.ZERO   # separation push, refreshed every 0.15 s
var _sep_t := 0.0
var _los_ok := false             # line of sight to the target, refreshed every 0.2 s
var _los_t := 0.0
var _los_tgt = null
var _work_t := 0.0          # >0 working at the job spot, <0 short break
var _work_anim_t := 0.0
var _patrol_i := 0
var rel := {}              # actor_id -> {fear, grudge, gratitude, respect, lost_vs:{cat:n}, wins:int}
var lost_to_ranged := 0
var _orb_cache := Vector3.INF
var flee_pos := Vector3.INF      # flee from a place (catastrophe) instead of an actor
var routine := {}                # CityLife plan being carried out
var _r_state := ""               # "" walking | "door" entering | "at" at the spot
var _r_patrol_i := 0
var _ward_seen := 0             # DEFENCE 3.0: stage of the target's barrier last reacted to
var _ward_cover_t := 0.0
var _ward_shift = null          # open ground, no cover: a new angle on the shielded target
var _ward_holding := false      # this frame he holds fire against a barrier (skills too)
var _ward_probed := {}          # mages whose shells he has already tried his rounds on
var _ward_probe_t := 0.0        # the one burst a green shooter fires before he believes it
var _ward_probe_wall := 0.0     # how long he has been looking at this shell
var fp: FirePerception = null   # FIREARM AI 3.0: what an armed NPC really knows (created when it holds a gun)
var _fp_pt := Vector3.INF
var _fp_pt_t := 0.0

func _init(npc) -> void:
	n = npc
	p = DBActors.ARCHETYPES.get(npc.archetype, DBActors.ARCHETYPES.explorer)
	think_t = randf() * 0.4
	Events.actor_damaged.connect(_on_damaged)
	Events.actor_killed.connect(_on_killed)

func shutdown() -> void:
	if Events.actor_damaged.is_connected(_on_damaged):
		Events.actor_damaged.disconnect(_on_damaged)
	if Events.actor_killed.is_connected(_on_killed):
		Events.actor_killed.disconnect(_on_killed)

func r_of(id: String) -> Dictionary:
	if not rel.has(id):
		rel[id] = {"fear": 0.0, "grudge": 0.0, "gratitude": 0.0, "respect": 0.0, "lost_vs": {}, "wins": 0}
	return rel[id]

# ---------------------------------------------------------------- memory hooks
func _on_damaged(t, amount: float, src, _dtype: String) -> void:
	if not is_instance_valid(n) or src == null or not is_instance_valid(src):
		return
	if t == n:
		if fp != null:
			fp.on_damaged(src)
		var r := r_of(src.actor_id)
		r.fear += amount / maxf(1.0, n.max_hp) * 0.5
		r.grudge += amount / maxf(1.0, n.max_hp) * 0.4
		if goal != "fight" and goal != "flee" and not n.yielding:
			think_t = 0.0
	elif src == n and t is Actor and t.is_player == false and n.role in ["guard", "soldier"]:
		pass

func _on_killed(victim, killer) -> void:
	if not is_instance_valid(n) or n.is_dead:
		return
	if victim == null or not is_instance_valid(victim):
		return
	if killer != null and not is_instance_valid(killer):
		killer = null
	if killer == n and victim is Actor:
		r_of(victim.actor_id).wins += 1
	# someone helped us by killing our attacker
	if killer != null and victim is Actor and killer is Actor and killer != n:
		if n.last_attacker == victim and n.global_position.distance_to(victim.global_position) < 25.0:
			var r := r_of(killer.actor_id)
			r.gratitude += 0.6
			if killer.is_player and n.record.size() > 0 and Game.world and Game.world.get("legends"):
				Game.world.legends.on_helped(n, killer)

func on_spared(by) -> void:
	var r := r_of(by.actor_id)
	r.gratitude += 1.0
	r.respect += 0.8
	r.fear += 0.5
	goal = "flee"
	threat = by
	think_t = 4.0

## Panic: run away from a place (a magical catastrophe) for a while.
func flee_from(pos: Vector3, secs: float = 8.0) -> void:
	if goal == "routine":
		_leave_routine()
	flee_pos = pos
	goal = "flee"
	threat = null
	think_t = secs
	n.set_meta("panic_until", Time.get_ticks_msec() + int(secs * 1000.0))
	if randf() < 0.5:
		VFX.text(n.global_position + Vector3(0, 2.4, 0), ["Бегите!", "Магия взбесилась!", "Спасайтесь!"][randi() % 3], Color(1.0, 0.85, 0.6), 0.8)

## Guards and soldiers go to check a disturbance.
func investigate(pos: Vector3, secs: float = 9.0) -> void:
	if goal == "routine":
		_leave_routine()
	var off := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized() * randf_range(7.0, 10.0)
	dest = pos + off
	path = [dest]
	goal = "travel"
	flee_pos = Vector3.INF
	think_t = secs
	n.set_meta("investigating", pos)
	VFX.text(n.global_position + Vector3(0, 2.4, 0), ["Тревога!", "Все туда!", "Что там творится?"][randi() % 3], Color(1.0, 0.7, 0.4), 0.8)

## Walk straight to a point (no alarm, no offset) — errands such as digging a cache.
func walk_to(pos: Vector3, secs: float = 20.0) -> void:
	if goal == "routine":
		_leave_routine()
	dest = pos
	path = [pos]
	goal = "travel"
	flee_pos = Vector3.INF
	think_t = secs

## Stay put for a while (digging, tending a wounded ally…); thinking resumes after `secs`.
func hold(secs: float = 1.5) -> void:
	if goal == "routine":
		_leave_routine()
	goal = "hold"
	path = []
	think_t = maxf(think_t, secs)
	n.move_input = Vector3.ZERO

func on_lost_to(winner) -> void:
	if winner == null or not is_instance_valid(winner):
		return
	var r := r_of(winner.actor_id)
	var cat: String = winner.weapon_cat() if winner.data else "unarmed"
	r.lost_vs[cat] = r.lost_vs.get(cat, 0) + 1
	r.respect += 0.3
	if cat in ["bow", "firearm", "staff"]:
		lost_to_ranged += 1

# ---------------------------------------------------------------- main loop
func tick(delta: float) -> void:
	if Perf.enabled:
		var t0 := Time.get_ticks_usec()
		_tick(delta)
		Perf.add("ai", Time.get_ticks_usec() - t0)
	else:
		_tick(delta)

func _tick(delta: float) -> void:
	if n.yielding:
		n.move_input = Vector3.ZERO
		n.yield_t -= delta
		if n.yield_t <= 0.0:
			n.end_yield()
			goal = "flee"
			think_t = 3.0
		return
	# Chronicles of Rivals: a visible retreat — it runs (or holds a learnt
	# spatial channel); it does not fight on while retreating
	if n.has_meta("rival_retreat"):
		goal = "flee"
		var thr = Game.player
		n.move_input = Vector3.ZERO
		if not n.has_meta("rival_channel") and thr != null and is_instance_valid(thr):
			var away: Vector3 = n.global_position - thr.global_position
			away.y = 0
			if away.length() > 0.01:
				n.move_input = away.normalized()
		return
	swap_cd = maxf(0.0, swap_cd - delta)
	if fp != null:
		fp.update(delta)
	think_t -= delta
	if think_t <= 0.0:
		var far = Game.player != null and is_instance_valid(Game.player) and n.global_position.distance_squared_to(Game.player.global_position) > 3600.0
		think_t = (2.0 if n.lod_tier >= 2 else (0.9 if far else 0.32)) + randf() * 0.12
		_think()
	_act(delta)

func power_of(a) -> float:
	if a == null or not is_instance_valid(a):
		return 1.0
	var dps := 10.0
	if a.data:
		var w: Dictionary = a.weapon()
		dps = (ItemDB.stat(w, "dmg") if not w.is_empty() else 6.0 + a.level) * ItemDB.base(w.get("base", "")).get("spd", 1.2)
		dps *= 1.0 + 0.035 * a.mastery_lvl()
	else:
		dps = a.base_dmg * (1.0 + 0.09 * (a.level - 1))
	var ehp: float = a.hp * (1.0 + a.stat("armor") / 60.0)
	return maxf(1.0, sqrt(ehp * dps))

func _think() -> void:
	if not n.can_act():
		return
	var sight := 21.0 if not Game.is_night() else 14.0
	if n.role in ["guard", "soldier"]:
		sight += 4.0
	var enemies: Array = []
	var contenders: Array = []
	for a in Game.actors_near(n.global_position, sight):
		if a == n or a.is_dead:
			continue
		var d: float = a.global_position.distance_to(n.global_position)
		if a.statuses.has("stealth") and d > 3.5:
			continue
		if Game.is_enemy(n, a):
			enemies.append(a)
		elif a.team == "bot" and n.team == "bot" and a.faction_id != n.faction_id:
			# rivals settle scores outside town, never on a peaceful street
			if CityPeace.inst == null or not CityPeace.inst.in_peace_zone(a.global_position):
				contenders.append(a)
	var hp_f: float = n.hp / maxf(1.0, n.max_hp)
	var my_pow := power_of(n)
	var best_goal := "idle"
	var best_s := 0.15
	var best_t = null
	# WORLD MIND: a group that decided to fight holds together for a while;
	# one that chose to talk, watch or stay away does not start the fight
	var committed: bool = n.has_meta("wm_commit_until") and Time.get_ticks_msec() < int(n.get_meta("wm_commit_until"))
	var wm_stance: String = str(n.get_meta("wm_stance", ""))
	# a gang that decided to attack keeps the hero in mind past normal sight (they came FOR him)
	var hero = Game.player
	if committed and hero != null and is_instance_valid(hero) and not hero.is_dead and not enemies.has(hero) and not hero.statuses.has("stealth"):
		if Game.is_enemy(n, hero) and n.global_position.distance_to(hero.global_position) < 45.0:
			enemies.append(hero)
	# a World Mind hunter who came to speak first holds his fire until he has spoken
	var talk_first: bool = n.has_meta("wm_talk_first")
	if talk_first and hero != null:
		enemies.erase(hero)
	# FIREARM AI 3.0: a gunman fights only whom he has really seen and has a reason to shoot
	var fp_on := _fp_on()
	if fp_on:
		# (a hunter who came to speak first is not tipped off and does not pull the hero back
		# in from his memory: words before shots — WMHunt._fight lifts it if the hero strikes)
		if (committed or n.hunting_player) and not talk_first and hero != null and is_instance_valid(hero) and not hero.is_dead and Game.is_enemy(n, hero) and not fp.engaged_with(hero) and n.global_position.distance_to(hero.global_position) < 120.0:
			fp.tip(hero)
		enemies = enemies.filter(func(e): return fp.engaged_with(e))
		for id in fp.known:
			var kk: Dictionary = fp.known[id]
			if talk_first and kk.a == hero:
				continue
			if kk.hostile and fp.engaged_with(kk.a) and not enemies.has(kk.a) and kk.a.global_position.distance_to(n.global_position) < 60.0:
				enemies.append(kk.a)
	if wm_stance == "flee" and Game.player != null and is_instance_valid(Game.player) and not Game.player.is_dead:
		if n.global_position.distance_to(Game.player.global_position) < 40.0:
			threat = Game.player
			_set_goal("flee", null)
			return
	# --- fight
	for e in enemies:
		var s := _fight_score(e, my_pow, true)
		if s > best_s:
			best_s = s
			best_goal = "fight"
			best_t = e
	if n.role == "bot" or n.role == "hunter":
		for c in contenders:
			var s2 := _fight_score(c, my_pow, false)
			if s2 > best_s:
				best_s = s2
				best_goal = "fight"
				best_t = c
	# --- villagers never fight
	if n.role in ["villager", "trader"] and enemies.size() > 0:
		best_goal = "flee"
		best_s = 2.0
		threat = enemies[0]
	# --- flee / yield
	if enemies.size() > 0 and n.role not in ["villager", "trader"]:
		var thr = n.last_attacker if (n.last_attacker != null and is_instance_valid(n.last_attacker) and not n.last_attacker.is_dead) else enemies[0]
		var ratio := my_pow / power_of(thr)
		var flee_line = 0.18 + 0.32 * p.caution
		if committed:
			flee_line = 0.12          # committed: only a desperate state breaks the line
		if hp_f < flee_line and ratio < 1.6:
			var fs = 1.3 + (1.0 - hp_f) + p.caution * 0.5
			if hp_f < 0.15 and p.caution >= 0.4 and n.role in ["bot", "enemy"] and thr is Actor and thr.kind == "humanoid" and n.spared_by == "" and not n.def_id in ["skeleton", "automaton", "combat_robot", "android", "skeleton_minion"]:
				n.start_yield()
				return
			if fs > best_s:
				best_s = fs
				best_goal = "flee"
				threat = thr
	# --- cautious characters avoid much stronger enemies nearby
	if enemies.size() > 0 and n.role == "bot" and best_goal != "flee" and not committed:
		for e in enemies:
			var avoid_r := 22.0 if (goal == "flee" and threat == e) else 12.0
			if e.global_position.distance_to(n.global_position) < avoid_r:
				var r2: float = my_pow / power_of(e)
				if r2 < 0.55 and p.caution >= 0.45:
					var av: float = 1.0 + p.caution * 0.6 + (0.55 - r2)
					if av > best_s:
						best_s = av
						best_goal = "flee"
						threat = e
	# --- heal
	if hp_f < 0.45 and n.data and n.data.inv.count("potion_hp") > 0 and n.act.is_empty():
		_drink()
	# --- hunters chase the player
	if n.hunting_player and not talk_first and Game.player and not Game.player.is_dead:
		var dp: float = n.global_position.distance_to(Game.player.global_position)
		if dp < 120.0 and best_goal != "flee":
			if dp < sight and (not fp_on or fp.engaged_with(Game.player)):
				best_goal = "fight"
				best_t = Game.player
				best_s = 3.0
			else:
				best_goal = "travel"
				dest = Game.player.global_position
				best_s = 1.5
	# --- a committed gang weighed its courage together: while the decision holds a member
	# does not drift off to orbs or loot because his own odds look poor (fear still breaks it via flee)
	if committed and hero != null and enemies.has(hero) and best_goal != "flee" and best_goal != "fight":
		best_goal = "fight"
		best_t = hero
		best_s = maxf(best_s, 1.0)
	# --- assist a benefactor (the player) in combat
	if Game.player and is_instance_valid(Game.player) and not Game.player.is_dead and best_goal != "flee":
		var gr: float = r_of("player").gratitude
		if gr > 0.5 and Game.player.combat_t < 2.0 and Game.player.global_position.distance_to(n.global_position) < 26.0:
			var pt = Game.player.last_attacker
			if pt != null and is_instance_valid(pt) and not pt.is_dead and pt != n:
				var sa := 0.9 + gr * 0.5
				if sa > best_s:
					best_s = sa
					best_goal = "fight"
					best_t = pt
					n.add_aggro(pt, 20.0)
	# FIREARM AI 3.0: suspicion, a check, a search or the way back to the post
	if fp_on and best_goal != "flee" and best_goal != "fight" and fp.wants_attention():
		best_goal = "fp"
		best_s = maxf(best_s, 1.5)
		best_t = fp.focus
	# out of rounds with nothing else to hold: back off
	if fp_on and fp.dry and best_goal == "fight" and Ammo.loaded(n) <= 0 and Ammo.reserve(n) <= 0:
		best_goal = "flee"
		threat = best_t
	# a committed fighter does not wander off to pick up orbs or loot mid-fight
	if (best_goal == "idle" or best_s < 0.8) and not (committed and best_goal == "fight"):
		var alt := _peaceful_goal(hp_f)
		if alt.s > best_s:
			best_s = alt.s
			best_goal = alt.g
	_set_goal(best_goal, best_t)

func _fight_score(e, my_pow: float, hostile: bool) -> float:
	var d: float = e.global_position.distance_to(n.global_position)
	var ratio: float = my_pow / power_of(e)
	var s: float
	if hostile:
		s = 0.6 + p.aggr * 0.6
		s *= clampf(ratio, 0.35, 2.2)
		if ratio < 0.8:
			s -= p.caution * 0.6
	else:
		# contenders: only attack when clearly stronger or target weakened
		var weak: float = 1.0 - e.hp / maxf(1.0, e.max_hp)
		s = (ratio - 1.15) * p.aggr * 0.9 + weak * p.ambition * 0.6 * (1.0 if e.combat_t < 4.0 else 0.4)
		if p.caution > 0.7 and ratio < 1.6:
			s -= 0.4
	if e == n.last_attacker:
		s += 0.6
	# a fresh grudge (aggro) keeps the fighter on the one it is angry with
	if n.aggro.has(e.actor_id) and int(n.aggro[e.actor_id]) > Time.get_ticks_msec():
		s += 0.4
	if e.is_player:
		var st: String = str(n.get_meta("wm_stance", ""))
		if st in ["parley", "avoid", "watch", "leave", "flee"] and n.last_attacker != e:
			s -= 3.0
		elif n.has_meta("wm_commit_until") and Time.get_ticks_msec() < int(n.get_meta("wm_commit_until")):
			s += 0.8
	var r := r_of(e.actor_id)
	s += r.grudge * p.venge * 0.8
	s -= r.gratitude * 1.5
	s -= r.fear * p.caution * 0.6
	if e.is_player and n.record.size() > 0:
		var pr: Dictionary = n.record.get("rel", {})
		s += float(pr.get("grudge", 0.0)) * p.venge * 0.5 + float(pr.get("rivalry", 0.0)) * 0.3
		s -= float(pr.get("gratitude", 0.0)) * 1.2
	if n.role in ["guard", "soldier"] and n.home != Vector3.ZERO and e.global_position.distance_to(n.home) > 45.0:
		s -= 0.6
	# a squad on a «follow» order stays with the hero: it fights what comes
	# near (within ~14 m of the hero), but does not run off after foes far away
	if n.role == "soldier" and n.squad.size() > 0 and str(n.squad.get("order", "")) == "follow":
		var de: float = e.global_position.distance_to(n.squad.get("pos", n.global_position))
		if de > 14.0:
			s -= 2.0 + (de - 14.0) / 8.0
	s -= d / 45.0
	if e.get("yielding") == true:
		s -= 2.0
	return s

func _peaceful_goal(hp_f: float) -> Dictionary:
	var out := {"g": "wander", "s": 0.2}
	var w = Game.world
	if w == null:
		return out
	# daily routine of townsfolk (CityLife): work, trade, inn, home, guard posts
	if n.role in ["villager", "trader", "guard"] and CityLife.inst != null and str(n.get("settlement_id")) != "":
		var pl: Dictionary = CityLife.inst.plan(n)
		if not pl.is_empty() and pl.act != "job" and pl.act != "stroll":
			if pl != routine:
				if goal == "routine":
					_exit_building()
				routine = pl
				_r_state = ""
			return {"g": "routine", "s": 1.0}
		if not pl.is_empty() and pl.act == "stroll":
			return {"g": "wander_home", "s": 0.6}
	# schedules
	if n.role in ["villager", "trader"]:
		var bm_on: bool = w.get("director") != null and w.director != null and w.director.has_method("blood_moon_active") and w.director.blood_moon_active()
		if (Game.is_night() and n.role == "villager") or bm_on:
			return {"g": "home", "s": 1.2}
		# daily work at a real spot (forge, stall, well, bench, field)
		if n.has_meta("job"):
			if _work_t <= 0.0 and _work_t > -0.01:
				_work_t = randf_range(25.0, 45.0)
			if _work_t > 0.0:
				return {"g": "work", "s": 0.8}
		return {"g": "wander_home", "s": 0.6}
	if n.role == "guard":
		return {"g": "patrol", "s": 0.7}
	if n.role == "soldier" and n.squad.size() > 0:
		return {"g": "duty", "s": 0.9 + p.loyal * 0.5}
	if n.role == "witness":
		return {"g": "wander_home", "s": 0.6}
	if n.role == "companion" or n.role == "double":
		return {"g": "idle", "s": 0.1}
	# a territorial guard (factory guard, hired rifleman, PMC) keeps to his post and watches
	if str(n.def_id) != "" and str(DBActors.eget(n.def_id, {}).get("stance", "")) == "territorial":
		if n.global_position.distance_to(n.home) > 9.0 or randf() < 0.35:
			return {"g": "wander_home", "s": 0.6}
		return {"g": "idle", "s": 0.5}
	# contenders / bandits: slither-style growth
	if n.can_loot and w.get("loot") and n.data:
		var drop = w.loot.wanted_drop_near(n, 22.0)
		if drop:
			var s = 0.8 + p.greed * 0.7
			if s > out.s:
				out = {"g": "loot", "s": s}
				obj = drop
	if w.get("orbs") and n.data:
		var cnt: int = w.orbs.count_near(n.global_position, 16.0)
		var so: float = minf(1.0, cnt / 6.0) * (0.45 + p.greed * 0.6) * (1.2 if hp_f > 0.6 else 0.8)
		if so > out.s:
			out = {"g": "orbs", "s": so}
	if n.can_loot and n.role in ["bot", "enemy"]:
		var ch = Game.grid.nearest(n.global_position, 30.0, "interact", func(o): return o is Chest and not o.get("opened"))
		if ch:
			var sc = 0.55 + p.greed * 0.4 + p.curious * 0.3 + (0.5 if n.relic_hunter else 0.0)
			if sc > out.s:
				out = {"g": "chest", "s": sc}
				obj = ch
	# blood moon: cautious contenders seek the safety of a settlement, the bold go hunting
	if n.role == "bot" and w.get("director") and w.director != null and w.director.has_method("blood_moon_active") and w.director.blood_moon_active():
		if p.caution > 0.55 and w.gen:
			var best_s = null
			var bd := 400.0
			for s in w.gen.settlements:
				var d: float = Vector2(n.global_position.x, n.global_position.z).distance_to(s.pos)
				if d < bd:
					bd = d
					best_s = s
			if best_s != null and bd > 18.0:
				dest = Vector3(best_s.pos.x, 0, best_s.pos.y)
				return {"g": "travel", "s": 1.4}
		elif p.aggr > 0.6:
			out.s = minf(out.s, 0.3)   # roam and fight rather than gather
	if n.role == "bot" and w.get("director") and w.director.has_method("event_near"):
		var ev = w.director.event_near(n.global_position, 220.0)
		if ev != null:
			var se = 0.5 + p.ambition * 0.4 + p.curious * 0.25
			if se > out.s:
				out = {"g": "travel", "s": se}
				dest = ev.pos
	var sx = 0.3 + p.curious * 0.45
	if sx > out.s:
		out = {"g": "explore", "s": sx}
	return out

func _set_goal(g: String, t) -> void:
	if g != goal:
		path.clear()
		idle_t = 0.0
		if goal == "routine":
			_leave_routine()
	goal = g
	target = t
	match g:
		"fight":
			if t:
				n.add_aggro(t, 15.0)
		"explore":
			if path.is_empty():
				_plan_explore()
		"home":
			if path.is_empty():
				var b = _home_building()
				if b:
					path = [b.door_out, b.door_in, b.interior_points[0] if b.interior_points.size() > 0 else b.door_in]
				else:
					path = [n.home]
		"wander_home":
			if path.is_empty():
				path = [n.home + Vector3(randf_range(-10, 10), 0, randf_range(-10, 10))]
		"patrol":
			if path.is_empty():
				# walk the settlement perimeter post to post
				_patrol_i = (_patrol_i + 1) % 6
				var a := TAU * _patrol_i / 6.0 + float(n.get_instance_id() % 7)
				path = [n.home + Vector3(cos(a), 0, sin(a)) * randf_range(12.0, 18.0)]
		"work":
			var job: Dictionary = n.get_meta("job", {})
			if job.has("pos"):
				path = [job.pos]
		"duty":
			var sp: Vector3 = n.squad.get("pos", n.home)
			if path.is_empty() or path[-1].distance_to(sp) > 3.0:
				path = [sp + Vector3(randf_range(-4, 4), 0, randf_range(-4, 4))]
		"travel":
			path = [dest]
		"wander":
			if path.is_empty():
				path = [n.global_position + Vector3(randf_range(-25, 25), 0, randf_range(-25, 25))]

func _home_building():
	if Game.world == null or not Game.world.get("terrain") or Game.world.terrain == null:
		return null
	if not Game.world.terrain.has_method("building_at"):
		return null
	var best = null
	var bd := 40.0
	for b in n.get_tree().get_nodes_in_group("buildings"):
		if Housing.is_private_building(b):
			continue          # the player's house is never anyone else's home
		var d: float = b.global_position.distance_to(n.home)
		if d < bd:
			bd = d
			best = b
	return best

func _plan_explore() -> void:
	var tries := 0
	var tree = n.get_tree()
	# visit a nearby building interior sometimes
	if randf() < 0.35 + p.curious * 0.3:
		var bs = tree.get_nodes_in_group("buildings")
		bs.shuffle()
		for b in bs:
			tries += 1
			if tries > 12:
				break
			if Housing.is_private_building(b):
				continue
			if b.global_position.distance_to(n.global_position) < 70.0 and b.get("door_out") != null:
				path = [b.door_out, b.door_in]
				if b.interior_points.size() > 0:
					path.append(b.interior_points[randi() % b.interior_points.size()])
				return
	var a := randf() * TAU
	path = [n.global_position + Vector3(cos(a), 0, sin(a)) * randf_range(20.0, 55.0)]

func _drink() -> void:
	# tourney rules (FACTIONS & RIFTS §9): no potions in the ring — a bout goes
	# to the yield at a quarter of health, a drink would make it endless
	if n.has_meta("act_role") and str(n.get_meta("act_role")) == "duel":
		return
	for it in n.data.inv.items:
		if it.base == "potion_hp":
			n.heal(n.max_hp * 0.4)
			n.data.inv.consume("potion_hp", 1)
			VFX.burst(n.chest(), Color(0.4, 1.0, 0.4), 8, 0.3)
			return

# ---------------------------------------------------------------- acting
func _act(delta: float) -> void:
	if not n.can_act():
		n.move_input = Vector3.ZERO
		return
	if goal == "routine":
		_routine(delta)
		return
	if n.blocking:
		block_t -= delta
		if block_t <= 0.0:
			n.set_block(false)
	match goal:
		"fight":
			_combat(delta)
		"flee":
			if flee_pos != Vector3.INF:
				var away_p: Vector3 = n.global_position - flee_pos
				away_p.y = 0
				if away_p.length() > 34.0:
					flee_pos = Vector3.INF
					goal = "idle"
					n.move_input = Vector3.ZERO
					return
				_steer(away_p.normalized() if away_p.length() > 0.1 else Vector3.FORWARD, delta, 1.0)
				return
			if threat == null or not is_instance_valid(threat) or threat.is_dead:
				goal = "idle"
				return
			var away: Vector3 = n.global_position - threat.global_position
			away.y = 0
			if away.length() > 30.0:
				goal = "idle"
				n.move_input = Vector3.ZERO
				return
			_steer(away.normalized(), delta, 1.0)
			if away.length() < 4.0 and randf() < 0.02:
				n.dodge(away.normalized().rotated(Vector3.UP, randf_range(-0.8, 0.8)))
		"orbs":
			if Game.world and Game.world.get("orbs"):
				var op: Vector3 = Game.world.orbs.nearest_orb(n.global_position, 18.0)
				if op == Vector3.INF:
					goal = "idle"
					think_t = 0.0
				else:
					_move_to(op, delta)
		"loot":
			if obj == null or not is_instance_valid(obj):
				goal = "idle"
				think_t = 0.0
			elif n.global_position.distance_to(obj.global_position) < 1.6:
				Game.world.loot.pickup(n, obj)
				obj = null
				goal = "idle"
			else:
				_move_to(obj.global_position, delta)
		"chest":
			if obj == null or not is_instance_valid(obj) or obj.get("opened"):
				goal = "idle"
				think_t = 0.0
			elif n.global_position.distance_to(obj.global_position) < 2.2:
				n.start_action("interact", 0.4, 0.5, {"anim": "interact"})
				obj.interact(n)
				obj = null
				goal = "idle"
			else:
				_move_to(obj.global_position, delta)
		"idle":
			n.move_input = Vector3.ZERO
			idle_t += delta
			if idle_t > 2.0:
				think_t = 0.0
		"work":
			_work(delta)
		"hold":
			n.move_input = Vector3.ZERO
		"fp":
			_fp_act(delta)
		_:
			_follow_path(delta)

## Carry out the CityLife plan: walk to the place (through the door when it
## is indoors), settle there and perform the activity. Indoors the person is
## placed at the spot from the doorway (no indoor path-finding needed).
func _routine(delta: float) -> void:
	var pl: Dictionary = routine
	if pl.is_empty():
		goal = "idle"
		return
	if pl.act == "patrol":
		var ring: Array = pl.get("patrol", [])
		if ring.is_empty():
			goal = "idle"
			return
		var wp: Vector3 = ring[_r_patrol_i % ring.size()]
		var to: Vector3 = wp - n.global_position
		to.y = 0
		if to.length() < 1.6:
			_r_patrol_i += 1
		else:
			_move_to(wp, delta, 0.7)
		return
	var sp: Dictionary = pl.get("spot", {})
	if sp.is_empty():
		goal = "idle"
		return
	var door: Vector3 = sp.door
	var indoor: bool = sp.bid != "" and door != Vector3.INF
	if _r_state == "":
		var dest: Vector3 = door if indoor else sp.pos
		var to2: Vector3 = dest - n.global_position
		to2.y = 0
		if to2.length() > (1.3 if indoor else 0.7):
			_move_to(dest, delta, 0.85 if pl.act != "patrol" else 0.7)
			return
		if indoor:
			n.global_position = sp.pos + Vector3(0, 0.05, 0)
			if n.has_method("reset_physics_interpolation"):
				n.reset_physics_interpolation()
			n.set_meta("indoors", sp.bid)
		_r_state = "at"
		CityLife.inst.arrived(n, pl)
		if n.rig:
			n.rig.pose = "sit" if pl.act in ["eat", "inn", "bench"] and sp.kind in ["inn_seat", "bench"] else ("sleep" if pl.act in ["sleep", "home"] else "")
	n.move_input = Vector3.ZERO
	n.velocity = Vector3.ZERO
	_turn_to(sp.face, delta)
	CityLife.inst.perform(n, pl, delta)

## Turn toward a direction; snaps when nearly there (slerp between almost
## parallel vectors produces a non-unit axis and an engine error).
func _turn_to(face: Vector3, delta: float) -> void:
	face.y = 0
	if face.length() < 0.01:
		return
	face = face.normalized()
	if n.facing.dot(face) > 0.995:
		n.facing = face
	else:
		n.facing = n.facing.slerp(face, minf(1.0, delta * 6.0)).normalized()

func _leave_routine() -> void:
	_exit_building()
	var sp: Dictionary = routine.get("spot", {})
	if CityLife.inst and not sp.is_empty() and n.get_meta("spot_id", "") == sp.get("id", ""):
		CityLife.inst.release(n)
	routine = {}
	_r_state = ""

## Step out of the building through its door (and stand up).
func _exit_building() -> void:
	if n.rig:
		n.rig.pose = ""
	if n.has_meta("indoors"):
		var sp: Dictionary = routine.get("spot", {})
		n.remove_meta("indoors")
		if not sp.is_empty() and sp.door != Vector3.INF:
			n.global_position = sp.door + Vector3(0, 0.1, 0)
			if n.has_method("reset_physics_interpolation"):
				n.reset_physics_interpolation()

## Working at the job spot: walk there, face the workplace, animate.
func _work(delta: float) -> void:
	var job: Dictionary = n.get_meta("job", {})
	if not job.has("pos"):
		goal = "idle"
		return
	_work_t -= delta
	if _work_t <= 0.0:
		_work_t = -randf_range(8.0, 15.0)     # short break, then back to work
		goal = "idle"
		think_t = 0.0
		return
	var jp: Vector3 = job.pos
	var to: Vector3 = jp - n.global_position
	to.y = 0
	if to.length() > 1.0:
		_move_to(jp, delta, 0.8)
		return
	n.move_input = Vector3.ZERO
	var face: Vector3 = job.get("face", Vector3.ZERO)
	if face.length() > 0.1:
		_turn_to(face.normalized(), delta)
	_work_anim_t -= delta
	if _work_anim_t > 0.0 or not n.act.is_empty():
		return
	match String(job.get("kind", "")):
		"forge":
			_work_anim_t = 1.3
			n.start_action("work", 0.6, 0.35, {"anim": "overhead"})
			var hit_p: Vector3 = n.global_position + n.facing * 0.9 + Vector3(0, 0.9, 0)
			n.get_tree().create_timer(0.25, false).timeout.connect(func():
				if is_instance_valid(n) and n.global_position.distance_to(Game.player.global_position if Game.player else n.global_position) < 40.0:
					VFX.burst(hit_p, Color(1.0, 0.7, 0.3), 7, 0.18)
					Audio.play_sfx("hit_metal", hit_p, -14.0, 0.15))
		"stall":
			_work_anim_t = randf_range(3.0, 6.0)
			n.start_action("work", 0.5, 0.3, {"anim": "interact"})
		"field", "wood":
			_work_anim_t = 1.6
			n.start_action("work", 0.7, 0.4, {"anim": "overhead"})
		_:
			_work_anim_t = randf_range(4.0, 8.0)
			n.start_action("work", 0.5, 0.3, {"anim": "interact"})

func _follow_path(delta: float) -> void:
	if path.is_empty():
		n.move_input = Vector3.ZERO
		idle_t += delta
		if idle_t > 1.5 + randf() * 2.0:
			idle_t = 0.0
			if goal in ["explore", "wander", "wander_home", "patrol", "travel"]:
				goal = "idle"
				think_t = 0.0
		return
	var wp: Vector3 = path[0]
	var to = wp - n.global_position
	to.y = 0
	if to.length() < 1.1:
		path.pop_front()
		return
	_move_to(wp, delta, 0.75 if goal in ["wander_home", "patrol", "home"] else 1.0)

func _move_to(pos: Vector3, delta: float, spd: float = 1.0) -> void:
	var to = pos - n.global_position
	to.y = 0
	if to.length() < 0.3:
		n.move_input = Vector3.ZERO
		return
	_steer(to.normalized(), delta, spd)

func _steer(dir: Vector3, delta: float, spd: float) -> void:
	# stuck / wall handling: side-step perpendicular for a moment
	if side_t > 0.0:
		side_t -= delta
		dir = (dir * 0.3 + side_dir).normalized()
	elif n.is_on_wall():
		side_dir = dir.cross(Vector3.UP).normalized() * (1.0 if randf() < 0.5 else -1.0)
		side_t = 0.6
	stuck_t += delta
	if stuck_t > 1.5:
		if n.global_position.distance_to(last_pos) < 0.8 and n.move_input.length() > 0.1:
			side_dir = dir.cross(Vector3.UP).normalized() * (1.0 if randf() < 0.5 else -1.0)
			side_t = 1.0
			if goal in ["explore", "wander", "travel"] and path.size() > 0 and randf() < 0.5:
				path.pop_front()
		last_pos = n.global_position
		stuck_t = 0.0
	# separation from nearby actors (spread over frames: refreshed every 0.15 s)
	_sep_t -= delta
	if _sep_t <= 0.0:
		_sep_t = 0.15
		var sep := Vector3.ZERO
		for a in Game.actors_near(n.global_position, 1.4):
			if a != n and not a.is_dead:
				var off: Vector3 = n.global_position - a.global_position
				off.y = 0
				if off.length() > 0.01:
					sep += off.normalized() * (1.4 - off.length())
		_sep_cache = sep
	n.move_input = (dir + _sep_cache * 0.6).normalized() * spd

## Cached line of sight to the current target (one ray per 0.2 s, not per tick).
func _has_los(t, delta: float) -> bool:
	_los_t -= delta
	if _los_t <= 0.0 or _los_tgt != t:
		_los_t = 0.2
		_los_tgt = t
		_los_ok = Combat.line_of_sight(n.chest(), t.chest())
	return _los_ok

func _combat(delta: float) -> void:
	var t = target
	if t == null or not is_instance_valid(t) or t.is_dead or (t.get("yielding") == true):
		goal = "idle"
		think_t = 0.0
		n.move_input = Vector3.ZERO
		return
	var to: Vector3 = t.global_position - n.global_position
	to.y = 0
	var d := to.length()
	var dir = to.normalized() if d > 0.01 else n.facing
	var r: float = n.weapon_range()
	var ranged: bool = n.is_ranged()
	if d > 40.0:
		goal = "idle"
		return
	# FIREARM AI 3.0: an unseen target is never tracked by its real position —
	# the gunman holds on the last place he saw it, then searches there
	var fp_on := _fp_on()
	_ward_holding = false
	if fp_on:
		if not fp.sees(t):
			var wb: Dictionary = n.weapon_base()
			if Ammo.has_mag(wb) and Ammo.loaded(n) < int(wb.get("mag", 1)) and n.reload_t <= 0.0 and Ammo.reserve(n) > 0 and n.act.is_empty():
				n.reload()          # the lull is the time to reload
			if fp.state in [FirePerception.LOST, FirePerception.SEARCHING]:
				_fp_act(delta)
			else:
				n.move_input = Vector3.ZERO
				_turn_to(fp.lkp_of(t) - n.global_position, delta)
			return
		r = fp.effective_range(t)
	# weapon swap by distance
	if swap_cd <= 0.0 and n.data:
		swap_cd = 5.0
		if not ranged and d > 10.0:
			_swap_to(["bow", "firearm", "staff"])
		elif ranged and d < 3.0 and n.weapon_cat() != "staff":
			_swap_to(["sword", "dagger", "spear", "heavy"])
	n.face_dir(dir)
	strafe_t -= delta
	if strafe_t <= 0.0:
		strafe_t = randf_range(0.8, 2.0)
		strafe = -strafe
	var t_ranged: bool = t.is_ranged() if t.has_method("is_ranged") else false
	var pref: Vector2 = AbilityAI.preferred_range(n) if n.data else Vector2.ZERO
	if pref.y > 0.0 and ranged:
		# healers and summoners keep their distance (behind the line)
		if d < pref.x:
			_steer(-dir, delta, 0.9)
		elif d > pref.y:
			_steer(dir, delta, 0.8)
		else:
			_steer(dir.cross(Vector3.UP) * strafe, delta, 0.5)
		# the staff's basic bolt is free (ManaSys): casters keep shooting it while
		# their mana slowly returns, and spend mana only on real spells
		if d <= r and _has_los(t, delta) and not AbilityAI.is_healer(n):
			n.attack(dir)
	elif ranged:
		if fp_on and Ammo.loaded(n) <= 0 and Ammo.reserve(n) <= 0 and n.reload_t <= 0.0:
			fp.out_of_ammo()
			if not _swap_dry():
				threat = t
				goal = "flee"
				think_t = 5.0
			return
		var want_cover: bool = (p.caution > 0.55 or DBActors.eget(n.def_id, {}).get("cover", false) or lost_to_ranged >= 2) and t_ranged
		if want_cover:
			cover_t -= delta
			if cover_t <= 0.0:
				cover_t = 2.5
				cover_pos = _find_cover(t)
		if want_cover and cover_pos != null and n.global_position.distance_to(cover_pos) > 1.0 and d < r:
			_move_to(cover_pos, delta)
		elif d > r * 0.85:
			_steer(dir, delta, 1.0)
		elif d < r * 0.35:
			_steer(-dir, delta, 0.9)
		else:
			_steer(dir.cross(Vector3.UP) * strafe, delta, 0.6)
		if fp_on:
			_ward_holding = _ward_hold(t, d, delta)
			if not _ward_holding:
				if fp.state in [FirePerception.AIMING, FirePerception.FIRING] and fp.gap_t <= 0.0:
					n.move_input *= 0.2         # a shooter steadies for the burst
				fp.fire_control(t, d, delta)
		elif d <= r and _has_los(t, delta) and not _ward_hold(t, d, delta):
			n.attack(dir)
	else:
		if d > r * 0.8:
			var appr = dir
			if t_ranged and lost_to_ranged >= 2:
				appr = (dir + dir.cross(Vector3.UP) * strafe * 0.6).normalized()
				if randf() < 0.01:
					n.dodge(appr)
			_steer(appr, delta, 1.0)
		else:
			n.move_input = dir.cross(Vector3.UP) * strafe * 0.25
			if not n.blocking:
				n.attack(dir)
		# defend against incoming melee
		if not n.blocking and d < 3.6 and t.act.get("name", "") == "melee" and randf() < p.caution * 0.08:
			n.set_block(true)
			block_t = 0.45
	# dodge incoming heavy actions
	if d < 6.0 and t.act.get("name", "") in ["skill", "spell"] and randf() < 0.03 + p.caution * 0.04:
		n.dodge(dir.cross(Vector3.UP) * strafe)
	# a gunman holding fire (the target out of sight, or behind a shell he will not waste rounds
	# on) does not let his weapon skills fire for him either: no round into a wall or a strong shield
	if fp_on and (_ward_holding or not fp.sees(t)):
		return
	# «Ascension» abilities: scored by the real situation (see AbilityAI)
	if randf() < 0.15 and n.data and n.act.is_empty() and (not fp_on or fp.los_fresh(t)) and AbilityAI.act(n, t, d, dir):
		return
	# skills & spells
	if randf() < 0.12 and n.data and n.act.is_empty() and (not fp_on or fp.los_fresh(t)):
		var slots: Array = n.data.active_slots(n.mastery_cat())
		for i in 3:
			var id: String = slots[i]
			if id == "" or n.skill_cd.has(id):
				continue
			var sp := DBSkills.spell(id)
			var useful := false
			if not sp.is_empty():
				useful = n.mana >= sp.mana and (d < 16.0 or id in ["st_shield"])
				if id in ["blink", "riftdash"] and d < 4.0:
					useful = false
			else:
				useful = d < r + 2.5 or id in ["dg_stealth", "hv_unstoppable", "st_shield"]
			if useful:
				n.use_slot(i, dir)
				break
	if n.hp < n.max_hp * 0.35 and randf() < 0.05 and n.data and n.data.inv.count("potion_hp") > 0:
		_drink()

## DEFENCE 3.0: the target stands behind a bullet barrier. A weak shield (I–II)
## or a cracking one is broken by focused fire; against a mirror veil or
## stronger the rounds bounce or do nothing, so the shooter stops firing,
## reloads and waits it out with his aim on the target (or closes in with a
## blade when one is at hand and the target is near). He fires again the
## moment the barrier is about to fall. Returns true while holding fire.
func _ward_hold(t, d: float, _delta: float) -> bool:
	var w = BulletBarrier.active(t)
	if w == null:
		_ward_seen = 0
		return false
	var st := int(w.stage)
	# a weak or cracking shield is worth the rounds; so is any shield for one
	# loaded with shield-breaking rounds (they wear it 1.5x faster)
	if st <= 2 or w.frac() < 0.25 or n.has_meta("ward_breaker"):
		if _ward_seen != st:
			_ward_seen = st
			BulletBarrier.stats.shooters_focus += 1
			_ward_shout(["Щитоломные — огонь!", "Ломаем барьер спецпатронами!"] if n.has_meta("ward_breaker") and st > 2 else ["Огонь по щиту!", "Ломай барьер!", "Щит слабеет — бей!"])
		return false
	# a green shooter does not believe his eyes: one short burst into the shell, and only when
	# he sees his rounds flash and bounce off it does he stop (the veteran knows at a glance)
	var tid: String = str(t.actor_id)
	if not _ward_probed.has(tid):
		_ward_probed[tid] = true       # once per mage: next time he knows what his rounds will do
		_ward_probe_t = 0.0 if n.get("elite") == true else randf_range(0.6, 1.0)
		_ward_probe_wall = 0.0
	if _ward_probe_t > 0.0:
		# the burst's time runs only while he is actually on the trigger (aiming / firing): a shooter
		# still turning or taking aim has not seen his rounds hit anything yet — but he watches the
		# others' rounds too, so after 3 s he has seen enough either way
		_ward_probe_wall += _delta
		if fp == null or fp.state in [FirePerception.AIMING, FirePerception.FIRING]:
			_ward_probe_t -= _delta
		if _ward_probe_wall < 3.0:
			return false
		_ward_probe_t = 0.0
	if _ward_seen != st:
		_ward_seen = st
		_ward_cover_t = 0.0
		var elite: bool = n.get("elite") == true or n.has_meta("ward_breaker")
		# a timid shooter facing an untouchable mage loses heart and backs off
		if not elite and float(p.get("caution", 0.5)) > 0.68 and st >= 4:
			BulletBarrier.stats.shooters_fled += 1
			_ward_shout(["Его пули не берут! Отходим!", "Это маг! Назад!"])
			threat = t
			goal = "flee"
			think_t = 4.0
			return true
		if d < 12.0 and _has_cat(["sword", "dagger", "spear", "heavy"]):
			BulletBarrier.stats.shooters_closed += 1
			_ward_shout(["Пули не берут — в клинки!", "Вблизи его щит слабее!"])
			_swap_to(["sword", "dagger", "spear", "heavy"])
			swap_cd = 6.0
			return true
		BulletBarrier.stats.shooters_held += 1
		_ward_shout(["Щит?! Не тратить патроны!", "Пули отскакивают — ждём!", "Барьер! Держать прицел!"])
		_call_help(t)
	if float(w.dur) - float(w.t) < 0.6:
		return false                    # it is about to fall: fire as it drops
	var wb: Dictionary = n.weapon_base()
	if Ammo.has_mag(wb) and Ammo.loaded(n) < int(wb.get("mag", 1)) and n.reload_t <= 0.0 and Ammo.reserve(n) > 0 and n.act.is_empty():
		n.reload()                      # the lull is the time to reload
	# while waiting: change position — into cover if there is any, else sideways
	_ward_cover_t -= _delta
	if _ward_cover_t <= 0.0:
		_ward_cover_t = 3.0
		cover_pos = _find_cover(t)
		_ward_shift = null
		if cover_pos == null:
			# open ground: step off to a new angle (a flank), keeping the range — not a statue
			var away: Vector3 = n.global_position - t.global_position
			away.y = 0
			if away.length() > 0.5:
				var side: Vector3 = away.normalized().cross(Vector3.UP) * (1.0 if randf() < 0.5 else -1.0)
				_ward_shift = n.global_position + side * randf_range(4.0, 7.0)
		if cover_pos != null or _ward_shift != null:
			BulletBarrier.stats.shooters_moved += 1
	if cover_pos != null and n.global_position.distance_to(cover_pos) > 1.0:
		_move_to(cover_pos, _delta, 0.8)
	elif _ward_shift != null and n.global_position.distance_to(_ward_shift) > 1.0:
		_move_to(_ward_shift, _delta, 0.6)
	else:
		n.move_input *= 0.3
	return true

## A shooter who cannot get through a barrier calls the others nearby.
func _call_help(t) -> void:
	var k := 0
	for a in Game.actors_near(n.global_position, 25.0):
		if a == n or a.is_dead or a.is_player or a.team != n.team or a.get("brain") == null:
			continue
		if not a.aggro.has(t.actor_id if t.get("actor_id") != null else ""):
			a.add_aggro(t, 40.0)
			k += 1
	if k > 0:
		BulletBarrier.stats.shooters_called += 1

func _ward_shout(lines: Array) -> void:
	VFX.text(n.global_position + Vector3(0, 2.4, 0), lines[randi() % lines.size()], Color(1.0, 0.8, 0.5), 0.8)

func _has_cat(cats: Array) -> bool:
	if n.data == null:
		return false
	for it in n.data.inv.items:
		var b := ItemDB.base(it.base)
		if b.get("slot", "") == "main" and b.get("cat", "") in cats:
			return true
	return false

func _swap_to(cats: Array) -> void:
	var best := {}
	for it in n.data.inv.items:
		var b := ItemDB.base(it.base)
		if b.get("cat", "") == "firearm" and _gun_dry(it, b):
			continue          # an empty gun with no rounds left is not picked up again
		if b.get("slot", "") == "main" and b.get("cat", "") in cats:
			if best.is_empty() or ItemDB.power(it) > ItemDB.power(best):
				best = it
	if not best.is_empty():
		var res: Dictionary = n.data.inv.equip_item(best)
		if res.ok:
			n.refresh_gear()

func _gun_dry(it: Dictionary, b: Dictionary) -> bool:
	if not n.has_meta("npc_ammo") or int(n.get_meta("npc_ammo")) > 0:
		return false
	return Ammo.has_mag(b) and it.has("mag_cur") and int(it.mag_cur) <= 0

## Out of rounds: another loaded gun, else a blade. False: nothing to hold.
func _swap_dry() -> bool:
	var cur: Dictionary = n.weapon()
	var best := {}
	for it in n.data.inv.items:
		if it == cur:
			continue
		var b := ItemDB.base(it.base)
		if b.get("slot", "") != "main":
			continue
		if b.get("cat", "") == "firearm":
			if not _gun_dry(it, b) and (not it.has("mag_cur") or int(it.mag_cur) > 0):
				best = it
				break
		elif b.get("cat", "") in DBSkills.MELEE_CATS and best.is_empty():
			best = it
	if best.is_empty():
		return false
	var res: Dictionary = n.data.inv.equip_item(best)
	if res.ok:
		n.refresh_gear()
		return true
	return false

func _fp_on() -> bool:
	if n.data == null or n.is_player or n.weapon_cat() != "firearm":
		return false
	if fp == null:
		fp = FirePerception.new(n)
	return true

## FIREARM AI 3.0: the gunman's own movement while suspicious, checking,
## searching or walking back to his post.
func _fp_act(delta: float) -> void:
	if fp == null:
		goal = "idle"
		return
	match fp.state:
		FirePerception.SUSPICIOUS, FirePerception.DETECTED, FirePerception.LOST, FirePerception.HOSTILE, FirePerception.AIMING, FirePerception.FIRING:
			n.move_input = Vector3.ZERO
			var lk: Vector3 = fp.lkp_of(fp.focus) if fp.focus != null and is_instance_valid(fp.focus) else fp.search_pt
			if lk != Vector3.INF:
				_turn_to(lk - n.global_position, delta)
		FirePerception.INVESTIGATING, FirePerception.SEARCHING:
			_fp_pt_t -= delta
			if _fp_pt == Vector3.INF or n.global_position.distance_to(_fp_pt) < 1.5 or _fp_pt_t <= 0.0:
				if _fp_pt == Vector3.INF and fp.search_pt != Vector3.INF:
					_fp_pt = fp.search_pt
				else:
					_fp_pt = fp.next_search_point()
				_fp_pt_t = 6.0
			_move_to(_fp_pt, delta, 0.6)
		FirePerception.RETURNING:
			_fp_pt = Vector3.INF
			if n.global_position.distance_to(fp.post) > 2.5:
				_move_to(fp.post, delta, 0.6)
			else:
				n.move_input = Vector3.ZERO
		_:
			_fp_pt = Vector3.INF
			goal = "idle"
			think_t = 0.0

func _find_cover(t) -> Variant:
	var best = null
	var bd := INF
	for i in 8:
		var a := TAU * i / 8.0
		var p2: Vector3 = n.global_position + Vector3(cos(a), 0, sin(a)) * randf_range(3.0, 6.0)
		if Game.world and Game.world.has_method("ground_height"):
			p2.y = Game.world.ground_height(p2)
		if not Combat.line_of_sight(t.chest(), p2 + Vector3(0, 1.0, 0)):
			var d: float = p2.distance_to(n.global_position)
			if d < bd:
				bd = d
				best = p2
	return best
