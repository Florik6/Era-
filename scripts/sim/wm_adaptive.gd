class_name WMAdaptive
extends Node
## WORLD MIND 2.0 §17 — how a special foe stands up to a hero who kills bosses
## in two blows, WITHOUT multiplying its health:
##
##  * shield      — a limited, breakable barrier (¼ of health). When it breaks
##                  the foe is stunned and open; it can be raised again only
##                  twice, after a cooldown and a telegraphed, interruptible
##                  channel;
##  * resist      — partial adaptation: after the hero has dealt a third of its
##                  health with one element, that element is resisted a little
##                  more (+15 % per step, at most 45 %; 25 % if scouted).
##                  Never immunity;
##  * anti_magic  — a telegraphed field (1,5 s warning, 7 m): for 4 s spells
##                  inside are silenced and magic hurts the foe at half. The
##                  hero can step out. 16 s cooldown;
##  * staff_aware — it knows the mythic staff: a counterspell (1 s cast, 12 s
##                  cooldown) that breaks the pending time echoes and silences
##                  for 2 s — only if the hero stays within 12 m;
##  * mobile      — side-steps (a physical dash, never a blink) when the hero
##                  aims at it from range; 5 s cooldown;
##  * telegraph   — every 9 s a marked area blow at the hero's position
##                  (1,4 s warning, capped at 30 % of the hero's health);
##  * objective   — three pylons feed it: while any stands it takes 40 % less
##                  damage and its shield regenerates. The hero must reach
##                  and break them;
##  * yield       — at a quarter of its health it gives up the fight.

const MECH_TEXT := {
	"shield": "Ограниченный щит (¼ здоровья): разбивается, после чего противник оглушён. Восстановить его можно лишь дважды — долгой подготовкой, которую можно сорвать.",
	"resist": "Приспосабливается к стихии, которой его бьют чаще всего — частично, без неуязвимости.",
	"anti_magic": "Антимагическое поле с предупреждением: заклинания внутри не работают 4 с, магия бьёт вдвое слабее. Из поля можно выйти.",
	"staff_aware": "Знает мифические посохи: контрзаклинанием рвёт эхо времени и ненадолго лишает магии — если стоять рядом.",
	"mobile": "Подвижен: уходит в сторону от выстрелов и заклинаний издалека.",
	"telegraph": "Тяжёлые удары по площади с заметным предупреждением.",
	"objective": "Его питают три пилона: пока они стоят, он получает меньше урона и восстанавливает щит.",
}
const MAGIC_TYPES := ["fire", "ice", "lightning", "dark", "time", "energy", "light", "arcane", "earth", "air", "holy", "nature", "poison"]

static var stats := {"shield_breaks": 0, "shield_recharges": 0, "recharge_interrupted": 0, "adapted": 0, "anti_magic": 0, "counterspells": 0,
	"dodges": 0, "telegraphs": 0, "pylons_broken": 0, "yields": 0}

var a
var mech: Array = []
var scouted := false
var opts := {}
var engaged := false

# shield
var shield_max := 0.0
var shield_charges := 2
var shield_cd := 0.0
var shield_broken := false
var channel_t := 0.0
var channel_dmg := 0.0
# resist
var dealt_by_type := {}
var adapted := {}
var resist_cap := 0.45
# anti-magic
var am_cd := 10.0
var am_warn := 0.0
var am_active := 0.0
const AM_R := 7.0
# staff awareness
var cs_cd := 6.0
var cs_cast := 0.0
var staff_said := false
# mobility
var dodge_cd := 3.0
# telegraph
var tg_cd := 6.0
var tg_pending: Array = []
# objective
var pylons: Array = []
var yielded := false
var _t := 0.0
var _dmg_hook: Callable

func has(m: String) -> bool:
	return m in mech

func setup(actor, mechs: Array, was_scouted: bool, o: Dictionary) -> void:
	a = actor
	mech = mechs.duplicate()
	scouted = was_scouted
	opts = o
	if scouted:
		resist_cap = 0.25
	if has("shield"):
		shield_max = a.max_hp * 0.25
		a.shield_hp = shield_max
		a.apply_status("magic_shield", 9999.0, {})
	a.set_meta("wm_adaptive", true)
	if bool(opts.get("yield", false)):
		a.set_meta("duel_yield", true)      # a duel to the yield: one blow cannot kill before he gives up

