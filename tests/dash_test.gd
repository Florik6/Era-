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
		pl.statuses.erase("invuln")
		pl.apply_status("invuln", 999999.0)
		await _extended(base + Vector3(0, 0, 90), fwd)
		print("DASH_DONE pass=%d fail=%d" % [pass_n, fail_n])
		get_tree().quit()

	func solid_box(pos: Vector3, size: Vector3) -> StaticBody3D:
		var b := StaticBody3D.new()
		b.collision_layer = 1
		var cs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = size
		cs.shape = bx
		b.add_child(cs)
		w.add_child(b)
		b.global_position = pos
		return b

	## Steps of an actor for N physics frames: {max_step, dist}
	func track(a, frames: int) -> Dictionary:
		var p0: Vector3 = a.global_position
		var prev := p0
		var mx := 0.0
		for i in frames:
			await get_tree().physics_frame
			if not is_instance_valid(a):
				break
			var cur: Vector3 = a.global_position
			mx = maxf(mx, Vector2(cur.x - prev.x, cur.z - prev.z).length())
			prev = cur
		return {"max_step": mx, "dist": Vector2(prev.x - p0.x, prev.z - p0.z).length(), "end": prev}

	func _extended(spot: Vector3, fwd: Vector3) -> void:
		spot.y = w.ground_height(spot)
		# --- a closed door / a doorway: the rush stops at it
		var door := solid_box(spot + Vector3(2.5, 1.2, 0), Vector3(0.12, 2.4, 1.4))
		var m1 = await npc("bandit", spot)
		arm(m1, "hammer_war")
		m1.face_dir(fwd)
		await rwait(0.2)
		var r1 := await sample(m1, fwd)
		ck("a rush into a closed door stops at the door (no passing through a thin panel)", m1.global_position.x < door.global_position.x - 0.15, "x %.2f door %.2f, max step %.2f" % [m1.global_position.x, door.global_position.x, r1.max_step])
		m1.queue_free()
		door.queue_free()
		# --- a wall right in front: the dash is refused, nothing happens
		var wall := solid_box(spot + Vector3(0.9, 1.5, 6), Vector3(0.4, 3, 4))
		var m2 = await npc("bandit", spot + Vector3(0, 0, 6))
		var ok_dash: bool = m2.dash_to(fwd, 5.0, 0.4, "charge")
		ck("a dash straight into a wall is refused (the NPC picks something else)", not ok_dash and m2.dash_t <= 0.0)
		m2.queue_free()
		wall.queue_free()
		# --- a step / stairs: the body climbs or stops, never jumps across
		var step := solid_box(spot + Vector3(2.0, 0.15, 12), Vector3(1.0, 0.3, 3))
		var m3 = await npc("bandit", spot + Vector3(0, 0, 12))
		m3.face_dir(fwd)
		var ok3: bool = m3.dash_to(fwd, 4.5, Motion.dash_dur(4.5), "step")
		var r3 := await track(m3, 30)
		ck("a dash over a step moves through space (climbs or stops)", ok3 and r3.max_step < 0.9, str(r3))
		m3.queue_free()
		step.queue_free()
		# --- another body in the path: it stops in front, never passes through
		var blocker = await npc("bandit", spot + Vector3(3.0, 0, 18))
		var m4 = await npc("bandit", spot + Vector3(0, 0, 18))
		m4.face_dir(fwd)
		var st0 := int(Motion.stats.body_stops)
		m4.dash_to(fwd, 6.0, Motion.dash_dur(6.0), "charge")
		var r4 := await track(m4, 30)
		ck("a rush toward another NPC stops in front of the body (no passing through)", m4.global_position.x < blocker.global_position.x - 0.3 and int(Motion.stats.body_stops) > st0, "x %.2f body %.2f" % [m4.global_position.x, blocker.global_position.x])
		m4.queue_free()
		blocker.queue_free()
		# --- stamina: a tired fighter cannot dash
		var m5 = await npc("bandit", spot + Vector3(0, 0, 24))
		m5.stamina = 4.0
		ck("a dash costs stamina; without it there is no dash", not m5.dash_to(fwd, 4.0, 0.3, "step", 15.0) and m5.dash_t <= 0.0)
		m5.stamina = m5.max_stamina
		var s0: float = m5.stamina
		m5.dash_to(fwd, 4.0, 0.3, "step", 15.0)
		ck("…and a dash with stamina spends it", absf(s0 - m5.stamina - 15.0) < 0.5)
		m5.queue_free()
		# --- bosses: a mechanical duelist dashes physically, an archmage really teleports
		var duel = w.spawner.spawn_boss("mech_duelist", spot + Vector3(0, 0, 32), 8)
		await rwait(0.4)
		duel.brain.target = pl
		var b0 := int(Motion.stats.blinks)
		duel.brain._do("blink", {"type": "blink"}, fwd)
		var rd := await track(duel, 30)
		ck("a clockwork duelist boss has no spatial power: its «blink» is a physical flanking dash", not Motion.innate_teleport(duel) and int(Motion.stats.blinks) == b0 and rd.max_step < 1.0, str(rd))
		duel.global_position = spot + Vector3(0, 0, 32)
		duel.brain._do("charge", {"type": "charge", "dmg": 1.0}, fwd)
		await rwait(0.6)
		var rc := await track(duel, 30)
		ck("a boss charge is a physical rush (< 1 m per physics step), not a 40 m/s shove", rc.max_step < 1.0 and rc.dist > 1.5, str(rc))
		duel.queue_free()
		var mage = w.spawner.spawn_boss("archmage", spot + Vector3(0, 0, 44), 8)
		await rwait(0.4)
		ck("the cursed archmage boss has the spatial power to teleport", Motion.innate_teleport(mage))
		mage.queue_free()
		# --- an animal's pounce is a physical leap
		var wolf = w.spawner.spawn_enemy("swamp_wolf", spot + Vector3(0, 0, 52), 5)
		var prey = await npc("bandit", spot + Vector3(6, 0, 52))
		await rwait(0.3)
		if wolf.get("brain") != null and wolf.brain.has_method("_special_pounce"):
			wolf.brain._special_pounce(prey, false)
			var rw := await track(wolf, 25)
			ck("an animal's pounce crosses the space (no tween through the ground)", rw.max_step < 1.0 and rw.dist > 2.0, str(rw))
		else:
			ck("an animal's pounce crosses the space (no tween through the ground)", false, "no creature brain")
		wolf.queue_free()
		prey.queue_free()
		# --- slow motion does not distort a dash: same distance, smaller steps
		var m6 = await npc("bandit", spot + Vector3(0, 0, 60))
		Engine.time_scale = 0.35
		m6.dash_to(fwd, 4.0, Motion.dash_dur(4.0), "step")
		var r6 := await track(m6, 60)
		Engine.time_scale = 1.0
		ck("under slow motion a dash keeps its distance and only gets slower (no jump)", absf(r6.dist - 4.0) < 1.4 and r6.max_step < 0.5, str(r6))
		m6.queue_free()
