class_name BulletBarrier
extends Node
## Bullet barriers — Defence 3.0 (МАГИЯ ЗАЩИТЫ → ПУЛЕВЫЕ БАРЬЕРЫ).
##
## One barrier per caster, a real state machine with an id, an owner, a
## stage, durability, activation time, maximum duration, cost, cool-down and
## end conditions:
##   Неактивен → Подготовка → Активен → Повреждён → Разрушен / Завершён → Восстановление → Неактивен
## * Raising it costs mana once; the high stages also drain mana each second,
##   and with no mana left the barrier ends. It never lasts past its time and
##   a repeated press does not extend it ("барьер уже активен").
## * After any barrier ends, no barrier can be raised for GLOBAL_LOCK seconds,
##   so stages cannot be chained into immortality.
## * It ends on death, scene change, anti-magic (silence) or when broken; its
##   visuals are always cleared with it.
## * A hit meets it before armour, wounds and HP (Actor.take_damage): the share
##   it can catch (resistance table by damage class and stage) is absorbed by
##   the stage's share, durability drops; the rest goes on to armour and HP.
##   Overflow of the breaking hit passes on (unless «Последний слой»).
## * Stage III+ may ricochet a projectile: a new, weaker projectile flies off
##   the surface along the reflected path with a random deviation — never
##   aimed at the shooter, never hitting the owner, never a second ricochet,
##   never hurting townsfolk.

enum {INACTIVE, PREPARING, ACTIVE, DAMAGED, BROKEN, EXPIRED, COOLDOWN}
const STATE_NAMES := ["Неактивен", "Подготовка", "Активен", "Повреждён", "Разрушен", "Завершён", "Восстановление"]
const RICO_KINDS := ["arrow", "bolt", "bullet", "pellet", "pulse", "spark"]
const GUARD_R := 4.0
const HUM_EVERY := 2.6

class Ward:
	extends RefCounted
	var id := 0
	var owner_ref: WeakRef
	var owner_id := ""
	var stage := 1
	var ab := ""
	var state := 0
	var hp := 0.0
	var hp_max := 0.0
	var layers := 1
	var layers_left := 1
	var t := 0.0
	var dur := 0.0
	var started_ms := 0
	var ended_ms := 0
	var prep_t := 0.0
	var mana_paid := 0.0
	var upkeep := 0.0
	var absorb := 0.0
	var rico := 0.0
	var reason := ""
	var restored := false
	var last_layer := false
	var warned := false
	var hum_t := 0.0
	var hits := 0
	var absorbed := 0.0
	var ricochets := 0
	var xp_given := 0.0
	var fx: Node3D = null

	func owner():
		var o = owner_ref.get_ref() if owner_ref != null else null
		return o if o != null and is_instance_valid(o) else null

	func live() -> bool:
		return state == 2 or state == 3

	func frac() -> float:
		return clampf(hp / maxf(1.0, hp_max), 0.0, 1.0)

static var inst: BulletBarrier = null
static var wards := {}          # owner actor_id -> Ward (current or last)
static var lock_until := {}     # owner actor_id -> msec: no new barrier before this
static var _next_id := 1
static var _txt_ms := {}        # throttle of floating texts
static var absorbed_by := {}    # owner actor_id -> everything its barriers ever caught (trials, stats)
static var stats := {"raised": 0, "hits": 0, "absorbed": 0.0, "bypassed": 0.0, "leaked": 0.0, "overflow": 0.0, "broken": 0,
	"expired": 0, "no_mana": 0, "antimagic": 0, "died": 0, "aborted": 0, "ricochets": 0, "rico_hits": 0, "unblockable": 0,
	"refused_active": 0, "refused_lock": 0, "restored": 0, "last_layer": 0, "guarded": 0, "waves": 0, "by_class": {}, "by_stage": {},
	"npc_raised": 0, "shooters_held": 0, "shooters_focus": 0, "shooters_closed": 0, "shooters_fled": 0, "shooters_moved": 0, "shooters_called": 0}

