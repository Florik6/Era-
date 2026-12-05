extends Node
## PLAYER DEFENCE 3.0 — armour by body zone (8 zones), era materials,
## durability / breaking / repair (kit, forge), weight, the plain armour
## number as general toughness only, magic passing armour, Hardcore sharing
## the zone, a real bullet projectile, the item card, the anatomy screen,
## the damage direction indicator and saving the wear with the item.
## Prints ARMOR_ZONES_DONE pass=N fail=M.

func _ready() -> void:
	seed(737373)
	get_tree().root.theme = UITheme.make()
	SaveSys.delete_all()
	Chronicle.clear()
	Profile.new_character("Бронированный", "warrior", false, {"skin": 1, "hair": 1, "hair_color": 1, "beard": 0, "cloth": 0})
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
	var src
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

	func _ready() -> void:
		_run()

	func strip() -> void:
		for s in BodyArmor.LAYER_ORDER:
			if not pl.data.inv.equipped(s).is_empty():
				pl.data.inv.unequip(s)
		pl.refresh_gear()

	func wear(base: String, rarity := 0) -> Dictionary:
		var it: Dictionary = ItemDB.create(base, rarity, 10)
		pl.data.inv.add(it)
		pl.data.inv.equip_item(it)
		pl.refresh_gear()
		return it

	## One hit straight into take_damage: zone fixed by the test (no random gaps on full coverage).
	func hit(zone: String, cls: String, amount := 20.0, extra := {}) -> float:
		pl.hp = pl.max_hp
		var info := {"amount": amount, "dtype": "pierce", "src": src}
		match cls:
			"bullet":
				info.proj = "bullet"
				info.wera = 3
			"ball":
				info.proj = "bullet"
				info.wera = 1
			"blade":
				info.dtype = "slash"
				info.melee = true
			"pulse":
				info.proj = "pulse"
				info.dtype = "energy"
			"fire":
				info.dtype = "fire"
				info.school = "fire"
		info.zone_pick = {"zone": zone, "how": "test"}
		info.merge(extra, true)
		return pl.take_damage(info)

	func _run() -> void:
		await wait(3.0)
		w = Game.world
		pl = Game.player
		w.director._t = -100000.0
		if w.sys("events2"):
			w.sys("events2").enabled = false
		if WorldMind.inst != null:
			WorldMind.inst.process_mode = Node.PROCESS_MODE_DISABLED
		pl.set_meta("duel_yield", true)
		Events.notify.connect(func(t, _c): notes.append(str(t)))
		# a frozen attacker for direction and kill credit
		src = w.spawner.spawn_enemy(DBEras.era(3).enemies[0], pl.global_position + Vector3(0, 0, -6.0), 1)
		src.process_mode = Node.PROCESS_MODE_DISABLED
		strip()

		# ---------------- A. the 8 zones and the hit point
		ck("A1 8 armour zones, Hardcore shares them (neck added)", BodyArmor.ZONES.size() == 8 and Hardcore.ZONES == BodyArmor.ZONES and Hardcore.ZONE_NAMES.has("neck"))
		ck("A2 hit point → zone (head / neck / chest / abdomen / arm / leg)", BodyArmor.zone_from_point(1.62, 0.0) == "head" and BodyArmor.zone_from_point(1.46, 0.05) == "neck"
			and BodyArmor.zone_from_point(1.25, 0.0) == "chest" and BodyArmor.zone_from_point(0.95, 0.0) == "abdomen"
			and BodyArmor.zone_from_point(1.25, 0.35) == "arm_r" and BodyArmor.zone_from_point(0.5, -0.1) == "leg_l")
		var cnt := {}
		for i in 300:
			var z: Dictionary = BodyArmor.zone_of(pl, {"hit_pos": pl.global_position + Vector3(0, 1.2, 0), "proj": "bullet"}, src, Vector3.FORWARD, i)
			cnt[z.zone] = int(cnt.get(z.zone, 0)) + 1
		ck("A3 flat bullets spread over the body, not all into the chest", int(cnt.get("head", 0)) > 5 and int(cnt.get("leg_l", 0)) + int(cnt.get("leg_r", 0)) > 30
			and int(cnt.get("abdomen", 0)) > 30 and int(cnt.get("chest", 0)) < 180, str(cnt))

		# ---------------- B. materials by era
		var naked := hit("chest", "bullet")
		ck("B1 no armour: the whole bullet goes through", is_equal_approx(naked, 20.0), "%.1f" % naked)
		var vest := wear("vest_kevlar")
		var v_bul := hit("chest", "bullet")
		var v_arm := hit("arm_l", "bullet")
		var v_bld := hit("chest", "blade")
		ck("B2 a ballistic vest stops most of a modern bullet in the chest", v_bul <= 9.0, "%.1f of 20" % v_bul)
		ck("B3 the vest leaves the arms bare", is_equal_approx(v_arm, 20.0), "%.1f" % v_arm)
		var v_fire := hit("chest", "fire")
		ck("B4 magic (no projectile) passes the armour — barriers are for that", is_equal_approx(v_fire, 20.0), "%.1f" % v_fire)
		strip()
		var plate := wear("armor_plate")
		var p_bul := hit("chest", "bullet")
		var p_ball := hit("chest", "ball")
		var p_bld := hit("chest", "blade")
		ck("B5 medieval plate barely holds a modern bullet", p_bul >= 15.0, "%.1f of 20" % p_bul)
		ck("B6 plate holds an old musket ball better than a modern bullet", p_ball < p_bul, "%.1f vs %.1f" % [p_ball, p_bul])
		ck("B7 plate holds a blade far better than the vest; the vest a bullet far better than plate", p_bld < v_bld and v_bul < p_bul, "blade %.1f/%.1f bullet %.1f/%.1f" % [p_bld, v_bld, v_bul, p_bul])
		strip()
		wear("armor_energy")
		var e_pul := hit("chest", "pulse")
		ck("B8 energy armour stops a pulse", e_pul <= 11.0, "%.1f of 20" % e_pul)
		strip()
		vest = wear("vest_kevlar")

		# ---------------- C. the plain armour number is only general toughness now
		pl.hp = pl.max_hp
		var arm_v: float = pl.stat("armor") * maxf(0.0, 1.0 + pl.stat("armor_pct"))
		var dd: float = Combat.deal(null, pl, {"amount": 50.0, "dtype": "pierce", "proj": "bullet", "wera": 3, "zone_pick": {"zone": "leg_l", "how": "test"}})
		var old_formula := 50.0 * 60.0 / (60.0 + arm_v)
		ck("C1 an uncovered leg: only a share of the armour number helps (no full-body armour from a vest)", dd > old_formula + 1.0 and dd < 50.0, "%.1f (old %.1f, armour %.0f)" % [dd, old_formula, arm_v])

		# ---------------- D. durability, breaking, repair
		var d0 := BodyArmor.dur_of(vest)
		hit("chest", "bullet", 30.0)
		var d1 := BodyArmor.dur_of(vest)
		ck("D1 a bullet wears the vest", d1 < d0, "%.1f → %.1f" % [d0, d1])
		notes.clear()
		var n := 0
		while not BodyArmor.broken(vest) and n < 200:
			hit("chest", "bullet", 30.0)
			n += 1
		ck("D2 the vest breaks after enough hits and the hero is told", BodyArmor.broken(vest) and notes.any(func(t): return "Броня разрушена" in t), "%d hits" % n)
		var b_bul := hit("chest", "bullet")
		ck("D3 a broken vest no longer stops bullets", is_equal_approx(b_bul, 20.0), "%.1f" % b_bul)
		var kit := ItemDB.create("repair_kit", 0, 1)
		pl.data.inv.add(kit)
		var kits0: int = pl.data.inv.count("repair_kit")
		pl.use_item(kit)
		ck("D4 a repair kit restores 40% and is used up", absf(BodyArmor.dur_frac(vest) - 0.4) < 0.02 and pl.data.inv.count("repair_kit") == kits0 - 1, "%.2f" % BodyArmor.dur_frac(vest))
		ck("D5 a repaired vest protects again", hit("chest", "bullet") < 12.0)
		pl.data.gold = 5000
		var recs: Array = Stations.armor_repairs(w)
		var rec: Dictionary = {}
		for r in recs:
			if str(r.name).begins_with("Починить: "):
				rec = r
		var g0: int = pl.data.gold
		var cost := BodyArmor.repair_cost(vest)
		var ok_r: bool = rec.cb.call() if not rec.is_empty() else false
		ck("D6 the forge / workshop repairs fully for gold", ok_r and BodyArmor.dur_frac(vest) >= 0.999 and pl.data.gold == g0 - cost and cost > 0, "cost %d" % cost)
		ck("D7 forge / workshop sell repair-kit crafting", recs.any(func(r): return str(r.name) == "Ремкомплект брони"))
		hit("chest", "bullet", 30.0)
		var dur_now := BodyArmor.dur_of(vest)
		var saved = JSON.parse_string(JSON.stringify(pl.data.inv.to_dict()))
		ck("D8 the wear is saved with the item", saved is Dictionary and absf(float(saved.equip.body.get("dur", -1.0)) - dur_now) < 0.01)

		# ---------------- E. weight
		var sp_vest: float = pl.speed()
		ck("E1 a vest is light: no slowdown", BodyArmor.speed_malus(pl) == 0.0)
		strip()
		for b in ["armor_plate", "helm_great", "gauntlets_steel", "boots_steel", "x_bo_greaves"]:
			wear(b)
		ck("E2 a full plate set is heavy and slows the hero", BodyArmor.speed_malus(pl) > 0.02 and pl.speed() < sp_vest, "malus %.3f, speed %.2f vs %.2f" % [BodyArmor.speed_malus(pl), pl.speed(), sp_vest])
		var hg := hit("neck", "blade")
		ck("E3 a great helm and plate gorget guard the neck", hg < 20.0, "%.1f" % hg)
		strip()
		vest = wear("vest_kevlar")

		# ---------------- F. item card and anatomy screen
		var card := ItemDB.describe(vest)
		ck("F1 the item card shows material, durability, weight, zones, protection", "Материал" in card and "прочность" in card and "Закрывает" in card and "пули" in card)
		vest["dur"] = BodyArmor.dur_max(vest) * 0.5
		pl.data.inv.add(ItemDB.create("repair_kit", 0, 1))
		var scr = w.ui.open("anatomy")
		await frames(2)
		scr._select("chest")
		await frames(1)
		var has_fix := false
		for c in scr._treat.get_children():
			has_fix = has_fix or (c is Button and "Ремкомплект" in (c as Button).text and not (c as Button).disabled)
		ck("F2 anatomy (normal mode) shows the chest armour and a repair-kit button", scr.xray != null and "Бронежилет" in scr._info.text and "Защита" in scr._info.text and has_fix)
		w.ui.close_all()

		# ---------------- G. Hardcore shares the zone
		Profile.difficulty = "hardcore"
		var hc = w.sys("hardcore")
		hc.treat_all("test", 9)
		pl.hp = pl.max_hp
		pl.take_damage({"amount": pl.max_hp * 0.35, "dtype": "slash", "melee": true, "src": src, "zone_pick": {"zone": "neck", "how": "test"}})
		ck("G1 Hardcore wounds the zone the armour saw (neck)", not hc.of_zone("neck").is_empty(), str(hc.list().map(func(i): return i.zone)))
		Profile.difficulty = "normal"
		hc.treat_all("test", 9)

		# ---------------- H. a real bullet projectile
		src.process_mode = Node.PROCESS_MODE_INHERIT
		if src.get("brain") != null:
			src.brain.hold(5.0)
		var h0: int = int(BodyArmor.stats.hits)
		var bc0: int = int(BodyArmor.stats.by_class.get("bullet", 0))
		pl.hp = pl.max_hp
		var got := [0]
		var on_d := func(t, _a, _s, _d): if t == pl: got[0] += 1
		Events.actor_damaged.connect(on_d)
		# an empty spot outside town (the start square is full of townsfolk who would catch the bullet)
		var dir := Vector3(0, 0, 1)
		for tries in 60:
			var ang := randf() * TAU
			var p: Vector3 = pl.global_position + Vector3(cos(ang), 0, sin(ang)) * randf_range(60.0, 160.0)
			w.terrain.force_load_around(p)
			p.y = w.ground_height(p) + 0.3
			if w.is_water(p) or not Game.actors_near(p, 8.0).is_empty():
				continue
			if CityPeace.inst != null and CityPeace.inst.in_peace_zone(p):
				continue
			pl.global_position = p
			pl.velocity = Vector3.ZERO
			if Combat.line_of_sight(p + Vector3(0, 1.2, 0) - dir * 2.5, p + Vector3(0, 1.2, 0)):
				break
		await frames(4)
		var muzzle: Vector3 = pl.chest() - dir * 2.5
		src.global_position = pl.global_position - dir * 3.0
		Projectile.spawn(src, muzzle, dir * 85.0, {"amount": 12.0, "dtype": "pierce", "melee": false, "wera": 3}, "bullet", {"range": 20.0})
		await frames(12)          # physics frames, not wall time: a slow headless frame steps physics once          # physics frames, not wall time: a slow headless frame steps physics once
		Events.actor_damaged.disconnect(on_d)
		src.process_mode = Node.PROCESS_MODE_DISABLED
		ck("H1 a fired bullet meets the zone armour exactly once", int(BodyArmor.stats.hits) == h0 + 1 and int(BodyArmor.stats.by_class.get("bullet", 0)) == bc0 + 1,
			"hits +%d, hero damaged %d×" % [int(BodyArmor.stats.hits) - h0, got[0]])

		# ---------------- I. damage direction indicator
		var ov = w.sys("combat_overlay")
		var cam: Camera3D = pl.get_viewport().get_camera_3d()
		if ov != null and cam != null:
			ov.hits.clear()
			var r: Vector3 = cam.global_basis.x
			r.y = 0.0
			src.global_position = pl.global_position + r.normalized() * 6.0
			pl.hp = pl.max_hp
			pl.take_damage({"amount": 8.0, "dtype": "pierce", "proj": "bullet", "wera": 3, "src": src})
			await frames(1)
			var ent: Dictionary = ov.hits[0] if not ov.hits.is_empty() else {}
			var ang: float = ov.dir_angle(ent.pos) if not ent.is_empty() else 99.0
			ck("I1 a hit from the right shows an indicator pointing right", not ent.is_empty() and absf(ang - PI * 0.5) < 0.3, "angle %.2f" % ang)
			ck("I2 a shot from afar is amber, not the close-blow red", not ent.is_empty() and Color(ent.col).g > 0.5)
			await wait(1.7)
			ck("I3 the indicator fades out", ov.hits.is_empty())
		else:
			ck("I0 combat overlay and camera present", false)

		print("ARMOR_STATS ", BodyArmor.stats)
		print("ARMOR_ZONES_DONE pass=%d fail=%d" % [pass_n, fail_n])
		get_tree().quit()
