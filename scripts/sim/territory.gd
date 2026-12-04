class_name Territory
extends Node
## FACTIONS & RIFTS §7 — control points are fought for, not just stood on.
##  * approaching a point that is not yours brings out its garrison (the
##    owner's soldiers, or bandits on a no-man's point); stepping into the
##    ring is an attack — they fight back and capture is blocked while they live;
##  * capture: stand in the ring with no enemies near (CAP_TIME s), then HOLD
##    it for HOLD_TIME s against a counter-attack wave without leaving the zone
##    (leave it for too long or die → the capture is broken);
##  * a held point pays (daily gold, organization reputation, the combat
##    bonuses of factions.player_bonus) and gets an allied garrison;
##  * the former owner comes back to retake it: a real squad when the hero is
##    near (it captures the ring if nobody defends it), an abstract fight when
##    the hero is far away; bots nearby take a side in these fights;
##  * the hero can hold only a limited number of points (2 + rank in the
##    organization); a point can be abandoned to free a slot.

const CAP_TIME := 8.0
const HOLD_TIME := 30.0
const HOLD_R := 12.0
const OUT_MAX := 10.0
const RETAKE_MIN := 300.0
const RETAKE_MAX := 540.0
const RETAKE_HOLD := 10.0

static var inst: Territory = null

var world
var d := {}                 # persistent: held, cleared, stats, last_day
var rt := {}                # pid -> runtime conflict state (not saved)
var _t := 0.0
var _limit_said := {}

func setup(w) -> void:
	world = w
	inst = self
	if Game.mode != "world":
		return
	if not Game.world_state.has("territory"):
		Game.world_state["territory"] = {}
	d = Game.world_state.territory
	for k in ["held", "cleared"]:
		if not d.has(k):
			d[k] = {}
	if not d.has("stats"):
		d["stats"] = {"captured": 0, "lost": 0, "defended": 0, "broken": 0}
	if not d.has("last_day"):
		d["last_day"] = Game.day()
	# older saves: points the hero already owns count as held
	for pid in world.factions.points.keys():
		if world.factions.points[pid].get("owner", "") == "player" and not d.held.has(pid):
			d.held[pid] = {"prev": "", "retake_t": randf_range(RETAKE_MIN, RETAKE_MAX), "day": Game.day()}

func save_state() -> void:
	if Game.mode == "world":
		Game.world_state.territory = d

# ------------------------------------------------------------------ helpers
func pl():
	return world.player

func claimer() -> String:
	var m: String = world.factions.member_of()
	return m if m != "" else "player"

func limit() -> int:
	var m: String = world.factions.member_of()
	return 2 + (world.factions.rank(m) if m != "" else 0)

## Points this hero took and still holds (for its own side).
func held() -> Array:
	var out: Array = []
	var cl := claimer()
	for pid in d.held.keys():
		var o: String = world.factions.point_owner(pid)
		if o == cl or o == "player":
			out.append(pid)
	return out

func point_name(pid: String) -> String:
	return str(world.factions.points.get(pid, {}).get("name", "Точка"))

func owner_name(o: String) -> String:
	if o == "player":
		return "вы"
	if o == "":
		return "никто (бандиты)"
	return str(DBEras.faction(o).get("name", o))

func point_pos(pid: String) -> Vector3:
	var n = world.poi_nodes.get(pid) if world.get("poi_nodes") != null else null
	if n != null and is_instance_valid(n):
		return n.global_position
	return world.factions._poi_pos(pid)

func lvl() -> int:
	return world.spawner.level_near_player(0)

func _ring_pos(c: Vector3, r0: float, r1: float) -> Vector3:
	var a := randf() * TAU
	var r := randf_range(r0, r1)
	var p := c + Vector3(cos(a) * r, 0, sin(a) * r)
	p.y = world.ground_height(p) + 0.2
	return p

func _r(pid: String) -> Dictionary:
	if not rt.has(pid):
		rt[pid] = {"phase": "", "progress": 0.0, "hold_t": 0.0, "out_t": 0.0, "defenders": [], "wave": [], "reinf": false,
			"garrison": [], "retake": [], "retake_f": "", "retake_hold": 0.0, "bots": [], "warned": false, "owner_seen": ""}
	return rt[pid]

static func _alive(arr: Array) -> Array:
	var out: Array = []
	for a in arr:
		if a != null and is_instance_valid(a) and not a.is_dead:
			out.append(a)
	return out

