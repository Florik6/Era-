class_name ArtsFX
## LEGENDARY ARTS — the art components of the 100 techniques (DBTechniques).
## AbilityExec runs a technique's fx list; components it does not know
## («a_…») land here. Each one is real game logic with its own look:
## spiral cores grind on contact, black flame clings to its victim, energy
## constructs (dragons, a sky beast) travel and break on walls, prisons are
## real collision or real immobilisation, clones are bodies that fight,
## avatars are destructible energy giants that drain mana, portals and marks
## move bodies by rules. Persistent art objects are small Node3D helpers that
## remove themselves; nothing here is saved (only learning is, in CharData).

static var stats := {"runs": 0, "by_c": {}, "blocked": 0, "constructs": 0, "prisons": 0, "clones": 0, "avatars": 0, "avatar_broken": 0,
	"blinks": 0, "returns": 0, "recalled": 0, "pockets": 0, "portal_moves": 0, "gate_moves": 0, "reflected": 0, "misses": 0, "pacts": 0, "traps": 0, "shared": 0}
static var _mat := {}
static var marks := {}          # actor_id -> {pos, until_ms, world, dim, era, node}
static var seen := {}           # actor_id -> {spell_id: times seen cast against it}
const REFLECTABLE_TIER := 2

# ===================================================================== helpers
static func run(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	stats.runs += 1
	stats.by_c[f.c] = int(stats.by_c.get(f.c, 0)) + 1
	match str(f.c):
		"a_spiral": _spiral(a, e, f, aim, power)
		"a_orbs": _orbs(a, e, f, aim, power)
		"a_crown": _crown(a, e, f, power)
		"a_absolute": _absolute(a, e, f, aim, power)
		"a_gaze_fire": _gaze_fire(a, e, f, aim, power)
		"a_blackzone": _blackzone(a, e, f, aim, power)
		"a_orbit": _orbit(a, e, f, power)
		"a_wall": _wall(a, e, f, aim, power)
		"a_imbue": _imbue(a, e, f)
		"a_construct": _construct(a, e, f, aim, power)
		"a_seal_area": _seal_area(a, e, f)
		"a_dash_hit": _dash_hit(a, e, f, aim, power)
		"a_sigil": _sigil(a, e, f, aim, power)
		"a_star": _star(a, e, f, aim, power)
		"a_palm": _palm(a, e, f, aim, power)
		"a_claws": _claws(a, e, f, aim, power)
		"a_decoy": _decoy(a, e, f, aim, power)
		"a_carapace": _carapace(a, e, f)
		"a_barrage": _barrage(a, e, f, aim, power)
		"a_skypierce": _skypierce(a, e, f, aim, power)
		"a_prison": _prison(a, e, f, aim, power)
		"a_wave": _wave(a, e, f, aim, power)
		"a_leap": _leap(a, e, f, aim, power)
		"a_lava_slow": _lava_slow(a, e, f, aim)
		"a_foresight": _foresight(a, e, f)
		"a_expose": _expose(a, e, f, aim)
		"a_maze": _maze(a, e, f, aim)
		"a_reflect": _reflect(a, e, f, aim)
		"a_mirrors": _mirrors(a, e, f)
		"a_misdirect": _misdirect(a, e, f)
		"a_overview": _overview(a, e, f)
		"a_mirror_arena": _mirror_arena(a, e, f)
		"a_clone": _clone(a, e, f, aim)
		"a_pact": _pact(a, e, f, aim)
		"a_bind": _bind(a, e, f, aim, power)
		"a_suppress": _suppress(a, e, f, aim)
		"a_recall": _recall(a, e, f)
		"a_chains": _chains(a, e, f, power)
		"a_limb": _limb(a, e, f, aim, power)
		"a_avatar": _avatar(a, e, f, power)
		"a_hot": _hot(a, e, f)
		"a_soul_link": _soul_link(a, e, f, aim)
		"a_ward": _ward(a, e, f, aim)
		"a_dome_vis": _dome_vis(a, e, f)
		"a_exchange": _exchange(a, e, f)
		"a_mend": _mend(a, e, f)
		"a_cleanse": _cleanse(a, e, f)
		"a_rebirth": _rebirth(a, e, f)
		"a_blink": _blink(a, e, f, aim)
		"a_mark": _mark(a, e, f)
		"a_return": _return(a, e, f)
		"a_rift_cut": _rift_cut(a, e, f, aim, power)
		"a_pocket": _pocket(a, e, f)
		"a_portal": _portal(a, e, f, aim)
		"a_gap": _gap(a, e, f, aim, power)
		"a_anomaly": _anomaly(a, e, f, aim, power)
		"a_gate": _gate(a, e, f, aim)
		"a_crown_elem": _crown_elem(a, e, f)
		"a_barrier": _barrier(a, e, f)
		"a_traps": _traps(a, e, f, aim, power)
		"a_awaken": _awaken(a, e, f)
		"a_schism": _schism(a, e, f, aim, power)
		"a_titan_will": _titan_will(a, e, f, aim, power)
		"a_ascend": _ascend(a, e, f)
		_: ShinobiFX.run(a, e, f, aim, power)

static func _info(a, e: Dictionary, f: Dictionary, power: float) -> Dictionary:
	var info: Dictionary = AbilityExec._info(a, e, f, power)
	if f.has("dtype"):
		info.dtype = str(f.dtype)
	return info

static func _foes(a, c: Vector3, r: float) -> Array:
	return AbilityExec.enemies_in(a, c, r)

static func _hit(a, t, info: Dictionary) -> float:
	return AbilityExec._hit(a, t, info.duplicate())

static func _col(e: Dictionary) -> Color:
	return e.get("vis", {}).get("col", Color(0.6, 0.8, 1.0))

static func _later(a, t: float, cb: Callable) -> void:
	AbilityExec._later(a, t, cb)

static func _ok(a) -> bool:
	return a != null and is_instance_valid(a) and not a.is_dead

static func _gmat(c: Color, alpha := 0.55, energy := 1.6) -> StandardMaterial3D:
	var key := "%s|%.2f|%.1f" % [c.to_html(), alpha, energy]
	if not _mat.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(c.r, c.g, c.b, alpha)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = energy
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mat[key] = m
	return _mat[key]

static func _node(pos: Vector3) -> Node3D:
	var n := Node3D.new()
	if Game.world != null:
		Game.world.fx_root.add_child(n)
		n.global_position = pos
	return n

static func _emit(pos: Vector3, o: Dictionary) -> void:
	var mg = VFX.mgr()
	if mg != null and not MagicFX.lod_far(pos):
		mg.emit(pos, o)

static func _fade_free(n: Node3D, life: float) -> void:
	if n == null or not is_instance_valid(n):
		return
	var tw := n.create_tween()
	tw.tween_interval(maxf(0.0, life - 0.3))
	tw.tween_property(n, "scale", Vector3.ONE * 0.01, 0.3)
	tw.tween_callback(n.queue_free)

## Billboard flash with one of the CC0 particle / VFX textures (see
## reports/ASSETS_REGISTRY.md): swirl, radial bursts, star glows.
const TEX_DIR := "res://assets/thirdparty/rpicster_vfx/%s.png"
static var _tex_mats := {}
static var tex_flashes := 0

static func tex_mat(nm: String, c: Color) -> StandardMaterial3D:
	var key := nm + c.to_html()
	if not _tex_mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_texture = load(TEX_DIR % nm) if ResourceLoader.exists(TEX_DIR % nm) else null
		m.albedo_color = c
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.no_depth_test = false
		_tex_mats[key] = m
	return _tex_mats[key]

static func tex_flash(pos: Vector3, nm: String, size: float, c: Color, life := 0.45, spin := 0.0, grow := 1.6) -> void:
	if Game.world == null or MagicFX.lod_far(pos):
		return
	var mi := MeshInstance3D.new()
	mi.mesh = MeshLib.quad(Vector2(size, size))
	mi.material_override = tex_mat(nm, c)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Game.world.fx_root.add_child(mi)
	mi.global_position = pos
	tex_flashes += 1
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * grow, life).from(Vector3.ONE * 0.4)
	if spin != 0.0:
		tw.tween_property(mi, "rotation:z", spin, life)
	tw.set_parallel(false)
	tw.tween_callback(mi.queue_free)

static func _ground(p: Vector3) -> Vector3:
	return MagicFX.ground_point(p)

static func _target(a, aim: Vector3, rng: float, cone := 50.0):
	return Spells._target(a, aim, rng, cone)

## Components that act only on a chosen target (nothing to do without one):
## [default range, cone]. A technique built on one is refused BEFORE any mana
## is spent when no valid target is in front («Выберите цель»).
const TARGET_COMPS := {"a_gaze_fire": [16.0, 30.0], "a_prison": [10.0, 45.0], "a_expose": [18.0, 50.0], "a_bind": [12.0, 45.0],
	"a_suppress": [14.0, 45.0], "a_soul_link": [14.0, 45.0], "a_gap": [14.0, 50.0]}

## The target component of a technique that is ONLY made of target components
## ({} otherwise). A mixed technique («Владыка четырёх потоков»: wave, blades,
## prison, lava) still acts without a target, so it is not refused.
static func target_comp(e: Dictionary) -> Dictionary:
	var first := {}
	for f in e.get("fx", []):
		if not TARGET_COMPS.has(str(f.c)):
			return {}
		if first.is_empty():
			first = f
	return first

## The target a target-only technique would take now (null = none).
static func pick_target(a, e: Dictionary, aim: Vector3):
	var f := target_comp(e)
	if f.is_empty():
		return null
	var dd: Array = TARGET_COMPS[str(f.c)]
	return _target(a, aim if aim.length() > 0.01 else a.facing, float(f.get("rng", dd[0])), float(dd[1]))

static func _knock_from(t, from: Vector3, k: float) -> void:
	if t.kind == "boss" or t._no_knock():
		return
	var away: Vector3 = t.global_position - from
	away.y = 0
	t.knockback = (away.normalized() if away.length() > 0.2 else Vector3(1, 0, 0)) * k / maxf(1.0, t._scale())

## Destructible scenery and magic structures around a point take damage.
static func _break_things(src, p: Vector3, r: float, amount: float) -> int:
	var n := 0
	if Game.grid != null:
		for dd in Game.grid.query(p, r, "destructible"):
			if is_instance_valid(dd) and dd.has_method("take_hit"):
				dd.take_hit(amount, "blunt", src)
				n += 1
	for s in StoneStructure.live:
		if is_instance_valid(s) and s.global_position.distance_to(p) < r + 1.0:
			s.take_hit(amount * 3.0, "blunt", src)
			n += 1
	return n

# ============================================================== I · spiral
## The rotating sphere in the palm: layered shells and orbit rings.
static func spiral_sphere(parent: Node3D, size: float, c: Color) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	var core := MeshInstance3D.new()
	core.mesh = MeshLib.sphere(size * 0.55, 14, 10)
	core.material_override = _gmat(c.lightened(0.5), 0.95, 3.0)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(core)
	var shell := MeshInstance3D.new()
	shell.mesh = MeshLib.sphere(size, 16, 10)
	shell.material_override = _gmat(c, 0.35, 1.8)
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(shell)
	for i in 3:
		var ring := MeshInstance3D.new()
		ring.mesh = MeshLib.torus(size * 0.92, size * 1.08)
		ring.material_override = _gmat(c.lightened(0.3), 0.7, 2.4)
		ring.rotation_degrees = Vector3(60.0 * i, 30.0 * i, 0)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(ring)
	var sp := Spinner.new()
	sp.rate = Vector3(7.0, 11.0, 5.0)
	root.add_child(sp)
	return root

class Spinner:
	extends Node
	var rate := Vector3(0, 6, 0)
	func _process(delta: float) -> void:
		var p = get_parent()
		if p is Node3D:
			(p as Node3D).rotation += rate * delta

## Charging (the preparation of a technique): the hand gathers the art.
static func charge(a, e: Dictionary, dur: float) -> void:
	if not _ok(a) or a.rig == null:
		return
	var c := _col(e)
	var hn = MagicFX.hand_node(a)
	var fxc: Array = e.get("fx", [])
	var c0: Dictionary = fxc[0] if not fxc.is_empty() else {}
	if str(c0.get("c", "")) == "a_spiral" and hn != null:
		var s := spiral_sphere(hn, float(c0.get("size", 0.3)) * 0.4, c)
		s.position = Vector3(0, 0, 0.12)
		var tw := s.create_tween()
		tw.tween_property(s, "scale", Vector3.ONE * 2.5, maxf(0.1, dur))
		a.set_meta("art_sphere", s.get_instance_id())
		_later(a, dur + 1.2, func():
			if is_instance_valid(s):
				s.queue_free())
	else:
		_emit(MagicFX.hand_pos(a), {"n": 16, "life": maxf(0.3, dur), "col": c, "size": 0.16, "shape": "sphere", "rad": 0.8, "radial": -7.0, "v0": 0.0, "v1": 0.2, "grav": Vector3.ZERO, "expl": 0.0})
		tex_flash(MagicFX.hand_pos(a), "spotlight_1", 1.4, c, maxf(0.3, dur), 0.0, 1.2)
	if int(e.get("tier", 0)) >= 4:
		MagicFX.ground_rune(a.global_position, str(e.get("vis", {}).get("rune", "sigil")), c, 1.4 + 0.3 * int(e.tier), dur + 0.4, 1.2, 1.0)
	if e.get("sfx", "") != "":
		Audio.play_sfx(str(e.sfx), a.global_position, -8.0 if a.is_player else -12.0)

static func _drop_sphere(a) -> Vector3:
	var p: Vector3 = MagicFX.hand_pos(a)
	if a.has_meta("art_sphere"):
		var s = instance_from_id(int(a.get_meta("art_sphere")))
		if s != null and is_instance_valid(s):
			s.queue_free()
		a.remove_meta("art_sphere")
	return p