func setup(_w) -> void:
	inst = self
	process_mode = Node.PROCESS_MODE_PAUSABLE
	if not Events.actor_killed.is_connected(_on_killed):
		Events.actor_killed.connect(_on_killed)

func _exit_tree() -> void:
	if Events.actor_killed.is_connected(_on_killed):
		Events.actor_killed.disconnect(_on_killed)
	for k in wards.keys():
		var w: Ward = wards[k]
		_clear_fx(w)
	wards.clear()
	lock_until.clear()
	if inst == self:
		inst = null

static func reset() -> void:
	for k in wards.keys():
		_clear_fx(wards[k])
	wards.clear()
	lock_until.clear()

func _on_killed(victim, _killer) -> void:
	if victim == null:
		return
	var w: Ward = wards.get(str(victim.actor_id))
	if w != null and (w.live() or w.state == PREPARING):
		_end(w, BROKEN, "гибель владельца")
		stats.died += 1

# ------------------------------------------------------------------ queries
static func of(a) -> Ward:
	if a == null or not is_instance_valid(a):
		return null
	return wards.get(str(a.actor_id))

## The live barrier of `a` (null when none holds).
static func active(a) -> Ward:
	var w := of(a)
	return w if w != null and w.live() else null

static func state_of(a) -> int:
	var w := of(a)
	if w == null:
		return INACTIVE
	if w.state in [BROKEN, EXPIRED]:
		return COOLDOWN if _cooling(a, w) else INACTIVE
	return w.state

static func state_name(a) -> String:
	return STATE_NAMES[state_of(a)]

static func _cooling(a, w: Ward) -> bool:
	return int(lock_until.get(str(a.actor_id), 0)) > Time.get_ticks_msec() or float(a.skill_cd.get(w.ab, 0.0)) > 0.0

static func has_p(a, id: String) -> bool:
	return a != null and a.data != null and id in a.data.wards

static func wlvl(a) -> int:
	return DBWards.level(a.data) if a != null and a.data != null else 0

# ------------------------------------------------------------------ costs (AbilityExec)
static func mana_cost(a, e: Dictionary) -> float:
	var m := float(e.get("mana", 0.0))
	var k := 1.0
	if has_p(a, "bw_p_economy"):
		k *= 0.85
	k *= ArtsFX.cost_mult(a, e)
	return roundf(maxf(m * k, m * AbilityExec.COST_FLOOR))

static func cooldown(a, e: Dictionary) -> float:
	return float(e.get("cd", 10.0)) * (0.8 if has_p(a, "bw_p_will") else 1.0)

static func cast_time(a, e: Dictionary) -> float:
	return float(e.get("cast", 0.3)) * ArtsFX.cast_mult(a) * (0.65 if has_p(a, "bw_p_focus") else 1.0)

static func global_lock(a) -> float:
	return DBWards.GLOBAL_LOCK - (1.0 if has_p(a, "bw_p_will") else 0.0)

## Durability of stage `n` for the caster (ward level, «Рунная устойчивость», magic power).
static func hp_for(a, e: Dictionary) -> float:
	var h := float(e.hp) + float(e.hp_lvl) * wlvl(a)
	if has_p(a, "bw_p_runic"):
		h *= 1.2
	if a != null and a.data != null:
		h *= 1.0 + 0.5 * clampf(a.stat("spell"), 0.0, 0.6)
	if a != null:
		h *= lvl_mult(a)
	return roundf(h * float(e.get("layers", 1)))

## Guns grow +10 % a level (ItemDB.create), so a shell of fixed size would turn to paper
## against same-level shooters. +5 % a level keeps §9's proportion (hero 100 HP — astral
## armour 500) for a level-30 archmage, and leaves the stage order and mana untouched.
static func lvl_mult(a) -> float:
	return 1.0 + 0.05 * float(maxi(0, int(a.level) - 1))