func _alive_near(arr: Array, c: Vector3, r: float) -> int:
	var n := 0
	for a in _alive(arr):
		if a.global_position.distance_to(c) < r:
			n += 1
	return n

## A unit of side `fid` ("" = bandits of the era).
func _unit(fid: String, role: String, p: Vector3, level: int):
	if fid != "" and fid != "player" and not DBEras.faction(fid).is_empty():
		return world.spawner.spawn_soldier(fid, role, p, level)
	var era_d: Dictionary = DBEras.era(Profile.current_era)
	var bandits: Array = era_d.enemies.filter(func(x): return DBActors.ENEMIES[x].team == "bandit")
	if bandits.is_empty():
		bandits = era_d.enemies
	bandits = world.spawner.suitable(bandits)
	if bandits.is_empty():
		return null
	return world.spawner.spawn_enemy(bandits[randi() % bandits.size()], p, level)

func _hostile_to_hero(a, secs := 600.0) -> void:
	if a != null and is_instance_valid(a) and pl() != null:
		a.add_aggro(pl(), secs)

# ------------------------------------------------------------------ per-point tick (called by the cp Poi)
func tick_point(poi, delta: float, dist: float) -> void:
	var pid: String = poi.data.id
	var r := _r(pid)
	var owner_f: String = world.factions.point_owner(pid)
	var cl := claimer()
	var c: Vector3 = poi.global_position
	if r.owner_seen != owner_f:
		r.owner_seen = owner_f
		poi._update_flag()
	if owner_f == cl or (owner_f == "player"):
		_tick_owned(poi, pid, r, delta, dist)
		return
	# --- not ours: garrison, assault, hold
	if r.phase == "" and dist < 50.0 and _alive(r.defenders).is_empty() and Game.day() - int(d.cleared.get(pid, -99)) >= 1 and not r.get("spawned", false):
		_spawn_defenders(pid, r, owner_f, c)
	if dist > 90.0:
		if r.phase != "":
			_break(pid, r, "Вы ушли с точки — захват сорван.")
		_despawn_far(r, c)
		return
	if pl() == null or pl().is_dead:
		if r.phase == "hold" or r.phase == "assault":
			_break(pid, r, "Захват сорван.")
		return
	var defenders := _alive(r.defenders)
	# trespassing into the ring is an attack: the garrison fights back
	if dist < 14.0 and not r.warned and not defenders.is_empty():
		r.warned = true
		for a in defenders:
			_hostile_to_hero(a)
		if owner_f != "" and owner_f != "player":
			world.factions.add_rep(owner_f, -5.0, "нападение на точку")
		Events.notify.emit("Вы атакуете «%s» — защитники вступают в бой (%s)." % [point_name(pid), owner_name(owner_f)], Color(1.0, 0.6, 0.4))
	if r.phase == "hold":
		_tick_hold(poi, pid, r, delta, dist, owner_f)
		return
	if dist > 6.0:
		r.progress = maxf(0.0, r.progress - delta * 0.04)
		if r.progress <= 0.0:
			r.phase = ""
		return
	# in the ring
	if held().size() >= limit():
		if not _limit_said.get(pid, false):
			_limit_said[pid] = true
			Events.notify.emit("Предел удерживаемых точек: %d/%d. Оставьте одну из точек (окно точки или «Моя группировка»), чтобы захватить новую." % [held().size(), limit()], Color(1.0, 0.65, 0.4))
		return
	if _alive_near(defenders, c, 22.0) > 0:
		r.phase = "assault"
		return
	for a in Game.actors_near(c, 8.0):
		if not a.is_dead and a != pl() and Game.is_enemy(pl(), a):
			r.phase = "assault"
			return
	r.phase = "assault"
	var before: float = r.progress
	r.progress = minf(1.0, r.progress + delta / CAP_TIME)
	if int(r.progress * 10) != int(before * 10):
		VFX.text(c + Vector3(0, 3, 0), "Захват %d%%" % int(r.progress * 100), Color(0.6, 1.0, 0.6), 0.9)
	if r.progress >= 1.0:
		_start_hold(pid, r, owner_f, c)

