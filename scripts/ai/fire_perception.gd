class_name FirePerception
extends RefCounted
## FIREARM AI 3.0 — what an armed NPC really knows about the people around it.
##
## Ten states: не осведомлён → подозрение → проверка → обнаружение →
## подтверждённая враждебность → прицеливание → стрельба → потеря контакта →
## поиск → возврат.
##  * Detection needs a real line of sight (walls, doors, buildings, terrain
##    block it) inside the field of view; the edge of vision is slow and short,
##    behind the back only a touch is felt. Distance, night, stealth and
##    movement change how fast awareness builds.
##  * A heard shot gives only a rough direction; an ally firing points the
##    squad toward his target; a wound tells where the shooter roughly is.
##  * After contact is lost the shooter knows only the LAST position he saw —
##    he goes there and searches, then returns to his post.
##  * Seeing is not a reason to shoot: hostility must be confirmed (a bandit
##    on the prowl, a provocation, a hunt, a committed World Mind group, a
##    faction at war); a territorial guard warns first.
##  * Fire discipline: aiming time, bursts and pauses, a human aiming error
##    (skill, distance, target movement, recoil, night), a clear line of fire
##    (no shots through friends or civilians), real ammunition.

enum {UNAWARE, SUSPICIOUS, INVESTIGATING, DETECTED, HOSTILE, AIMING, FIRING, LOST, SEARCHING, RETURNING}
const NAMES := ["unaware", "suspicious", "investigating", "detected", "hostile", "aiming", "firing", "lost", "searching", "returning"]
const RU := ["не осведомлён", "подозрение", "проверка", "обнаружение", "враждебность подтверждена", "прицеливание", "стрельба", "потеря контакта", "поиск", "возврат"]

const FOV_HALF := 65.0          # degrees: the attention cone (full speed)
const PERIPH_HALF := 110.0      # degrees: the edge of vision (slow, short range)
const PERIPH_RANGE := 14.0
const TOUCH_RANGE := 2.5        # behind the back: only a body bumping into you
const SIGHT_DAY := 38.0
const SIGHT_NIGHT := 16.0
const FLASH_BONUS := 14.0       # at night a muzzle flash / spell glow betrays the shooter
const MAX_ENGAGE := 30.0        # nobody opens fire from beyond what the hero could reasonably see
const MEMORY := 20.0            # seconds a lost hostile contact is kept
const NPC_ROUND_MULT := 0.65    # an NPC's round (no crits): tuned to the hero's survivability, the hero's own guns unchanged
const NPC_ROUND_CAP := 0.32     # no single ordinary NPC round takes more than this share of the target's max HP
const HEAR_SHOT := 42.0
const HEAR_BOW := 12.0

static var stats := {"detected": 0, "confirmed": 0, "warned": 0, "lost": 0, "searched": 0, "returned": 0,
	"aims": 0, "bursts": 0, "shots": 0, "held_no_los": 0, "held_friendly": 0, "held_range": 0,
	"out_of_ammo": 0, "heard": 0, "provoked": 0}

var n                           # the NPC
var state := UNAWARE
var state_t := 0.0              # seconds in the current state
var focus = null                # the actor it deals with
var known := {}                 # actor_id -> {a, lvl, lkp, ago, vis, hostile, provoked, warned_ms, warn_over}
var post := Vector3.INF         # where it returns to
var aim_t := 0.0
var aim_need := 0.8
var burst_left := 0
var burst_i := 0
var gap_t := 0.0
var search_pt := Vector3.INF
var dry := false                # out of ammunition (shouted once)
var log: Array = []             # recent state changes (tests, diagnostics): [ms, name]
var _acc := 0.0
var _upd := 0.0
var _vis := {}                  # actor_id -> [ms, bool]
var _lof := {}                  # actor_id -> [ms, bool] line of fire clear
var _scan_t := 3.0
var _prof := {}

func _init(npc) -> void:
	n = npc
	post = npc.global_position
	_upd = randf() * 0.1
	init_ammo(npc)

# ------------------------------------------------------------------ ammunition
## An NPC's real reserve: a few magazines by role (bosses and the hero excluded).
static func init_ammo(a) -> void:
	if a == null or a.is_player or a.data == null or a.has_meta("npc_ammo"):
		return
	var b: Dictionary = a.weapon_base()
	if str(b.get("cat", "")) != "firearm":
		return
	var mags := 3
	match str(a.get("role")):
		"guard", "soldier":
			mags = 4
		"hunter":
			mags = 5
	if a.elite or a.record.size() > 0:
		mags += 2
	a.set_meta("npc_ammo", int(b.get("mag", 6)) * mags)

