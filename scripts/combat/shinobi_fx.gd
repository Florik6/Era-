class_name ShinobiFX
## SHINOBI ARTS — the components of DBShinobi that the art components of
## ArtsFX do not cover («s_…»). Real game logic with its own look: a disc
## that opens into an area of cuts, an energy silhouette that repeats a
## strike, protective layers, a lightning beast that needs a storm, cages,
## pillars and fire vortices, eye states that drain mana, illusions that can
## be escaped, a guardian spirit on a real skeleton with animations that
## does not fit indoors, gravity that really moves bodies, a mark-bound
## teleport, a prepared substitute and a local mist.

static var stats := {"runs": 0, "by_c": {}, "discs": 0, "spirits": 0, "spirit_refused": 0, "substitutes": 0, "fate_undone": 0, "loops_broken": 0,
	"wills": 0, "pulls": 0, "folds": 0, "mist": 0, "kirin_refused": 0, "black_fire_doused": 0}
static var marks := {}         # actor_id -> {pos, era, world, node}
const MODEL := "res://assets/thirdparty/vuena_blocky_characters/blocky_03_knight.glb"

static func run(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	stats.runs += 1
	stats.by_c[f.c] = int(stats.by_c.get(f.c, 0)) + 1
	match str(f.c):
		"s_disc": _disc(a, e, f, aim, power)
		"s_spiral_double": _spiral_double(a, e, f, aim, power)
		"s_layer": _layer(a, e, f)
		"s_shards": _shards(a, e, f, aim, power)
		"s_galaxy": _galaxy(a, e, f, aim, power)
		"s_discharge": _discharge(a, e, f, power)
		"s_point_strike": _point_strike(a, e, f, aim, power)
		"s_kirin": _kirin(a, e, f, aim, power)
		"s_storm_cage": _storm_cage(a, e, f, aim, power)
		"s_zones_strike": _zones_strike(a, e, f, aim, power)
		"s_shape_flame": _shape_flame(a, e, f, power)
		"s_flame_blade": _flame_blade(a, e, f)
		"s_fire_ring": _fire_ring(a, e, f, power)
		"s_flame_cage": _flame_cage(a, e, f, aim, power)
		"s_throne_vis": _throne_vis(a, e, f)
		"s_vortices": _vortices(a, e, f, aim, power)
		"s_spirit": _spirit(a, e, f, power)
		"s_spirit_weapon": _spirit_weapon(a, e, f, aim, power)
		"s_mirror_guard": _mirror_guard(a, e, f)
		"s_seal_blade": _seal_blade(a, e, f, aim, power)
		"s_eye": _eye(a, e, f)
		"s_inner_moon": _inner_moon(a, e, f, aim, power)
		"s_will_thread": _will_thread(a, e, f, aim)
		"s_fold_near": _fold_near(a, e, f, aim)
		"s_fold_far": _fold_far(a, e, f, aim, power)
		"s_fate_undo": _fate_undo(a, e, f)
		"s_loop": _loop(a, e, f, aim)
		"s_repulse": _repulse(a, e, f, power)
		"s_pull": _pull(a, e, f, aim, power)
		"s_gravity_core": _gravity_core(a, e, f, aim, power)
		"s_flash_mark": _flash_mark(a, e, f)
		"s_flicker": _flicker(a, e, f, aim)
		"s_substitute": _substitute(a, e, f)
		"s_guardian": _guardian(a, e, f, aim)
		"s_tether": _tether(a, e, f, aim, power)
		"s_zero_g": _zero_g(a, e, f, aim, power)
		"s_mist": _mist(a, e, f)
		"s_air_bullets": _air_bullets(a, e, f, aim, power)
		"s_steam_trail": _steam_trail(a, e, f, aim, power)
		_:
			# no handler: a development error, said out loud (never a silent «use»)
			stats["missing"] = int(stats.get("missing", 0)) + 1
			push_error("ERA dev error: no effect handler for component «%s» of «%s»" % [str(f.c), str(e.get("id", "?"))])
			if a != null and is_instance_valid(a) and a.get("is_player") == true:
				Events.notify.emit("Ошибка разработки: у «%s» нет обработчика эффекта «%s»" % [str(e.get("name", "?")), str(f.c)], Color(1.0, 0.4, 0.4))

static func _info(a, e, f, power) -> Dictionary:
	return ArtsFX._info(a, e, f, power)

static func _ok(a) -> bool:
	return a != null and is_instance_valid(a) and not a.is_dead

static func _col(e: Dictionary) -> Color:
	return ArtsFX._col(e)

static func _later(a, t: float, cb: Callable) -> void:
	AbilityExec._later(a, t, cb)

# ============================================================== I · spiral
## «Кружащий диск ветра»: a bladed disc that opens into an area of cuts.
static func _disc(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	var c := _col(e)
	var look := Node3D.new()
	ArtsFX.spiral_sphere(look, 0.3, c)
	var ring := MeshInstance3D.new()
	ring.mesh = MeshLib.torus(0.7, 0.9)
	ring.material_override = ArtsFX._gmat(c.lightened(0.4), 0.8, 2.6)
	ring.scale = Vector3(1, 0.08, 1)
	look.add_child(ring)
	for i in 4:
		var blade := MeshInstance3D.new()
		blade.mesh = MeshLib.prism(Vector3(0.35, 1.3, 0.04))
		blade.material_override = ArtsFX._gmat(Color(0.9, 0.97, 1.0), 0.75, 2.8)
		blade.position = Vector3(cos(TAU * i / 4.0), 0, sin(TAU * i / 4.0)) * 0.95
		blade.rotation = Vector3(PI * 0.5, -TAU * i / 4.0, 0)
		look.add_child(blade)
	var sp := ArtsFX.Spinner.new()
	sp.rate = Vector3(0, 22.0, 0)
	look.add_child(sp)
	var t = ArtsFX._target(a, aim, float(f.get("rng", 20.0)), 30.0)
	var from: Vector3 = MagicFX.hand_pos(a) if a.rig != null else a.chest()
	var dir := aim
	if t != null:
		dir = (t.chest() - from).normalized()
	var o := ArtsFX.make_orb(a, e, f, power, from + dir * 0.4, dir * float(f.get("spd", 16.0)), look)
	o.radius = 0.8
	o.on_hit = func(orb, _tgt):
		orb.pierce = 0
	o.on_end = func(orb):
		_cut_storm(a, e, f, power, orb.global_position, c)
	stats.discs += 1
	Audio.play_sfx("art_spiral", from, -4.0)

static func _cut_storm(a, e: Dictionary, f: Dictionary, power: float, p: Vector3, c: Color) -> void:
	var r := float(f.get("r", 3.0))
	var ticks := int(f.get("ticks", 12))
	var dur := float(f.get("dur", 3.0))
	var dome := ArtsFX._node(p)
	var dm := MeshInstance3D.new()
	dm.mesh = MeshLib.sphere(r, 16, 10)
	dm.material_override = ArtsFX._gmat(c, 0.18, 1.2)
	dome.add_child(dm)
	ArtsFX._fade_free(dome, dur)
	ArtsFX.tex_flash(p, "effect_1", r * 2.2, c, 0.5)
	var info := _info(a, e, f, power)
	info.amount = float(info.amount) / float(ticks)
	info.status = {"bleed": 3.0}
	for i in ticks:
		_later(a, dur * float(i) / float(ticks), func():
			var src = a if _ok(a) else null
			for k in 3:
				var an := randf() * TAU
				VFX.beam(p + Vector3(cos(an), 0.4 + randf(), sin(an)) * r * 0.8, p - Vector3(cos(an), -0.6, sin(an)) * r * 0.8, Color(0.9, 0.97, 1.0), 0.08, 0.04)
			for tt in ArtsFX._foes(src, p, r):
				ArtsFX._hit(src, tt, info))
	Audio.play_sfx("slash_air", p, -2.0)

## «Спиральный двойник»: an energy silhouette repeats the spiral strike.
static func _spiral_double(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	var t = ArtsFX._target(a, aim, float(f.get("rng", 10.0)), 60.0)
	if t == null:
		return
	var c := _col(e)
	var sil := ArtsFX._node(a.global_position)
	if a.rig != null:
		MagicFX.ghost(a, c, 0.9, a.global_position)
	MeshLib.part(sil, MeshLib.capsule(0.32, 1.7), ArtsFX._gmat(c, 0.45, 2.0), Vector3(0, 0.9, 0), Vector3.ZERO, Vector3.ONE, false)
	var hand := Node3D.new()
	sil.add_child(hand)
	hand.position = Vector3(0, 1.1, 0.4)
	ArtsFX.spiral_sphere(hand, 0.25, c)
	var dest: Vector3 = t.global_position - (t.global_position - a.global_position).normalized() * 1.0
	var tw := sil.create_tween()
	tw.tween_property(sil, "global_position", dest, 0.35)
	var tid: int = t.get_instance_id()
	_later(a, 0.36, func():
		var tt = instance_from_id(tid)
		if tt == null or not is_instance_valid(tt) or tt.is_dead:
			sil.queue_free()
			return
		var ff := {"size": 0.3, "hits": 4, "mult": float(f.get("mult", 0.8)), "knock": 7.0, "mode": "palm"}
		var dir: Vector3 = (tt.global_position - dest).normalized()
		ArtsFX._spiral_contact(a if _ok(a) else null, e, ff, power, dest + Vector3(0, 1.1, 0) + dir * 0.6, dir, tid, c)
		ArtsFX._fade_free(sil, 0.5))

## Protective layers: spiral screen, abyss flame armor (see on_hurt).
static func _layer(a, e: Dictionary, f: Dictionary) -> void:
	var kind := str(f.get("kind", "spiral"))
	var dur := float(f.get("dur", 8.0))
	a.apply_status("sh_layer", dur, {"kind": kind, "proj": float(f.get("proj", 0.5)), "melee": float(f.get("melee", 0.2)), "thorns": bool(f.get("thorns", false))})
	var root := Node3D.new()
	a.add_child(root)
	root.position = Vector3(0, 1.0, 0)
	var c := _col(e)
	for i in 3:
		var ring := MeshInstance3D.new()
		ring.mesh = MeshLib.torus(0.75 + 0.08 * i, 0.82 + 0.08 * i)
		ring.material_override = ArtsFX._gmat(c, 0.55, 2.0)
		ring.rotation_degrees = Vector3(70 + 20 * i, 35 * i, 0)
		root.add_child(ring)
	var sp := ArtsFX.Spinner.new()
	sp.rate = Vector3(0, 6.0, 2.0)
	root.add_child(sp)
	if kind == "blackfire":
		ArtsFX.black_fire_vis(root, dur)
	_later(a, dur, func():
		if is_instance_valid(root):
			root.queue_free())
	Audio.play_sfx("k_force_field", a.global_position, -6.0)

static func _shards(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	var n := int(f.get("n", 8))
	var p: Vector3 = a.global_position + aim * 1.4 + Vector3(0, 1.0, 0)
	var info := _info(a, e, f, power)
	info.dtype = "earth"
	for i in n:
		var d := Vector3(cos(TAU * i / n), 0.05, sin(TAU * i / n))
		var look := Node3D.new()
		MeshLib.part(look, MeshLib.prism(Vector3(0.18, 0.4, 0.18)), MeshLib.mat(Color(0.5, 0.42, 0.32)), Vector3.ZERO, Vector3(90, 0, 0), Vector3.ONE, false)
		var o := ArtsFX.make_orb(a, e, {"rng": 8.0, "pierce": 1}, power, p, d * 18.0, look)
		o.radius = 0.4
		o.on_hit = func(_orb, tgt):
			ArtsFX._hit(a if _ok(a) else null, tgt, info)
	Audio.play_sfx("k_stone_heavy", p, -4.0)

## «Галактическая спираль»: a multi-layer galaxy that pulls and strikes.
static func _galaxy(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	var c := _col(e)
	var r := float(f.get("r", 8.0))
	var p := ArtsFX._ground(Spells._aim_point(a, aim, float(f.get("rng", 14.0))))
	VFX.telegraph(p, r, 3.0, c)
	var gal := ArtsFX._node(p + Vector3(0, 6.0, 0))
	ArtsFX.spiral_sphere(gal, 1.6, c)
	for i in 5:
		var ring := MeshInstance3D.new()
		ring.mesh = MeshLib.torus(2.0 + 0.9 * i, 2.15 + 0.9 * i)
		ring.material_override = ArtsFX._gmat(c.lerp(Color(1, 0.8, 1), 0.2 * i), 0.55, 2.2)
		ring.rotation_degrees = Vector3(80 + 4 * i, 20 * i, 0)
		ring.scale = Vector3(1, 0.06, 1)
		gal.add_child(ring)
		var sp := ArtsFX.Spinner.new()
		sp.rate = Vector3(0, 1.2 + 0.5 * i, 0) * (1.0 if i % 2 == 0 else -1.0)
		ring.add_child(sp)
	ArtsFX.tex_flash(p + Vector3(0, 6.0, 0), "effect_4", r * 2.0, c, 3.0, -TAU * 2.0, 1.2)
	Zone.create("vortex", a, p, r, 3.0, {"amount": power * 0.04, "dtype": "energy", "src": a}, {"pull": 5.5})
	var tw := gal.create_tween()
	tw.tween_interval(2.4)
	tw.tween_property(gal, "global_position", p + Vector3(0, 1.0, 0), 0.6).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	var info := _info(a, e, f, power)
	_later(a, 3.05, func():
		var src = a if _ok(a) else null
		if is_instance_valid(gal):
			gal.queue_free()
		CombatFeel.ultimate_release(p, c)
		VFX.explosion(p, r, c)
		ArtsFX.tex_flash(p + Vector3(0, 1.5, 0), "effect_2", r * 2.6, c, 0.8)
		VFX.decal(p, "crack", r * 1.3, 40.0, randf() * TAU)
		Audio.play_sfx("k_low_boom", p, 2.0)
		for t in ArtsFX._foes(src, p, r):
			ArtsFX._hit(src, t, info)
			ArtsFX._knock_from(t, p, 15.0)
			if t.kind != "boss" and t.is_on_floor():
				t.velocity.y = 7.0
		ArtsFX._break_things(src, p, r, power * 2.0))

# ============================================================== II · storm
static func _discharge(a, e: Dictionary, f: Dictionary, power: float) -> void:
	var r := float(f.get("r", 3.5))
	var c := _col(e)
	for i in 8:
		var an := TAU * i / 8.0
		VFX.lightning(a.chest(), a.global_position + Vector3(cos(an) * r, 0.3, sin(an) * r), c, 0.2, 0.06, 2)
	ArtsFX.tex_flash(a.chest(), "spotlight_3", r * 1.6, c, 0.3)
	Audio.play_sfx("elec_crackle", a.global_position, 0.0)
	var info := _info(a, e, f, power)
	for t in ArtsFX._foes(a, a.global_position, r):
		ArtsFX._hit(a, t, info)
		t.apply_status("stun", float(f.get("stun", 0.8)))
	a.apply_status("storm_charge", 30.0)

## «Рассекающий молнию»: a long-prepared single-target strike.
static func _point_strike(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	var t = ArtsFX._target(a, aim, float(f.get("dist", 5.0)) + 1.5, 35.0)
	var c := _col(e)
	if t == null:
		VFX.lightning(MagicFX.hand_pos(a), MagicFX.hand_pos(a) + aim * 3.0, c, 0.2, 0.08, 3)
		return
	var to: Vector3 = t.global_position - a.global_position
	to.y = 0
	var dist := maxf(0.0, to.length() - 1.0)
	if dist > 0.3:
		a.dash_to(to.normalized(), dist, Motion.dash_dur(dist), "charge")
	var tid: int = t.get_instance_id()
	_later(a, Motion.dash_dur(dist) if dist > 0.3 else 0.0, func():
		var tt = instance_from_id(tid)
		if not _ok(a) or tt == null or not is_instance_valid(tt) or tt.is_dead:
			return
		var inf := _info(a, e, f, power)
		inf.melee = true
		inf.hit_pos = tt.chest()
		ArtsFX._hit(a, tt, inf)
		tt.apply_status("stun", float(f.get("stun", 1.5)))
		VFX.lightning(a.chest(), tt.chest() + (tt.chest() - a.chest()).normalized() * 2.0, Color(0.95, 0.97, 1.0), 0.3, 0.14, 4)
		ArtsFX.tex_flash(tt.chest(), "spotlight_8", 3.0, c, 0.35)
		Audio.play_sfx("art_chirp", tt.global_position, 2.0)
		CombatFeel.punch(0.1, 0.3)
		a.apply_status("storm_charge", 30.0)
		a.apply_status("vulnerable_self", 1.5, {"mods": {"taken_pct": 0.25}}))

## «Небесный зверь-гром»: warned area, then a lightning beast falls.
static func _kirin(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	var t = ArtsFX._target(a, aim, float(f.get("rng", 22.0)), 40.0)
	var p := ArtsFX._ground(t.global_position if t != null else a.global_position + aim * 12.0)
	var r := float(f.get("r", 5.0))
	var warn := float(f.get("warn", 2.5))
	var c := _col(e)
	VFX.telegraph(p, r, warn, Color(0.7, 0.8, 1.0))
	MagicFX.ground_rune(p, "storm", c, r, warn + 0.3, 2.0, 1.3)
	SpellVFX.fx("storm_cloud", e, {"pos": p + Vector3(0, 12, 0), "r": r * 2.0, "dur": warn + 0.5})
	if Game.player != null and Game.player.global_position.distance_to(p) < r + 8.0:
		Events.notify.emit("Над вами сгущается гроза — уходите из круга!", Color(0.7, 0.8, 1.0))
	a.statuses.erase("storm_charge")
	_later(a, warn, func():
		var src = a if _ok(a) else null
		if Game.world == null:
			return
		ArtsFX.tex_flash(p + Vector3(0, 3.0, 0), "effect_3", r * 2.4, Color(0.9, 0.95, 1.0), 0.5)
		for i in 6:
			VFX.lightning(p + Vector3(randf_range(-1.5, 1.5), 22, randf_range(-1.5, 1.5)), p + Vector3(randf_range(-r, r) * 0.4, 0, randf_range(-r, r) * 0.4), Color(0.9, 0.95, 1.0), 0.4, 0.3, 5)
		MagicFX.sky_strike(p, c, r)
		Audio.play_sfx("thunder", p, 4.0)
		CombatFeel.punch(0.14, 0.5)
		var info := _info(src, e, f, power) if src != null else {"amount": power, "dtype": "lightning"}
		for tt in ArtsFX._foes(src, p, r):
			ArtsFX._hit(src, tt, info)
			tt.apply_status("stun", 1.2)
		VFX.decal(p, "scorch", r * 1.4, 40.0, randf() * TAU))

## «Грозовая клетка»: a ring of discharges around the target.
static func _storm_cage(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	var t = ArtsFX._target(a, aim, float(f.get("rng", 12.0)), 45.0)
	if t == null:
		return
	var p: Vector3 = t.global_position
	var r := float(f.get("r", 2.5))
	var dur := float(f.get("dur", 4.0))
	var c := _col(e)
	var n := ArtsFX._node(p)
	for i in 10:
		var an := TAU * i / 10.0
		MeshLib.part(n, MeshLib.cyl(0.05, 0.05, 2.6), ArtsFX._gmat(c, 0.85, 3.0), Vector3(cos(an) * r, 1.3, sin(an) * r), Vector3.ZERO, Vector3.ONE, false)
	ArtsFX._fade_free(n, dur)
	var info := _info(a, e, f, power)
	info.amount = float(info.amount) * float(f.get("mult", 0.25))
	for i in int(dur / 0.5):
		_later(a, 0.5 * (i + 1), func():
			var src = a if _ok(a) else null
			for tt in ArtsFX._foes(src, p, r + 1.2):
				var d: float = Vector2(tt.global_position.x - p.x, tt.global_position.z - p.z).length()
				if d < r + 0.6:
					ArtsFX._hit(src, tt, info)
					tt.apply_status("stun", 0.4)
					VFX.lightning(p + Vector3(0, 2.6, 0), tt.chest(), c, 0.1, 0.05, 1))
	Audio.play_sfx("elec_crackle", p, -2.0)

## «Небесный шторм»: zones shown first, then bolts strike them in turn.
static func _zones_strike(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	var n := int(f.get("n", 5))
	var r := float(f.get("r", 3.0))
	var center := ArtsFX._ground(Spells._aim_point(a, aim, float(f.get("rng", 16.0))))
	var pool := ArtsFX._foes(a, center, 12.0)
	var pts: Array = []
	for i in n:
		var p: Vector3 = pool[i % pool.size()].global_position if not pool.is_empty() and i < pool.size() else center + Vector3(cos(TAU * i / n), 0, sin(TAU * i / n)) * 5.0
		pts.append(ArtsFX._ground(p))
	var warn := float(f.get("warn", 1.5))
	var c := _col(e)
	for p in pts:
		VFX.telegraph(p, r, warn + float(f.get("interval", 0.35)) * n, Color(0.7, 0.8, 1.0))
	var info := _info(a, e, f, power)
	for i in pts.size():
		var p2: Vector3 = pts[i]
		_later(a, warn + float(f.get("interval", 0.35)) * i, func():
			var src = a if _ok(a) else null
			MagicFX.sky_strike(p2, c, r)
			Audio.play_sfx("thunder", p2, -2.0)
			for tt in ArtsFX._foes(src, p2, r):
				ArtsFX._hit(src, tt, info)
				tt.apply_status("stun", 0.6))

# ============================================================== III · black sun
static func black_fire_near(a, r: float) -> bool:
	for t in Game.actors_near(a.global_position, r):
		if t != a and not t.is_dead and t.statuses.has("black_fire"):
			return true
	if Game.world != null:
		for z in Game.world.zones:
			if is_instance_valid(z) and z.params.get("black_fire", false) and z.global_position.distance_to(a.global_position) < r:
				return true
	return false

## «Покорение чёрного пламени»: existing black flame becomes spikes.
static func _shape_flame(a, e: Dictionary, f: Dictionary, power: float) -> void:
	var r := float(f.get("r", 10.0))
	var info := _info(a, e, f, power)
	var n := 0
	for t in ArtsFX._foes(a, a.global_position, r):
		if not t.statuses.has("black_fire"):
			continue
		var bf: Dictionary = t.statuses.black_fire
		var inf := info.duplicate()
		inf.amount = float(info.amount) + float(bf.get("dot", 0.0)) * float(bf.get("t", 0.0)) * 0.6       # the flame's remaining heat
		ArtsFX._hit(a, t, inf)
		t.statuses.erase("black_fire")
		for k in 5:
			var an := TAU * k / 5.0
			MeshLib.part(ArtsFX._node(t.global_position), MeshLib.prism(Vector3(0.25, 1.6, 0.25)), ArtsFX._gmat(Color(0.12, 0.02, 0.18), 0.9, 1.0), Vector3(cos(an) * 0.6, 0.8, sin(an) * 0.6), Vector3(0, 0, 15), Vector3.ONE, false)
		n += 1
	if Game.world != null:
		for z in Game.world.zones.duplicate():
			if is_instance_valid(z) and z.params.get("black_fire", false) and z.global_position.distance_to(a.global_position) < r:
				for t2 in ArtsFX._foes(a, z.global_position, float(z.radius) + 2.0):
					ArtsFX._hit(a, t2, info)
				z.queue_free()
				n += 1
	if a.get("is_player") == true:
		Events.notify.emit("Пламя подчинилось: %d очагов" % n, Color(0.6, 0.3, 0.8))

static func _flame_blade(a, e: Dictionary, f: Dictionary) -> void:
	var hn = MagicFX.hand_node(a)
	if hn == null:
		return
	var b := MeshLib.part(hn, MeshLib.box(Vector3(0.06, 0.08, 1.1)), ArtsFX._gmat(Color(0.18, 0.03, 0.26), 0.85, 1.6), Vector3(0, 0, 0.65), Vector3.ZERO, Vector3.ONE, false)
	ArtsFX.black_fire_vis(b, float(f.get("dur", 12.0)))
	_later(a, float(f.get("dur", 12.0)), func():
		if is_instance_valid(b):
			b.queue_free())

## «Кольцо тёмного огня»: only the band of the ring burns.
static func _fire_ring(a, e: Dictionary, f: Dictionary, power: float) -> void:
	var r := float(f.get("r", 4.0))
	var w := float(f.get("w", 1.2))
	var dur := float(f.get("dur", 5.0))
	var p: Vector3 = a.global_position
	var n := ArtsFX._node(p)
	var ring := MeshInstance3D.new()
	ring.mesh = MeshLib.torus(r - w * 0.5, r + w * 0.5)
	ring.material_override = ArtsFX._gmat(Color(0.25, 0.05, 0.35), 0.75, 1.5)
	ring.scale = Vector3(1, 0.4, 1)
	n.add_child(ring)
	ArtsFX.black_fire_vis(n, dur, r)
	ArtsFX._fade_free(n, dur)
	var info := _info(a, e, f, power)
	info.amount = float(info.amount) * float(f.get("mult", 0.35))
	for i in int(dur / 0.4):
		_later(a, 0.4 * (i + 1), func():
			var src = a if _ok(a) else null
			for t in ArtsFX._foes(src, p, r + w):
				var d: float = Vector2(t.global_position.x - p.x, t.global_position.z - p.z).length()
				if absf(d - r) <= w * 0.5 + 0.3:
					ArtsFX._hit(src, t, info)
					ArtsFX.black_fire(t, src, float(info.amount) * 0.2, 2.0))

## «Пылающая клетка»: fire pillars around an area.
static func _flame_cage(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	var t = ArtsFX._target(a, aim, float(f.get("rng", 12.0)), 45.0)
	var p := ArtsFX._ground(t.global_position if t != null else a.global_position + aim * 7.0)
	var r := float(f.get("r", 3.5))
	var dur := float(f.get("dur", 6.0))
	var n := ArtsFX._node(p)
	for i in int(f.get("n", 8)):
		var an := TAU * i / float(f.get("n", 8))
		var pil := MeshLib.part(n, MeshLib.cyl(0.25, 0.35, 3.2), ArtsFX._gmat(Color(0.2, 0.04, 0.28), 0.8, 1.4), Vector3(cos(an) * r, 1.6, sin(an) * r), Vector3.ZERO, Vector3.ONE, false)
		ArtsFX.black_fire_vis(pil, dur)
	ArtsFX._fade_free(n, dur)
	var info := _info(a, e, f, power)
	info.amount = float(info.amount) * float(f.get("mult", 0.3))
	var inside := {}
	for tt in ArtsFX._foes(a, p, r):
		inside[tt.actor_id] = true
	for i in int(dur / 0.5):
		_later(a, 0.5 * (i + 1), func():
			var src = a if _ok(a) else null
			for t2 in ArtsFX._foes(src, p, r + 1.5):
				var d: float = Vector2(t2.global_position.x - p.x, t2.global_position.z - p.z).length()
				var was: bool = inside.get(t2.actor_id, false)
				if d < r - 0.3:
					inside[t2.actor_id] = true
					ArtsFX._hit(src, t2, info)
				elif was and d >= r - 0.3:
					inside.erase(t2.actor_id)
					var burn := info.duplicate()
					burn.amount = float(info.amount) * 3.0          # escaping through the pillars burns
					ArtsFX._hit(src, t2, burn)
					ArtsFX.black_fire(t2, src, float(info.amount), 3.0))

static func _throne_vis(a, e: Dictionary, f: Dictionary) -> void:
	var dur := float(f.get("dur", 12.0))
	var n := Node3D.new()
	a.add_child(n)
	MagicFX.ground_rune(Vector3.ZERO, "fire", Color(0.4, 0.1, 0.55), 1.8, dur, 0.8, 1.0, n)
	ArtsFX.black_fire_vis(n, dur, 1.2)
	_later(a, dur, func():
		if is_instance_valid(n):
			n.queue_free()
		if _ok(a):
			a.apply_status("throne_fatigue", 8.0, {"group_pow": {"blackfire": -0.2}}))

## «Великое чёрное солнце»: rising dark fire vortices roam the arena.
static func _vortices(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	var r := float(f.get("r", 10.0))
	var dur := float(f.get("dur", 8.0))
	var center := ArtsFX._ground(Spells._aim_point(a, aim, float(f.get("rng", 14.0))))
	MagicFX.ground_rune(center, "fire", Color(0.4, 0.1, 0.55), r, dur + 0.5, 1.0, 1.3)
	var info := _info(a, e, f, power)
	info.amount = float(info.amount) * float(f.get("mult", 0.5))
	for i in int(f.get("n", 5)):
		var vx := ArtsFX._node(center + Vector3(cos(TAU * i / 5.0), 0, sin(TAU * i / 5.0)) * r * 0.5)
		for k in 4:
			var ring := MeshInstance3D.new()
			ring.mesh = MeshLib.torus(0.5 + 0.35 * k, 0.65 + 0.35 * k)
			ring.material_override = ArtsFX._gmat(Color(0.18, 0.03, 0.25), 0.7, 1.2)
			ring.position = Vector3(0, 0.6 + 1.0 * k, 0)
			ring.scale = Vector3(1, 0.3, 1)
			vx.add_child(ring)
		var sp := ArtsFX.Spinner.new()
		sp.rate = Vector3(0, 7.0, 0)
		vx.add_child(sp)
		ArtsFX.black_fire_vis(vx, dur, 1.0)
		ArtsFX._fade_free(vx, dur)
		var ang0 := TAU * i / 5.0
		for s in int(dur / 0.25):
			_later(a, 0.25 * s, func():
				if not is_instance_valid(vx):
					return
				var an := ang0 + 0.35 * s
				var rr := r * (0.35 + 0.25 * sin(0.4 * s + i))
				vx.global_position = ArtsFX._ground(center + Vector3(cos(an), 0, sin(an)) * rr)
				var src = a if _ok(a) else null
				for t in ArtsFX._foes(src, vx.global_position, 1.8):
					ArtsFX._hit(src, t, info)
					ArtsFX.black_fire(t, src, float(info.amount) * 0.3, 2.5)
					var to_c: Vector3 = vx.global_position - t.global_position
					to_c.y = 0
					if t.kind != "boss" and to_c.length() > 0.3:
						t.knockback = to_c.normalized() * 3.0)
	Audio.play_sfx("art_blackfire", center, 2.0)
	Audio.play_sfx("k_low_boom", center, -2.0)

# ============================================================== IV · guardian spirit
## The guardian spirit stands on a real skeleton (a CC0 rigged model) with
## its animations, absorbs damage into its own pool, drains mana, is
## destroyed when the pool is gone, never fits a cramped room and shrinks
## or ends instead of passing through houses.
class SpiritAvatar:
	extends ArtsFX.Avatar
	var model: Node3D
	var ap: AnimationPlayer
	var base_scale := 2.4
	var cur_scale := 2.4
	var space_t := 0.0
	var cam_add := 0.0
	var guard_t := 0.0

	func _process(delta: float) -> void:
		super._process(delta)
		if owner_a == null or not is_instance_valid(owner_a) or broken:
			return
		space_t -= delta
		guard_t -= delta
		if space_t <= 0.0:
			space_t = 0.5
			var fit := ShinobiFX.space_scale(owner_a, base_scale)
			if fit < base_scale * 0.4:
				ArtsFX.end_avatar(owner_a, "слишком тесно — страж-дух рассеялся")
				return
			cur_scale = lerpf(cur_scale, fit, 0.6)
			if model != null:
				model.scale = Vector3.ONE * cur_scale
		if ap != null and swing <= 0.0 and guard_t <= 0.0:
			var moving: bool = owner_a.move_vel.length() > 1.0
			var want := "walk" if moving else "idle"
			if ap.current_animation != want:
				ap.play(want, 0.2)

	func _strike(t, mult: float) -> void:
		super._strike(t, mult)
		if ap != null and ap.has_animation("punch"):
			ap.play("punch", 0.1)
			ap.seek(0.0, true)

	## A defensive movement: the arms come up when projectiles fly in.
	func guard() -> void:
		guard_t = 0.6
		if ap != null and ap.has_animation("cheer"):
			ap.play("cheer", 0.1)

	func _exit_tree() -> void:
		if cam_add != 0.0 and Game.world != null and Game.world.get("cam") != null:
			Game.world.cam.base_dist -= cam_add
			cam_add = 0.0

static func spirit_of(a):
	var av = ArtsFX.avatar_of(a)
	return av if av is SpiritAvatar else null

## How big a guardian may stand here: the free height above and the free
## room around (raycasts against houses, walls and rock).
static func space_scale(a, want: float) -> float:
	var sp := Combat.space()
	if sp == null:
		return want
	var base: Vector3 = a.global_position + Vector3(0, 0.5, 0)
	var h := 2.2 * want
	var q := PhysicsRayQueryParameters3D.create(base, base + Vector3(0, h, 0), Actor.LAYER_WORLD | Actor.LAYER_DESTRUCT)
	q.exclude = [a.get_rid()]
	var r := sp.intersect_ray(q)
	var s := want
	if not r.is_empty():
		s = minf(s, ((r.position as Vector3).y - base.y) / 2.2)
	var side := 0.55 * want
	for i in 6:
		var d := Vector3(cos(TAU * i / 6.0), 0, sin(TAU * i / 6.0))
		var q2 := PhysicsRayQueryParameters3D.create(base + Vector3(0, 1.0, 0), base + Vector3(0, 1.0, 0) + d * side, Actor.LAYER_WORLD | Actor.LAYER_DESTRUCT)
		q2.exclude = [a.get_rid()]
		var r2 := sp.intersect_ray(q2)
		if not r2.is_empty():
			s = minf(s, (r2.position as Vector3).distance_to(base + Vector3(0, 1.0, 0)) / 0.55)
	return maxf(0.0, s)

static func _spirit(a, e: Dictionary, f: Dictionary, power: float) -> void:
	var stage := str(f.get("stage", "ribs"))
	if stage == "ribs":
		ArtsFX._avatar(a, e, {"stage": "ribs", "dur": f.get("dur", 9.0), "pool": f.get("pool", 150.0), "absorb": f.get("absorb", 0.55), "drain": f.get("drain", 4.0)}, power)
		return
	var want := float(f.get("scale", 2.4))
	var room := space_scale(a, want)
	var need_open := float(f.get("open", 0.0))
	if room < want * 0.85 or (need_open > 0.0 and not open_sky(a, need_open)):
		stats.spirit_refused += 1
		a.mana = minf(a.max_mana, a.mana + float(e.mana) * 0.8)      # the power was not released
		if a.get("is_player") == true:
			Events.notify.emit("Слишком тесно: страж-дух такого размера здесь не встанет", Color(0.8, 0.7, 1.0))
		return
	ArtsFX.end_avatar(a, "")
	var av := SpiritAvatar.new()
	av.owner_a = a
	av.e = e
	av.f = f
	av.power = power
	av.stage = stage
	av.max_pool = float(f.get("pool", 300.0)) + 6.0 * float(a.level)
	av.pool = av.max_pool
	av.absorb = float(f.get("absorb", 0.55))
	av.drain = float(f.get("drain", 7.0))
	av.life = float(f.get("dur", 12.0))
	av.strike = float(f.get("strike", 0.8))
	av.echo = 0.5 if stage != "skeletal" else 0.0
	av.front = false
	av.base_scale = want
	av.cur_scale = want
	if Game.world == null:
		return
	Game.world.fx_root.add_child(av)
	av.global_position = a.global_position
	_build_spirit(av, _col(e))
	a.set_meta("art_avatar", av.get_instance_id())
	stats.spirits += 1
	ArtsFX.stats.avatars += 1
	if a.get("is_player") == true and Game.world.get("cam") != null:
		av.cam_add = 2.5 * want
		Game.world.cam.base_dist += av.cam_add          # a clear camera on a giant
	VFX.shock(a.global_position, 2.0 * want, _col(e), 0.6)
	Audio.play_sfx("art_avatar", a.global_position, 0.0)
	if stage == "perfect":
		CombatFeel.ultimate_release(a.global_position, _col(e))

static func open_sky(a, h: float) -> bool:
	var sp := Combat.space()
	if sp == null:
		return true
	var base: Vector3 = a.global_position + Vector3(0, 1.0, 0)
	var q := PhysicsRayQueryParameters3D.create(base, base + Vector3(0, h, 0), Actor.LAYER_WORLD | Actor.LAYER_DESTRUCT)
	q.exclude = [a.get_rid()]
	if not sp.intersect_ray(q).is_empty():
		return false
	for b in Game.grid.query(a.global_position, h * 0.5, "building") if Game.grid != null else []:
		if is_instance_valid(b):
			return false
	return true

static func _build_spirit(av, c: Color) -> void:
	var mat := ArtsFX._gmat(c, 0.42, 1.8).duplicate() as StandardMaterial3D
	av.mat = mat
	if ResourceLoader.exists(MODEL):
		var ps = load(MODEL)
		if ps is PackedScene:
			var m: Node3D = ps.instantiate()
			av.add_child(m)
			m.scale = Vector3.ONE * av.cur_scale
			m.position = Vector3(0, 0, -0.4 * av.cur_scale)
			for mi in m.find_children("*", "MeshInstance3D", true, false):
				(mi as MeshInstance3D).material_override = mat
				(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var aps := m.find_children("*", "AnimationPlayer", true, false)
			if not aps.is_empty():
				av.ap = aps[0]
				av.ap.play("idle")
			av.model = m
			var sks := m.find_children("*", "Skeleton3D", true, false)
			if not sks.is_empty() and str(av.stage) in ["armored", "perfect"]:
				var sk: Skeleton3D = sks[0]
				var plate := ArtsFX._gmat(c.lightened(0.35), 0.75, 2.6)
				for bn in ["mixamorig_Spine2", "mixamorig_LeftArm", "mixamorig_RightArm", "mixamorig_Head", "mixamorig_LeftUpLeg", "mixamorig_RightUpLeg"]:
					if sk.find_bone(bn) < 0:
						continue
					var att := BoneAttachment3D.new()
					att.bone_name = bn
					sk.add_child(att)
					var sz := Vector3(0.62, 0.42, 0.42) if bn == "mixamorig_Spine2" else (Vector3(0.36, 0.3, 0.36) if bn == "mixamorig_Head" else Vector3(0.22, 0.34, 0.22))
					MeshLib.part(att, MeshLib.box(sz), plate, Vector3(0, 0.1, 0.05), Vector3.ZERO, Vector3.ONE, false)
				if str(av.stage) == "perfect" and sk.find_bone("mixamorig_Spine2") >= 0:
					var wa := BoneAttachment3D.new()
					wa.bone_name = "mixamorig_Spine2"
					sk.add_child(wa)
					for s in [-1.0, 1.0]:
						MeshLib.part(wa, MeshLib.prism(Vector3(1.6, 1.0, 0.04)), plate, Vector3(0.9 * s, 0.3, -0.3), Vector3(0, 0, -100.0 * s), Vector3.ONE, false)
					var ha := BoneAttachment3D.new()
					ha.bone_name = "mixamorig_Head"
					sk.add_child(ha)
					for i in 5:
						var an := -0.5 + 0.25 * i
						MeshLib.part(ha, MeshLib.prism(Vector3(0.08, 0.24, 0.08)), ArtsFX._gmat(Color(1.0, 0.85, 0.4), 0.9, 3.5), Vector3(sin(an) * 0.22, 0.42, cos(an) * 0.22), Vector3.ZERO, Vector3.ONE, false)
	var mg = VFX.mgr()
	if mg != null:
		mg.attach_light(av, c, 1.2, 4.0 * av.cur_scale * 0.5, Vector3(0, 1.6 * av.cur_scale, 0))

## Weapons of the spirit: the sword, the bow (three shots), the giant rift
## and the thunder lord's arrow — only with an active guardian spirit.
static func _spirit_weapon(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	var av = spirit_of(a)
	var kind := str(f.get("kind", "sword"))
	var c := _col(e)
	var info := _info(a, e, f, power)
	if av != null:
		av.swing = 1.0
		if av.ap != null and av.ap.has_animation("punch"):
			av.ap.play("punch", 0.1)
	match kind:
		"sword":
			var r := float(f.get("r", 10.0))
			var ang := float(f.get("ang", 150.0))
			VFX.slash(a.global_position + Vector3(0, 2.5, 0), aim, r, ang, "slash", c)
			ArtsFX.tex_flash(a.global_position + aim * r * 0.5 + Vector3(0, 1.5, 0), "effect_3", r, c, 0.4)
			Audio.play_sfx("k_metal_heavy", a.global_position, 0.0)
			for t in ArtsFX._foes(a, a.global_position, r):
				var to: Vector3 = t.global_position - a.global_position
				to.y = 0
				if to.length() > 0.5 and aim.angle_to(to.normalized()) > deg_to_rad(ang * 0.5):
					continue
				ArtsFX._hit(a, t, info)
				ArtsFX._knock_from(t, a.global_position, 9.0)
		"bow":
			var n := int(f.get("n", 3))
			for i in n:
				_later(a, 0.35 * i, func():
					if not _ok(a):
						return
					var t = ArtsFX._target(a, a.facing, float(f.get("rng", 28.0)), 40.0)
					var from: Vector3 = a.global_position + Vector3(0, 3.5, 0)
					var to: Vector3 = (t.chest() if t != null else from + a.facing * 20.0)
					VFX.beam(from, to, c, 0.25, 0.25)
					ArtsFX.tex_flash(to, "spotlight_3", 3.0, c, 0.3)
					Audio.play_sfx("bow_release", from, 0.0)
					if t != null:
						var inf := info.duplicate()
						inf.hit_pos = t.chest()
						ArtsFX._hit(a, t, inf)
						ArtsFX._knock_from(t, from, 7.0))
		"indra":
			var rng := float(f.get("rng", 32.0))
			var from2: Vector3 = a.global_position + Vector3(0, 3.0, 0)
			var to2: Vector3 = from2 + aim * rng
			VFX.telegraph(a.global_position, 1.5, 0.4, c, "line", aim, 360.0, rng)
			_later(a, 0.4, func():
				var src = a if _ok(a) else null
				VFX.lightning(from2, to2, Color(0.9, 0.95, 1.0), 0.5, 0.5, 6)
				VFX.beam(from2, to2, c, 0.6, 0.8)
				Audio.play_sfx("thunder", from2, 4.0)
				CombatFeel.punch(0.15, 0.5)
				for t in Game.actors_near((from2 + to2) * 0.5, rng * 0.5 + 2.0):
					if t.is_dead or t == src or (src != null and not Game.can_damage(src, t)):
						continue
					var cp := Geometry3D.get_closest_point_to_segment(t.chest(), from2, to2)
					if cp.distance_to(t.chest()) < 2.2:
						ArtsFX._hit(src, t, info))
		"rift":
			var r3 := float(f.get("r", 9.0))
			var p := ArtsFX._ground(Spells._aim_point(a, aim, float(f.get("rng", 12.0))))
			VFX.telegraph(p, r3, 1.0, c)
			_later(a, 1.0, func():
				var src = a if _ok(a) else null
				VFX.shock(p, r3, c, 0.6)
				VFX.explosion(p, r3 * 0.7, c)
				ArtsFX.tex_flash(p + Vector3(0, 1.0, 0), "effect_1", r3 * 2.0, c, 0.6)
				VFX.decal(p, "crack", r3 * 1.3, 40.0, randf() * TAU)
				Audio.play_sfx("k_low_boom", p, 2.0)
				CombatFeel.punch(0.14, 0.45)
				for t in ArtsFX._foes(src, p, r3):
					ArtsFX._hit(src, t, info)
					ArtsFX._knock_from(t, p, 13.0)
					t.apply_status("stun", 0.8)
					if t.kind != "boss" and t.is_on_floor():
						t.velocity.y = 6.0
				ArtsFX._break_things(src, p, r3, power * 2.0))

static func _mirror_guard(a, e: Dictionary, f: Dictionary) -> void:
	var dur := float(f.get("dur", 6.0))
	a.apply_status("sh_mirror", dur, {"cut": float(f.get("cut", 0.6))})
	var hn := Node3D.new()
	a.add_child(hn)
	hn.position = Vector3(0, 1.2, 0.8)
	var m := MeshInstance3D.new()
	m.mesh = MeshLib.cyl(0.7, 0.7, 0.05, 8)
	m.rotation_degrees = Vector3(90, 0, 0)
	m.material_override = ArtsFX._gmat(Color(1.0, 0.95, 0.75), 0.6, 2.5)
	hn.add_child(m)
	_later(a, dur, func():
		if is_instance_valid(hn):
			hn.queue_free())
	Audio.play_sfx("k_force_field2", a.global_position, -4.0)

## «Клинок печати сна»: a seal, never an instant victory.
static func _seal_blade(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	var t = ArtsFX._target(a, aim, float(f.get("rng", 8.0)), 45.0)
	if t == null:
		return
	var info := _info(a, e, f, power)
	info.hit_pos = t.chest()
	ArtsFX._hit(a, t, info)
	ArtsFX._seal_glyph(t, _col(e), 3.0)
	if t.kind == "boss":
		t.apply_status("silenced", 1.5)
	else:
		t.apply_status("stasis", 3.0)
		t.apply_status("silenced", 6.0)
	VFX.slash(a.chest(), aim, 6.0, 40.0, "thrust", _col(e))
	Audio.play_sfx("k_bell", t.global_position, -2.0)

# ============================================================== V · eyes
static func _eye(a, e: Dictionary, f: Dictionary) -> void:
	var state := str(f.get("state", "eye_mirror"))
	if a.statuses.has("eye_strain") and state == "eye_shatter":
		if a.get("is_player") == true:
			Events.notify.emit("Глаза ещё не отдохнули", Color(0.9, 0.5, 0.5))
		return
	var dur := float(f.get("dur", 12.0))
	var prm := {"mana_drain": float(f.get("drain", 2.0)), "r": float(f.get("r", 20.0))}
	if f.has("strain"):
		prm["after_strain"] = float(f.strain)
	a.apply_status(state, dur, prm)
	if f.has("strain"):
		_later(a, dur, func():
			if _ok(a):
				a.apply_status("eye_strain", float(f.strain), {"mods": {"crit": -0.1}}))
	var col: Color = {"eye_mirror": Color(1.0, 0.2, 0.2), "eye_shatter": Color(1.0, 0.05, 0.1), "eye_white": Color(0.9, 0.92, 1.0), "eye_ring": Color(0.7, 0.55, 1.0)}.get(state, Color.WHITE)
	if a.rig != null and a.rig.get("j") != null:
		var head = a.rig.j.get("head")
		if head != null:
			for s in [-1.0, 1.0]:
				var eye := MeshLib.part(head, MeshLib.sphere(0.028, 6, 4), ArtsFX._gmat(col, 1.0, 5.0), Vector3(0.045 * s, 0.13, 0.13), Vector3.ZERO, Vector3.ONE, false)
				_later(a, dur, func():
					if is_instance_valid(eye):
						eye.queue_free())
	if state in ["eye_white", "eye_ring"]:
		var r := float(f.get("r", 35.0))
		for t in Game.actors_near(a.global_position, r):
			if t != a and not t.is_dead and Game.is_enemy(a, t):
				t.apply_status("revealed", dur)
				if t.global_position.distance_to(a.global_position) < 12.0:
					t.apply_status("art_exposed", dur * 0.5, {"vuln": {"slash": 0.15, "pierce": 0.15, "blunt": 0.15}})
	ArtsFX.tex_flash(a.chest() + Vector3(0, 0.5, 0), "spotlight_4", 1.6, col, 0.4)

## «Внутренняя луна»: a nightmare, then fear (bosses are only slowed).
static func _inner_moon(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	var t = ArtsFX._target(a, aim, float(f.get("rng", 12.0)), 40.0)
	if t == null:
		return
	var dur := float(f.get("dur", 3.0))
	if t.kind == "boss":
		t.apply_status("slow", dur, {"f": 0.5})
	else:
		t.apply_status("stasis", dur)
		_later(a, dur, func():
			if is_instance_valid(t) and not t.is_dead:
				t.apply_status("fear", 3.0))
	var moon := ArtsFX._node(t.global_position + Vector3(0, 3.5, 0))
	MeshLib.part(moon, MeshLib.sphere(0.6, 12, 8), ArtsFX._gmat(Color(0.85, 0.1, 0.12), 0.9, 2.5), Vector3.ZERO, Vector3.ZERO, Vector3.ONE, false)
	ArtsFX._fade_free(moon, dur)
	Audio.play_sfx("art_mirror", t.global_position, -2.0)

## «Нить воли»: one decision of one NPC, under strict limits.
static func _will_thread(a, e: Dictionary, f: Dictionary, aim: Vector3) -> void:
	var t = ArtsFX._target(a, aim, float(f.get("rng", 10.0)), 50.0)
	var d: CharData = a.data if a.get("data") != null else null
	if t == null or d == null:
		return
	if Game.game_time - float(d.knowledge.get("will_day", -9.0)) < 1.0:
		if a.get("is_player") == true:
			Events.notify.emit("«Нить воли» можно протянуть лишь раз в сутки", Color(0.9, 0.6, 0.6))
		a.mana = minf(a.max_mana, a.mana + float(e.mana) * 0.8)
		return
	var protected: bool = t is Boss or (t.get("record") is Dictionary and (t.record.get("legend", false) or t.record.get("commander", false))) or t.has_meta("quest_npc") or t.has_meta("trial") or t.has_meta("art_trial")
	if protected or not (t is NPC):
		if a.get("is_player") == true:
			Events.notify.emit("Эта воля слишком сильна — нить не держится", Color(0.9, 0.6, 0.6))
		a.mana = minf(a.max_mana, a.mana + float(e.mana) * 0.8)
		return
	d.knowledge["will_day"] = Game.game_time
	stats.wills += 1
	t.aggro.erase(a.actor_id)
	a.aggro.erase(t.actor_id)
	t.set_meta("will_calm_until", Time.get_ticks_msec() + 120000)
	if t.get("brain") != null and t.brain.get("goal") != null:
		t.brain.goal = "idle"
		t.brain.target = null
	t.apply_status("calmed", 120.0)
	var r := Rivals.rec_of(t)
	if not r.is_empty() and str(r.side) == "enemy":
		r.rel.grudge = maxf(0.0, float(r.rel.grudge) - 0.8)
		r.rel.respect = float(r.rel.respect) + 0.6
		r.rel.state = Rivals.rel_state(r)
		Rivals.remember(r, "truce", {"text": "внезапно решил прекратить вражду"})
	VFX.beam(a.chest(), t.chest(), Color(1.0, 0.2, 0.25), 0.6, 0.03)
	VFX.text(t.chest() + Vector3(0, 0.8, 0), "…", Color(1.0, 0.6, 0.6), 1.4)

## «Складка пространства»: intangible for a moment, then 4 m further.
static func _fold_near(a, e: Dictionary, f: Dictionary, aim: Vector3) -> void:
	var dur := float(f.get("dur", 1.2))
	var start: Vector3 = a.global_position
	var dest := Spells._safe_dest(a, start + aim * float(f.get("dist", 4.0)))
	a.apply_status("invuln", dur)
	a.apply_status("art_pocket", dur)
	MagicFX.blink_out(a, "time")
	ArtsFX.tex_flash(a.chest(), "effect_4", 2.2, _col(e), 0.5, TAU)
	if a.rig != null:
		a.rig.visible = false
	stats.folds += 1
	_later(a, dur, func():
		if not is_instance_valid(a):
			return
		a.global_position = dest
		a.reset_physics_interpolation()
		if a.rig != null:
			a.rig.visible = true
		MagicFX.blink_in(a, start, "time")
		ArtsFX.tex_flash(a.chest(), "effect_4", 2.2, _col(e), 0.5, -TAU)
		Motion.stats.blinks += 1)

static func _fold_far(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	var p := ArtsFX._ground(Spells._aim_point(a, aim, float(f.get("rng", 15.0))))
	var r := float(f.get("r", 2.6))
	var dur := float(f.get("dur", 2.5))
	var info := _info(a, e, f, power)
	info.amount = float(info.amount) * float(f.get("mult", 0.3))
	ArtsFX.tex_flash(p + Vector3(0, 1.4, 0), "effect_4", r * 2.6, _col(e), dur, -TAU * 3.0, 1.0)
	for i in int(dur / 0.25):
		_later(a, 0.25 * (i + 1), func():
			var src = a if _ok(a) else null
			for t in ArtsFX._foes(src, p, r + 2.0):
				var to: Vector3 = p - t.global_position
				to.y = 0
				if t.kind != "boss" and to.length() > 0.3:
					t.knockback = to.normalized() * 5.0
				if to.length() < r:
					ArtsFX._hit(src, t, info))
	stats.folds += 1
	Audio.play_sfx("portal_open", p, -2.0)

## «Отмена рока»: once, a lethal blow is undone (see on_hurt).
static func _fate_undo(a, e: Dictionary, f: Dictionary) -> void:
	a.apply_status("fate_undo", float(f.get("dur", 8.0)), {"pos": a.global_position})
	if a.get("data") != null and a.data != null:
		a.data.knowledge["eye_light_day"] = Game.game_time
	ArtsFX.tex_flash(a.chest(), "spotlight_6", 2.2, Color(1.0, 0.3, 0.3), 0.6)

## «Петля иллюзии»: escaped by a blow from another side (or two dodges).
static func _loop(a, e: Dictionary, f: Dictionary, aim: Vector3) -> void:
	var t = ArtsFX._target(a, aim, float(f.get("rng", 12.0)), 45.0)
	if t == null:
		return
	var dur := float(f.get("dur", 6.0))
	t.apply_status("sh_loop", dur, {"from": (a.global_position - t.global_position).normalized(), "dodges": 0})
	t.apply_status("root", dur)
	t.apply_status("silenced", dur)
	ArtsFX._seal_glyph(t, Color(0.9, 0.2, 0.3), dur)

# ============================================================== VI · gravity
static func _repulse(a, e: Dictionary, f: Dictionary, power: float) -> void:
	var r := float(f.get("r", 8.0))
	var p: Vector3 = a.global_position
	VFX.shock(p, r, _col(e), 0.5)
	ArtsFX.tex_flash(a.chest(), "effect_1", r * 1.6, _col(e), 0.4)
	var info := _info(a, e, f, power)
	for t in ArtsFX._foes(a, p, r):
		ArtsFX._hit(a, t, info)
		if t.kind != "boss":
			var away: Vector3 = t.global_position - p
			away.y = 0
			t.dash_to(away.normalized() if away.length() > 0.1 else Vector3.RIGHT, minf(10.0, r - away.length() + 4.0), 0.4, "hop")
		else:
			ArtsFX._knock_from(t, p, 4.0)
	for pr in ArtsFX.live_projectiles(p, r):
		if pr.src != a:
			pr.vel = (pr.global_position - p).normalized() * pr.vel.length()
	Audio.play_sfx("k_low_boom", p, -4.0)

## «Притяжение тысячи»: the target physically travels to the user.
static func _pull(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	var t = ArtsFX._target(a, aim, float(f.get("rng", 14.0)), 40.0)
	if t == null:
		return
	var to: Vector3 = a.global_position - t.global_position
	to.y = 0
	var dist := maxf(0.0, to.length() - 1.4)
	stats.pulls += 1
	VFX.beam(a.chest(), t.chest(), _col(e), 0.4, 0.05)
	if t.kind == "boss":
		dist = minf(dist, 2.0)          # a boss resists the pull
	t.dash_to(to.normalized(), dist, Motion.dash_dur(dist) * 1.2, "step")
	var inf := _info(a, e, f, power)
	ArtsFX._hit(a, t, inf)

## «Ядро притяжения»: open sky, a gravity core lifts stones and foes.
static func _gravity_core(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	if not open_sky(a, float(f.get("open", 10.0))):
		if a.get("is_player") == true:
			Events.notify.emit("Нужно открытое небо", Color(0.8, 0.7, 1.0))
		a.mana = minf(a.max_mana, a.mana + float(e.mana) * 0.8)
		return
	var c := _col(e)
	var p := ArtsFX._ground(Spells._aim_point(a, aim, float(f.get("rng", 14.0))))
	var r := float(f.get("r", 7.0))
	var dur := float(f.get("dur", 4.0))
	var core := ArtsFX._node(p + Vector3(0, 8.0, 0))
	MeshLib.part(core, MeshLib.sphere(0.9, 12, 8), ArtsFX._gmat(Color(0.1, 0.05, 0.15), 0.95, 0.5), Vector3.ZERO, Vector3.ZERO, Vector3.ONE, false)
	ArtsFX.tex_flash(p + Vector3(0, 8.0, 0), "effect_4", 6.0, c, dur, TAU * 2.0, 1.0)
	var rocks: Array = []
	for i in 10:
		var an := TAU * i / 10.0
		var rk := MeshLib.part(core, MeshLib.box(Vector3(0.7, 0.6, 0.8) * randf_range(0.7, 1.4)), MeshLib.mat(Color(0.45, 0.4, 0.35)), Vector3(cos(an) * 6.0, -7.0, sin(an) * 6.0), Vector3(randf() * 90, randf() * 90, 0), Vector3.ONE, true)
		rocks.append(rk)
		var tw := rk.create_tween()
		tw.tween_property(rk, "position", Vector3(cos(an), randf_range(-0.6, 0.6), sin(an)) * 1.4, dur * 0.6).set_ease(Tween.EASE_OUT)
	var held: Array = []
	for t in ArtsFX._foes(a, p, r):
		held.append(t)
		t.apply_status("stasis", dur if t.kind != "boss" else 1.0)
		if t.kind != "boss":
			t.velocity.y = 6.0
	var info := _info(a, e, f, power)
	_later(a, dur, func():
		var src = a if _ok(a) else null
		ArtsFX._fade_free(core, 0.4)
		for t in held:
			if is_instance_valid(t) and not t.is_dead:
				ArtsFX._hit(src, t, info)
		for i in 6:
			var q := ArtsFX._ground(p + Vector3(randf_range(-r, r), 0, randf_range(-r, r)) * 0.6)
			VFX.explosion(q, 1.6, Color(0.5, 0.42, 0.35))
			VFX.decal(q, "crack", 1.8, 25.0, randf() * TAU)
		Audio.play_sfx("rock_crumble", p, 2.0))

static func _same_space(m: Dictionary) -> bool:
	return Game.world != null and int(m.get("era", -1)) == Profile.current_era and int(m.get("world", 0)) == Game.world.get_instance_id() and str(m.get("dim", "")) == str(Game.world.dimension)

## «Мгновенный переход к метке»: without a mark it only sets the mark.
static func _flash_mark(a, e: Dictionary, f: Dictionary) -> void:
	var m: Dictionary = marks.get(a.actor_id, {})
	if m.is_empty() or not _same_space(m) or (m.pos as Vector3).distance_to(a.global_position) > float(f.get("max", 70.0)):
		if m.has("node") and is_instance_valid(m.node):
			m.node.queue_free()
		var p := ArtsFX._ground(a.global_position)
		var n := ArtsFX._node(p)
		MeshLib.part(n, MeshLib.prism(Vector3(0.12, 0.5, 0.12)), ArtsFX._gmat(Color(1.0, 0.85, 0.3), 0.9, 2.5), Vector3(0, 0.2, 0), Vector3(180, 0, 0), Vector3.ONE, false)
		MagicFX.ground_rune(Vector3.ZERO, "clock", Color(1.0, 0.85, 0.3), 0.7, 600.0, 1.2, 1.0, n)
		marks[a.actor_id] = {"pos": p, "era": Profile.current_era, "world": Game.world.get_instance_id() if Game.world else 0, "dim": str(Game.world.dimension) if Game.world else "", "node": n}
		if a.get("is_player") == true:
			Events.notify.emit("Метка перехода установлена", Color(1.0, 0.85, 0.3))
		return
	var start: Vector3 = a.global_position
	ArtsFX.tex_flash(a.chest(), "spotlight_8", 2.4, Color(1.0, 0.85, 0.3), 0.3)
	Motion.blink(a, (m.pos as Vector3) + Vector3(0, 0.1, 0), "lightning")
	ArtsFX.tex_flash(a.chest(), "spotlight_8", 2.4, Color(1.0, 0.85, 0.3), 0.35)
	VFX.lightning(start + Vector3(0, 1, 0), a.chest(), Color(1.0, 0.9, 0.4), 0.15, 0.04, 2)

## «Мерцание тела»: an extreme physical dash — the body crosses the space.
static func _flicker(a, e: Dictionary, f: Dictionary, aim: Vector3) -> void:
	var dist := float(f.get("dist", 12.0))
	a.face_dir(aim)
	# a controlled top speed (≈15 m/s average, under 1 m per physics step at
	# the peak of the profile): the eye follows the body, no teleport look
	if not a.dash_to(aim, dist, clampf(dist / 15.0, 0.45, 0.9), "charge"):
		if a.get("is_player") == true:
			Events.notify.emit("Путь перекрыт", Color(0.8, 0.8, 0.8))

## «Подмена»: the next strong blow hits a log (see on_hurt).
static func _substitute(a, e: Dictionary, f: Dictionary) -> void:
	a.apply_status("sh_substitute", float(f.get("dur", 30.0)), {"min": 0.12})
	VFX.text(a.chest() + Vector3(0, 0.7, 0), "Подмена готова", Color(0.9, 0.85, 0.6))

static func _guardian(a, e: Dictionary, f: Dictionary, aim: Vector3) -> void:
	if Game.world == null:
		return
	var p := ArtsFX._ground(a.global_position + aim * 2.5)
	MagicFX.summon_circle(p, 2.2, _col(e))
	var arr := Spells.summon(a, "ancient_guardian", 1, p, float(f.get("life", 25.0)))
	for g in arr:
		g.set_meta("ab", e.id)
		AbilityExec._summons[a.actor_id] = AbilityExec.live_summons(a) + [g]
		for t in Game.actors_near(p, 14.0):
			if t != a and not t.is_dead and Game.is_enemy(a, t):
				t.add_aggro(g, 8.0)
	Audio.play_sfx("rock_crumble", p, -2.0)

## «Пространственная цепь»: the target cannot go farther than the chain.
static func _tether(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	var t = ArtsFX._target(a, aim, float(f.get("rng", 12.0)), 45.0)
	if t == null:
		return
	var anchor: Vector3 = t.global_position
	var len := float(f.get("len", 6.0))
	var dur := float(f.get("dur", 6.0))
	t.apply_status("sh_tether", dur, {"anchor": anchor, "len": len})
	MagicFX.ground_rune(anchor, "clock", _col(e), 0.8, dur, 1.5, 1.0)
	var tid: int = t.get_instance_id()
	for i in int(dur / 0.1):
		_later(a, 0.1 * i, func():
			var tt = instance_from_id(tid)
			if tt == null or not is_instance_valid(tt) or tt.is_dead or not tt.statuses.has("sh_tether"):
				return
			var off: Vector3 = tt.global_position - anchor
			off.y = 0
			if off.length() > len:
				tt.knockback = -off.normalized() * (off.length() - len) * 12.0       # the chain pulls back (physically)
			if i % 4 == 0:
				VFX.beam(anchor + Vector3(0, 0.3, 0), tt.chest(), _col(e), 0.4, 0.04))
	ArtsFX._hit(a, t, _info(a, e, f, power))

static func _zero_g(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	var p := ArtsFX._ground(AbilityExec._center(a, f, aim))
	var r := float(f.get("r", 7.0))
	var dur := float(f.get("dur", 3.0))
	MagicFX.ground_rune(p, "clock", _col(e), r, dur + 0.4, 0.5, 1.2)
	ArtsFX.tex_flash(p + Vector3(0, 1.0, 0), "effect_4", r * 2.0, _col(e), dur, TAU, 1.0)
	for t in ArtsFX._foes(a, p, r):
		if t.kind == "boss":
			t.apply_status("slow", dur, {"f": 0.6})
			continue
		t.apply_status("stasis", dur)
		t.velocity.y = 3.0
	for i in int(dur / 0.25):
		_later(a, 0.25 * i, func():
			for pr in ArtsFX.live_projectiles(p, r):
				pr.vel *= 0.7)
	var near := ArtsFX._foes(a, p, r)
	if not near.is_empty():
		ArtsFX._hit(a, near[0], _info(a, e, f, power))

# ============================================================== VII · elements
## «Скрытый туман»: a local mist — no one sees farther than 3 m inside.
class Mist:
	extends Node3D
	var src = null
	var r := 8.0
	var see := 3.0
	var life := 10.0
	var acc := 0.0

	func _process(delta: float) -> void:
		life -= delta
		if life <= 0.0:
			queue_free()
			return
		acc += delta
		if acc < 0.3:
			return
		acc = 0.0
		for t in Game.actors_near(global_position, r + 30.0):
			if t.is_dead or t.get("brain") == null or t == src:
				continue
			var tgt = t.brain.get("target")
			if tgt == null or not is_instance_valid(tgt):
				continue
			var t_in: bool = t.global_position.distance_to(global_position) < r
			var g_in: bool = tgt.global_position.distance_to(global_position) < r
			if (t_in or g_in) and t.global_position.distance_to(tgt.global_position) > see:
				t.brain.target = null              # lost in the mist
				t.aggro.erase(tgt.actor_id)
				ShinobiFX.stats.mist += 1

static func _mist(a, e: Dictionary, f: Dictionary) -> void:
	var m := Mist.new()
	m.src = a
	m.r = float(f.get("r", 8.0))
	m.see = float(f.get("see", 3.0))
	m.life = float(f.get("dur", 10.0))
	if Game.world == null:
		return
	Game.world.fx_root.add_child(m)
	m.global_position = a.global_position
	var mg = VFX.mgr()
	if mg != null:
		var em: CPUParticles3D = mg.make_emitter({"n": 60, "life": 3.0, "mat": "mix", "col": Color(0.86, 0.9, 0.94, 0.45), "ramp": "smoke", "size": 3.2, "shape": "sphere", "rad": m.r, "v0": 0.1, "v1": 0.4, "grav": Vector3(0, 0.05, 0), "expl": 0.0, "local": true})
		if em != null:
			m.add_child(em)
			em.position = Vector3(0, 1.0, 0)
			em.emitting = true
	Audio.play_sfx("cave_wind", a.global_position, -6.0)

static func _air_bullets(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	var n := int(f.get("n", 5))
	for i in n:
		_later(a, float(f.get("interval", 0.09)) * i, func():
			if not _ok(a):
				return
			var look := Node3D.new()
			MeshLib.part(look, MeshLib.sphere(0.22, 8, 6), ArtsFX._gmat(Color(0.9, 1.0, 1.0), 0.45, 1.2), Vector3.ZERO, Vector3.ZERO, Vector3.ONE, false)
			var d: Vector3 = a.facing.rotated(Vector3.UP, randf_range(-0.08, 0.08))
			var o := ArtsFX.make_orb(a, e, {"rng": float(f.get("rng", 16.0))}, power, MagicFX.hand_pos(a) if a.rig else a.chest(), d * 28.0, look)
			o.on_hit = func(_orb, tgt):
				var inf := _info(a, e, f, power) if _ok(a) else {"amount": power * 0.35, "dtype": "air"}
				ArtsFX._hit(a if _ok(a) else null, tgt, inf)
				ArtsFX._knock_from(tgt, tgt.global_position - d, 4.0)
			Audio.play_sfx("slash_air", a.global_position, -10.0))

static func _steam_trail(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	var length := float(f.get("len", 22.0))
	var info := _info(a, e, f, power)
	info.amount = float(info.amount) * 0.08
	info.proc = true
	info.status = {"slow": 0.4}
	for i in 6:
		var p := ArtsFX._ground(a.global_position + aim * (3.0 + length * float(i) / 6.0))
		Zone.create("fire", a, p, 1.8, float(f.get("dur", 6.0)), info, {"ab": e.id, "steam": true})
		ArtsFX._emit(p + Vector3(0, 0.6, 0), {"n": 18, "life": 1.6, "mat": "mix", "col": Color(0.95, 0.96, 0.98, 0.6), "ramp": "smoke", "size": 1.6, "shape": "sphere", "rad": 1.4, "v0": 0.4, "v1": 1.4, "grav": Vector3(0, 1.0, 0)})

# ===================================================================== hooks
## Before damage: layers, the mirror, the substitute, the undoing of fate,
## breaking an illusion loop; water douses black flame.
static func on_hurt(t, src, info: Dictionary, amount: float, from_dir: Vector3) -> float:
	if t.statuses.has("black_fire") and str(info.get("dtype", "")) == "ice":
		t.statuses.erase("black_fire")
		t._recalc_buffs()
		stats.black_fire_doused += 1
		VFX.text(t.chest() + Vector3(0, 0.6, 0), "Пламя погасло", Color(0.6, 0.85, 1.0))
	if t.statuses.has("sh_layer"):
		var ly: Dictionary = t.statuses.sh_layer
		if info.get("proj", "") != "":
			amount *= 1.0 - float(ly.get("proj", 0.5))
		elif info.get("melee", false):
			amount *= 1.0 - float(ly.get("melee", 0.2))
			if ly.get("thorns", false) and src != null and is_instance_valid(src) and not src.is_dead:
				ArtsFX.black_fire(src, t, maxf(4.0, amount * 0.25), 3.0)
	if t.statuses.has("sh_mirror") and str(info.get("school", "")) != "" and from_dir.length() > 0.1 and t.facing.dot(from_dir) > 0.2:
		amount *= 1.0 - float(t.statuses.sh_mirror.get("cut", 0.6))
	var sp = spirit_of(t)
	if sp != null and info.get("proj", "") != "":
		sp.guard()
	if t.statuses.has("sh_loop"):
		var lp: Dictionary = t.statuses.sh_loop
		if from_dir.length() > 0.1 and (lp.get("from", Vector3.ZERO) as Vector3).dot(from_dir) < 0.3:
			t.statuses.erase("sh_loop")
			t.statuses.erase("root")
			t.statuses.erase("silenced")
			stats.loops_broken += 1
			VFX.text(t.chest() + Vector3(0, 0.6, 0), "Петля разорвана", Color(1.0, 0.7, 0.7))
	if t.statuses.has("sh_substitute") and amount >= t.max_hp * float(t.statuses.sh_substitute.get("min", 0.12)):
		t.statuses.erase("sh_substitute")
		stats.substitutes += 1
		var log_n := ArtsFX._node(t.global_position)
		MeshLib.part(log_n, MeshLib.cyl(0.22, 0.25, 1.4), MeshLib.mat(Color(0.45, 0.32, 0.2)), Vector3(0, 0.7, 0), Vector3(0, 0, 8), Vector3.ONE, true)
		ArtsFX._fade_free(log_n, 2.5)
		VFX.burst(t.chest(), Color(0.85, 0.85, 0.85, 0.8), 18, 0.4)
		var side: Vector3 = (from_dir.cross(Vector3.UP) if from_dir.length() > 0.1 else t.facing.cross(Vector3.UP)).normalized()
		t.dash_to(side, 3.0, 0.2, "side")
		VFX.text(t.chest() + Vector3(0, 0.8, 0), "Подмена!", Color(0.9, 0.85, 0.6))
		return 0.0
	if t.statuses.has("fate_undo") and amount >= t.hp:
		var fu: Dictionary = t.statuses.fate_undo
		t.statuses.erase("fate_undo")
		stats.fate_undone += 1
		t.hp = t.max_hp * 0.5
		t.global_position = fu.get("pos", t.global_position)
		t.reset_physics_interpolation()
		ArtsFX.tex_flash(t.chest(), "spotlight_6", 3.0, Color(1.0, 0.3, 0.3), 0.6)
		VFX.text(t.chest() + Vector3(0, 0.9, 0), "Рок отменён", Color(1.0, 0.4, 0.4), 1.3)
		return 0.0
	return amount

## The hero dodged inside an illusion loop: two dodges break it.
static func on_dodge(a) -> void:
	if a.statuses.has("sh_loop"):
		var lp: Dictionary = a.statuses.sh_loop
		lp.dodges = int(lp.get("dodges", 0)) + 1
		if int(lp.dodges) >= 2:
			a.statuses.erase("sh_loop")
			a.statuses.erase("root")
			a.statuses.erase("silenced")
			stats.loops_broken += 1

static func reset() -> void:
	marks.clear()