func _spawn_defenders(pid: String, r: Dictionary, owner_f: String, c: Vector3) -> void:
	r.spawned = true
	r.warned = false
	var n := 3 + mini(2, world.spawner.era_progress_levels() / 3)
	var roles := ["infantry", "archer", "heavy", "infantry", "mage"]
	for i in n:
		var p := _ring_pos(c, 3.0, 8.0)
		var a = _unit(owner_f, roles[i % roles.size()], p, lvl())
		if a == null:
			continue
		if a.get("squad") != null and owner_f != "":
			a.squad = {"faction": owner_f, "order": "defend", "pos": c}
		a.set_meta("cp_defender", pid)
		r.defenders.append(a)

func _start_hold(pid: String, r: Dictionary, owner_f: String, c: Vector3) -> void:
	r.phase = "hold"
	r.hold_t = 0.0
	r.out_t = 0.0
	r.reinf = false
	Audio.play_sfx("capture")
	Events.banner.emit("Удержите точку!", "%s: продержитесь %d секунд в круге — %s идут отбивать её." % [point_name(pid), int(HOLD_TIME), "бандиты" if owner_f == "" else "«%s»" % owner_name(owner_f)], Color(1.0, 0.8, 0.4))
	_wave(pid, r, owner_f, c, 3 + mini(2, Profile.current_era / 2))

func _wave(pid: String, r: Dictionary, fid: String, c: Vector3, n: int) -> void:
	var from := _ring_pos(c, 26.0, 30.0)
	var roles := ["infantry", "heavy", "archer", "scout", "infantry"]
	for i in n:
		var p: Vector3 = from + Vector3(randf_range(-4, 4), 0, randf_range(-4, 4))
		p.y = world.ground_height(p) + 0.2
		var a = _unit(fid, roles[i % roles.size()], p, lvl())
		if a == null:
			continue
		if a.get("squad") != null and fid != "":
			a.squad = {"faction": fid, "order": "attack", "pos": c}
		_hostile_to_hero(a)
		a.set_meta("cp_wave", pid)
		r.wave.append(a)

func _tick_hold(poi, pid: String, r: Dictionary, delta: float, dist: float, owner_f: String) -> void:
	var c: Vector3 = poi.global_position
	if dist > HOLD_R:
		r.out_t += delta
		if int(r.out_t) != int(r.out_t - delta):
			Events.notify.emit("Вернитесь в круг точки! %d с" % int(ceilf(OUT_MAX - r.out_t)), Color(1.0, 0.5, 0.35))
		if r.out_t >= OUT_MAX:
			_break(pid, r, "Вы покинули точку — захват сорван.")
		return
	r.out_t = 0.0
	r.hold_t = minf(HOLD_TIME, r.hold_t + delta)
	if r.hold_t >= HOLD_TIME * 0.5 and not r.reinf:
		r.reinf = true
		_wave(pid, r, owner_f, c, 2)
		Events.notify.emit("Подкрепление врага идёт к точке!", Color(1.0, 0.6, 0.4))
	if r.hold_t >= HOLD_TIME:
		var near := 0
		for a in Game.actors_near(c, 10.0):
			if not a.is_dead and a != pl() and Game.is_enemy(pl(), a):
				near += 1
		if near == 0:
			_captured(poi, pid, r, owner_f)

func _captured(poi, pid: String, r: Dictionary, owner_f: String) -> void:
	var cl := claimer()
	r.phase = ""
	r.progress = 0.0
	r.spawned = false
	world.factions.capture_point(pid, cl, pl())
	d.held[pid] = {"prev": owner_f, "retake_t": randf_range(RETAKE_MIN, RETAKE_MAX), "day": Game.day()}
	d.cleared[pid] = Game.day()
	d.stats.captured = int(d.stats.get("captured", 0)) + 1
	poi._update_flag()
	Audio.play_sfx("capture")
	Events.banner.emit("Точка захвачена", "%s — теперь %s. Гарнизон займёт её; прежние хозяева попытаются вернуть её." % [point_name(pid), "ваша" if cl == "player" else "за «%s»" % owner_name(cl)], Color(0.4, 1.0, 0.5))
	# what is left of the counter-attack gives up and retreats
	var left := _alive(r.wave)
	for a in left:
		a.set_meta("cp_wave", "")
		a.aggro.erase(pl().actor_id)
		pl().aggro.erase(a.actor_id)
		if a.get("squad") != null and a.squad is Dictionary:
			a.squad = {}
		if a.get("brain") != null and a.brain.has_method("flee_from"):
			a.brain.flee_from(poi.global_position, 20.0)
		get_tree().create_timer(20.0, false).timeout.connect(func():
			if is_instance_valid(a) and not a.is_dead:
				a.queue_free())
	if not left.is_empty():
		Events.notify.emit("Остатки отряда отступают (%d)." % left.size(), Color(0.8, 1.0, 0.7))
	r.wave.clear()
	r.defenders.clear()