func _ready() -> void:
	_dmg_hook = _on_damaged
	Events.actor_damaged.connect(_dmg_hook)
	if has("objective"):
		call_deferred("_place_pylons")

func _exit_tree() -> void:
	if Events.actor_damaged.is_connected(_dmg_hook):
		Events.actor_damaged.disconnect(_dmg_hook)
	for p in pylons:
		if is_instance_valid(p):
			p.queue_free()

func pl():
	return Game.world.player if Game.world != null else null

func _on_damaged(target, amount: float, src, dtype: String) -> void:
	if target != a or a == null or not is_instance_valid(a):
		return
	var s = src
	if s != null and is_instance_valid(s) and s.get("owner_actor") != null and is_instance_valid(s.owner_actor):
		s = s.owner_actor
	if channel_t > 0.0:
		channel_dmg += amount
		if channel_dmg >= a.max_hp * 0.06:
			channel_t = 0.0
			stats.recharge_interrupted += 1
			VFX.text(a.chest() + Vector3(0, 0.9, 0), "Подготовка щита сорвана!", Color(1.0, 0.9, 0.5), 0.9)
			a.apply_status("stun", 1.2)
	if s != pl():
		return
	engaged = true
	if has("resist") and dtype in MAGIC_TYPES + ["slash", "pierce", "blunt"]:
		dealt_by_type[dtype] = float(dealt_by_type.get(dtype, 0.0)) + amount
		var step: int = int(float(dealt_by_type[dtype]) / maxf(1.0, a.max_hp * 0.33))
		var want: float = minf(resist_cap, 0.15 * float(step))
		if want > float(adapted.get(dtype, 0.0)) + 0.001:
			var add: float = want - float(adapted.get(dtype, 0.0))
			adapted[dtype] = want
			a.resist[dtype] = float(a.resist.get(dtype, 0.0)) + add
			stats.adapted += 1
			VFX.text(a.chest() + Vector3(0, 1.0, 0), "Приспосабливается: %s −%d %%" % [_dname(dtype), roundi(want * 100.0)], Color(0.8, 0.8, 1.0), 0.8)
	# the counterspell answers the mythic staff
	if has("staff_aware") and cs_cd <= 0.0 and cs_cast <= 0.0 and str(s.weapon().get("mythic", "")) != "" and s.weapon_cat() == "staff":
		cs_cast = 1.0
		VFX.telegraph(a.global_position, 12.0, 1.0, Color(0.6, 0.5, 1.0))
		VFX.text(a.chest() + Vector3(0, 1.0, 0), "Контрзаклинание…", Color(0.7, 0.6, 1.0), 0.9)

static func _dname(dt: String) -> String:
	return {"fire": "огонь", "ice": "лёд", "lightning": "молния", "dark": "тьма", "time": "время", "energy": "энергия", "light": "свет", "arcane": "тайная магия",
		"slash": "рубящий", "pierce": "колющий", "blunt": "дробящий", "earth": "земля", "air": "воздух", "poison": "яд"}.get(dt, dt)

func _process(dt: float) -> void:
	if a == null or not is_instance_valid(a) or a.is_dead:
		queue_free()
		return
	var p = pl()
	if p == null or p.is_dead:
		return
	# yields wherever the blow came from (even from afar, before it «engaged»)
	if bool(opts.get("yield", false)) and not yielded and a.hp < a.max_hp * 0.25:
		_yield()
		return
	if yielded:
		return                              # he gave up: no more shields, counterspells or telegraphs
	if Game.world != null and Game.world.ui != null and Game.world.ui.is_open():
		return
	var d: float = a.global_position.distance_to(p.global_position)
	if not engaged:
		engaged = d < 22.0 and a.aggro.has(p.actor_id)
		if not engaged:
			return
	_t += dt
	if has("staff_aware") and not staff_said and str(p.weapon().get("mythic", "")) != "":
		staff_said = true
		VFX.text(a.chest() + Vector3(0, 1.2, 0), "«%s»… Я знаю, на что он способен." % str(p.weapon().get("name", "Посох")), Color(0.85, 0.75, 1.0), 1.0)
	_tick_shield(dt)
	_tick_anti_magic(dt, p, d)
	_tick_counterspell(dt, p, d)
	_tick_mobile(dt, p, d)
	_tick_telegraph(dt, p)
	_tick_objective(dt)

