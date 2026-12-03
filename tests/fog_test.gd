extends Node
## FACTIONS & RIFTS §1.3 — fog. Runs in the living world:
##  * three modes (off / light / standard): nothing within the camera's
##    clear radius is fogged, the far edge never goes above the mode's cap;
##  * every weather, day and night, in each era;
##  * fog changes smoothly (no jump when the weather or the mode changes);
##  * mystic (cursed) fog is local: thick only inside its zone, threats
##    within 15 m stay fully visible, outside the zone the world is normal;
##  * the «Проклятый туман» event: zone + source + guards, dispelling it
##    ends the event early with a reward, the zone disappears.
## With a renderer (xvfb) it also saves real frames of each case to
## FOG_SHOTS (an enemy stands 12 m and 30 m from the hero).
## Prints FOG_DONE pass=N fail=M.

func _ready() -> void:
	seed(4242)
	get_tree().root.theme = UITheme.make()
	SaveSys.delete_all()
	Chronicle.clear()
	Profile.new_character("Туманник", "warrior", false, {"skin": 1, "hair": 1, "hair_color": 1, "beard": 1, "cloth": 0})
	Profile.world_seed = 515151
	Profile.current_era = int(OS.get_environment("FOG_ERA")) if OS.get_environment("FOG_ERA") != "" else 0
	Settings.cinematics = 0
	Settings.fog_enabled = true
	Settings.fog_level = 2
	var h := H.new()
	get_tree().root.add_child.call_deferred(h)
	Game.start("world")

