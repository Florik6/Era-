extends Node
## Dash Movement System: ordinary fighters move through space, only real
## spatial magic teleports. Samples positions every physics frame.
## Prints DASH_DONE pass=N fail=M.

func _ready() -> void:
	seed(919191)
	get_tree().root.theme = UITheme.make()
	SaveSys.delete_all()
	Chronicle.clear()
	Profile.new_character("Странник", "warrior", false, {"skin": 1, "hair": 1, "hair_color": 1, "beard": 1, "cloth": 0})
	Profile.world_seed = 919191
	Profile.current_era = 0
	Settings.cinematics = 0
	var h := H.new()
	get_tree().root.add_child.call_deferred(h)
	Game.start("world")

class H:
	extends Node
	var pass_n := 0
	var fail_n := 0
	var w
	var pl

	func ck(nm: String, ok: bool, extra := "") -> void:
		if ok:
			pass_n += 1
		else:
			fail_n += 1
		print("CHECK ", "OK   " if ok else "FAIL ", nm, ("  (" + extra + ")") if extra != "" else "")

	func rwait(s: float) -> void:
		await get_tree().create_timer(s, true, false, true).timeout

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		_run()

	func npc(id: String, pos: Vector3):
		var m = w.spawner.spawn_enemy(id, pos, 6)
		await rwait(0.2)
		if m.get("brain") != null and m.brain.has_method("shutdown"):
			m.brain.shutdown()
		m.brain = null
		m.move_input = Vector3.ZERO      # the AI's last steering must not keep walking it
		m.max_hp = 9999.0
		m.hp = 9999.0
		m.team = "neutral_test"
		return m

	func arm(m, base: String) -> void:
		var it := ItemDB.create(base, 0, 5, null, false)
		m.data.inv.add(it)
		m.data.inv.equip_item(it)
		m.refresh_gear()
		m._mstyle = {}

	## Dash and record every physics frame: {max_step, dist, mid_pose, style}
	func sample(m, dir: Vector3, use_dodge := true, ability := "") -> Dictionary:
		m.stamina = m.max_stamina
		m.dodge_cd = 0.0
		m.act = {}
		var p0: Vector3 = m.global_position
		var prev := p0
		var mx := 0.0
		var pose := false
		var style := ""
		if use_dodge:
			m.dodge(dir)
		elif ability != "":
			m.skill_cd.clear()
			m.use_ability(ability, dir)
		for i in 50:
			await get_tree().physics_frame
			var cur: Vector3 = m.global_position
			var st := Vector2(cur.x - prev.x, cur.z - prev.z).length()
			mx = maxf(mx, st)
			prev = cur
			if m.rig is HumanoidRig and m.rig.dodging:
				pose = true
				style = m.rig.dash_style
		var d := Vector2(prev.x - p0.x, prev.z - p0.z).length()
		return {"max_step": mx, "dist": d, "pose": pose, "style": style, "kind": m.dodge_kind}

	func _run() -> void:
		await rwait(3.0)
		w = Game.world
		pl = Game.player
		pl.apply_status("invuln", 999999.0)
		w.director._t = -100000.0
		for sn in ["events2", "beasts"]:
			if w.sys(sn):
				w.sys(sn).enabled = false
		var base: Vector3 = pl.global_position + Vector3(0, 0, 14)
		var fwd := Vector3(1, 0, 0)
		# --- styles
		var cases := [["bandit", "dagger_iron", "", "side", "a bandit makes a quick sidestep"],
			["bandit", "sword_iron", "guard", "step", "a guard makes a short defensive step"],
			["bandit", "hammer_war", "", "charge", "a heavy fighter makes a forceful rush"],
			["bandit", "bow_short", "", "hop", "an archer hops back"],
			["necro_acolyte", "staff_oak", "", "hop", "a caster without spatial magic hops (no blink)"]]
		var i := 0
		for c in cases:
			var m = await npc(str(c[0]), base + Vector3(0, 0, 6.0 * i))
			arm(m, str(c[1]))
			if str(c[2]) == "guard":
				m.role = "guard"
				m._mstyle = {}
			m.face_dir(-fwd if str(c[3]) == "hop" else fwd)      # a hop goes backwards: into the open side
			var dir: Vector3 = fwd if str(c[3]) in ["charge", "hop"] else fwd.cross(Vector3.UP)
			var r := await sample(m, dir)
			var want: float = float(Motion.NPC_STYLES[{"side": "rogue", "step": "guard", "charge": "heavy", "hop": "archer"}[str(c[3])]][1])
			ck("%s: style %s, moves through space (max %.2f m per 30 Hz step), %.1f m of %.1f" % [str(c[4]), r.style, r.max_step, r.dist, want],
				r.kind == str(c[3]) and r.style == str(c[3]) and r.pose and r.max_step < 0.9 and absf(r.dist - want) < want * 0.35, str(r))
			m.queue_free()
			i += 1
		# --- far LOD: the dash is still integrated every frame
		var lod = await npc("bandit", base + Vector3(0, 0, 40))
		arm(lod, "dagger_iron")
		lod.lod_tier = 2
		var rl := await sample(lod, fwd.cross(Vector3.UP))
		ck("far physics LOD: a dash is never integrated in one coarse step", rl.max_step < 0.9 and rl.dist > 1.5, str(rl))
		lod.queue_free()
		# --- walls
		var wpos: Vector3 = base + Vector3(0, 0, 50)
		wpos.y = w.ground_height(wpos)
		var wall := StaticBody3D.new()
		wall.collision_layer = 1
		var cs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = Vector3(0.4, 4, 6)
		cs.shape = bx
		wall.add_child(cs)
		w.add_child(wall)
		wall.global_position = wpos + Vector3(2.0, 1.5, 0)
		var wm = await npc("bandit", wpos)
		arm(wm, "hammer_war")
		wm.face_dir(fwd)
		await rwait(0.2)
		var rw := await sample(wm, fwd)
		ck("a rush into a wall stops at the wall (no passing through)", wm.global_position.x < wall.global_position.x - 0.2, "x %.2f wall %.2f" % [wm.global_position.x, wall.global_position.x])
		wm.queue_free()
		# --- abilities: a rogue's «Теневой разворот» without magic is a run, not a blink
		var target = await npc("bandit", base + Vector3(0, 0, 60))
		target.team = "bandit"
		var rogue = await npc("bandit", base + Vector3(-5, 0, 60))
		rogue.team = "monster"
		arm(rogue, "dagger_iron")
		rogue.data.class_skills.append("cr_shadow_turn")
		rogue.mana = rogue.max_mana
		rogue.face_dir((target.global_position - rogue.global_position).normalized())
		var b0: int = int(Motion.stats.blinks)
		var ra := await sample(rogue, (target.global_position - rogue.global_position).normalized(), false, "cr_shadow_turn")
		ck("«Теневой разворот» of an ordinary rogue: a fast run behind the target (with the strike's lunge), no teleport", ra.max_step < 1.1 and ra.dist > 1.0 and int(Motion.stats.blinks) == b0, str(ra))
		# --- real spatial magic: a mage who knows «Фазовый шаг» blinks (VFX, sound, mana)
		var mage = await npc("necro_acolyte", base + Vector3(0, 0, 70))
		arm(mage, "staff_oak")
		mage.data.spells.append("t_phase_step")
		mage._mstyle = {}
		mage.mana = mage.max_mana
		var m0: float = mage.mana
		var rb := await sample(mage, fwd)
		ck("a mage with spatial magic really blinks — one big step", rb.kind == "blink" and rb.max_step > 2.0, str(rb))
		ck("…and the blink costs mana", mage.mana < m0 - Motion.BLINK_COST + 0.5 + 1.0, "%.1f → %.1f" % [m0, mage.mana])
		ck("Motion: only spatial magic may teleport", Motion.can_teleport(mage) and not Motion.can_teleport(rogue))
		# --- the hero mage: the blink costs mana, without mana it is a hop
		var d = pl.data
		d.class_id = "mage"
		pl._mstyle = {}
		pl.mana = 0.0
		pl.stamina = pl.max_stamina
		pl.dodge_cd = 0.0
		pl.act = {}
		pl.dodge(fwd)
		ck("the hero mage without mana: a physical hop instead of a blink", pl.dodge_kind == "hop")
		await rwait(1.2)
		pl.mana = pl.max_mana
		pl.stamina = pl.max_stamina
		pl.dodge_cd = 0.0
		var pm0: float = pl.mana
		pl.dodge(fwd)
		ck("…with mana the blink works and costs %d" % int(Motion.BLINK_COST), pl.dodge_kind == "blink" and absf(pm0 - pl.mana - Motion.BLINK_COST) < 0.6)
		d.class_id = "warrior"
		pl._mstyle = {}
		print("DASH_DONE pass=%d fail=%d" % [pass_n, fail_n])
		get_tree().quit()