static func absorb_for(a, e: Dictionary) -> float:
	return minf(float(e.absorb_cap), float(e.absorb) + float(e.absorb_lvl) * wlvl(a))

static func rico_for(a, e: Dictionary) -> float:
	var r := float(e.rico)
	if r > 0.0 and has_p(a, "bw_p_reflect"):
		r += 0.15
	return r

## Why a barrier cannot be raised now ("" = it can). AbilityExec adds mana, silence, cool-down.
static func block_reason(a, e: Dictionary) -> String:
	var w := of(a)
	if w != null and (w.live() or w.state == PREPARING):
		stats.refused_active += 1
		return "барьер «%s» уже %s — повторное нажатие его не продлевает" % [DBWards.stage(w.stage).name, "поднимается" if w.state == PREPARING else "действует"]
	var lk := int(lock_until.get(str(a.actor_id), 0)) - Time.get_ticks_msec()
	if lk > 0:
		stats.refused_lock += 1
		return "оболочка ещё не собралась после прошлого барьера — %.1f с" % (lk / 1000.0)
	if float(e.get("upkeep", 0.0)) > 0.0 and a.mana < mana_cost(a, e) + float(e.upkeep) * 2.0:
		return "недостаточно маны для поддержания: нужно %d + %d в секунду" % [int(mana_cost(a, e)), int(e.upkeep)]
	return ""

# ------------------------------------------------------------------ lifecycle
## AbilityExec.use paid the cost and started the cast: the barrier is being prepared.
static func prepare(a, e: Dictionary, ct: float) -> void:
	var w := Ward.new()
	w.id = _next_id
	_next_id += 1
	w.owner_ref = weakref(a)
	w.owner_id = str(a.actor_id)
	w.stage = int(e.n)
	w.ab = str(e.id)
	w.state = PREPARING
	w.prep_t = ct + 0.6          # grace: an interrupted cast drops back to «Неактивен»
	w.mana_paid = mana_cost(a, e)
	var old := of(a)
	if old != null:
		_clear_fx(old)
	wards[w.owner_id] = w
	if inst != null:
		BarrierFX.charge(a, w.stage, ct)

## The cast went off: the barrier stands.
static func raise(a, e: Dictionary) -> Ward:
	var w := of(a)
	if w == null or w.state != PREPARING or w.ab != str(e.id):
		# cast without preparation (NPC free cast, tests): prepare instantly
		prepare(a, e, 0.0)
		w = of(a)
	w.state = ACTIVE
	w.t = 0.0
	w.dur = float(e.dur)
	w.started_ms = Time.get_ticks_msec()
	w.hp_max = hp_for(a, e)
	w.hp = w.hp_max
	w.layers = int(e.get("layers", 1))
	w.layers_left = w.layers
	w.upkeep = float(e.get("upkeep", 0.0))
	w.absorb = absorb_for(a, e)
	w.rico = rico_for(a, e)
	w.fx = BarrierFX.build(a, w.stage)
	stats.raised += 1
	if not a.is_player:
		stats.npc_raised += 1
	stats.by_stage[w.stage] = int(stats.by_stage.get(w.stage, 0)) + 1
	Audio.play_sfx("ward_up", a.global_position, 0.0 if a.is_player else -5.0)
	if a.data != null:
		DBWards.add_xp(a.data, 3.0 + 1.5 * w.stage)
	if a.is_player:
		Events.notify.emit("%s: прочность %d, %d с" % [e.name, roundi(w.hp_max), roundi(w.dur)], Color(0.65, 0.88, 1.0))
		if WorldMind.inst != null:
			WorldMind.inst.g["ward_uses"] = int(WorldMind.inst.g.get("ward_uses", 0)) + 1     # the world learns how the hero fights
	return w

