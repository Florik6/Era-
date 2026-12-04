extends Node
## WORLD MIND 2.0 §35-X — what the global AI costs per frame.
## Times every World Mind step in isolation (µs per call) in a busy spot
## (a gang, townsfolk-like villagers, two active hunts, a live trial), works
## out the cost per second from how often each step really runs, and
## compares the mean frame time with World Mind on and off over the same
## scene. Headless desktop numbers: a relative measure, not a phone's FPS.

func _ready() -> void:
	seed(4242)
	SaveSys.delete_all()
	Profile.new_character("Замер", "mage", false, {"skin": 1, "hair": 1, "hair_color": 1, "beard": 0, "cloth": 0})
	Profile.world_seed = 424242
	Profile.current_era = 0
	Settings.cinematics = 0
	Settings.wm_hunt = "on"
	var h := H.new()
	get_tree().root.add_child.call_deferred(h)
	Game.start("world")

class H:
	extends Node
	var w
	var pl
	var wm

	func wait(s: float) -> void:
		await get_tree().create_timer(s, true, false, true).timeout

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		_run()

	func ground(p: Vector3) -> Vector3:
		if w.terrain and w.terrain.has_method("force_load_around"):
			w.terrain.force_load_around(p)
		p.y = w.ground_height(p)
		return p

	func timeit(nm: String, n: int, f: Callable, per_sec: float) -> float:
		var t0 := Time.get_ticks_usec()
		for i in n:
			f.call()
		var us: float = float(Time.get_ticks_usec() - t0) / float(n)
		print("WMPERF %-28s %8.1f µs/call  × %5.2f/s = %7.1f µs/s" % [nm, us, per_sec, us * per_sec])
		return us * per_sec

	func frame_ms(secs: float) -> Dictionary:
		var frames := 0
		var t0 := Time.get_ticks_usec()
		var worst := 0.0
		var last := t0
		while Time.get_ticks_usec() - t0 < int(secs * 1e6):
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			worst = maxf(worst, float(now - last) / 1000.0)
			last = now
			frames += 1
		var mean: float = float(Time.get_ticks_usec() - t0) / 1000.0 / maxf(1.0, float(frames))
		return {"mean": mean, "worst": worst, "frames": frames}

	func _run() -> void:
		await wait(1.0)
		while Game.world == null or Game.world.player == null or WorldMind.inst == null:
			await wait(0.2)
		w = Game.world
		pl = w.player
		await wait(2.0)
		wm = WorldMind.inst
		wm.director_on = false
		pl.apply_status("invuln", 999999.0)
		var base: Vector3 = pl.global_position + Vector3(0, 0, 40)
		# a busy spot: a gang that decides, villagers who may witness, hunts on the road
		var gang: Array = []
		for i in 5:
			var e = w.spawner.spawn_enemy("bandit", ground(base + Vector3(3.0 * i, 0, 0)), pl.level)
			if e:
				gang.append(e)
		for i in 20:
			w.spawner.spawn_villager({"id": "", "owner": ""}, ground(pl.global_position + Vector3(randf_range(-25, 25), 0, randf_range(-25, 25))), "villager")
		wm.g.hunt_last = -99.0
		wm.hunt.open_contract("mercs", "fame", "m19")
		wm.hunt.open_contract("tracker", "fame", "m19")
		for i in 6:
			wm.deed("boss", pl.global_position, 1.0, "замер")
		await wait(1.0)
		print("WMPERF actors near hero: %d, hunts %d, rumours %d" % [Game.actors_near(pl.global_position, 60.0).size(), wm.hunt.active_count(), wm.loc.rumours.size()])
		var total := 0.0
		var c: Dictionary = wm.context()
		total += timeit("observe (pace, fight state)", 400, func(): wm._observe(), 4.0)
		total += timeit("events tick", 400, func(): wm._tick_events(0.25), 4.0)
		total += timeit("cores tick (groups, trials)", 400, func(): wm.cores.tick(0.25), 4.0)
		total += timeit("divine tick", 400, func(): wm.divine.tick(0.25), 4.0)
		total += timeit("power evaluation", 200, func(): wm.evaluate_power(), 1.0 / 6.0)
		total += timeit("rumours delivery", 200, func(): wm._deliver_rumours(), 0.5)
		total += timeit("hunt world tick", 200, func(): wm.hunt.tick_world(2.0), 0.5)
		total += timeit("context()", 200, func(): wm.context(), 0.2)
		total += timeit("choose() over 100 scenarios", 100, func(): wm.choose(c), 0.2)
		var ids: Array = gang.map(func(x): return x)
		timeit("decide_group (one-off)", 50, func(): wm.cores.decide_group(ids), 0.0)
		print("WMPERF TOTAL ≈ %.0f µs per second of play = %.3f ms/s (%.3f %% of a 60 fps frame budget)" % [total, total / 1000.0, total / 1000.0 / 1000.0 * 100.0])
		# whole frames with World Mind on and off, same scene
		await wait(1.0)
		var on1 := await frame_ms(8.0)
		wm.set_process(false)
		var off := await frame_ms(8.0)
		wm.set_process(true)
		var on2 := await frame_ms(8.0)
		print("WMPERF frames: on %.2f ms (worst %.1f) · off %.2f ms (worst %.1f) · on again %.2f ms (worst %.1f)" % [on1.mean, on1.worst, off.mean, off.worst, on2.mean, on2.worst])
		print("WMPERF memory: static %.1f MB, objects %d, nodes %d" % [Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
		var sz := JSON.stringify(Profile.world_mind).length() + JSON.stringify(Game.world_state.get("world_mind", {})).length()
		print("WMPERF save footprint: %.1f KB (profile + world)" % (sz / 1024.0))
		print("WMPERF_DONE")
		get_tree().quit()
