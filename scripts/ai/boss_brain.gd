class_name BossBrain
extends RefCounted
## Boss fight director: phase transitions (visible: roar, banner, arena
## changes, summons, form change, rift transfer), telegraphed ability
## library, melee between abilities, escape logic.

var b
var target = null
var think_t := 0.0
var ability_cd := {}
var global_cd := 2.0
var casting := false
var spin_t := 0.0
var escape_checked := false
var signature := ""        # a phase's signature move (the Archmage's portal) — the opening act of that phase, not a dice roll
var _phase_t := 0.0

func _init(boss) -> void:
	b = boss

var retreating := false     # a visible retreat (Chronicles of Rivals) — the brain stops fighting
var dormant := 0.0          # awakening in its lair: the boss rises, roars, then fights (the hero keeps control)

func tick(delta: float) -> void:
	if retreating:
		return
	# fleeing to its escape portal: it runs, it does not fight (and can be cut down)
	if b.has_meta("flee_portal"):
		var ep = b.get_meta("flee_portal")
		if ep == null or not is_instance_valid(ep):
			b.remove_meta("flee_portal")
		else:
			var to: Vector3 = ep.global_position - b.global_position
			to.y = 0
			b.move_input = to.normalized() if to.length() > 0.3 else Vector3.ZERO
			if to.length() > 0.3:
				b.face_dir(to)
			return
	if dormant > 0.0:
		dormant -= delta
		b.move_input = Vector3.ZERO
		if b.hp < b.max_hp * 0.97:
			dormant = 0.0       # hit while waking: it fights at once
		return
	for k in ability_cd.keys():
		ability_cd[k] -= delta
	global_cd -= delta
	if spin_t > 0.0:
		spin_t -= delta
	var mind = b.mind
	if mind != null:
		mind.tick(delta)
	# the health thresholds are watched even while the boss is stunned: a
	# broken shell or a staggered boss still changes phase on time
	_phase_t -= delta
	if _phase_t <= 0.0:
		_phase_t = 0.2
		_check_phase()
	if not b.can_act():
		b.move_input = Vector3.ZERO
		return
	think_t -= delta
	if think_t <= 0.0:
		think_t = mind.think_interval() if mind != null else 0.3
		_pick_target()
		if mind != null and target != null:
			mind.think()
	if target == null or not is_instance_valid(target):
		target = null
		var home: Vector3 = b.arena_center - b.global_position
		home.y = 0
		b.move_input = home.normalized() * 0.5 if home.length() > 3.0 else Vector3.ZERO
		if home.length() < 3.0 and b.hp < b.max_hp:
			b.hp = minf(b.max_hp, b.hp + b.max_hp * 0.02 * delta)
		return
	if casting:
		b.move_input = Vector3.ZERO
		return
	var to: Vector3 = target.global_position - b.global_position
	to.y = 0
	var d := to.length()
	var dir = to.normalized() if d > 0.01 else b.facing
	if b.act.is_empty():
		b.face_dir(dir)
	if mind != null and mind.drive(delta, d, dir):
		return
	if global_cd <= 0.0 and _try_ability(d, dir):
		return
	var reach: float = b.natural_range + 0.6
	if d > reach:
		b.move_input = dir * (1.25 if b.statuses.has("enrage") else 1.0)
	else:
		b.move_input = Vector3.ZERO
		_melee(dir)

func _pick_target() -> void:
	var best = null
	var bd := 34.0
	# a lair boss is leashed: past the leash it forgets the target and goes home
	var lr: float = float(b.leash_radius)
	if lr > 0.0 and Vector2(b.global_position.x - b.arena_center.x, b.global_position.z - b.arena_center.z).length() > lr:
		target = null
		return
	for a in Game.actors_near(b.global_position, 34.0):
		if a.is_dead or not Game.is_enemy(b, a):
			continue
		if lr > 0.0 and Vector2(a.global_position.x - b.arena_center.x, a.global_position.z - b.arena_center.z).length() > lr + 6.0:
			continue
		var d: float = a.global_position.distance_to(b.global_position)
		if a.is_player:
			d -= 6.0
		if d < bd:
			bd = d
			best = a
	if best == null and target != null and is_instance_valid(target) and not target.is_dead and target.global_position.distance_to(b.global_position) < 60.0 and lr <= 0.0:
		return
	target = best

func _melee(dir: Vector3) -> void:
	if b.attack_cd > 0.0 or b.busy():
		return
	b.attack_cd = 1.6 if not b.statuses.has("enrage") else 1.1
	var anims := ["slash", "overhead", "slash2"]
	b.start_action("skill", 0.8, 0.55, {"anim": anims[randi() % 3], "cb": func():
		var info := {"amount": b.base_dmg, "dtype": b.natural_dtype, "src": b, "melee": true, "knock": 5.0}
		Combat.melee(b, b.natural_range + 0.8, 120.0, info)
		Audio.play_sfx("swing_heavy", b.global_position)})