## Burst / pause profile of a weapon (automatic, semi-automatic, single shot).
static func profile(b: Dictionary) -> Dictionary:
	var spd := float(b.get("spd", 1.0))
	if int(b.get("pellets", 1)) > 1:
		return {"burst": Vector2i(1, 1), "gap": Vector2(0.9, 1.4), "min_iv": 0.7}
	if spd >= 5.0:
		return {"burst": Vector2i(3, 5), "gap": Vector2(0.8, 1.4), "min_iv": 0.0}
	if spd >= 2.0:
		return {"burst": Vector2i(1, 3), "gap": Vector2(0.6, 1.1), "min_iv": 0.32}
	return {"burst": Vector2i(1, 1), "gap": Vector2(0.3, 0.7), "min_iv": 0.0}

# ------------------------------------------------------------------ queries
func state_name() -> String:
	return NAMES[state]

func state_ru() -> String:
	return RU[state]

func k_of(a) -> Dictionary:
	if a == null or not is_instance_valid(a):
		return {}
	return known.get(a.actor_id, {})

## A confirmed enemy it still pursues (seen, or lost less than MEMORY ago).
func engaged_with(a) -> bool:
	var k := k_of(a)
	return not k.is_empty() and bool(k.hostile) and float(k.ago) < MEMORY

func sees(a) -> bool:
	var k := k_of(a)
	if not k.is_empty():
		return bool(k.vis) and los_to(a)
	return _direct_see(a)

func lkp_of(a) -> Vector3:
	var k := k_of(a)
	if k.is_empty():
		return a.global_position if a != null and is_instance_valid(a) else n.global_position
	return k.lkp

## The states in which the shooter itself drives its movement (goal "fp").
func wants_attention() -> bool:
	return state in [SUSPICIOUS, INVESTIGATING, DETECTED, LOST, SEARCHING, RETURNING]

func eye() -> Vector3:
	return n.global_position + Vector3(0, 1.6 * n._scale(), 0)

func sight_range() -> float:
	var r := SIGHT_NIGHT if Game.is_night() else SIGHT_DAY
	if str(n.get("role")) in ["guard", "soldier"]:
		r += 4.0
	return r

func effective_range(t) -> float:
	var r := sight_range()
	if Game.is_night() and t != null and is_instance_valid(t) and t.combat_t < 1.5:
		r += FLASH_BONUS
	return minf(n.weapon_range(), minf(MAX_ENGAGE, r))

func stance() -> String:
	if n.has_meta("fp_stance"):
		return str(n.get_meta("fp_stance"))
	if str(n.def_id) != "":
		return str(DBActors.eget(n.def_id, {}).get("stance", "aggressive"))
	return "aggressive"

## 1 inside the attention cone, small at the edge (close only), 0 behind (except touch).
func fov_factor(a, d: float) -> float:
	var to: Vector3 = a.global_position - n.global_position
	to.y = 0
	if to.length() < 0.05:
		return 1.0
	var ang := rad_to_deg(n.facing.angle_to(to.normalized()))
	if ang <= FOV_HALF:
		return 1.0
	if ang <= PERIPH_HALF:
		return 0.3 if d < PERIPH_RANGE else 0.0
	return 0.6 if d < TOUCH_RANGE else 0.0

## Nothing solid between the eyes and the target's chest or head.
func los_to(a) -> bool:
	if a == null or not is_instance_valid(a):
		return false
	var id: String = a.actor_id
	var now := Time.get_ticks_msec()
	var c = _vis.get(id)
	if c != null and now - int(c[0]) < 150:
		return bool(c[1])
	var e := eye()
	var ok := Combat.line_of_sight(e, a.chest()) or Combat.line_of_sight(e, a.global_position + Vector3(0, 1.65 * a._scale(), 0))
	_vis[id] = [now, ok]
	return ok

func _direct_see(a) -> bool:
	if a == null or not is_instance_valid(a) or a.is_dead:
		return false
	var d: float = a.global_position.distance_to(n.global_position)
	return d <= sight_range() + (FLASH_BONUS if a.combat_t < 1.5 else 0.0) and los_to(a)