func _process(delta: float) -> void:
	if wards.is_empty():
		return
	for k in wards.keys():
		var w: Ward = wards[k]
		var a = w.owner()
		if a == null or a.is_dead:
			if w.live() or w.state == PREPARING:
				_end(w, BROKEN, "гибель владельца")
				stats.died += 1
			if a == null:
				_clear_fx(w)
				wards.erase(k)
			continue
		match w.state:
			PREPARING:
				w.prep_t -= delta
				if w.prep_t <= 0.0:
					w.state = INACTIVE
					w.reason = "подготовка прервана"
					stats.aborted += 1
					BarrierFX.stop_charge(a)
			ACTIVE, DAMAGED:
				w.t += delta
				if a.statuses.has("silenced"):
					stats.antimagic += 1
					_end(w, BROKEN, "антимагия рассеяла барьер")
					continue
				if w.upkeep > 0.0:
					a.mana = maxf(0.0, a.mana - w.upkeep * delta)
					if a.mana <= 0.5:
						stats.no_mana += 1
						_end(w, EXPIRED, "кончилась мана")
						continue
				if w.t >= w.dur:
					stats.expired += 1
					_end(w, EXPIRED, "время вышло")
					continue
				w.hum_t -= delta
				if w.hum_t <= 0.0:
					w.hum_t = HUM_EVERY
					Audio.play_sfx("ward_hum", a.global_position, -14.0 if a.is_player else -20.0, 0.03)
				if w.fx != null and is_instance_valid(w.fx):
					w.fx.set_state(w.frac(), w.t / maxf(0.1, w.dur), w.layers_left)

static func _end(w: Ward, st: int, why: String) -> void:
	if not (w.live() or w.state == PREPARING):
		return
	var a = w.owner()
	w.state = st
	w.reason = why
	w.ended_ms = Time.get_ticks_msec()
	if a != null:
		lock_until[w.owner_id] = Time.get_ticks_msec() + int(global_lock(a) * 1000.0)
		if a.is_player:
			var col := Color(1.0, 0.55, 0.45) if st == BROKEN else Color(0.75, 0.85, 1.0)
			Events.notify.emit("%s: %s" % [DBWards.stage(w.stage).name, why], col)
	if st == BROKEN:
		stats.broken += 1
		if a != null:
			Audio.play_sfx("ward_break", a.global_position, 0.0 if a.is_player else -5.0)
			BarrierFX.shatter(a, w.stage)
	_clear_fx(w)

static func _clear_fx(w: Ward) -> void:
	if w != null and w.fx != null and is_instance_valid(w.fx):
		var fx: Node = w.fx
		if fx.get_parent() != null:
			fx.get_parent().remove_child(fx)     # gone at once, not at the end of the frame
		fx.queue_free()
	if w != null:
		w.fx = null

## End a barrier on purpose (tests, scene logic).
static func dispel(a, why := "рассеян") -> void:
	var w := of(a)
	if w != null:
		_end(w, BROKEN, why)

# ------------------------------------------------------------------ hits
## Damage class of a hit for the barrier table.
static func ward_class(info: Dictionary) -> String:
	var proj := str(info.get("proj", ""))
	var dtype := str(info.get("dtype", "slash"))
	if proj in ["bullet", "pellet"] and (float(info.get("armor_pen", 0.0)) > 0.0 or info.get("boosted", false) or str(info.get("ammo", "")).begins_with("ap")):
		return "special"
	if info.get("blast", false):
		return "explosion"            # the blast of a shell (Projectile splash), not its fire
	if proj == "plasma" or dtype == "plasma":
		return "plasma"
	if info.get("proc", false) and float(info.get("knock", 0.0)) >= 2.0 and proj == "":
		return "explosion"
	match BodyArmor.dmg_class(info):
		"arrow":
			return "arrow"
		"ball":
			return "ball"
		"bullet":
			return "bullet"
		"energy":
			return "energy"
		"magic":
			return "magic"
		"element":
			return "element"
		"blunt":
			return "blunt"
	return "blade"