static func _spiral(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	var reach := float(f.get("reach", 6.0))
	var t = _target(a, aim, reach, 45.0)
	var mode := str(f.get("mode", "palm"))
	var dir := aim
	var dist := 1.2
	if t != null:
		var to: Vector3 = t.global_position - a.global_position
		to.y = 0
		dist = maxf(0.0, to.length() - 1.1)
		if to.length() > 0.05:
			dir = to.normalized()
	if dist > 0.3:
		a.dash_to(dir, dist, Motion.dash_dur(dist), "charge")     # a physical run, never a blink
	var arrive := Motion.dash_dur(dist) if dist > 0.3 else 0.0
	var c := _col(e)
	var tid: int = t.get_instance_id() if t != null else 0
	_later(a, arrive, func():
		if not _ok(a):
			return
		var hp0 := _drop_sphere(a)
		var contact: Vector3 = hp0 + dir * 0.4
		_spiral_contact(a, e, f, power, contact, dir, tid, c)
		if mode == "twin":
			_later(a, 0.35, func():
				if _ok(a):
					var ff := f.duplicate()
					ff.stun = 0.6
					_spiral_contact(a, e, ff, power, MagicFX.hand_pos(a) + dir * 0.4, dir, tid, c.lightened(0.2))))

static func _spiral_contact(a, e: Dictionary, f: Dictionary, power: float, p: Vector3, dir: Vector3, tid: int, c: Color) -> void:
	var size := float(f.get("size", 0.3))
	var n := Node3D.new()
	if Game.world == null:
		return
	Game.world.fx_root.add_child(n)
	n.global_position = p
	spiral_sphere(n, size * 1.6, c)
	_fade_free(n, 0.75)
	tex_flash(p, "effect_4", 1.6 + size * 3.0, c, 0.6, -TAU)
	Audio.play_sfx("k_punch_heavy", p, -3.0)
	var hits := int(f.get("hits", 4))
	var info := _info(a, e, f, power)
	info.amount = float(info.amount) / float(hits)
	info.melee = true
	if f.get("threads", false):
		for k in 6:
			var an := TAU * k / 6.0
			VFX.beam(p, p + Vector3(cos(an), randf_range(-0.6, 0.6), sin(an)) * (1.2 + size * 3.0), Color(0.55, 0.85, 1.0), 0.45, 0.025)
	if f.get("stone", false):
		for k in 6:
			MeshLib.part(n, MeshLib.prism(Vector3(0.14, 0.32, 0.14)), MeshLib.mat(Color(0.5, 0.42, 0.32)), Vector3(cos(TAU * k / 6.0), 0.2 * sin(k), sin(TAU * k / 6.0)) * (size * 2.4), Vector3(randf() * 90, 0, randf() * 90), Vector3.ONE, false)
	var tt0 = instance_from_id(tid) if tid != 0 else null
	if tt0 != null and is_instance_valid(tt0) and tt0.statuses.has("spiral_mark") and str(e.get("sys", "")) == "shinobi" and int(e.get("group", -1)) == 0:
		info.amount = float(info.amount) * 1.5          # «Печать спирали»: the marked target takes more
		tt0.statuses.erase("spiral_mark")
		tex_flash(tt0.chest(), "spotlight_2", 2.0, c, 0.3)
	Audio.play_sfx("art_spiral", p, -2.0)
	for i in hits:
		_later(a, 0.1 * i, func():
			var src = a if _ok(a) else null
			_emit(p, {"n": 10, "life": 0.3, "col": c, "size": 0.14, "shape": "sphere", "rad": size, "tan": 14.0, "v0": 1.0, "v1": 3.0, "grav": Vector3.ZERO})
			for t in _foes(src, p, size * 2.2 + 1.1):
				var inf := info.duplicate()
				inf.hit_pos = t.chest()
				inf.knock = 0.0
				_hit(src, t, inf)
				t.knockback = dir * 1.8)
	var end := 0.1 * hits
	_later(a, end, func():
		var src = a if _ok(a) else null
		VFX.shock(p, 1.5 + size * 3.0, c, 0.4)
		CombatFeel.punch(0.06, 0.25)
		for t in _foes(src, p, size * 2.2 + 1.3):
			_knock_from(t, p - dir, float(f.get("knock", 8.0)))
			if f.has("stun"):
				t.apply_status("stun", float(f.stun))
			if f.get("mark", false):
				t.apply_status("spiral_mark", 6.0)
		if f.has("wave"):
			var wr := float(f.wave)
			VFX.shock(_ground(p), wr, c, 0.6)
			VFX.decal(_ground(p), "crack", wr * 0.8, 20.0, randf() * TAU)
			var winf := _info(src, e, f, power) if src != null else {"amount": power * 0.4, "dtype": "energy"}
			winf.amount = float(winf.amount) * 0.35
			for t in _foes(src, p, wr):
				_hit(src, t, winf)
				_knock_from(t, p, 10.0)
				if t.kind != "boss":
					t.apply_status("knockdown", 0.8)
		if str(f.get("mode", "")) == "breaker":
			_breaker(src, p, float(f.get("break_r", 4.0)), power))

## «Сфера разрушения»: shields, barriers and fortifications give way.
static func _breaker(src, p: Vector3, r: float, power: float) -> void:
	for t in _foes(src, p, r):
		t.shield_hp = 0.0
		t.statuses.erase("magic_shield")
		t.statuses.erase("deflect")
		t.statuses.erase("art_carapace")
		if t.get("shield_fsm") != null and t.shield_fsm.has_method("interrupt") and t.shield_fsm.is_active():
			t.shield_fsm.interrupt("сфера разрушения")
		t.apply_status("armor_break", 6.0, {"mods": {"armor_pct": -0.3}})
		VFX.text(t.chest() + Vector3(0, 0.6, 0), "Защита разрушена", Color(0.6, 0.9, 1.0))
	var broke := _break_things(src, p, r, power * 2.0)
	for b in Barrier.live:
		if is_instance_valid(b) and b.global_position.distance_to(p) < r + b.radius and b.owner_a != src:
			b.damage(power * 4.0)
	if broke > 0 and src != null and src.get("is_player") == true:
		Events.notify.emit("Разрушено укреплений: %d" % broke, Color(0.6, 0.9, 1.0))

## A small art body that flies by itself: spiral throws, splitting cores,
## wind blades, cutting arcs — manual sweep against actors and walls.
class Orb:
	extends Node3D
	var src = null
	var e := {}
	var f := {}
	var power := 0.0
	var vel := Vector3.ZERO
	var dist := 0.0
	var max_dist := 16.0
	var radius := 0.45
	var hit_ids := {}
	var pierce := 0
	var curve := 0.0
	var on_end: Callable = Callable()
	var on_hit: Callable = Callable()
	var homing = null
	var life := 0.0
	var split_at := -1.0
	var dead := false

	func _physics_process(delta: float) -> void:
		if dead:
			return
		life += delta
		if homing != null and is_instance_valid(homing) and not homing.is_dead:
			var want: Vector3 = (homing.chest() - global_position).normalized() * vel.length()
			vel = vel.lerp(want, clampf(4.0 * delta, 0.0, 1.0))
		if curve != 0.0:
			vel = vel.rotated(Vector3.UP, curve * delta * (1.0 if life < 0.35 else -1.0))
		var step := vel * delta
		var from := global_position
		var to := from + step
		var sp := Combat.space()
		if sp:
			var q := PhysicsRayQueryParameters3D.create(from, to, Actor.LAYER_WORLD | Actor.LAYER_DESTRUCT)
			var r := sp.intersect_ray(q)
			if not r.is_empty():
				global_position = r.position
				_finish()
				return
		global_position = to
		dist += step.length()
		var s = src if src != null and is_instance_valid(src) else null
		for t in Game.actors_near(global_position, radius + 1.0):
			if t.is_dead or hit_ids.has(t.actor_id) or t == s:
				continue
			if s != null and not Game.can_damage(s, t):
				continue
			if t.chest().distance_to(global_position) > radius + t.radius() + 0.2:
				continue
			hit_ids[t.actor_id] = true
			if on_hit.is_valid():
				on_hit.call(self, t)
			if pierce <= 0:
				_finish()
				return
			pierce -= 1
		if split_at > 0.0 and life >= split_at:
			_finish()
			return
		if dist >= max_dist:
			_finish()

	func _finish() -> void:
		if dead:
			return
		dead = true
		if on_end.is_valid():
			on_end.call(self)
		queue_free()

static func make_orb(a, e: Dictionary, f: Dictionary, power: float, from: Vector3, vel: Vector3, look: Node3D) -> Orb:
	var o := Orb.new()
	o.src = a
	o.e = e
	o.f = f
	o.power = power
	o.vel = vel
	o.max_dist = float(f.get("rng", 16.0))
	o.pierce = int(f.get("pierce", 0))
	if Game.world == null:
		return o
	Game.world.fx_root.add_child(o)
	o.global_position = from
	if look != null:
		o.add_child(look)
	return o

static func _orbs(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	var mode := str(f.get("mode", "blades"))
	var c := _col(e)
	var n := int(f.get("n", 1))
	var spread := float(f.get("spread", 0.0))
	var spd := float(f.get("spd", 18.0))
	var t = _target(a, aim, float(f.get("rng", 16.0)), 35.0)
	var from: Vector3 = _drop_sphere(a) if a.rig != null else a.chest()
	var dir := aim
	if t != null:
		dir = (t.chest() - from).normalized()
	for i in n:
		var ang := 0.0
		if n > 1:
			ang = deg_to_rad(-spread * 0.5 + spread * float(i) / float(n - 1))
		var d2 := dir.rotated(Vector3.UP, ang)
		var look := Node3D.new()
		match mode:
			"blades", "wind":
				var blade := MeshInstance3D.new()
				blade.mesh = MeshLib.torus(0.32, 0.42) if mode == "blades" else MeshLib.box(Vector3(1.2, 0.04, 0.22))
				blade.material_override = _gmat(c, 0.75, 2.4)
				blade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				blade.scale = Vector3(1.0, 0.25, 1.0) if mode == "blades" else Vector3.ONE
				look.add_child(blade)
				var sp := Spinner.new()
				sp.rate = Vector3(0, 18.0, 0) if mode == "blades" else Vector3.ZERO
				blade.add_child(sp)
			"needles", "arrow":
				var nd := MeshInstance3D.new()
				nd.mesh = MeshLib.box(Vector3(0.04, 0.04, 0.7 if mode == "needles" else 1.2))
				nd.material_override = _gmat(c.lightened(0.3), 0.9, 3.0)
				nd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				look.add_child(nd)
				if mode == "arrow":
					black_fire_vis(look, 3.0, 0.2)
			"fireball", "fireflies":
				var fb := MeshInstance3D.new()
				fb.mesh = MeshLib.sphere(0.55 if mode == "fireball" else 0.22, 12, 8)
				fb.material_override = _gmat(Color(1.0, 0.55, 0.15), 0.95, 3.5)
				fb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				look.add_child(fb)
				var mgf = VFX.mgr()
				if mgf != null:
					var emf: CPUParticles3D = mgf.make_emitter({"n": 16, "life": 0.4, "mat": "add", "col": Color(1.0, 0.45, 0.1), "size": 0.45 if mode == "fireball" else 0.2, "v0": 0.2, "v1": 0.8, "grav": Vector3(0, 1.5, 0), "expl": 0.0, "local": false})
					if emf != null:
						look.add_child(emf)
						emf.emitting = true
			_:
				spiral_sphere(look, 0.3 if mode == "split" else 0.42, c)
		var o := make_orb(a, e, f, power, from + d2 * 0.3, d2 * spd, look)
		if mode in ["needles", "arrow"]:
			look.rotation.y = atan2(d2.x, d2.z)
		o.curve = float(f.get("curve", 0.0)) * (1.0 if i % 2 == 0 else -1.0)
		o.radius = 0.5 if mode != "throw" else 0.7
		if mode in ["needles", "arrow", "fireflies"]:
			o.radius = 0.35
			o.on_hit = func(_orb, tgt):
				var inf3 := _info(a, e, f, power) if _ok(a) else {"amount": power * float(f.get("mult", 0.4)), "dtype": str(e.dtype)}
				inf3.hit_pos = tgt.chest()
				_hit(a if _ok(a) else null, tgt, inf3)
		elif mode == "fireball":
			o.radius = 0.6
			o.on_hit = func(orb, _tgt):
				orb.pierce = 0
			o.on_end = func(orb):
				var bp: Vector3 = orb.global_position
				var br := float(f.get("r", 4.0))
				VFX.explosion(bp, br, Color(1.0, 0.5, 0.15))
				tex_flash(bp, "effect_2", br * 1.8, Color(1.0, 0.6, 0.25), 0.4)
				Audio.play_sfx("explosion", bp, -2.0)
				var inf4 := _info(a, e, f, power) if _ok(a) else {"amount": power, "dtype": "fire"}
				inf4.status = {"burn": float(inf4.amount) * 0.12}
				for tb in _foes(a if _ok(a) else null, bp, br):
					_hit(a if _ok(a) else null, tb, inf4)
					_knock_from(tb, bp, 6.0)
		elif mode in ["blades", "wind"]:
			o.on_hit = func(orb, tgt):
				var inf := _info(a if _ok(a) else null, e, f, power) if _ok(a) else {"amount": power * float(f.get("mult", 0.5)), "dtype": str(e.dtype)}
				inf.hit_pos = tgt.chest()
				_hit(a if _ok(a) else null, tgt, inf)
				_emit(tgt.chest(), {"n": 8, "life": 0.25, "mat": "streak", "col": c, "size": 0.2, "v0": 4.0, "v1": 8.0, "grav": Vector3.ZERO})
		elif mode == "throw":
			o.on_hit = func(orb, _tgt):
				orb.pierce = 0
			o.on_end = func(orb):
				_vortex_burst(a, e, f, power, orb.global_position, c)
		elif mode == "split":
			o.split_at = 0.45
			o.on_hit = func(orb, tgt):
				var inf2 := _info(a, e, f, power) if _ok(a) else {"amount": power * 0.6, "dtype": "energy"}
				_hit(a if _ok(a) else null, tgt, inf2)
			o.on_end = func(orb):
				_split(a, e, f, power, orb.global_position, orb.vel, c)
		Audio.play_sfx("slash_air" if mode in ["blades", "wind"] else "art_spiral", from, -6.0)

static func _vortex_burst(a, e: Dictionary, f: Dictionary, power: float, p: Vector3, c: Color) -> void:
	var r := float(f.get("r", 3.0))
	var n := Node3D.new()
	if Game.world == null:
		return
	Game.world.fx_root.add_child(n)
	n.global_position = p
	spiral_sphere(n, 0.9, c)
	_fade_free(n, 0.9)
	tex_flash(p, "effect_4", float(f.get("r", 3.0)) * 1.6, c, 0.8, -TAU * 1.5)
	var info := _info(a, e, f, power) if _ok(a) else {"amount": power, "dtype": "energy"}
	info.amount = float(info.amount) / 5.0
	for i in 5:
		_later(a, 0.12 * i, func():
			var src = a if _ok(a) else null
			_emit(p, {"n": 14, "life": 0.35, "col": c, "size": 0.18, "shape": "sphere", "rad": r * 0.6, "radial": -10.0, "tan": 10.0, "v0": 0.0, "v1": 0.5, "grav": Vector3.ZERO})
			for t in _foes(src, p, r):
				var to: Vector3 = p - t.global_position
				to.y = 0
				if to.length() > 0.5 and t.kind != "boss":
					t.knockback = to.normalized() * float(f.get("pull", 3.0))
				_hit(src, t, info))
	_later(a, 0.65, func():
		VFX.shock(p, r + 1.0, c, 0.4)
		for t in _foes(a if _ok(a) else null, p, r + 0.5):
			_knock_from(t, p, 9.0))

static func _split(a, e: Dictionary, f: Dictionary, power: float, p: Vector3, vel: Vector3, c: Color) -> void:
	var k := int(f.get("split", 6))
	var targets := _foes(a if _ok(a) else null, p, 14.0)
	VFX.flash(p, c, 0.15, 3.0)
	for i in k:
		var d := vel.normalized().rotated(Vector3.UP, deg_to_rad(-70.0 + 140.0 * float(i) / float(maxi(1, k - 1))))
		var look := Node3D.new()
		spiral_sphere(look, 0.16, c)
		var ff := f.duplicate()
		ff.rng = 12.0
		var o := make_orb(a, e, ff, power, p, d * 14.0, look)
		o.radius = 0.35
		if not targets.is_empty():
			o.homing = targets[i % targets.size()]
		o.on_hit = func(_orb, tgt):
			var inf := _info(a, e, f, power) if _ok(a) else {"amount": power * 0.5, "dtype": "energy"}
			inf.hit_pos = tgt.chest()
			_hit(a if _ok(a) else null, tgt, inf)
			_emit(tgt.chest(), {"n": 8, "life": 0.3, "col": c, "size": 0.15, "v0": 2.0, "v1": 4.0})

## «Корона вихря»: defensive orbiting spheres.
class Crown:
	extends Node3D
	var owner_a = null
	var e := {}
	var f := {}
	var power := 0.0
	var spheres: Array = []
	var life := 8.0
	var r := 1.7
	var acc := 0.0
	var ang := 0.0
	var hit_cd := {}
	var orbit_fx := false

	func _process(delta: float) -> void:
		if owner_a == null or not is_instance_valid(owner_a) or owner_a.is_dead or life <= 0.0 or spheres.is_empty():
			queue_free()
			return
		life -= delta
		global_position = owner_a.global_position + Vector3(0, 1.1, 0)
		ang += delta * 3.4
		for i in spheres.size():
			var s: Node3D = spheres[i]
			var a2 := ang + TAU * float(i) / float(spheres.size())
			s.position = Vector3(cos(a2) * r, sin(ang * 2.0 + i) * 0.25, sin(a2) * r)
		acc += delta
		if acc < 0.1:
			return
		acc = 0.0
		var info: Dictionary = ArtsFX._info(owner_a, e, f, power)
		for i in range(spheres.size() - 1, -1, -1):
			var s2: Node3D = spheres[i]
			var sp: Vector3 = s2.global_position
			if bool(f.get("block", false)):
				for p in ArtsFX.live_projectiles(sp, 1.1):
					if is_instance_valid(p) and not p.dead and p.global_position.distance_to(sp) < 1.0 and p.src != owner_a and (p.src == null or not is_instance_valid(p.src) or Game.is_enemy(owner_a, p.src)):
						p._end(p.global_position, false)
						ArtsFX.stats.blocked += 1
						VFX.flash(sp, Color(0.6, 0.9, 1.0), 0.1, 2.0)
						s2.queue_free()
						spheres.remove_at(i)
						break
			if not is_instance_valid(s2):
				continue
			for t in AbilityExec.enemies_in(owner_a, sp, 0.9):
				if float(hit_cd.get(t.actor_id, 0.0)) > Time.get_ticks_msec():
					continue
				hit_cd[t.actor_id] = Time.get_ticks_msec() + 600
				var inf := info.duplicate()
				inf.hit_pos = t.chest()
				AbilityExec._hit(owner_a, t, inf)
				ArtsFX._knock_from(t, owner_a.global_position, 5.0)

static func live_projectiles(p: Vector3, r: float) -> Array:
	var out: Array = []
	if Game.world == null:
		return out
	for n in Game.world.fx_root.get_children():
		if n is Projectile and not n.dead and n.global_position.distance_to(p) < r:
			out.append(n)
	return out

static func _crown(a, e: Dictionary, f: Dictionary, power: float) -> void:
	var old = a.get_meta("art_crown", null) if a.has_meta("art_crown") else null
	if old != null and is_instance_valid(old):
		old.queue_free()
	var cr := Crown.new()
	cr.owner_a = a
	cr.e = e
	cr.f = f
	cr.power = power
	cr.life = float(f.get("dur", 8.0))
	cr.r = float(f.get("r", 1.7))
	if Game.world == null:
		return
	Game.world.fx_root.add_child(cr)
	for i in int(f.get("n", 4)):
		var s := Node3D.new()
		cr.add_child(s)
		spiral_sphere(s, 0.22, _col(e))
		cr.spheres.append(s)
	a.set_meta("art_crown", cr)

## «Сердце абсолютного вращения»: pull → giant sphere → drill → culmination.
static func _absolute(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	var c := _col(e)
	var r := float(f.get("r", 7.0))
	var p := _ground(Spells._aim_point(a, aim, float(f.get("rng", 14.0))))
	VFX.telegraph(p, r, 2.6, c)
	MagicFX.ground_rune(p, "wind", c, r, 3.0, 2.0, 1.2)
	Zone.create("vortex", a, p, r, 1.4, {"amount": power * 0.05, "dtype": "energy", "src": a}, {"pull": 5.0})
	var big := _node(p + Vector3(0, 9.0, 0))
	spiral_sphere(big, 2.4, c)
	var tw := big.create_tween()
	tw.tween_property(big, "global_position", p + Vector3(0, 1.6, 0), 1.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	var info := _info(a, e, f, power)
	for i in 3:
		_later(a, 1.3 + 0.35 * i, func():
			var src = a if _ok(a) else null
			VFX.shock(p, r * (0.4 + 0.2 * i), c, 0.35)
			Audio.play_sfx("art_spiral", p, 0.0)
			var inf := info.duplicate()
			inf.amount = float(info.amount) * 0.18
			for t in _foes(src, p, r * 0.8):
				_hit(src, t, inf))
	_later(a, 2.45, func():
		var src = a if _ok(a) else null
		if is_instance_valid(big):
			big.queue_free()
		CombatFeel.ultimate_release(p, c)
		VFX.explosion(p, r, c)
		tex_flash(p + Vector3(0, 1.5, 0), "effect_1", r * 2.2, c, 0.7)
		VFX.decal(p, "crack", r * 1.2, 40.0, randf() * TAU)
		VFX.decal(p, "scorch", r, 40.0, randf() * TAU)
		Audio.play_sfx("ultimate_boom", p, 2.0)
		Audio.play_sfx("k_low_boom", p, 0.0)
		var inf2 := info.duplicate()
		inf2.amount = float(info.amount) * 0.7
		for t in _foes(src, p, r):
			_hit(src, t, inf2)
			_knock_from(t, p, 16.0)
			if t.kind != "boss" and t.is_on_floor():
				t.velocity.y = 7.0
		_break_things(src, p, r, power * 2.0))

# ============================================================== II · black flame
## A black flame emitter attached to a node (blades, pillars, layers…).
static func black_fire_vis(n: Node3D, dur: float, rad := 0.4) -> void:
	var mg = VFX.mgr()
	if mg == null or n == null or not is_instance_valid(n) or not n.is_inside_tree():
		return
	var em: CPUParticles3D = mg.make_emitter({"n": 16, "life": 0.6, "mat": "add", "col": Color(0.12, 0.02, 0.18), "size": 0.3, "v0": 0.4, "v1": 1.2, "grav": Vector3(0, 2.0, 0), "shape": "sphere", "rad": rad, "expl": 0.0, "ramp": "smoke", "local": false})
	if em == null:
		return
	n.add_child(em)
	em.emitting = true
	n.get_tree().create_timer(dur, false).timeout.connect(func():
		if is_instance_valid(em):
			em.queue_free())

static func black_fire(t, src, dps: float, dur: float) -> void:
	t.apply_status("black_fire", dur, {"dot": dps, "dtype": "fire", "src": src, "mods": {"heal_in": -0.3}, "sticky": true})
	if t.rig != null and not MagicFX.lod_far(t.global_position):
		var mg = VFX.mgr()
		if mg != null:
			var em: CPUParticles3D = mg.make_emitter({"n": 18, "life": 0.7, "mat": "add", "col": Color(0.12, 0.02, 0.18), "size": 0.35, "v0": 0.6, "v1": 1.6, "grav": Vector3(0, 2.0, 0), "shape": "sphere", "rad": 0.45, "expl": 0.0, "ramp": "smoke"})
			if em != null:
				t.add_child(em)
				em.position = Vector3(0, 1.0, 0)
				em.emitting = true
				t.get_tree().create_timer(dur, false).timeout.connect(func():
					if is_instance_valid(em):
						em.emitting = false
						em.get_tree().create_timer(1.0, false).timeout.connect(em.queue_free))

static func _gaze_fire(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	var t = _target(a, aim, float(f.get("rng", 16.0)), 30.0)
	if t == null:
		if a.is_player:
			Events.notify.emit("%s: цель не в поле зрения" % e.name, Color(0.8, 0.7, 0.9))
		return
	var tid: int = t.get_instance_id()
	var ring := _node(t.global_position + Vector3(0, 0.1, 0))
	MagicFX.ground_rune(Vector3.ZERO, "fire", Color(0.4, 0.1, 0.5), 1.0, 0.4, 3.0, 1.0, ring)
	_fade_free(ring, 0.45)
	_later(a, 0.3, func():
		var tt = instance_from_id(tid)
		if tt == null or not is_instance_valid(tt) or tt.is_dead or not _ok(a):
			return
		var dps := power * float(f.get("dps", 0.35))
		black_fire(tt, a, dps, float(f.get("dur", 6.0)))
		VFX.flash(tt.chest(), Color(0.3, 0.05, 0.4), 0.2, 2.5)
		tex_flash(tt.chest(), "spotlight_2", 2.2, Color(0.55, 0.15, 0.75), 0.4)
		Audio.play_sfx("fire_cast", tt.global_position, -4.0)
		tt.add_aggro(a, 20.0))

static func _blackzone(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	var p := _ground(AbilityExec._center(a, f, aim))
	var info := _info(a, e, f, power)
	info.amount = float(info.amount) * float(f.get("mult", 0.3))
	info.proc = true
	info.status = {}
	var z := Zone.create("dark", a, p, float(f.get("r", 2.6)), float(f.get("dur", 6.0)), info, {"ab": e.id, "black_fire": true})
	if z != null:
		var em := _node(p)
		_emit(p, {"n": 30, "life": 1.0, "col": Color(0.1, 0.02, 0.15), "size": 0.6, "shape": "sphere", "rad": float(f.get("r", 2.6)), "v0": 0.5, "v1": 2.0, "grav": Vector3(0, 2.5, 0), "ramp": "smoke"})
		_fade_free(em, 0.1)
	_later(a, 0.3, func():
		for t in _foes(a if _ok(a) else null, p, float(f.get("r", 2.6))):
			black_fire(t, a if _ok(a) else null, power * 0.15, 3.0))

## «Огненная спираль»: a flame ring orbiting the caster.
static func _orbit(a, e: Dictionary, f: Dictionary, power: float) -> void:
	var cr := Crown.new()
	cr.owner_a = a
	cr.e = e
	var ff := f.duplicate()
	ff.block = false
	cr.f = ff
	cr.power = power
	cr.life = float(f.get("dur", 4.0))
	cr.r = float(f.get("r", 2.6))
	if Game.world == null:
		return
	Game.world.fx_root.add_child(cr)
	for i in int(f.get("n", 3)):
		var s := Node3D.new()
		cr.add_child(s)
		var fl := MeshInstance3D.new()
		fl.mesh = MeshLib.sphere(0.32, 8, 6)
		fl.material_override = _gmat(Color(0.25, 0.05, 0.35), 0.85, 2.0)
		s.add_child(fl)
		var mg = VFX.mgr()
		if mg != null:
			var em: CPUParticles3D = mg.make_emitter({"n": 12, "life": 0.4, "mat": "add", "col": Color(0.45, 0.1, 0.6), "size": 0.3, "v0": 0.2, "v1": 0.8, "grav": Vector3(0, 2.0, 0), "expl": 0.0, "local": false})
			if em != null:
				s.add_child(em)
				em.emitting = true
		cr.spheres.append(s)

## Energy wall (black fire): burns what crosses it, burns projectiles.
class ArtWall:
	extends Node3D
	var src = null
	var info := {}
	var life := 7.0
	var length := 8.0
	var dir := Vector3.FORWARD
	var acc := 0.0
	var crossed := {}
	var kind := "blackfire"

	func _process(delta: float) -> void:
		life -= delta
		if life <= 0.0:
			queue_free()
			return
		acc += delta
		if acc < 0.15:
			return
		acc = 0.0
		var side := dir.cross(Vector3.UP).normalized()
		var a := global_position - side * length * 0.5
		var b := global_position + side * length * 0.5
		for p in ArtsFX.live_projectiles(global_position, length * 0.5 + 1.0):
			var cp := Geometry3D.get_closest_point_to_segment(p.global_position, a, b)
			if cp.distance_to(p.global_position) < 0.9 and (src == null or not is_instance_valid(src) or p.src != src):
				p._end(p.global_position, false)
				ArtsFX.stats.blocked += 1
				VFX.flash(p.global_position, Color(0.4, 0.1, 0.5), 0.1, 2.0)
		var s = src if src != null and is_instance_valid(src) else null
		for t in Game.actors_near(global_position, length * 0.5 + 1.0):
			if t.is_dead or (s != null and not Game.can_damage(s, t)) or t == s:
				continue
			var cp2 := Geometry3D.get_closest_point_to_segment(t.global_position, a, b)
			if cp2.distance_to(t.global_position) > 0.9 + t.radius():
				continue
			if float(crossed.get(t.actor_id, 0.0)) > Time.get_ticks_msec():
				continue
			crossed[t.actor_id] = Time.get_ticks_msec() + 700
			var inf := info.duplicate()
			Combat.deal(s, t, inf)
			match kind:
				"storm":
					t.apply_status("stun", 0.5)
				"water":
					t.apply_status("wet", 8.0)
					t.apply_status("slow", 2.0, {"f": 0.5})
					t.statuses.erase("black_fire")
				_:
					ArtsFX.black_fire(t, s, float(info.get("amount", 10.0)) * 0.3, 3.0)

static func _wall(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	var p := _ground(a.global_position + aim * float(f.get("dist", 4.0)))
	var w := ArtWall.new()
	w.src = a
	w.info = _info(a, e, f, power)
	w.life = float(f.get("dur", 7.0))
	w.length = float(f.get("len", 8.0))
	w.dir = aim
	w.kind = str(f.get("kind", "blackfire"))
	if Game.world == null:
		return
	Game.world.fx_root.add_child(w)
	w.global_position = p
	w.look_at(p + aim, Vector3.UP)
	var segs := int(w.length / 1.0)
	for i in segs:
		var x := -w.length * 0.5 + w.length * (float(i) + 0.5) / float(segs)
		var fl := MeshInstance3D.new()
		fl.mesh = MeshLib.box(Vector3(0.9, 2.4, 0.25))
		var wcol: Color = {"storm": Color(0.6, 0.75, 1.0), "water": Color(0.3, 0.6, 1.0)}.get(w.kind, Color(0.18, 0.03, 0.25))
		fl.material_override = _gmat(wcol, 0.6 if w.kind != "blackfire" else 0.7, 2.2 if w.kind == "storm" else 1.4)
		fl.position = Vector3(x, 1.2, 0)
		fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		w.add_child(fl)
	var mg = VFX.mgr()
	if mg != null:
		var em: CPUParticles3D = mg.make_emitter({"n": 40, "life": 0.9, "mat": "add", "col": Color(0.45, 0.12, 0.6), "size": 0.45, "v0": 1.0, "v1": 2.5, "grav": Vector3(0, 2.0, 0), "shape": "box", "box": Vector3(w.length * 0.5, 0.2, 0.2), "expl": 0.0, "ramp": "smoke"})
		if em != null:
			w.add_child(em)
			em.position = Vector3(0, 0.3, 0)
			em.emitting = true
	Audio.play_sfx("fire_cast", p, -2.0)

## Weapon imbue (burning blades / elemental crown) — read by on_hit.
static func _imbue(a, e: Dictionary, f: Dictionary) -> void:
	a.apply_status("art_imbue", float(f.get("dur", 12.0)), {"dtypes": [str(f.get("dtype", "fire"))], "add": float(f.get("add", 0.3)), "black": str(f.get("status", "")) == "black_fire", "ab": e.id})
	VFX.ring(a.global_position, 1.6, _col(e), 0.5)
	if a.rig != null:
		var hn = MagicFX.hand_node(a)
		var mg = VFX.mgr()
		if hn != null and mg != null:
			var em: CPUParticles3D = mg.make_emitter({"n": 16, "life": 0.5, "mat": "add", "col": Color(0.45, 0.1, 0.6), "size": 0.25, "v0": 0.3, "v1": 1.0, "grav": Vector3(0, 2.0, 0), "expl": 0.0})
			if em != null:
				hn.add_child(em)
				em.emitting = true
				a.get_tree().create_timer(float(f.get("dur", 12.0)), false).timeout.connect(func():
					if is_instance_valid(em):
						em.queue_free())

## Melee hits of an actor (called from Combat.deal through LegendaryArts.on_hit).
static func on_hit(att, tgt, dealt: float, info: Dictionary) -> void:
	if att == null or not is_instance_valid(att) or tgt == null or not is_instance_valid(tgt) or tgt.is_dead:
		return
	if info.get("art_extra", false) or info.get("proc", false):
		return
	if att.statuses.has("art_imbue") and info.get("melee", false):
		var im: Dictionary = att.statuses.art_imbue
		for dt in im.get("dtypes", []):
			Combat.deal(att, tgt, {"amount": dealt * float(im.add), "dtype": str(dt), "src": att, "art_extra": true, "proc": true})
			VFX.burst(tgt.chest(), Combat.element_color(str(dt)), 6, 0.2)
		if im.get("black", false):
			black_fire(tgt, att, dealt * 0.1, 2.0)
	if att.statuses.has("art_ascend") and info.get("melee", false):
		Combat.deal(att, tgt, {"amount": dealt * 0.25, "dtype": "energy", "src": att, "art_extra": true, "proc": true})
		_emit(tgt.chest(), {"n": 10, "life": 0.35, "col": Color(1.0, 0.85, 0.45), "size": 0.18, "tan": 12.0, "shape": "sphere", "rad": 0.4, "v0": 1.0, "v1": 3.0, "grav": Vector3.ZERO})
	var av = avatar_of(att)
	if av != null and float(av.echo) > 0.0 and info.get("melee", false):
		av.echo_strike(tgt)

## «Печать угасания» and similar area seals on a few foes.
static func _seal_area(a, e: Dictionary, f: Dictionary) -> void:
	var r := float(f.get("r", 6.0))
	MagicFX.ground_rune(a.global_position, str(e.get("vis", {}).get("rune", "sigil")), _col(e), r, 1.0, 1.5, 1.0)
	var foes := _foes(a, a.global_position, r)
	foes.sort_custom(func(x, y): return x.global_position.distance_to(a.global_position) < y.global_position.distance_to(a.global_position))
	var prm: Dictionary = f.get("prm", {}).duplicate(true)
	prm.ab = e.id
	for t in foes.slice(0, int(f.get("max", 4))):
		t.apply_status(str(f.status), float(f.get("dur", 10.0)), prm)
		SpellVFX.fx("debuff", e, {"a": a, "t": t})
		t.add_aggro(a, 10.0)

## A physical dash ending in a strike (vortex rush, thunder lunge) or a
## long dash with a trail (ash wings). Never a teleport.
static func _dash_hit(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	var dist := float(f.get("dist", 9.0))
	var t = _target(a, aim, dist + 1.0, 40.0)
	var dir := aim
	if t != null and float(f.get("r", 0.0)) > 0.0:
		var to: Vector3 = t.global_position - a.global_position
		to.y = 0
		dir = to.normalized()
		dist = clampf(to.length() - 0.9, 1.0, dist)
	var dur := Motion.dash_dur(dist)
	a.face_dir(dir)
	a.dash_to(dir, dist, dur, str(f.get("style", "charge")))
	var c := _col(e)
	var trail := str(f.get("trail", ""))
	var steps := int(dur / 0.06)
	for i in steps:
		_later(a, 0.06 * i, func():
			if not _ok(a):
				return
			var p: Vector3 = a.global_position
			match trail:
				"lightning":
					VFX.lightning(p + Vector3(0, 1.0, 0), p + Vector3(randf_range(-1, 1), 0.2, randf_range(-1, 1)), c, 0.12, 0.05, 1)
				"fire":
					if i % 2 == 0:
						var info := _info(a, e, f, power)
						info.amount = maxf(4.0, power * 0.08)
						info.proc = true
						Zone.create("fire", a, _ground(p), 1.2, 3.0, info, {"ab": e.id})
				"spiral":
					_emit(p + Vector3(0, 1.0, 0), {"n": 6, "life": 0.3, "col": c, "size": 0.2, "tan": 10.0, "shape": "ring", "rad": 0.6, "v0": 0.2, "v1": 0.6, "grav": Vector3.ZERO})
			MagicFX.ghost(a, c, 0.3))
	if f.get("wings", false) and a.rig != null:
		_wings(a, c, dur + 0.3)
	if float(f.get("r", 0.0)) <= 0.0:
		return
	_later(a, dur, func():
		if not _ok(a):
			return
		var p: Vector3 = a.global_position + dir * 1.0
		VFX.shock(p, float(f.r) + 0.5, c, 0.3)
		if trail == "lightning":
			Audio.play_sfx("art_chirp", p, 0.0)
			VFX.lightning(a.chest(), p + Vector3(0, 1.0, 0) + dir, c, 0.25, 0.1, 3)
		for tt in _foes(a, p, float(f.r)):
			var inf := _info(a, e, f, power)
			inf.melee = true
			inf.hit_pos = tt.chest()
			_hit(a, tt, inf)
			_knock_from(tt, a.global_position, float(f.get("knock", 6.0)))
			if f.has("stun"):
				tt.apply_status("stun", float(f.stun))
			if f.has("status"):
				AbilityExec.apply_statuses(tt, f.status, a)
		CombatFeel.punch(0.05, 0.2))

static func _wings(a, c: Color, life: float) -> void:
	var chest = a.rig.j.get("chest") if a.rig.get("j") != null else null
	if chest == null:
		return
	var root := Node3D.new()
	(chest as Node3D).add_child(root)
	root.position = Vector3(0, 0.1, -0.18)
	for s in [-1.0, 1.0]:
		var w := MeshInstance3D.new()
		w.mesh = MeshLib.prism(Vector3(1.6, 0.9, 0.04))
		w.material_override = _gmat(c, 0.55, 2.2)
		w.position = Vector3(0.85 * s, 0.25, 0)
		w.rotation_degrees = Vector3(0, 0, -100.0 * s)
		w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(w)
	var tw := root.create_tween()
	tw.tween_property(root, "scale", Vector3(1.2, 1.2, 1.2), 0.2)
	tw.tween_interval(maxf(0.0, life - 0.4))
	tw.tween_property(root, "scale", Vector3.ONE * 0.01, 0.2)
	tw.tween_callback(root.queue_free)

## Ground sigil with sequential strikes (black tongues, thunder lord).
static func _sigil(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	var c := _col(e)
	var center := _ground(AbilityExec._center(a, f, aim))
	var r := float(f.get("r", 6.0))
	var kind := str(f.get("kind", "tongue"))
	MagicFX.ground_rune(center, "storm" if kind == "thunder" else "fire", c, r, float(f.get("n", 8)) * float(f.get("interval", 0.2)) + 1.5, 1.0, 1.2)
	var n := int(f.get("n", 8))
	var hr := float(f.get("hit_r", 1.6))
	var info := _info(a, e, f, power)
	for i in n:
		_later(a, 0.3 + float(f.get("interval", 0.2)) * i, func():
			var src = a if _ok(a) else null
			var pool := _foes(src, center, r)
			var p := center
			if not pool.is_empty():
				p = pool[i % pool.size()].global_position
			else:
				var an := randf() * TAU
				p = center + Vector3(cos(an), 0, sin(an)) * randf_range(0.5, r)
			p = _ground(p)
			VFX.telegraph(p, hr, 0.3, c)
			_later(src, 0.3, func():
				var s2 = a if _ok(a) else null
				if kind == "thunder":
					MagicFX.sky_strike(p, c, hr)
					Audio.play_sfx("thunder", p, -4.0)
				else:
					_emit(p, {"n": 24, "life": 0.6, "col": Color(0.15, 0.02, 0.22), "size": 0.5, "shape": "ring", "rad": hr * 0.6, "v0": 6.0, "v1": 10.0, "dir": Vector3.UP, "spread": 12.0, "grav": Vector3(0, -6.0, 0), "ramp": "smoke"})
					_emit(p, {"n": 14, "life": 0.5, "col": Color(0.55, 0.15, 0.75), "size": 0.3, "shape": "ring", "rad": hr * 0.5, "v0": 5.0, "v1": 9.0, "dir": Vector3.UP, "spread": 10.0})
					Audio.play_sfx("fire_cast", p, -6.0)
				for t in _foes(s2, p, hr):
					var inf := info.duplicate()
					inf.hit_pos = t.chest()
					_hit(s2, t, inf)
					if kind == "thunder":
						t.apply_status("stun", 0.4)
					else:
						black_fire(t, s2, float(info.amount) * 0.12, 3.0)
						if t.kind != "boss" and t.is_on_floor():
							t.velocity.y = 5.0))
	if f.has("finale"):
		_later(a, 0.6 + float(f.get("interval", 0.2)) * n, func():
			var src = a if _ok(a) else null
			MagicFX.sky_strike(center, c, r * 0.4)
			MagicFX.thunderclap(center, r * 0.5)
			Audio.play_sfx("thunder", center, 2.0)
			var inf2 := info.duplicate()
			inf2.amount = float(info.amount) * float(f.finale)
			for t in _foes(src, center, r * 0.5):
				_hit(src, t, inf2)
				t.apply_status("stun", 1.0))

## «Пламя последней звезды»: seal, explosion, a burning arena.
static func _star(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	var r := float(f.get("r", 9.0))
	var p := _ground(Spells._aim_point(a, aim, float(f.get("rng", 16.0))))
	var c := Color(0.5, 0.12, 0.65)
	VFX.telegraph(p, r, 1.4, c)
	MagicFX.ground_rune(p, "fire", c, r, 2.0, 2.4, 1.3)
	var star := _node(p + Vector3(0, 12.0, 0))
	var core := MeshInstance3D.new()
	core.mesh = MeshLib.sphere(1.4, 14, 10)
	core.material_override = _gmat(Color(1.0, 0.75, 0.9), 0.95, 4.0)
	star.add_child(core)
	var tw := star.create_tween()
	tw.tween_property(star, "global_position", p + Vector3(0, 0.8, 0), 1.3).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	var info := _info(a, e, f, power)
	_later(a, 1.4, func():
		var src = a if _ok(a) else null
		if is_instance_valid(star):
			star.queue_free()
		CombatFeel.ultimate_release(p, c)
		VFX.explosion(p, r, Color(0.7, 0.3, 1.0))
		tex_flash(p + Vector3(0, 2.0, 0), "effect_2", r * 2.4, Color(0.8, 0.45, 1.0), 0.8)
		Audio.play_sfx("catastrophe_boom", p, 2.0)
		Audio.play_sfx("k_low_boom", p, -2.0)
		for t in _foes(src, p, r):
			var inf := info.duplicate()
			inf.amount = float(info.amount) * 0.8
			_hit(src, t, inf)
			_knock_from(t, p, 12.0)
			black_fire(t, src, float(info.amount) * 0.1, 5.0)
		var burn := info.duplicate()
		burn.amount = float(info.amount) * 0.06
		burn.proc = true
		for i in 7:
			var an := TAU * float(i) / 7.0
			var q := _ground(p + Vector3(cos(an), 0, sin(an)) * r * 0.6)
			Zone.create("fire", src, q, r * 0.32, 12.0, burn, {"ab": e.id})
			VFX.decal(q, "scorch", r * 0.5, 60.0, randf() * TAU)
		Zone.create("fire", src, p, r * 0.35, 12.0, burn, {"ab": e.id})
		_break_things(src, p, r, power))

# ============================================================== III · lightning
static func _palm(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	var p: Vector3 = a.global_position + aim * 1.2
	var c := _col(e)
	VFX.lightning(MagicFX.hand_pos(a), MagicFX.hand_pos(a) + aim * 1.6, c, 0.15, 0.06, 3)
	Audio.play_sfx("elec_crackle", p, -2.0)
	var hit_one = null
	for t in _foes(a, p, float(f.get("r", 2.4))):
		var to: Vector3 = t.global_position - a.global_position
		to.y = 0
		if to.length() > 0.5 and aim.angle_to(to.normalized()) > deg_to_rad(60.0):
			continue
		var inf := _info(a, e, f, power)
		inf.melee = true
		inf.hit_pos = t.chest()
		_hit(a, t, inf)
		t.apply_status("stun", float(f.get("stun", 0.8)))
		Audio.play_sfx("k_punch_medium", t.global_position, -3.0)
		hit_one = t
		break
	if hit_one != null and int(f.get("arc", 0)) > 0:
		Spells.chain_lightning(a, hit_one, power * 0.3, int(f.arc), true, hit_one.chest())

static func _claws(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	var n := int(f.get("n", 4))
	var c := _col(e)
	var t0 := 0.0
	for i in n:
		_later(a, t0, func():
			if not _ok(a) or not a.can_act():
				return
			if a.rig != null:
				a.rig.trigger("slash" if i % 2 == 0 else "slash2")
			var fwd: Vector3 = a.facing
			VFX.slash(a.chest(), fwd, float(f.get("r", 2.6)), 120.0, "slash", c)
			if f.get("black_marks", false):
				var mk := _node(_ground(a.global_position + fwd * 1.6))
				black_fire_vis(mk, 2.5, 0.5)
				_fade_free(mk, 2.6)
			VFX.lightning(a.chest() + fwd * 0.5, a.chest() + fwd * float(f.get("r", 2.6)), c, 0.1, 0.05, 2)
			for t in _foes(a, a.global_position + fwd * 1.2, float(f.get("r", 2.6))):
				var inf := _info(a, e, f, power)
				inf.melee = true
				inf.hit_pos = t.chest()
				_hit(a, t, inf)
				if f.get("black_marks", false):
					black_fire(t, a, float(power) * 0.08, 2.0)
				if i == n - 1:
					_knock_from(t, a.global_position, 8.0)
					Audio.play_sfx("k_punch_heavy2", t.global_position, -3.0))
		t0 += float(f.get("interval", 0.14)) * (1.0 - 0.12 * i)
	Audio.play_sfx("elec_crackle", a.global_position, -4.0)

## Illusion double: optional run-away (decoy) and discharge on its end.
static func _decoy(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	if Game.world == null:
		return
	var pos: Vector3 = a.global_position
	var arr := Spells.summon(a, "decoy_image", 1, pos, float(f.get("life", 4.0)))
	if arr.is_empty():
		return
	var d = arr[0]
	d.global_position = pos
	d.face_dir(a.facing)
	d.set_meta("ab", e.id)
	SpellVFX.fx("decoy", e, {"a": a, "d": d})
	if float(f.get("run", 0.0)) > 0.0:
		var side: Vector3 = aim.cross(Vector3.UP).normalized() * (1.0 if randf() < 0.5 else -1.0)
		d.dash_to(side, float(f.run), 0.9, "step")
	for t in Game.actors_near(pos, 14.0):
		if t == a or t.is_dead or t.get("brain") == null:
			continue
		if t.brain.get("target") == a:
			t.brain.target = d
		t.aggro.erase(a.actor_id)
		t.add_aggro(d, float(f.get("life", 4.0)))
	if float(f.get("burst", 0.0)) > 0.0:
		var did: int = d.get_instance_id()
		var dt := str(f.get("dtype", "dark"))
		var r := float(f.get("r", 3.0))
		var amt := power * float(f.burst) * 0.4
		var cb := func():
			var d2 = instance_from_id(did)
			if d2 == null or not is_instance_valid(d2):
				return
			if d2.has_meta("art_burst_done"):
				return
			d2.set_meta("art_burst_done", true)
			var p: Vector3 = d2.global_position
			if dt == "lightning":
				VFX.lightning(p + Vector3(0, 2, 0), p, Color(0.7, 0.8, 1.0), 0.2, 0.1, 4)
			else:
				VFX.explosion(p, r, _col(e))
			Audio.play_sfx("elec_crackle" if dt == "lightning" else "dark_cast", p, -2.0)
			for t in _foes(a if _ok(a) else null, p, r):
				Combat.deal(a if _ok(a) else null, t, {"amount": amt, "dtype": dt, "status": {"stun": 0.5} if dt == "lightning" else {"slow": 0.5}, "proc": true})
		d.died.connect(func(_x, _k): cb.call())
		_later(a, float(f.get("life", 4.0)) - 0.05, cb)
	AbilityExec._summons[a.actor_id] = AbilityExec.live_summons(a) + [d]

static func _carapace(a, e: Dictionary, f: Dictionary) -> void:
	a.apply_status("art_carapace", float(f.get("dur", 10.0)), {"mods": {"taken_pct": -float(f.get("reduce", 0.2))}, "shock": float(f.get("shock", 0.5)), "ab": e.id})
	SpellVFX.fx("shield", e, {"a": a, "t": a, "dur": float(f.get("dur", 10.0))})
	var nd := MagicFX.status_node(a, "shock", 1.0)
	if nd != null:
		_later(a, float(f.get("dur", 10.0)), func():
			if is_instance_valid(nd):
				MagicFX.end_status_node(nd, a))

static func _barrage(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	var n := int(f.get("n", 12))
	var c := _col(e)
	for i in n:
		_later(a, float(f.get("interval", 0.1)) * i, func():
			if not _ok(a):
				return
			var t = _target(a, a.facing, float(f.get("rng", 14.0)), float(f.get("cone", 60.0)) * 0.5)
			var from: Vector3 = MagicFX.hand_pos(a)
			if t == null:
				VFX.lightning(from, from + a.facing.rotated(Vector3.UP, randf_range(-0.4, 0.4)) * 8.0, c, 0.08, 0.04, 1)
				return
			VFX.lightning(from, t.chest(), c, 0.1, 0.05, 1)
			var inf := _info(a, e, f, power)
			inf.hit_pos = t.chest()
			_hit(a, t, inf)
			if not t.act.is_empty() and t.act.get("name", "") in ["spell", "skill", "charge"] and t.kind != "boss":
				t.act = {}          # every impulse interrupts a preparation
			Audio.play_sfx("elec_crackle", t.global_position, -10.0))

static func _skypierce(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	var t = _target(a, aim, float(f.get("rng", 20.0)), 40.0)
	var p: Vector3 = _ground(t.global_position if t != null else a.global_position + aim * 10.0)
	var r := float(f.get("r", 2.5))
	var c := _col(e)
	var delay := float(f.get("delay", 0.8))
	VFX.telegraph(p, r, delay, c)
	SpellVFX.fx("storm_cloud", e, {"pos": p + Vector3(0, 9, 0), "r": r * 2.0, "dur": delay + 0.4})
	_later(a, delay, func():
		var src = a if _ok(a) else null
		MagicFX.sky_strike(p, c, r)
		VFX.lightning(p + Vector3(0, 18, 0), p, Color(0.95, 0.95, 1.0), 0.35, 0.35, 5)
		Audio.play_sfx("thunder", p, 3.0)
		CombatFeel.punch(0.1, 0.35)
		for tt in _foes(src, p, r):
			var inf := _info(src, e, f, power) if src != null else {"amount": power, "dtype": "lightning"}
			inf.hit_pos = tt.chest()
			_hit(src, tt, inf)
			tt.apply_status("stun", 1.5)
		VFX.decal(p, "scorch", r * 1.4, 30.0, randf() * TAU))

# ============================================================== IV · water / wind / earth
## Construct: a segmented creature of energy that travels and hits.
class Construct:
	extends Node3D
	var src = null
	var e := {}
	var f := {}
	var power := 0.0
	var vel := Vector3.ZERO
	var dist := 0.0
	var max_dist := 24.0
	var segs: Array = []
	var hist: Array = []
	var hit_ids := {}
	var target = null
	var elem := "fire"
	var t := 0.0
	var dead := false
	var straight := false

	func _physics_process(delta: float) -> void:
		if dead:
			return
		t += delta
		if not straight and target != null and is_instance_valid(target) and not target.is_dead:
			var want: Vector3 = (target.chest() - global_position)
			want.y *= 0.4
			vel = vel.lerp(want.normalized() * vel.length(), clampf(2.2 * delta, 0.0, 1.0))
		var wig := Vector3(0, sin(t * 7.0) * 0.6, 0) if not straight else Vector3.ZERO
		var step := vel * delta
		var from := global_position
		var to := from + step + wig * delta * 2.0
		var sp := Combat.space()
		if sp:
			var r := sp.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, Actor.LAYER_WORLD | Actor.LAYER_DESTRUCT))
			if not r.is_empty():
				global_position = r.position
				_end()
				return
		var gh: float = Game.world.ground_height(to) if Game.world != null and Game.world.has_method("ground_height") else to.y - 1.0
		# a beast running along a line (or a construct with no target) follows the
		# ground down a slope too — it used to keep its starting height and fly over
		# the heads of the foes standing lower (0.16.1)
		if straight or target == null or not is_instance_valid(target) or target.is_dead:
			to.y = lerpf(to.y, gh + 1.2, clampf(6.0 * delta, 0.0, 1.0))
		to.y = maxf(to.y, gh + 0.9)
		global_position = to
		if step.length() > 0.01:
			look_at(global_position + step, Vector3.UP)
		dist += step.length()
		hist.push_front(global_position)
		while hist.size() > segs.size() * 3 + 2:
			hist.pop_back()
		for i in segs.size():
			var idx := mini(hist.size() - 1, (i + 1) * 3)
			(segs[i] as Node3D).global_position = hist[idx]
		var s = src if src != null and is_instance_valid(src) else null
		var r2 := float(f.get("r", 1.4))
		for a in Game.actors_near(global_position, r2 + 1.0):
			if a.is_dead or a == s or hit_ids.has(a.actor_id):
				continue
			if s != null and not Game.can_damage(s, a):
				continue
			if a.chest().distance_to(global_position) > r2 + a.radius():
				continue
			hit_ids[a.actor_id] = true
			var info: Dictionary = ArtsFX._info(s, e, f, power) if s != null else {"amount": power, "dtype": str(e.get("dtype", "fire"))}
			info.amount = float(info.amount) * 0.5
			info.hit_pos = a.chest()
			AbilityExec._hit(s, a, info)
			ArtsFX._knock_from(a, global_position - vel.normalized(), 9.0)
			match elem:
				"water":
					a.apply_status("wet", 8.0)
					a.apply_status("slow", 2.5, {"f": 0.5})
				"stone":
					if a.kind != "boss":
						a.apply_status("knockdown", 0.8)
				"fire":
					a.apply_status("burn", 4.0, {"dps": float(info.amount) * 0.15, "src": s})
				"steam":
					a.apply_status("burn", 3.0, {"dps": float(info.amount) * 0.1, "src": s})
					a.apply_status("slow", 2.0, {"f": 0.6})
		if dist >= max_dist:
			_end()

	func _end() -> void:
		if dead:
			return
		dead = true
		var s = src if src != null and is_instance_valid(src) else null
		var p := global_position
		var boom := float(f.get("boom", 3.5))
		var c: Color = ArtsFX._col(e)
		VFX.explosion(p, boom, c)
		Audio.play_sfx({"water": "drip", "stone": "rock_crumble", "beast": "beast_roar"}.get(elem, "explosion") as String, p, 0.0)
		var info: Dictionary = ArtsFX._info(s, e, f, power) if s != null else {"amount": power, "dtype": str(e.get("dtype", "fire"))}
		for a in AbilityExec.enemies_in(s, p, boom):
			AbilityExec._hit(s, a, info.duplicate())
			ArtsFX._knock_from(a, p, 11.0)
		if elem == "stone":
			VFX.decal(ArtsFX._ground(p), "crack", boom * 1.2, 30.0, randf() * TAU)
		for sg in segs:
			if is_instance_valid(sg):
				ArtsFX._fade_free(sg, 0.35)
		ArtsFX._fade_free(self, 0.35)

static func _construct(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	if Game.world == null:
		return
	var elem := str(f.get("elem", "fire"))
	var c := _col(e)
	var k := Construct.new()
	k.src = a
	k.e = e
	k.f = f
	k.power = power
	k.elem = elem
	k.straight = bool(f.get("straight", false))
	k.max_dist = float(f.get("rng", 24.0))
	k.target = _target(a, aim, k.max_dist, 45.0)
	var start: Vector3 = a.global_position + aim * 1.5 + Vector3(0, 1.4 if elem != "stone" else 0.2, 0)
	k.vel = aim * float(f.get("spd", 12.0))
	Game.world.fx_root.add_child(k)
	k.global_position = start
	var mat := _gmat(c, 0.85, 2.2) if elem != "stone" else MeshLib.mat(Color(0.45, 0.38, 0.3), 0.0, 0.95, 0.0)
	var scl := 2.2 if elem == "beast" else 1.0
	# head: jaw, horns / fins, eyes
	var head := Node3D.new()
	k.add_child(head)
	MeshLib.part(head, MeshLib.box(Vector3(0.7, 0.55, 1.1) * scl), mat, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, false)
	MeshLib.part(head, MeshLib.prism(Vector3(0.6, 0.25, 0.8) * scl), mat, Vector3(0, -0.35 * scl, 0.25 * scl), Vector3(90, 0, 0), Vector3.ONE, false)
	for s in [-1.0, 1.0]:
		MeshLib.part(head, MeshLib.prism(Vector3(0.12, 0.6, 0.12) * scl), mat, Vector3(0.25 * s * scl, 0.45 * scl, -0.3 * scl), Vector3(-35, 0, 15.0 * s), Vector3.ONE, false)
		MeshLib.part(head, MeshLib.sphere(0.07 * scl, 6, 4), _gmat(Color(1, 1, 0.8), 1.0, 4.0), Vector3(0.2 * s * scl, 0.12 * scl, 0.5 * scl), Vector3.ZERO, Vector3.ONE, false)
	var n := int(f.get("segs", 8))
	for i in n:
		var sg := Node3D.new()
		Game.world.fx_root.add_child(sg)
		sg.global_position = start
		var rr := (0.42 - 0.03 * i) * scl
		MeshLib.part(sg, MeshLib.sphere(maxf(0.12, rr), 8, 6), mat, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, false)
		if elem == "beast" and i < 4 and i % 2 == 1:
			for s2 in [-1.0, 1.0]:
				MeshLib.part(sg, MeshLib.capsule(0.12 * scl, 0.8 * scl), mat, Vector3(0.45 * s2 * scl, -0.4 * scl, 0), Vector3(0, 0, 20.0 * s2), Vector3.ONE, false)
		k.segs.append(sg)
	var mg = VFX.mgr()
	if mg != null:
		var o := {"n": 20, "life": 0.5, "mat": "add", "col": c, "size": 0.35 * scl, "v0": 0.2, "v1": 1.0, "grav": Vector3.ZERO, "expl": 0.0, "local": false}
		if elem == "water":
			o.grav = Vector3(0, -6, 0)
		if elem == "stone":
			o = {"n": 10, "life": 0.6, "mat": "chunk", "col": Color(0.45, 0.38, 0.3), "size": 0.18, "v0": 1.0, "v1": 3.0, "grav": Vector3(0, -12, 0), "expl": 0.0, "local": false}
		var em: CPUParticles3D = mg.make_emitter(o)
		if em != null:
			k.add_child(em)
			em.emitting = true
	stats.constructs += 1
	Audio.play_sfx({"water": "art_tide", "stone": "ground_crack", "beast": "beast_roar"}.get(elem, "fire_cast") as String, start, 0.0)

## Prisons: water sphere (channelled), earth ring of real pillars.
static func _prison(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	var t = _target(a, aim, float(f.get("rng", 10.0)), 45.0)
	if t == null:
		if a.is_player:
			Events.notify.emit("%s: нет подходящей цели" % e.name, Color(0.8, 0.8, 0.8))
		return
	var kind := str(f.get("kind", "water"))
	var dur := float(f.get("dur", 4.0))
	stats.prisons += 1
	if kind == "earth":
		var r := float(f.get("r", 1.8))
		var n := int(f.get("n", 8))
		var c: Vector3 = t.global_position
		for i in n:
			var an := TAU * float(i) / float(n)
			var p := _ground(c + Vector3(cos(an), 0, sin(an)) * r)
			var hp_mult := 0.6 if t.kind == "boss" else 1.0
			StoneStructure.spawn("stone_spike", p, Vector3(cos(an), 0, sin(an)), {"life": dur, "solid": true, "src": a, "hp": (90.0 + 4.0 * a.level) * hp_mult, "width": 1.0, "scale": 1.1, "height": 2.6})
		Audio.play_sfx("ground_crack", c, 0.0)
		VFX.ground_impact(c, r + 0.5)
		var info := _info(a, e, f, power)
		info.amount = float(info.amount) * 0.5
		_hit(a, t, info)
		t.add_aggro(a, 20.0)
		return
	# water: the target cannot move or cast while the caster holds the sphere
	var bubble := MeshInstance3D.new()
	bubble.mesh = MeshLib.sphere(1.3 * maxf(1.0, t._scale()), 16, 10)
	bubble.material_override = _gmat(Color(0.3, 0.6, 1.0), 0.4, 1.0)
	bubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	t.add_child(bubble)
	bubble.position = Vector3(0, 1.0, 0)
	var d := dur if t.kind != "boss" else dur * 0.35
	t.apply_status("root", d)
	t.apply_status("silenced", d)
	t.apply_status("wet", d + 6.0)
	if bool(f.get("channel", false)):
		a.apply_status("root", d)
		a.set_meta("art_channel", {"id": e.id, "hp": a.hp, "until": Time.get_ticks_msec() + int(d * 1000.0)})
	var tid: int = t.get_instance_id()
	var aid: int = a.get_instance_id()
	var acc := [0.0]
	for i in int(d / 0.25):
		_later(a, 0.25 * (i + 1), func():
			var tt = instance_from_id(tid)
			var aa = instance_from_id(aid)
			if tt == null or not is_instance_valid(tt) or tt.is_dead:
				return
			var broken: bool = aa == null or not is_instance_valid(aa) or aa.is_dead or (aa.has_meta("art_channel") and float(aa.hp) < float(aa.get_meta("art_channel").hp) - float(aa.max_hp) * 0.12)
			if broken and tt.statuses.has("root"):
				tt.statuses.erase("root")
				tt.statuses.erase("silenced")
				if aa != null and is_instance_valid(aa):
					aa.statuses.erase("root")
					aa.remove_meta("art_channel")
				if is_instance_valid(bubble):
					VFX.burst(bubble.global_position, Color(0.4, 0.7, 1.0), 16, 0.3)
					bubble.queue_free()
				return
			acc[0] += 0.25
			Combat.deal(aa, tt, {"amount": power * 0.05, "dtype": "ice", "proc": true, "src": aa}))
	_later(a, d, func():
		if is_instance_valid(bubble):
			VFX.burst(bubble.global_position, Color(0.4, 0.7, 1.0), 16, 0.3)
			bubble.queue_free()
		var aa = instance_from_id(aid)
		if aa != null and is_instance_valid(aa):
			aa.remove_meta("art_channel"))
	Audio.play_sfx("art_tide", t.global_position, -2.0)
	t.add_aggro(a, 20.0)

## A wide magical wave rolling forward (a moving wall of water).
static func _wave(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	var length := float(f.get("len", 14.0))
	var width := float(f.get("width", 9.0))
	var spd := float(f.get("spd", 11.0))
	var c := _col(e)
	if f.has("dtype") and str(f.dtype) == "ice":
		c = Color(0.35, 0.65, 1.0)
	var start: Vector3 = a.global_position + aim * 1.0
	var wall := _node(_ground(start))
	wall.look_at(wall.global_position + aim, Vector3.UP)
	var m := MeshInstance3D.new()
	m.mesh = MeshLib.box(Vector3(width, 2.2, 0.8))
	m.material_override = _gmat(c, 0.55, 1.2)
	m.position = Vector3(0, 1.1, 0)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wall.add_child(m)
	var crest := MeshInstance3D.new()
	crest.mesh = MeshLib.cyl(0.5, 0.5, width, 10)
	crest.material_override = _gmat(Color(0.9, 0.97, 1.0), 0.7, 1.6)
	crest.rotation_degrees = Vector3(0, 0, 90)
	crest.position = Vector3(0, 2.2, -0.3)
	wall.add_child(crest)
	var tw := wall.create_tween()
	tw.tween_property(wall, "global_position", _ground(start + aim * length), length / spd)
	tw.tween_property(wall, "scale", Vector3(1, 0.01, 1), 0.3)
	tw.tween_callback(wall.queue_free)
	Audio.play_sfx("art_tide", start, 0.0)
	var hit := {}
	var info := _info(a, e, f, power)
	var steps := int(ceil(length / (spd * 0.1)))
	var side: Vector3 = aim.cross(Vector3.UP).normalized()
	for i in steps + 1:
		_later(a, 0.1 * i, func():
			var src = a if _ok(a) else null
			var p := start + aim * minf(length, spd * 0.1 * i)
			for t in _foes(src, p, width * 0.5 + 1.0):
				if hit.has(t.actor_id):
					continue
				var rel: Vector3 = t.global_position - p
				if absf(rel.dot(aim)) > 1.4 or absf(rel.dot(side)) > width * 0.5:
					continue
				hit[t.actor_id] = true
				_hit(src, t, info)
				if t.kind != "boss" and not t._no_knock():
					t.knockback = aim * float(f.get("knock", 12.0)) / maxf(1.0, t._scale())
				t.apply_status("wet", 8.0))

## Storm leap / giant wings: a real jump (vertical velocity + a dash).
static func _leap(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	var dist := float(f.get("dist", 9.0))
	var up := float(f.get("up", 9.0))
	if a.is_on_floor() or true:
		a.velocity.y = up
	var dur := clampf(dist / 12.0, 0.4, 1.1)
	a.dash_to(aim, dist, dur, "hop")
	if float(f.get("invuln", 0.0)) > 0.0:
		a.apply_status("invuln", float(f.invuln))
	var c := _col(e)
	_emit(a.global_position, {"n": 20, "life": 0.6, "mat": "streak", "col": c, "size": 0.35, "shape": "ring", "rad": 0.8, "v0": 4.0, "v1": 8.0, "dir": Vector3.UP, "spread": 25.0, "grav": Vector3.ZERO})
	Audio.play_sfx("wing_flap" if f.get("wings", false) else "dash_whoosh", a.global_position, -2.0)
	if f.get("wings", false) and a.rig != null:
		_wings(a, c, dur + 0.6)
	var aid: int = a.get_instance_id()
	var landed := [false]
	for i in 30:
		_later(a, dur * 0.5 + 0.08 * i, func():
			var aa = instance_from_id(aid)
			if aa == null or not is_instance_valid(aa) or aa.is_dead or landed[0]:
				return
			if aa.is_on_floor() or i == 29:
				landed[0] = true
				var p: Vector3 = aa.global_position
				VFX.shock(p, float(f.get("land_r", 2.5)), c, 0.35)
				VFX.ground_impact(p, float(f.get("land_r", 2.5)))
				for t in _foes(aa, p, float(f.get("land_r", 2.5))):
					var inf := _info(aa, e, f, power)
					_hit(aa, t, inf)
					_knock_from(t, p, 8.0))

static func _lava_slow(a, e: Dictionary, f: Dictionary, aim: Vector3) -> void:
	var length := float(f.get("len", 12.0))
	var dur := float(f.get("dur", 6.0))
	var start: Vector3 = a.global_position
	for i in int(dur / 0.5):
		_later(a, 0.5 * i, func():
			for t in Game.actors_near(start + aim * length * 0.5, length * 0.5 + 1.5):
				if t.is_dead or not _ok(a) or not Game.can_damage(a, t):
					continue
				var cp := Geometry3D.get_closest_point_to_segment(t.global_position, start, start + aim * length)
				if cp.distance_to(t.global_position) < 1.8:
					t.apply_status("slow", 0.8, {"f": 0.45}))
	for j in 4:
		VFX.decal(_ground(start + aim * (2.0 + length * 0.25 * j)), "scorch", 2.4, dur + 8.0, randf() * TAU)

# ============================================================== V · illusions and vision
static func _foresight(a, e: Dictionary, f: Dictionary) -> void:
	a.apply_status("art_foresight", float(f.get("dur", 8.0)), {"ab": e.id})
	tex_flash(a.chest() + Vector3(0, 0.5, 0), "spotlight_4", 1.6, Color(1.0, 0.3, 0.35), 0.5)
	if a.rig != null:
		var head = a.rig.j.get("head") if a.rig.get("j") != null else null
		if head != null:
			for s in [-1.0, 1.0]:
				var eye := MeshLib.part(head, MeshLib.sphere(0.025, 6, 4), _gmat(Color(1.0, 0.25, 0.3), 1.0, 5.0), Vector3(0.045 * s, 0.13, 0.13), Vector3.ZERO, Vector3.ONE, false)
				_later(a, float(f.get("dur", 8.0)), func():
					if is_instance_valid(eye):
						eye.queue_free())
	Audio.play_sfx("art_mirror", a.global_position, -6.0)

## Called when any actor begins a dangerous wind-up (Actor.start_action).
static func on_enemy_windup(enemy, act_name: String) -> void:
	var pl = Game.player
	if pl == null or not is_instance_valid(pl) or enemy == pl or not (pl.statuses.has("art_foresight") or pl.statuses.has("eye_mirror") or pl.statuses.has("eye_shatter") or pl.statuses.has("eye_ring")):
		return
	if enemy.global_position.distance_to(pl.global_position) > 18.0 or not Game.is_enemy(enemy, pl):
		return
	VFX.telegraph(enemy.global_position + enemy.facing * 1.5, 2.2, 0.45, Color(1.0, 0.25, 0.3))
	VFX.text(enemy.chest() + Vector3(0, 0.9, 0), "!", Color(1.0, 0.3, 0.3), 1.6)

static func _expose(a, e: Dictionary, f: Dictionary, aim: Vector3) -> void:
	var t = _target(a, aim, float(f.get("rng", 18.0)), 50.0)
	if t == null:
		return
	var weakest := "slash"
	var wv := 99.0
	for dt in ["slash", "pierce", "blunt", "fire", "ice", "lightning", "dark", "light", "energy"]:
		var rv := float(t.resist.get(dt, 0.0))
		if rv < wv:
			wv = rv
			weakest = dt
	t.apply_status("art_exposed", float(f.get("dur", 10.0)), {"vuln": {weakest: float(f.get("vuln", 0.3))}})
	VFX.text(t.chest() + Vector3(0, 1.0, 0), "Слабость: %s" % str(RivalLines.DTYPE_WORDS.get(weakest, weakest)).trim_suffix("м").trim_suffix("ю"), Color(1.0, 0.4, 0.4))
	SpellVFX.fx("mark", e, {"pos": t.global_position, "dur": float(f.get("dur", 10.0))})
	a.set_meta("art_exposed_dtype", weakest)

## «Лабиринт теней»: false landmarks — confusion inside the area.
class Maze:
	extends Node3D
	var src = null
	var r := 6.0
	var life := 7.0
	var acc := 0.0

	func _process(delta: float) -> void:
		life -= delta
		if life <= 0.0:
			queue_free()
			return
		acc += delta
		if acc < 0.5:
			return
		acc = 0.0
		var s = src if src != null and is_instance_valid(src) else null
		for t in Game.actors_near(global_position, r):
			if t.is_dead or t == s or (s != null and not Game.can_damage(s, t)):
				continue
			if t.kind == "boss":
				t.apply_status("slow", 0.8, {"f": 0.6})
				continue
			var an := randf() * TAU
			t.apply_status("art_confused", 0.9, {"dx": cos(an), "dz": sin(an)})
			if t.get("brain") != null and t.brain.get("target") == s:
				t.brain.target = null
			if s != null:
				t.aggro.erase(s.actor_id)

static func _maze(a, e: Dictionary, f: Dictionary, aim: Vector3) -> void:
	var p := _ground(AbilityExec._center(a, f, aim))
	var m := Maze.new()
	m.src = a
	m.r = float(f.get("r", 6.0))
	m.life = float(f.get("dur", 7.0))
	if Game.world == null:
		return
	Game.world.fx_root.add_child(m)
	m.global_position = p
	for i in 7:
		var an := TAU * float(i) / 7.0
		var sh := MeshInstance3D.new()
		sh.mesh = MeshLib.capsule(0.3, 1.8)
		sh.material_override = _gmat(Color(0.12, 0.05, 0.15), 0.55, 0.6)
		sh.position = Vector3(cos(an), 0, sin(an)) * m.r * randf_range(0.3, 0.9) + Vector3(0, 0.9, 0)
		m.add_child(sh)
	MagicFX.ground_rune(Vector3.ZERO, "sigil", _col(e), m.r, m.life, 0.5, 0.8, m)
	Audio.play_sfx("art_mirror", p, -2.0)

## «Отражённая техника»: only simple spells (tier ≤ II) that were cast
## against this character at least twice — never any ability at all.
static func note_seen(victim, info: Dictionary) -> void:
	var ab := str(info.get("ab", ""))
	if ab == "" or victim == null or not is_instance_valid(victim) or victim.get("data") == null or victim.data == null:
		return
	var sp := DBAbilities.get_ab(ab)
	if sp.is_empty() or str(sp.get("kind", "")) != "spell" or int(sp.get("tier", 9)) > REFLECTABLE_TIER:
		return
	var m: Dictionary = seen.get(victim.actor_id, {})
	m[ab] = int(m.get(ab, 0)) + 1
	m["_last"] = ab
	seen[victim.actor_id] = m

static func reflect_choice(a) -> String:
	var m: Dictionary = seen.get(a.actor_id, {})
	var last := str(m.get("_last", ""))
	if last != "" and int(m.get(last, 0)) >= 2:
		return last
	for k in m:
		if str(k) != "_last" and int(m[k]) >= 2:
			return str(k)
	return ""

static func _reflect(a, e: Dictionary, f: Dictionary, aim: Vector3) -> void:
	var id := reflect_choice(a)
	if id == "":
		if a.is_player:
			Events.notify.emit("Отражать нечего: нужно дважды увидеть простое заклинание против себя", Color(0.85, 0.75, 0.9))
		a.mana = minf(a.max_mana, a.mana + float(e.mana) * 0.5)
		return
	var sp := DBAbilities.get_ab(id)
	stats.reflected += 1
	tex_flash(MagicFX.hand_pos(a), "spotlight_6", 1.8, _col(e), 0.4)
	VFX.text(a.chest() + Vector3(0, 1.0, 0), "Отражение: %s" % str(sp.name), _col(e))
	var pw := AbilityExec.spell_power(a, sp) * float(f.get("pow", 0.8))
	AbilityExec._run(a, sp, aim, pw, true)

static func _mirrors(a, e: Dictionary, f: Dictionary) -> void:
	var n := int(f.get("n", 4))
	var pos: Vector3 = a.global_position
	var arr := Spells.summon(a, "decoy_image", n, pos, float(f.get("life", 6.0)))
	var foes := _foes(a, pos, 16.0)
	for i in arr.size():
		var d = arr[i]
		var an := TAU * float(i) / float(maxi(1, arr.size()))
		d.global_position = _ground(pos + Vector3(cos(an), 0, sin(an)) * 2.4)
		d.set_meta("ab", e.id)
		SpellVFX.fx("decoy", e, {"a": a, "d": d})
		if i < foes.size():
			var t = foes[i]
			if t.get("brain") != null and t.brain.get("target") == a:
				t.brain.target = d
			t.aggro.erase(a.actor_id)
			t.add_aggro(d, 8.0)
		AbilityExec._summons[a.actor_id] = AbilityExec.live_summons(a) + [d]
	Audio.play_sfx("art_mirror", pos, -2.0)

static func _misdirect(a, e: Dictionary, f: Dictionary) -> void:
	var r := float(f.get("r", 7.0))
	MagicFX.ground_rune(a.global_position, "sigil", _col(e), r, 0.8, 2.0, 0.9)
	for t in _foes(a, a.global_position, r):
		t.apply_status("art_misdirect", float(f.get("dur", 8.0)), {"miss": float(f.get("miss", 0.45))})
		VFX.text(t.chest() + Vector3(0, 0.8, 0), "?", Color(0.9, 0.5, 0.6), 1.3)

static func _overview(a, e: Dictionary, f: Dictionary) -> void:
	var r := float(f.get("r", 45.0))
	var n := 0
	for t in Game.actors_near(a.global_position, r):
		if t != a and not t.is_dead and Game.is_enemy(a, t):
			t.apply_status("revealed", float(f.get("dur", 10.0)))
			SpellVFX.fx("mark", e, {"pos": t.global_position, "dur": float(f.get("dur", 10.0))})
			n += 1
	if a.is_player:
		Events.notify.emit("%s: врагов замечено %d" % [e.name, n], _col(e))

## «Бесконечное зеркало»: a dome of mirrors; the caster holds it.
static func _mirror_arena(a, e: Dictionary, f: Dictionary) -> void:
	var r := float(f.get("r", 10.0))
	var dur := float(f.get("dur", 6.0))
	var p: Vector3 = a.global_position
	var dome := _node(p)
	var dm := MeshInstance3D.new()
	dm.mesh = MeshLib.sphere(r, 20, 12)
	dm.material_override = _gmat(Color(0.85, 0.75, 0.95), 0.12, 0.8)
	dm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dome.add_child(dm)
	for i in 14:
		var sh := MeshInstance3D.new()
		sh.mesh = MeshLib.quad(Vector2(1.2, 2.0))
		sh.material_override = _gmat(Color(0.95, 0.9, 1.0), 0.5, 1.4)
		var an := TAU * float(i) / 14.0
		sh.position = Vector3(cos(an) * r * 0.9, 1.4 + 0.6 * sin(i), sin(an) * r * 0.9)
		sh.rotation = Vector3(0, -an + PI * 0.5, 0)
		dome.add_child(sh)
	_fade_free(dome, dur)
	a.apply_status("root", dur)
	a.apply_status("art_holding", dur, {"mods": {"dmg_pct": -0.9}})
	Audio.play_sfx("art_mirror", p, 2.0)
	for t in _foes(a, p, r):
		if t.kind == "boss":
			t.apply_status("art_exposed", dur, {"vuln": {"slash": 0.25, "pierce": 0.25, "blunt": 0.25, "fire": 0.25, "ice": 0.25, "lightning": 0.25, "energy": 0.25, "dark": 0.25}})
			t.apply_status("slow", dur, {"f": 0.6})
		else:
			t.apply_status("stasis", dur)
			t.apply_status("art_exposed", dur, {"vuln": {"slash": 0.25, "pierce": 0.25, "blunt": 0.25}})

# ============================================================== VI · clones, pacts, seals
## Clones are real bodies: the caster's look and weapon, a fraction of the
## power, little health (a strong hit dispels them).
static func _clone(a, e: Dictionary, f: Dictionary, aim: Vector3) -> void:
	if Game.world == null:
		return
	var n := int(f.get("n", 1))
	var mode := str(f.get("mode", "fight"))
	var life := float(f.get("life", 15.0))
	for old in AbilityExec.live_summons(a):
		if old.get_meta("ab", "") == e.id:
			AbilityExec.despawn(old)
	for i in n:
		var side: Vector3 = aim.cross(Vector3.UP).normalized() * (1.6 if i % 2 == 0 else -1.6) * (1 + i / 2)
		var p := _ground(a.global_position + side + aim * (0.5 if mode == "fight" else -0.2))
		var arr := Spells.summon(a, "shadow_clone", 1, p, life)
		if arr.is_empty():
			continue
		var c = arr[0]
		c.global_position = p
		c.set_meta("ab", e.id)
		c.set_meta("art_clone", mode)
		c.set_meta("clone_hits", int(f.get("hits", 1)))
		if a.rig is HumanoidRig and c.rig != null:
			var lk: Dictionary = (a.rig as HumanoidRig).look.duplicate(true)
			c.rig.queue_free()
			var nr := HumanoidRig.new()
			nr.setup(lk)
			c.set_rig(nr)
		if a.data != null and c.data != null:
			var w: Dictionary = a.data.inv.equipped("main")
			if not w.is_empty():
				var cw := ItemDB.create(str(w.base), int(w.get("rarity", 0)), a.level, null, false)
				c.data.inv.add(cw)
				c.data.inv.equip_item(cw)
			c.data.level = a.level
			c.refresh_gear()
		c.max_hp = maxf(30.0, (a.max_hp if mode != "guard" else a.max_hp * 0.6) * 0.25)
		c.hp = c.max_hp
		c.base_dmg = float(a.get("base_dmg")) * float(f.get("pow", 0.4)) if a.get("base_dmg") != null else 10.0
		c.apply_status("clone_power", life, {"mods": {"dmg_pct": float(f.get("pow", 0.4)) - 1.0}})
		if c.rig != null:
			_tint_shadow(c.rig, _col(e))
		VFX.burst(c.chest(), _col(e), 14, 0.3)
		AbilityExec._summons[a.actor_id] = AbilityExec.live_summons(a) + [c]
		stats.clones += 1
		if mode == "guard":
			a.set_meta("art_guard_clone", c.get_instance_id())
	Audio.play_sfx("art_seal", a.global_position, -2.0)

static func _tint_shadow(rig: Node3D, c: Color) -> void:
	var m := _gmat(c.darkened(0.4), 0.6, 0.9)
	for mi in rig.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = m

## Pacts: allied beasts learnt by defeating them (pact_<id> knowledge).
static func pacts_of(a) -> Array:
	var out: Array = []
	if a.get("data") == null or a.data == null:
		return ["wolf"]
	for k in a.data.knowledge:
		if str(k).begins_with("pact_"):
			var id := str(k).trim_prefix("pact_")
			if DBActors.eget(id, {}).size() > 0:
				out.append(id)
	if out.is_empty():
		out.append("wolf")
	return out

static func _pact(a, e: Dictionary, f: Dictionary, aim: Vector3) -> void:
	if Game.world == null:
		return
	var pacts := pacts_of(a)
	var p := _ground(a.global_position + aim * 2.5)
	var great := bool(f.get("great", false))
	var cathedral := bool(f.get("cathedral", false))
	var ids: Array = []
	if cathedral:
		for i in mini(3, pacts.size() + 1):
			ids.append(pacts[i % pacts.size()])
	else:
		ids.append(pacts[randi() % pacts.size()] if not great else pacts[pacts.size() - 1])
	MagicFX.summon_circle(p, 2.8 if cathedral else 1.8, _col(e))
	var all: Array = []
	for id in ids:
		if AbilityExec.world_summons() >= AbilityExec.MAX_SUMMONS_WORLD:
			break
		var arr := Spells.summon(a, str(id), 1, p, float(f.get("life", 25.0)))
		all += arr
	if great or cathedral:
		if AbilityExec.world_summons() < AbilityExec.MAX_SUMMONS_WORLD:
			var big := Spells.summon(a, str(pacts[pacts.size() - 1]) if great else "stone_golem", 1, p + aim * 1.5, float(f.get("life", 20.0)))
			for b in big:
				b.scale = Vector3.ONE * 1.8
				b.max_hp *= 3.0
				b.hp = b.max_hp
				b.base_dmg *= 2.0
				b.set_meta("great_beast", true)
			all += big
	for m in all:
		m.set_meta("ab", e.id)
		AbilityExec._summons[a.actor_id] = AbilityExec.live_summons(a) + [m]
		stats.pacts += 1
	Audio.play_sfx("beast_roar", p, -2.0)

static func on_beast_slain(killer, victim) -> void:
	if killer == null or not is_instance_valid(killer) or killer.get("data") == null or killer.data == null:
		return
	if not "lt_beast_pact" in killer.data.techniques or victim.get("def_id") == null:
		return
	var id := str(victim.def_id)
	var d := DBActors.eget(id, {})
	if d.is_empty() or str(d.get("rig", "")) in ["humanoid", "wraith"] or d.get("team", "") == "summon" or d.get("boss", false):
		return
	if not killer.data.knowledge.has("pact_" + id) and randf() < 0.35:
		killer.data.knowledge["pact_" + id] = true
		if killer.get("is_player") == true:
			Events.notify.emit("Звериный договор: «%s»" % str(d.get("name", id)), Color(0.75, 0.6, 1.0))

static func _seal_glyph(t, c: Color, dur: float) -> void:
	var nd := Node3D.new()
	t.add_child(nd)
	nd.position = Vector3(0, 1.0, 0)
	for i in 3:
		var ring := MeshInstance3D.new()
		ring.mesh = MeshLib.torus(0.55 + 0.1 * i, 0.62 + 0.1 * i)
		ring.material_override = _gmat(c, 0.8, 2.2)
		ring.rotation_degrees = Vector3(90 + 25 * i, 40 * i, 0)
		nd.add_child(ring)
	var sp := Spinner.new()
	sp.rate = Vector3(0, 4.0, 0)
	nd.add_child(sp)
	t.get_tree().create_timer(dur, false).timeout.connect(func():
		if is_instance_valid(nd):
			nd.queue_free())

static func _bind(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	var t = _target(a, aim, float(f.get("rng", 12.0)), 45.0)
	if t == null:
		return
	var d := float(f.get("dur", 3.0)) if t.kind != "boss" else 1.0
	t.apply_status("root", d)
	_seal_glyph(t, _col(e), d)
	var info := _info(a, e, f, power)
	info.amount = float(info.amount) * 0.3
	_hit(a, t, info)
	for i in 4:
		var an := TAU * float(i) / 4.0
		VFX.beam(t.chest(), _ground(t.global_position + Vector3(cos(an), 0, sin(an)) * 2.0), _col(e), d, 0.05)
	Audio.play_sfx("curse_bind", t.global_position, -2.0)
	Audio.play_sfx("k_bell", t.global_position, -6.0)

static func _suppress(a, e: Dictionary, f: Dictionary, aim: Vector3) -> void:
	var t = _target(a, aim, float(f.get("rng", 14.0)), 45.0)
	if t == null:
		return
	t.apply_status("art_suppressed", float(f.get("dur", 8.0)), {"ab": e.id})
	if not t.act.is_empty() and str(t.act.get("name", "")) == "spell" and int(DBAbilities.get_ab(str(t.act.get("data", {}).get("ab", ""))).get("tier", 0)) >= 3:
		t.act = {}
	_seal_glyph(t, _col(e), float(f.get("dur", 8.0)))
	VFX.text(t.chest() + Vector3(0, 0.8, 0), "Подавление", _col(e))
	Audio.play_sfx("curse_bind", t.global_position, -4.0)
	t.add_aggro(a, 15.0)

static func _recall(a, e: Dictionary, f: Dictionary) -> void:
	var mine := AbilityExec.live_summons(a)
	if mine.is_empty():
		if a.is_player:
			Events.notify.emit("Некого отзывать", Color(0.8, 0.8, 0.8))
		a.mana = minf(a.max_mana, a.mana + float(e.mana) * 0.5)
		return
	var i := 0
	stats.recalled += mine.size()
	for m in mine:
		var an := TAU * float(i) / float(mine.size())
		var dest := _ground(a.global_position + Vector3(cos(an), 0, sin(an)) * 1.8)
		MagicFX.summon_puff(m.chest(), _col(e))
		m.global_position = dest
		if m.has_method("reset_physics_interpolation"):
			m.reset_physics_interpolation()
		MagicFX.summon_puff(m.chest(), _col(e))
		m.heal(m.max_hp * float(f.get("heal", 0.25)))
		i += 1

## «Великая рунная цепь»: chained foes share the damage one of them takes.
static func _chains(a, e: Dictionary, f: Dictionary, power: float) -> void:
	var r := float(f.get("r", 8.0))
	var foes := _foes(a, a.global_position, r)
	foes = foes.slice(0, int(f.get("max", 4)))
	if foes.is_empty():
		return
	var anchor := _ground(a.global_position + a.facing * 2.0)
	var gid := Time.get_ticks_msec()
	var dur := float(f.get("dur", 6.0))
	for t in foes:
		t.apply_status("root", float(f.get("root", 2.5)) if t.kind != "boss" else 0.8)
		t.apply_status("slow", dur, {"f": 0.6})
		t.apply_status("art_chained", dur, {"gid": gid, "share": 0.25})
		VFX.beam(anchor + Vector3(0, 0.5, 0), t.chest(), _col(e), dur, 0.06)
		var info := _info(a, e, f, power)
		info.amount = float(info.amount) * 0.4
		_hit(a, t, info)
	MagicFX.ground_rune(anchor, "sigil", _col(e), 1.6, dur, 1.0, 1.0)
	Audio.play_sfx("curse_bind", anchor, 0.0)

# ============================================================== VII · avatars
static func _limb(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	var kind := str(f.get("kind", "hand"))
	var c := _col(e)
	var r := float(f.get("r", 3.0))
	var t = _target(a, aim, float(f.get("rng", 9.0)), 45.0)
	var p := _ground(t.global_position if t != null else a.global_position + aim * float(f.get("rng", 9.0)) * 0.6)
	var root := _node(a.global_position + Vector3(0, 0, 0))
	root.look_at(root.global_position + aim, Vector3.UP)
	var arm := Node3D.new()
	root.add_child(arm)
	arm.position = Vector3(0.8, 3.2, 0)
	var scl := {"hand": 1.0, "fist": 1.6, "blade": 1.4}.get(kind, 1.0) as float
	var m := _gmat(c, 0.6, 2.0)
	MeshLib.part(arm, MeshLib.capsule(0.35 * scl, 2.6 * scl), m, Vector3(0, 0, -1.3 * scl), Vector3(90, 0, 0), Vector3.ONE, false)
	if kind == "blade":
		MeshLib.part(arm, MeshLib.box(Vector3(0.12, 0.5, 6.0)), _gmat(c.lightened(0.4), 0.8, 3.0), Vector3(0, 0, -5.4), Vector3.ZERO, Vector3.ONE, false)
	else:
		MeshLib.part(arm, MeshLib.box(Vector3(0.9, 0.5, 0.9) * scl), m, Vector3(0, 0, -2.9 * scl), Vector3.ZERO, Vector3.ONE, false)
	arm.rotation_degrees = Vector3(-70, 0, 0) if kind != "blade" else Vector3(0, 80, 0)
	var tw := arm.create_tween()
	if kind == "blade":
		tw.tween_property(arm, "rotation_degrees", Vector3(0, -float(f.get("ang", 140.0)) * 0.5, 0), 0.35).set_trans(Tween.TRANS_BACK)
	else:
		tw.tween_property(arm, "rotation_degrees", Vector3(35, 0, 0), 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	_fade_free(root, 1.0)
	Audio.play_sfx("art_avatar", a.global_position, -2.0)
	var info := _info(a, e, f, power)
	_later(a, 0.4, func():
		var src = a if _ok(a) else null
		if kind == "blade":
			var fwd := aim
			VFX.slash(a.global_position + Vector3(0, 1.4, 0), fwd, r, float(f.get("ang", 140.0)), "slash", c)
			for tt in _foes(src, a.global_position, r):
				var to: Vector3 = tt.global_position - a.global_position
				to.y = 0
				if to.length() > 0.5 and fwd.angle_to(to.normalized()) > deg_to_rad(float(f.get("ang", 140.0)) * 0.5):
					continue
				_hit(src, tt, info)
				_knock_from(tt, a.global_position, 7.0)
		else:
			VFX.shock(p, r, c, 0.4)
			VFX.ground_impact(p, r)
			tex_flash(p + Vector3(0, 0.8, 0), "effect_3", r * 1.8, c, 0.45)
			VFX.decal(p, "crack", r, 25.0, randf() * TAU)
			CombatFeel.punch(0.08, 0.3)
			Audio.play_sfx("impact_heavy", p, 0.0)
			Audio.play_sfx("k_crunch" if kind == "fist" else "k_stone_heavy", p, -2.0)
			for tt in _foes(src, p, r):
				_hit(src, tt, info)
				_knock_from(tt, p, 10.0)
				if kind == "fist":
					tt.apply_status("stun", 1.0)
					if tt.kind != "boss" and tt.is_on_floor():
						tt.velocity.y = 6.0
				elif tt.kind != "boss":
					tt.apply_status("knockdown", 0.8))

## A destructible energy giant around the caster. stage: ribs / upper /
## shield / half / full / emperor. It absorbs part of the damage into its
## own pool, drains mana every second, lasts a limited time, and breaks.
class Avatar:
	extends Node3D
	var owner_a = null
	var e := {}
	var f := {}
	var power := 0.0
	var stage := "ribs"
	var pool := 100.0
	var max_pool := 100.0
	var absorb := 0.5
	var drain := 5.0
	var life := 10.0
	var strike := 0.0
	var echo := 0.0
	var front := false
	var acc := 0.0
	var strike_cd := 0.0
	var sentence_cd := 5.0
	var arm_l: Node3D
	var arm_r: Node3D
	var body: Node3D
	var swing := 0.0
	var broken := false
	var mat: StandardMaterial3D

	func _process(delta: float) -> void:
		if owner_a == null or not is_instance_valid(owner_a) or owner_a.is_dead:
			queue_free()
			return
		global_position = owner_a.global_position
		rotation.y = atan2(owner_a.facing.x, owner_a.facing.z)
		life -= delta
		acc += delta
		strike_cd -= delta
		sentence_cd -= delta
		swing = maxf(0.0, swing - delta * 2.5)
		if body != null:
			body.position.y = sin(Time.get_ticks_msec() * 0.002) * 0.08
		if arm_r != null:
			arm_r.rotation.x = -1.6 * swing
		if arm_l != null:
			arm_l.rotation.x = -0.4 * sin(Time.get_ticks_msec() * 0.0015) - 1.0 * swing
		if acc >= 1.0:
			acc = 0.0
			if owner_a.mana < drain:
				ArtsFX.end_avatar(owner_a, "мана иссякла")
				return
			owner_a.mana -= drain
			ManaSys.on_spent(owner_a, drain, 4)
		if life <= 0.0:
			ArtsFX.end_avatar(owner_a, "")
			return
		if strike > 0.0 and strike_cd <= 0.0:
			var foes: Array = AbilityExec.enemies_in(owner_a, owner_a.global_position + owner_a.facing * 2.0, 3.0 + (2.0 if stage == "emperor" else 0.0))
			if not foes.is_empty():
				strike_cd = 1.4
				_strike(foes[0], strike)
		if stage == "emperor" and float(f.get("sentence", 0.0)) > 0.0 and sentence_cd <= 0.0:
			sentence_cd = 5.0
			_sentence()

	func _strike(t, mult: float) -> void:
		swing = 1.0
		var info: Dictionary = ArtsFX._info(owner_a, e, f, power)
		info.amount = float(info.amount) * mult * 0.5
		info.hit_pos = t.chest()
		AbilityExec._hit(owner_a, t, info)
		ArtsFX._knock_from(t, owner_a.global_position, 6.0)
		VFX.slash(owner_a.chest() + Vector3(0, 1.0, 0), owner_a.facing, 4.0, 120.0, "slash", ArtsFX._col(e))
		Audio.play_sfx("swing_heavy", t.global_position, -4.0)
		Audio.play_sfx("k_metal_heavy", t.global_position, -6.0)

	func echo_strike(t) -> void:
		if strike_cd > 0.6 or t == null or not is_instance_valid(t) or t.is_dead:
			return
		strike_cd = 0.9
		_strike(t, echo)

	func _sentence() -> void:
		var p: Vector3 = owner_a.global_position + owner_a.facing * 5.0
		VFX.telegraph(p, 8.0, 0.6, ArtsFX._col(e))
		swing = 1.0
		var aid: int = owner_a.get_instance_id()
		get_tree().create_timer(0.6, false).timeout.connect(func():
			var aa = instance_from_id(aid)
			if aa == null or not is_instance_valid(aa) or aa.is_dead:
				return
			VFX.shock(p, 8.0, ArtsFX._col(e), 0.5)
			CombatFeel.punch(0.1, 0.4)
			Audio.play_sfx("ultimate_boom", p, 0.0)
			var info: Dictionary = ArtsFX._info(aa, e, f, power)
			info.amount = float(info.amount) * float(f.get("sentence", 2.0)) * 0.5
			for t in AbilityExec.enemies_in(aa, p, 8.0):
				AbilityExec._hit(aa, t, info.duplicate())
				ArtsFX._knock_from(t, p, 10.0))

	## Damage to the owner: the avatar takes its share into the pool.
	func take(amount: float, from_dir: Vector3) -> float:
		if broken:
			return amount
		var share := absorb
		if front:
			share = 1.0 if from_dir.length() < 0.1 or owner_a.facing.dot(from_dir) > 0.2 else 0.0
		var into := minf(pool, amount * share)
		pool -= into
		if front and into > 0.0:
			Audio.play_sfx("k_plate_heavy", owner_a.global_position, -4.0)
		if mat != null:
			mat.albedo_color.a = clampf(0.15 + 0.45 * pool / maxf(1.0, max_pool), 0.1, 0.6)
		if pool <= 0.0:
			ArtsFX.end_avatar(owner_a, "аватар разрушен")
		return amount - into

static func avatar_of(a):
	if a == null or not is_instance_valid(a) or not a.has_meta("art_avatar"):
		return null
	var av = instance_from_id(int(a.get_meta("art_avatar")))
	if av == null or not is_instance_valid(av):
		a.remove_meta("art_avatar")
		return null
	return av

static func end_avatar(a, why: String) -> void:
	var av = avatar_of(a)
	if av == null:
		return
	av.broken = true
	a.remove_meta("art_avatar")
	if why == "аватар разрушен":
		stats.avatar_broken += 1
		VFX.burst(a.chest() + Vector3(0, 1.5, 0), _col(av.e), 30, 0.5)
		tex_flash(a.chest() + Vector3(0, 1.2, 0), "spotlight_3", 4.0, _col(av.e), 0.5)
		Audio.play_sfx("k_glass_break", a.global_position, 0.0)
		if a.kind != "boss":
			a.apply_status("stun", 0.6)          # the shattering staggers its owner
	if why != "" and a.is_player:
		Events.notify.emit("%s: %s" % [str(av.e.get("name", "Аватар")), why], Color(0.75, 0.7, 1.0))
	_fade_free(av, 0.4)

static func _avatar(a, e: Dictionary, f: Dictionary, power: float) -> void:
	end_avatar(a, "")
	var av := Avatar.new()
	av.owner_a = a
	av.e = e
	av.f = f
	av.power = power
	av.stage = str(f.get("stage", "ribs"))
	av.max_pool = float(f.get("pool", 140.0)) + 6.0 * float(a.level)
	av.pool = av.max_pool
	av.absorb = float(f.get("absorb", 0.5))
	av.drain = float(f.get("drain", 5.0))
	av.life = float(f.get("dur", 10.0))
	av.strike = float(f.get("strike", 0.0))
	av.echo = float(f.get("echo", 0.0))
	av.front = bool(f.get("front", false))
	if Game.world == null:
		return
	Game.world.fx_root.add_child(av)
	av.global_position = a.global_position
	_build_avatar(av, _col(e))
	a.set_meta("art_avatar", av.get_instance_id())
	stats.avatars += 1
	VFX.shock(a.global_position, 3.0, _col(e), 0.5)
	Audio.play_sfx("art_avatar", a.global_position, 0.0)
	if av.front:
		Audio.play_sfx("k_force_field2", a.global_position, -2.0)
	if av.stage == "emperor":
		CombatFeel.ultimate_release(a.global_position, _col(e))

## The avatar model: ribs, torso, arms, head, crown, wings, blades — built
## from shared primitives with a translucent energy material.
static func _build_avatar(av, c: Color) -> void:
	var m := _gmat(c, 0.45, 1.8).duplicate() as StandardMaterial3D
	av.mat = m
	var bright := _gmat(c.lightened(0.45), 0.75, 3.0)
	var sc := {"ribs": 1.0, "upper": 1.3, "shield": 1.3, "half": 1.6, "full": 1.8, "emperor": 2.8}.get(av.stage, 1.2) as float
	var body := Node3D.new()
	av.add_child(body)
	av.body = body
	# ribs (every stage)
	for i in 4:
		for s in [-1.0, 1.0]:
			var rib := MeshInstance3D.new()
			rib.mesh = MeshLib.torus(0.42 * sc - 0.04 * i * sc, 0.48 * sc - 0.04 * i * sc)
			rib.material_override = m
			rib.scale = Vector3(1.0, 0.25, 0.7)
			rib.position = Vector3(0.0, (1.0 + 0.22 * i) * sc * 0.75, 0)
			rib.rotation_degrees = Vector3(0, 90.0 * s, 0)
			rib.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			body.add_child(rib)
	MeshLib.part(body, MeshLib.cyl(0.08 * sc, 0.08 * sc, 1.2 * sc), m, Vector3(0, 1.2 * sc * 0.75, -0.35 * sc), Vector3.ZERO, Vector3.ONE, false)
	if av.stage == "ribs":
		return
	if av.stage == "shield":
		var sh := MeshInstance3D.new()
		sh.mesh = MeshLib.cyl(1.4 * sc * 0.6, 1.4 * sc * 0.6, 0.12, 16)
		sh.material_override = bright
		sh.rotation_degrees = Vector3(90, 0, 0)
		sh.position = Vector3(0, 1.4, 1.6)
		body.add_child(sh)
		MeshLib.part(sh, MeshLib.torus(0.5 * sc, 0.62 * sc), m, Vector3(0, 0.08, 0), Vector3.ZERO, Vector3.ONE, false)
	# torso, shoulders, head
	MeshLib.part(body, MeshLib.box(Vector3(1.5, 1.0, 0.8) * sc * 0.8), m, Vector3(0, 2.0 * sc * 0.8, 0), Vector3.ZERO, Vector3.ONE, false)
	var head := MeshLib.part(body, MeshLib.box(Vector3(0.6, 0.7, 0.6) * sc * 0.8), m, Vector3(0, 2.85 * sc * 0.8, 0.05), Vector3.ZERO, Vector3.ONE, false)
	for s in [-1.0, 1.0]:
		MeshLib.part(head, MeshLib.box(Vector3(0.12, 0.05, 0.05) * sc), bright, Vector3(0.12 * s * sc, 0.05 * sc, 0.25 * sc), Vector3.ZERO, Vector3.ONE, false)
	for s in [-1.0, 1.0]:
		var sh2 := MeshLib.pivot(body, Vector3(0.95 * s * sc * 0.8, 2.3 * sc * 0.8, 0))
		MeshLib.part(sh2, MeshLib.capsule(0.22 * sc * 0.8, 1.5 * sc * 0.8), m, Vector3(0, -0.7 * sc * 0.8, 0.0), Vector3.ZERO, Vector3.ONE, false)
		MeshLib.part(sh2, MeshLib.box(Vector3(0.36, 0.36, 0.36) * sc * 0.8), m, Vector3(0, -1.5 * sc * 0.8, 0), Vector3.ZERO, Vector3.ONE, false)
		if s > 0:
			av.arm_r = sh2
		else:
			av.arm_l = sh2
	if av.stage in ["upper", "half"]:
		return
	# full body: legs and a sword; the emperor gets a crown, a cape-wings and two blades
	for s in [-1.0, 1.0]:
		MeshLib.part(body, MeshLib.capsule(0.25 * sc * 0.8, 1.6 * sc * 0.8), m, Vector3(0.35 * s * sc * 0.8, 0.8 * sc * 0.8 - 0.4, 0), Vector3.ZERO, Vector3.ONE, false)
	if av.arm_r != null:
		MeshLib.part(av.arm_r, MeshLib.box(Vector3(0.1, 0.25, 2.6) * sc * 0.8), bright, Vector3(0, -1.6 * sc * 0.8, 1.2 * sc * 0.8), Vector3.ZERO, Vector3.ONE, false)
	if av.stage == "emperor":
		if av.arm_l != null:
			MeshLib.part(av.arm_l, MeshLib.box(Vector3(0.1, 0.25, 2.6) * sc * 0.8), bright, Vector3(0, -1.6 * sc * 0.8, 1.2 * sc * 0.8), Vector3.ZERO, Vector3.ONE, false)
		for i in 5:
			var an := -0.5 + 0.25 * i
			MeshLib.part(head, MeshLib.prism(Vector3(0.12, 0.35, 0.12) * sc), _gmat(Color(1.0, 0.85, 0.4), 0.9, 3.5), Vector3(sin(an) * 0.3 * sc, 0.45 * sc, cos(an) * 0.3 * sc - 0.05), Vector3.ZERO, Vector3.ONE, false)
		for s in [-1.0, 1.0]:
			MeshLib.part(body, MeshLib.prism(Vector3(2.2, 1.4, 0.05) * sc * 0.6), m, Vector3(1.0 * s * sc, 2.4 * sc * 0.8, -0.6 * sc), Vector3(0, 0, -95.0 * s), Vector3.ONE, false)
	var mg = VFX.mgr()
	if mg != null:
		mg.attach_light(av, c, 1.2, 6.0 * sc * 0.5, Vector3(0, 2.0 * sc * 0.8, 0))

# ============================================================== VIII · restoration
static func _hot(a, e: Dictionary, f: Dictionary) -> void:
	if a.statuses.has("crimson_fatigue"):
		if a.is_player:
			Events.notify.emit("Тело ещё не отошло от прошлого восстановления", Color(0.9, 0.5, 0.5))
		return
	var pct := float(f.get("pct", 0.03))
	var dur := float(f.get("dur", 8.0))
	var cap := float(f.get("cap", 0.24))
	var hot := minf(a.max_hp * pct, a.max_hp * cap / dur)
	a.apply_status("crimson_mend", dur, {"hot": hot})
	_later(a, dur, func():
		if _ok(a):
			a.apply_status("crimson_fatigue", 10.0, {"mods": {"heal_in": -0.3}}))
	SpellVFX.fx("heal", e, {"a": a, "t": a})
	_emit(a.chest(), {"n": 20, "life": 1.0, "col": Color(0.85, 0.15, 0.25), "size": 0.2, "shape": "sphere", "rad": 1.0, "radial": -3.0, "v0": 0.0, "v1": 0.5, "grav": Vector3.ZERO})

static func _soul_link(a, e: Dictionary, f: Dictionary, aim: Vector3) -> void:
	var t = _target(a, aim, float(f.get("rng", 14.0)), 45.0)
	if t == null:
		return
	var dur := float(f.get("dur", 10.0))
	a.apply_status("soul_bond", dur, {"to": t.get_instance_id(), "share": float(f.get("share", 0.3))})
	VFX.beam(a.chest(), t.chest(), Color(0.85, 0.2, 0.3), 0.6, 0.06)
	_seal_glyph(t, Color(0.85, 0.2, 0.3), dur)
	t.add_aggro(a, 10.0)

## Bone guardian: an object with durability that intercepts projectiles.
class Ward:
	extends Node3D
	var owner_a = null
	var hp := 160.0
	var life := 15.0
	var r := 4.0
	var acc := 0.0

	func _process(delta: float) -> void:
		life -= delta
		if life <= 0.0 or hp <= 0.0:
			if hp <= 0.0:
				VFX.burst(global_position + Vector3(0, 1, 0), Color(0.9, 0.9, 0.8), 18, 0.3)
				Audio.play_sfx("rock_crumble", global_position, -2.0)
			queue_free()
			return
		acc += delta
		if acc < 0.15:
			return
		acc = 0.0
		var o = owner_a if owner_a != null and is_instance_valid(owner_a) else null
		for p in ArtsFX.live_projectiles(global_position + Vector3(0, 1, 0), 2.0):
			if o != null and p.src == o:
				continue
			if p.src != null and is_instance_valid(p.src) and o != null and not Game.is_enemy(o, p.src):
				continue
			hp -= float(p.info.get("amount", 10.0))
			p._end(p.global_position, false)
			ArtsFX.stats.blocked += 1
		for t in Game.actors_near(global_position, r):
			if not t.is_dead and o != null and Game.can_damage(o, t):
				t.apply_status("slow", 0.5, {"f": 0.6})

static func _ward(a, e: Dictionary, f: Dictionary, aim: Vector3) -> void:
	var p := _ground(a.global_position + aim * 2.0)
	var w := Ward.new()
	w.owner_a = a
	w.hp = float(f.get("hp", 160.0)) + 5.0 * float(a.level)
	w.life = float(f.get("life", 15.0))
	w.r = float(f.get("r", 4.0))
	if Game.world == null:
		return
	Game.world.fx_root.add_child(w)
	w.global_position = p
	var bm := MeshLib.mat(Color(0.9, 0.88, 0.78))
	MeshLib.part(w, MeshLib.cyl(0.18, 0.28, 1.6), bm, Vector3(0, 0.8, 0))
	MeshLib.part(w, MeshLib.sphere(0.28, 8, 6), bm, Vector3(0, 1.75, 0))
	for i in 4:
		var an := TAU * float(i) / 4.0
		MeshLib.part(w, MeshLib.prism(Vector3(0.1, 0.6, 0.1)), bm, Vector3(cos(an) * 0.3, 1.3, sin(an) * 0.3), Vector3(0, 0, 40), Vector3.ONE)
	MeshLib.part(w, MeshLib.sphere(0.06, 6, 4), _gmat(Color(0.85, 0.2, 0.3), 1.0, 4.0), Vector3(0.1, 1.8, 0.22), Vector3.ZERO, Vector3.ONE, false)
	MagicFX.ground_rune(Vector3.ZERO, "bone", _col(e), w.r, w.life, 0.4, 0.7, w)
	Audio.play_sfx("dark_cast", p, -2.0)

static func _dome_vis(a, e: Dictionary, f: Dictionary) -> void:
	var p: Vector3 = a.global_position
	var d := _node(p)
	var dm := MeshInstance3D.new()
	dm.mesh = MeshLib.sphere(float(f.get("r", 4.0)), 18, 10)
	dm.material_override = _gmat(_col(e), 0.16, 1.0)
	dm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	d.add_child(dm)
	_fade_free(d, float(f.get("dur", 8.0)))

static func _exchange(a, e: Dictionary, f: Dictionary) -> void:
	var cost: float = a.hp * float(f.get("hp", 0.2))
	if a.hp - cost < a.max_hp * 0.3:
		if a.is_player:
			Events.notify.emit("Слишком мало здоровья для запретного обмена", Color(0.9, 0.4, 0.4))
		return
	a.hp -= cost
	a.apply_status("forbidden_power", float(f.get("dur", 10.0)), {"pow": float(f.get("pow", 0.45))})
	VFX.text(a.chest() + Vector3(0, 0.8, 0), "−%d" % int(cost), Color(0.9, 0.2, 0.3))
	_emit(a.chest(), {"n": 24, "life": 0.7, "col": Color(0.6, 0.05, 0.1), "size": 0.2, "shape": "sphere", "rad": 0.8, "radial": -4.0, "v0": 0.0, "v1": 0.4, "grav": Vector3.ZERO})
	if Hardcore.active() and a.is_player:
		a.apply_status("exhausted", 20.0)

## Hardcore: accelerate the healing of the chosen (or the worst) injury.
static func _mend(a, e: Dictionary, f: Dictionary) -> void:
	SpellVFX.fx("heal", e, {"a": a, "t": a})
	if not (Hardcore.active() and a.is_player and Hardcore.inst != null):
		a.heal(a.max_hp * 0.15)
		return
	var hc = Hardcore.inst
	var l: Array = hc.list()
	var pick := int(a.get_meta("heal_pick", -1)) if a.has_meta("heal_pick") else -1
	var inj: Dictionary = {}
	for x in l:
		if int(x.id) == pick:
			inj = x
	if inj.is_empty():
		var worst := -1
		for x in l:
			if int(x.sev) > worst and not x.infected:
				worst = int(x.sev)
				inj = x
	if inj.is_empty():
		if a.is_player:
			Events.notify.emit("Травм для восстановления нет", Color(0.8, 0.9, 0.8))
		a.set_meta("heal_refund", "травм нет")
		return
	if inj.infected:
		a.set_meta("heal_refund", "заражение нужно сначала обработать")
		return
	if str(inj.type) == "fracture" and int(inj.sev) >= 2 and not inj.splinted:
		a.set_meta("heal_refund", "перелом нужно сначала зафиксировать")
		return
	inj.bleed = maxi(0, int(inj.bleed) - 1)
	inj.heal = float(inj.heal) + float(f.get("heal", 0.7))
	hc._resolve_heal()
	hc._changed()
	if a.is_player:
		Events.notify.emit("Плоть восстанавливается: %s" % Hardcore.ZONE_NAMES.get(inj.zone, inj.zone), Color(1.0, 0.7, 0.6))

const NEGATIVE := ["slow", "burn", "poison", "weakness", "suppressed", "wither", "curse", "fear", "black_fire", "art_misdirect", "timeslow", "decay", "bleed", "armor_break", "art_suppressed", "wet", "root"]
static func _cleanse(a, e: Dictionary, f: Dictionary) -> void:
	var n := 0
	for k in NEGATIVE:
		if a.statuses.has(k):
			a.statuses.erase(k)
			n += 1
	a._recalc_buffs()
	a.stamina = minf(a.max_stamina, a.stamina + float(f.get("stamina", 30.0)))
	ManaSys.restore(a, a.max_mana * float(f.get("mana", 0.12)))
	SpellVFX.fx("heal", e, {"a": a, "t": a})
	VFX.text(a.chest() + Vector3(0, 0.8, 0), "Снято эффектов: %d" % n, Color(1.0, 0.9, 0.6))

static func _rebirth(a, e: Dictionary, f: Dictionary) -> void:
	var r := float(f.get("r", 10.0))
	MagicFX.ground_rune(a.global_position, "lotus", _col(e), r, 2.0, 0.6, 1.2)
	tex_flash(a.chest() + Vector3(0, 1.0, 0), "spotlight_5", 5.0, _col(e), 1.0)
	var n := 0
	for t in AbilityExec.allies_in(a, a.global_position, r):
		if t.is_dead:
			continue          # death is not undone
		if t.hp < t.max_hp * float(f.get("floor", 0.4)):
			t.hp = t.max_hp * float(f.get("floor", 0.4))
		t.statuses.erase("bleed")
		t.apply_status("rebirth_regen", float(f.get("regen", 10.0)), {"hot": t.max_hp * 0.02})
		SpellVFX.fx("heal", e, {"a": a, "t": t})
		n += 1
		if t.get("is_player") == true and Hardcore.active() and Hardcore.inst != null:
			for inj in Hardcore.inst.list():
				inj.bleed = 0
				inj.bandaged = true
			Hardcore.inst._changed()
	if a.is_player:
		Events.notify.emit("Стабилизировано союзников: %d" % n, Color(1.0, 0.85, 0.6))

# ============================================================== IX · space
static func _blink(a, e: Dictionary, f: Dictionary, aim: Vector3) -> void:
	var dest := Spells._safe_dest(a, a.global_position + aim * float(f.get("dist", 7.0)))
	tex_flash(a.chest(), "spotlight_8", 2.0, _col(e), 0.3)
	Motion.blink(a, dest, "time")
	tex_flash(a.chest(), "spotlight_8", 2.0, _col(e), 0.35)
	if float(f.get("invuln", 0.0)) > 0.0:
		a.apply_status("invuln", float(f.invuln))
	stats.blinks += 1

static func _same_space(m: Dictionary) -> bool:
	return Game.world != null and str(m.get("dim", "")) == str(Game.world.dimension) and int(m.get("era", -1)) == Profile.current_era and int(m.get("world", 0)) == Game.world.get_instance_id()

static func _mark(a, e: Dictionary, f: Dictionary) -> void:
	var old: Dictionary = marks.get(a.actor_id, {})
	if old.has("node") and is_instance_valid(old.node):
		old.node.queue_free()
	var p := _ground(a.global_position)
	var n := _node(p)
	MagicFX.ground_rune(Vector3.ZERO, "clock", _col(e), 0.9, float(f.get("life", 180.0)), 1.0, 1.0, n)
	MeshLib.part(n, MeshLib.cyl(0.04, 0.04, 2.4), _gmat(_col(e), 0.5, 2.0), Vector3(0, 1.2, 0), Vector3.ZERO, Vector3.ONE, false)
	marks[a.actor_id] = {"pos": p, "until": Time.get_ticks_msec() + int(float(f.get("life", 180.0)) * 1000.0), "node": n,
		"dim": str(Game.world.dimension) if Game.world else "", "era": Profile.current_era, "world": Game.world.get_instance_id() if Game.world else 0}
	_later(a, float(f.get("life", 180.0)), func():
		if is_instance_valid(n):
			n.queue_free())
	Audio.play_sfx("time_warp", p, -6.0)

static func mark_of(a) -> Dictionary:
	var m: Dictionary = marks.get(a.actor_id, {})
	if m.is_empty() or Time.get_ticks_msec() > int(m.until) or not _same_space(m):
		return {}
	return m

static func _return(a, e: Dictionary, f: Dictionary) -> void:
	var m := mark_of(a)
	if m.is_empty():
		if a.is_player:
			Events.notify.emit("Нет действующей метки в этом мире", Color(0.8, 0.9, 0.9))
		a.mana = minf(a.max_mana, a.mana + float(e.mana) * 0.5)
		return
	if (m.pos as Vector3).distance_to(a.global_position) > float(f.get("max", 60.0)):
		if a.is_player:
			Events.notify.emit("Метка слишком далеко (>%d м)" % int(f.get("max", 60.0)), Color(0.8, 0.9, 0.9))
		return
	Motion.blink(a, m.pos + Vector3(0, 0.1, 0), "time")
	stats.returns += 1

static func _rift_cut(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	var length := float(f.get("len", 10.0))
	var from: Vector3 = a.global_position + aim * 1.0 + Vector3(0, 1.1, 0)
	var to: Vector3 = from + aim * length
	var c := _col(e)
	VFX.beam(from, to, Color(0.05, 0.05, 0.08), float(f.get("delay", 0.3)) + 0.3, 0.06)
	_later(a, float(f.get("delay", 0.3)), func():
		var src = a if _ok(a) else null
		VFX.beam(from, to, c, 0.35, 0.22, true)
		MagicFX.phase_burst((from + to) * 0.5, c, 1.2)
		Audio.play_sfx("slash_air", from, 0.0)
		for t in Game.actors_near((from + to) * 0.5, length * 0.5 + 1.5):
			if t.is_dead or t == src or (src != null and not Game.can_damage(src, t)):
				continue
			var cp := Geometry3D.get_closest_point_to_segment(t.chest(), from, to)
			if cp.distance_to(t.chest()) > 0.8 + t.radius():
				continue
			var inf := _info(src, e, f, power) if src != null else {"amount": power, "dtype": "time"}
			inf.armor_pen = 0.5
			inf.hit_pos = t.chest()
			_hit(src, t, inf))

static func _pocket(a, e: Dictionary, f: Dictionary) -> void:
	var dur := float(f.get("dur", 1.5))
	var p: Vector3 = a.global_position
	stats.pockets += 1
	MagicFX.blink_out(a, "time")
	a.apply_status("invuln", dur)
	a.apply_status("stasis", dur)
	a.apply_status("art_pocket", dur)
	if a.rig != null:
		a.rig.visible = false
	var old_layer: int = a.collision_layer
	a.collision_layer = 0
	for t in Game.actors_near(p, 20.0):
		if t.get("brain") != null and t.brain.get("target") == a:
			t.brain.target = null
		t.aggro.erase(a.actor_id)
	_later(a, dur, func():
		if not is_instance_valid(a):
			return
		a.collision_layer = old_layer
		if a.rig != null:
			a.rig.visible = true
		MagicFX.blink_in(a, p, "time")
		Audio.play_sfx("teleport", a.global_position, -4.0))
	Audio.play_sfx("portal_open", p, -4.0)

## Mirror portals: a pair that moves whoever steps in (1 s per-body pause).
class PortalPair:
	extends Node3D
	var a_pos := Vector3.ZERO
	var b_pos := Vector3.ZERO
	var life := 10.0
	var acc := 0.0
	var pause := {}
	var nodes: Array = []
	var gate := false
	var src = null
	var r := 1.2

	func _process(delta: float) -> void:
		life -= delta
		if life <= 0.0:
			for n in nodes:
				if is_instance_valid(n):
					n.queue_free()
			queue_free()
			return
		acc += delta
		if acc < 0.1:
			return
		acc = 0.0
		var now := Time.get_ticks_msec()
		for pair in [[a_pos, b_pos], [b_pos, a_pos]]:
			for t in Game.actors_near(pair[0], r + 0.5):
				if t.is_dead or int(pause.get(t.actor_id, 0)) > now:
					continue
				if Vector2(t.global_position.x - pair[0].x, t.global_position.z - pair[0].z).length() > r:
					continue
				if t.kind == "boss":
					continue
				pause[t.actor_id] = now + 1200
				var dest: Vector3 = pair[1] + (pair[1] - pair[0]).normalized() * 1.6
				dest.y = Game.world.ground_height(dest) + 0.1 if Game.world != null else dest.y
				MagicFX.blink_out(t, "time")
				t.global_position = dest
				if t.has_method("reset_physics_interpolation"):
					t.reset_physics_interpolation()
				MagicFX.blink_in(t, pair[0], "time")
				pause[t.actor_id] = now + 1200
				ArtsFX.stats.portal_moves += 1

static func portal_ring(p: Vector3, r: float, c: Color) -> Node3D:
	var n := _node(p)
	var ring := MeshInstance3D.new()
	ring.mesh = MeshLib.torus(r * 0.85, r)
	ring.material_override = _gmat(c, 0.85, 2.6)
	ring.rotation_degrees = Vector3(0, 0, 0)
	ring.position = Vector3(0, r + 0.1, 0)
	ring.rotation_degrees = Vector3(90, 0, 0)
	n.add_child(ring)
	var disc := MeshInstance3D.new()
	disc.mesh = MeshLib.cyl(r * 0.85, r * 0.85, 0.02, 20)
	disc.material_override = _gmat(Color(0.03, 0.05, 0.08), 0.85, 0.3)
	disc.rotation_degrees = Vector3(90, 0, 0)
	disc.position = Vector3(0, r + 0.1, 0)
	n.add_child(disc)
	var sp := Spinner.new()
	sp.rate = Vector3(0, 0, 1.5)
	ring.add_child(sp)
	var sw := MeshInstance3D.new()
	sw.mesh = MeshLib.quad(Vector2(r * 1.9, r * 1.9))
	var swm := tex_mat("effect_4", c).duplicate() as StandardMaterial3D
	swm.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	sw.material_override = swm
	sw.position = Vector3(0, r + 0.1, 0.02)
	n.add_child(sw)
	var sp2 := Spinner.new()
	sp2.rate = Vector3(0, 0, -2.5)
	sw.add_child(sp2)
	return n

static func _portal(a, e: Dictionary, f: Dictionary, aim: Vector3) -> void:
	var want: Vector3 = a.global_position + aim * float(f.get("rng", 18.0))
	var dest := Spells._safe_dest(a, want)
	if dest.distance_to(a.global_position) < 4.0:
		if a.is_player:
			Events.notify.emit("Портал не открыть: путь перекрыт", Color(0.8, 0.9, 0.9))
		a.mana = minf(a.max_mana, a.mana + float(e.mana) * 0.5)
		return
	var pp := PortalPair.new()
	pp.a_pos = _ground(a.global_position + aim * 1.8)
	pp.b_pos = _ground(dest)
	pp.life = float(f.get("dur", 10.0))
	if Game.world == null:
		return
	Game.world.fx_root.add_child(pp)
	pp.nodes = [portal_ring(pp.a_pos, 1.1, _col(e)), portal_ring(pp.b_pos, 1.1, _col(e))]
	for n in pp.nodes:
		(n as Node3D).look_at((n as Node3D).global_position + aim, Vector3.UP)
	Audio.play_sfx("portal_open", pp.a_pos, 0.0)

static func _gap(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	var t = _target(a, aim, float(f.get("rng", 14.0)), 50.0)
	if t == null:
		if a.is_player:
			Events.notify.emit("%s: нет цели" % e.name, Color(0.8, 0.9, 0.9))
		return
	var behind: Vector3 = t.global_position - t.facing * 1.4
	var dest := Spells._safe_dest(t, behind)
	var c := _col(e)
	var rift := portal_ring(dest, 0.9, c)
	_fade_free(rift, 0.6)
	var tid: int = t.get_instance_id()
	_later(a, 0.25, func():
		var tt = instance_from_id(tid)
		if not _ok(a) or tt == null or not is_instance_valid(tt) or tt.is_dead:
			return
		Motion.blink(a, dest, "time")
		a.face_dir((tt.global_position - a.global_position).normalized())
		var inf := _info(a, e, f, power)
		inf.melee = true
		inf.hit_pos = tt.chest()
		if a.rig != null:
			a.rig.trigger("thrust")
		_hit(a, tt, inf))

static func _anomaly(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	var p := _ground(AbilityExec._center(a, f, aim))
	var r := float(f.get("r", 6.0))
	var dur := float(f.get("dur", 8.0))
	var n := _node(p)
	MagicFX.ground_rune(Vector3.ZERO, "clock", _col(e), r, dur, 2.0, 1.0, n)
	_fade_free(n, dur)
	var info := _info(a, e, f, power)
	info.amount = float(info.amount) * 0.25
	for i in int(dur / 0.8):
		_later(a, 0.8 * (i + 1), func():
			var src = a if _ok(a) else null
			for pr in live_projectiles(p, r):
				if src == null or pr.src != src:
					pr.vel = pr.vel.rotated(Vector3.UP, randf_range(-1.2, 1.2)) * 0.6
					if randf() < 0.5:
						pr._end(pr.global_position, false)
						stats.blocked += 1
			for t in _foes(src, p, r):
				if t.kind == "boss":
					continue
				var an := randf() * TAU
				var dest := Spells._safe_dest(t, t.global_position + Vector3(cos(an), 0, sin(an)) * 2.5)
				MagicFX.blink_out(t, "time")
				t.global_position = dest
				MagicFX.blink_in(t, dest, "time")
				_hit(src, t, info))
	if Game.world != null:
		for k in ["rifts", "portals"]:
			var arr = Game.world.get(k)
			if arr is Array:
				for rf in arr:
					if is_instance_valid(rf) and rf is Node3D and rf.global_position.distance_to(p) < 60.0:
						SpellVFX.fx("mark", e, {"pos": rf.global_position, "dur": dur})

static func _gate(a, e: Dictionary, f: Dictionary, aim: Vector3) -> void:
	var p := _ground(Spells._aim_point(a, aim, float(f.get("rng", 12.0))))
	var r := float(f.get("r", 3.0))
	var dur := float(f.get("dur", 12.0))
	var ring := portal_ring(p, r, _col(e))
	ring.look_at(ring.global_position + aim, Vector3.UP)
	_fade_free(ring, dur)
	CombatFeel.ultimate_release(p, _col(e))
	Audio.play_sfx("portal_open", p, 3.0)
	var aid: int = a.get_instance_id()
	var moved := {}
	for i in int(dur / 0.25):
		_later(a, 0.25 * (i + 1), func():
			var aa = instance_from_id(aid)
			var src = aa if aa != null and is_instance_valid(aa) and not aa.is_dead else null
			for t in Game.actors_near(p, r + 6.0):
				if t.is_dead or moved.has(t.actor_id):
					continue
				var d: float = t.global_position.distance_to(p)
				var hostile: bool = src != null and Game.can_damage(src, t)
				if hostile:
					if t.kind == "boss":
						t.apply_status("slow", 0.4, {"f": 0.5})
						continue
					var to: Vector3 = p - t.global_position
					to.y = 0
					if d > r * 0.8:
						t.knockback = to.normalized() * 6.0
						continue
					moved[t.actor_id] = true
					var away: Vector3 = t.global_position - (src.global_position if src != null else p)
					away.y = 0
					var dest := Spells._safe_dest(t, p + away.normalized() * 40.0)
					MagicFX.blink_out(t, "time")
					t.global_position = dest
					MagicFX.blink_in(t, p, "time")
					stats.gate_moves += 1
				elif d < r * 0.8 and (t == src or (src != null and AbilityExec.is_ally(src, t))):
					moved[t.actor_id] = true
					var m := mark_of(src) if src != null else {}
					var dest2: Vector3 = (m.pos as Vector3) if not m.is_empty() else Spells._safe_dest(t, p + aim * 40.0)
					MagicFX.blink_out(t, "time")
					t.global_position = dest2 + Vector3(0, 0.1, 0)
					MagicFX.blink_in(t, p, "time")
					stats.gate_moves += 1)

# ============================================================== X · higher
static func _crown_elem(a, e: Dictionary, f: Dictionary) -> void:
	var sch: Array = []
	if a.data != null:
		var lst: Array = a.data.schools.keys()
		lst.sort_custom(func(x, y): return int(a.data.schools[x].lvl) > int(a.data.schools[y].lvl))
		for s in lst:
			if DBSkills.SCHOOLS.has(s):
				sch.append(DBSkills.SCHOOLS[s].dtype)
			if sch.size() >= 2:
				break
	if sch.size() < 2:
		sch = ["fire", "lightning"]
	a.apply_status("art_imbue", float(f.get("dur", 10.0)), {"dtypes": sch, "add": float(f.get("add", 0.2)), "black": false, "ab": e.id, "any": true})
	var cr := Node3D.new()
	a.add_child(cr)
	cr.position = Vector3(0, 2.1, 0)
	for i in 6:
		var an := TAU * float(i) / 6.0
		MeshLib.part(cr, MeshLib.prism(Vector3(0.1, 0.3, 0.1)), _gmat(Combat.element_color(str(sch[i % 2])), 0.9, 3.0), Vector3(cos(an) * 0.3, 0, sin(an) * 0.3), Vector3.ZERO, Vector3.ONE, false)
	var sp := Spinner.new()
	sp.rate = Vector3(0, 2.0, 0)
	cr.add_child(sp)
	_later(a, float(f.get("dur", 10.0)), func():
		if is_instance_valid(cr):
			cr.queue_free())

## Spell/technique hits also get the elemental crown (any damage, not only melee).
static func crown_bonus(att, tgt, dealt: float, info: Dictionary) -> void:
	if att == null or not is_instance_valid(att) or not att.statuses.has("art_imbue") or info.get("art_extra", false):
		return
	var im: Dictionary = att.statuses.art_imbue
	if not im.get("any", false) or info.get("melee", false):
		return
	for dt in im.get("dtypes", []):
		Combat.deal(att, tgt, {"amount": dealt * float(im.add) * 0.5, "dtype": str(dt), "src": att, "art_extra": true, "proc": true})

## «Руна абсолютной защиты»: a destructible dome.
class Barrier:
	extends Node3D
	static var live: Array = []
	var owner_a = null
	var radius := 4.0
	var pool := 600.0
	var max_pool := 600.0
	var reduce := 0.7
	var life := 10.0
	var acc := 0.0
	var mat: StandardMaterial3D

	func _ready() -> void:
		live.append(self)

	func _exit_tree() -> void:
		live.erase(self)

	func damage(n: float) -> void:
		pool -= n
		if mat != null:
			mat.albedo_color.a = clampf(0.08 + 0.3 * pool / maxf(1.0, max_pool), 0.05, 0.4)
		if pool <= 0.0:
			VFX.burst(global_position + Vector3(0, radius * 0.5, 0), Color(1.0, 0.9, 0.6), 30, 0.5)
			Audio.play_sfx("k_glass_break", global_position, 0.0)
			queue_free()

	func covers(t) -> bool:
		return t.global_position.distance_to(global_position) < radius

	func _process(delta: float) -> void:
		life -= delta
		if life <= 0.0:
			queue_free()
			return
		acc += delta
		if acc < 0.1:
			return
		acc = 0.0
		var o = owner_a if owner_a != null and is_instance_valid(owner_a) else null
		for p in ArtsFX.live_projectiles(global_position, radius + 1.0):
			if o != null and (p.src == o or (p.src != null and is_instance_valid(p.src) and AbilityExec.is_ally(o, p.src))):
				continue
			var d: float = p.global_position.distance_to(global_position)
			if absf(d - radius) < 0.8:
				damage(float(p.info.get("amount", 10.0)))
				p._end(p.global_position, false)
				ArtsFX.stats.blocked += 1

static func barrier_for(t):
	for b in Barrier.live:
		if is_instance_valid(b) and b.owner_a != null and is_instance_valid(b.owner_a) and (b.owner_a == t or AbilityExec.is_ally(b.owner_a, t)) and b.covers(t):
			return b
	return null

static func _barrier(a, e: Dictionary, f: Dictionary) -> void:
	var b := Barrier.new()
	b.owner_a = a
	b.radius = float(f.get("r", 4.0))
	b.max_pool = float(f.get("pool", 600.0)) + 10.0 * float(a.level)
	b.pool = b.max_pool
	b.reduce = float(f.get("reduce", 0.7))
	b.life = float(f.get("dur", 10.0))
	if Game.world == null:
		return
	Game.world.fx_root.add_child(b)
	b.global_position = a.global_position
	var m := _gmat(Color(1.0, 0.9, 0.55), 0.35, 1.4).duplicate() as StandardMaterial3D
	b.mat = m
	var dm := MeshInstance3D.new()
	dm.mesh = MeshLib.sphere(b.radius, 20, 12)
	dm.material_override = m
	dm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.add_child(dm)
	MagicFX.ground_rune(Vector3.ZERO, "sun", Color(1.0, 0.9, 0.55), b.radius, b.life, 0.5, 1.0, b)
	Audio.play_sfx("art_seal", a.global_position, 0.0)
	Audio.play_sfx("k_force_field", a.global_position, -2.0)

## «Тысяча печатей»: trap seals that bind and blow; the rest chain-detonate.
static func _traps(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	var center := _ground(AbilityExec._center(a, f, aim))
	var n := int(f.get("n", 8))
	var r := float(f.get("r", 5.0))
	var life := float(f.get("life", 6.0))
	var info := _info(a, e, f, power)
	var c := _col(e)
	var pts: Array = []
	for i in n:
		var an := TAU * float(i) / float(n)
		pts.append(_ground(center + Vector3(cos(an), 0, sin(an)) * r * (0.5 if i % 2 == 0 else 1.0)))
	var fired := {}
	for i in n:
		var p: Vector3 = pts[i]
		var nd := _node(p)
		MagicFX.ground_rune(Vector3.ZERO, "sigil", c, 0.8, life + 0.3, 1.5, 1.0, nd)
		_fade_free(nd, life + 0.3)
		var boom := func():
			if fired.has(i):
				return
			fired[i] = true
			var src = a if _ok(a) else null
			VFX.explosion(p, 1.8, c)
			Audio.play_sfx("explosion", p, -6.0)
			for t in _foes(src, p, 1.8):
				_hit(src, t, info)
				t.apply_status("root", 1.2 if t.kind != "boss" else 0.4)
			stats.traps += 1
			if is_instance_valid(nd):
				nd.queue_free()
		for k in int((life - float(f.get("arm", 0.6))) / 0.2):
			_later(a, float(f.get("arm", 0.6)) + 0.2 * k, func():
				if fired.has(i):
					return
				if not _foes(a if _ok(a) else null, p, 1.2).is_empty():
					boom.call())
		_later(a, life + 0.1 * i, boom)

static func _awaken(a, e: Dictionary, f: Dictionary) -> void:
	var dur := float(f.get("dur", 15.0))
	a.apply_status("astral_awake", dur, {"mods": {"spell": 0.25}, "cost": 0.7, "cast": 0.7})
	_later(a, dur, func():
		if _ok(a):
			a.apply_status("astral_drained", 10.0, {"no_regen": true}))
	VFX.shock(a.global_position, 3.0, _col(e), 0.5)
	var nd := MagicFX.status_node(a, "haste", 1.0)
	if nd != null:
		_later(a, dur, func():
			if is_instance_valid(nd):
				MagicFX.end_status_node(nd, a))

static func _schism(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	var p := _ground(Spells._aim_point(a, aim, float(f.get("rng", 14.0))))
	var r := float(f.get("r", 12.0))
	var info := _info(a, e, f, power)
	var order := [["fire", Color(1.0, 0.45, 0.15)], ["ice", Color(0.55, 0.85, 1.0)], ["lightning", Color(0.7, 0.75, 1.0)], ["earth", Color(0.7, 0.55, 0.35)]]
	VFX.telegraph(p, r, 0.6, _col(e))
	for i in order.size():
		var dt: String = order[i][0]
		var c: Color = order[i][1]
		_later(a, 0.6 + 0.6 * i, func():
			var src = a if _ok(a) else null
			VFX.shock(p, r * (0.5 + 0.15 * i), c, 0.5)
			MagicFX.ground_rune(p, {"fire": "fire", "ice": "frost", "lightning": "storm", "earth": "stone"}[dt], c, r * (0.5 + 0.15 * i), 0.6, 2.0, 1.0)
			Audio.play_sfx({"fire": "fire_cast", "ice": "ice_crack", "lightning": "thunder", "earth": "ground_crack"}[dt], p, -2.0)
			for t in _foes(src, p, r * (0.5 + 0.15 * i)):
				var inf := info.duplicate()
				inf.dtype = dt
				inf.amount = float(info.amount) * 0.35
				_hit(src, t, inf)
				if dt == "fire":
					t.apply_status("burn", 4.0, {"dps": float(info.amount) * 0.1, "src": src})
				elif dt == "ice":
					t.apply_status("slow", 3.0, {"f": 0.5})
				elif dt == "lightning":
					t.apply_status("stun", 0.7)
				elif t.kind != "boss":
					t.apply_status("knockdown", 0.9))

static func _titan_will(a, e: Dictionary, f: Dictionary, aim: Vector3, power: float) -> void:
	var mc: float = a.max_mana * float(f.get("mana_pct", 0.5))
	var hc: float = a.hp * float(f.get("hp_pct", 0.3))
	if a.mana < mc:
		if a.is_player:
			Events.notify.emit("Воля титана требует половину маны (%d)" % int(mc), Color(0.9, 0.7, 0.5))
		return
	a.mana -= mc
	ManaSys.on_spent(a, mc, 5)
	a.hp = maxf(1.0, a.hp - hc)
	var p := _ground(a.global_position + aim * 3.0)
	var r := float(f.get("r", 6.0))
	var info := _info(a, e, f, power)
	info.amount = float(info.amount) * (1.0 + 0.04 * float(a.level))
	VFX.shock(p, r, Color(1.0, 0.7, 0.3), 0.6)
	VFX.explosion(p, r, Color(1.0, 0.75, 0.4))
	VFX.decal(p, "crack", r * 1.3, 40.0, randf() * TAU)
	CombatFeel.ultimate_release(p, Color(1.0, 0.7, 0.3))
	Audio.play_sfx("ultimate_boom", p, 3.0)
	for t in _foes(a, p, r):
		_hit(a, t, info)
		_knock_from(t, p, 14.0)
	_break_things(a, p, r, power * 2.0)
	a.apply_status("exhausted", 12.0)

static func _ascend(a, e: Dictionary, f: Dictionary) -> void:
	var dur := float(f.get("dur", 15.0))
	a.apply_status("art_ascend", dur, {"mods": {"dmg_pct": 0.3, "taken_pct": -0.2, "speed": 0.1}})
	CombatFeel.ultimate_release(a.global_position, Color(1.0, 0.85, 0.45))
	tex_flash(a.chest(), "spotlight_7", 6.0, Color(1.0, 0.85, 0.45), 0.9)
	Audio.play_sfx("k_low_boom", a.global_position, -4.0)
	for t in _foes(a, a.global_position, 6.0):
		_knock_from(t, a.global_position, 10.0)
		Combat.deal(a, t, {"amount": AbilityExec.spell_power(a, e) * 0.6, "dtype": "energy", "src": a, "proc": true})
	if a.rig != null:
		var aura := Node3D.new()
		a.add_child(aura)
		for i in 3:
			var ring := MeshInstance3D.new()
			ring.mesh = MeshLib.torus(0.7 + 0.15 * i, 0.78 + 0.15 * i)
			ring.material_override = _gmat(Color(1.0, 0.85, 0.45), 0.7, 3.0)
			ring.position = Vector3(0, 0.4 + 0.6 * i, 0)
			aura.add_child(ring)
		var sp := Spinner.new()
		sp.rate = Vector3(0, 3.0, 0)
		aura.add_child(sp)
		var mg = VFX.mgr()
		if mg != null:
			mg.attach_light(aura, Color(1.0, 0.85, 0.45), 1.5, 5.0, Vector3(0, 1.2, 0))
		_later(a, dur, func():
			if is_instance_valid(aura):
				aura.queue_free())
	_later(a, dur, func():
		if _ok(a):
			a.apply_status("exhausted", 15.0))

# ===================================================================== hooks
## Before damage lands on `t` (Actor.take_damage): avatars, barriers, soul
## bonds, chained foes, guard clones, the ghost phase, a storm carapace.
static func on_hurt(t, src, info: Dictionary, amount: float, from_dir: Vector3) -> float:
	if amount <= 0.0:
		return amount
	amount = ShinobiFX.on_hurt(t, src, info, amount, from_dir)
	if amount <= 0.0:
		return 0.0
	var b = barrier_for(t)
	if b != null:
		var cut: float = amount * float(b.reduce)
		b.damage(cut)
		amount -= cut
	var av = avatar_of(t)
	if av != null:
		amount = av.take(amount, from_dir)
	if t.has_meta("art_guard_clone"):
		var gc = instance_from_id(int(t.get_meta("art_guard_clone")))
		if gc != null and is_instance_valid(gc) and not gc.is_dead and gc.global_position.distance_to(t.global_position) < 6.0:
			var part := amount * 0.5
			amount -= part
			gc._apply_raw_damage(part, src, str(info.get("dtype", "slash")), true)
			VFX.beam(t.chest(), gc.chest(), Color(0.75, 0.6, 1.0), 0.15, 0.04)
		else:
			t.remove_meta("art_guard_clone")
	if t.statuses.has("soul_bond"):
		var sb: Dictionary = t.statuses.soul_bond
		var o = instance_from_id(int(sb.get("to", 0)))
		if o != null and is_instance_valid(o) and not o.is_dead and o.global_position.distance_to(t.global_position) < 20.0:
			var share := amount * float(sb.get("share", 0.3))
			amount -= share
			o._apply_raw_damage(share, t, "dark", true)
			stats.shared += 1
		else:
			t.statuses.erase("soul_bond")
	if t.statuses.has("art_chained") and not info.get("chain_share", false):
		var gid := int(t.statuses.art_chained.get("gid", 0))
		for o2 in Game.actors_near(t.global_position, 14.0):
			if o2 != t and not o2.is_dead and o2.statuses.has("art_chained") and int(o2.statuses.art_chained.get("gid", -1)) == gid:
				o2._apply_raw_damage(amount * 0.25, src, str(info.get("dtype", "slash")), true)
				stats.shared += 1
	if t.statuses.has("art_carapace") and info.get("melee", false) and src != null and is_instance_valid(src) and not src.is_dead:
		src.apply_status("stun", float(t.statuses.art_carapace.get("shock", 0.5)))
		src._apply_raw_damage(amount * 0.2, t, "lightning", true)
		VFX.lightning(t.chest(), src.chest(), Color(0.7, 0.8, 1.0), 0.15, 0.05, 2)
	return amount

## Attack misses from «Невидимая угроза» / confusion (Combat.deal).
static func misses(att) -> bool:
	if att == null or not is_instance_valid(att):
		return false
	var ch := 0.0
	if att.statuses.has("art_misdirect"):
		ch = float(att.statuses.art_misdirect.get("miss", 0.45))
	if att.statuses.has("art_confused"):
		ch = maxf(ch, 0.6)
	if ch > 0.0 and randf() < ch:
		stats.misses += 1
		VFX.text(att.chest() + Vector3(0, 0.6, 0), "Промах", Color(0.8, 0.8, 0.9))
		return true
	return false

## Cost / cast modifiers of art states (AbilityExec).
static func cost_mult(a, e: Dictionary) -> float:
	var m := 1.0
	if a.statuses.has("astral_awake"):
		m *= float(a.statuses.astral_awake.get("cost", 0.7))
	if a.statuses.has("art_suppressed"):
		m *= 1.5
	return m

static func cast_mult(a) -> float:
	return float(a.statuses.astral_awake.get("cast", 0.7)) if a.statuses.has("astral_awake") else 1.0

static func power_mult(a) -> float:
	var m := 1.0
	if a.statuses.has("forbidden_power"):
		m *= 1.0 + float(a.statuses.forbidden_power.get("pow", 0.45))
		a.statuses.erase("forbidden_power")       # spent on this one cast
	return m

static func suppressed(a, e: Dictionary) -> bool:
	return a.statuses.has("art_suppressed") and int(e.get("tier", 0)) >= 3

static func reset() -> void:
	marks.clear()
	seen.clear()