func _break(pid: String, r: Dictionary, msg: String) -> void:
	if r.phase == "":
		return
	r.phase = ""
	r.progress = 0.0
	r.hold_t = 0.0
	r.out_t = 0.0
	d.stats.broken = int(d.stats.get("broken", 0)) + 1
	Events.notify.emit(msg, Color(1.0, 0.5, 0.35))
	# the wave that came stays as the new garrison
	for a in _alive(r.wave):
		r.defenders.append(a)
	r.wave.clear()

func _despawn_far(r: Dictionary, c: Vector3) -> void:
	for k in ["defenders", "wave"]:
		var keep: Array = []
		for a in _alive(r[k]):
			if a.global_position.distance_to(c) > 140.0 or (pl() and pl().global_position.distance_to(c) > 140.0):
				a.queue_free()
			else:
				keep.append(a)
		r[k] = keep
	if _alive(r.defenders).is_empty():
		r.spawned = false

# ------------------------------------------------------------------ owned points: garrison + retake
func _tick_owned(poi, pid: String, r: Dictionary, delta: float, dist: float) -> void:
	var c: Vector3 = poi.global_position
	r.phase = ""
	r.progress = 0.0
	if not d.held.has(pid):
		return            # an organization point the hero did not take: the faction guards it itself
	if dist < 110.0 and _alive(r.garrison).is_empty() and not r.get("garrison_out", false):
		_spawn_garrison(pid, r, c)
	elif dist > 160.0:
		for a in _alive(r.garrison):
			a.queue_free()
		r.garrison.clear()
		r.garrison_out = false

func _spawn_garrison(pid: String, r: Dictionary, c: Vector3) -> void:
	r.garrison_out = true
	var m: String = world.factions.member_of()
	var n := 2 + (1 if m != "" and world.factions.rank(m) >= 2 else 0)
	for i in n:
		var p := _ring_pos(c, 2.5, 5.0)
		var a
		if m != "":
			a = world.spawner.spawn_soldier(m, ["infantry", "archer", "heavy"][i % 3], p, lvl())
		else:
			a = world.spawner.spawn_villager({"id": "", "owner": ""}, p, "guard")
			if a != null:
				a.display_name = "Ополченец"
		if a == null:
			continue
		a.team = "player"
		a.owner_actor = pl()
		a.role = "soldier"
		a.squad = {"faction": m, "order": "defend", "pos": c}
		a.set_meta("cp_garrison", pid)
		r.garrison.append(a)

func _process(delta: float) -> void:
	if Game.mode != "world" or world == null or d.is_empty() or get_tree().paused:
		return
	_t += delta
	if _t < 0.5:
		return
	var dt := _t
	_t = 0.0
	_daily()
	if world.dimension != "":
		return
	for pid in held():
		var h: Dictionary = d.held[pid]
		var r := _r(pid)
		if r.get("retake_on", false):
			_tick_retake(pid, r, dt)
			continue
		h.retake_t = float(h.get("retake_t", RETAKE_MAX)) - dt
		if h.retake_t <= 0.0:
			start_retake(pid)
	# drop points the hero no longer holds (lost in an abstract war, left the organization)
	for pid in d.held.keys():
		if not pid in held():
			d.held.erase(pid)
	_bots_join(dt)