## Attacks a barrier never stops (§9 V, §19): anti-magic, titans, cataclysms, divine wrath.
static func unblockable(info: Dictionary, src) -> String:
	if info.get("unblockable", false) or info.get("antimagic", false):
		return "антимагия"
	if info.get("cat_hit", false) or str(info.get("tier", "")) == "ultimate":
		return "катаклизм"
	if src != null and is_instance_valid(src):
		if str(src.get_meta("boss_cat", "")) == "titan":
			return "удар титана"
		if src.has_meta("wm_divine"):
			return "божественная кара"
		if src.statuses.has("wm_antimagic"):
			return "антимагия"
	return ""

## Which live barrier covers `t` against this hit: its own, or a guardian's sphere of an ally.
static func cover_of(t) -> Ward:
	var w := active(t)
	if w != null:
		return w
	if wards.size() <= 0:
		return null
	for k in wards:
		var g: Ward = wards[k]
		if not g.live():
			continue
		var o = g.owner()
		if o == null or o == t or not has_p(o, "bw_p_guardian"):
			continue
		if AbilityExec.is_ally(o, t) and o.global_position.distance_to(t.global_position) <= GUARD_R:
			return g
	return null

## Called by Actor.take_damage before anything else touches the hit.
## Returns the damage that gets past the barrier.
static func absorb(t, info: Dictionary, amount: float, from_dir: Vector3) -> float:
	if amount <= 0.0 or wards.is_empty() or info.get("ward_done", false):
		return amount
	var w := cover_of(t)
	if w == null:
		return amount
	var o = w.owner()
	if o == null:
		return amount
	info.ward_done = true             # one barrier pass per hit (no double absorption)
	var src = info.get("src")
	var ub := unblockable(info, src)
	if ub != "":
		stats.unblockable += 1
		_text(t, "Сквозь барьер: %s" % ub, Color(1.0, 0.55, 0.5))
		return amount
	var cls := ward_class(info)
	var st_i := w.stage - 1
	var cover := float(DBWards.COVER.get(cls, [0.0, 0.0, 0.0, 0.0, 0.0])[st_i])
	if cls in ["energy", "plasma"] and has_p(o, "bw_p_energy"):
		cover = minf(1.0, cover + 0.25)
	if cover <= 0.0:
		return amount
	var caught := amount * cover
	var bypass := amount - caught
	var ab := caught * w.absorb
	var leak := caught - ab
	var drain := ab * float(DBWards.DRAIN.get(cls, 1.0))
	var src_b = info.get("src")
	if src_b != null and is_instance_valid(src_b) and src_b.has_meta("ward_breaker"):
		drain *= 1.5           # a rival / hunter who learnt to break barriers
	if has_p(o, "bw_p_stable") and drain < w.hp_max * 0.06:
		drain *= 0.6
	var overflow := 0.0
	var breaking := drain >= w.hp
	if breaking:
		var f := w.hp / maxf(0.001, drain)
		if has_p(o, "bw_p_lastlayer") and not w.last_layer:
			w.last_layer = true          # «Последний слой»: the finishing blow's rest is caught too, once
			stats.last_layer += 1
			_text(t, "Последний слой!", Color(1.0, 0.9, 0.6))
		else:
			overflow = ab * (1.0 - f)
			ab -= overflow
		drain = w.hp
	var layer_size := w.hp_max / maxf(1.0, float(w.layers))
	var before := w.hp
	w.hp = maxf(0.0, w.hp - drain)
	w.hits += 1
	w.absorbed += ab
	absorbed_by[w.owner_id] = float(absorbed_by.get(w.owner_id, 0.0)) + ab
	stats.hits += 1
	stats.absorbed += ab
	stats.bypassed += bypass
	stats.leaked += leak
	stats.overflow += overflow
	stats.by_class[cls] = int(stats.by_class.get(cls, 0)) + 1
	info.ward_absorbed = ab
	info.ward_stage = w.stage
	if t != o:
		stats.guarded += 1
	# practice: absorbing teaches (capped per barrier)
	if o.data != null and w.xp_given < 60.0:
		var gx := minf(60.0 - w.xp_given, ab / 4.0)
		w.xp_given += gx
		DBWards.add_xp(o.data, gx)
	# where it struck the surface
	var hp_pt: Vector3 = info.hit_pos if info.get("hit_pos") is Vector3 else t.chest() + (from_dir if from_dir.length() > 0.1 else t.facing) * 0.9
	var nrm: Vector3 = (hp_pt - t.chest())
	nrm = nrm.normalized() if nrm.length() > 0.05 else (from_dir if from_dir.length() > 0.1 else t.facing)
	BarrierFX.hit(w, hp_pt, nrm, ab, w.frac())
	Audio.play_sfx("ward_hit", hp_pt, -4.0 if o.is_player else -9.0, 0.15)
	# a layer of the celestial reflector gives way: a reactive wave
	if w.layers > 1:
		var left_layers := int(ceilf(w.hp / maxf(1.0, layer_size) - 0.001))
		if left_layers < w.layers_left and w.hp > 0.0:
			w.layers_left = left_layers
			_wave(o, w)
	if w.hp > 0.0:
		if w.state == ACTIVE and w.frac() < 0.5:
			w.state = DAMAGED
		if has_p(o, "bw_p_restore") and not w.restored and w.frac() < 0.35 and o.mana >= 20.0:
			w.restored = true          # «Восстановление оболочки»: once per barrier, for mana
			o.mana -= 20.0
			w.hp = minf(w.hp_max, w.hp + w.hp_max * 0.25)
			stats.restored += 1
			_text(t, "Оболочка восстановлена", Color(0.6, 0.95, 1.0))
		if not w.warned and w.frac() < 0.25:
			w.warned = true
			Audio.play_sfx("ward_crack", o.global_position, -2.0 if o.is_player else -8.0)
			if o.is_player:
				Events.notify.emit("Барьер на исходе: %d%% прочности!" % roundi(w.frac() * 100.0), Color(1.0, 0.6, 0.35))
	else:
		_end(w, BROKEN, "разрушен (%d попаданий)" % w.hits)
	# a ricochet off the mirror surface (never aimed, never again)
	var kind := str(info.get("proj", ""))
	if before > 0.0 and w.rico > 0.0 and kind in RICO_KINDS and not info.get("ricochet", false) and randf() < w.rico:
		_ricochet(o, info, hp_pt, nrm, kind, amount)
	return bypass + leak + overflow

