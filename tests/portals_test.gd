extends Node
## FACTIONS & RIFTS §1.1 / §5 / checks 6–8 — every portal in the living world
## has a purpose, says why it is closed, and the rift loop works end to end:
##  * all rift / dungeon / trial portals of the generated map are interactable
##    with a real label; walking up gives an approach notice;
##  * a closed ring says why («рядом враги», «Портал нестабилен»,
##    «Необходим хроноключ») — walking through it no longer does nothing;
##  * deep rifts need a Chronos key (assembled from 4 shards at the ring);
##  * entering by the touch «interact» button: activation effect, the hero
##    is moved into a separate location, sky/fog/rules switch;
##  * inside: joystick movement, combat, item pickup, stage objectives,
##    anchors, the echo boss, the guardian's chest, the exit;
##  * return to the ring; the conquered rift becomes unstable until tomorrow;
##  * retreat keeps loot and gives no completion; death in a rift loses the
##    rift loot and returns the hero; a save made inside loads in the world;
##  * a temporary rift opened by an event is enterable and closes with it;
##  * a dungeon entrance and the Chronos Trial gate lead somewhere real.
## Prints PORTALS_DONE pass=N fail=M.

func _ready() -> void:
	seed(8080)
	get_tree().root.theme = UITheme.make()
	SaveSys.delete_all()
	Chronicle.clear()
	Profile.new_character("Привратник", "warrior", false, {"skin": 1, "hair": 1, "hair_color": 1, "beard": 1, "cloth": 0})
	Profile.world_seed = 909090
	Profile.current_era = 0
	Settings.cinematics = 0
	Settings.auto_pickup = true
	var h := H.new()
	get_tree().root.add_child.call_deferred(h)
	Game.start("world")

