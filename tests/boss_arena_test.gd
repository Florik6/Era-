extends Node
## FACTIONS & RIFTS §5–§6 + control checks 6–10: rifts and arena-changing bosses.
##  * the full loop in all five rift dimensions: enter → guardians →
##    anchors → echo boss → chest/key reward → exit back to the ring;
##  * the Archmage at 60 % speaks, tears a portal and the fight moves into
##    his realm with a new phase; beaten there → exit and a bigger reward;
##  * a wounded caster boss runs to an escape portal (no instant vanish):
##    caught on the way → no portal; through it → the ring stays open,
##    «Преследовать» by the touch button → the chase arena with the still
##    wounded boss → a chase bonus; not followed → the boss has escaped.
## Prints BOSS_ARENA_DONE pass=N fail=M.

func _ready() -> void:
	seed(7272)
	get_tree().root.theme = UITheme.make()
	SaveSys.delete_all()
	Chronicle.clear()
	Profile.new_character("Охотник", "warrior", false, {"skin": 1, "hair": 1, "hair_color": 1, "beard": 1, "cloth": 0})
	Profile.world_seed = 727272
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
	var tc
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
		Events.notify.connect(func(t, _c = null): notes.append(str(t)))
		_run()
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
	func put(p: Vector3) -> void:
		if w.dimension == "" and w.terrain and w.terrain.has_method("force_load_around"):
			w.terrain.force_load_around(p)
		if w.dimension == "":
			p.y = w.ground_height(p) + 0.3
		pl.global_position = p
		pl.velocity = Vector3.ZERO
	func close_ui() -> void:
		for i in 6:
			if w.ui.top_name() != "":
				w.ui.close_top()
				await get_tree().process_frame
	func wild() -> Vector3:
		return w.director._wild_or_ring(pl.global_position, 60.0, 120.0)
	func kill_foes(c: Vector3, r: float) -> void:
		for a in Game.actors_near(c, r):
			if a != pl and is_instance_valid(a) and not a.is_dead and Game.is_enemy(pl, a) and not (a is Boss):
				a.die(pl)
	func make_rift(kind: String) -> Poi:
		var p: Vector3 = pl.global_position + Vector3(10, 0, 0)
		var portal := Poi.create({"id": Game.new_uid("tst_rift"), "type": "rift", "pos": Vector2(p.x, p.z), "name": "Тестовый разлом", "data": {"rift_kind": kind}}, w)
		w.poi_root.add_child(portal)
		portal.global_position = Vector3(p.x, w.ground_height(p), p.z)
		return portal
	func drops_near(p: Vector3, r: float) -> int:
		var n := 0
		for d in w.fx_root.get_children():
			if is_instance_valid(d) and d is ItemDrop and d.global_position.distance_to(p) < r:
				n += 1
		return n

	func _run() -> void:
		await wait(4.0)
		w = Game.world
		pl = w.player
		tc = w.touch
		while Time.get_ticks_msec() < int(w.portal_block_until) + 100:
			await wait(0.2)
		pl.apply_status("invuln", 999999.0)
		# ---------------------------------------------------------- 1. five rifts, full loop
		var looped: Array = []
		for kind in ["forgotten", "warped_medieval", "mechanical", "chronos", "future_rift"]:
			await close_ui()
			put(wild())
			await wait(0.6)
			var rift := make_rift(kind)
			if rift.needs_key():
				var key := ItemDB.create("chrono_key", 0, 1)
				pl.data.inv.add(key)
			await wait(0.3)
			# after leaving a dimension the portals rest for a few seconds (no accidental re-entry)
			while Time.get_ticks_msec() < int(w.portal_block_until) + 100:
				await wait(0.2)
			put(rift.global_position + Vector3(2.5, 0, 0))
			await wait(0.6)
			var ring_pos: Vector3 = rift.global_position
			await tap("interact")
			await wait(1.8)
			var dim = w.dim_node
			var ok_in: bool = w.dimension == kind and dim != null
			var stages := 0
			var echo := false
			if ok_in:
				for i in 40:
					if dim.done:
						break
					if dim.stage == 2 and not dim.anchors.is_empty():
						for an in dim.anchors:
							if is_instance_valid(an):
								an.progress = 1.01
					for a in dim.stage_enemies:
						if is_instance_valid(a) and not a.is_dead:
							if a is Boss:
								echo = true
							a.die(pl)
					stages = maxi(stages, dim.stage)
					await wait(0.6)
			var exit_ok := false
			if ok_in and dim.done:
				dim.finish_and_leave()
				await wait(1.0)
				exit_ok = w.dimension == "" and pl.global_position.distance_to(ring_pos) < 12.0
			var rec := "%s: in=%s stages=%d echo=%s done=%s back=%s" % [kind, str(ok_in), stages, str(echo), str(dim.done if dim else false), str(exit_ok)]
			if ok_in and stages >= 3 and echo and exit_ok:
				looped.append(kind)
			else:
				print("  ", rec)
			rift.queue_free()
		ck("1) the full rift loop works in all five dimensions %s (control checks 6–8)" % str(looped), looped.size() == 5)
		# ---------------------------------------------------------- 2. Archmage changes the arena
		await close_ui()
		put(wild())
		await wait(0.8)
		notes.clear()
		var b: Boss = w.spawner.spawn_boss("archmage", pl.global_position + Vector3(0, 0, 7))
		ck("2) the Archmage is in the world", b != null)
		b.add_aggro(pl, 120.0)
		if b.brain:
			b.brain.dormant = 0.0
		await wait(0.5)
		b.hp = b.max_hp * 0.58
		var moved := false
		for i in 40:
			await wait(0.25)
			if w.dimension == "distorted":
				moved = true
				break
		ck("…at 60%% he speaks before acting", noted("Архимаг") and noted("закон"), str(notes.slice(-4)))
		ck("…the fight moves to a new arena: «Искажённое измерение» (control check 9)", moved, w.dimension)
		var dim2 = w.dim_node
		ck("…the boss is in the arena with the hero", moved and is_instance_valid(b) and b.global_position.distance_to(dim2.center) < dim2.radius and pl.global_position.distance_to(dim2.center) < dim2.radius + 2.0)
		ck("…a new phase starts there (phase %d)" % b.phase, b.phase >= 1)
		var drops0 := drops_near(b.global_position, 20.0)
		notes.clear()
		b.die(pl)
		await wait(0.8)
		if dim2 != null:
			ck("…beaten in his realm: the exit opens", dim2.done)
			ck("…the reward is bigger for the arena fight (control check 10)", noted("Награда за бой в измерении босса") and drops_near(b.global_position if is_instance_valid(b) else dim2.center, 30.0) > drops0 + 6)
			dim2.finish_and_leave()
		else:
			ck("…beaten in his realm (no arena)", false)
		await wait(1.0)
		ck("…and the hero is back in the world", w.dimension == "")
		# ---------------------------------------------------------- 3. escape portal: caught on the way
		await close_ui()
		put(wild())
		await wait(0.8)
		var b2: Boss = w.spawner.spawn_boss("archmage", pl.global_position + Vector3(0, 0, 6))
		b2.phase = 2
		b2.hp = b2.max_hp * 0.12
		b2.brain.target = pl
		b2.brain._escape()
		var ep = b2.get_meta("flee_portal") if b2.has_meta("flee_portal") else null
		ck("3) a wounded caster tears an escape portal open", ep != null and is_instance_valid(ep))
		var d0: float = b2.global_position.distance_to(ep.global_position)
		var p0: Vector3 = b2.global_position
		var maxstep := 0.0
		var last: Vector3 = p0
		for i in 8:
			await get_tree().physics_frame
			maxstep = maxf(maxstep, b2.global_position.distance_to(last))
			last = b2.global_position
		ck("…he RUNS to it (no instant vanish: max step %.2f m/frame)" % maxstep, b2.global_position.distance_to(ep.global_position) < d0 and maxstep < 1.0 and b2.visible)
		b2.die(pl)
		await wait(0.5)
		ck("…cut down on the way: the portal collapses, nothing to chase", not is_instance_valid(ep) and w.dimension == "")
		# ---------------------------------------------------------- 4. escape portal: chase
		await close_ui()
		put(wild())
		await wait(0.8)
		var b3: Boss = w.spawner.spawn_boss("archmage", pl.global_position + Vector3(0, 0, 6))
		b3.phase = 2
		b3.hp = b3.max_hp * 0.12
		var hp3: float = b3.hp
		b3.brain.target = pl
		b3.brain._escape()
		var ep3 = b3.get_meta("flee_portal")
		for i in 40:
			await wait(0.25)
			if not is_instance_valid(ep3) or ep3.state == "open":
				break
		ck("4) the boss steps through; the ring stays open to follow", is_instance_valid(ep3) and ep3.state == "open" and not b3.visible)
		hp3 = ep3.hp_kept if is_instance_valid(ep3) else hp3
		put(ep3.global_position + Vector3(2.0, 0, 0))
		await wait(0.5)
		ck("…the touch button offers «Преследовать»", pl.interact_target == ep3 and pl.interact_label().begins_with("Преследовать"), pl.interact_label())
		await tap("interact")
		await wait(1.6)
		ck("…the chase leads into a separate arena", w.dimension == "pursuit")
		ck("…the boss is there, still wounded (%.0f / %.0f)" % [b3.hp if is_instance_valid(b3) else -1.0, hp3], is_instance_valid(b3) and b3.visible and absf(b3.hp - hp3) < 1.0 and b3.hp <= b3.max_hp * 0.25 and b3.global_position.distance_to(w.dim_node.center) < w.dim_node.radius)
		notes.clear()
		b3.die(pl)
		await wait(0.8)
		ck("…won chase: a chase bonus", noted("погоню"))
		w.dim_node.finish_and_leave()
		await wait(1.0)
		ck("…back in the world next to where the portal was", w.dimension == "")
		# ---------------------------------------------------------- 5. not followed → escaped
		await close_ui()
		put(wild())
		await wait(0.8)
		var b4: Boss = w.spawner.spawn_boss("archmage", pl.global_position + Vector3(0, 0, 6))
		b4.phase = 2
		b4.hp = b4.max_hp * 0.12
		b4.brain.target = pl
		var esc0: int = int(Game.world_state.bosses.get("archmage", {}).get("escaped", 0))
		b4.brain._escape()
		var ep4 = b4.get_meta("flee_portal")
		for i in 40:
			await wait(0.25)
			if not is_instance_valid(ep4) or ep4.state == "open":
				break
		ep4.t = EscapePortal.OPEN_TIME + 0.1
		await wait(0.4)
		ck("5) nobody follows: the portal collapses and the boss has escaped (remembered)", not is_instance_valid(ep4) and not is_instance_valid(b4) and int(Game.world_state.bosses.get("archmage", {}).get("escaped", 0)) == esc0 + 1)
		print("BOSS_ARENA_DONE pass=%d fail=%d" % [pass_n, fail_n])
		get_tree().quit()