static func _ricochet(o, info: Dictionary, at: Vector3, nrm: Vector3, kind: String, amount: float) -> void:
	var src = info.get("src")
	var incoming: Vector3 = (at - src.chest()).normalized() if src != null and is_instance_valid(src) else -nrm
	var out := incoming - 2.0 * incoming.dot(nrm) * nrm
	if out.dot(nrm) < 0.15:
		out = (out + nrm * 0.6).normalized()
	# a random deviation: the bullet flies off into space, it is not steered at anyone — and never
	# straight back along its own line either (a head-on hit would mirror it into the shooter)
	out = out.rotated(Vector3.UP, deg_to_rad(randf_range(8.0, 35.0) * (1.0 if randf() < 0.5 else -1.0)))
	out.y = clampf(out.y + randf_range(-0.12, 0.25), -0.25, 0.6)
	out = out.normalized()
	var inf := {"amount": amount * 0.4, "dtype": str(info.get("dtype", "pierce")), "melee": false, "knock": 0.5, "ricochet": true,
		"no_crit": true, "wera": info.get("wera", 3), "src": o}
	var spd := 60.0 if kind in ["bullet", "pellet"] else 40.0
	Projectile.spawn(o, at + nrm * 0.35, out * spd, inf, kind, {"range": 14.0})
	stats.ricochets += 1
	var w := of(o)
	if w != null:
		w.ricochets += 1
	Audio.play_sfx("ward_ricochet", at, -3.0 if o.is_player else -8.0, 0.2)
	VFX.beam(at, at + out * 2.2, Color(1.0, 0.92, 0.6), 0.12, 0.03)