func _check_phase() -> void:
	var phases: Array = b.def.phases
	var ratio: float = b.hp / maxf(1.0, b.max_hp)
	var np: int = b.phase
	for i in phases.size():
		if ratio <= phases[i].hp + 0.001:
			np = i
	if np > b.phase:
		b.phase = np
		_enter_phase(np)
	# escape (nemesis): strong bosses may flee at low health once
	if not escape_checked and ratio < 0.15 and b.can_escape and b.boss_id != "chronos_avatar" and Game.world and Game.world.dimension == "" and not b.has_meta("rival_id"):
		escape_checked = true
		if randf() < 0.22 and b.times_escaped < 1:
			_escape()

func _enter_phase(i: int) -> void:
	var ph: Dictionary = b.def.phases[i]
	Events.boss_phase.emit(b, i)
	Audio.play_sfx("boss_phase", b.global_position)
	Audio.play_sfx("boss_roar", b.global_position)
	b.start_action("skill", 1.2, 0.95, {"anim": "roar"})
	b.apply_status("invuln", 1.0)       # the transition beat only — no long immunity
	VFX.ring(b.global_position, 8.0, Color(1.0, 0.3, 0.2), 0.8)
	MagicFX.phase_burst(b.global_position, Combat.element_color(b.natural_dtype) if b.natural_dtype in ["fire", "ice", "lightning", "dark", "time", "energy"] else Color(1.0, 0.35, 0.2), clampf(float(b.def.get("scale", 1.5)), 1.0, 2.5))
	VFX.shake(0.5)
	var cine = Game.world.sys("cinematic") if Game.world and Game.world.has_method("sys") else null
	if cine and cine.has_method("play"):
		cine.play("boss", "%s — фаза %d" % [b.display_name, i + 1], String(ph.get("msg", "")), "cine_bossphase_%s_%d" % [b.boss_id, i], b.global_position + Vector3(0, 2.0, 0))
	if ph.has("msg"):
		Events.banner.emit("%s — фаза %d" % [b.display_name, i + 1], ph.msg, Color(1.0, 0.45, 0.3))
	# the phase change is an event: shockwave pushes the hero back, a short
	# slow-motion beat, a title card, and the arena changes with the boss
	var pl = Game.player
	if pl and is_instance_valid(pl) and pl.global_position.distance_to(b.global_position) < 10.0:
		var away: Vector3 = pl.global_position - b.global_position
		away.y = 0
		pl.knockback = away.normalized() * 8.0
	VFX.shock(b.global_position, 9.0, Color(1.0, 0.45, 0.3), 0.5)
	CombatFeel.slowmo(0.4, 0.25, "boss_phase", b)
	CombatFeel.flash(Color(1.0, 0.5, 0.35), 0.15)
	_arena_shift(i)
	if ph.get("enrage", false) or i >= 2:
		_rage_aura()
	if ph.get("enrage", false):
		b.apply_status("enrage", 9999.0)
		b.base_speed *= 1.2
	if ph.has("form"):
		var f: float = ph.form
		var tw = b.rig.create_tween()
		tw.tween_property(b.rig, "scale", b.rig.scale * f, 1.0)
		b.base_dmg *= 1.15
	if ph.get("arena", "") == "break" and Game.world:
		Game.world.boss_arena_break(b)
	if ph.has("speed"):
		b.base_speed *= float(ph.speed)
		b.apply_status("phase_fury", 9999.0, {"mods": {"aspd": float(ph.speed) - 1.0}})
	if ph.get("drop_parts", false):
		# the armour / shell breaks: plates fall, glowing cracks, faster boss
		for pn in b.parts.keys():
			if b.parts[pn] > 0.0:
				b.parts[pn] = 0.0
				if b.rig and b.rig.has_method("break_part"):
					b.rig.break_part(pn)
		b.stats["armor"] = float(b.stats.get("armor", 0.0)) * 0.5
	match str(ph.get("arena", "")):
		"collapse":
			# parts of the hall come down: new cover and dangerous spots
			for k in 5:
				var cp: Vector3 = MagicFX.ground_point(b.arena_center + Vector3(randf_range(-12, 12), 0, randf_range(-12, 12)))
				VFX.telegraph(cp, 2.2, 0.9 + 0.15 * k, Color(1.0, 0.5, 0.2))
				_later(0.9 + 0.15 * k, func():
					VFX.ground_impact(cp, 2.2)
					Combat.aoe(b, cp, 2.2, {"amount": b.base_dmg * 1.2, "dtype": "blunt", "src": b, "knock": 4.0}, false)
					StoneStructure.spawn("slab", cp, Vector3.FORWARD, {"life": 60.0, "solid": true, "hp": 260.0, "height": 1.3}))
		"nest_break":
			for k in 3:
				var np: Vector3 = MagicFX.ground_point(b.arena_center + Vector3(randf_range(-10, 10), 0, randf_range(-10, 10)))
				Zone.create("mud", b, np, 3.0, 30.0, {"amount": 0.0, "status": {"slow": 0.4}}, {"no_res": true})
	global_cd = 1.6
	ability_cd.clear()
	for ab in b.bonus_abilities:
		ability_cd[ab] = 2.0
	# a phase that drags the fight into another realm opens with it
	signature = ""
	for ab in ph.get("use", []):
		if str(b.def.abilities.get(ab, {}).get("type", "")) == "portal" and Game.world and Game.world.dimension == "":
			signature = ab
			break
	# the shield follows its own state machine (ends now, cool-down kept)
	if b.shield != null:
		b.shield.on_phase()
	if b.mind != null:
		b.mind.on_phase(i, ph)

