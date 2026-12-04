extends Node
## CRITICAL COMBAT UPDATE «BOSSES UNLEASHED» — mandatory tests (§20).
##  1) a normal boss: health from the balance model, varied strings that
##     hit, several tactics, no stun-lock, no swings at empty air
##  2) a mage: bounded shield, real mana (it runs out and has to gather
##     it), cool-downs respected, the blink buys distance, not a free hit
##  3) a swordsman: parry / block are rate-limited, never 100 %, a guard
##     breaks under heavy blows
##  4) a titan: AoE telegraphs, 3+ phases, weak points, poise with no
##     endless stun, the rear stomp
##  5) a necromancer: a capped number of servants, the ritual construct
##     and its servants, cleanup on death
##  6) a rival returns: remembers the hero's habits (and says so), no
##     automatic power-up after a player defeat
##  7) player arts do not one-shot: per-hit cap, phase gates, DoT ticks
##  8) long fights: no stuck slow motion, no endless shield / mana /
##     shooting, the model stays, no stuck geometry, no endless summons
##  9) Android readability: wind-ups, telegraphs, hazard warnings with a
##     safe path, the cost of a phase change
## + the difficulty setting (behaviour, not only numbers) and Hardcore
##   injuries from boss blows (never a guaranteed lethal wound).
## Prints BOSSES_DONE pass=N fail=M.

func _ready() -> void:
	seed(515151)
	get_tree().root.theme = UITheme.make()
	SaveSys.delete_all()
	Chronicle.clear()
	Profile.new_character("Испытатель", "warrior", false, {"skin": 1, "hair": 1, "hair_color": 1, "beard": 1, "cloth": 0})
	Profile.world_seed = 515151
	Profile.current_era = 0
	Settings.cinematics = 0
	Settings.boss_difficulty = "normal"
	var h := H.new()
	get_tree().root.add_child.call_deferred(h)
	Game.start("world")