## The celestial reflector's reactive wave when a layer gives way: pushes attackers back.
static func _wave(o, w: Ward) -> void:
	stats.waves += 1
	VFX.shock(o.global_position + Vector3(0, 0.5, 0), 4.5, Color(1.0, 0.9, 0.55), 0.45)
	for t in AbilityExec.enemies_in(o, o.global_position, 4.5):
		if t.kind == "boss":
			continue
		var away: Vector3 = t.global_position - o.global_position
		away.y = 0
		t.knockback = (away.normalized() if away.length() > 0.1 else o.facing) * 7.0 / maxf(1.0, t._scale())
		t.apply_status("stun", 0.4)
	_text(o, "Слой отражателя пал — волна!", Color(1.0, 0.9, 0.55))

static func _text(a, s: String, c: Color) -> void:
	var k := str(a.actor_id) + s.substr(0, 8)
	var now := Time.get_ticks_msec()
	if now - int(_txt_ms.get(k, 0)) < 900:
		return
	_txt_ms[k] = now
	VFX.text(a.chest() + Vector3(0, 0.7, 0), s, c, 0.9)

## Ricochets never hurt townsfolk or anyone in a peaceful town (Projectile asks this).
static func ricochet_spares(a) -> bool:
	if a is NPC and str(a.role) in ["villager", "trader", "healer", "witness", "guard"]:
		return true
	return CityPeace.inst != null and CityPeace.inst.in_peace_zone(a.global_position)

# ------------------------------------------------------------------ UI helpers
## {state, name, frac, hp, hp_max, t_left, stage} of a caster's barrier for the HUD.
static func hud_info(a) -> Dictionary:
	var w := of(a)
	if w == null:
		return {}
	var cd := 0.0
	if a.get("skill_cd") != null:
		cd = float(a.skill_cd.get(w.ab, 0.0))
	var d := {"state": state_of(a), "name": DBWards.stage(w.stage).name, "stage": w.stage, "frac": w.frac(), "hp": w.hp, "hp_max": w.hp_max,
		"t_left": maxf(0.0, w.dur - w.t), "reason": w.reason, "lock": maxf(0.0, (int(lock_until.get(w.owner_id, 0)) - Time.get_ticks_msec()) / 1000.0),
		"cd": cd, "since_end": (Time.get_ticks_msec() - w.ended_ms) / 1000.0 if w.ended_ms > 0 else 999.0}
	return d

## The HUD chip for a caster's barrier: [text, colour] or [] when there is nothing to show.
##   Активен/Повреждён: «Барьер II 64% · 5 с»; подготовка; after the end the reason
##   for 3 s («разрушен», «время вышло», «антимагия»), then the pause and the cool-down.
static func hud_chip(a) -> Array:
	var i := hud_info(a)
	if i.is_empty():
		return []
	var roman: String = ["", "I", "II", "III", "IV", "V"][clampi(int(i.stage), 1, 5)]
	var col: Color = BarrierFX.COLORS[clampi(int(i.stage), 1, 5) - 1]
	match int(i.state):
		ACTIVE, DAMAGED:
			var c2 := col if float(i.frac) >= 0.25 else Color(1.0, 0.45, 0.3)
			return ["Барьер %s %d%% · %d с" % [roman, roundi(float(i.frac) * 100.0), ceili(float(i.t_left))], c2]
		PREPARING:
			return ["Барьер %s: подготовка" % roman, col]
	if float(i.since_end) < 3.0 and str(i.reason) != "":
		return ["Барьер: %s" % str(i.reason), Color(1.0, 0.6, 0.45) if int(i.state) == BROKEN else Color(0.75, 0.82, 0.95)]
	if float(i.lock) > 0.0:
		return ["Барьер: пауза %d с" % ceili(float(i.lock)), Color(0.6, 0.66, 0.78)]
	if float(i.cd) > 0.0:
		return ["Барьер %s: КД %d с" % [roman, ceili(float(i.cd))], Color(0.6, 0.66, 0.78)]
	return []
