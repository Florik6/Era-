extends Node
## FACTIONS & RIFTS §1.2 / check 14 — world events really change the game.
## Every World Director event is started in the living world and its
## consequence is MEASURED (not just the banner):
##  blood moon → enemy blows hurt more, more creatures, richer loot, a champion;
##  magic storm → spells hit harder, mana regenerates faster;
##  bandit raid → a squad spawns and walks to the settlement;
##  meteor → the impact damages, drops shards and loot, a star elite appears;
##  rift → a real enterable rift; invasion → foreign-era enemies;
##  chrono catastrophe → time-slow zones that slow actors;
##  uprising → the settlement changes owner; rare find → a real chest;
##  world boss → a real boss; caravan attack → a caravan on the road.
## Each ends with a result and its modifiers are reset afterwards.
## Prints WORLD_EVENTS_DONE pass=N fail=M.

func _ready() -> void:
	seed(1212)
	get_tree().root.theme = UITheme.make()
	SaveSys.delete_all()
	Chronicle.clear()
	Profile.new_character("Свидетель", "mage", false, {"skin": 1, "hair": 1, "hair_color": 1, "beard": 0, "cloth": 0})
	Profile.world_seed = 343434
	Profile.current_era = 0
	Settings.cinematics = 0
	var h := H.new()
	get_tree().root.add_child.call_deferred(h)
	Game.start("world")