func _available() -> Array:
	var ph: Dictionary = b.def.phases[b.phase]
	var out: Array = []
	for ab in ph.use + b.bonus_abilities:
		if b.disabled_abilities.has(ab):
			continue
		if ability_cd.get(ab, 0.0) > 0.0:
			continue
		var sp: Dictionary = b.def.abilities.get(ab, {})
		if sp.get("type", "") == "shield" and (b.shield == null or not b.shield.can_start()):
			continue
		if sp.get("type", "") == "summon" and _adds_alive() >= 4:
			continue      # a capped number of helpers
		out.append(ab)
	return out

func _adds_alive() -> int:
	var n := 0
	for a in Game.actors_near(b.global_position, 40.0):
		if not a.is_dead and a != b and a.team == "boss":
			n += 1
	return n

## Situational value of an ability (bosses choose, they do not roll dice).
func _score(typ: String, spec: Dictionary, d: float) -> float:
	var hpf: float = b.hp / maxf(1.0, b.max_hp)
	match typ:
		"cleave", "spin":
			return 0.8 if d < 5.5 else 0.0
		"slam", "nova", "quake":
			return 0.75 if d < float(spec.get("radius", 5.0)) + 0.5 else 0.15
		"blink":
			# a keeper-of-distance blinks to escape a melee hero, not at random
			if b.get("mind") != null and bool(b.mind.A.get("keep_away", false)):
				return 0.85 if d < 4.0 else 0.0
			return 0.85 if d < 4.0 else 0.2
		"fan", "volley", "beam", "missiles", "strikes", "hook":
			return 0.65 if d > 4.5 else 0.3
		"charge":
			return 0.7 if d > 6.0 else 0.1
		"summon":
			return 0.55 if _adds_alive() < 2 else 0.2
		"slowzone", "mines", "portal":
			return 0.45
		"shield":
			# a shield when pressed, not as a permanent state
			return 0.85 if hpf < 0.92 and d < 14.0 else 0.0
		"rock_throw", "breath", "chain", "web", "poison_zone", "roots", "echo_strike":
			return 0.65 if d > 3.0 else 0.35
		"leap", "dive", "burrow":
			return 0.7 if d > 5.0 else 0.2
		"combo", "tail":
			return 0.8 if d < 5.0 else 0.0
		"ceiling", "platforms", "cataclysm_quake", "ages_wrath":
			return 0.6
		"armor_up", "parry_stance", "ethereal":
			return 0.6 if hpf < 0.85 else 0.25
		"regen":
			return 0.75 if hpf < 0.6 else 0.0
		"decoys", "haste", "pull", "bone_wall":
			return 0.5
	return 0.4

func _try_ability(d: float, dir: Vector3) -> bool:
	if signature != "":
		var sab := signature
		signature = ""
		var sspec: Dictionary = b.def.abilities.get(sab, {})
		if not sspec.is_empty() and not b.disabled_abilities.has(sab) and Game.world and Game.world.dimension == "":
			ability_cd[sab] = float(sspec.get("cd", 6.0))
			global_cd = 1.8
			_do(str(sspec.type), sspec, dir)
			return true
	var av := _available()
	if av.is_empty():
		return false
	# every candidate is scored ONCE (situation × the mind's tactics, habits,
	# chain and mana) and ranked — a consistent order, no dice in the sort
	var ranked: Array = []
	for ab in av:
		var spec: Dictionary = b.def.abilities.get(ab, {})
		if spec.is_empty():
			continue
		var typ := str(spec.get("type", ""))
		var s := _score(typ, spec, d)
		if s <= 0.0:
			continue
		if b.mind != null:
			s *= b.mind.ability_weight(typ, spec, d)
			if s <= 0.0:
				continue
		ranked.append([s + randf() * 0.15, ab])
	ranked.sort_custom(func(x, y): return float(x[0]) > float(y[0]))
	for e in ranked:
		if float(e[0]) < 0.25:
			break
		var ab: String = e[1]
		var spec: Dictionary = b.def.abilities.get(ab, {})
		var typ: String = spec.type
		if typ in ["cleave", "spin"] and d > 6.0:
			continue
		if typ == "slam" and d > spec.get("radius", 5.0) + 1.0:
			continue
		if typ == "portal" and (Game.world == null or Game.world.dimension != ""):
			ability_cd[ab] = 999.0
			continue
		ability_cd[ab] = spec.get("cd", 6.0) * (0.75 if b.statuses.has("enrage") else 1.0)
		global_cd = 1.2 if b.statuses.has("enrage") else 1.8
		if b.mind != null:
			global_cd = b.mind.on_ability(typ)
		_do(typ, spec, dir)
		return true
	return false