# ------------------------------------------------------------------ shield
func _tick_shield(dt: float) -> void:
	if not has("shield"):
		return
	if not shield_broken and a.shield_hp <= 0.0:
		shield_broken = true
		shield_cd = 20.0
		stats.shield_breaks += 1
		a.statuses.erase("magic_shield")
		a.apply_status("stun", 2.5)
		a.apply_status("vulnerable", 3.0)
		VFX.burst(a.chest(), Color(0.6, 0.8, 1.0), 24, 0.35)
		VFX.text(a.chest() + Vector3(0, 1.0, 0), "Щит разбит!", Color(0.6, 0.85, 1.0), 1.1)
	if shield_broken:
		if channel_t > 0.0:
			channel_t -= dt
			if channel_t <= 0.0:
				shield_broken = false
				a.shield_hp = shield_max * 0.6
				a.apply_status("magic_shield", 9999.0, {})
				stats.shield_recharges += 1
				VFX.text(a.chest() + Vector3(0, 1.0, 0), "Щит восстановлен", Color(0.6, 0.85, 1.0), 0.9)
			return
		shield_cd -= dt
		if shield_cd <= 0.0 and shield_charges > 0:
			shield_charges -= 1
			channel_t = 2.5
			channel_dmg = 0.0
			shield_cd = 20.0
			VFX.telegraph(a.global_position, 2.0, 2.5, Color(0.5, 0.75, 1.0))
			VFX.text(a.chest() + Vector3(0, 1.0, 0), "Собирает щит — сорвите!", Color(0.6, 0.85, 1.0), 0.9)
	elif has("objective") and _pylons_up() > 0 and a.shield_hp < shield_max:
		a.shield_hp = minf(shield_max, a.shield_hp + shield_max * 0.02 * dt)

# ------------------------------------------------------------------ anti-magic
func _tick_anti_magic(dt: float, p, d: float) -> void:
	if not has("anti_magic"):
		return
	if am_active > 0.0:
		am_active -= dt
		if d <= AM_R:
			p.apply_status("silenced", 0.6)
		if am_active <= 0.0:
			a.statuses.erase("wm_antimagic")
		return
	if am_warn > 0.0:
		am_warn -= dt
		if am_warn <= 0.0:
			am_active = 4.0
			stats.anti_magic += 1
			var vuln := {}
			for t in MAGIC_TYPES:
				vuln[t] = -0.5
			a.apply_status("wm_antimagic", 4.0, {"vuln": vuln})
			VFX.shock(a.global_position, AM_R, Color(0.55, 0.45, 0.9), 0.6)
		return
	am_cd -= dt
	if am_cd <= 0.0:
		am_cd = 16.0
		am_warn = 1.5
		VFX.telegraph(a.global_position, AM_R, 1.5, Color(0.55, 0.45, 0.9))
		VFX.text(a.chest() + Vector3(0, 1.0, 0), "Антимагия! Выйдите из круга", Color(0.75, 0.65, 1.0), 1.0)

func anti_magic_active() -> bool:
	return am_active > 0.0

# ------------------------------------------------------------------ counterspell
func _tick_counterspell(dt: float, p, d: float) -> void:
	if not has("staff_aware"):
		return
	if cs_cast > 0.0:
		cs_cast -= dt
		if cs_cast <= 0.0:
			cs_cd = 12.0
			if d <= 12.0:
				stats.counterspells += 1
				var n: int = p._echo_queue.size()
				p._echo_queue.clear()
				p.apply_status("silenced", 2.0)
				VFX.beam(a.chest(), p.chest(), Color(0.6, 0.5, 1.0), 0.3, 0.1)
				VFX.text(p.chest() + Vector3(0, 0.9, 0), "Эхо разорвано (%d)" % n if n > 0 else "Магия подавлена", Color(0.7, 0.6, 1.0), 0.9)
			else:
				VFX.text(a.chest() + Vector3(0, 1.0, 0), "Контрзаклинание мимо", Color(0.7, 0.7, 0.8), 0.8)
		return
	cs_cd -= dt

# ------------------------------------------------------------------ mobility
func _tick_mobile(dt: float, p, d: float) -> void:
	if not has("mobile"):
		return
	dodge_cd -= dt
	if dodge_cd > 0.0 or d < 6.0 or d > 30.0 or a.statuses.has("stun"):
		return
	var to_me: Vector3 = (a.global_position - p.global_position)
	to_me.y = 0
	if to_me.length() < 0.1:
		return
	var aiming: bool = p.facing.dot(to_me.normalized()) > 0.92
	var casting: bool = not p.act.is_empty() and str(p.act.get("name", "")) in ["spell", "shoot", "attack"]
	if aiming and (casting or randf() < 0.15):
		var side: Vector3 = to_me.normalized().cross(Vector3.UP) * (1.0 if randf() < 0.5 else -1.0)
		if a.has_method("dash_to") and a.dash_to(side, 4.0, 0.35, "step"):
			dodge_cd = 5.0
			stats.dodges += 1