# ------------------------------------------------------------------ main loop
func update(delta: float) -> void:
	state_t += delta
	if gap_t > 0.0:
		gap_t -= delta
	_acc += delta
	_upd -= delta
	if _upd > 0.0:
		return
	var engaged := state in [HOSTILE, AIMING, FIRING, LOST, SEARCHING]
	_upd = 0.4 if n.lod_tier >= 2 else (0.1 if engaged else 0.15)
	var dt := _acc
	_acc = 0.0
	_perceive(dt)
	_decide()
	_idle_scan(dt)

func _k(a) -> Dictionary:
	var id: String = a.actor_id
	if not known.has(id):
		known[id] = {"a": a, "lvl": 0.0, "lkp": a.global_position, "ago": 0.0, "vis": false, "hostile": false, "provoked": false, "warned_ms": -1, "warn_over": false}
	return known[id]

func _perceive(dt: float) -> void:
	var sr := sight_range()
	var night := Game.is_night()
	var seen := {}
	var role := str(n.get("role"))
	for a in Game.actors_near(n.global_position, sr + (FLASH_BONUS if night else 0.0)):
		if a == n or a.is_dead:
			continue
		if not Game.is_enemy(n, a):
			continue
		if _civilian(a) and not (known.has(a.actor_id) and known[a.actor_id].provoked):
			continue        # an unarmed townsman is nobody's target just for being seen
		var d: float = a.global_position.distance_to(n.global_position)
		var r := sr
		if night and a.combat_t < 1.5:
			r += FLASH_BONUS
		var stealth: bool = a.statuses.has("stealth")
		if stealth:
			r = minf(r, 4.0)
		if d > r:
			continue
		var f := fov_factor(a, d)
		if f <= 0.0:
			continue
		if not los_to(a):
			continue
		var k := _k(a)
		var rate := lerpf(3.2, 0.35, clampf(d / r, 0.0, 1.0)) * f
		if Vector2(a.velocity.x, a.velocity.z).length() > 3.0:
			rate *= 1.3
		if stealth:
			rate *= 0.25
		if night:
			rate *= 0.7
		if role in ["guard", "soldier", "hunter"]:
			rate *= 1.2
		k.lvl = minf(1.5, float(k.lvl) + rate * dt)
		k.lkp = a.global_position
		k.ago = 0.0
		k.vis = true
		seen[a.actor_id] = true
	for id in known.keys():
		var k: Dictionary = known[id]
		if not is_instance_valid(k.a) or k.a.is_dead:
			known.erase(id)
			continue
		if seen.has(id):
			continue
		k.vis = false
		k.ago = float(k.ago) + dt
		if float(k.ago) > 3.0:
			k.lvl = maxf(0.0, float(k.lvl) - dt * (0.03 if k.hostile else 0.05))
		if float(k.ago) > MEMORY and float(k.lvl) < 0.3:
			known.erase(id)

func _to(s: int) -> void:
	if s == state:
		return
	state = s
	state_t = 0.0
	log.append([Time.get_ticks_msec(), NAMES[s]])
	if log.size() > 24:
		log.pop_front()