## A boss blow: base (≈ 9 % of a same-level hero's HP) × the ability's
## multiplier × k (a share for volleys and multi-tick moves) × phase / ritual.
func _dmg(spec: Dictionary, k := 1.0) -> Dictionary:
	var m := 1.0
	if b.mind != null:
		m = b.mind.phase_dmg * (1.15 if b.mind.empowered else 1.0)
	var big: bool = float(spec.get("dmg", 1.0)) * k >= 1.5
	return {"amount": b.base_dmg * float(spec.get("dmg", 1.0)) * k * m, "dtype": spec.get("dtype", b.natural_dtype), "src": b, "melee": false,
		"knock": 4.0, "boss": true, "heavy": big}

func _later(t: float, cb: Callable) -> void:
	b.get_tree().create_timer(t, false).timeout.connect(func():
		if is_instance_valid(b) and not b.is_dead:
			cb.call())

func _cast(dur: float) -> void:
	casting = true
	_later(dur, func(): casting = false)

var used := {}               # "phase:type" -> times (fight log: tests, bestiary hints)

func _do(typ: String, spec: Dictionary, dir: Vector3) -> void:
	var uk := "%d:%s" % [b.phase, typ]
	used[uk] = int(used.get(uk, 0)) + 1
	var col: Color = Combat.element_color(spec.get("dtype", b.natural_dtype))
	var tpos: Vector3 = target.global_position if target and is_instance_valid(target) else b.global_position + dir * 5.0
	match typ:
		"cleave":
			var r: float = spec.get("radius", 4.5)
			var arc: float = spec.get("arc", 120.0)
			VFX.telegraph(b.global_position, r, 0.7, Color(1, 0.2, 0.1), "cone", dir, arc)
			b.start_action("skill", 1.0, 0.75, {"anim": "slash", "heavy": true, "track": true})
			_cast(0.9)
			_later(0.7, func():
				# stopped by a clash or a perfect parry in the meantime
				if float(b.get_meta("clash_cancel_until", 0.0)) > Time.get_ticks_msec() / 1000.0 or b.statuses.has("stun"):
					return
				var f: Vector3 = b.facing       # it turned with the hero while winding up
				for a in Game.actors_near(b.global_position, r + 1.0):
					if a.is_dead or not Game.is_enemy(b, a):
						continue
					var to: Vector3 = a.global_position - b.global_position
					to.y = 0
					if to.length() - a.radius() <= r and (to.length() < 1.0 or f.angle_to(to.normalized()) <= deg_to_rad(arc * 0.5)):
						var hv := _dmg(spec)
						hv.melee = true        # a weapon swing: can be blocked and parried
						hv.heavy = true        # a perfect parry of it staggers the boss
						Combat.deal(b, a, hv)
				Audio.play_sfx("swing_heavy", b.global_position)
				VFX.slash(b.global_position + Vector3(0, 1.0, 0), f, r, arc, "slash", Color(1.0, 0.7, 0.5))
				VFX.ground_impact(b.global_position + f * r * 0.6, 1.6)
				VFX.shake(0.25))
		"slam", "nova":
			var r2: float = spec.get("radius", 5.0)
			VFX.telegraph(b.global_position, r2, 0.9 if typ == "slam" else 1.1, col if typ == "nova" else Color(1, 0.2, 0.1))
			b.start_action("skill", 1.2, 0.75, {"anim": "slam" if typ == "slam" else "cast"})
			_cast(1.1)
			_later(0.9 if typ == "slam" else 1.1, func():
				VFX.explosion(b.global_position, r2, col if typ == "nova" else Color(0.8, 0.7, 0.5))
				var inf := _dmg(spec)
				if typ == "nova" and spec.get("dtype", "") == "ice":
					inf.status = {"slow": 0.4}
				Combat.aoe(b, b.global_position, r2, inf, false))
		"charge":
			var len := minf(14.0, b.global_position.distance_to(tpos) + 3.0)
			var f2: Vector3 = dir
			VFX.telegraph(b.global_position, 1.3, 0.6, Color(1, 0.2, 0.1), "line", f2, 360.0, len)
			_cast(1.1)
			_later(0.6, func():
				var start: Vector3 = b.global_position
				# a physical rush across the arena (no 40 m/s shove): walls and bodies stop it
				var cdur := Motion.dash_dur(len) * 1.15
				b.dash_to(f2, len, cdur, "charge")
				b.start_action("skill", cdur + 0.15, 0.1, {"anim": "thrust"})
				_later(cdur, func():
					_dust_trail(start, b.global_position)
					for a in Game.actors_near((start + b.global_position) * 0.5, len):
						if a.is_dead or not Game.is_enemy(b, a):
							continue
						var cp := Geometry3D.get_closest_point_to_segment(a.global_position, start, b.global_position)
						if cp.distance_to(a.global_position) < 2.0:
							Combat.deal(b, a, _dmg(spec))
					VFX.shake(0.3)))
		"fan":
			var n: int = spec.get("count", 5)
			b.start_action("skill", 0.6, 0.5, {"anim": "cast" if b.def.rig != "humanoid" or not b.def.has("weapon") or ItemDB.base(b.def.weapon).get("cat", "") == "staff" else "shoot"})
			# an even fan has no middle ray: ±8° of a 6-shot fan passes 1.3 m either side of
			# a hero at 9 m, so whoever just stood still was never hit — shift it half a step
			# to a random side so one ray always flies straight at the target
			var half: float = (40.0 / maxf(1.0, n - 1)) * (1.0 if randf() < 0.5 else -1.0) if n % 2 == 0 else 0.0
			_later(0.3, func():
				for i in n:
					var a2: float = deg_to_rad(-40.0 + 80.0 * i / maxf(1.0, n - 1) + half)
					var kind := "magic" if spec.get("dtype", "") in ["fire", "ice", "dark", "time", "lightning"] else "bullet"
					Projectile.spawn(b, b.chest() + dir * 1.2, dir.rotated(Vector3.UP, a2) * (20.0 if kind == "magic" else 40.0), _dmg(spec, BossBalance.per_projectile(n)), kind, {"range": 26.0, "color": col, "splash": 1.5 if kind == "magic" else 0.0})
				Audio.play_sfx("fire_cast" if spec.get("dtype", "") == "fire" else "gun_rifle", b.global_position))
		"volley", "strikes":
			var n2: int = spec.get("count", 5)
			b.start_action("skill", 0.8, 0.5, {"anim": "cast"})
			for i in n2:
				var off := Vector3(randf_range(-6, 6), 0, randf_range(-6, 6)) if i > 0 else Vector3.ZERO
				var pt: Vector3 = tpos + off
				if Game.world:
					pt.y = Game.world.ground_height(pt)
				var delay := 0.9 + i * (0.12 if typ == "volley" else 0.2)
				VFX.telegraph(pt, 2.4, delay, col)
				_later(delay, func():
					if typ == "strikes":
						MagicFX.sky_strike(pt, col, 2.4)
						Audio.play_sfx("thunder", pt, -6.0)
					else:
						VFX.explosion(pt, 2.4, col)
						Audio.play_sfx("explosion", pt, -6.0)
					Combat.aoe(b, pt, 2.4, _dmg(spec, 0.8), false))
		"shield":
			if b.shield != null and b.shield.start(spec):
				_cast(float(spec.get("charge", 1.5)))
		"summon":
			var eid: String = spec.get("enemy", "skeleton")
			var cnt: int = spec.get("count", 2)
			b.start_action("skill", 1.0, 0.6, {"anim": "roar" if typ == "summon" else "cast"})
			_cast(0.9)
			var adds: Array = []
			MagicFX.summon_circle(b.global_position, 3.0, col)
			if Game.world and Game.world.get("spawner"):
				for i in cnt:
					var p2: Vector3 = b.global_position + Vector3(randf_range(-5, 5), 0, randf_range(-5, 5))
					if _adds_alive() + adds.size() >= 4:
						break
					var m = Game.world.spawner.spawn_enemy(eid, p2, maxi(1, b.level - 1))
					if m:
						m.team = "boss"
						m.set_meta("boss_add", b.get_instance_id())
						adds.append(m)
						MagicFX.summon_puff(p2 + Vector3(0, 1, 0), col)
		"beam":
			var f3: Vector3 = dir
			VFX.telegraph(b.global_position, 0.9, 0.8, col, "line", f3, 360.0, 22.0)
			b.start_action("skill", 1.1, 0.7, {"anim": "cast"})
			_cast(1.0)
			_later(0.8, func():
				var s: Vector3 = b.chest()
				var e: Vector3 = s + f3 * 22.0
				_boss_beam(s, e, col)
				Audio.play_sfx("laser", b.global_position)
				for a in Game.actors_near(b.global_position + f3 * 11.0, 13.0):
					if a.is_dead or not Game.is_enemy(b, a):
						continue
					var cp2 := Geometry3D.get_closest_point_to_segment(a.chest(), s, e)
					if cp2.distance_to(a.chest()) < 1.4 and Combat.line_of_sight(s, a.chest()):
						Combat.deal(b, a, _dmg(spec)))
		"blink":
			var dest: Vector3 = tpos + Vector3(randf_range(-5, 5), 0, randf_range(-5, 5))
			if b.get("mind") != null and bool(b.mind.A.get("keep_away", false)):
				# away from the hero to the middle of its fighting band, then a
				# visible recovery: the blink buys distance, not a free volley
				var away: Vector3 = b.global_position - tpos
				away.y = 0.0
				if away.length() < 0.3:
					away = -b.facing
				var band: Vector2 = b.mind.A.range
				var ang := randf_range(-0.6, 0.6)
				dest = tpos + away.normalized().rotated(Vector3.UP, ang) * ((band.x + band.y) * 0.5)
				b.mind.after_blink()
			if Game.world:
				dest.y = Game.world.ground_height(dest) + 0.1
			if not Motion.innate_teleport(b):
				# no spatial power (a clockwork duelist, a soldier): a fast flanking dash instead
				var fl: Vector3 = Spells._safe_dest(b, dest) - b.global_position
				fl.y = 0.0
				b.dash_to(fl, minf(10.0, fl.length()), Motion.dash_dur(minf(10.0, fl.length())), "side")
				return
			var bsch := MagicFX.school_from_color(col)
			if not (bsch in ["fire", "ice", "lightning", "dark", "time", "energy"]):
				bsch = "dark"
			var from: Vector3 = b.global_position
			MagicFX.blink_out(b, bsch)
			b.global_position = dest
			b.reset_physics_interpolation()
			MagicFX.blink_in(b, from, bsch)
			Audio.play_sfx("teleport", dest)
		"slowzone":
			Zone.create("timeslow", b, tpos, 5.0, 6.0, {})
			Audio.play_sfx("time_slow", tpos)
		"portal":
			if Game.world and Game.world.has_method("enter_dimension"):
				_cast(1.5)
				b.apply_status("invuln", 2.0)
				VFX.ring(b.global_position, 6.0, Color(0.6, 0.2, 1.0), 1.0)
				MagicFX.ground_rune(b.global_position, "rift", Color(0.6, 0.3, 1.0), 3.5, 1.6, 2.5, 1.0)
				Audio.play_sfx("portal_open", b.global_position)
				# the boss speaks before it drags the fight into its own realm
				var line: String = str(b.def.get("portal_line", "«Здесь ты силён. Посмотрим, каков ты в моём мире!»"))
				VFX.text(b.chest() + Vector3(0, 1.4, 0), line, Color(0.9, 0.6, 1.0))
				Events.notify.emit("%s: %s" % [b.display_name, line], Color(0.9, 0.6, 1.0))
				b.set_meta("arena_changed", true)
				_later(1.2, func(): Game.world.enter_dimension(spec.get("dimension", "distorted"), {"boss": b}))
		"hook":
			var f4: Vector3 = dir
			VFX.telegraph(b.global_position, 0.8, 0.6, Color(1, 0.2, 0.1), "line", f4, 360.0, 14.0)
			b.start_action("skill", 0.9, 0.6, {"anim": "throw"})
			_later(0.6, func():
				if target and is_instance_valid(target) and not target.is_dead:
					var cp3 := Geometry3D.get_closest_point_to_segment(target.global_position, b.global_position, b.global_position + f4 * 14.0)
					if cp3.distance_to(target.global_position) < 1.6 and not target.invulnerable():
						VFX.beam(b.chest(), target.chest(), Color(0.7, 0.7, 0.75), 0.3, 0.06, false)
						target.knockback = (b.global_position - target.global_position).normalized() * 16.0
						Combat.deal(b, target, _dmg(spec))
						target.apply_status("slow", 1.5, {"f": 0.5})
				Audio.play_sfx("swing", b.global_position))
		"spin":
			var r3: float = spec.get("radius", 4.0)
			b.start_action("skill", 2.0, 0.05, {"anim": "spin"})
			for i in 5:
				_later(0.4 * i, func():
					VFX.slash(b.global_position + Vector3(0, 1.0, 0), b.facing.rotated(Vector3.UP, 1.3 * i), r3, 360.0, "spin", Color(1, 0.7, 0.5))
					VFX.shock(b.global_position, r3, Color(1, 0.6, 0.4, 0.6), 0.25)
					Combat.aoe(b, b.global_position, r3, _dmg(spec, 0.45), false)
					Audio.play_sfx("swing_heavy", b.global_position, -4.0))
		"quake":
			b.start_action("skill", 1.2, 0.5, {"anim": "slam"})
			_cast(1.0)
			var f5: Vector3 = dir
			for i in 4:
				var pq: Vector3 = b.global_position + f5 * (3.0 + 3.0 * i)
				VFX.telegraph(pq, 2.6, 0.7 + i * 0.2, Color(1, 0.3, 0.1))
				_later(0.7 + i * 0.2, func():
					VFX.explosion(pq, 2.6, Color(0.7, 0.55, 0.4))
					Combat.aoe(b, pq, 2.6, _dmg(spec, 0.8), false))
		"missiles":
			var n3: int = spec.get("count", 4)
			b.start_action("skill", 0.8, 0.4, {"anim": "cast"})
			for i in n3:
				_later(0.15 * i, func():
					var d3: Vector3 = dir.rotated(Vector3.UP, randf_range(-1.2, 1.2))
					Projectile.spawn(b, b.chest() + Vector3(0, 1.0, 0), d3 * 14.0 + Vector3(0, 3, 0), _dmg(spec, BossBalance.per_projectile(n3)), "magic", {"range": 30.0, "homing": 1.2, "splash": 2.0, "color": col}))
			Audio.play_sfx("plasma", b.global_position)
		"mines":
			var n4: int = spec.get("count", 6)
			for i in n4:
				var pm: Vector3 = b.global_position + Vector3(randf_range(-9, 9), 0, randf_range(-9, 9))
				if Game.world:
					pm.y = Game.world.ground_height(pm)
				Zone.create("mine", b, pm, 1.2, 20.0, _dmg(spec, 0.7))
			Audio.play_sfx("reload", b.global_position)
		_:
			BossMoves.run(self, typ, spec, dir)