## The former owner (or the organization's enemy, or bandits) comes for a held point.
func start_retake(pid: String) -> void:
	if not d.held.has(pid):
		return
	var h: Dictionary = d.held[pid]
	h.retake_t = randf_range(RETAKE_MIN, RETAKE_MAX)
	var att: String = str(h.get("prev", ""))
	var m: String = world.factions.member_of()
	if att == "" or att == m or DBEras.faction(att).is_empty() or DBEras.faction(att).get("era", -1) != Profile.current_era:
		att = ""
		if m != "":
			for e in DBEras.faction(m).get("enemies", []):
				if e in world.factions.list():
					att = e
					break
	var c := point_pos(pid)
	var r := _r(pid)
	var near: bool = pl() != null and pl().global_position.distance_to(c) < 220.0 and world.poi_nodes.has(pid)
	if not near:
		# the hero is far: the garrison fights it out alone
		var defend: float = 0.55 + 0.05 * (world.factions.rank(m) if m != "" else 0) + (0.1 if m != "" else 0.0)
		if randf() < defend:
			d.stats.defended = int(d.stats.get("defended", 0)) + 1
			Events.notify.emit("Гарнизон точки «%s» отбил атаку (%s)." % [point_name(pid), owner_name(att)], Color(0.6, 1.0, 0.6))
		else:
			_lose(pid, att, "Пока вас не было, %s отбили точку «%s»." % [owner_name(att), point_name(pid)])
		return
	r.retake_f = att
	r.retake_hold = 0.0
	r.retake_on = true
	var n := 4 + mini(2, Profile.current_era / 2)
	var from := _ring_pos(c, 32.0, 38.0)
	var roles := ["infantry", "heavy", "archer", "infantry", "mage", "scout"]
	for i in n:
		var p: Vector3 = from + Vector3(randf_range(-5, 5), 0, randf_range(-5, 5))
		p.y = world.ground_height(p) + 0.2
		var a = _unit(att, roles[i % roles.size()], p, lvl())
		if a == null:
			continue
		if a.get("squad") != null and att != "":
			a.squad = {"faction": att, "order": "attack", "pos": c}
		_hostile_to_hero(a, 900.0)
		a.set_meta("cp_retake", pid)
		r.retake.append(a)
	if att == "":
		# bandits do not march in formation: send them to the ring
		for a in r.retake:
			if a.get("brain") != null and a.brain.has_method("investigate"):
				a.brain.investigate(c, 60.0)
	Events.banner.emit("Атака на вашу точку!", "%s идут отбивать «%s» — защитите её вместе с гарнизоном." % [owner_name(att).capitalize(), point_name(pid)], Color(1.0, 0.55, 0.35))

func _tick_retake(pid: String, r: Dictionary, dt: float) -> void:
	var c := point_pos(pid)
	var att := _alive(r.retake)
	if att.is_empty():
		r.retake.clear()
		r.retake_hold = 0.0
		r.retake_on = false
		d.stats.defended = int(d.stats.get("defended", 0)) + 1
		var m: String = world.factions.member_of()
		if m != "":
			world.factions.add_rep(m, 10.0, "оборона точки")
		Events.banner.emit("Точка удержана", "Атака на «%s» отбита." % point_name(pid), Color(0.5, 1.0, 0.55))
		return
	if pl() and pl().global_position.distance_to(c) > 260.0:
		# the hero ran off: settle it without him
		for a in att:
			a.queue_free()
		r.retake.clear()
		r.retake_on = false
		if randf() < 0.5:
			_lose(pid, r.retake_f, "Вы оставили точку «%s» — её отбили." % point_name(pid))
		return
	var inside := _alive_near(att, c, 6.0)
	var guards := _alive_near(r.garrison, c, 10.0) + (1 if pl() and not pl().is_dead and pl().global_position.distance_to(c) < 10.0 else 0)
	if inside > 0 and guards == 0:
		r.retake_hold += dt
		if int(r.retake_hold) != int(r.retake_hold - dt):
			Events.notify.emit("Враги захватывают «%s»! %d/%d с" % [point_name(pid), int(r.retake_hold), int(RETAKE_HOLD)], Color(1.0, 0.45, 0.3))
		if r.retake_hold >= RETAKE_HOLD:
			var f: String = r.retake_f
			for a in att:
				a.set_meta("cp_retake", "")
				r.defenders.append(a)
			r.retake.clear()
			r.retake_on = false
			r.spawned = true
			_lose(pid, f, "%s отбили точку «%s»." % [owner_name(f).capitalize(), point_name(pid)])
	else:
		r.retake_hold = maxf(0.0, r.retake_hold - dt * 0.5)

func _lose(pid: String, to_f: String, msg: String) -> void:
	world.factions.capture_point(pid, to_f, null)
	d.held.erase(pid)
	d.stats.lost = int(d.stats.get("lost", 0)) + 1
	var r := _r(pid)
	for a in _alive(r.garrison):
		a.queue_free()
	r.garrison.clear()
	r.garrison_out = false
	var n = world.poi_nodes.get(pid)
	if n != null and is_instance_valid(n):
		n._update_flag()
	Events.banner.emit("Точка потеряна", msg, Color(1.0, 0.45, 0.3))