# ------------------------------------------------------------------ telegraphed area blows
func _tick_telegraph(dt: float, p) -> void:
	if not has("telegraph"):
		return
	for i in range(tg_pending.size() - 1, -1, -1):
		var tp: Dictionary = tg_pending[i]
		tp.t = float(tp.t) - dt
		if float(tp.t) <= 0.0:
			tg_pending.remove_at(i)
			_area_blow(tp.pos, p)
	tg_cd -= dt
	if tg_cd <= 0.0 and not a.statuses.has("stun"):
		tg_cd = 9.0
		var pos: Vector3 = p.global_position
		tg_pending.append({"pos": pos, "t": 1.4})
		stats.telegraphs += 1
		VFX.telegraph(pos, 3.0, 1.4, Color(1.0, 0.35, 0.2))

func _area_blow(pos: Vector3, p) -> void:
	VFX.explosion(pos, 3.0, Color(1.0, 0.5, 0.3))
	var amt: float = 14.0 + 3.5 * float(a.level)
	if p.global_position.distance_to(pos) <= 3.0:
		amt = minf(amt, p.max_hp * 0.3)
		Combat.deal(a, p, {"amount": amt, "dtype": "blunt", "src": a, "telegraphed": true})

# ------------------------------------------------------------------ objective: pylons
func _place_pylons() -> void:
	if a == null or not is_instance_valid(a) or Game.world == null:
		return
	var c: Vector3 = a.global_position
	for i in 3:
		var ang: float = TAU * float(i) / 3.0 + 0.4
		var pos: Vector3 = c + Vector3(cos(ang), 0, sin(ang)) * 11.0
		pos.y = Game.world.ground_height(pos)
		var o := EventObject.new()
		o.kind = "machine"
		o.label = "Разрушить пилон"
		o.interact_radius = 3.0
		var me := self
		o.on_use = func(_who = null): me._pylon_broken(o)
		Game.world.poi_root.add_child(o)
		o.global_position = pos
		o.set_meta("wm_pylon", true)
		pylons.append(o)
		VFX.beam(pos + Vector3(0, 1.2, 0), a.chest(), Color(0.6, 0.9, 1.0), 1.0, 0.06)
	a.apply_status("wm_pylons", 9999.0, {"mods": {"taken_pct": -0.4}})

func _pylon_broken(o) -> void:
	stats.pylons_broken += 1
	VFX.explosion(o.global_position, 1.6, Color(0.6, 0.9, 1.0))
	VFX.text(o.global_position + Vector3(0, 1.6, 0), "Пилон разрушен (%d/3)" % (3 - _pylons_up()), Color(0.6, 0.9, 1.0), 0.9)
	if _pylons_up() == 0 and a != null and is_instance_valid(a):
		a.statuses.erase("wm_pylons")
		a._recalc_buffs()
		a.apply_status("stun", 2.0)
		VFX.text(a.chest() + Vector3(0, 1.0, 0), "Пилоны пали — защита рухнула!", Color(0.6, 0.9, 1.0), 1.0)

func _pylons_up() -> int:
	var n := 0
	for o in pylons:
		if is_instance_valid(o) and not o.used:
			n += 1
	return n

func _tick_objective(_dt: float) -> void:
	if not has("objective") or pylons.is_empty():
		return
	if int(_t * 2.0) % 6 == 0:
		for o in pylons:
			if is_instance_valid(o) and not o.used:
				VFX.beam(o.global_position + Vector3(0, 1.2, 0), a.chest(), Color(0.6, 0.9, 1.0), 0.12, 0.04)

# ------------------------------------------------------------------ yield
func _yield() -> void:
	yielded = true
	stats.yields += 1
	a.remove_meta("duel_yield")
	a.aggro.clear()
	a.act = {}
	if a.has_method("start_yield"):
		a.start_yield()
	if WorldMind.inst != null and WorldMind.inst.cores != null:
		WorldMind.inst.cores.trial_yielded(a)