func _decide() -> void:
	var best := {}
	var bs := -INF
	for id in known:
		var k: Dictionary = known[id]
		if float(k.lvl) < 0.3 and not k.hostile:
			continue
		var s: float = float(k.lvl) + (1.0 if k.hostile else 0.0) + (0.5 if k.vis else 0.0) - k.a.global_position.distance_to(n.global_position) * 0.01
		if s > bs:
			bs = s
			best = k
	if best.is_empty():
		focus = null
		if state in [LOST, SEARCHING, HOSTILE, AIMING, FIRING, DETECTED, SUSPICIOUS, INVESTIGATING]:
			_to(RETURNING if n.global_position.distance_to(post) > 4.0 else UNAWARE)
		elif state == RETURNING and (n.global_position.distance_to(post) < 3.0 or state_t > 40.0):
			stats.returned += 1
			_to(UNAWARE)
		return
	focus = best.a
	if best.vis and (float(best.lvl) >= 1.0 or best.hostile):
		if not best.hostile and _justified(best):
			if state != DETECTED:
				_to(DETECTED)          # seen clearly ...
				stats.detected += 1
			best.hostile = true        # ... and there is a reason: confirmed
			stats.confirmed += 1
		if best.hostile:
			if not state in [HOSTILE, AIMING, FIRING]:
				_to(HOSTILE)
				aim_t = 0.0
				aim_need = _first_aim(best.a)
		else:
			if state != DETECTED:
				_to(DETECTED)
				stats.detected += 1
			_territorial(best)
		return
	if best.hostile:
		if float(best.ago) < 0.6 and state in [HOSTILE, AIMING, FIRING]:
			return          # a moment behind a post: no state change
		if state in [HOSTILE, AIMING, FIRING, DETECTED]:
			_to(LOST)
			stats.lost += 1
		elif state == LOST and state_t > 1.6:
			_to(SEARCHING)
			search_pt = best.lkp
			stats.searched += 1
		elif state == SEARCHING and state_t > 12.0:
			best.hostile = false
			best.lvl = 0.2
			_to(RETURNING)
		elif state in [UNAWARE, SUSPICIOUS, INVESTIGATING, RETURNING]:
			_to(SEARCHING)
			search_pt = best.lkp
		return
	if state in [UNAWARE, RETURNING, DETECTED, HOSTILE, AIMING, FIRING, LOST, SEARCHING]:
		_to(SUSPICIOUS)
		search_pt = best.lkp
	elif state == SUSPICIOUS and state_t > 1.6:
		_to(INVESTIGATING)
		search_pt = best.lkp

## Hostility needs a reason beyond "I saw him".
func _justified(k: Dictionary) -> bool:
	var a = k.a
	if not Game.is_enemy(n, a):
		return false
	if k.provoked:
		return true
	var now := Time.get_ticks_msec()
	if (n.aggro.has(a.actor_id) and int(n.aggro[a.actor_id]) > now) or (a.aggro.has(n.actor_id) and int(a.aggro[n.actor_id]) > now):
		return true
	if a.is_player and n.get("hunting_player") == true:
		return true
	if n.has_meta("wm_commit_until") and now < int(n.get_meta("wm_commit_until")):
		return true
	if stance() != "territorial":
		return true
	return bool(k.warn_over)

## A territorial guard warns once; staying (or closing in) after it is the reason.
func _territorial(k: Dictionary) -> void:
	if stance() != "territorial" or k.hostile:
		return
	var a = k.a
	var now := Time.get_ticks_msec()
	var d: float = a.global_position.distance_to(n.global_position)
	var dpost: float = a.global_position.distance_to(post)
	if int(k.warned_ms) < 0:
		if dpost < 24.0 or d < 16.0:
			k.warned_ms = now
			stats.warned += 1
			_shout(["Стой! Дальше ни шагу!", "Закрытая территория — разворачивайся!", "Ещё шаг — и стреляю!"])
			if a.is_player:
				Events.notify.emit("%s: «Стой! Это закрытая территория — уходи, или открою огонь»" % n.display_name, Color(1.0, 0.75, 0.4))
		return
	var el := (now - int(k.warned_ms)) / 1000.0
	if d < 8.0 or (el > 6.0 and dpost < 20.0):
		k.warn_over = true
		_shout(["Я предупреждал!", "Огонь!", "Сам напросился!"])
	elif dpost > 34.0 and el > 6.0:
		k.warned_ms = -1      # he left: a new visit gets a new warning

func _shout(lines: Array) -> void:
	VFX.text(n.global_position + Vector3(0, 2.4, 0), lines[randi() % lines.size()], Color(1.0, 0.8, 0.5), 0.8)

func _idle_scan(dt: float) -> void:
	if state != UNAWARE or not n.act.is_empty():
		return
	if Vector2(n.velocity.x, n.velocity.z).length() > 0.5:
		return
	_scan_t -= dt
	if _scan_t <= 0.0:
		_scan_t = randf_range(3.0, 7.0)
		n.face_dir(n.facing.rotated(Vector3.UP, randf_range(-1.2, 1.2)))      # a guard looks around