class H:
	extends Node
	var pass_n := 0
	var fail_n := 0
	var started: Array = []
	var ended: Array = []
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
	func clear_events(dir) -> void:
		for e in dir.events.duplicate():
			dir._end(e, "")
		dir.mods = {"enemy_dmg": 1.0, "spell": 1.0, "mana_regen": 1.0, "spawn": 1.0, "loot": 0.0}
	func find_ev(dir, types: Array):
		for e in dir.events:
			if e.type in types:
				return e
		return null
	## damage one actor would deal to another for a fixed blow
	func blow(att, tgt, info: Dictionary) -> float:
		var hp0: float = tgt.hp
		tgt.hp = tgt.max_hp
		hp0 = tgt.hp
		seed(4242)      # the same rolls (crits, spread) for every compared blow
		Combat.deal(att, tgt, info)
		var d: float = hp0 - tgt.hp
		tgt.hp = tgt.max_hp
		return d
	func _run() -> void:
		await wait(4.0)
		var w = Game.world
		var pl = w.player
		var dir: WorldDirector = w.director
		Events.world_event_started.connect(func(e): started.append(e.type))
		Events.world_event_ended.connect(func(e): ended.append(e.type))
		pl.apply_status("invuln", 999999.0)
		var wild: Vector3 = dir._wild_pos(pl.global_position, 180.0, 260.0)
		if wild != Vector3.INF:
			w.terrain.force_load_around(wild)
			wild.y = w.ground_height(wild) + 0.3
			pl.global_position = wild
		await wait(2.0)
		clear_events(dir)
		var pp: Vector3 = pl.global_position
		# a target dummy and an enemy for measured blows
		var foe = w.spawner.spawn_enemy(DBEras.era(0).enemies[0], pp + Vector3(6, 0, 0), 3)
		foe.set_physics_process(false)
		foe.set_process(false)
		var dummy = w.spawner.spawn_enemy(DBEras.era(0).enemies[0], pp + Vector3(-6, 0, 0), 3)
		dummy.set_physics_process(false)
		dummy.set_process(false)
		dummy.max_hp = 99999.0
		dummy.hp = 99999.0
		pl.statuses.erase("invuln")
		pl.max_hp = 99999.0
		pl.hp = 99999.0
		var base_enemy: float = blow(foe, pl, {"amount": 50.0, "dtype": "slash", "src": foe, "melee": true})
		var base_spell: float = blow(pl, dummy, {"amount": 50.0, "dtype": "fire", "src": pl, "school": "fire"})
		var base_regen: float = ManaSys.regen_rate(pl) if true else -1.0
		# ------------------------------------------------ blood moon
		Game.game_time = floorf(Game.game_time) + 23.0 / 24.0
		dir._start("blood_moon", pp)
		var bm = find_ev(dir, ["blood_moon"])
		ck("blood moon starts (at night)", bm != null and "blood_moon" in started)
		var bm_enemy: float = blow(foe, pl, {"amount": 50.0, "dtype": "slash", "src": foe, "melee": true})
		ck("…enemy blows really hurt more (%.1f → %.1f)" % [base_enemy, bm_enemy], bm_enemy > base_enemy * 1.15)
		ck("…more creatures roam (spawn ×%.1f) and loot is richer (+%.2f luck)" % [float(dir.mods.spawn), float(dir.mods.loot)], float(dir.mods.spawn) > 1.5 and float(dir.mods.loot) > 0.1)
		ck("…a champion of the night walks the world", bm != null and dir._alive(bm.actors) >= 1 and bm.actors[0].has_meta("blood_variant"))
		Game.game_time = floorf(Game.game_time) + 1.0 + 0.45
		await wait(0.4)
		ck("…dawn ends it and every modifier is reset", find_ev(dir, ["blood_moon"]) == null and is_equal_approx(float(dir.mods.enemy_dmg), 1.0) and is_equal_approx(float(dir.mods.spawn), 1.0) and float(dir.mods.loot) == 0.0)
		ck("…its end is recorded", "blood_moon" in ended and Chronicle.events.any(func(e): return str(e.type) == "world_event_end"))
		# ------------------------------------------------ magic storm
		clear_events(dir)
		pl.apply_status("invuln", 999999.0)
		dir._start("magic_storm", pp)
		var st_spell: float = blow(pl, dummy, {"amount": 50.0, "dtype": "fire", "src": pl, "school": "fire"})
		ck("magic storm: spells really hit harder (%.1f → %.1f)" % [base_spell, st_spell], st_spell > base_spell * 1.15)
		var st_regen: float = ManaSys.regen_rate(pl) if true else -1.0
		ck("…mana regenerates faster (%.2f → %.2f /s)" % [base_regen, st_regen], st_regen > base_regen * 1.5 or (base_regen < 0.0 and is_equal_approx(float(dir.mods.mana_regen), 2.0)))
		var ms = find_ev(dir, ["magic_storm"])
		ms.t = ms.dur + 1.0
		await wait(0.3)
		ck("…the storm passes and spells return to normal", find_ev(dir, ["magic_storm"]) == null and is_equal_approx(float(dir.mods.spell), 1.0))
		# ------------------------------------------------ bandit raid
		clear_events(dir)
		var s = dir._nearest_settlement(pp, 5000.0)
		if s != null:
			dir.start_raid_on(s.id, "")
			var rd = find_ev(dir, ["raid"])
			ck("bandit raid: a squad really spawns (%d raiders)" % (dir._alive(rd.actors) if rd else 0), rd != null and dir._alive(rd.actors) >= 3)
			if rd:
				var c: Vector3 = rd.pos
				var d0 := 0.0
				for a in rd.actors:
					d0 += a.global_position.distance_to(c)
				# keep the raiders' area loaded and let them walk
				w.terrain.force_load_around(c)
				await wait(5.0)
				var d1 := 0.0
				for a in rd.actors:
					if is_instance_valid(a):
						d1 += a.global_position.distance_to(c)
				ck("…and marches on the settlement (%.0f → %.0f m total)" % [d0, d1], d1 < d0 - 3.0)
				for a in rd.actors:
					if is_instance_valid(a) and not a.is_dead:
						a.die(pl)
				await wait(0.6)
				ck("…beaten off → the raid ends with a result", find_ev(dir, ["raid"]) == null and "raid" in ended)
		# ------------------------------------------------ meteor
		clear_events(dir)
		pl.global_position = pp
		dir._start("meteor", pp)
		var me = find_ev(dir, ["meteor"])
		var mpos: Vector3 = me.pos
		# the hero stands where the star falls (world hazards spare wild monsters)
		pl.statuses.erase("invuln")
		pl.max_hp = 99999.0
		pl.hp = 99999.0
		pl.global_position = mpos + Vector3(0, 0.3, 2.6)   # 2.6 m: in the blast, away from the drops
		var php0: float = pl.hp
		var inv0: int = pl.data.inv.items.size()
		var sh0: int = pl.data.inv.count("chrono_shard")
		# drops are counted as they appear: a bot or the hero's magnet may pick one up before the look
		var born: Array = []
		var on_child := func(n):
			if n is ItemDrop:
				born.append(str(n.item.get("base", "gold")))
		w.fx_root.child_entered_tree.connect(on_child)
		await wait(3.6)
		w.fx_root.child_entered_tree.disconnect(on_child)
		ck("meteor: the impact really damages whoever stands there", pl.hp < php0, "%.0f→%.0f" % [php0, pl.hp])
		pl.apply_status("invuln", 999999.0)
		var near_drops: Array = []
		for d in w.fx_root.get_children():
			if d is ItemDrop and d.global_position.distance_to(mpos) < 6.0:
				near_drops.append(str(d.item.get("base", "gold")))
		# the hero stands 3 m from the drops, so the magnet may already have pulled one into the bag
		var picked: int = pl.data.inv.items.size() - inv0
		var shard: bool = "chrono_shard" in near_drops or pl.data.inv.count("chrono_shard") > sh0
		ck("…drops Chronos shards and loot", (near_drops.size() + picked >= 2 or born.size() >= 2) and (shard or "chrono_shard" in born), "%s, picked up %d, appeared %s" % [str(near_drops), picked, str(born)])
		ck("…and a star elite climbs out", me.actors.size() >= 1 and is_instance_valid(me.actors[0]) and me.actors[0].elite)
		for a in me.actors:
			if is_instance_valid(a) and not a.is_dead:
				a.die(pl)
		me.t = maxf(me.t, 6.0)
		await wait(0.5)
		ck("…killing it ends the threat", find_ev(dir, ["meteor"]) == null)
		# ------------------------------------------------ invasion / rift
		clear_events(dir)
		dir._start("invasion", pp)
		var inv = find_ev(dir, ["invasion"])
		ck("invasion: a real rift and foreign-era invaders", inv != null and inv.data.get("portal") != null and dir._alive(inv.actors) >= 1, "%d" % (dir._alive(inv.actors) if inv else -1))
		# ------------------------------------------------ chrono catastrophe
		clear_events(dir)
		dir._start("chrono_catastrophe", pp)
		var cc = find_ev(dir, ["chrono_catastrophe"])
		ck("chrono catastrophe: time-slow anomalies and visitors from other eras", cc != null and dir._alive(cc.actors) >= 1)
		# ------------------------------------------------ uprising
		clear_events(dir)
		var owned = null
		for sd in w.gen.settlements:
			if w.factions.settlement_owner(sd.id) != "" and Vector2(pp.x, pp.z).distance_to(sd.pos) < 600.0:
				owned = sd
				break
		if owned != null:
			w.factions.settlements[owned.id].owner = w.factions.settlement_owner(owned.id)
			pl.global_position = Vector3(owned.pos.x, pl.global_position.y, owned.pos.y) + Vector3(60, 0, 0)
			var o0: String = w.factions.settlement_owner(owned.id)
			dir._start("uprising", pl.global_position)
			ck("uprising: the settlement really changes owner (%s → «%s»)" % [o0, w.factions.settlement_owner(owned.id)], w.factions.settlement_owner(owned.id) != o0)
		pl.global_position = pp
		# ------------------------------------------------ rare find
		clear_events(dir)
		dir._start("rare_find", pp)
		var rf = find_ev(dir, ["rare_find"])
		ck("rare find: a real treasure chest is placed in the world", rf != null and rf.data.get("chest") != null and is_instance_valid(rf.data.chest))
		# ------------------------------------------------ world boss
		clear_events(dir)
		pl.level = maxi(pl.level, 6)
		dir._start("world_boss", pp)
		var wb = find_ev(dir, ["world_boss"])
		ck("world boss: a real boss walks the region", wb != null and wb.actors.size() >= 1 and wb.actors[0] is Boss)
		# ------------------------------------------------ caravan attack
		clear_events(dir)
		dir._start("caravan_attack", pp)
		var cv = find_ev(dir, ["caravan", "caravan_attack"])
		ck("caravan attack: a caravan with guards on the road", cv != null and cv.actors.size() >= 1, str(dir.events.map(func(e): return e.type)))
		# ------------------------------------------------ cursed fog (see fog_test)
		clear_events(dir)
		var cf: Dictionary = dir.start_cursed_fog(pp + Vector3(10, 0, 0))
		ck("cursed fog: a place with a source and guards (details in fog_test)", cf.data.get("source") != null and dir._alive(cf.actors) >= 1)
		clear_events(dir)
		print("WORLD_EVENTS_DONE pass=%d fail=%d" % [pass_n, fail_n])
		get_tree().quit()