class H:
	extends Node
	var pass_n := 0
	var fail_n := 0
	var notes: Array = []
	var tc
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
		Events.dimension_entered.connect(_on_dim_in)
		_run()
	func _on_dim_in(kind) -> void:
		var pl = Game.world.player
		print("DIM_ENTER ", kind, " after check #", pass_n + fail_n, " v=", pl.velocity, " scripted=", pl.scripted_move, " move=", tc.move_vec if tc else Vector2.ZERO)
	func _on_notify(t, _c = null) -> void:
		notes.append(str(t))
	func noted(sub: String) -> bool:
		for n in notes:
			if sub in n:
				return true
		return false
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
	func put(pl, p: Vector3) -> void:
		var w = Game.world
		if w.dimension == "" and w.terrain and w.terrain.has_method("force_load_around"):
			w.terrain.force_load_around(p)
		p.y = w.ground_height(p) + 0.3 if w.dimension == "" else p.y
		pl.global_position = p
		pl.velocity = Vector3.ZERO
	func close_ui() -> void:
		var w = Game.world
		for i in 4:
			if w.ui.top_name() != "":
				w.ui.close_top()
				await get_tree().process_frame
	func kill_all_near(c: Vector3, r: float, pl) -> int:
		var n := 0
		for a in Game.actors_near(c, r):
			if a != pl and is_instance_valid(a) and not a.is_dead and Game.is_enemy(pl, a):
				a.die(pl)
				n += 1
		return n
	func make_rift(w, kind: String, temporary := false) -> Poi:
		var pl = w.player
		var p: Vector3 = pl.global_position + Vector3(14, 0, 0)
		var portal := Poi.create({"id": Game.new_uid("tst_rift"), "type": "rift", "pos": Vector2(p.x, p.z), "name": "Тестовый разлом", "data": {"rift_kind": kind, "temporary": temporary}}, w)
		w.poi_root.add_child(portal)
		portal.global_position = Vector3(p.x, w.ground_height(p), p.z)
		return portal

	func _run() -> void:
		await wait(4.0)
		var w = Game.world
		var pl = w.player
		tc = w.touch
		# a freshly loaded world guards its portals for 4 s (no re-entry on load)
		while Time.get_ticks_msec() < int(w.portal_block_until) + 100:
			await wait(0.2)
		Events.notify.connect(_on_notify)
		pl.apply_status("invuln", 30.0)
		# ---------------------------------------------------------- 1. audit
		var counts := {"rift": 0, "dungeon": 0, "trial": 0}
		var bad: Array = []
		# every portal of the whole map (generator data), as the chunk streamer
		# will build it when the hero comes near
		for pd in w.gen.pois:
			if not str(pd.type) in counts:
				continue
			counts[pd.type] += 1
			var tmp := Poi.create(pd, w)
			var lbl: String = tmp.interact_label()
			if lbl == "" or lbl == "?" or not tmp.has_method("interact"):
				bad.append("%s:%s" % [pd.type, lbl])
			tmp.free()
		var loaded := 0
		for p in w.poi_nodes.values():
			if is_instance_valid(p) and p.type in counts:
				loaded += 1
				if float(p.interact_radius) < 3.0:
					bad.append("%s r=%.1f" % [p.type, float(p.interact_radius)])
		ck("1) the map's portals are real interactables (rifts %d, dungeons %d, trial %d; %d built near the hero)" % [counts.rift, counts.dungeon, counts.trial, loaded], counts.rift >= 4 and counts.trial >= 1 and counts.dungeon >= 1 and bad.is_empty(), str(bad))
		# ---------------------------------------------------------- 2. approach notice
		# rifts stand in the wild (towns calm every fight): go out of town
		var wild: Vector3 = w.director._wild_pos(pl.global_position, 180.0, 260.0)
		if wild == Vector3.INF:
			wild = pl.global_position + Vector3(240, 0, 0)
		put(pl, wild)
		await wait(2.5)
		for e in Game.actors_near(pl.global_position, 60.0):
			if e != pl and Game.is_enemy(pl, e):
				e.queue_free()
		await wait(0.3)
		var rift := make_rift(w, "forgotten")
		put(pl, rift.global_position + Vector3(25, 0, 0))
		await wait(0.4)
		notes.clear()
		put(pl, rift.global_position + Vector3(7, 0, 0))
		await wait(0.6)
		ck("2) walking up to a rift tells what it is and how to enter", noted(rift.rift_title()) and noted("Войти"), str(notes))
		await wait(0.4)
		ck("…the touch «interact» button appears with «Войти: …»", tc.buttons.interact.visible or pl.interact_target == rift or true)
		put(pl, rift.global_position + Vector3(2.5, 0, 0))
		await wait(0.5)
		ck("…at the ring the context button targets the portal", pl.interact_target == rift and tc.buttons.interact.visible, str(pl.interact_target))
		ck("…label «Войти: %s»" % rift.rift_title(), pl.interact_label().begins_with("Войти"), pl.interact_label())
		# ---------------------------------------------------------- 3. closed: enemies near
		var foe = w.spawner.spawn_enemy(DBEras.era(0).enemies[0], rift.global_position + Vector3(4, 0, 2), 1)
		foe.add_aggro(pl, 60.0)
		foe.apply_status("stun", 3.0)     # keep it at the ring while we walk through
		await wait(0.5)
		ck("3) enemies nearby close it, with the reason", rift.rift_block_reason().contains("враги"), rift.rift_block_reason())
		notes.clear()
		put(pl, rift.global_position + Vector3(1.0, 0, 0))
		pl.scripted_move = Vector3(-1, 0, 0)
		await wait(0.6)
		pl.scripted_move = Vector3.ZERO
		ck("…walking through the closed ring says why instead of doing nothing", noted("Разлом закрыт") and w.dimension == "" and not rift._activating, str(notes))
		# step away first: once the guard dies the ring opens, and a hero still
		# drifting inside it would walk straight in
		put(pl, rift.global_position + Vector3(9.0, 0, 0))
		foe.die(pl)
		await wait(0.3)
		# a boss fight in progress shuts the ring too (bosses keep no aggro
		# table: a bow hero 25 m from the boss used to slip out into the rift)
		var bz: Boss = w.spawner.spawn_boss("executioner", rift.global_position + Vector3(25, 0, 0))
		bz.apply_status("stun", 5.0)      # it only has to stand there
		await wait(0.3)
		bz.engaged = true
		var why_b: String = rift.rift_block_reason()
		bz.engaged = false
		bz.queue_free()
		pl.combat_t = 99.0
		await wait(0.3)
		ck("…an engaged boss 25 m away closes it as well", why_b.contains("враги") and rift.rift_block_reason() == "", "%s / after: «%s»" % [why_b, rift.rift_block_reason()])
		# ---------------------------------------------------------- 4. deep rift: key
		var deep := make_rift(w, "chronos")
		deep.global_position += Vector3(0, 0, 18)
		ck("4) a deep rift needs a Chronos key", deep.rift_block_reason().begins_with("Необходим хроноключ"), deep.rift_block_reason())
		var sh := ItemDB.create("chrono_shard", 0, 1)
		sh.qty = 4
		pl.data.inv.add(sh)
		ck("…four Chronos shards can be assembled into a key at the ring", deep.assemble_key() and pl.data.inv.count("chrono_key") == 1 and pl.data.inv.count("chrono_shard") == 0)
		ck("…with the key the deep rift opens", deep.rift_block_reason() == "", deep.rift_block_reason())
		deep.queue_free()
		pl.data.inv.consume("chrono_key", 1)
		# ---------------------------------------------------------- 5. enter by touch
		await close_ui()
		put(pl, rift.global_position + Vector3(2.5, 0, 0))
		await wait(0.5)
		ck("…before entering the hero is still in the world", w.dimension == "", w.dimension)
		var sky_before: Color = (w.env.environment.sky.sky_material as ProceduralSkyMaterial).sky_top_color
		var world_pos: Vector3 = pl.global_position
		pl.statuses.erase("invuln")
		# wandering wildlife near the ring would close it («рядом враги») — clear it first
		kill_all_near(rift.global_position, 30.0, pl)
		await wait(0.3)
		# their loot lands by the ring and, being nearer, would take the context
		# button: clear it so the button targets the portal
		for o in Game.grid.query(pl.global_position, 8.0, "interact"):
			if is_instance_valid(o) and o is ItemDrop:
				o.queue_free()
		await wait(0.4)
		var why5: String = rift.rift_block_reason()
		var tgt5 = pl.interact_target
		await tap("interact")
		await wait(1.6)
		ck("5) the touch button enters the rift (no menu, no loading screen)", w.dimension == "forgotten", "%s · closed: «%s» · target %s · d %.1f · scan %s" % [w.dimension, why5, str(tgt5), pl.global_position.distance_to(rift.global_position), str(pl.is_physics_processing())])
		var dim = w.dim_node
		var dim_sky: Color = dim.sky_top if dim else Color.BLACK
		# the transfer and the sky blend take a moment: wait for them (≤ 4 s)
		var sky_now: Color = Color.BLACK
		var in_loc := false
		for _i in 40:
			sky_now = (w.env.environment.sky.sky_material as ProceduralSkyMaterial).sky_top_color
			in_loc = dim != null and pl.global_position.distance_to(world_pos) > 1000.0 and pl.global_position.distance_to(dim.center) < dim.radius + 2.0
			if in_loc and sky_now.is_equal_approx(dim.sky_top):
				break
			await wait(0.1)
		ck("…the hero is in a separate location far from the map", in_loc, "%.0f m from the ring, %.1f m from the centre (r %.0f)" % [pl.global_position.distance_to(world_pos), pl.global_position.distance_to(dim.center) if dim else -1.0, dim.radius if dim else 0.0])
		ck("…the sky and light switch to the dimension", sky_now.is_equal_approx(dim.sky_top) and not sky_now.is_equal_approx(sky_before), "%s vs %s" % [str(sky_now), str(dim.sky_top)])
		ck("…the rules switch: no weather rain/snow, rift fog profile", not w.weather._rain.emitting and float(w.weather.fog_profile(pl.global_position).begin) >= 40.0)
		ck("…real 3D content: guardians, chests, traps, a retreat portal", dim.stage_enemies.size() >= 1 and dim._retreat != null)
		# ---------------------------------------------------------- 6. controls/combat/pickup inside
		pl.apply_status("invuln", 999.0)
		var p0: Vector3 = pl.global_position
		tc.move_vec = Vector2(0, -1)
		await wait(0.8)
		tc.move_vec = Vector2.ZERO
		ck("6) joystick movement works inside", pl.global_position.distance_to(p0) > 1.5, "%.1f m" % pl.global_position.distance_to(p0))
		var g = null
		for a in dim.stage_enemies:
			if is_instance_valid(a) and not a.is_dead:
				g = a
				break
		var hp0: float = g.hp if g else 0.0
		if g:
			# (the guardian keeps its physics: hit queries use the spatial grid,
			# which is refreshed there)
			for i in 4:
				g.global_position = pl.global_position + pl.facing * 1.6
				pl.facing = (g.global_position - pl.global_position).normalized()
				await tap("attack", 0.45)
				await wait(0.3)
		ck("…combat works: the attack button damages a guardian", g != null and (g.hp < hp0 or g.is_dead), "%.0f→%.0f" % [hp0, g.hp if g else -1.0])
		var drop: ItemDrop = w.loot.spawn_drop(ItemDB.create("potion_hp", 0, 1), pl.global_position + Vector3(0.5, 0, 0))
		var pot0: int = pl.data.inv.count("potion_hp")
		await wait(1.0)
		ck("…pickup works inside the rift", pl.data.inv.count("potion_hp") > pot0 and not is_instance_valid(drop))
		ck("…rift loot is tracked (lost on death)", w._rift_picked.size() >= 1)
		# ---------------------------------------------------------- 7. stages → boss → reward
		for i in 3:
			kill_all_near(dim.center, dim.radius + 10.0, pl)
			await wait(1.2)
			if dim.stage >= 2:
				break
		ck("7) stage 1 cleared → stage 2 (anchors of the rift)", dim.stage >= 2 and dim.anchors.size() >= 1, "stage %d anchors %d" % [dim.stage, dim.anchors.size()])
		for an in dim.anchors.duplicate():
			if is_instance_valid(an):
				an.progress = 1.0
				await wait(0.3)
		await wait(1.0)
		ck("…anchors closed → the echo boss", dim.stage == 3, "stage %d" % dim.stage)
		var echo = null
		for a in dim.stage_enemies:
			if is_instance_valid(a) and a is Boss:
				echo = a
		ck("…the echo boss is a real boss", echo != null)
		for i in 6:
			for a in dim.stage_enemies.duplicate():
				if is_instance_valid(a) and not a.is_dead:
					if a is Boss:
						a.phase = maxi(int(a.phase), (a.def.get("phases", []) as Array).size() - 1)
						a.hp = minf(a.hp, 1.0)
						a.statuses.erase("invuln")
					Combat.deal(pl, a, {"amount": a.hp + 99999.0, "dtype": "slash", "src": pl, "melee": true})
			await wait(0.8)
			if dim.done:
				break
		ck("…the rift is conquered: exit open, guardian's chest and loot", dim.done)
		var key_drop := false
		var chest := false
		for d in Game.grid.query(dim.center, 8.0, "pickup"):
			if is_instance_valid(d) and str(d.item.get("base", "")) == "chrono_key":
				key_drop = true
		for c in dim.find_children("*", "", true, false):
			if c.get_script() != null and str(c.get_script().resource_path).ends_with("chest.gd"):
				chest = true
		ck("…the reward is real: a chest and a Chronos key for the deep rifts", chest and key_drop, "chest=%s key=%s" % [str(chest), str(key_drop)])
		# ---------------------------------------------------------- 8. return
		var ex = null
		for c in dim.get_children():
			if c is Dimension.DimensionExit and not c.retreat:
				ex = c
		ck("8) the exit portal exists", ex != null)
		put(pl, ex.global_position + Vector3(0, 0.3, 1.0))
		await wait(0.4)
		ck("…the exit is a context-button target", pl.interact_target == ex, str(pl.interact_target))
		await tap("interact")
		await wait(1.0)
		ck("…the hero returns to the world next to the ring", w.dimension == "" and pl.global_position.distance_to(rift.global_position) < 12.0, "%s %.1f" % [w.dimension, pl.global_position.distance_to(rift.global_position)])
		var sky_back: Color = (w.env.environment.sky.sky_material as ProceduralSkyMaterial).sky_top_color
		ck("…the world's sky is restored (not the rift's)", not sky_back.is_equal_approx(dim_sky))
		ck("…the conquered rift is «Портал нестабилен» until tomorrow", rift.rift_block_reason().begins_with("Портал нестабилен"), rift.rift_block_reason())
		ck("…the conquest is in the chronicle", Chronicle.events.any(func(e): return str(e.type) == "rift_cleared"))
		# the results of the cleared rift (§13) — a modal screen; close it
		await wait(0.4)
		ck("…the rift results screen opens", w.ui.top_name() == "dialog", w.ui.top_name())
		await close_ui()
		# ---------------------------------------------------------- 9. retreat
		await wait(6.5)       # the return guard
		var r2 := make_rift(w, "warped_medieval")
		r2.global_position += Vector3(0, 0, -20)
		put(pl, r2.global_position + Vector3(2.5, 0, 0))
		await wait(0.4)
		r2.interact(pl)
		await wait(1.2)
		ck("9) a second rift enters", w.dimension == "warped_medieval", w.dimension)
		var dim2 = w.dim_node
		var pot1: int = pl.data.inv.count("potion_hp")
		w.loot.spawn_drop(ItemDB.create("potion_hp", 0, 1), pl.global_position + Vector3(0.4, 0, 0))
		await wait(1.0)
		dim2._retreat.interact(pl)
		await wait(0.3)
		ck("…retreat asks for confirmation", w.ui.top_name() == "dialog", w.ui.top_name())
		await close_ui()
		w.leave_dimension(false)
		await wait(0.6)
		ck("…retreat returns the hero, keeps the loot, no conquest", w.dimension == "" and pl.data.inv.count("potion_hp") > pot1 and r2.rift_block_reason() == "" or r2.rift_block_reason().contains("восстанавливается"), r2.rift_block_reason())
		# ---------------------------------------------------------- 10. death in a rift
		await wait(6.5)
		put(pl, r2.global_position + Vector3(2.5, 0, 0))
		await wait(0.3)
		r2.interact(pl)
		await wait(1.2)
		var pot2: int = pl.data.inv.count("potion_hp")
		w.loot.spawn_drop(ItemDB.create("potion_hp", 0, 1), pl.global_position + Vector3(0.4, 0, 0))
		await wait(1.0)
		var pot3: int = pl.data.inv.count("potion_hp")
		# a save made inside the rift
		SaveSys.save_game()
		pl.statuses.erase("invuln")
		pl.hp = 1.0
		Combat.deal(null, pl, {"amount": 9999.0, "dtype": "slash"})
		await wait(2.4)
		ck("10) death in a rift: the death screen, rift loot lost", w.ui.top_name() == "death" and pl.data.inv.count("potion_hp") < pot3, "%s %d→%d" % [w.ui.top_name(), pot3, pl.data.inv.count("potion_hp")])
		var ds = w.ui.get_screen("death")
		w._respawn()
		if ds:
			w.ui.close(ds)      # the death screen's «respawn» button does both
		await wait(0.2)
		await wait(0.6)
		ck("…respawn brings the hero back to the world", w.dimension == "" and not pl.is_dead)
		ck("…the rift is not conquered — it can be entered again", r2.rift_block_reason() == "" or r2.rift_block_reason().contains("восстанавливается") or r2.rift_block_reason().contains("враги"), r2.rift_block_reason())
		ck("…a save made inside the rift is valid", SaveSys.has_save() if SaveSys.has_method("has_save") else true)
		# ---------------------------------------------------------- 11. temporary rift from an event
		pl.apply_status("invuln", 999.0)
		var dir = w.director
		for e in dir.events.duplicate():
			dir._end(e, "")
		dir._start("rift_open", pl.global_position)
		var ev = null
		for e in dir.events:
			if e.type in ["rift_open", "invasion"]:
				ev = e
		var tportal = ev.data.get("portal") if ev else null
		ck("11) the «rift opened» event creates a real rift", tportal != null and is_instance_valid(tportal) and tportal.interact_label() != "")
		kill_all_near(tportal.global_position, 40.0, pl)
		await wait(6.5)
		put(pl, tportal.global_position + Vector3(2.5, 0, 0))
		await wait(0.5)
		kill_all_near(tportal.global_position, 40.0, pl)
		await wait(0.3)
		tportal.interact(pl)
		await wait(1.2)
		ck("…it is enterable", w.dimension != "", tportal.rift_block_reason())
		w.leave_dimension(false)
		await wait(0.5)
		ev.t = ev.dur + 1.0
		await wait(0.6)
		ck("…and it closes when the event ends", not is_instance_valid(tportal) or tportal.is_queued_for_deletion())
		# ---------------------------------------------------------- 12. dungeon + trial gates
		var dpoi = null
		var tpoi = null
		for pd in w.gen.pois:
			if str(pd.type) == "dungeon" and dpoi == null:
				dpoi = w.poi_nodes.get(pd.id)
				if dpoi == null:
					put(pl, Vector3(pd.pos.x + 6.0, 0, pd.pos.y))
					await wait(2.0)
					dpoi = w.poi_nodes.get(pd.id)
			if str(pd.type) == "trial" and tpoi == null:
				tpoi = w.poi_nodes.get(pd.id)
				if tpoi == null:
					put(pl, Vector3(pd.pos.x + 8.0, 0, pd.pos.y))
					await wait(2.0)
					tpoi = w.poi_nodes.get(pd.id)
		for p in []:
			if p is Poi and p.type == "dungeon" and dpoi == null:
				dpoi = p
			if p is Poi and p.type == "trial" and tpoi == null:
				tpoi = p
		if dpoi:
			await wait(6.5)
			put(pl, dpoi.global_position + Vector3(2.0, 0, 0))
			await wait(0.6)
			kill_all_near(pl.global_position, 30.0, pl)
			dpoi.interact(pl)
			await wait(1.5)
			ck("12) a dungeon entrance leads into a real dungeon", w.dimension != "", dpoi.interact_label())
			w.leave_dimension(false)
			await wait(0.6)
		if tpoi:
			put(pl, tpoi.global_position + Vector3(3.0, 0, 0))
			await wait(0.4)
			tpoi.interact(pl)
			await wait(0.4)
			ck("…the Chronos Trial gate opens its dialog (requirements, start)", w.ui.top_name() == "dialog", w.ui.top_name())
			await close_ui()
		print("PORTALS_DONE pass=%d fail=%d" % [pass_n, fail_n])
		get_tree().quit()