# ------------------------------------------------------------------ events
## Hit by someone: he becomes a confirmed enemy; seen → exact, unseen → rough direction.
func on_damaged(src) -> void:
	if src == null or not is_instance_valid(src) or src == n:
		return
	var a = src
	if a.get("owner_actor") != null and is_instance_valid(a.owner_actor):
		a = a.owner_actor
	if a.is_dead or a == n:
		return
	var k := _k(a)
	if not k.provoked:
		stats.provoked += 1
	k.provoked = true
	k.hostile = true
	if los_to(a):
		k.lvl = maxf(float(k.lvl), 1.0)
		k.lkp = a.global_position
		k.ago = 0.0
		k.vis = true
	else:
		k.lvl = maxf(float(k.lvl), 0.7)
		var err := clampf(a.global_position.distance_to(n.global_position) * 0.1, 1.5, 5.0)
		k.lkp = a.global_position + Vector3(randf_range(-err, err), 0, randf_range(-err, err))
		k.ago = minf(float(k.ago), 1.0)
	_upd = 0.0

## A shot heard at pos: an enemy firing, or an ally firing at an enemy.
func hear(pos: Vector3, src) -> void:
	if src == null or not is_instance_valid(src) or src == n or src.is_dead:
		return
	var tgt = null
	if Game.is_enemy(n, src):
		tgt = src
	elif src.get("brain") != null and src.brain.get("target") != null and is_instance_valid(src.brain.target) and not src.brain.target.is_dead and Game.is_enemy(n, src.brain.target):
		tgt = src.brain.target           # an ally is firing at someone: the squad turns that way
	if tgt == null or tgt == n:
		return
	var k := _k(tgt)
	if k.vis:
		return
	var d: float = n.global_position.distance_to(pos)
	var err := clampf(d * 0.12, 1.5, 6.0)
	k.lkp = tgt.global_position + Vector3(randf_range(-err, err), 0, randf_range(-err, err))
	k.lvl = maxf(float(k.lvl), 0.45)
	k.ago = minf(float(k.ago), 0.5)
	stats.heard += 1

## World Mind / hunters: they came for him and know roughly where he is.
func tip(a, err := 4.0) -> void:
	if a == null or not is_instance_valid(a) or a.is_dead:
		return
	var k := _k(a)
	k.hostile = true
	if not k.vis:
		k.lkp = a.global_position + Vector3(randf_range(-err, err), 0, randf_range(-err, err))
		k.lvl = maxf(float(k.lvl), 0.6)
		k.ago = minf(float(k.ago), 2.0)

## Everyone with a gun within earshot of a shot.
static func noise(pos: Vector3, radius: float, src) -> void:
	if Game.world == null:
		return
	for a in Game.actors_near(pos, radius):
		if a == src or a.is_dead or not (a is NPC):
			continue
		var b = a.brain
		if b == null or b.get("fp") == null:
			continue
		b.fp.hear(pos, src)

# ------------------------------------------------------------------ fire control
func _first_aim(t) -> float:
	var d: float = t.global_position.distance_to(n.global_position) if t != null and is_instance_valid(t) else 15.0
	var m := float(n.mastery_lvl())
	var a := 0.85 - 0.03 * m + d * 0.012
	if n.elite or n.record.size() > 0 or str(n.get("role")) == "hunter":
		a -= 0.15
	stats.aims += 1
	return clampf(a, 0.35, 1.5)

## The same look, uncached: asked only at the moment a round or a weapon technique goes off.
func los_fresh(a) -> bool:
	if a == null or not is_instance_valid(a):
		return false
	_vis.erase(str(a.actor_id))
	return los_to(a)

func _civilian(a) -> bool:
	return a is NPC and str(a.role) in ["villager", "trader", "healer", "witness"]

## No friend, neutral or civilian on the line of fire.
func line_clear(t, d: float) -> bool:
	var id: String = t.actor_id
	var now := Time.get_ticks_msec()
	var c = _lof.get(id)
	if c != null and now - int(c[0]) < 150:
		return bool(c[1])
	var from: Vector3 = n.chest()
	var to: Vector3 = t.chest()
	var L := from.distance_to(to)
	var ok := true
	if L > 1.0:
		# the rounds scatter: around a townsman the clear corridor widens with distance by two sigma
		# of the shooter's real spread — a miss must not find him (friends keep the narrow margin)
		var spread := tan(deg_to_rad(minf(aim_sigma(t), 20.0)))
		for a in Game.actors_near((from + to) * 0.5, L * 0.5 + 11.5):
			if a == n or a == t or a.is_dead:
				continue
			if Game.is_enemy(n, a) and not _civilian(a):
				continue
			var ac: Vector3 = a.chest()
			# a townsman standing BEHIND the target counts too: a miss would hit him
			var reach := L + (10.0 if _civilian(a) else 0.0)
			var to_far: Vector3 = from + (to - from).normalized() * reach
			var cp := Geometry3D.get_closest_point_to_segment(ac, from, to_far)
			var along := (cp - from).length()
			if along < 0.6 or (along > L - 0.4 and not _civilian(a)):
				continue
			var cone := along * spread * 2.0 if _civilian(a) else 0.0
			if Vector2(ac.x - cp.x, ac.z - cp.z).length() < a.radius() + 0.5 + cone:
				ok = false
				break
	_lof[id] = [now, ok]
	return ok