func can_portal_escape() -> bool:
	if Game.world == null or Game.world.dimension != "" or Game.mode != "world" or b.has_meta("rival_id"):
		return false
	var ab: Dictionary = b.def.get("abilities", {})
	return b.def.get("caster", false) or ab.has("portal") or ab.has("blink")

## Escape: a visible retreat the hero can stop (Rivals); the old instant
## vanish stays only as a fallback when the Chronicles are switched off.
func _escape() -> void:
	b.times_escaped += 1
	# casters and blinkers tear a portal open and run for it — the hero can
	# stop them on the way or follow them through (FACTIONS & RIFTS §6)
	if can_portal_escape():
		if EscapePortal.open_for(b, target) != null:
			return
	if Rivals.inst != null:
		var r := Rivals.track(b, "boss")
		if not r.is_empty() and b.mind != null:
			r["habits"] = b.mind.export_habits()      # it will remember how the hero fights
		if not r.is_empty() and bool(r.can_retreat):
			Rivals.inst.begin_retreat(b, r)
			return
	Events.banner.emit("%s отступает!" % b.display_name, "Он запомнит эту встречу и вернётся сильнее.", Color(1.0, 0.6, 0.3))
	MagicFX.blink_out(b, "dark")
	var mg = VFX.mgr()
	if mg:
		mg.emit(b.chest(), {"n": 30, "life": 1.6, "mat": "mix", "col": Color(0.15, 0.14, 0.16, 0.85), "ramp": "smoke", "size": 2.0, "shape": "sphere", "rad": 1.2, "v0": 1.0, "v1": 3.0, "damp": 2.0, "grav": Vector3(0, 0.5, 0), "curve": "puff", "critical": true})
	Audio.play_sfx("teleport", b.global_position)
	if Game.world and Game.world.has_method("on_boss_escaped"):
		Game.world.on_boss_escaped(b, target)
	b.queue_free()

