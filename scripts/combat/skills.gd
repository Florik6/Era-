class_name Skills
## Active weapon techniques from the mastery trees.

## Rounds the old ranged techniques shoot (paid up front, all or nothing).
const AMMO := {"bw_aimed": 1, "bw_rapid": 3, "bw_special": 5, "fa_burst": 5, "fa_special": 3}

static func use(a: Actor, id: String, aim: Vector3) -> bool:
	var n := DBSkills.find_skill(id)
	if n.is_empty() or a.data == null or not a.data.has_node(id):
		return false
	var st: float = n.get("stamina", 0.0)
	var mn: float = n.get("mana", 0.0)
	if a.stamina < st or a.mana < mn:
		if a.mana < mn:
			ManaSys.refused(a)
		if a.is_player:
			Events.notify.emit("Недостаточно выносливости" if a.stamina < st else "Недостаточно маны", Color(0.9, 0.8, 0.4))
		return false
	if AMMO.has(id) and TechKnow.weapon_stage(a) < 4:
		if a.is_player:
			Events.notify.emit("%s: нужно уверенное владение технологией (IV)" % n.get("name", id), Color(1.0, 0.6, 0.4))
		return false
	var rounds := int(AMMO.get(id, 0)) if Ammo.uses_ammo(a.weapon_base()) else 0
	if rounds > 0 and not Ammo.can_fire(a, rounds):
		if a.is_player:
			Events.notify.emit("%s: нужно %d боеприпасов" % [n.get("name", id), rounds], Color(1.0, 0.6, 0.4))
			Audio.play_sfx("error")
		return false
	if rounds > 0:
		Ammo.cancel_reload(a)
		Ammo.consume(a, rounds)
	a.stamina -= st
	a.mana = maxf(0.0, a.mana - mn)
	ManaSys.on_spent(a, mn, 1)
	a.skill_cd[id] = n.get("cd", 5.0)
	if aim.length() < 0.01:
		aim = a.facing
	aim.y = 0
	aim = aim.normalized()
	a.face_dir(aim)
	var tree := a.get_tree()
	var r := a.weapon_range()
	match id:
		"sw_quick":
			_act(a, "slash", 0.4, 0.35, func():
				Combat.melee(a, r, 120.0, Combat.weapon_info(a, 1.0))
				tree.create_timer(0.15, false).timeout.connect(func():
					if is_instance_valid(a) and not a.is_dead:
						a.rig.trigger("slash2")
						Combat.melee(a, r, 120.0, Combat.weapon_info(a, 1.1))))
		"sw_heavy":
			_act(a, "overhead", 0.7, 0.55, func():
				var info := Combat.weapon_info(a, 2.6)
				info.knock = 7.0
				Combat.melee(a, r + 0.4, 100.0, info)
				var gp: Vector3 = a.global_position + a.facing * 1.5
				VFX.ground_impact(gp, 1.8)
				VFX.decal(gp, "crack", 2.2, 12.0, randf() * TAU)
				VFX.slash(a.global_position + Vector3(0, 1.0, 0), a.facing, r + 1.0, 70.0, "overhead", Color(1.0, 0.85, 0.55))
				if a.is_player:
					CombatFeel.shake(0.22)
					CombatFeel.punch(0.08, 0.25)
				Audio.play_sfx("swing_heavy", a.global_position))
		"sw_whirl", "hv_quake":
			if id == "sw_whirl":
				_act(a, "spin", 0.9, 0.2, func():
					for i in 3:
						tree.create_timer(0.22 * i, false).timeout.connect(func():
							if is_instance_valid(a) and not a.is_dead:
								Combat.melee(a, r + 0.5, 360.0, Combat.weapon_info(a, 0.9))
								VFX.slash(a.global_position + Vector3(0, 0.9 + 0.25 * i, 0), a.facing.rotated(Vector3.UP, 2.1 * i), r + 0.5, 360.0, "spin", Color(0.85, 0.92, 1.0))
								VFX.shock(a.global_position, r + 0.5, Color(0.85, 0.9, 1.0, 0.5), 0.25)
								Audio.play_sfx("swing", a.global_position)))
			else:
				_act(a, "slam", 0.7, 0.5, func():
					for i in 3:
						tree.create_timer(0.2 * i, false).timeout.connect(func():
							if not is_instance_valid(a):
								return
							var p: Vector3 = a.global_position + aim * (3.0 + 3.0 * i)
							VFX.ground_impact(p, 2.4)
							VFX.shake(0.12)
							var inf := Combat.weapon_info(a, 1.4)
							inf.status = {"stun": 0.5}
							Combat.aoe(a, p, 2.4, inf)))
		"dg_flurry":
			_act(a, "stab", 0.55, 0.2, func():
				for i in 5:
					tree.create_timer(0.08 * i, false).timeout.connect(func():
						if is_instance_valid(a) and not a.is_dead:
							a.rig.trigger("stab" if i % 2 == 0 else "slash")
							VFX.slash(a.global_position + Vector3(0, 0.9 + 0.1 * i, 0), a.facing.rotated(Vector3.UP, randf_range(-0.4, 0.4)), r + 0.6, 70.0, "slash", Color(0.8, 0.6, 1.0))
							if a.is_player and i == 0:
								CombatFeel.speed_lines(0.4, 0.7)
							Combat.melee(a, r + 0.2, 70.0, Combat.weapon_info(a, 0.6 + (0.09 * i if a.data.has_node("dg_combo") else 0.0)), 1)))
		"dg_stealth":
			a.apply_status("stealth", 6.0)
			if a.rig:
				a.rig.crouch = true
			_smoke(a.chest(), 1.0)
			Audio.play_sfx("dark_cast", a.global_position, -6.0)
		"dg_shadowstep":
			var t := Spells._target(a, aim, 11.0, 70.0)
			if t == null:
				a.skill_cd.erase(id)
				a.stamina += st
				return false
			var behind: Vector3 = t.global_position + t.facing * -1.3
			_smoke(a.chest(), 0.8)
			MagicFX.ghost(a, Color(0.35, 0.15, 0.5, 0.5), 0.4)
			var dest_b := Spells._safe_dest(a, behind)
			if Motion.can_teleport(a):
				a.global_position = dest_b
				a.reset_physics_interpolation()
			else:
				a.dash_to(dest_b - a.global_position, a.global_position.distance_to(dest_b), Motion.dash_dur(a.global_position.distance_to(dest_b)), "side")
			_smoke(a.chest(), 0.6)
			a.face_dir(t.global_position - a.global_position)
			if a.is_player:
				CombatFeel.speed_lines(0.3, 1.0)
			_act(a, "stab", 0.35, 0.3, func():
				Combat.melee(a, r + 0.4, 80.0, Combat.weapon_info(a, 2.0), 1)
				Audio.play_sfx("slash_air", a.global_position, -2.0)
				VFX.slash(a.global_position + Vector3(0, 1.0, 0), a.facing, r + 1.2, 120.0, "slash", Color(0.7, 0.4, 1.0))
				if a.is_player:
					CombatFeel.hitstop(0.06))
		"sp_lunge":
			a.dodge_dir = aim
			a.knockback = aim * 14.0
			_dash_lines(a, aim)
			_act(a, "thrust", 0.45, 0.4, func():
				var info := Combat.weapon_info(a, 1.8)
				Combat.melee(a, r + 0.5, 50.0, info, 2))
		"sp_sweep":
			_act(a, "slash", 0.55, 0.45, func():
				var info2 := Combat.weapon_info(a, 1.3)
				info2.status = {"stun": 0.8}
				info2.knock = 4.0
				Combat.melee(a, r, 220.0, info2))
		"sp_wall":
			_act(a, "thrust", 0.8, 0.2, func():
				for i in 3:
					tree.create_timer(0.18 * i, false).timeout.connect(func():
						if is_instance_valid(a) and not a.is_dead:
							a.rig.trigger("thrust")
							var inf3 := Combat.weapon_info(a, 1.2)
							inf3.status = {"slow": 0.5}
							Combat.melee(a, r + 0.6, 60.0, inf3, 3)))
		"hv_slam":
			_act(a, "slam", 0.7, 0.55, func():
				var inf4 := Combat.weapon_info(a, 2.0)
				inf4.status = {"stun": 0.6}
				var sp2: Vector3 = a.global_position + aim * 1.2
				VFX.ground_impact(sp2, 4.0)
				VFX.shock(sp2, 4.5, Color(1.0, 0.7, 0.4), 0.4)
				# the ground splits: radial cracks around the impact
				for k in 5:
					VFX.decal(sp2 + Vector3(cos(k * 1.256), 0, sin(k * 1.256)) * 1.6, "crack", 2.0, 14.0, k * 1.256)
				Audio.play_sfx("ground_crack", sp2, -2.0)
				Audio.play_sfx("impact_heavy", sp2, -2.0)
				if a.is_player:
					CombatFeel.shake(0.4)
					CombatFeel.slowmo(0.5, 0.12)
					CombatFeel.flash(Color(1.0, 0.85, 0.6), 0.12)
				else:
					VFX.shake(0.3)
				Combat.aoe(a, sp2, 4.0, inf4))
		"hv_unstoppable":
			a.apply_status("unstoppable", 8.0)
			VFX.ring(a.global_position, 2.0, Color(1.0, 0.6, 0.2), 0.5)
			VFX.shock(a.global_position, 6.0, Color(1.0, 0.5, 0.2), 0.45)
			if a.is_player:
				CombatFeel.punch(0.1, 0.4)
				CombatFeel.shake(0.18)
			_aura(a, Color(1.0, 0.55, 0.2))
			Audio.play_sfx("boss_roar", a.global_position, -6.0)
		"bw_aimed":
			_glint(a, 0.5)
			_act(a, "shoot", 0.7, 0.75, func():
				var inf5 := Combat.weapon_info(a, 3.0)
				inf5.melee = false
				Projectile.spawn(a, a.chest() + aim * 0.7, aim * 62.0, inf5, "arrow", {"pierce": 2, "range": r * 1.4})
				VFX.shock(a.chest() + aim * 0.9, 0.6, Color(1.0, 0.95, 0.8, 0.8), 0.2)
				# piercing shot leaves a light trail through the air
				VFX.beam(a.chest() + aim * 0.8, a.chest() + aim * minf(r * 1.4, 24.0), Color(1.0, 0.92, 0.7), 0.25, 0.05)
				if a.is_player:
					CombatFeel.kick(-aim, 0.12)
				Audio.play_sfx("bow_release", a.global_position))
		"bw_rapid":
			_act(a, "shoot", 0.5, 0.2, func():
				for i in 3:
					tree.create_timer(0.12 * i, false).timeout.connect(func():
						if is_instance_valid(a) and not a.is_dead:
							var inf6 := Combat.weapon_info(a, 0.9)
							inf6.melee = false
							Projectile.spawn(a, a.chest() + a.facing * 0.7, a.facing.rotated(Vector3.UP, randf_range(-0.04, 0.04)) * 40.0, inf6, "arrow", {"range": r})
							Audio.play_sfx("bow_release", a.global_position, -3.0)))
		"bw_special":
			_act(a, "shoot", 0.6, 0.5, func():
				var school := a.data.best_school()
				if school == "":
					school = "fire"
				for i in 5:
					var inf7 := Combat.weapon_info(a, 1.1)
					inf7.melee = false
					inf7.dtype = DBSkills.SCHOOLS[school].dtype
					inf7.status = Combat.school_status(school, inf7.amount * 0.3)
					Projectile.spawn(a, a.chest() + aim * 0.7, aim.rotated(Vector3.UP, deg_to_rad(-20 + 10 * i)) * 40.0, inf7, "arrow", {"range": r, "color": Combat.element_color(inf7.dtype)})
				Audio.play_sfx("bow_release", a.global_position))
		"fa_burst":
			_act(a, "shoot", 0.3, 0.1, func():
				if not Combat.npc_line(a):
					return            # the mark stepped out of sight during the wind-up
				for i in 5:
					var inf8 := Combat.weapon_info(a, 0.8)
					inf8.melee = false
					Combat.npc_round(a, inf8)          # a gunman's fan: five ordinary rounds
					Projectile.spawn(a, a.chest() + aim * 0.8, aim.rotated(Vector3.UP, deg_to_rad(-16 + 8 * i)) * 80.0, inf8, "bullet", {"range": r})
				VFX.muzzle(a.chest() + aim * 0.9, aim, "shotgun", "pellet")
				Audio.play_sfx("gun_shotgun", a.global_position))
		"fa_special":
			_act(a, "shoot", 0.4, 0.2, func():
				if not Combat.npc_line(a):
					return
				var inf9 := Combat.weapon_info(a, 2.5)
				inf9.melee = false
				inf9.dtype = "fire"
				Combat.npc_round(a, inf9, false)   # a special shell: scaled like his gun, not capped as a plain round
				Projectile.spawn(a, a.chest() + aim * 0.8, aim * 55.0, inf9, "plasma", {"range": r, "splash": 3.5, "color": Color(1.0, 0.5, 0.2)})
				VFX.muzzle(a.chest() + aim * 0.9, aim, "plasma_cannon", "plasma")
				Audio.play_sfx("explosion", a.global_position, -6.0))
		"st_shield":
			a.shield_hp = 40.0 + 2.0 * a.data.mastery_level("staff") + a.level * 3.0
			a.apply_status("magic_shield", 12.0)
			VFX.ring(a.global_position, 1.5, Color(0.5, 0.7, 1.0), 0.5)
			VFX.burst(a.chest(), Color(0.55, 0.75, 1.0), 10, 0.3)
			Audio.play_sfx("heal", a.global_position)
		"st_overload":
			MagicFX.charge(a, a.data.best_school(), 0.25, true)
			_act(a, "cast", 0.5, 0.5, func():
				var school2 := a.data.best_school()
				MagicFX.release(a.chest() + aim * 0.8, aim, school2 if school2 != "" else "energy")
				for i in 6:
					var info10 := Combat.weapon_info(a, 0.9)
					info10.melee = false
					if school2 != "":
						info10.dtype = DBSkills.SCHOOLS[school2].dtype
						info10.school = school2
					Projectile.spawn(a, a.chest() + aim * 0.8, aim.rotated(Vector3.UP, deg_to_rad(-30 + 12 * i)) * 24.0, info10, "magic", {"range": r, "color": Combat.element_color(info10.dtype)}))
		"ua_kick":
			_act(a, "kick", 0.45, 0.45, func():
				var inf11 := Combat.weapon_info(a, 1.2)
				inf11.knock = 9.0
				Combat.melee(a, 2.0, 80.0, inf11, 1)
				VFX.shock(a.global_position + a.facing * 1.0, 0.8, Color(1.0, 0.95, 0.85, 0.6), 0.2))
		_:
			return false
	return true