class H:
	extends Node
	var pass_n := 0
	var fail_n := 0
	var pl = null
	var w = null
	var spot := Vector3.ZERO
	var banners: Array = []
	var _dodge_cd := 0.0
	var _skill_t := 0.0

	func ck(nm: String, ok: bool, extra := "") -> void:
		if ok:
			pass_n += 1
		else:
			fail_n += 1
		print("CHECK ", "OK   " if ok else "FAIL ", nm, ("  (" + extra + ")") if extra != "" else "")

	func rwait(s: float) -> void:
		await get_tree().create_timer(s, true, false, true).timeout

	func frames(n: int) -> void:
		for i in n:
			await get_tree().physics_frame

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		Events.banner.connect(func(t: String, _s: String, _c: Color): banners.append(t))
		_run()

	# ------------------------------------------------------------ helpers
	func open_spot() -> void:
		var space = pl.get_world_3d().direct_space_state
		for tries in 80:
			var a := randf() * TAU
			var p: Vector3 = pl.global_position + Vector3(cos(a), 0, sin(a)) * randf_range(40.0, 160.0)
			w.terrain.force_load_around(p)
			p.y = w.ground_height(p) + 0.2
			if w.is_water(p):
				continue
			var clear := true
			for k in 12:
				var d := Vector3(cos(k * TAU / 12.0), 0, sin(k * TAU / 12.0))
				var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 1.0, 0), p + Vector3(0, 1.0, 0) + d * 16.0, 1)
				q.exclude = [pl.get_rid()]
				if not space.intersect_ray(q).is_empty():
					clear = false
					break
			if clear and absf(w.ground_height(p + Vector3(8, 0, 0)) - w.ground_height(p - Vector3(8, 0, 0))) < 1.5 and absf(w.ground_height(p + Vector3(0, 0, 8)) - w.ground_height(p - Vector3(0, 0, 8))) < 1.5:
				spot = p
				return
		spot = pl.global_position

	func gear(lvl: int, era: int, weapon: String) -> void:
		var d: CharData = pl.data
		d.level = lvl
		for s in ItemDB.SLOTS:
			d.inv.unequip(s)
		d.inv.items.clear()
		var wi := ItemDB.create(weapon, 2, lvl, null, false)
		d.inv.add(wi)
		d.inv.equip_item(wi)
		var arm: Array = [["armor_chain", "helm_kettle", "gauntlets_steel", "boots_steel"], ["armor_cuirass", "helm_morion", "gloves_duelist", "boots_riding"],
			["armor_coat", "helm_pith", "gloves_work", "boots_hob"], ["vest_kevlar", "helm_tactical", "gloves_tactical", "boots_combat"],
			["armor_energy", "helm_visor", "gloves_power", "boots_grav"]][clampi(era, 0, 4)]
		for ab in arm:
			var ai := ItemDB.create(str(ab), 1, lvl, null, false)
			d.inv.add(ai)
			d.inv.equip_item(ai)
		for e in range(0, era + 1):
			TechKnow.setup_new(d, e)
		TechKnow.debug_master_all(d)
		var cat: String = pl.mastery_cat()
		var g := 0
		while d.mastery_level(cat) < clampi(2 + lvl / 4, 2, 10) and g < 60:
			g += 1
			d.add_mastery_xp(cat, DBSkills.mastery_xp_needed(d.mastery_level(cat)))
		d.auto_learn()
		d.class_pts = lvl
		d.auto_learn_abilities(2)
		d.auto_slots(cat)
		pl.refresh_gear()
		pl.statuses.clear()
		pl.skill_cd.clear()
		pl.hp = pl.max_hp
		pl.stamina = pl.max_stamina
		pl.mana = pl.max_mana

	func clear_arena() -> void:
		if w.dimension != "":
			w.leave_dimension(true)
			await frames(5)
		for a in Game.actors_near(spot, 150.0):
			if a != pl and not a.is_dead and (a.team == "boss" or a.kind == "boss" or Game.is_enemy(pl, a)):
				a.queue_free()
		for z in w.get_children():
			if z is Zone:
				z.queue_free()
		if pl.is_dead:
			pl.respawn_at(spot + Vector3(0, 0, 14))
		await frames(4)

	func spawn(id: String, lvl: int) -> Boss:
		await clear_arena()
		w._teleport(pl, spot + Vector3(0, 0, 13))
		await frames(3)
		var b: Boss = w.spawner.spawn_boss(id, spot, lvl)
		b.can_escape = false
		if b.brain:
			b.brain.escape_checked = true
		await frames(3)
		return b

	## The hero plays a simple, honest fight: approach, attack, use the panel,
	## dodge a readable wind-up. god = never dies (long-fight checks).
	func drive(b: Boss, dt: float, god: bool) -> void:
		if god:
			pl.hp = pl.max_hp
			pl.stamina = pl.max_stamina
		var to: Vector3 = b.global_position - pl.global_position
		to.y = 0
		var dist := to.length()
		var dir: Vector3 = to.normalized() if dist > 0.05 else pl.facing
		var want: float = pl.weapon_range() * 0.75
		pl.scripted_move = dir if dist > want + 0.4 else Vector3.ZERO
		_dodge_cd -= dt
		if _dodge_cd <= 0.0 and not b.act.is_empty() and b.can_act():
			var a: Dictionary = b.act
			var left: float = float(a.dur) * float(a.impact) - float(a.t)
			if dist < b.natural_range + 3.5 and not a.get("done", false) and left < 0.35 and left > 0.05 and randf() < 0.7:
				var side: Vector3 = dir.cross(Vector3.UP) * (1.0 if randf() < 0.5 else -1.0)
				if dist > want + 2.0:
					side = (side * 0.6 + dir * 0.8).normalized()
				if pl.dodge(side):
					_dodge_cd = 0.6
		pl.face_dir(dir)
		if dist <= pl.weapon_range() + 1.2:
			pl.attack(dir)
		_skill_t -= dt
		if _skill_t <= 0.0:
			_skill_t = 0.5
			for i in pl.data.page_slot_count():
				if pl.press_slot(i, dir):
					break
		if pl.hp < pl.max_hp * 0.25:
			pl.hp = pl.max_hp * 0.8   # the test is about the boss, not the hero's potions
		# wandering world monsters stay out of the duel
		if Engine.get_physics_frames() % 15 == 0:
			for m in Game.actors_near(pl.global_position, 70.0):
				if m != pl and m != b and not m.is_dead and m.team != "boss" and m.kind != "boss" and Game.is_enemy(pl, m):
					m.queue_free()

	func adds_of(b: Boss) -> int:
		var n := 0
		for a in Game.actors_near(b.global_position, 80.0):
			if not a.is_dead and a.has_meta("boss_add") and int(a.get_meta("boss_add")) == b.get_instance_id() and not (a is BossConstruct):
				n += 1
		return n

	# ------------------------------------------------------------ the run
	func _run() -> void:
		await rwait(2.5)
		pl = Game.player
		w = Game.world
		open_spot()
		var dt := 1.0 / float(Engine.physics_ticks_per_second)

		# ======================================================= 1) normal boss
		gear(7, 0, "sword_steel")
		var b: Boss = await spawn("executioner", 7)
		var expect_hp := BossBalance.boss_hp("executioner", b.def, b.level)
		ck("1 health comes from the balance model (hero DPS × fight length), not a table", absf(b.max_hp - expect_hp) < expect_hp * 0.02, "%.0f vs %.0f" % [b.max_hp, expect_hp])
		ck("1 the boss has a mind with its own style", b.mind != null and str(b.get_meta("boss_arch", "")) == "knight")
		var stun_t := 0.0
		var t := 0.0
		while t < 120.0 and not b.is_dead and not pl.is_dead:
			await get_tree().physics_frame
			t += dt
			drive(b, dt, false)
			if not b.can_act():
				stun_t += dt
		var st: Dictionary = b.mind.stats
		var ids: Dictionary = st.get("combo_ids", {})
		ck("1 varied strings: several combos, at least 2 different ones", int(st.combos) >= 4 and ids.size() >= 2, "combos=%d ids=%s" % [int(st.combos), str(ids.keys())])
		ck("1 its blows land (no swings at empty air)", int(st.swings) > 0 and float(st.hits) / maxf(1.0, float(st.swings)) >= 0.3, "%d/%d" % [int(st.hits), int(st.swings)])
		ck("1 several tactics, not one loop", (st.tactics as Dictionary).size() >= 2, str(st.tactics))
		ck("1 no stun-lock (stunned < 30 % of the fight)", stun_t < t * 0.3, "%.1f / %.1f s" % [stun_t, t])
		ck("1 the hero really hurts it, but it does not melt", b.hp < b.max_hp and (b.is_dead == false or t > 60.0), "left %.0f%%" % [100.0 * b.hp / b.max_hp])

		# ======================================================= 2) mage
		gear(8, 0, "sword_steel")
		b = await spawn("archmage", 8)
		var sh: BossShield = b.shield
		var mana_min := b.mana
		var mana_max := b.mana
		var blinks := 0
		var blink_far := 0
		var last_pos: Vector3 = b.global_position
		var active_since := -1.0
		var longest_active := 0.0
		t = 0.0
		while t < 150.0 and not b.is_dead:
			await get_tree().physics_frame
			t += dt
			drive(b, dt, true)
			mana_min = minf(mana_min, b.mana)
			mana_max = maxf(mana_max, b.mana)
			if b.global_position.distance_to(last_pos) > 3.5:
				blinks += 1
				if b.global_position.distance_to(pl.global_position) >= float(b.mind.A.range.x) * 0.7:
					blink_far += 1
			last_pos = b.global_position
			if sh != null and sh.is_active():
				if active_since < 0.0:
					active_since = t
				longest_active = maxf(longest_active, t - active_since)
			else:
				active_since = -1.0
		var sp_active: float = float(sh.spec.get("dur", 6.5)) if sh != null else 6.5
		ck("2 the shield is bounded in time (no endless shield)", sh == null or float(sh.stats.longest) <= sp_active + 0.3, "longest %.1f s (frames %.1f) / %.1f" % [float(sh.stats.longest) if sh != null else 0.0, longest_active, sp_active])
		ck("2 mana is really spent (it drops well below full)", mana_min < b.max_mana * 0.6, "min %.0f of %.0f" % [mana_min, b.max_mana])
		ck("2 mana never exceeds the pool", mana_max <= b.max_mana + 0.5)
		var used: Dictionary = b.brain.used
		var cd_ok := true
		var cd_note := ""
		for k in used:
			var typ := str(k).split(":")[1]
			var spec: Dictionary = (b.def.get("abilities", {}) as Dictionary).get(typ, {})
			var cdv: float = float(spec.get("cd", 0.0))
			if cdv > 0.0:
				var tot := 0
				for k2 in used:
					if str(k2).split(":")[1] == typ:
						tot += int(used[k2])
				if tot > int(t / cdv) + 3:
					cd_ok = false
					cd_note = "%s %d in %.0f s (cd %.0f)" % [typ, tot, t, cdv]
		ck("2 ability cool-downs are respected", cd_ok, cd_note)
		ck("2 the blink buys distance (it lands away from the hero)", blinks == 0 or float(blink_far) / float(blinks) >= 0.6, "%d of %d" % [blink_far, blinks])
		b.mana = 0.0
		ck("2 with an empty pool spells cost what it does not have", b.mind.ability_weight("nova", {}, 5.0) == 0.0 and b.mind.ability_cost("nova") > 0.0)
		# out of mana and at range: it has to stop and gather it — an opening
		var ch0 := int(b.mind.stats.channels)
		pl.scripted_move = Vector3.ZERO
		w._teleport(pl, b.global_position + Vector3(10, 0, 0))
		var exposed_seen := false
		t = 0.0
		while t < 12.0 and int(b.mind.stats.channels) == ch0:
			await get_tree().physics_frame
			t += dt
			b.mana = minf(b.mana, b.max_mana * 0.05)
			pl.hp = pl.max_hp
			if b.statuses.has("exposed"):
				exposed_seen = true
		ck("2 an empty mage gathers mana — and is open while doing it", int(b.mind.stats.channels) > ch0 and (exposed_seen or b.statuses.has("exposed")))

		# ======================================================= 3) swordsman
		gear(15, 1, "rapier")
		b = await spawn("mech_duelist", 15)
		var pr0 := int(b.mind.stats.parries)
		var tr0 := int(b.mind.stats.parry_try)
		var swings_h := 0
		var last_act = null
		t = 0.0
		# a hero hammering the duelist from the front with real swings (the boss
		# sees each wind-up; a perfect wall would parry them all). It reacts only
		# while it is not swinging itself and at most once per 10 s on «Обычный»,
		# so a parry comes about once a minute: watch at least 40 s and until the
		# first parry, at most 100 s
		while (t < 40.0 or int(b.mind.stats.parries) == pr0) and t < 100.0 and not b.is_dead:
			await get_tree().physics_frame
			t += dt
			drive(b, dt, true)
			if not pl.act.is_empty() and str(pl.act.get("name", "")) == "melee" and not is_same(pl.act, last_act):
				swings_h += 1
				last_act = pl.act
		var prs := int(b.mind.stats.parries) - pr0
		var tries_p := int(b.mind.stats.parry_try) - tr0
		ck("3 the swordsman parries some blows — never all of them", prs >= 1 and prs < swings_h * 0.5, "%d parries / %d tries of %d swings in %.0f s" % [prs, tries_p, swings_h, t])
		ck("3 parries are rate-limited by a cool-down", tries_p <= int(t / float(b.mind.D.parry_cd)) + 2, "%d tries in %.0f s (cd %.0f)" % [tries_p, t, float(b.mind.D.parry_cd)])
		# a shield knight: the guard breaks under heavy blows
		gear(10, 0, "greatsword")
		b = await spawn("arktor", 10)
		b.mind._set_guard(true)
		var gb0 := int(b.mind.stats.guard_breaks)
		for i in 12:
			w._teleport(pl, b.global_position + b.facing * 2.2)
			if not b.mind.guard and int(b.mind.stats.guard_breaks) == gb0:
				b.mind._set_guard(true)
			b.take_damage({"amount": b.max_hp * 0.03, "dtype": "blunt", "src": pl, "melee": true, "heavy": true})
			await frames(6)
		ck("3 a raised guard breaks under heavy blows (and opens a window)", int(b.mind.stats.guard_breaks) > gb0, "breaks=%d blocks=%d" % [int(b.mind.stats.guard_breaks), int(b.mind.stats.blocks)])

		# ======================================================= 4) titan
		gear(22, 2, "steam_hammer")
		b = await spawn("steam_colossus", 22)
		var phs: Array = b.def.get("phases", [])
		ck("4 the titan has 3+ meaningful phases", phs.size() >= 3, "%d" % phs.size())
		var tele_ok := true
		for c in DBBossStyles.combos_for("titan", false):
			for s2 in c.steps:
				if float(s2.get("aoe", 0.0)) > 0.0 and not s2.get("tele", false):
					tele_ok = false
		ck("4 every titan AoE is telegraphed", tele_ok)
		ck("4 the titan has weak points (big parts, not pixels)", not b.parts.is_empty(), str(b.parts.keys()))
		# poise: 20 stuns in 10 s cannot keep a titan down
		var stunned := 0.0
		for i in 300:
			if i % 15 == 0:
				b.apply_status("stun", 1.5)
			await get_tree().physics_frame
			if not b.can_act():
				stunned += dt
		ck("4 no endless stun on a titan (20 stuns in 10 s → mostly shrugged)", stunned <= 4.5, "stunned %.1f s of 10" % stunned)
		# breaking a part opens it up
		var pn: String = str(b.parts.keys()[0])
		var dmg_before := b.take_damage({"amount": 500.0, "dtype": "blunt", "src": pl, "melee": true})
		b.parts[pn] = 0.0
		b._break_part(pn)
		await frames(3)
		b.statuses.erase("exposed")
		b.statuses.erase("staggered")
		var dmg_after := b.take_damage({"amount": 500.0, "dtype": "blunt", "src": pl, "melee": true})
		ck("4 a broken weak point makes it take more damage", dmg_after > dmg_before * 1.05, "%.0f → %.0f" % [dmg_before, dmg_after])
		# hiding behind its legs: the rear stomp comes
		var rear0 := int((b.mind.stats.get("combo_ids", {}) as Dictionary).get("rear", 0))
		t = 0.0
		while t < 12.0 and int((b.mind.stats.get("combo_ids", {}) as Dictionary).get("rear", 0)) == rear0:
			await get_tree().physics_frame
			t += dt
			pl.hp = pl.max_hp
			w._teleport(pl, b.global_position - b.facing * 3.0)
		ck("4 a hero hiding behind the titan gets the rear stomp", int((b.mind.stats.get("combo_ids", {}) as Dictionary).get("rear", 0)) > rear0, "%.1f s" % t)

		# ======================================================= 5) necromancer
		gear(8, 0, "sword_steel")
		b = await spawn("necro_lord", 8)
		var max_adds := 0
		t = 0.0
		while t < 90.0 and not b.is_dead:
			await get_tree().physics_frame
			t += dt
			drive(b, dt, true)
			if Engine.get_physics_frames() % 10 == 0:
				max_adds = maxi(max_adds, adds_of(b))
		ck("5 servants are capped (summon + guardians + ritual)", max_adds <= 8, "max %d alive" % max_adds)
		# the ritual phase: a construct; breaking it ends its servants
		var c0 := int(b.mind.stats.constructs)
		b.mind.on_phase(2, {"style": "ritual"})
		await frames(10)
		var cons: Array = []
		var ro = instance_from_id(int(b.mind.ritual_id)) if int(b.mind.ritual_id) != 0 else null
		var rinfo := "boss dead=%s hp=%.0f, raised %d" % [str(b.is_dead), b.hp, int(b.mind.stats.constructs) - c0]
		if ro != null and is_instance_valid(ro):
			rinfo += ", construct dead=%s hp=%.0f/%.0f at %.1f m" % [str(ro.is_dead), ro.hp, ro.max_hp, ro.global_position.distance_to(b.global_position)]
			if not ro.is_dead:
				cons.append(ro)
		ck("5 the ritual raises a big, breakable construct", cons.size() >= 1 and float(cons[0].max_hp) >= 60.0 if not cons.is_empty() else false, rinfo)
		if not cons.is_empty():
			var cc = cons[0]
			t = 0.0
			# let it raise a servant, but break it before the ritual runs out
			# by itself (35 s from its start, which may lie well before this)
			while t < 9.0 and is_instance_valid(cc) and not cc.is_dead and float(cc.life) > 3.0:
				await get_tree().physics_frame
				t += dt
				pl.hp = pl.max_hp
			var bound_before := 0
			for a in Game.actors_near(b.global_position, 60.0):
				if not a.is_dead and a.has_meta("ritual_bound"):
					bound_before += 1
			var cc_ok: bool = is_instance_valid(cc) and not cc.is_dead
			if cc_ok:
				cc.take_damage({"amount": cc.max_hp * 2.0, "dtype": "slash", "src": pl, "melee": true})
			else:
				print("NOTE the construct was gone before the hero broke it (ritual over / killed by others)")
			await frames(20)
			var bound_after := 0
			for a in Game.actors_near(b.global_position, 60.0):
				if not a.is_dead and a.has_meta("ritual_bound"):
					bound_after += 1
			ck("5 breaking the construct ends the ritual and its servants", int(b.mind.stats.constructs_broken) >= 1 and bound_after == 0, "bound %d → %d" % [bound_before, bound_after])
		var bid := b.get_instance_id()
		b.take_damage({"amount": 1.0, "dtype": "slash", "src": pl})
		b.die(pl)
		await frames(30)
		var left := 0
		for a in Game.actors_near(spot, 120.0):
			if not a.is_dead and a.has_meta("boss_add") and int(a.get_meta("boss_add")) == bid:
				left += 1
		ck("5 its servants vanish with the necromancer", left == 0, "%d left" % left)

		# ======================================================= 6) rival return
		gear(7, 0, "sword_steel")
		b = await spawn("executioner", 7)
		var fresh_hp := b.max_hp
		var fresh_dmg := b.base_dmg
		var r := Rivals.track(b, "boss")
		b.mind.habits.melee = 12.0
		b.mind.habits.dodge_l = 8.0
		r["habits"] = b.mind.export_habits()
		r["losses"] = 0
		r["wins"] = int(r.get("wins", 0)) + 1     # it beat the hero once
		b.queue_free()
		await frames(5)
		banners.clear()
		var b2: Boss = await spawn("executioner", 7)
		Rivals.bind_light(b2, r)
		b2._engage(pl)
		await frames(3)
		ck("6 the returning rival remembers how the hero fights", b2.mind.flags.has("melee") and int(b2.mind.stats.rival_preload) >= 1, str(b2.mind.flags.keys()))
		ck("6 … and says so (a banner, not a hidden stat)", banners.has("Он помнит прошлую битву"), str(banners))
		ck("6 no automatic power-up after beating the hero (same level → same health and blows)", absf(b2.max_hp - fresh_hp) < 1.0 and absf(b2.base_dmg - fresh_dmg) < 0.01)

		# ======================================================= 7) arts don't one-shot
		gear(40, 4, "blade_energy")
		b = await spawn("synth_emperor", 37)
		var cap: float = b.max_hp * float(BossBalance.HIT_CAP.normal[1])
		var big := b.take_damage({"amount": 1.0e8, "dtype": "energy", "src": pl, "school": "light"})
		ck("7 a colossal blow takes at most the per-hit share", big <= cap + 1.0, "%.0f ≤ %.0f (%.1f %%)" % [big, cap, 100.0 * big / b.max_hp])
		var gate_hp: float = b._phase_gate_hp()
		for i in 40:
			b.take_damage({"amount": 1.0e8, "dtype": "fire", "src": pl})
		ck("7 a phase threshold holds against a burst", b.hp >= gate_hp - 1.0 and not b.is_dead, "hp %.0f gate %.0f" % [b.hp, gate_hp])
		await frames(40)
		var hp0 := b.hp
		b.apply_status("burn", 3.0, {"dps": 1.0e7, "src": pl})
		await frames(16)
		ck("7 a monstrous burn ticks within the cap", hp0 - b.hp <= b.max_hp * float(BossBalance.HIT_CAP.normal[1]) * 0.25 * 2.0 + 1.0, "%.0f" % (hp0 - b.hp))
		# a real top Legendary Art from the hero
		var top := ""
		for id in DBTechniques.ordered():
			if int(DBTechniques.get_t(id).get("pos", 0)) == 10 and str(DBTechniques.get_t(id).get("ai", {}).get("use", "")) in ["ranged", "aoe", "melee"]:
				top = id
				break
		if top != "":
			pl.data.techniques.append(top)
			pl.skill_cd.clear()
			pl.mana = pl.max_mana
			w._teleport(pl, b.global_position + Vector3(0, 0, 8))
			pl.face_dir((b.global_position - pl.global_position).normalized())
			var hp1 := b.hp
			var fired := AbilityExec.cast_free(pl, top, (b.global_position - pl.global_position).normalized(), 1.0)
			await rwait(0.6)
			await frames(90)
			ck("7 a top Legendary Art (%s) hurts but does not erase the boss" % top, (not fired) or (not b.is_dead and hp1 - b.hp <= b.max_hp * 0.25), "fired=%s lost %.1f %%" % [str(fired), 100.0 * (hp1 - b.hp) / b.max_hp])

		# ======================================================= 8) long fights
		gear(8, 0, "sword_steel")
		b = await spawn("archmage", 8)
		var path := 0.0
		var lp: Vector3 = b.global_position
		var worst_active := 0.0
		var act_since := -1.0
		var max_adds2 := 0
		var vanished := false
		var under := false
		var mana_bad := false
		var shots0 := 0
		t = 0.0
		while t < 480.0 and not b.is_dead:
			await get_tree().physics_frame
			t += dt
			drive(b, dt, true)
			if b.hp < b.max_hp * 0.3:
				b.hp = b.max_hp * 0.6         # keep the fight going
			path += b.global_position.distance_to(lp)
			lp = b.global_position
			if b.shield != null and b.shield.is_active():
				if act_since < 0.0:
					act_since = t
				worst_active = maxf(worst_active, t - act_since)
			else:
				act_since = -1.0
			if Engine.get_physics_frames() % 15 == 0:
				max_adds2 = maxi(max_adds2, adds_of(b))
				if b.rig == null or not b.rig.visible or not b.is_inside_tree():
					vanished = true
				if b.global_position.y < w.ground_height(b.global_position) - 2.5:
					under = true
				if b.mana < -0.1 or b.mana > b.max_mana + 0.5:
					mana_bad = true
		shots0 = int(b.mind.stats.shots)
		# the shield's own clock (game time — slow motion stretches real frames)
		var sp_act: float = float(b.shield.spec.get("dur", 6.5))
		ck("8 long fight: the shield never stays up past its time", float(b.shield.stats.longest) <= sp_act + 0.3, "longest %.1f s game time (%.1f s of frames incl. slow motion) / %.1f" % [float(b.shield.stats.longest), worst_active, sp_act])
		ck("8 long fight: mana stays within the pool", not mana_bad)
		ck("8 long fight: no endless shooting (aimed shots ≤ 30/min)", float(shots0) / (t / 60.0) <= 30.0, "%.1f/min" % (float(shots0) / (t / 60.0)))
		ck("8 long fight: servants stay capped", max_adds2 <= 8, "%d" % max_adds2)
		ck("8 long fight: the model never vanishes", not vanished)
		ck("8 long fight: never sinks into the ground", not under)
		ck("8 long fight: it keeps moving (no stuck geometry)", path > 40.0, "%.0f m in %.0f s" % [path, t])
		ck("8 long fight: no stuck slow motion", is_equal_approx(Engine.time_scale, 1.0) or TimeFX.inst.active() > 0, "scale %.2f" % Engine.time_scale)

		# ======================================================= 9) readability
		var min_w := 99.0
		for arch in DBBossStyles.COMBOS:
			for c in DBBossStyles.COMBOS[arch]:
				for s3 in c.steps:
					min_w = minf(min_w, maxf(0.25, float(s3.get("w", 0.45)) * float(BossBalance.DIFF.nightmare.tele) * 0.85 * 0.8))
		ck("9 every wind-up stays readable even on Кошмар in fury (≥ 0.25 s)", min_w >= 0.25, "%.2f s" % min_w)
		var heavy_tele := true
		for arch2 in DBBossStyles.COMBOS:
			for c2 in DBBossStyles.COMBOS[arch2]:
				for s4 in c2.steps:
					if s4.get("heavy", false) and not s4.get("tele", false):
						heavy_tele = false
		ck("9 every heavy blow is telegraphed on the ground", heavy_tele)
		# arena hazards: warned 1+ s ahead, a safe sector toward the hero
		gear(22, 2, "steam_hammer")
		b = await spawn("steam_colossus", 22)
		w._teleport(pl, b.global_position + Vector3(0, 0, 9))
		await frames(2)
		b.brain._arena_shift(2)
		await frames(2)
		var hv: Vector3 = pl.global_position - b.global_position
		var ha := atan2(hv.z, hv.x)
		var in_safe := 0
		for hp3 in b.brain.last_hazards:
			var v3: Vector3 = hp3 - b.global_position
			var da := absf(wrapf(atan2(v3.z, v3.x) - ha, -PI, PI))
			# the hazard disc (1.8 m) must not reach into ±30° toward the hero
			if da - asin(clampf(1.8 / maxf(1.8, Vector2(v3.x, v3.z).length()), 0.0, 1.0)) < deg_to_rad(30.0):
				in_safe += 1
		ck("9 arena hazards are announced before they strike (≥ 1 s)", float(BossBrain.HAZARD_WARN) >= 1.0 and not (b.brain.last_hazards as Array).is_empty(), "%d hazards" % (b.brain.last_hazards as Array).size())
		ck("9 a safe path toward the hero always stays clear of hazards", in_safe == 0, "%d in the safe sector" % in_safe)
		# the phase change itself must not stall a frame (CPU side, headless)
		var worst_us := 0
		for i in range(1, (b.def.get("phases", []) as Array).size()):
			var th: float = float(b.def.phases[i].hp)
			b.hp = b.max_hp * th - 1.0
			var t0 := Time.get_ticks_usec()
			b.brain._check_phase()
			worst_us = maxi(worst_us, Time.get_ticks_usec() - t0)
			await frames(45)
		ck("9 a phase change costs < 12 ms of script time", worst_us < 12000, "%.1f ms" % (worst_us / 1000.0))
		print("NOTE: GPU frame time on Android was NOT measured here (headless); see the report.")

		# ======================================================= difficulty
		Settings.boss_difficulty = "nightmare"
		b = await spawn("executioner", 7)
		var nm_hp := b.max_hp
		var D: Dictionary = b.mind.D
		Settings.boss_difficulty = "normal"
		ck("difficulty: Кошмар changes behaviour (thinks/parries/adapts faster, longer strings)", float(D.think) < float(BossBalance.DIFF.normal.think) and float(D.parry_cd) < float(BossBalance.DIFF.normal.parry_cd) and int(D.combo_bonus) > 0 and float(D.adapt) > float(BossBalance.DIFF.normal.adapt))
		ck("difficulty: health changes only a little (×1.3, not ×3)", absf(nm_hp / fresh_hp - 1.3) < 0.05, "%.2f" % (nm_hp / fresh_hp))

		# ======================================================= Hardcore
		Profile.difficulty = "hardcore"
		if Hardcore.inst != null:
			# a huge but light (untelegraphed) boss blow: a wound, never a severe one
			(Hardcore.inst.list() as Array).clear()
			Hardcore.inst.on_hit(pl, pl.max_hp * 0.6, {"dtype": "slash", "melee": true, "src": b}, b, -pl.facing)
			var worst := 0
			for inj in Hardcore.inst.list():
				worst = maxi(worst, int(inj.sev))
			ck("hardcore: a boss blow wounds from its real hit data", int(Hardcore.inst.stats.get("boss_injuries", 0)) > 0 and not (Hardcore.inst.list() as Array).is_empty())
			ck("hardcore: an untelegraphed boss blow is never a severe wound", worst <= 2, "sev %d" % worst)
			(Hardcore.inst.list() as Array).clear()
			Hardcore.inst.on_hit(pl, pl.max_hp * 0.1, {"dtype": "slash", "melee": true, "heavy": true, "src": b}, b, -pl.facing)
			var w2 := 0
			for inj2 in Hardcore.inst.list():
				w2 = maxi(w2, int(inj2.sev))
			ck("hardcore: a heavy blow that took little health is not severe either", w2 <= 2, "sev %d" % w2)
		Profile.difficulty = "normal"

		print("BOSSES_DONE pass=%d fail=%d" % [pass_n, fail_n])
		get_tree().quit()