# ---------------------------------------------------------------- visuals only
func _dust_trail(a: Vector3, e: Vector3) -> void:
	var mg = VFX.mgr()
	if mg == null or a.distance_to(e) < 0.5:
		return
	var d := e - a
	d.y = 0
	var bs := Basis.looking_at(d.normalized() if d.length() > 0.01 else Vector3.FORWARD, Vector3.UP)
	mg.emit((a + e) * 0.5 + Vector3(0, 0.3, 0), {"n": int(6 + d.length() * 2.0), "life": 1.0, "mat": "mix", "col": Color(0.7, 0.62, 0.5, 0.7), "ramp": "smoke", "size": 1.4, "shape": "box", "box": Vector3(0.8, 0.2, d.length() * 0.5), "basis": bs, "v0": 0.5, "v1": 1.5, "dir": Vector3.UP, "spread": 50.0, "damp": 2.0, "grav": Vector3(0, 0.2, 0), "curve": "puff", "critical": true})
	VFX.ground_impact(e, 2.0)

func _boss_beam(s: Vector3, e: Vector3, col: Color) -> void:
	VFX.beam(s, e, col, 0.4, 0.5, false)
	VFX.beam(s, e, Color(1, 1, 1), 0.3, 0.15, false)
	var mg = VFX.mgr()
	if mg == null:
		return
	var d := e - s
	mg.emit((s + e) * 0.5, {"n": 30, "life": 0.5, "mat": "add", "col": col, "size": 0.3, "shape": "box", "box": Vector3(0.3, 0.3, d.length() * 0.5), "basis": Basis.looking_at(d.normalized() if d.length() > 0.01 else Vector3.FORWARD, Vector3.UP), "v0": 0.5, "v1": 2.0, "grav": Vector3.ZERO, "curve": "shrink", "critical": true})
	mg.glow(s, col, 2.0, 0.4)
	mg.light((s + e) * 0.5, col, 4.0, 10.0, 0.35)
	mg.decal(MagicFX.ground_point(e), "scorch", 2.0, 12.0, randf() * TAU)


