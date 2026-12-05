extends Node
## «АРХИМАГ ПРОТИВ ВООРУЖЁННОГО ОТРЯДА» — demo scenario (Defence 3.0 §27),
## played through the real systems, nothing scripted on the enemies' side:
##  * the modern era; an archmage with a mythic staff who has learnt the
##    astral armour and the celestial reflector;
##  * a mercenary post: the squad warns the archmage off its ground, he stays —
##    that is their real reason to open fire (FirePerception, territorial);
##  * bursts of fire, flashes on the shell, ricochets; HP does not fall, the
##    durability does; some shooters stop wasting rounds, others change
##    position, the veteran waits for the shell to drop, two with
##    shield-breaking rounds keep firing;
##  * cracks, the warning, the break — then cover behind a wall, the lock, the
##    celestial reflector and the counter-attack.
## The hero's own moves (walking, taking cover, casting) are scripted like a
## player's inputs; the squad acts on its own AI. Screenshots are written
## when rendering (xvfb), skipped headless.
## Prints ARCHMAGE_DEMO_DONE pass=N fail=M.

func _ready() -> void:
	seed(272727)
	get_tree().root.theme = UITheme.make()
	SaveSys.delete_all()
	Chronicle.clear()
	Profile.new_character("Архимаг Велес", "mage", false, {"skin": 1, "hair": 4, "hair_color": 3, "beard": 2, "cloth": 2})
	Profile.world_seed = 272727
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
	var dir := ""
	var render := false
	var w
	var pl
	var squad: Array = []
	var veteran = null
	var breakers: Array = []
	var shots_by := {}               # actor_id -> shots fired
	var vet_early := 0               # the veteran's shots while the shell was still strong
	var blind := 0
	var notes: Array = []
	var post := Vector3.ZERO
	var other_shots := 0
	var first_shooter := ""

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

	func shot(nm: String) -> void:
		if not render:
			return
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(dir + "/" + nm + ".png")
		print("SHOT ", nm)

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		render = DisplayServer.get_name() != "headless"
		dir = OS.get_environment("SHOTS_DIR")
		if dir == "":
			dir = "user://archmage_shots"
		DirAccess.make_dir_recursive_absolute(dir)
		_run()

	func ground(p: Vector3) -> Vector3:
		w.terrain.force_load_around(p)
		p.y = w.ground_height(p)
		return p

	func put(a, p: Vector3) -> void:
		var q := ground(p)
		q.y += 0.15
		a.global_position = q
		a.velocity = Vector3.ZERO

	## The hero walks (a player's stick input, a step per frame).
	func walk_to(p: Vector3, speed := 4.5) -> void:
		var guard := 0
		while guard < 900:
			guard += 1
			var to: Vector3 = p - pl.global_position
			to.y = 0
			if to.length() < 0.4:
				break
			var step := minf(to.length(), speed / float(Engine.physics_ticks_per_second))
			put(pl, pl.global_position + to.normalized() * step)
			pl.face_dir(to.normalized())
			if guard % 15 == 0 and post != Vector3.ZERO:
				keep_clean()
			await get_tree().physics_frame

	func face_squad() -> void:
		var to: Vector3 = post - pl.global_position
		to.y = 0
		pl.face_dir(to.normalized())

	var my_shots := 0
	var hp_low := 1e9              # the lowest HP since the last mark (reported, so a dip is not hidden)
	var dmg_shell := {}            # damage to the archmage's HP while a shell stood, by type (pierce = ordinary rounds)

	var in_cover := false
	var cover_dmg := {"flank": 0.0, "wall": 0.0, "blast": 0.0}   # behind the wall: a shooter with a line round it / a round through the wall / a shell's blast over it

	func _on_dmg(tg, amt: float, src, dt: String) -> void:
		if tg == pl:
			hp_low = minf(hp_low, pl.hp)
		if tg == pl and BulletBarrier.active(pl) != null:
			dmg_shell[dt] = float(dmg_shell.get(dt, 0.0)) + amt
		if tg == pl and in_cover and amt > 0.0:
			var sees: bool = src == null or not is_instance_valid(src) or Combat.npc_line(src, pl)
			var key := "flank" if sees else ("wall" if dt == "pierce" else "blast")
			cover_dmg[key] = float(cover_dmg[key]) + amt

	func _node_added(nd: Node) -> void:
		if nd is Projectile and nd.src == pl:
			my_shots += 1
		if nd is Projectile and nd.src != null and is_instance_valid(nd.src) and squad.has(nd.src):
			if nd.src.get("brain") == null or nd.src.brain.target != pl:
				other_shots += 1             # at a stray animal or anything else: not the archmage
				return
			if first_shooter == "":
				first_shooter = "%s (%s)" % [nd.src.display_name, nd.src.brain.fp.state_name() if nd.src.brain.has_method("_fp_on") and nd.src.brain._fp_on() else "?"]
			var k := str(nd.src.actor_id)
			shots_by[k] = int(shots_by.get(k, 0)) + 1
			if OS.get_environment("DEMO_DEBUG") != "":
				call_deferred("_dbg_proj", nd)
			var wd = BulletBarrier.active(pl)
			if nd.src == veteran and wd != null and wd.frac() >= 0.3 and float(wd.dur) - float(wd.t) > 1.0:
				vet_early += 1
			var e: Vector3 = nd.src.global_position + Vector3(0, 1.6, 0)
			if not Combat.line_of_sight(e, pl.chest()) and not Combat.line_of_sight(e, pl.global_position + Vector3(0, 1.65, 0)):
				blind += 1
				print("BLIND round: %s fp=%s ab=%s keys=%s d=%.1f hero_vel=%.1f" % [nd.src.display_name, nd.src.brain.fp.state_name() if nd.src.brain.get("fp") != null else "-", str(nd.info.get("ab", "")), str(nd.info.keys()), nd.src.global_position.distance_to(pl.global_position), Vector2(pl.velocity.x, pl.velocity.z).length()])

	func _dbg_proj(nd) -> void:
		if is_instance_valid(nd):
			print("  projdbg %s amt=%.0f npc_round=%s skill=%s keys=%s" % [nd.src.display_name if is_instance_valid(nd.src) else "?", float(nd.info.get("amount", 0.0)), str(nd.info.get("npc_round", false)), str(nd.info.get("skill", nd.info.get("ab", ""))), str(nd.info.keys())])

	var _dbg_h := 0
	var _dbg_a := 0.0

	func total_shots() -> int:
		var s := 0
		for k in shots_by:
			s += int(shots_by[k])
		return s

	func open_spot() -> Vector3:
		var space = pl.get_world_3d().direct_space_state
		for tries in 200:
			var a := randf() * TAU
			var p: Vector3 = pl.global_position + Vector3(cos(a), 0, sin(a)) * randf_range(80.0, 260.0)
			w.terrain.force_load_around(p)
			p.y = w.ground_height(p) + 0.2
			if w.is_water(p):
				continue
			if CityPeace.inst != null and CityPeace.inst.in_peace_zone(p, 40.0):
				continue
			var clear := true
			for k in 16:
				var dv := Vector3(cos(k * TAU / 16.0), 0, sin(k * TAU / 16.0))
				var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 1.0, 0), p + Vector3(0, 1.0, 0) + dv * 45.0, 1)
				q.exclude = [pl.get_rid()]
				if not space.intersect_ray(q).is_empty():
					clear = false
					break
			var flat := true
			for dx in [-30.0, -15.0, 15.0, 30.0]:
				if absf(w.ground_height(p + Vector3(dx, 0, 0)) - w.ground_height(p)) > 2.0:
					flat = false
			if clear and flat:
				return p
		return pl.global_position

	func wall_at(c: Vector3, along: Vector3, len := 7.0) -> StaticBody3D:
		var wall := StaticBody3D.new()
		wall.collision_layer = Actor.LAYER_WORLD
		var cs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = Vector3(len, 3.2, 0.6)
		cs.shape = bx
		wall.add_child(cs)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = bx.size
		mi.mesh = bm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.45, 0.43, 0.4)
		mi.material_override = mat
		wall.add_child(mi)
		w.add_child(wall)
		wall.global_position = ground(c) + Vector3(0, 1.5, 0)
		wall.look_at(wall.global_position + along.cross(Vector3.UP), Vector3.UP)
		return wall

	func gear_archmage() -> void:
		var d: CharData = pl.data
		d.level = 34
		pl.level = 34
		for s in ItemDB.SLOTS:
			d.inv.unequip(s)
		d.inv.items.clear()
		var st := ItemDB.create_unique("u_distortion_staff", 34)
		d.inv.add(st)
		d.inv.equip_item(st)
		var robe := ItemDB.create("robe_mage", 1, 34, null, false)
		d.inv.add(robe)
		d.inv.equip_item(robe)
		for i in 2:
			d.inv.add(ItemDB.create("potion_big", 0, 34))
		d.auto_learn()
		var wo: Dictionary = DBWards.ward_of(d)
		wo.lvl = 24
		wo.pts = 0
		for k in ["ward_mirror", "ward_astral", "ward_celestial"]:
			d.knowledge[k] = true
		for id in DBWards.stage_ids() + ["bw_p_runic", "bw_p_focus", "bw_p_reflect"]:
			if not id in d.wards:
				d.wards.append(id)
		var cat: String = pl.mastery_cat()
		d.set_slot(cat, d.ab_page, 2, "bw_astral")
		d.set_slot(cat, d.ab_page, 3, "bw_celestial")
		pl.refresh_gear()
		pl.hp = pl.max_hp
		pl.mana = pl.max_mana

	func raise(id: String):
		pl.skill_cd.erase(id)
		if not AbilityExec.use(pl, id, pl.facing):
			print("RAISE ", id, " refused: ", AbilityExec.block_reason(pl, id))
			return null
		for i in 120:
			await get_tree().physics_frame
			if BulletBarrier.active(pl) != null:
				break
		return BulletBarrier.active(pl)

	func alive() -> Array:
		return squad.filter(func(s): return s != null and is_instance_valid(s) and not s.is_dead)

	func keep_clean() -> void:
		for s in squad:
			if s != null and is_instance_valid(s):
				if s.has_meta("wm_commit_until"):
					s.remove_meta("wm_commit_until")
				s.hunting_player = false
				# a post is held: until something catches their eye they stand there (no patrol walk-off)
				if s.get("brain") != null and s.brain.has_method("_fp_on") and s.brain._fp_on() and s.brain.fp.state == FirePerception.UNAWARE and s.brain.goal in ["hold", "idle", "travel", "routine", ""]:
					s.brain.hold(0.6)
		for a in Game.actors_near(post, 80.0):
			if a == pl or squad.has(a) or not is_instance_valid(a) or a.is_dead:
				continue
			if a is NPC and str(a.role) in ["villager", "guard", "trader"]:
				continue
			a.queue_free()

	# ------------------------------------------------------------------ run
	func _run() -> void:
		await wait(1.0)
		while Game.world == null or Game.world.player == null:
			await wait(0.2)
		w = Game.world
		pl = w.player
		await wait(2.0)
		# World Mind would send its own hunters and orders: the demo is about this squad's own reason
		if WorldMind.inst != null:
			WorldMind.inst.director_on = false
			WorldMind.inst.process_mode = Node.PROCESS_MODE_DISABLED
		if w.sys("events2"):
			w.sys("events2").enabled = false
		w.director._t = -100000.0
		Events.notify.connect(func(t, _c): notes.append(str(t)))
		Events.actor_damaged.connect(_on_dmg)
		if OS.get_environment("DEMO_DEBUG") != "":
			Events.actor_damaged.connect(func(tg, amt, src, dt): if tg == pl: print("  dmgdbg %.0f %s from %s ward=%s d=%.1f los=%s" % [float(amt), str(dt), src.display_name if src != null and is_instance_valid(src) else "?", BulletBarrier.state_name(pl), src.global_position.distance_to(pl.global_position) if src != null and is_instance_valid(src) else -1.0, str(Combat.npc_line(src, pl)) if src != null and is_instance_valid(src) else "?"]))
		get_tree().node_added.connect(_node_added)
		gear_archmage()
		pl.set_meta("duel_yield", true)
		Game.game_time = floorf(Game.game_time) + 14.0 / 24.0       # a bright afternoon

		# ---------------- the scene: an open field, a mercenary post, a low wall behind the archmage
		var start := open_spot()
		post = start + Vector3(26, 0, 0)
		put(pl, start - Vector3(14, 0, 0))
		for a in Game.actors_near(start, 60.0):
			if a != pl:
				a.queue_free()
		await wait(1.0)
		# the cover: a wall across the line of fire, off to the side of the approach
		var cover_c := start + Vector3(3, 0, 7)
		wall_at(cover_c, Vector3(0, 0, 1), 8.0)
		var behind := start + Vector3(0.5, 0, 7)
		var layout := [
			["merc_soldier", "carbine", Vector3(0, 0, -5), ""],
			["merc_soldier", "carbine", Vector3(1, 0, 3), ""],
			["gang_shooter", "", Vector3(-1, 0, 7), ""],
			["merc_soldier", "carbine", Vector3(3, 0, 0), "veteran"],
			["merc_soldier", "carbine", Vector3(-1, 0, -9), "breaker"],
			["merc_soldier", "carbine", Vector3(-2, 0, 10), "breaker"],
		]
		for L in layout:
			var p: Vector3 = ground(post + (L[2] as Vector3))
			var s = w.spawner.spawn_enemy(str(L[0]), p, 26)
			if s == null:
				continue
			s.set_meta("fp_stance", "territorial")
			s.face_dir(Vector3(-1, 0, 0))
			if s.get("brain") != null and s.brain.get("p") is Dictionary:
				# the characters of the scene: the post's men are steady, the street gunman is the timid one
				var pp: Dictionary = s.brain.p.duplicate()
				pp.caution = 0.8 if str(L[0]) == "gang_shooter" else 0.45
				s.brain.p = pp
			s.set_meta("no_loot", true)
			if str(L[3]) == "veteran":
				s.display_name = "Ветеран отряда"
				s.set("elite", true)
				veteran = s
			elif str(L[3]) == "breaker":
				s.display_name = "Стрелок (щитоломные)"
				s.set_meta("ward_breaker", true)
				breakers.append(s)
			squad.append(s)
		await wait(0.5)
		ck("S1 the scene: modern era, archmage with a mythic staff, astral armour and celestial reflector learnt; a squad of six at its post",
			Profile.current_era == 3 and int(pl.weapon().get("rarity", 0)) >= 5 and squad.size() == 6 and "bw_astral" in pl.data.wards and "bw_celestial" in pl.data.wards,
			"staff %s, squad %d, wards %s" % [str(pl.weapon().get("name", pl.weapon().get("base", ""))), squad.size(), str(pl.data.wards.filter(func(x): return DBWards.get_w(str(x)).type == "active"))])
		face_squad()
		await wait(1.5)                 # the camera settles on him after the move
		await shot("am_01_post")

		# ---------------- the reason: a warning, the archmage stays
		var warned0 := int(FirePerception.stats.warned)
		var fired_at := -1.0
		var warned_at := -1.0
		var t := 0.0
		var wa = null
		var stop_at: Vector3 = post - Vector3(18, 0, 0)
		while t < 26.0:
			# the archmage walks on to 18 m from the post and stays there
			var to: Vector3 = stop_at - pl.global_position
			to.y = 0
			if to.length() > 0.4:
				put(pl, pl.global_position + to.normalized() * minf(to.length(), 3.0 / float(Engine.physics_ticks_per_second)))
			face_squad()
			await get_tree().physics_frame
			t += 1.0 / float(Engine.physics_ticks_per_second)
			if int(Engine.get_physics_frames()) % 15 == 0:
				keep_clean()
			if warned_at < 0.0 and int(FirePerception.stats.warned) > warned0:
				warned_at = t
				await shot("am_02_warning")
			# the archmage reads the squad: the shell goes up just before the deadline — or at once
			# when he sees a gun come up at him
			var gun_up := false
			for q in alive():
				if q.brain._fp_on() and q.brain.fp.state in [FirePerception.HOSTILE, FirePerception.AIMING, FirePerception.FIRING]:
					gun_up = true
			if wa == null and warned_at >= 0.0 and (t - warned_at >= 4.4 or gun_up):
				pl.mana = pl.max_mana
				wa = await raise("bw_astral")
			if total_shots() > 0:
				fired_at = t
				break
			if int(Engine.get_physics_frames()) % 120 == 0:
				var row := []
				for q in alive():
					if q.brain._fp_on():
						var kk: Dictionary = q.brain.fp.k_of(pl)
						row.append("%s d%.0f post%.0f %s%s" % [q.display_name.substr(0, 6), q.global_position.distance_to(pl.global_position), pl.global_position.distance_to(q.brain.fp.post), q.brain.fp.state_name(), " W" if not kk.is_empty() and int(kk.warned_ms) >= 0 else ""])
				print("APPROACH t=%.1f %s" % [t, str(row)])
		var shots_before_warning: bool = fired_at >= 0.0 and (warned_at < 0.0 or fired_at < warned_at)
		ck("D1 the squad's reason is real: warned off its ground first, the archmage stayed, then fire",
			warned_at >= 0.0 and fired_at > warned_at and not shots_before_warning and notes.any(func(x): return "закрытая территория" in x),
			"warned at %.1f s, first shot at %.1f s by %s; rounds at other targets %d" % [warned_at, fired_at, first_shooter, other_shots])

		# ---------------- the volley against the astral armour
		var hp_vol: float = pl.hp
		var hits0 := int(BulletBarrier.stats.hits)
		var rico0 := int(BulletBarrier.stats.ricochets)
		var dur_seen: Array = []
		var crack_shot := false
		var warn_seen := false
		var broke := false
		var hp_at_break := -1.0
		var frac_last := 1.0                  # durability on the last frame before the break
		var abs0 := float(BulletBarrier.absorbed_by.get(str(pl.actor_id), 0.0))
		var broken0 := int(BulletBarrier.stats.broken)
		var snap_volley := false
		var hp_intact: float = pl.hp          # HP at the last frame the shell still stood (the finishing round's rest is §18's explicit rule)
		dmg_shell.clear()
		var fx_hits0 := BarrierFX.flashes
		t = 0.0
		while t < 14.0:
			await get_tree().physics_frame
			t += 1.0 / float(Engine.physics_ticks_per_second)
			if int(Engine.get_physics_frames()) % 15 == 0:
				keep_clean()
			face_squad()
			var cw = BulletBarrier.active(pl)
			if OS.get_environment("DEMO_DEBUG") != "":
				var hk := int(BulletBarrier.stats.hits)
				var ak := float(BulletBarrier.absorbed_by.get(str(pl.actor_id), 0.0))
				if hk != _dbg_h or absf(ak - _dbg_a) > 0.5:
					print("  hitdbg t=%.2f hits+%d abs+%.0f ward=%s hp=%.0f" % [t, hk - _dbg_h, ak - _dbg_a, "%.0f/%.0f" % [cw.hp, cw.hp_max] if cw != null else "none", pl.hp])
				_dbg_h = hk
				_dbg_a = ak
			if cw != null:
				hp_intact = pl.hp
				frac_last = cw.frac()
				if dur_seen.is_empty() or absf(float(dur_seen[-1]) - cw.frac()) > 0.05:
					dur_seen.append(cw.frac())
				if not snap_volley and int(BulletBarrier.stats.hits) - hits0 >= 6:
					snap_volley = true
					await shot("am_03_volley")
				if not crack_shot and cw.frac() < 0.55:
					crack_shot = true
					await shot("am_04_cracks")
			if not warn_seen and notes.any(func(x): return "Барьер на исходе" in x):
				warn_seen = true
			if int(BulletBarrier.stats.broken) > broken0:
				broke = true
				hp_at_break = pl.hp
				await shot("am_05_break")
				break
			if cw == null and wa != null and BulletBarrier.state_of(pl) != BulletBarrier.PREPARING:
				break
		var caught := float(BulletBarrier.absorbed_by.get(str(pl.actor_id), 0.0)) - abs0
		var falling := dur_seen.size() >= 3 and float(dur_seen[-1]) < float(dur_seen[0])
		# §9 IV: while the shell stands and the attack can be blocked, an ordinary round takes no HP;
		# a special shell (plasma) is no ordinary round and partly passes by the resist table
		var ord_vol := float(dmg_shell.get("pierce", 0.0))
		var spec_vol := 0.0
		for k in dmg_shell:
			if k != "pierce":
				spec_vol += float(dmg_shell[k])
		ck("D2 under fire the astral armour holds: no ordinary round takes HP while the durability falls",
			wa != null and caught > 0.0 and falling and ord_vol <= 0.5,
			"caught %.0f, durability %s, ordinary rounds to HP %.0f, special shells through %.0f, hp %.0f → %.0f while it stood (after the break %.0f)" % [
				caught, str(dur_seen.slice(0, 8).map(func(x): return "%d%%" % roundi(float(x) * 100.0))), ord_vol, spec_vol, hp_vol, hp_intact, hp_at_break if broke else pl.hp])
		var fx_hits := BarrierFX.flashes - fx_hits0
		ck("D3 bursts and a flash on the shell for each round caught", int(BulletBarrier.stats.hits) - hits0 >= 6 and fx_hits >= int(BulletBarrier.stats.hits) - hits0,
			"hits %d, flashes %d, ricochets %d (more under the reflector, D8)" % [int(BulletBarrier.stats.hits) - hits0, fx_hits, int(BulletBarrier.stats.ricochets) - rico0])
		ck("D5 the veteran waits: no rounds into a strong shell", veteran != null and vet_early == 0,
			"veteran shots while strong %d, total %d" % [vet_early, int(shots_by.get(str(veteran.actor_id), 0)) if veteran != null and is_instance_valid(veteran) else -1])
		# the warning comes under 25 %; a single heavy blow from above that breaks it outright leaves
		# no time for one — the break itself is then the signal (reported, not hidden)
		var one_blow: bool = broke and not warn_seen and frac_last >= 0.25
		ck("D6 cracks, the warning, then the break", crack_shot and broke and (warn_seen or one_blow),
			"cracks %s, warning %s, broke %s%s" % [str(crack_shot), str(warn_seen), str(broke), (" (one blow from %.0f%%)" % (frac_last * 100.0)) if one_blow else ""])

		# ---------------- behind the wall: cover, the lock, the celestial reflector
		var hp_run: float = pl.hp
		hp_low = pl.hp
		await walk_to(start + Vector3(0.5, 0, 0), 6.0)      # back along the open path ...
		await walk_to(behind, 6.0)                          # ... and in behind the wall
		face_squad()
		await shot("am_06_cover")
		var blind0 := blind
		pl.quick_potion()                                   # in cover: a healing draught
		var hp_cover: float = pl.hp
		var hp_run_low: float = hp_low
		in_cover = true
		await wait(4.5)
		in_cover = false
		# the wall stops every round: nothing is fired blind and nothing comes through it; a
		# shooter who walks round its end and gets a line is a fair flank (reported, not hidden)
		ck("D7 behind the wall: the squad loses its line of fire, no blind rounds, nothing through the wall",
			blind == blind0 and float(cover_dmg.wall) <= 0.5,
			"blind %d, rounds through the wall %.0f, from flankers with a clear line %.0f, shell blasts over it %.0f, hp on the run %.0f → lowest %.0f → %.0f (a draught), in cover %.0f → %.0f" % [
				blind - blind0, float(cover_dmg.wall), float(cover_dmg.flank), float(cover_dmg.blast), hp_run, minf(hp_run_low, hp_run), hp_cover, hp_cover, pl.hp])
		pl.mana = pl.max_mana
		var wc = await raise("bw_celestial")                # raised in cover, then out with it up
		face_squad()
		var hp_c: float = pl.hp
		dmg_shell.clear()
		var abs_c := float(BulletBarrier.absorbed_by.get(str(pl.actor_id), 0.0))
		var rico_c := int(BulletBarrier.stats.ricochets)
		var dmg0 := 0.0
		for s in alive():
			dmg0 += s.hp
		var snapped := false
		var after_t := 0.0
		var retreat := 0           # 0 fighting; on the crack warning: 1 to the wall's end, 2 in behind it
		var retreat_frac := -1.0
		var retreat_why := ""
		var drank := false         # reached cover (and drank if hurt)
		var potion_used := false
		hp_low = pl.hp
		t = 0.0
		while t < 16.0:
			await get_tree().physics_frame
			t += 1.0 / float(Engine.physics_ticks_per_second)
			if int(Engine.get_physics_frames()) % 15 == 0:
				keep_clean()
			var tg = null
			var bd := 1e9
			for s in alive():
				var dd: float = s.global_position.distance_to(pl.global_position)
				# the nearest one he can see (not one standing behind the wall)
				if dd < bd and Combat.line_of_sight(pl.chest(), s.chest()):
					bd = dd
					tg = s
			if tg == null:
				for s in alive():
					var dd2: float = s.global_position.distance_to(pl.global_position)
					if dd2 < bd:
						bd = dd2 + 100.0       # nobody in sight: walk on toward the nearest
						tg = s
			var cwn = BulletBarrier.active(pl)
			if retreat == 0 and cwn != null and t > 2.0 and (cwn.frac() < 0.4 or float(cwn.dur) - float(cwn.t) < 3.5):
				# the cracks spreading or its last seconds on the HUD chip: back behind the wall before it goes
				retreat = 1
				retreat_frac = cwn.frac()
				retreat_why = "cracks at %.0f%%" % (cwn.frac() * 100.0) if cwn.frac() < 0.4 else "%.1f s left" % (float(cwn.dur) - float(cwn.t))
			if retreat > 0:
				var goal_p: Vector3 = (start + Vector3(0.5, 0, 0)) if retreat == 1 else behind
				var dr: Vector3 = goal_p - pl.global_position
				dr.y = 0
				if dr.length() < 0.5:
					if retreat == 1:
						retreat = 2
					elif not drank:
						drank = true
						face_squad()
						if pl.hp < pl.max_hp * 0.8:
							var hp_b: float = pl.hp
							pl.quick_potion()
							potion_used = pl.hp > hp_b
				else:
					put(pl, pl.global_position + dr.normalized() * minf(dr.length(), 6.0 / float(Engine.physics_ticks_per_second)))
					pl.face_dir(dr.normalized())
			elif tg != null and bd > 17.0:
				# the reflector up, the archmage steps out and walks into his staff's reach (20 m)
				var dv0: Vector3 = tg.global_position - pl.global_position
				dv0.y = 0
				if pl.global_position.distance_to(behind) < 3.0:
					dv0 = (start + Vector3(0.5, 0, 0)) - pl.global_position     # out past the wall's end first
					dv0.y = 0
				put(pl, pl.global_position + dv0.normalized() * (4.5 / float(Engine.physics_ticks_per_second)))
				pl.face_dir(dv0.normalized())
			elif tg != null and pl.act.is_empty() and int(Engine.get_physics_frames()) % 12 == 0:
				var dv: Vector3 = tg.global_position - pl.global_position
				dv.y = 0
				pl.face_dir(dv.normalized())
				pl.attack(dv.normalized())
			if OS.get_environment("DEMO_DEBUG") != "" and int(Engine.get_physics_frames()) % 60 == 0:
				var cwd = BulletBarrier.active(pl)
				print("  d8dbg t=%.1f near=%.1f act=%s hp=%.0f mana=%.0f ward=%s alive=%d myshots=%d" % [t, bd, str(pl.act.get("name", "")), pl.hp, pl.mana, "%.0f/%.0f" % [cwd.hp, cwd.hp_max] if cwd != null else "none", alive().size(), my_shots])
			if not snapped and t > 3.0:
				snapped = true
				await shot("am_07_celestial")
			if BulletBarrier.active(pl) == null and t > 2.0:
				after_t += 1.0 / float(Engine.physics_ticks_per_second)
				if after_t > 1.0 and (retreat == 0 or drank):   # the bolts in flight land; he is in cover
					break
		var dmg1 := 0.0
		var down := 0
		for s in squad:
			if s != null and is_instance_valid(s) and not s.is_dead:
				dmg1 += s.hp
			else:
				down += 1
		var c_caught := float(BulletBarrier.absorbed_by.get(str(pl.actor_id), 0.0)) - abs_c
		# §9 V: ordinary rounds are caught in full; a plasma shell is no ordinary round and may
		# partly pass (the resist table) — reported, not hidden
		var ordinary_through := float(dmg_shell.get("pierce", 0.0))
		var special_through := 0.0
		for k in dmg_shell:
			if k != "pierce":
				special_through += float(dmg_shell[k])
		ck("D8 the celestial reflector: rounds blocked and sent back, not one ordinary round to HP, the archmage strikes back",
			wc != null and int(wc.stage) == 5 and c_caught > 0.0 and int(BulletBarrier.stats.ricochets) > rico_c and ordinary_through <= 0.5 and (dmg0 - dmg1 > 0.0 or down > 0),
			"caught %.0f, ricochets %d, ordinary rounds to HP %.0f, special shells through %.0f %s, hp %.0f → lowest %.0f → %.0f, squad hp lost %.0f, down %d, %s" % [
				c_caught, int(BulletBarrier.stats.ricochets) - rico_c, ordinary_through, special_through, str(dmg_shell), hp_c, minf(hp_low, hp_c), pl.hp, dmg0 - dmg1, down,
				("%s → back behind the wall%s" % [retreat_why, ", a draught" if potion_used else ""]) if retreat > 0 else "it ran its time"])
		# over the whole fight (astral armour and reflector): how the squad answered the shells
		var held := int(BulletBarrier.stats.shooters_held)
		var moved := int(BulletBarrier.stats.shooters_moved)
		var brk_shots := 0
		for b in breakers:
			if is_instance_valid(b):
				brk_shots += int(shots_by.get(str(b.actor_id), 0))
		ck("D4 the squad reacts: some stop wasting rounds, others change position, the shield-breakers keep firing",
			held >= 1 and moved >= 1 and brk_shots >= 4,
			"held %d, moved %d, fled %d, closed %d, called %d, shield-breaker shots %d" % [held, moved, int(BulletBarrier.stats.shooters_fled), int(BulletBarrier.stats.shooters_closed), int(BulletBarrier.stats.shooters_called), brk_shots])
		await shot("am_08_after")
		# the reflector runs out its own time (15 s at most), then nothing may be left of it
		var guard_t := 0.0
		while BulletBarrier.active(pl) != null and guard_t < 16.0:
			await wait(0.5)
			guard_t += 0.5
			keep_clean()
		await wait(1.0)
		var st := BulletBarrier.state_name(pl)
		ck("D9 nothing stuck: the barrier is over (state %s), its visual gone" % st, BulletBarrier.active(pl) == null and BulletBarrier.state_of(pl) != BulletBarrier.PREPARING)
		print("DEMO_SHOTS ", shots_by)
		print("WARD_STATS ", BulletBarrier.stats)
		print("FP_STATS ", FirePerception.stats)
		print("ARCHMAGE_DEMO_DONE pass=%d fail=%d" % [pass_n, fail_n])
		get_tree().quit()
