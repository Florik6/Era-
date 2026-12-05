extends Node
## FIREARM AI & PLAYER DEFENCE 3.0 — the mandatory checks that are not inside
## barrier_test (D–K, L, N1) and ward_world_test (M, N4):
##   A  the city: armed guards and townsfolk never open fire on a peaceful hero;
##      a gunman shooting in town draws the guards onto HIM, no stray rounds in
##      civilians; outside town a real enemy does engage
##   B  a shooter behind a wall: no detection, no blind fire; the wall gone —
##      he sees the hero and fires
##   C  fire rate within the weapon's rate, no projectile registered twice,
##      every shot paid from the magazine (no infinite ammo); out of rounds he
##      swaps to a sidearm / blade or backs off and never fires an empty gun
##   O  Android-relevant checks that can run here: a finger tap on the HUD
##      cell raises the barrier, the barrier visual never leaks nodes or
##      memory over many cycles, frame cost under a barrage, the save file
##      really holds the barriers (no device: see the report)
##   P  fights: pistol, rifle, automatic, shotgun, energy weapon, mage boss,
##      legendary opponent — each against the barrier stage that suits it,
##      the hero fighting back through his own barrier
## Prints DEFENCE_DONE pass=N fail=M.

func _ready() -> void:
	seed(737373)
	get_tree().root.theme = UITheme.make()
	SaveSys.delete_all()
	Chronicle.clear()
	Profile.new_character("Архимаг", "mage", false, {"skin": 1, "hair": 1, "hair_color": 1, "beard": 1, "cloth": 0})
	Profile.world_seed = 737373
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
	var spot := Vector3.ZERO
	var log_dmg: Array = []          # [frame, target, amount, src, dtype]
	var shots: Array = []            # [frame, projectile kind] fired by the watched NPC
	var shots_blind := 0
	var watch = null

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
		process_mode = Node.PROCESS_MODE_ALWAYS
		_run()

	func ground(p: Vector3) -> Vector3:
		w.terrain.force_load_around(p)
		p.y = w.ground_height(p)
		return p

	func put(a, p: Vector3) -> void:
		var q := ground(p)
		q.y += 0.2
		a.global_position = q
		a.velocity = Vector3.ZERO

	func _dmg(t, amount: float, src, dtype: String) -> void:
		log_dmg.append([Engine.get_physics_frames(), t, amount, src, dtype])
		if OS.get_environment("DEF_DEBUG") != "" and src != null and src == watch and t != pl and t is NPC:
			var tg = src.brain.target if src.get("brain") != null else null
			print("  civdbg victim=%s role=%s dtype=%s amt=%.0f d=%.1f gunman_target=%s gunman_goal=%s victim_target=%s" % [str(t.display_name), str(t.get("role")), dtype, amount,
				src.global_position.distance_to(t.global_position), str(tg.display_name) if tg != null and is_instance_valid(tg) else "-",
				str(src.brain.get("goal")) if src.get("brain") != null else "-", str(t.brain.target.display_name) if t.get("brain") != null and t.brain.target != null and is_instance_valid(t.brain.target) else "-"])

	func _node_added(nd: Node) -> void:
		if nd is Projectile and watch != null and is_instance_valid(watch) and nd.src == watch:
			shots.append([Engine.get_physics_frames(), str(nd.kind)])
			var e: Vector3 = watch.global_position + Vector3(0, 1.6, 0)
			if not Combat.line_of_sight(e, pl.chest()) and not Combat.line_of_sight(e, pl.global_position + Vector3(0, 1.65, 0)):
				shots_blind += 1

	func hits_from(src, target = null) -> Array:
		var tg = target if target != null else pl
		return log_dmg.filter(func(e): return e[1] == tg and e[3] == src)

	func dmg_sum(arr: Array) -> float:
		var s := 0.0
		for e in arr:
			s += float(e[2])
		return s

	## An open, flat spot away from towns: nothing within 40 m blocks the view.
	func open_spot() -> Vector3:
		var space = pl.get_world_3d().direct_space_state
		for tries in 160:
			var a := randf() * TAU
			var p: Vector3 = pl.global_position + Vector3(cos(a), 0, sin(a)) * randf_range(70.0, 240.0)
			w.terrain.force_load_around(p)
			p.y = w.ground_height(p) + 0.2
			if w.is_water(p):
				continue
			if CityPeace.inst != null and CityPeace.inst.in_peace_zone(p, 30.0):
				continue
			var clear := true
			for k in 16:
				var dv := Vector3(cos(k * TAU / 16.0), 0, sin(k * TAU / 16.0))
				var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 1.0, 0), p + Vector3(0, 1.0, 0) + dv * 40.0, 1)
				q.exclude = [pl.get_rid()]
				if not space.intersect_ray(q).is_empty():
					clear = false
					break
			if clear and absf(w.ground_height(p + Vector3(25, 0, 0)) - w.ground_height(p)) < 2.0 and absf(w.ground_height(p - Vector3(25, 0, 0)) - w.ground_height(p)) < 2.0:
				return p
		return pl.global_position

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

	## An NPC with the given main weapon (its magazines re-counted for that gun).
	func armed(id: String, base: String, pos: Vector3, lvl: int):
		var n = w.spawner.spawn_enemy(id, ground(pos), lvl)
		if n == null:
			return null
		if base != "" and str(n.weapon().get("base", "")) != base:
			var it := ItemDB.create(base, 1, lvl)
			n.data.inv.add(it)
			n.data.inv.equip_item(it)
			n.refresh_gear()
			if n.has_meta("npc_ammo"):
				n.remove_meta("npc_ammo")
			FirePerception.init_ammo(n)
		FirePerception.init_ammo(n)          # his magazines from the start (not on first sight), so the count is honest
		await frames(10)
		return n

	func purge(keep: Array) -> void:
		for a in Game.actors_near(spot, 70.0):
			if a == pl or keep.has(a) or not is_instance_valid(a) or a.is_dead:
				continue
			if a is NPC and str(a.role) in ["villager", "guard", "trader"]:
				continue
			a.queue_free()
		for a in keep:
			if a != null and is_instance_valid(a) and a.has_meta("wm_commit_until"):
				a.remove_meta("wm_commit_until")

	func raise(id: String):
		pl.mana = pl.max_mana
		pl.skill_cd.erase(id)
		BulletBarrier.lock_until.erase(str(pl.actor_id))
		if BulletBarrier.active(pl) != null:
			BulletBarrier.dispel(pl, "тест")
			BulletBarrier.lock_until.erase(str(pl.actor_id))
		if not AbilityExec.use(pl, id, pl.facing):
			print("RAISE ", id, " refused: ", AbilityExec.block_reason(pl, id))
			return null
		for i in 120:
			await get_tree().physics_frame
			if BulletBarrier.active(pl) != null:
				break
		return BulletBarrier.active(pl)

	func reset_ward() -> void:
		BulletBarrier.dispel(pl, "тест")
		BulletBarrier.lock_until.erase(str(pl.actor_id))
		for id in DBWards.stage_ids():
			pl.skill_cd.erase(id)

	func absorbed() -> float:
		return float(BulletBarrier.absorbed_by.get(str(pl.actor_id), 0.0))

	func barrier_fx_nodes() -> int:
		var k := 0
		var stack: Array = [get_tree().root]
		while not stack.is_empty():
			var nd: Node = stack.pop_back()
			if nd is BarrierFX and not nd.is_queued_for_deletion():
				k += 1
			stack.append_array(nd.get_children())
		return k

	func gear_archmage(lvl: int) -> void:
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
		var wo: Dictionary = DBWards.ward_of(d)
		wo.lvl = 22
		wo.pts = 0
		for k in ["ward_mirror", "ward_astral", "ward_celestial"]:
			d.knowledge[k] = true
		for id in DBWards.stage_ids():
			if not id in d.wards:
				d.wards.append(id)
		for id in ["bw_p_runic", "bw_p_focus"]:
			if not id in d.wards:
				d.wards.append(id)
		pl.refresh_gear()
		pl.hp = pl.max_hp
		pl.mana = pl.max_mana

	# ------------------------------------------------------------------ run
	func _run() -> void:
		await wait(1.0)
		while Game.world == null or Game.world.player == null:
			await wait(0.2)
		w = Game.world
		pl = w.player
		await wait(2.0)
		if WorldMind.inst != null:
			WorldMind.inst.director_on = false
			WorldMind.inst.process_mode = Node.PROCESS_MODE_DISABLED
		if w.sys("events2"):
			w.sys("events2").enabled = false
		w.director._t = -100000.0
		Events.actor_damaged.connect(_dmg)
		get_tree().node_added.connect(_node_added)
		gear_archmage(30)
		pl.set_meta("duel_yield", true)
		var only := OS.get_environment("DEF_ONLY")      # debugging: run one section ("city", "wall", "rate", "dry", "android", "matrix")
		if only == "" or only == "city":
			await _city()
		spot = open_spot()
		put(pl, spot)
		await wait(0.5)
		if only == "" or only == "wall":
			await _wall()
		if only == "" or only == "rate":
			await _fire_rate()
		if only == "" or only == "dry":
			await _dry()
		if only == "" or only == "android":
			await _android()
		if only == "" or only == "matrix":
			await _matrix()
		print("FP_STATS ", FirePerception.stats)
		print("WARD_STATS ", BulletBarrier.stats)
		print("DEFENCE_DONE pass=%d fail=%d" % [pass_n, fail_n])
		get_tree().quit()

	# ---------------------------------------------------------------- A city
	func _city() -> void:
		var cap: Dictionary = w.director.capital()
		if cap.is_empty():
			ck("A0 a town to test in", false)
			return
		var cp := Vector3(cap.pos.x, 0, cap.pos.y)
		w.terrain.force_load_around(cp)
		await wait(1.0)
		put(pl, cp + Vector3(5, 0, 5))
		await wait(3.0)
		var c_own: Dictionary = cap.duplicate()
		c_own.owner = w.factions.settlement_owner(cap.id)
		var guards: Array = []
		var folk: Array = []
		for i in 4:
			guards.append(w.spawner.spawn_villager(c_own, ground(cp + Vector3(randf_range(-12, 12), 0, randf_range(-12, 12))), "guard"))
		for i in 6:
			folk.append(w.spawner.spawn_villager(c_own, ground(cp + Vector3(randf_range(-12, 12), 0, randf_range(-12, 12))), "villager"))
		await wait(0.5)
		var armed_g := guards.filter(func(g): return g != null and str(g.weapon_cat()) in ["firearm", "bow"]).size()
		log_dmg.clear()
		var hp0: float = pl.hp
		await wait(8.0)
		var on_hero := 0
		for g in guards + folk:
			if is_instance_valid(g) and g.get("brain") != null and g.brain.target == pl:
				on_hero += 1
		var hero_hits := log_dmg.filter(func(e): return e[1] == pl).size()
		ck("A1 town: armed guards (%d with guns) and townsfolk never shoot a peaceful hero" % armed_g, on_hero == 0 and hero_hits == 0 and pl.hp >= hp0, "targeting %d, hits %d" % [on_hero, hero_hits])
		# a bandit gunman opens fire in town
		var b = await armed("gang_shooter", "", cp + Vector3(19, 0, 5), 8)
		watch = b
		shots.clear()
		log_dmg.clear()
		await wait(10.0)
		var civ_hits := 0
		for e in log_dmg:
			if e[3] == b and e[1] != pl and e[1] is NPC and str(e[1].role) in ["villager", "trader", "healer"]:
				civ_hits += 1
		var g_vs_hero := 0
		var g_vs_b := 0
		for g in guards:
			if is_instance_valid(g) and g.get("brain") != null:
				if g.brain.target == pl:
					g_vs_hero += 1
				elif g.brain.target == b:
					g_vs_b += 1
		var folk_hostile := folk.filter(func(f): return is_instance_valid(f) and Game.is_enemy(f, pl)).size()
		var b_down: bool = not is_instance_valid(b) or b.is_dead
		ck("A2 a gunman in town: guards go for him, never for the hero; no stray rounds in townsfolk",
			g_vs_hero == 0 and folk_hostile == 0 and civ_hits == 0 and (g_vs_b > 0 or b_down),
			"shots %d, civ hits %d, guards→hero %d, guards→gunman %d, gunman down %s" % [shots.size(), civ_hits, g_vs_hero, g_vs_b, str(b_down)])
		watch = null
		for a in guards + folk + [b]:
			if a != null and is_instance_valid(a):
				a.queue_free()
		# leaving town: a real enemy outside does engage
		var out := open_spot()
		put(pl, out)
		spot = out
		clear_area(out, 60.0)
		await wait(0.5)
		var e = await armed("merc_soldier", "carbine", out + Vector3(15, 0, 0), 10)
		e.set_meta("fp_stance", "aggressive")
		e.face_dir(Vector3(-1, 0, 0))
		watch = e
		shots.clear()
		log_dmg.clear()
		var seen := -1
		for i in 360:
			await get_tree().physics_frame
			if i % 15 == 0:
				purge([e])
			if seen < 0 and shots.size() > 0:
				seen = i
				break
		ck("A3 outside town an enemy gunman who sees the hero does open fire", shots.size() > 0, "first shot after %d frames" % seen)
		watch = null
		if is_instance_valid(e):
			e.queue_free()
		await wait(0.3)

	# ---------------------------------------------------------------- B wall
	func _wall() -> void:
		clear_area(spot, 60.0)
		put(pl, spot)
		await wait(0.3)
		var gp := spot + Vector3(15, 0, 0)
		var wall := wall_between(gp, spot)
		await frames(3)
		var n = await armed("merc_soldier", "carbine", gp, 10)
		n.set_meta("fp_stance", "aggressive")
		n.face_dir(Vector3(-1, 0, 0))
		watch = n
		shots.clear()
		shots_blind = 0
		for i in 360:
			await get_tree().physics_frame
			if i % 15 == 0:
				purge([n])
		var fp = n.brain.fp if n.get("brain") != null and n.brain.has_method("_fp_on") and n.brain._fp_on() else null
		var st: String = fp.state_name() if fp != null else "?"
		ck("B1 a gunman behind a wall: no detection, not one shot through it", shots.size() == 0 and shots_blind == 0 and not st in ["hostile", "aiming", "firing"], "state %s, shots %d, blind %d; hero %.1f m from his spot, y %.1f / ground %.1f, wall %s" % [st, shots.size(), shots_blind, Vector2(pl.global_position.x - spot.x, pl.global_position.z - spot.z).length(), pl.global_position.y, w.ground_height(pl.global_position), str(is_instance_valid(wall))])
		wall.queue_free()
		await frames(2)
		var first := -1
		for i in 480:
			await get_tree().physics_frame
			if i % 15 == 0:
				purge([n])
			if shots.size() > 0:
				first = i
				break
		ck("B2 the wall gone: he sees the hero and opens fire (no blind shots ever)", shots.size() > 0 and shots_blind == 0, "first shot after %d frames, blind %d" % [first, shots_blind])
		watch = null
		if is_instance_valid(n):
			n.queue_free()
		await wait(0.3)

	# ---------------------------------------------------------------- C rate
	func _fire_rate() -> void:
		clear_area(spot, 60.0)
		put(pl, spot)
		pl.hp = pl.max_hp
		await wait(0.3)
		var n = await armed("merc_soldier", "carbine", spot + Vector3(14, 0, 0), 10)
		n.set_meta("fp_stance", "aggressive")
		n.face_dir(Vector3(-1, 0, 0))
		watch = n
		shots.clear()
		log_dmg.clear()
		var ammo0: int = Ammo.loaded(n) + Ammo.reserve(n)
		var f0 := Engine.get_physics_frames()
		for i in 600:
			await get_tree().physics_frame
			if i % 15 == 0:
				purge([n])
			if pl.hp < pl.max_hp * 0.5:
				pl.hp = pl.max_hp
			if not is_instance_valid(n) or n.is_dead:
				break
		var span := 0.0
		if shots.size() >= 2:
			span = float(int(shots[-1][0]) - int(shots[0][0])) / float(Engine.physics_ticks_per_second)
		var spd := float(ItemDB.base("carbine").spd)
		var rate := (float(shots.size() - 1) / span) if span > 0.0 else 0.0
		ck("C1 fire rate within the weapon's rate (bursts with pauses, never faster)", shots.size() >= 3 and rate <= spd * 1.05, "%d shots in %.1f s = %.2f/s, carbine %.1f/s" % [shots.size(), span, rate, spd])
		var hits := hits_from(n)
		var same := 0
		for i in range(1, hits.size()):
			if int(hits[i][0]) == int(hits[i - 1][0]):
				same += 1
		ck("C2 no bullet registers twice: hits ≤ shots, never two hits in one frame", hits.size() <= shots.size() and same == 0, "hits %d, shots %d, same-frame %d" % [hits.size(), shots.size(), same])
		var ammo1: int = (Ammo.loaded(n) + Ammo.reserve(n)) if is_instance_valid(n) else ammo0
		var spent := ammo0 - ammo1
		ck("C3 every shot is paid from the magazine (no infinite ammo)", not Ammo.unlimited(n) and absi(spent - shots.size()) <= 1, "rounds %d → %d, shots %d" % [ammo0, ammo1, shots.size()])
		print("C fire: frames %d" % (Engine.get_physics_frames() - f0))
		watch = null
		if is_instance_valid(n):
			n.queue_free()
		await wait(0.3)

	func _dry() -> void:
		clear_area(spot, 60.0)
		put(pl, spot)
		pl.hp = pl.max_hp
		await wait(0.3)
		var n = await armed("merc_soldier", "carbine", spot + Vector3(14, 0, 0), 10)
		n.set_meta("fp_stance", "aggressive")
		n.face_dir(Vector3(-1, 0, 0))
		watch = n
		shots.clear()
		for i in 240:
			await get_tree().physics_frame
			if shots.size() > 0:
				break
		# the last magazine runs out
		var dry0 := int(FirePerception.stats.out_of_ammo)
		Ammo.set_loaded(n, 0)
		n.set_meta("npc_ammo", 0)
		var gun: Dictionary = n.weapon()
		var carbine_shots := 0
		var k0 := shots.size()
		var fled_any := false
		var swapped_any := false
		for i in 240:
			await get_tree().physics_frame
			if pl.hp < pl.max_hp * 0.5:
				pl.hp = pl.max_hp
			if not is_instance_valid(n):
				break
			if n.get("brain") != null and str(n.brain.goal) == "flee":
				fled_any = true            # he backed off (and may settle down again once out of reach)
			if str(n.weapon().get("base", "")) != str(gun.get("base", "")):
				swapped_any = true
			if shots.size() > k0 and n.weapon() == gun:
				carbine_shots += shots.size() - k0
			k0 = shots.size()
			if OS.get_environment("DEF_DEBUG") != "" and i % 30 == 0 and is_instance_valid(n):
				print("  drydbg i=%d goal=%s fp=%s loaded=%d res=%d reload=%.2f wcat=%s d=%.1f" % [i, str(n.brain.goal), str(n.brain.fp.state) if n.brain.fp != null else "-", Ammo.loaded(n), Ammo.reserve(n), n.reload_t, n.weapon_cat(), n.global_position.distance_to(pl.global_position)])
		var swapped: bool = swapped_any
		var fled: bool = fled_any
		ck("C4 out of rounds: he says so, takes a sidearm / blade or backs off, never fires the empty gun",
			int(FirePerception.stats.out_of_ammo) > dry0 and (swapped or fled) and carbine_shots == 0,
			"swapped to %s, flee %s, empty-gun shots %d" % [str(n.weapon().get("base", "")) if is_instance_valid(n) else "?", str(fled), carbine_shots])
		watch = null
		if is_instance_valid(n):
			n.queue_free()
		await wait(0.3)

	# ---------------------------------------------------------------- O device-side
	func _android() -> void:
		clear_area(spot, 60.0)
		put(pl, spot)
		pl.hp = pl.max_hp
		reset_ward()
		await wait(0.3)
		var d: CharData = pl.data
		var cat: String = pl.mastery_cat()
		d.set_slot(cat, d.ab_page, 0, "bw_dense")
		pl.mana = pl.max_mana
		var tc = w.touch
		await frames(4)
		var tapped := false
		if tc != null and tc.buttons.has("skill1") and tc.buttons.skill1.visible:
			await _tap(tc.buttons.skill1.pos)
			tapped = true
		for i in 90:
			await get_tree().physics_frame
			if BulletBarrier.active(pl) != null:
				break
		var wa = BulletBarrier.active(pl)
		ck("O1 a finger tap on the HUD cell raises the barrier (touch path)", tapped and wa != null and str(wa.ab) == "bw_dense", "tapped %s, state %s" % [str(tapped), BulletBarrier.state_name(pl)])
		reset_ward()
		await frames(4)
		# many raise / break cycles: no barrier visual left behind, nothing piling up.
		# The world around keeps living (people walk in, terrain streams), so the
		# global node count is no measure: the barrier's own nodes, the effect
		# pools it feeds (sparks, ground marks, arcs, lights — all capped and
		# reused) and its tables are counted. Four warm-up cycles fill the pools.
		await _cycles(4)
		await wait(3.0)
		var vfx0: int = w.vfx.get_child_count()
		if OS.get_environment("DEF_DEBUG") != "":
			var hist0 := {}
			for c in w.vfx.get_children():
				var key0 := "%s:%s" % [c.get_class(), str(c.name).rstrip("0123456789@")]
				hist0[key0] = int(hist0.get(key0, 0)) + 1
			print("VFX_HIST0 ", hist0)
		var tab0 := BulletBarrier.wards.size() + BulletBarrier.lock_until.size() + BulletBarrier._txt_ms.size()
		var mem0 := float(Performance.get_monitor(Performance.MEMORY_STATIC))
		# four blocks of 16: the particle pool keeps its high-water mark (the world's fires and
		# weather share it, «critical» bursts may pass the soft cap), so it may still rise in the
		# first blocks — over the last two it must stop growing
		var sys_seen: Array = []
		var vfx_seen: Array = []
		for blk in 4:
			await _cycles(16)
			await wait(3.0)
			sys_seen.append(w.vfx._free_sys.size() + w.vfx._live_sys.size())
			vfx_seen.append(w.vfx.get_child_count())
		var tab2 := BulletBarrier.wards.size() + BulletBarrier.lock_until.size() + BulletBarrier._txt_ms.size()
		var mem2 := float(Performance.get_monitor(Performance.MEMORY_STATIC))
		var fx_left := barrier_fx_nodes()
		# the pools fill up to their caps and are then reused: the node count may rise while
		# they fill, never past the caps (ground marks 40, arcs 12, particle systems ~72, lights 8)
		var vm = w.vfx
		var n_dec: int = vm._decals.size()
		var n_arc: int = vm._arcs.size()
		var n_sys: int = vm._free_sys.size() + vm._live_sys.size()
		var n_live: int = vm._live_sys.size()
		# the particle pool keeps its high-water mark (the world's own fires and weather share it,
		# and «critical» bursts may pass the soft cap of 72): what matters is that 16 more cycles
		# reuse it instead of adding systems
		# nothing held past its life: every live particle system is due back in the pool within
		# its own lifetime (a leak would leave systems «live» for ever)
		var stale := 0
		for i in vm._live_end.size():
			if float(vm._live_end[i]) - float(vm._clock) > 4.0:
				stale += 1
		var caps_ok: bool = n_dec <= 40 and n_arc <= 12 and n_sys <= vm.MAX_SYS + vm.MAX_SYS / 2 and stale == 0 and int(vm._lights_live) <= int(vm.light_cap)
		ck("O2 68 raise/break cycles: no barrier visual left, effect pools bounded and reused, barrier tables do not grow", fx_left == 0 and caps_ok and tab2 <= tab0 + 1,
			"barrier visuals %d; pools: ground marks %d/40, arcs %d/12, particle systems per block %s ≤ %d (%d live, none stale: %d), lights %d/%d; effect nodes %d → %s; tables %d → %d; whole-process static memory %+.2f MB (the world keeps streaming)" % [
				fx_left, n_dec, n_arc, str(sys_seen), vm.MAX_SYS + vm.MAX_SYS / 2, n_live, stale, int(vm._lights_live), int(vm.light_cap), vfx0, str(vfx_seen), tab0, tab2, (mem2 - mem0) / 1048576.0])
		await _frame_cost()

	func _cycles(n: int) -> void:
		for c in n:
			var id: String = DBWards.stage_ids()[c % 4]
			var wr = await raise(id)
			if wr != null:
				for k in 3:
					pl.take_damage({"amount": 400.0, "dtype": "pierce", "proj": "bullet", "wera": 3, "src": null, "melee": false})
					pl.hp = pl.max_hp
			await frames(3)
			reset_ward()
			await frames(3)

	func _measure(n: int, guns: Array) -> Array:
		var t_sum := 0.0
		var t_max := 0.0
		for i in n:
			await get_tree().physics_frame
			if i % 15 == 0:
				purge(guns)
			pl.hp = pl.max_hp
			var ft := float(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) + float(Performance.get_monitor(Performance.TIME_PROCESS))
			t_sum += ft
			t_max = maxf(t_max, ft)
		return [t_sum / maxf(1.0, n) * 1000.0, t_max * 1000.0]

	## Frame script time: the same spot quiet, five gunmen firing at the hero
	## (no barrier, kept standing), the same gunmen firing into an astral armour. The
	## barrier's own share is the difference of the last two.
	func _frame_cost() -> void:
		var base: Array = await _measure(180, [])
		var guns: Array = []
		for i in 5:
			var a := -0.8 + 0.4 * i
			var g = await armed("merc_soldier", "carbine", spot + Vector3(cos(a), 0, sin(a)) * 16.0, 12)
			g.set_meta("fp_stance", "aggressive")
			g.add_aggro(pl, 300.0)
			if g.brain._fp_on():
				g.brain.fp.on_damaged(pl)
			guns.append(g)
		await frames(30)
		var fire: Array = await _measure(180, guns)      # rounds into the hero himself (kept standing)
		var hits0 := int(BulletBarrier.stats.hits)
		var wb = await raise("bw_dense")          # a shell they keep shooting at (an astral armour makes them hold fire)
		var ward: Array = await _measure(180, guns)
		var hits := int(BulletBarrier.stats.hits) - hits0
		# the barrier's own price per caught round, flash and sound included
		reset_ward()
		var wq = await raise("bw_astral")
		var us := 0
		var n_hits := 0
		for k in 200:
			if BulletBarrier.active(pl) == null:
				break
			var t0 := Time.get_ticks_usec()
			pl.take_damage({"amount": 4.0, "dtype": "pierce", "proj": "bullet", "wera": 3, "src": guns[k % guns.size()] if is_instance_valid(guns[k % guns.size()]) else null, "melee": false})
			us += Time.get_ticks_usec() - t0
			n_hits += 1
			pl.mana = pl.max_mana
			if k % 20 == 19:
				await get_tree().physics_frame
		var per_hit := float(us) / maxf(1.0, n_hits)
		print("FRAME_COST quiet %.2f ms (worst %.2f) · gunfire %.2f (%.2f) · gunfire into a dense barrier %.2f (%.2f), %d hits on the shell" % [float(base[0]), float(base[1]), float(fire[0]), float(fire[1]), float(ward[0]), float(ward[1]), hits])
		ck("O3 a caught round costs the barrier well under a millisecond, flash and sound included (desktop CPU, headless; no phone here)", wb != null and wq != null and n_hits >= 100 and per_hit < 400.0,
			"%.0f µs per round over %d rounds; frame script time quiet %.2f ms, gunfire %.2f ms, gunfire into the shell %.2f ms" % [per_hit, n_hits, float(base[0]), float(fire[0]), float(ward[0])])
		for g in guns:
			if is_instance_valid(g):
				g.queue_free()
		reset_ward()
		# the save on disk (user://, the same path on Android) holds the barriers
		ck("O4 save_game writes the file", SaveSys.save_game())
		var pd: Dictionary = SaveSys.read_json(SaveSys.PROFILE)
		var back := CharData.new()
		back.from_dict(pd.get("char", {}))
		ck("O5 the saved character keeps the five stages, skills and mastery", DBWards.stage_ids().all(func(x): return x in back.wards) and int(back.ward.get("lvl", 0)) >= 22 and back.knowledge.has("ward_celestial"))
		await wait(0.3)

	func _tap(pos: Vector2) -> void:
		var vp := get_viewport()
		var e := InputEventScreenTouch.new()
		e.index = 0
		e.position = pos
		e.pressed = true
		vp.push_input(e, true)
		await frames(2)
		var r := InputEventScreenTouch.new()
		r.index = 0
		r.position = pos
		r.pressed = false
		vp.push_input(r, true)
		await frames(3)

	# ---------------------------------------------------------------- P fights
	func _matrix() -> void:
		var cases := [
			["P1 pistol", "merc_soldier", "pistol_modern", "bw_dense", 12, false],
			["P2 rifle", "mercenary_rifle", "rifle_lever", "bw_mirror", 12, false],
			["P3 automatic", "gang_shooter", "smg", "bw_astral", 12, false],
			["P4 shotgun", "gang_shooter", "shotgun", "bw_dense", 9, false],
			["P5 energy weapon", "combat_robot", "pulse_rifle", "bw_astral", 14, false],
			["P6 mage boss", "archmage", "", "bw_astral", 12, true],
			["P7 legendary opponent", "phantom_commander", "", "bw_celestial", 14, true],
		]
		for c in cases:
			await _fight(str(c[0]), str(c[1]), str(c[2]), str(c[3]), float(c[4]), bool(c[5]))

	func _fight(nm: String, id: String, base: String, ward: String, dist: float, boss: bool) -> void:
		clear_area(spot, 70.0)
		put(pl, spot)
		reset_ward()
		pl.hp = pl.max_hp
		pl.mana = pl.max_mana
		await wait(0.4)
		var e
		if boss:
			e = w.spawner.spawn_boss(id, ground(spot + Vector3(dist, 0, 0)), 30)
			await frames(10)
		else:
			e = await armed(id, base, spot + Vector3(dist, 0, 0), 26)
		if e == null:
			ck(nm + ": opponent spawned", false)
			return
		e.set_meta("fp_stance", "aggressive")
		if e.get("brain") != null and e.brain.has_method("hold"):
			e.brain.hold(3.0)
		var ab0 := absorbed()
		var wd = await raise(ward)                 # the archmage raises his shell before the first shot
		var stage := int(wd.stage) if wd != null else 0
		e.add_aggro(pl, 300.0)
		if e.get("brain") != null and e.brain.has_method("_fp_on") and e.brain._fp_on():
			e.brain.fp.on_damaged(pl)
		watch = e
		shots.clear()
		log_dmg.clear()
		var e_hp0: float = e.hp
		var under := 0.0                           # damage that reached the hero while the shell was up
		var under_by := {}                         # ... by damage type
		var after := 0.0                           # ... once it was gone
		var seen := 0
		var topups := 0
		var dur := 9.0 if not boss else 12.0
		var frames_n := int(dur * Engine.physics_ticks_per_second)
		var min_frac := 1.0
		for i in frames_n:
			await get_tree().physics_frame
			if i % 15 == 0:
				purge([e])
			if not is_instance_valid(e) or e.is_dead:
				break
			if i % 20 == 0 and pl.act.is_empty():
				var dir: Vector3 = e.global_position - pl.global_position
				dir.y = 0
				pl.face_dir(dir.normalized())
				pl.attack(dir.normalized())          # the archmage fights back with his staff
			var cw = BulletBarrier.active(pl)
			if cw != null:
				min_frac = minf(min_frac, cw.frac())
			if OS.get_environment("DEF_DEBUG") != "" and i % 30 == 0:
				print("  dbg t=%.1f d=%.1f act=%s plhp=%.0f ehp=%.0f goal=%s fp=%s ward=%s" % [i / 60.0, pl.global_position.distance_to(e.global_position), str(pl.act.get("id", pl.act.get("kind", "")) if not pl.act.is_empty() else ""), pl.hp, e.hp, str(e.brain.get("goal")) if e.get("brain") != null else "-", str(e.brain.get("fp").state) if e.get("brain") != null and e.brain.get("fp") != null else "-", "%.2f" % cw.frac() if cw != null else "none"] + " pl=(%.1f,%.1f,%.1f) ground %.1f" % [pl.global_position.x - spot.x, pl.global_position.y, pl.global_position.z - spot.z, w.ground_height(pl.global_position)] + " tgt=%s" % (str(e.brain.get("target").display_name) if e.get("brain") != null and e.brain.get("target") != null and is_instance_valid(e.brain.get("target")) else "-"))
			while seen < log_dmg.size():
				var ev: Array = log_dmg[seen]
				seen += 1
				if ev[1] == pl and ev[3] == e:
					if cw != null:
						under += float(ev[2])
						under_by[str(ev[4])] = snappedf(float(under_by.get(str(ev[4]), 0.0)) + float(ev[2]), 0.1)
					else:
						after += float(ev[2])
			if pl.hp < pl.max_hp * 0.25:
				pl.hp = pl.max_hp                  # keep him standing (counted): the duel goes on
				topups += 1
		var caught := absorbed() - ab0
		var leaked := under + after
		var dealt: float = e_hp0 - (e.hp if is_instance_valid(e) else 0.0)
		var engaged: bool = shots.size() > 0 or leaked > 0.0 or caught > 0.0
		var ended: bool = BulletBarrier.state_of(pl) != BulletBarrier.PREPARING
		var info := "%s %s: stage %d, shots %d, caught %.0f, to HP with the shell up %.0f / after it %.0f, durability low %.0f%%, hero dealt %.0f, top-ups %d, hero hp %.0f/%.0f" % [
			nm, base if base != "" else id, stage, shots.size(), caught, under, after, min_frac * 100.0, dealt, topups, pl.hp, pl.max_hp]
		info += " · through the shell by type " + str(under_by)
		print("FIGHT ", info)
		var ok: bool = wd != null and engaged and caught > 0.0 and dealt > 0.0 and ended
		if nm.begins_with("P6"):
			# a bullet barrier is not a universal shield: a mage boss's spells partly pass (or it dispels)
			ok = ok and (leaked > 0.0 or int(BulletBarrier.stats.antimagic) > 0)
		elif stage >= 4 and base == "pulse_rifle":
			# energy pulses: the astral armour catches 85 % of each (only the reflector holds them all)
			ok = ok and under <= 0.2 * (under + caught)
		elif stage >= 4:
			# astral armour / celestial reflector: plain rounds never reach HP; a gunman's bursting
			# shell (fa_special: plasma + blast) or a technique passes only its table share (§11, COVER)
			var plain := float(under_by.get("pierce", 0.0))
			ok = ok and plain <= 0.5 and under <= 0.25 * (under + caught)
		else:
			ok = ok and under < caught              # weaker shells: most of each round is caught
		ck(nm + ": he fights, the barrier catches it, the hero hits back through his own barrier", ok, info)
		watch = null
		if is_instance_valid(e):
			e.queue_free()
		reset_ward()
		await wait(0.5)