## Arena reacts to the phase: hazards in the boss's element around the arena.
## Every hazard is announced on the ground first (1.2 s), their number is
## capped, and a 100° sector toward the hero always stays free — there is
## always a safe path (§12).
## Arena hazards are announced this long before they strike (§12), and
## a 100° sector toward the hero always stays clear (a safe path).
const HAZARD_WARN := 1.2
var last_hazards: Array = []

func _arena_shift(i: int) -> void:
	var center: Vector3 = b.arena_center if b.get("arena_center") != null and b.arena_center != Vector3.ZERO else b.global_position
	var dt: String = String(b.natural_dtype)
	var n := mini(3 + i * 2, 7)
	var safe_a := 0.0
	if target != null and is_instance_valid(target):
		var tv: Vector3 = target.global_position - center
		safe_a = atan2(tv.z, tv.x)
	var placed := 0
	last_hazards.clear()
	for k in n * 2:
		if placed >= n:
			break
		var a := safe_a + deg_to_rad(50.0) + (TAU - deg_to_rad(100.0)) * (float(placed) + randf() * 0.6) / float(n)
		var p: Vector3 = MagicFX.ground_point(center + Vector3(cos(a), 0, sin(a)) * randf_range(6.0, 11.0))
		placed += 1
		var col := Combat.element_color(dt) if dt in ["fire", "ice", "lightning", "dark", "time", "energy"] else Color(1.0, 0.5, 0.2)
		VFX.telegraph(p, 1.8, HAZARD_WARN, col)
		last_hazards.append(p)
		var pp := p
		_later(HAZARD_WARN, func(): _hazard(pp, dt))