## Give a held point up to free a slot (the garrison leaves, the point is no-man's).
func abandon(pid: String) -> bool:
	if not pid in held():
		return false
	world.factions.capture_point(pid, "", null)
	d.held.erase(pid)
	var r := _r(pid)
	for a in _alive(r.garrison) + _alive(r.retake):
		a.queue_free()
	r.garrison.clear()
	r.retake.clear()
	r.retake_on = false
	r.garrison_out = false
	r.spawned = true          # nobody to defend it today
	d.cleared[pid] = Game.day()
	var n = world.poi_nodes.get(pid)
	if n != null and is_instance_valid(n):
		n._update_flag()
	Events.notify.emit("Вы оставили точку «%s». Свободных мест: %d/%d." % [point_name(pid), held().size(), limit()], Color(0.9, 0.85, 0.6))
	return true

# ------------------------------------------------------------------ income
func _daily() -> void:
	var day := Game.day()
	if int(d.get("last_day", day)) == day:
		return
	var days := clampi(day - int(d.get("last_day", day)), 1, 3)
	d.last_day = day
	var hs := held()
	if hs.is_empty():
		return
	var gold := hs.size() * (20 + 15 * Profile.current_era) * days
	pl().data.gold += gold
	var m: String = world.factions.member_of()
	if m != "":
		world.factions.add_rep(m, 2.0 * hs.size() * days, "доход с территорий")
	Events.notify.emit("Доход с территорий (%d): +%d золота" % [hs.size(), gold], Color(1.0, 0.85, 0.4))

# ------------------------------------------------------------------ bots take sides
func conflicts() -> Array:
	var out: Array = []
	for pid in rt.keys():
		var r: Dictionary = rt[pid]
		if r.phase in ["assault", "hold"] or r.get("retake_on", false):
			out.append(pid)
	return out

func _bots_join(_dt: float) -> void:
	for pid in conflicts():
		var r: Dictionary = rt[pid]
		var c := point_pos(pid)
		if pl() == null or pl().global_position.distance_to(c) > 70.0:
			continue
		var enlisted := _alive(r.bots)
		if enlisted.size() >= 3:
			continue
		for a in Game.actors_near(c, 120.0):
			if enlisted.size() >= 3:
				break
			if a.is_dead or a.get("role") != "bot" or a in enlisted or a.has_meta("cp_side"):
				continue
			if a.get("brain") == null or a.brain.get("goal") == "flee" or a.get("yielding"):
				continue
			var side := _bot_side(a, pid, r)
			a.set_meta("cp_side", side)
			var foes: Array = _alive(r.defenders) + _alive(r.wave) + _alive(r.retake)
			if side == "hero":
				for e in foes:
					a.add_aggro(e, 300.0)
				Events.notify.emit("%s встаёт на вашу сторону в бою за «%s»." % [a.display_name, point_name(pid)], Color(0.6, 1.0, 0.7))
			else:
				a.add_aggro(pl(), 300.0)
				Events.notify.emit("%s выступает против вас в бою за «%s»." % [a.display_name, point_name(pid)], Color(1.0, 0.6, 0.45))
			if a.brain.has_method("investigate"):
				a.brain.investigate(c, 40.0)
			enlisted.append(a)
		r.bots = enlisted

## Which side a contender takes: its own faction first, then how it feels about the hero.
func _bot_side(a, pid: String, r: Dictionary) -> String:
	var fid: String = str(a.get("faction_id"))
	var enemy_f: String = r.retake_f if not _alive(r.retake).is_empty() else world.factions.point_owner(pid)
	if fid != "" and fid == enemy_f:
		return "enemy"
	if fid != "" and fid == world.factions.member_of():
		return "hero"
	var rel: Dictionary = a.brain.r_of(pl().actor_id) if a.brain.has_method("r_of") else {}
	if float(rel.get("grudge", 0.0)) > float(rel.get("gratitude", 0.0)) + float(rel.get("respect", 0.0)) + 0.3:
		return "enemy"
	return "hero"