## Heavy weapon skills can collide with other strong strikes (Combat Clash).
const CLASH_ANIMS := ["overhead", "slam"]

static func _act(a: Actor, anim: String, dur: float, impact: float, cb: Callable) -> void:
	var clash := anim in CLASH_ANIMS
	var guarded := cb
	if clash:
		guarded = func():
			if Clash.try_clash(a, a.weapon_range() if a.data else 2.5):
				return
			cb.call()
	a.start_action("skill", dur, impact, {"anim": anim, "cb": guarded, "clash": clash})

# ---------------------------------------------------------------- visuals only
static func _smoke(p: Vector3, s: float) -> void:
	var mg = VFX.mgr()
	if mg == null:
		return
	mg.emit(p, {"n": int(16 * s), "life": 1.0, "mat": "mix", "col": Color(0.12, 0.1, 0.16, 0.85), "ramp": "smoke", "size": 1.0 * s, "shape": "sphere", "rad": 0.4, "v0": 0.8, "v1": 2.0, "damp": 2.5, "grav": Vector3(0, 0.4, 0), "curve": "puff", "critical": true})

static func _dash_lines(a: Actor, aim: Vector3) -> void:
	var mg = VFX.mgr()
	if mg == null:
		return
	mg.emit(a.chest(), {"n": 12, "life": 0.3, "mat": "streak", "col": Color(1, 1, 1, 0.7), "size": 0.8, "shape": "sphere", "rad": 0.5, "v0": 8.0, "v1": 12.0, "dir": -aim, "spread": 8.0, "grav": Vector3.ZERO})
	mg.emit(a.global_position + Vector3(0, 0.2, 0), {"n": 8, "life": 0.6, "mat": "mix", "col": Color(0.7, 0.64, 0.55, 0.6), "ramp": "smoke", "size": 0.6, "v0": 0.5, "v1": 1.5, "dir": -aim, "spread": 40.0, "grav": Vector3(0, 0.3, 0), "curve": "puff"})

static func _aura(a: Actor, c: Color) -> void:
	var mg = VFX.mgr()
	if mg == null:
		return
	mg.emit(a.global_position + Vector3(0, 0.1, 0), {"n": 24, "life": 0.8, "mat": "add", "col": c, "size": 0.3, "shape": "ring", "rad": 0.8, "v0": 2.5, "v1": 5.0, "dir": Vector3.UP, "spread": 8.0, "grav": Vector3.ZERO, "ramp": "late", "critical": true})
	mg.glow(a.chest(), c, 2.0, 0.3)

static func _glint(a: Actor, delay: float) -> void:
	a.get_tree().create_timer(delay, false).timeout.connect(func():
		if is_instance_valid(a) and not a.is_dead and VFX.mgr() != null:
			var tip: Vector3 = MagicFX.hand_pos(a)
			VFX.mgr().emit(tip, {"n": 1, "exact": true, "life": 0.3, "lrand": 0.0, "mat": "star", "col": Color(1, 1, 0.85), "size": 0.9, "svar": 0.0, "v0": 0.0, "v1": 0.0, "grav": Vector3.ZERO, "curve": "flash", "critical": true})
			VFX.mgr().glow(tip, Color(1, 0.95, 0.8), 0.6, 0.25))
