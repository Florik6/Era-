extends Node
## FIREARM AI & PLAYER DEFENCE — diagnosis probe (measures, never asserts).
## A modern-era mage hero against firearm NPCs: the firearm table and real
## DPS, detection through walls and behind the back, reaction time, fire
## rate, repeated damage per projectile, NPC ammunition, hostility in town.

func _ready() -> void:
	seed(9191)
	get_tree().root.theme = UITheme.make()
	SaveSys.delete_all()
	Chronicle.clear()
	Profile.new_character("Маг", "mage", false, {"skin": 1, "hair": 1, "hair_color": 1, "beard": 0, "cloth": 0})
	Profile.world_seed = 919191
	Profile.current_era = 3
	Settings.cinematics = 0
	Settings.wm_events = "off"
	Settings.wm_hunt = "off"
	var h := H.new()
	get_tree().root.add_child.call_deferred(h)
	Game.start("world")

class H:
	extends Node
	var w
	var pl
	var spot := Vector3.ZERO
	var log_dmg: Array = []          # [t, target, amount, src, dtype]
	var shots: Array = []            # Projectiles fired by the watched NPC
	var shots_blind := 0             # ... fired while the hero was NOT in the shooter's line of sight
	var watch = null
	var t0 := 0

	func wait(s: float) -> void:
		await get_tree().create_timer(s, true, false, true).timeout

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		_run()

	func ground(p: Vector3) -> Vector3:
		w.terrain.force_load_around(p)
		p.y = w.ground_height(p)
		return p

	func put(a, p: Vector3) -> void:
		var q := ground(p)
		q.y += 0.3
		a.global_position = q
		a.velocity = Vector3.ZERO

	func now() -> float:
		return (Time.get_ticks_msec() - t0) / 1000.0

	func _dmg(t, amount: float, src, dtype: String) -> void:
		log_dmg.append([now(), t, amount, src, dtype])

	func _node_added(nd: Node) -> void:
		if nd is Projectile and watch != null:
			# src is set before add_child in Projectile.spawn
			if nd.src == watch:
				shots.append(nd)
				var e: Vector3 = watch.global_position + Vector3(0, 1.6, 0)
				if not Combat.line_of_sight(e, pl.chest()) and not Combat.line_of_sight(e, pl.global_position + Vector3(0, 1.65, 0)):
					shots_blind += 1

	func open_spot() -> void:
		var space = pl.get_world_3d().direct_space_state
		for tries in 120:
			var a := randf() * TAU
			var p: Vector3 = pl.global_position + Vector3(cos(a), 0, sin(a)) * randf_range(60.0, 220.0)
			w.terrain.force_load_around(p)
			p.y = w.ground_height(p) + 0.2
			if w.is_water(p):
				continue
			if CityPeace.inst != null and CityPeace.inst.in_peace_zone(p):
				continue
			var clear := true
			for k in 16:
				var d := Vector3(cos(k * TAU / 16.0), 0, sin(k * TAU / 16.0))
				var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 1.0, 0), p + Vector3(0, 1.0, 0) + d * 48.0, 1)
				q.exclude = [pl.get_rid()]
				if not space.intersect_ray(q).is_empty():
					clear = false
					break
			if clear and absf(w.ground_height(p + Vector3(30, 0, 0)) - w.ground_height(p)) < 2.5 and absf(w.ground_height(p - Vector3(30, 0, 0)) - w.ground_height(p)) < 2.5:
				spot = p
				return
		spot = pl.global_position

	func gear_mage(lvl: int) -> void:
		var d: CharData = pl.data
		d.level = lvl
		pl.level = lvl
		for s in ItemDB.SLOTS:
			d.inv.unequip(s)
		d.inv.items.clear()
		var st := ItemDB.create_unique("u_distortion_staff", lvl)
		d.inv.add(st)
		d.inv.equip_item(st)
		var robe := ItemDB.create("robe_mage", 1, lvl, null, false)
		d.inv.add(robe)
		d.inv.equip_item(robe)
		d.auto_learn()
		pl.refresh_gear()
		pl.hp = pl.max_hp
		pl.mana = pl.max_mana

	## Keep the measurement clean: no stray world spawns, no World Mind orders on the watched NPC.
	func purge() -> void:
		for a in Game.actors_near(spot, 75.0):
			if a == pl or a == watch or not is_instance_valid(a) or a.is_dead:
				continue
			if a is NPC and str(a.role) in ["villager", "guard", "trader"]:
				continue
			a.queue_free()
		if watch != null and is_instance_valid(watch):
			if watch.has_meta("wm_commit_until"):
				watch.remove_meta("wm_commit_until")
			watch.hunting_player = false

	func clear_area(c: Vector3, r: float) -> void:
		for a in Game.actors_near(c, r):
			if a == pl or not is_instance_valid(a) or a.is_dead:
				continue
			a.queue_free()

	func wall_between(a: Vector3, b: Vector3) -> StaticBody3D:
		var mid := (a + b) * 0.5
		var dir := (b - a)
		dir.y = 0
		dir = dir.normalized()
		var wall := StaticBody3D.new()
		wall.collision_layer = Actor.LAYER_WORLD
		var cs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = Vector3(10.0, 5.0, 0.5)
		cs.shape = bx
		wall.add_child(cs)
		w.add_child(wall)
		wall.global_position = ground(mid) + Vector3(0, 2.0, 0)
		wall.look_at(wall.global_position + dir, Vector3.UP)
		return wall

	func shooter(id: String, pos: Vector3, lvl: int):
		var n = w.spawner.spawn_enemy(id, ground(pos), lvl)
		await wait(0.3)
		return n

	func hero_hits(src) -> Array:
		var out: Array = []
		for e in log_dmg:
			if e[1] == pl and e[3] == src:
				out.append(e)
		return out

	# ---------------------------------------------------------------- run
	func _run() -> void:
		await wait(1.0)
		while Game.world == null or Game.world.player == null:
			await wait(0.2)
		w = Game.world
		pl = w.player
		await wait(2.0)
		t0 = Time.get_ticks_msec()
		if WorldMind.inst != null:
			WorldMind.inst.director_on = false
			WorldMind.inst.process_mode = Node.PROCESS_MODE_DISABLED
		Events.actor_damaged.connect(_dmg)
		get_tree().node_added.connect(_node_added)
		_table()
		open_spot()
		print("SPOT ", spot)
		pl.set_meta("duel_yield", true)
		for lvl in [6, 10, 20]:
			await _open_fight("merc_soldier", lvl, 20.0)
		await _open_fight("gang_shooter", 10, 12.0)
		await _open_fight("mercenary_rifle", 10, 25.0)
		await _detection("merc_soldier", 10)
		await _city()
		print("FP_STATS ", FirePerception.stats, " ammo=", Ammo.stats)
		print("FD_PROBE_DONE")
		get_tree().quit()

	# (a) the firearm table: rounds/s, magazine, sustained rate with reloads
	func _table() -> void:
		print("--- FIREARMS (base): id era dmg spd range mag reload pellets | burst_dps sustained_dps")
		for id in ItemDB.BASES:
			var b: Dictionary = ItemDB.BASES[id]
			if str(b.get("cat", "")) != "firearm":
				continue
			var spd := float(b.spd)
			var mag := int(b.get("mag", 1))
			var rl := float(b.get("reload", 1.5))
			var pel := int(b.get("pellets", 1))
			var burst := float(b.dmg) * spd * pel
			var cycle := mag / spd + rl
			var sus := float(b.dmg) * pel * mag / cycle
			print("FA %-16s e%d dmg=%5.1f spd=%.1f rng=%4.1f mag=%2d rl=%.1f pel=%d | burst=%6.1f sus=%6.1f" % [id, int(b.era), float(b.dmg), spd, float(b.range), mag, rl, pel, burst, sus])

	# (b)+(c)+(d)+(f): an open-field fight, the hero stands still
	func _open_fight(id: String, lvl: int, dist: float) -> void:
		clear_area(spot, 70.0)
		gear_mage(lvl)
		put(pl, spot)
		pl.statuses.erase("invuln")
		pl.set_meta("duel_yield", true)       # never dies inside the probe; lethality is counted
		await wait(0.5)
		log_dmg.clear()
		shots.clear()
		var n = await shooter(id, spot + Vector3(dist, 0, 0), lvl)
		if n == null:
			print("OPEN ", id, " spawn failed")
			return
		n.set_meta("fp_stance", "aggressive")     # the fire-discipline measurement: no warning phase
		n.face_dir(Vector3(-1, 0, 0))
		n.brain.hold(1.5)                          # he stands and looks: detection, not a walk to a chest
		watch = n
		shots_blind = 0
		var wi: Dictionary = n.weapon()
		var info := Combat.weapon_info(n)
		print("OPEN %s lvl=%d dist=%.0f weapon=%s base_dmg=%.1f interval=%.3f range=%.1f hero_hp=%.0f armor=%.1f" % [id, lvl, dist, str(wi.get("base", "")), float(info.amount), n.attack_interval(), n.weapon_range(), pl.max_hp, pl.stat("armor")])
		var start := now()
		var first_seen := -1.0
		var first_shot := -1.0
		var died_at := -1.0
		var cum := 0.0
		var heals := 0
		var mag0 := Ammo.loaded(n)
		var reloads0 := int(Ammo.stats.reloads_started)
		var max_hp: float = pl.max_hp
		while now() - start < 12.0:
			await get_tree().physics_frame
			if not is_instance_valid(n) or n.is_dead:
				break
			if Engine.get_physics_frames() % 15 == 0:
				purge()
			if first_seen < 0.0 and n.brain != null and n.brain.goal == "fight" and n.brain.target == pl:
				first_seen = now() - start
			if first_shot < 0.0 and shots.size() > 0:
				first_shot = now() - start
			if pl.hp < max_hp * 0.5:
				# keep the measurement going: count the would-be death, top the hero up
				if died_at < 0.0:
					var c := 0.0
					for e in hero_hits(n):
						c += float(e[2])
					if c >= max_hp:
						died_at = now() - start
				pl.hp = max_hp
				heals += 1
			if pl.is_dead:
				break
		var hits := hero_hits(n)
		for e in hits:
			cum += float(e[2])
		if died_at < 0.0 and cum >= max_hp:
			died_at = -2.0
		# repeated damage: hits per projectile (one bullet = at most one hit on the hero)
		var per_proj := {}
		var dup := 0
		var proj_hits := 0
		for s in shots:
			if is_instance_valid(s):
				pass
		var dur := now() - start
		var avg := cum / maxf(1.0, hits.size())
		print("OPEN %s lvl=%d: seen@%.2fs first_shot@%.2fs shots=%d (%.2f/s) hits=%d dmg=%.0f avg_hit=%.1f dps=%.1f hero_max=%.0f lethal@%s heals=%d" % [id, lvl, first_seen, first_shot, shots.size(), shots.size() / maxf(0.1, dur - maxf(0.0, first_shot)), hits.size(), cum, avg, cum / maxf(0.1, dur - maxf(0.0, first_shot)), max_hp, ("%.2fs" % died_at) if died_at >= 0.0 else ("yes(late)" if died_at == -2.0 else "no"), heals])
		print("OPEN %s lvl=%d ammo: mag_start=%d mag_now=%d reloads=%d reserve=%d unlimited=%s inv_ammo=%d" % [id, lvl, mag0, Ammo.loaded(n) if is_instance_valid(n) else -1, int(Ammo.stats.reloads_started) - reloads0, Ammo.reserve(n) if is_instance_valid(n) else -1, str(Ammo.unlimited(n)) if is_instance_valid(n) else "?", Ammo.reserve(n) if is_instance_valid(n) else -1])
		# a bullet's hits: count damage events per frame-time cluster for the hero
		var same_t := 0
		for i in range(1, hits.size()):
			if absf(float(hits[i][0]) - float(hits[i - 1][0])) < 0.001:
				same_t += 1
		print("OPEN %s lvl=%d same-instant double hits=%d (pellet weapons expected) blind_shots=%d" % [id, lvl, same_t, shots_blind])
		if is_instance_valid(n) and n.brain != null and n.brain.fp != null:
			print("OPEN %s lvl=%d fp states: %s" % [id, lvl, str(n.brain.fp.log.map(func(x): return x[1]))])
		watch = null
		if is_instance_valid(n):
			n.queue_free()
		pl.apply_status("invuln", 999999.0)
		pl.hp = pl.max_hp
		await wait(0.3)

	# (b) detection: behind a wall, behind the back, at distance
	func _detection(id: String, lvl: int) -> void:
		gear_mage(lvl)
		pl.apply_status("invuln", 999999.0)
		for case in ["open_front_15", "open_back_15", "wall_15", "wall_8", "open_front_30", "open_front_45", "terr_15", "terr_leave", "noise_back", "lost_contact"]:
			clear_area(spot, 70.0)
			put(pl, spot)
			await wait(0.3)
			var dist := 15.0
			if case.ends_with("_8"):
				dist = 8.0
			elif case.ends_with("_30"):
				dist = 30.0
			elif case.ends_with("_45"):
				dist = 45.0
			elif case == "lost_contact":
				dist = 14.0
			var npos: Vector3 = spot + Vector3(dist, 0, 0)
			var wall = null
			if case.begins_with("wall"):
				wall = wall_between(spot, npos)
			shots.clear()
			log_dmg.clear()
			var n = await shooter(id, npos, lvl)
			watch = n
			shots_blind = 0
			if not case.begins_with("terr"):
				n.set_meta("fp_stance", "aggressive")
			# face away from the hero for the "back" case, toward otherwise
			n.face_dir(Vector3(1, 0, 0) if case.contains("back") else Vector3(-1, 0, 0))
			n.brain.hold(1.0)
			var lost_wall = null
			var real_at_lost := Vector3.ZERO
			if n.brain != null:
				n.brain.think_t = 0.0
			var seen := -1.0
			var shot := -1.0
			var start := now()
			var goals := {}
			while now() - start < 8.0:
				await get_tree().physics_frame
				if not is_instance_valid(n):
					break
				if Engine.get_physics_frames() % 15 == 0:
					purge()
				var g: String = str(n.brain.goal) if n.brain != null else "-"
				goals[g] = int(goals.get(g, 0)) + 1
				if seen < 0.0 and n.brain != null and n.brain.target == pl and g == "fight":
					seen = now() - start
				if shot < 0.0 and shots.size() > 0:
					shot = now() - start
				var el := now() - start
				if case == "terr_leave" and el > 2.5 and el < 2.6:
					put(pl, spot - Vector3(30, 0, 0))          # he heeds the warning and walks away
				if case == "noise_back" and el > 1.0 and el < 1.03:
					pl.face_dir(Vector3(1, 0, 0))
					pl.combat_t = 0.0
					FirePerception.noise(pl.global_position, FirePerception.HEAR_SHOT, pl)
				if case == "lost_contact" and lost_wall == null and shot >= 0.0 and el > shot + 0.6:
					# the hero ducks behind a wall and keeps moving sideways out of sight
					lost_wall = wall_between(spot, n.global_position)
					put(pl, spot + Vector3(0, 0, 9))
					real_at_lost = pl.global_position
			var los := Combat.line_of_sight(n.chest(), pl.chest()) if is_instance_valid(n) else false
			print("DETECT %-14s los_now=%s targeted_hero@%s first_shot@%s shots=%d blind_shots=%d hero_dmg_events=%d dist_now=%.1f goals=%s" % [case, str(los), ("%.2fs" % seen) if seen >= 0.0 else "never", ("%.2fs" % shot) if shot >= 0.0 else "never", shots.size(), shots_blind, hero_hits(n).size(), n.global_position.distance_to(pl.global_position) if is_instance_valid(n) else -1.0, str(goals)])
			if is_instance_valid(n) and n.brain != null and n.brain.fp != null:
				var fp = n.brain.fp
				var k: Dictionary = fp.k_of(pl)
				print("DETECT %-14s fp=%s log=%s lkp_err=%.1f" % [case, fp.state_name(), str(fp.log.map(func(x): return x[1])), (k.lkp.distance_to(pl.global_position) if not k.is_empty() else -1.0)])
			if lost_wall != null:
				lost_wall.queue_free()
			watch = null
			if is_instance_valid(n):
				n.queue_free()
			if wall != null:
				wall.queue_free()
			await wait(0.2)

	# (e) a modern city: guards with firearms, civilians, a bandit shooter at the edge
	func _city() -> void:
		var cap: Dictionary = w.director.capital()
		if cap.is_empty():
			print("CITY none")
			return
		var cp := Vector3(cap.pos.x, 0, cap.pos.y)
		w.terrain.force_load_around(cp)
		await wait(1.0)
		put(pl, cp + Vector3(5, 0, 5))
		pl.apply_status("invuln", 999999.0)
		await wait(4.0)
		var c_own: Dictionary = cap.duplicate()
		c_own.owner = w.factions.settlement_owner(cap.id)
		var guards: Array = []
		var folk: Array = []
		for i in 4:
			var g = w.spawner.spawn_villager(c_own, ground(cp + Vector3(randf_range(-12, 12), 0, randf_range(-12, 12))), "guard")
			guards.append(g)
		for i in 6:
			folk.append(w.spawner.spawn_villager(c_own, ground(cp + Vector3(randf_range(-12, 12), 0, randf_range(-12, 12))), "villager"))
		await wait(0.5)
		var hostile_g := 0
		for g in guards:
			if Game.is_enemy(g, pl):
				hostile_g += 1
			print("CITY guard %s weapon=%s team=%s faction=%s enemy_to_hero=%s rep=%.1f" % [g.display_name, str(g.weapon().get("base", "")), g.team, g.faction_id, str(Game.is_enemy(g, pl)), w.factions.rep(g.faction_id) if g.faction_id != "" else 0.0])
		log_dmg.clear()
		await wait(10.0)
		var g_on_hero := 0
		for g in guards:
			if is_instance_valid(g) and g.brain != null and g.brain.target == pl:
				g_on_hero += 1
		var hero_hit := 0
		for e in log_dmg:
			if e[1] == pl:
				hero_hit += 1
		print("CITY idle 10s: guards_hostile=%d guards_targeting_hero=%d hero_damage_events=%d" % [hostile_g, g_on_hero, hero_hit])
		# a bandit gunman walks in and fires at the hero: do stray rounds hit civilians,
		# and do the guards then turn on the HERO (wrong) or on the gunman (right)?
		var b = await shooter("gang_shooter", cp + Vector3(5, 0, 5) + Vector3(14, 0, 0), maxi(1, pl.level))
		watch = b
		log_dmg.clear()
		await wait(12.0)
		var civ_hits := 0
		var guard_vs_hero := 0
		var guard_vs_bandit := 0
		var guard_hits := 0
		for e in log_dmg:
			if e[3] == b and e[1] != pl:
				if e[1] is NPC and str(e[1].role) in ["villager", "trader", "healer"]:
					civ_hits += 1
				else:
					guard_hits += 1
		for g in guards:
			if is_instance_valid(g) and g.brain != null:
				if g.brain.target == pl:
					guard_vs_hero += 1
				elif g.brain.target == b:
					guard_vs_bandit += 1
		var folk_hostile := 0
		for f in folk:
			if is_instance_valid(f) and Game.is_enemy(f, pl):
				folk_hostile += 1
		print("CITY gunman 12s: shots=%d hits_on_civilians=%d hits_on_armed=%d guards_vs_hero=%d guards_vs_gunman=%d folk_hostile_to_hero=%d gunman_alive=%s" % [shots.size(), civ_hits, guard_hits, guard_vs_hero, guard_vs_bandit, folk_hostile, str(is_instance_valid(b) and not b.is_dead)])
		watch = null