# ------------------------------------------------------------------ HUD + dialog
## What the HUD shows near a point: {name, text, progress (0..1 or -1), col}.
func hud_info() -> Dictionary:
	if pl() == null or world.dimension != "":
		return {}
	var best := {}
	var bd := 45.0
	for pid in rt.keys():
		var c := point_pos(pid)
		var dd: float = pl().global_position.distance_to(c)
		var r: Dictionary = rt[pid]
		var active: bool = r.phase != "" or r.get("retake_on", false)
		if dd > (260.0 if active else bd):
			continue
		var info := _info(pid, r, dd)
		if info.is_empty():
			continue
		if active:
			return info
		if dd < bd:
			bd = dd
			best = info
	return best

func _info(pid: String, r: Dictionary, dd: float) -> Dictionary:
	var nm := point_name(pid)
	var att := _alive(r.retake)
	if not att.is_empty():
		var t := "Атака на вашу точку · врагов: %d" % att.size()
		if r.retake_hold > 0.0:
			t = "Враги захватывают точку! %d/%d с · врагов: %d" % [int(r.retake_hold), int(RETAKE_HOLD), att.size()]
		return {"name": nm, "text": t, "progress": r.retake_hold / RETAKE_HOLD, "col": Color(1.0, 0.45, 0.35)}
	if r.phase == "hold":
		var t2 := "Удержание %d/%d с · атакующих: %d" % [int(r.hold_t), int(HOLD_TIME), _alive(r.wave).size()]
		if r.out_t > 0.0:
			t2 = "Вернитесь в круг! %d с" % int(ceilf(OUT_MAX - r.out_t))
		return {"name": nm, "text": t2, "progress": r.hold_t / HOLD_TIME, "col": Color(1.0, 0.8, 0.4)}
	var o: String = world.factions.point_owner(pid)
	if o == claimer() or o == "player":
		if pid in held():
			return {"name": nm, "text": "Ваша точка · гарнизон %d" % _alive(r.garrison).size(), "progress": -1.0, "col": Color(0.5, 1.0, 0.55)}
		return {}
	var defs := _alive(r.defenders).size()
	if held().size() >= limit() and dd < 14.0:
		return {"name": nm, "text": "Предел точек %d/%d — оставьте одну" % [held().size(), limit()], "progress": -1.0, "col": Color(1.0, 0.6, 0.4)}
	if defs > 0 and dd < 42.0:
		return {"name": nm, "text": "Защитники: %d — победите их" % defs, "progress": r.progress, "col": Color(1.0, 0.6, 0.45)}
	if r.phase == "assault" or r.progress > 0.0:
		return {"name": nm, "text": "Захват %d%%" % int(r.progress * 100), "progress": r.progress, "col": Color(0.6, 1.0, 0.6)}
	if dd < 20.0:
		return {"name": nm, "text": "Встаньте в круг, чтобы начать захват", "progress": -1.0, "col": Color(0.85, 0.85, 0.8)}
	return {}

func info_dialog(poi) -> void:
	var pid: String = poi.data.id
	var o: String = world.factions.point_owner(pid)
	var typ: String = str(poi.data.data.get("cp_type", ""))
	var t := "[b]%s[/b]\nВладелец: %s\nВы удерживаете точек: %d/%d\n\n" % [point_name(pid), owner_name(o), held().size(), limit()]
	t += "Захват: победите защитников, встаньте в круг на %d с без врагов рядом, затем удержите точку %d с против контратаки, не покидая зону.\n\n" % [int(CAP_TIME), int(HOLD_TIME)]
	t += "Польза: %s; доход %d золота в день%s; гарнизон охраняет точку. Прежние хозяева будут пытаться её вернуть." % [_benefit(typ), 20 + 15 * Profile.current_era, ", репутация организации" if world.factions.member_of() != "" else ""]
	var opts: Array = []
	if pid in held():
		opts.append({"text": "Оставить точку (освободить место)", "cb": func(): abandon(pid)})
	opts.append({"text": "Понятно", "cb": func(): pass})
	world.ui.open("dialog", {"title": "Контрольная точка", "text": t, "options": opts})

static func _benefit(typ: String) -> String:
	match typ:
		"watchtower", "comm_tower", "data_node":
			return "+5% опыта"
		"outpost", "checkpoint", "defense_turret", "power_station", "energy_station":
			return "+3% урона"
	return "+2% защиты"