## Called every combat frame for a visible target: aim, then fire in bursts.
func fire_control(t, d: float, delta: float) -> bool:
	if t == null or not is_instance_valid(t) or t.is_dead:
		return false
	if not sees(t):
		aim_t = maxf(0.0, aim_t - delta * 2.0)
		if aim_t <= 0.0 and gap_t <= 0.0:
			stats.held_no_los += 1
		return false
	if d > effective_range(t):
		stats.held_range += 1
		return false
	if n.reload_t > 0.0:
		aim_t = minf(aim_t, aim_need * 0.5)
		return false
	if not line_clear(t, d):
		stats.held_friendly += 1
		return false
	if gap_t > 0.0:
		aim_t += delta * 0.5
		if state != AIMING:
			_to(AIMING)
		return false
	aim_t += delta
	if aim_t < aim_need:
		if state != AIMING:
			_to(AIMING)
		return false
	if _prof.is_empty() or str(_prof.get("_base", "")) != str(n.weapon().get("base", "")):
		_prof = profile(n.weapon_base())
		_prof["_base"] = str(n.weapon().get("base", ""))
	if burst_left <= 0:
		burst_left = randi_range(_prof.burst.x, _prof.burst.y)
		burst_i = 0
	var to: Vector3 = t.chest() - n.chest()
	to.y = 0
	var dir: Vector3 = to.normalized() if to.length() > 0.01 else n.facing
	# the trigger is pulled on a fresh look only: the 150 ms sight cache may be stale when the
	# target has just ducked behind a wall or the shooter stepped out of line — no round into cover
	if not los_fresh(t):
		burst_left = 0
		stats.held_no_los += 1
		return false
	var err := aim_error(t)
	n.set_meta("fp_aim_off", err)
	if not n.attack(dir):
		n.remove_meta("fp_aim_off")
		return false
	if state != FIRING:
		_to(FIRING)
	stats.shots += 1
	burst_i += 1
	burst_left -= 1
	n.attack_cd = maxf(n.attack_cd, float(_prof.min_iv))
	if burst_left <= 0:
		gap_t = randf_range(_prof.gap.x, _prof.gap.y) * (1.0 + d / 40.0)
		aim_t = 0.0
		aim_need = 0.22 + d * 0.006
		stats.bursts += 1
	return true

## A human aiming error in degrees: skill, target movement, recoil within the burst, night, own movement.
func aim_error(t) -> float:
	var sigma := aim_sigma(t)
	return clampf(randfn(0.0, sigma), -sigma * 2.5, sigma * 2.5)

## How widely this shooter's rounds scatter right now (one sigma, degrees).
func aim_sigma(t) -> float:
	var m := float(n.mastery_lvl())
	var sigma := maxf(1.2, 5.0 - 0.22 * m)
	var sp := Vector2(t.velocity.x, t.velocity.z).length()
	sigma *= 1.0 + sp / 4.5
	sigma *= 1.0 + 0.18 * burst_i
	if Game.is_night():
		sigma *= 1.3
	if Vector2(n.velocity.x, n.velocity.z).length() > 1.5:
		sigma *= 1.25
	if n.statuses.has("blind"):
		sigma *= 2.5
	return sigma

## Out of rounds: shout once (the brain swaps to a sidearm / blade or backs off).
func out_of_ammo() -> void:
	if dry:
		return
	dry = true
	stats.out_of_ammo += 1
	_shout(["Пусто!", "Патроны кончились!", "Магазин пуст — прикройте!"])

## Where to go while searching: the last known position, then around it.
func next_search_point() -> Vector3:
	var base: Vector3 = search_pt if search_pt != Vector3.INF else n.global_position
	var a := randf() * TAU
	return base + Vector3(cos(a), 0, sin(a)) * randf_range(2.0, 6.0)
