extends Node
## Screenshots of 0.16.0 (xvfb + renderer): techniques in action (spiral
## core, fire dragon, astral emperor, earth prison, mirror portal), the
## Legendary Arts screen, the Chronicles of Rivals screen with a scarred
## Raven, a returning rival's intro and a monument. Prints RIVALS_SHOTS_DONE.

func _ready() -> void:
	seed(9393)
	get_tree().root.theme = UITheme.make()
	SaveSys.delete_all()
	Chronicle.clear()
	Profile.new_character("Ратибор", "mage", false, {"skin": 1, "hair": 2, "hair_color": 1, "beard": 1, "cloth": 0})
	TechKnow.debug_master_all(Profile.char)
	Profile.world_seed = 939393
	Profile.current_era = 0
	Settings.cinematics = 0
	var h := H.new()
	get_tree().root.add_child.call_deferred(h)
	Game.start("world")

class H:
	extends Node
	var pass_n := 0
	var fail_n := 0
	var dir := ""
	var render := false

	func ck(nm: String, ok: bool, extra := "") -> void:
		if ok:
			pass_n += 1
		else:
			fail_n += 1
		print("CHECK ", "OK   " if ok else "FAIL ", nm, ("  (" + extra + ")") if extra != "" else "")

	func wait(s: float) -> void:
		await get_tree().create_timer(s, true, false, true).timeout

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
			dir = "user://rivals_shots"
		DirAccess.make_dir_recursive_absolute(dir)
		_run()

	func foe(pos: Vector3, lvl := 8):
		var m = Game.world.spawner.spawn_enemy("bandit", pos, lvl)
		await wait(0.2)
		m.max_hp = 5000.0
		m.hp = 5000.0
		m.apply_status("root", 9999.0)
		if m.get("brain") != null and m.brain.has_method("shutdown"):
			m.brain.shutdown()
		m.brain = null
		return m

	func idle(pl) -> void:
		for i in 100:
			if pl.act.is_empty():
				return
			await wait(0.1)

	func cast(pl, id: String, target) -> void:
		await idle(pl)
		pl.skill_cd.clear()
		pl.act = {}
		pl.mana = pl.max_mana
		pl.statuses.erase("exhausted")
		AbilityExec._high_until.clear()
		if target != null:
			pl.face_dir((target.global_position - pl.global_position).normalized())
		pl.use_ability(id, pl.facing)

	func _run() -> void:
		await wait(3.0)
		var w = Game.world
		var pl = Game.player
		var d = pl.data
		pl.apply_status("invuln", 999999.0)
		w.director._t = -100000.0
		for sn in ["events2", "beasts"]:
			if w.sys(sn):
				w.sys(sn).enabled = false
		d.level = 40
		for s in DBAbilities.SCHOOL_ORDER:
			d.learn_school(s)
			d.schools[s].lvl = 24
		for id in DBTechniques.ordered():
			d.techniques.append(id)
		pl.recalc_stats()
		pl.max_mana = 4000.0
		var fwd := -Vector3(sin(w.cam.yaw), 0, cos(w.cam.yaw))      # the direction the camera looks
		pl.face_dir(fwd)
		var t1 = await foe(pl.global_position + fwd * 5.0)
		await cast(pl, "lt_spiral_core", t1)
		await wait(0.45)
		await shot("01_spiral_core_charge")
		await wait(0.35)
		await shot("02_spiral_core_contact")
		t1.global_position = pl.global_position + fwd * 14.0
		await wait(1.0)
		await cast(pl, "lt_fire_dragon", t1)
		await wait(1.5)
		await shot("03_fire_dragon")
		await wait(2.0)
		await cast(pl, "lt_astral_emperor", t1)
		for i in 80:
			if ArtsFX.avatar_of(pl) != null:
				break
			await wait(0.1)
		await wait(0.4)
		await shot("04_astral_emperor")
		ck("the astral emperor stands around the hero", ArtsFX.avatar_of(pl) != null)
		ArtsFX.end_avatar(pl, "")
		await wait(0.6)
		t1.global_position = pl.global_position + fwd * 7.0
		await cast(pl, "lt_earth_prison", t1)
		await idle(pl)
		await wait(0.5)
		await shot("05_earth_prison")
		pl.face_dir(fwd.rotated(Vector3.UP, 0.6))
		await cast(pl, "lt_mirror_portal", null)
		await idle(pl)
		await wait(0.4)
		await shot("06_mirror_portal")
		await cast(pl, "lt_thousand_tongues", t1)
		await idle(pl)
		await wait(0.6)
		await shot("07_black_tongues")
		# Raven, scarred, in the chronicle
		var raven = await foe(pl.global_position + fwd * 4.0, 10)
		var r := Rivals.create("Равен", "bandit", "bandit", {"traits": ["cunning", "vengeful"], "level": 10})
		r.base_look = (raven.rig as HumanoidRig).look.duplicate(true)
		r.look = {"prosthesis": {"arm_r": "magic"}, "scars": ["face"], "eye": "patch", "armor_tier": 1}
		r.epithet = "Хитрец"
		r.met = 3
		r.encounters = 3
		r.losses = 2
		r.wounds = [{"zone": "arm_r", "sev": 3, "dtype": "slash", "healed": true, "permanent": true}, {"zone": "head", "sev": 3, "dtype": "slash", "healed": true}]
		r.techniques = ["lt_vortex_rush", "lt_decoy_double"]
		r.known.look = RivalLook.describe(r.look)
		r.known.abilities = ["Вихревой натиск", "Двойник-обманка"]
		r.known.location = "Широкие луга"
		Rivals.remember(r, "retreat", {"place": "Широкие луга", "result": "retreat", "wounds": ["arm_r"], "player_dtype": "slash"})
		Rivals.remember(r, "retreat", {"place": "Старый брод", "result": "retreat", "wounds": ["head"]})
		Rivals.react(r, "defeat")
		Rivals.react(r, "defeat")
		Rivals.bind(raven, r)
		raven.face_dir(-fwd)
		await wait(0.8)
		await shot("08_raven_scarred_prosthesis")
		var rv = w.sys("rivals")
		if rv != null:
			rv._intro(raven, r)
		await wait(0.4)
		await shot("09_raven_intro")
		var scr = w.ui.open("arts")
		await wait(0.8)
		await shot("10_arts_screen")
		ck("the Legendary Arts screen opens", scr != null)
		w.ui.close_all()
		await wait(0.3)
		var scr2 = w.ui.open("rivals")
		await wait(1.2)
		await shot("11_chronicles_of_rivals")
		ck("the Chronicles of Rivals screen opens", scr2 != null)
		w.ui.close_all()
		await wait(0.3)
		raven.queue_free()
		var m := Rivals.add_monument(r, pl.global_position + fwd * 6.0)
		Rivals.build_monument(m)
		await wait(0.6)
		await shot("12_monument")
		print("RIVALS_SHOTS_DONE pass=%d fail=%d" % [pass_n, fail_n])
		get_tree().quit()