class H:
	extends Node
	var pass_n := 0
	var fail_n := 0
	var shots := ""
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
		shots = OS.get_environment("FOG_SHOTS")
		_run()
	func shot(nm: String) -> void:
		if shots == "" or DisplayServer.get_name() == "headless":
			return
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(shots.path_join("fog_%s.png" % nm))
	func set_mode(m: int) -> void:
		Settings.fog_level = m
		Settings.fog_enabled = m > 0
		Events.settings_changed.emit()
	func _run() -> void:
		await wait(4.0)
		var w = Game.world
		var wt: Weather = w.weather
		var env: Environment = w.env.environment
		var pl = w.player
		ck("the world has weather and an environment", wt != null and env != null and pl != null)
		pl.apply_status("invuln", 999999.0)      # a death screen would pause the world
		wt.auto_cycle = false
		# a dummy enemy 12 m and another 30 m in front (for the frames)
		var near_e = w.spawner.spawn_enemy(DBEras.era(Profile.current_era).enemies[0], pl.global_position + pl.facing * 12.0, 1)
		var far_e = w.spawner.spawn_enemy(DBEras.era(Profile.current_era).enemies[0], pl.global_position + pl.facing * 30.0, 1)
		for e in [near_e, far_e]:
			if e:
				e.set_physics_process(false)
				e.set_process(false)
		# ---- 1. modes × weather × day/night
		var caps := {1: Weather.MODE_CAP[1], 2: Weather.MODE_CAP[2]}
		var worst := {1: 0.0, 2: 0.0}
		var bad_near: Array = []
		var bad_cap: Array = []
		for night in [false, true]:
			Game.game_time = floorf(Game.game_time) + (23.0 / 24.0 if night else 0.45)
			for m in [1, 2]:
				set_mode(m)
				for kind in Weather.KINDS:
					wt.set_weather(kind, 999.0)
					var prof: Dictionary = wt.fog_profile(pl.global_position)
					# the camera is 10–25 m from the hero: nothing is fogged up to 30 m
					var a30 := Weather.fog_amount(prof, 30.0)
					var a60 := Weather.fog_amount(prof, 60.0)
					worst[m] = maxf(float(worst[m]), float(prof.max))
					if a30 > 0.0001:
						bad_near.append("%s/%d/%s=%.3f" % [kind, m, "n" if night else "d", a30])
					if float(prof.max) > float(caps[m]) + 0.0001 or a60 > 0.12:
						bad_cap.append("%s/%d=%.2f(60м %.2f)" % [kind, m, float(prof.max), a60])
		ck("1) no fog at all within 30 m of the camera — hero, nearby enemies, roads (every weather, both modes, day and night)", bad_near.is_empty(), str(bad_near))
		ck("…far edge capped: standard ≤ %.2f, light ≤ %.2f; at 60 m ≤ 12%%" % [caps[2], caps[1]], bad_cap.is_empty(), str(bad_cap))
		ck("…light mode is clearly thinner than standard (%.2f vs %.2f)" % [worst[1], worst[2]], float(worst[1]) <= float(worst[2]) * 0.55)
		Game.game_time = floorf(Game.game_time) + 0.45
		set_mode(0)
		wt.set_weather("fog", 999.0)
		await wait(0.3)
		ck("…«Выключен» really switches the fog off", not env.fog_enabled and float(wt.fog_profile(pl.global_position).max) == 0.0)
		await shot("off_fogweather")
		# ---- 2. depth mode, real environment values
		set_mode(2)
		wt.set_weather("clear", 999.0)
		await wait(6.0)
		ck("2) the environment uses depth fog with a clear radius (begin %.0f m)" % env.fog_depth_begin, env.fog_mode == Environment.FOG_MODE_DEPTH and env.fog_depth_begin >= 30.0)
		await shot("standard_clear")
		# ---- 3. smooth change
		var d0: float = env.fog_density
		wt.set_weather("fog", 999.0)
		await get_tree().process_frame
		await get_tree().process_frame
		var d1: float = env.fog_density
		var tgt: float = float(wt.fog_profile(pl.global_position).max)
		ck("3) a weather change does not jump: after 2 frames %.3f → %.3f (target %.3f)" % [d0, d1, tgt], absf(d1 - d0) < absf(tgt - d0) * 0.25)
		await wait(8.0)
		ck("…and settles on the new value within seconds (%.3f)" % env.fog_density, absf(env.fog_density - tgt) < 0.03)
		await shot("standard_fogweather")
		set_mode(1)
		await wait(6.0)
		await shot("light_fogweather")
		set_mode(2)
		wt.set_weather("clear", 999.0)
		await wait(6.0)
		# ---- 4. mystic fog is local
		var dir: WorldDirector = w.director
		for e in dir.events.duplicate():
			dir._end(e, "")
		var center: Vector3 = pl.global_position + pl.facing * 4.0
		var ev: Dictionary = dir.start_cursed_fog(center)
		ck("4) «Проклятый туман» starts as a place: a zone of %.0f m" % float(ev.data.zone_r), wt.mystic_zones.has(str(ev.id)))
		var src = ev.data.get("source")
		ck("…with a source in its heart (interactable)", src != null and is_instance_valid(src) and src.interact_label() != "")
		ck("…guarded by creatures of the fog", dir._alive(ev.actors) >= 2, "%d" % dir._alive(ev.actors))
		await wait(6.0)
		var prof_in: Dictionary = wt.fog_profile(pl.global_position)
		ck("…inside the zone the fog is thicker (max %.2f, begin %.0f m)" % [float(prof_in.max), float(prof_in.begin)], float(prof_in.mystic) > 0.9 and float(prof_in.max) > Weather.MODE_CAP[2])
		ck("…but threats within 15 m stay fully visible, at 25 m ≤ 10%% (%.3f)" % Weather.fog_amount(prof_in, 25.0), Weather.fog_amount(prof_in, 15.0) <= 0.0001 and Weather.fog_amount(prof_in, 25.0) <= 0.1)
		ck("…the event really changes the world there: creatures ×1.6 while the hero is inside", is_equal_approx(float(dir.mods.spawn), 1.6))
		await shot("mystic_inside")
		# leave the zone
		var away: Vector3 = center + Vector3(150, 0, 0)
		away.y = w.ground_height(away) + 0.3
		pl.global_position = away
		await wait(0.6)
		var dens_leave: float = env.fog_density
		await wait(7.0)
		var prof_out: Dictionary = wt.fog_profile(pl.global_position)
		ck("…150 m away the fog is the normal one again (mystic %.2f, max %.2f)" % [float(prof_out.mystic), float(prof_out.max)], float(prof_out.mystic) == 0.0 and float(prof_out.max) <= Weather.MODE_CAP[2])
		ck("…the fog thins out smoothly, not instantly (%.3f → %.3f)" % [dens_leave, env.fog_density], dens_leave > env.fog_density + 0.02)
		ck("…and outside the zone the world spawns as usual (×1)", is_equal_approx(float(dir.mods.spawn), 1.0))
		await shot("mystic_outside")
		# ---- 5. dispel the source
		var back: Vector3 = center + Vector3(2.0, 0, 0)
		back.y = w.ground_height(back) + 0.3
		pl.global_position = back
		for m in ev.actors:
			if is_instance_valid(m) and not m.is_dead:
				m.global_position = center + Vector3(randf_range(-4, 4), 0.3, randf_range(-4, 4))
		# the heart keeps raising guards while the hero is near (every 12 s)
		var n_before: int = dir._alive(ev.actors)
		ev.data.spawn_t = 0.05
		await wait(0.5)
		ck("…while the hero is near, the heart raises new fog spawn (%d → %d)" % [n_before, dir._alive(ev.actors)], dir._alive(ev.actors) > n_before or n_before >= 6)
		var gdbg: Array = []
		for m in ev.actors:
			gdbg.append("%s v=%s d=%s" % [str(m), str(is_instance_valid(m)), str(m.is_dead) if is_instance_valid(m) else "-"])
		src.interact(pl)
		ck("5) the source cannot be dispelled while the fog spawn guards it", ev in dir.events, str(gdbg))
		for m in ev.actors:
			if is_instance_valid(m) and not m.is_dead:
				m.die(pl)
		await wait(0.3)
		var xp0: int = pl.data.xp
		var gold0: int = pl.data.gold
		if is_instance_valid(src):
			src.interact(pl)
		await wait(0.3)
		ck("…guards beaten → dispelled: the event ends early", not ev in dir.events and ev.data.get("dispelled", false))
		ck("…with a real reward (XP, gold)", pl.data.xp > xp0 or pl.data.gold > gold0, "xp %d→%d gold %d→%d" % [xp0, pl.data.xp, gold0, pl.data.gold])
		ck("…the zone is gone and the source removed", not wt.mystic_zones.has(str(ev.id)) and (not is_instance_valid(src) or src.is_queued_for_deletion()))
		ck("…the spawn modifier is reset", is_equal_approx(float(dir.mods.spawn), 1.0))
		# ---- 6. timed end without dispelling
		var ev2: Dictionary = dir.start_cursed_fog(pl.global_position + Vector3(20, 0, 0))
		ev2.t = ev2.dur + 1.0
		await wait(0.3)
		ck("6) left alone, the fog ends by itself after its time (no reward)", not ev2 in dir.events and not ev2.data.get("dispelled", false) and not wt.mystic_zones.has(str(ev2.id)))
		print("FOG_DONE pass=%d fail=%d" % [pass_n, fail_n])
		get_tree().quit()