func _hazard(p: Vector3, dt: String) -> void:
	match dt:
		"fire":
			Zone.create("fire", b, p, 1.4, 8.0, {"amount": 6.0 + b.level, "dtype": "fire", "status": {"burn": 4.0}})
		"ice":
			MagicFX.ice_spikes(p, 1.6, 4)
			Zone.create("blizzard", b, p, 1.6, 6.0, {"amount": 4.0 + b.level, "dtype": "ice", "status": {"slow": 0.5}})
		"lightning", "energy":
			MagicFX.sky_strike(p, Color(0.8, 0.85, 1.0), 2.0)
			Combat.aoe(b, p, 2.0, {"amount": 10.0 + b.level * 1.5, "dtype": "lightning"})
		"dark", "time":
			Zone.create("timeslow" if dt == "time" else "dark", b, p, 1.8, 7.0, {"amount": 5.0 + b.level, "dtype": "dark"}, {"hostile_all": false})
		_:
			VFX.decal(p, "crack", 3.0, 25.0, randf() * TAU)
			VFX.ground_impact(p, 2.0)

## Persistent rage aura: embers swirling around the boss.
func _rage_aura() -> void:
	if b.rig == null or b.rig.has_node("RageAura"):
		return
	var pr := CPUParticles3D.new()
	pr.name = "RageAura"
	pr.amount = CombatFeel.particles(26)
	pr.lifetime = 1.0
	pr.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	pr.emission_sphere_radius = 1.2 * float(b.def.get("scale", 1.5))
	pr.direction = Vector3.UP
	pr.spread = 25.0
	pr.gravity = Vector3(0, 2.0, 0)
	pr.initial_velocity_min = 0.6
	pr.initial_velocity_max = 1.6
	pr.mesh = MeshLib.box(Vector3(0.08, 0.08, 0.08))
	var c := Combat.element_color(b.natural_dtype) if b.natural_dtype in ["fire", "ice", "lightning", "dark", "time", "energy"] else Color(1.0, 0.3, 0.15)
	pr.material_override = MeshLib.glow(c, 3.0)
	pr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pr.position.y = 1.4
	b.rig.add_child(pr)
