class_name BossMind
extends RefCounted
## BOSS COMBAT INTELLIGENCE 2.0. The boss watches the fight and decides —
## it does not roll dice and it never reads the player's buttons:
##  * it sees only what happened or what is visibly prepared: the hero's
##    distance and side, swings that started (the animation), shots and spell
##    wind-ups, dodges (and to which side), a raised guard, hits that landed
##    and their element, missed swings and tired recoveries;
##  * it keeps its own resources: stamina (sprint, dash, guard, strings),
##    mana (casters: every spell has a price, a dry caster has to channel),
##    poise (stagger) and a fury meter;
##  * tactics are chosen by utility every think tick: press, guard, wait
##    for a counter, keep distance, flank, retreat, fury;
##  * adaptation to repeated habits (melee spam → more counters and blows
##    around itself; kiting → sprint, gap closers and a weaving approach;
##    one element → a capped, visible, decaying resistance; dodging to one
##    side → it aims and feints toward that side; turtling → guard breakers
##    and flanks; casting → it interrupts) — only with tools the boss has;
##  * melee is a string of steps with wind-ups, step-in lunges, limited
##    turning while winding up, feints and recoveries; block, parry, side
##    step and counter all have a cool-down, an animation, a wind-up, a
##    recovery window and a real condition — it never parries everything;
##  * poise: light blows do not stun-lock it, heavy blows, perfect parries
##    and weak points break it; a break opens a stagger window, then it is
##    immune for a while and tougher next time;
##  * fury: fed by heavy damage, broken shields / parts / guards, killed
##    allies, broken rituals and old humiliations; it changes animation,
##    speed, strings and lines — and always ends in an exhaustion window.

var b                       # Boss
var style := {}
var arch := "brute"
var A := {}                 # archetype profile (DBBossStyles.ARCH)
var D := {}                 # difficulty profile (BossBalance.DIFF)
var cat := "normal"
var two_handed := false

# ------------------------------------------------------------ poise / cc
var poise := 100.0
var poise_max := 100.0
var poise_base := 100.0
var poise_regen_t := 0.0
var poise_immune := 0.0
var cc_load := 0.0
var cc_gap := 0.0

# ------------------------------------------------------------ fury
var fury := 0.0
var fury_t := 0.0
var exhausted_t := 0.0
var fury_cd := 0.0
var crit_fury_done := false

# ------------------------------------------------------------ tactics
var tactic := "aggress"
var tactic_t := 0.0
var flank_dir := 1.0
var strafe_t := 0.0
var far_t := 0.0
var behind_t := 0.0
var _sprint_t := 0.0
var _wait_t := 0.0
var _adapt_t := 0.0
var _arts_t := 6.0
var _shot_t := 0.0
var _stun_gap := 0.0
var advance_t := 0.0      # «Натиск»: closing through a hail of shots
var advance_cd := 6.0
var deflect_t := 0.0      # «Отражение»: a guard against a hail of shots
var deflect_cd := 4.0
var _proj_heat := 0.0
var _channel_t := 0.0
var _sync_t := 5.0
var punish_t := 0.0

# ------------------------------------------------------------ combos
var combo := {}
var recent: Array = []
var chain: Array = []
var _combo_cd := 0.0

# ------------------------------------------------------------ defence
var guard := false
var guard_hp := 0.0
var guard_max := 1.0
var guard_off_t := 0.0
var guard_broken_t := 0.0
var parry_t := 0.0
var parry_cd := 3.0
var parry_recover := 0.0
var sidestep_cd := 2.0
var dash_cd := 2.0
var _dash_follow := 0.0          # a closer dash ends in a blow (§11)
var _stuck_t := 0.0
var _stuck_pos := Vector3.ZERO
var _side_t := 0.0
var _side_dir := Vector3.ZERO

# ------------------------------------------------------------ perception
var habits := {"melee": 0.0, "ranged": 0.0, "spell": 0.0, "dtype": {}, "dodge_l": 0.0, "dodge_r": 0.0, "far": 0.0, "near": 0.0, "block": 0.0, "whiff": 0.0}
var flags := {}             # adaptation in effect: melee, kite, side_l, side_r, blocker, caster, element
var adapt := {}             # dtype -> damage share resisted (capped by difficulty)
var _seen_adapt := {}
var _pl_dodging := false
var _pl_act = null
var _pl_act_checked := false
var _pl_act_hit := false
var _pl_act_name := ""
var _hit_by_pl := 99.0
var _line_t := 0.0
var _said := {}
var empowered := false      # a completed ritual: stronger blows for the phase
var rune_ids: Array = []
var ritual_id := 0
var phase_dmg := 1.0
var phase_speed := 1.0
var phase_combo := 0

var stats := {"swings": 0, "hits": 0, "combos": 0, "feints": 0, "parry_try": 0, "parries": 0, "blocks": 0, "guard_breaks": 0,
	"sidesteps": 0, "dashes": 0, "poise_breaks": 0, "cc_shrugged": 0, "fury": 0, "exhausted": 0, "adapt": 0, "punish": 0,
	"arts": 0, "arts_by": {}, "sprint_s": 0.0, "closers": 0, "shots": 0, "tactics": {}, "constructs": 0, "constructs_broken": 0,
	"channels": 0, "rival_preload": 0}

func _init(boss) -> void:
	b = boss

# ================================================================== setup
func setup() -> void:
	style = DBBossStyles.style_of(str(b.boss_id), b.def)
	arch = str(style.arch)
	A = DBBossStyles.ARCH.get(arch, DBBossStyles.ARCH.brute)
	D = BossBalance.diff()
	cat = BossBalance.category(str(b.boss_id), b.def)
	b.set_meta("boss_cat", cat)
	b.set_meta("boss_arch", arch)
	two_handed = bool(style.get("two_handed", false))
	_augment_phases()
	_add_weak_parts()
	_give_arts()
	b.max_stamina = 120.0 if arch in ["duelist", "beast", "knight"] else 100.0
	b.stamina = b.max_stamina
	var mana_k := 1.8 if arch in ["caster", "summoner"] else 1.0
	b.max_mana = (80.0 + 8.0 * float(b.level)) * mana_k
	b.mana = b.max_mana

## Numbers that depend on the final level / HP (called after setup_boss).
func calibrate() -> void:
	poise_base = BossBalance.poise_max(b) * float(A.get("poise", 1.0))
	poise_max = poise_base
	poise = poise_max
	guard_max = BossBalance.ref_dps(float(b.level)) * (3.6 if arch == "knight" else 2.6)
	guard_hp = guard_max

## Phases (§5): normal bosses keep their three; strong / world / titan
## bosses get a third «awakening» and a last stand at 12 %. Every phase
## carries a style that changes HOW the boss fights, not just its numbers.
func _augment_phases() -> void:
	var ph: Array = b.def.phases
	var all_ab: Array = []
	for p in ph:
		for ab in p.use:
			if not ab in all_ab:
				all_ab.append(ab)
	var styles: Dictionary = style.get("styles", {})
	if ph.size() == 2 and cat in ["strong", "world", "titan"]:
		var st2: Array = DBBossStyles.ARCH_STYLES.get(arch, ["berserk", "awaken"])
		ph.append({"hp": 0.25, "use": all_ab.duplicate(), "msg": "%s пробуждается!" % b.display_name, "style": str(st2[1]), "speed": 1.12})
	if cat in ["world", "titan"] or str(b.boss_id) == "chrono_devourer":
		if ph.size() < 4:
			ph.append({"hp": 0.12, "use": all_ab.duplicate(), "msg": "Последний рубеж!", "style": "last_stand", "enrage": true})
	for i in ph.size():
		if styles.has(i) and not ph[i].has("style"):
			ph[i]["style"] = str(styles[i])
	b.def.phases = ph

## Weak points that fit the body (§9): dragon scales, titan crystals. They
## are sides of the body (left / right / back) — never a tiny touch target.
func _add_weak_parts() -> void:
	var w := str(style.get("weak", ""))
	if not b.parts.is_empty() or not (b.def.get("parts", {}) as Dictionary).is_empty():
		return
	var base_hp: float = BossBalance.ref_dps(float(b.level)) * 9.0
	# only parts the body can really show (a weak point the hero cannot see
	# is no weak point at all)
	if b.rig == null or not b.rig.has_method("add_weak_part"):
		return
	if w == "scales":
		for pn in ["scale_l", "scale_r", "scale_back"]:
			if b.rig.add_weak_part(pn):
				b.parts[pn] = base_hp
	elif arch == "titan":
		for pn in ["crystal_l", "crystal_r", "crystal_back"]:
			if b.rig.add_weak_part(pn):
				b.parts[pn] = base_hp * 1.2

## Fitting Legendary Arts (§10): known only if the real NPC rules allow it
## (level, discipline; bosses count as having a mentor). Top-tier arts stay
## rare: one use per phase, only from the second phase on.
func _give_arts() -> void:
	var arts: Array = style.get("arts", [])
	if arts.is_empty():
		return
	if b.data == null:
		b.data = CharData.new()
		b.data.level = b.level
		b.data.class_id = "mage" if arch in ["caster", "summoner"] else "warrior"
	for id in arts:
		if DBTechniques.has(str(id)) and DBTechniques.npc_block(b, str(id)) == "" and not str(id) in b.data.techniques:
			b.data.techniques.append(str(id))

# ================================================================== loop
## Every physics frame, also while stunned: timers, regeneration, decay.
func tick(delta: float) -> void:
	var dk := pow(0.5, delta / 30.0)          # habits fade with a 30 s half-life
	for k in ["melee", "ranged", "spell", "dodge_l", "dodge_r", "far", "near", "block", "whiff"]:
		habits[k] = float(habits[k]) * dk
	var dt_h: Dictionary = habits.dtype
	for k in dt_h.keys():
		dt_h[k] = float(dt_h[k]) * dk
	tactic_t += delta
	_hit_by_pl += delta
	_line_t -= delta
	parry_cd -= delta
	sidestep_cd -= delta
	dash_cd -= delta
	_dash_follow -= delta
	_combo_cd -= delta
	_arts_t -= delta
	_shot_t -= delta
	punish_t -= delta
	cc_load = maxf(0.0, cc_load - 0.12 * delta)
	cc_gap -= delta
	poise_immune -= delta
	_stun_gap -= delta
	advance_cd -= delta
	deflect_cd -= delta
	_proj_heat = maxf(0.0, _proj_heat - 2.0 * delta)
	if deflect_t > 0.0:
		deflect_t -= delta
		if deflect_t <= 0.0:
			# lowering the guard takes a moment: a short, visible opening
			b.apply_status("exposed", 0.8 * float(D.recover))
			if arch == "knight" and guard and tactic != "defend" and tactic != "counter":
				_set_guard(false)
	elif _proj_heat >= 6.0 and deflect_cd <= 0.0 and DEFLECT_DR.has(arch) and b.can_act() and not b.busy() and combo.is_empty():
		_start_deflect()
	if advance_t > 0.0:
		advance_t -= delta
		if advance_t <= 0.0:
			_end_advance()
	guard_broken_t -= delta
	fury_cd -= delta
	if parry_t > 0.0:
		parry_t -= delta
		if parry_t <= 0.0:
			# the parry found nothing: a short opening (bait it, then strike)
			parry_recover = 0.55 * float(D.recover)
			b.apply_status("exposed", parry_recover)
	if parry_recover > 0.0:
		parry_recover -= delta
	# poise comes back after 4 s without being hit hard
	poise_regen_t -= delta
	if poise_regen_t <= 0.0 and poise < poise_max:
		poise = minf(poise_max, poise + poise_max * 0.18 * delta)
	# the guard recovers when it is not raised
	if not guard:
		guard_off_t += delta
		if guard_off_t > 2.0 and guard_hp < guard_max and guard_broken_t <= 0.0:
			guard_hp = minf(guard_max, guard_hp + guard_max * 0.12 * delta)
	else:
		guard_off_t = 0.0
	# casters: a slow trickle of mana in combat, a real flow while channelling
	if arch in ["caster", "summoner", "gunner"] and b.mana < b.max_mana:
		var rate := 0.012 if _channel_t <= 0.0 else 0.09
		b.mana = minf(b.max_mana, b.mana + b.max_mana * rate * delta)
	if _channel_t > 0.0:
		_channel_t -= delta
	# fury runs out into exhaustion — the recovery window always comes
	if fury_t > 0.0:
		fury_t -= delta
		if fury_t <= 0.0:
			_end_fury()
	if exhausted_t > 0.0:
		exhausted_t -= delta
	if fury >= 100.0 and fury_t <= 0.0 and exhausted_t <= 0.0 and fury_cd <= 0.0 and not b.statuses.has("staggered") and b.can_act():
		_enter_fury()
	if guard and (not b.can_act() or guard_broken_t > 0.0):
		_set_guard(false)
	_perceive(delta)
	# a rival boss keeps its memory of the hero up to date (Chronicles of Rivals)
	_sync_t -= delta
	if _sync_t <= 0.0:
		_sync_t = 5.0
		if b.has_meta("rival_id") and b.engaged:
			var r: Dictionary = Rivals.get_rec(str(b.get_meta("rival_id")))
			if not r.is_empty():
				r["habits"] = export_habits()

## The think tick (BossBrain calls it every think interval).
func think() -> void:
	_adapt_tick()
	_choose_tactic()

func think_interval() -> float:
	return float(D.think) * (0.8 if fury_t > 0.0 else 1.0)

# ================================================================== perception
func _target():
	var t = b.brain.target if b.brain != null else null
	return t if t != null and is_instance_valid(t) and not t.is_dead else null

func _perceive(delta: float) -> void:
	var pl = _target()
	if pl == null:
		return
	var to: Vector3 = pl.global_position - b.global_position
	to.y = 0.0
	var d := to.length()
	# «far» is measured against the boss's own reach: a mage holding 7 m
	# from a halberd that reaches 4.6 m is kiting it, even inside 9 m
	var far_r: float = 9.0 if A.get("keep_away", false) else clampf(_reach() + 2.0, 6.0, 9.0)
	if d > far_r:
		habits.far = float(habits.far) + delta
	elif d < 4.5:
		habits.near = float(habits.near) + delta
	if d > 0.1 and b.facing.angle_to(to.normalized()) > deg_to_rad(115.0) and d < 9.0:
		behind_t += delta
	else:
		behind_t = maxf(0.0, behind_t - delta * 2.0)
	if pl.get("blocking") == true:
		habits.block = float(habits.block) + delta
	# a dodge that started (visible): to which side of the boss it went
	var dodging: bool = float(pl.get("dodge_t")) > 0.0 or float(pl.get("dash_t")) > 0.0
	if dodging and not _pl_dodging:
		var right: Vector3 = b.facing.cross(Vector3.UP).normalized()
		var dd: Vector3 = pl.dodge_dir if float(pl.dodge_t) > 0.0 else pl.dash_dir
		var side: float = dd.dot(right)
		if side > 0.25:
			habits.dodge_r = float(habits.dodge_r) + 1.0
		elif side < -0.25:
			habits.dodge_l = float(habits.dodge_l) + 1.0
	_pl_dodging = dodging
	# an action that started: its animation is the only thing the boss reads
	var pa: Dictionary = pl.act
	if not pa.is_empty() and not is_same(pa, _pl_act):
		if _pl_act != null and _pl_act_name == "melee" and not _pl_act_hit and d > 0.0:
			_player_whiffed()
		_pl_act = pa
		_pl_act_checked = false
		_pl_act_hit = false
		_pl_act_name = str(pa.get("name", ""))
	elif pa.is_empty() and _pl_act != null:
		if _pl_act_name == "melee" and not _pl_act_hit:
			_player_whiffed()
		_pl_act = null
		_pl_act_name = ""

func _player_whiffed() -> void:
	habits.whiff = float(habits.whiff) + 1.0
	punish_t = 0.7

## A hit by the hero landed (Boss.take_damage): habits, poise, fury.
func on_damaged(info: Dictionary, dealt: float, part_hit: bool) -> void:
	var src = info.get("src")
	var by_pl: bool = src != null and is_instance_valid(src) and src == _target()
	if by_pl:
		_hit_by_pl = 0.0
		_pl_act_hit = true
		if info.get("melee", false):
			habits.melee = float(habits.melee) + 1.0
		elif str(info.get("school", "")) != "" or str(info.get("ab", "")) != "":
			habits.spell = float(habits.spell) + 1.0
		else:
			habits.ranged = float(habits.ranged) + 1.0
		var dt_s := str(info.get("dtype", "slash"))
		var dh: Dictionary = habits.dtype
		dh[dt_s] = float(dh.get(dt_s, 0.0)) + 1.0
	# fury: losing a quarter of the health ≈ +22
	fury = minf(100.0, fury + dealt / maxf(1.0, b.max_hp) * 90.0)
	if not crit_fury_done and b.hp < b.max_hp * 0.25:
		crit_fury_done = true
		fury = 100.0
	_poise_hit(info, dealt, part_hit)

func _poise_hit(info: Dictionary, dealt: float, part_hit: bool) -> void:
	if poise_immune > 0.0 or b.statuses.has("staggered") or dealt <= 0.0:
		return
	var w := 1.0
	var src = info.get("src")
	var wc := ""
	if src != null and is_instance_valid(src) and src.has_method("weapon_cat"):
		wc = str(src.weapon_cat())
	if info.get("finisher", false) or info.get("heavy", false) or float(info.get("knock", 0.0)) >= 6.0 or (info.get("melee", false) and wc in ["heavy", "hammer", "mace"]):
		w = 2.0
	elif info.get("melee", false) and wc in ["dagger", "unarmed", "fist"]:
		w = 0.6
	elif str(info.get("proj", "")) != "" and str(info.get("school", "")) == "":
		w = 0.5
	elif str(info.get("school", "")) != "":
		w = 0.8
	if part_hit:
		w *= 1.5
	if fury_t > 0.0:
		w *= 0.4
	if exhausted_t > 0.0:
		w *= 1.5
	poise -= dealt * w
	poise_regen_t = 4.0
	if poise <= 0.0:
		break_poise("Стойка сломлена!")

## Stagger window: the boss is down (not invulnerable), takes more damage,
## then becomes immune to staggers for a while and a little tougher.
func break_poise(why: String, dur_k := 1.0) -> void:
	if b.is_dead:
		return
	if b.statuses.has("staggered") or b.statuses.has("stun") or _stun_gap > 0.0:
		# no stun chains: a second blow inside the gap opens a damage window
		# (exposed — the hit cap opens, +20 % damage) instead of a longer stun
		if not b.statuses.has("exposed"):
			b.apply_status("exposed", 2.0 * dur_k)
			stats.break_to_window = int(stats.get("break_to_window", 0)) + 1
			VFX.text(b.chest() + Vector3(0, 1.3, 0), why, Color(1.0, 0.85, 0.35), 1.0)
		return
	stats.poise_breaks += 1
	var dur: float = (2.4 if arch == "titan" else 2.0) * float(D.recover) * dur_k
	stats.stun_s = float(stats.get("stun_s", 0.0)) + dur
	_stun_gap = dur + 8.0
	combo = {}
	parry_t = 0.0
	_set_guard(false)
	b.act = {}
	b.statuses["stun"] = {"t": dur}
	b.statuses["staggered"] = {"t": dur + 0.4}
	poise_max = minf(poise_base * 1.6, poise_max * 1.2)
	poise = poise_max
	poise_immune = dur + 14.0
	cc_gap = dur + 1.5
	fury = minf(100.0, fury + 10.0)
	VFX.text(b.chest() + Vector3(0, 1.3, 0), why, Color(1.0, 0.85, 0.35), 1.3)
	VFX.ring(b.global_position, 3.0 * b._scale(), Color(1.0, 0.85, 0.4), 0.5)
	Audio.play_sfx("impact_heavy", b.global_position, -2.0)
	if b.rig:
		b.rig.on_hit(-b.facing, true)

## Crowd control on a boss (Actor.apply_status): diminishing returns, no
## stun right after a stun, CC turns into poise damage. Returns the new
## duration (0 = shrugged off).
func cc_filter(id: String, dur: float) -> float:
	if b.statuses.has("staggered"):
		return 0.0
	if id in ["stun", "freeze", "stasis", "knockdown", "fear"]:
		if poise_immune <= 0.0:
			poise -= poise_max * clampf(dur * 0.3, 0.1, 0.5)
			poise_regen_t = 4.0
			if poise <= 0.0:
				break_poise("Оглушён!")
				return 0.0
		if cc_gap > 0.0:
			stats.cc_shrugged += 1
			return 0.0
		var k := 0.35 / (1.0 + cc_load)
		if fury_t > 0.0:
			k *= 0.25
		dur *= k
		cc_load += 1.0
		if dur < 0.2:
			stats.cc_shrugged += 1
			if _line_t <= 0.0:
				VFX.text(b.chest() + Vector3(0, 1.0, 0), "Устоял", Color(0.85, 0.85, 0.9), 0.9)
			return 0.0
		cc_gap = dur + 1.2
		combo = {}
		return dur
	return dur

# ================================================================== adaptation
func _adapt_tick() -> void:
	_adapt_t -= float(D.think)
	if _adapt_t > 0.0:
		return
	_adapt_t = 2.0
	var adapt_k: float = float(D.adapt)
	var mel: float = habits.melee
	var rng: float = float(habits.ranged) + float(habits.spell)
	var total: float = mel + rng
	var nf := {}
	if mel > 5.0 and mel > total * 0.7:
		nf["melee"] = true
	var far_share: float = float(habits.far) / maxf(1.0, float(habits.far) + float(habits.near))
	if far_share > 0.62 and rng > 4.0:
		nf["kite"] = true
	var dl: float = habits.dodge_l
	var dr: float = habits.dodge_r
	if dl + dr >= 3.5:
		if dl > (dl + dr) * 0.7:
			nf["side_l"] = true
		elif dr > (dl + dr) * 0.7:
			nf["side_r"] = true
	if float(habits.block) > 5.0:
		nf["blocker"] = true
	if float(habits.spell) > 4.0 and float(habits.spell) > total * 0.5:
		nf["caster"] = true
	# one element again and again: a resistance that grows to a cap and
	# fades when the hero changes (shown, never silent)
	var dh: Dictionary = habits.dtype
	var dsum := 0.0
	var dom := ""
	var dmax := 0.0
	for k in dh:
		dsum += float(dh[k])
		if float(dh[k]) > dmax:
			dmax = float(dh[k])
			dom = str(k)
	var cap: float = float(D.adapt_cap)
	for k in adapt.keys():
		if k != dom or dmax < dsum * 0.6:
			adapt[k] = maxf(0.0, float(adapt[k]) - 0.02)
			if float(adapt[k]) <= 0.0:
				adapt.erase(k)
	if dom != "" and dmax > 6.0 and dmax > dsum * 0.6:
		var before := float(adapt.get(dom, 0.0))
		adapt[dom] = minf(cap, before + 0.035 * adapt_k)
		nf["element"] = dom
		if before <= 0.0:
			stats.adapt += 1
			VFX.text(b.chest() + Vector3(0, 1.6, 0), "Адаптация: %s" % _dtype_name(dom), Color(0.9, 0.7, 1.0), 1.2)
			_say("adapt_element")
	for k in nf:
		if not flags.has(k):
			stats.adapt += 1
			_say("adapt_" + str(k).replace("side_l", "side").replace("side_r", "side"))
	flags = nf

static func _dtype_name(d: String) -> String:
	return {"fire": "огонь", "ice": "лёд", "lightning": "молния", "dark": "тьма", "time": "время", "energy": "энергия", "slash": "рубящий",
		"pierce": "колющий", "blunt": "дробящий", "poison": "яд", "earth": "земля", "light": "свет", "holy": "свет", "air": "воздух"}.get(d, d)

## Damage share the boss currently shrugs off against this element.
func adapt_resist(dtype: String) -> float:
	return float(adapt.get(dtype, 0.0))

## Rivals: what the boss remembers of the hero (saved in its record).
func export_habits() -> Dictionary:
	var dh: Dictionary = (habits.dtype as Dictionary).duplicate()
	return {"melee": habits.melee, "ranged": habits.ranged, "spell": habits.spell, "dtype": dh, "dodge_l": habits.dodge_l,
		"dodge_r": habits.dodge_r, "far": habits.far, "near": habits.near, "block": habits.block, "flags": flags.duplicate()}

## A returning boss starts with the hero's habits in mind (it was there).
func import_habits(h: Dictionary) -> void:
	if h.is_empty():
		return
	for k in ["melee", "ranged", "spell", "dodge_l", "dodge_r", "far", "near", "block"]:
		habits[k] = float(h.get(k, 0.0)) * 0.8
	habits.dtype = (h.get("dtype", {}) as Dictionary).duplicate()
	_adapt_t = 0.0
	stats.rival_preload += 1
	_adapt_tick()
	# the hero is told what it remembers — preparation from history, not a
	# hidden stat boost
	var what: Array = []
	if flags.has("melee"):
		what.append("ваши клинки — ждёт удара и ищет момент для контратаки")
	if flags.has("kite"):
		what.append("вашу стрельбу издалека — сразу пойдёт на сближение")
	if flags.has("caster"):
		what.append("ваши заклинания — будет срывать их подготовку")
	if flags.has("side_l") or flags.has("side_r"):
		what.append("куда вы уклоняетесь")
	if flags.has("element"):
		what.append("вашу любимую стихию")
	if not what.is_empty():
		Events.banner.emit("Он помнит прошлую битву", "%s помнит %s." % [b.display_name, ", ".join(what.slice(0, 2))], Color(1.0, 0.6, 0.35))

# ================================================================== tactics
func _choose_tactic() -> void:
	var pl = _target()
	if pl == null:
		return
	if tactic_t < 1.1 and not (tactic == "counter" and _wait_t > 1.8):
		return
	var d: float = pl.global_position.distance_to(b.global_position)
	var hpf: float = b.hp / maxf(1.0, b.max_hp)
	var st: float = b.stamina / maxf(1.0, b.max_stamina)
	var mp: float = b.mana / maxf(1.0, b.max_mana)
	var sc := {}
	var ranged_arch: bool = bool(A.get("keep_away", false))
	if fury_t > 0.0:
		sc["fury"] = 9.0
	if ranged_arch:
		sc["spacing"] = 0.7
		sc["aggress"] = 0.25 + (0.4 if pl.hp < pl.max_hp * 0.3 else 0.0) + (0.25 if flags.has("kite") else 0.0)
		sc["retreat"] = 0.85 if mp < 0.18 and arch != "gunner" else 0.0
		if arch == "gunner":
			sc["flank"] = 0.35
	else:
		sc["aggress"] = 0.55 + float(A.aggr) * 0.4 + (0.2 if d > 6.0 else 0.0) + (0.25 if flags.has("kite") else 0.0)
		if bool(A.get("block", false)) and guard_broken_t <= 0.0 and not two_handed:
			sc["defend"] = 0.3 + (0.3 if float(habits.melee) > 3.0 else 0.0) + (0.25 if hpf < 0.5 else 0.0) + (0.2 if flags.has("kite") and A.get("shield_proj", false) else 0.0)
		if bool(A.get("parry", false)):
			sc["counter"] = 0.2 + (0.45 if flags.has("melee") else 0.0) + float(D.react) * 0.3
		sc["flank"] = 0.15 + (0.5 if flags.has("blocker") else 0.0) + (0.2 if arch in ["duelist", "beast"] else 0.0)
		if st < 0.15:
			sc["retreat"] = 0.9
	var best := tactic
	var bs := -1.0
	for k in sc:
		var v: float = float(sc[k]) + randf() * 0.12
		if v > bs:
			bs = v
			best = str(k)
	if best != tactic:
		tactic = best
		tactic_t = 0.0
		_wait_t = 0.0
		flank_dir = 1.0 if randf() < 0.5 else -1.0
		stats.tactics[best] = int(stats.tactics.get(best, 0)) + 1
	if tactic != "defend" and tactic != "counter" and guard:
		_set_guard(false)

# ================================================================== per frame
## The fight itself. Called by BossBrain every frame the boss can act and is
## not locked in a scripted cast. Returns true when it handled the frame.
func drive(delta: float, d: float, dir: Vector3) -> bool:
	var pl = _target()
	if pl == null:
		return false
	_track(delta, pl)
	if exhausted_t > 0.0:
		# exhausted after fury: heavy breathing, no attacks — the window to punish
		b.move_input = Vector3.ZERO
		_set_guard(false)
		return true
	if parry_t > 0.0 or parry_recover > 0.0:
		b.move_input = Vector3.ZERO
		return true
	if not combo.is_empty():
		_combo_tick(delta, d, dir, pl)
		return true
	if b.busy():
		b.move_input = b.move_input * 0.5
		return true
	if _react(d, dir, pl):
		return true
	if _try_arts(d, dir, pl):
		return true
	if b.brain.global_cd <= 0.0 and b.brain._try_ability(d, dir):
		return true
	_move_and_fight(delta, d, dir, pl)
	return true

## Limited turning while winding up (no instant 180° snap), aimed at where
## the hero will be — and at the side the hero likes to dodge to.
func _track(delta: float, pl) -> void:
	if b.act.is_empty() or b.act.get("done", false) or not b.act.get("data", {}).get("track", false):
		return
	var left: float = float(b.act.dur) * float(b.act.impact) - float(b.act.t)
	if left < 0.12:
		return
	var want: Vector3 = _aim_dir(pl, 0.25)
	var ang: float = b.facing.signed_angle_to(want, Vector3.UP)
	var maxr: float = deg_to_rad(float(A.turn)) * delta * (1.3 if fury_t > 0.0 else 1.0)
	b.facing = b.facing.rotated(Vector3.UP, clampf(ang, -maxr, maxr)).normalized()

func _aim_dir(pl, lead: float) -> Vector3:
	var p: Vector3 = pl.global_position + Vector3(pl.velocity.x, 0.0, pl.velocity.z) * lead
	var to: Vector3 = p - b.global_position
	to.y = 0.0
	if to.length() < 0.05:
		return b.facing
	var dir := to.normalized()
	if flags.has("side_l") or flags.has("side_r"):
		var sgn := 1.0 if flags.has("side_r") else -1.0
		dir = dir.rotated(Vector3.UP, -sgn * deg_to_rad(16.0))
	return dir

func _reach() -> float:
	return b.natural_range + 0.6

# ------------------------------------------------------------------ reactions
func _react(d: float, dir: Vector3, pl) -> bool:
	if _pl_act == null or _pl_act_checked:
		return false
	var pa: Dictionary = pl.act
	if pa.is_empty() or pa.get("done", false):
		return false
	_pl_act_checked = true
	var nm := str(pa.get("name", ""))
	var to_b: Vector3 = b.global_position - pl.global_position
	to_b.y = 0.0
	var facing_me: bool = to_b.length() < 0.1 or pl.facing.dot(to_b.normalized()) > 0.5
	var react: float = float(D.react)
	# a melee swing coming at the boss: parry (rate-limited, a real window)
	if nm == "melee" and facing_me and d <= float(pl.weapon_range()) + b.radius() + 1.2:
		if bool(A.get("parry", false)) and parry_cd <= 0.0 and guard_broken_t <= 0.0 and b.stamina > 12.0:
			var ch := react * (1.5 if flags.has("melee") else 1.0) * (1.0 if tactic in ["counter", "defend"] else 0.55)
			if randf() < ch:
				_parry_start()
				return true
		if bool(A.get("block", false)) and tactic in ["defend", "counter"] and guard_hp > 0.0 and not two_handed:
			_set_guard(true)
	# a shot / a spell being prepared: a physical side step (no teleport)
	if nm in ["shoot", "spell", "skill"] or (nm == "melee" and pl.is_ranged()):
		if bool(A.get("sidestep", false)) and sidestep_cd <= 0.0 and b.stamina > 18.0 and d > 3.0:
			var ch2 := react * 0.7 * (1.4 if flags.has("caster") or flags.has("kite") else 1.0)
			if randf() < ch2:
				var right: Vector3 = dir.cross(Vector3.UP).normalized()
				var sgn := 1.0 if randf() < 0.5 else -1.0
				if b.dash_to(right * sgn + dir * (0.3 if not A.get("keep_away", false) else -0.2), 3.6, Motion.dash_dur(3.6), "side", 16.0):
					sidestep_cd = float(D.sidestep_cd)
					stats.sidesteps += 1
					return true
		# a visible spell wind-up close enough: interrupt it with a gap closer
		if nm == "spell" and not A.get("keep_away", false) and d < 9.0 and dash_cd <= 0.0 and randf() < react:
			if _closer(d, dir, pl):
				return true
	return false

func _parry_start() -> void:
	stats.parry_try += 1
	parry_t = 0.42
	parry_cd = float(D.parry_cd)
	b.stamina -= 10.0
	b.start_action("skill", 0.5, 0.95, {"anim": "parry"})
	if b.rig:
		b.rig.trigger("parry")

## Called by Boss.take_damage before the hit lands: true = parried.
func try_parry(info: Dictionary) -> bool:
	if parry_t <= 0.0 or not info.get("melee", false):
		return false
	var src = info.get("src")
	if src == null or not is_instance_valid(src) or not (src is Actor):
		return false
	var to: Vector3 = src.global_position - b.global_position
	to.y = 0.0
	if to.length() > 0.1 and b.facing.dot(to.normalized()) < 0.3:
		return false              # only blows from the front
	parry_t = 0.0
	stats.parries += 1
	VFX.parry_fx(b.chest() + b.facing * 0.8, b.facing)
	VFX.text(b.chest() + Vector3(0, 1.1, 0), "Парировал!", Color(0.95, 0.95, 1.0))
	Audio.play_sfx("parry", b.global_position)
	src.act = {}
	src.apply_status("stun", 0.6)
	src.knockback = to.normalized() * 4.0 if to.length() > 0.1 else Vector3.ZERO
	# immediate riposte: one fast step
	b.act = {}
	_start_combo({"id": "riposte", "name": "Ответный удар", "steps": [{"a": "thrust", "w": 0.26, "dmg": 1.1, "arc": 70.0, "lunge": 1.4}]}, true)
	return true

## Guard (block): frontal melee (and arrows for shield bearers) lose most of
## their force until the guard meter breaks — heavy blows break it faster.
func try_block(info: Dictionary) -> float:
	var amount: float = float(info.get("amount", 0.0))
	if not guard or guard_hp <= 0.0:
		return amount
	var src = info.get("src")
	if src == null or not is_instance_valid(src):
		return amount
	var proj := str(info.get("proj", "")) != ""
	if not info.get("melee", false) and not (proj and A.get("shield_proj", false) and str(info.get("school", "")) == ""):
		return amount
	var to: Vector3 = src.global_position - b.global_position
	to.y = 0.0
	if to.length() > 0.1 and b.facing.dot(to.normalized()) < 0.35:
		return amount
	var heavy: bool = info.get("finisher", false) or info.get("heavy", false) or float(info.get("knock", 0.0)) >= 6.0
	guard_hp -= amount * (1.8 if heavy else 1.0)
	stats.blocks += 1
	VFX.block_fx(b.chest() + to.normalized() * 0.6, -to.normalized())
	Audio.play_sfx("block", b.global_position, -3.0)
	if guard_hp <= 0.0:
		_guard_break()
		return amount
	return amount * (1.0 - float(A.get("guard", 0.6)))

func _guard_break() -> void:
	stats.guard_breaks += 1
	_set_guard(false)
	guard_hp = 0.0
	guard_broken_t = 5.0
	fury = minf(100.0, fury + 15.0)
	VFX.text(b.chest() + Vector3(0, 1.2, 0), "Защита пробита!", Color(1.0, 0.8, 0.3), 1.2)
	b.apply_status("exposed", 2.5)
	if poise_immune <= 0.0:
		break_poise("Защита пробита!", 0.7)

func _set_guard(v: bool) -> void:
	guard = v
	b.blocking = v
	if b.rig:
		b.rig.blocking = v

# ------------------------------------------------------------------ movement
func _move_and_fight(delta: float, d: float, dir: Vector3, pl) -> void:
	var reach := _reach()
	var mv := Vector3.ZERO
	var sprint := false
	var right: Vector3 = dir.cross(Vector3.UP).normalized()
	strafe_t += delta
	match tactic:
		"spacing", "retreat":
			var band: Vector2 = A.range
			if tactic == "retreat" and arch in ["caster", "summoner"] and d > 7.0:
				# out of mana: it has to stop and gather it — a visible opening
				mv = Vector3.ZERO
				if _channel_t <= 0.0:
					_channel_t = 4.0
					stats.channels += 1
					b.start_action("skill", 1.2, 0.9, {"anim": "channel"})
					VFX.text(b.chest() + Vector3(0, 1.4, 0), "Собирает ману…", Color(0.6, 0.75, 1.0))
					b.apply_status("exposed", 4.0)
			elif d < band.x:
				mv = (-dir + right * flank_dir * 0.6).normalized()
				if d < 4.0 and dash_cd <= 0.0 and b.stamina > 20.0:
					if b.dash_to(-dir + right * flank_dir * 0.5, 4.5, Motion.dash_dur(4.5), "side", 18.0):
						dash_cd = 5.0
						stats.dashes += 1
						return
				if d <= reach and b.attack_cd <= 0.0:
					_start_melee(d, pl)
					return
			elif d > band.y:
				mv = dir
				sprint = d > band.y + 6.0
			else:
				if strafe_t > 2.6:
					strafe_t = 0.0
					flank_dir = -flank_dir
				mv = right * flank_dir * 0.8
			# a gun or a staff is a weapon too: aimed shots between abilities
			if d > 4.0 and d < 26.0 and _shot_t <= 0.0:
				_basic_shot(pl)
		"flank":
			var radial: float = clampf((d - (reach + 1.4)) * 0.6, -1.0, 1.0)
			mv = (right * flank_dir + dir * radial).normalized()
			if tactic_t > 1.4 and d <= reach + float(A.lunge):
				_start_melee(d, pl)
				return
			if A.get("keep_away", false) and _shot_t <= 0.0 and d > 4.0:
				_basic_shot(pl)
		"defend":
			if bool(A.get("block", false)) and not two_handed and guard_broken_t <= 0.0:
				_set_guard(true)
			if d > reach * 0.95:
				mv = _approach_dir(dir, pl, d)
			elif punish_t > 0.0 or tactic_t > 1.8:
				_set_guard(false)
				_start_melee(d, pl)
				return
		"counter":
			_wait_t += delta
			if bool(A.get("block", false)) and not two_handed and guard_broken_t <= 0.0:
				_set_guard(d < reach + 2.0)
			if d > reach * 1.15:
				mv = _approach_dir(dir, pl, d) * 0.7
			elif punish_t > 0.0 or _wait_t > 1.8:
				_set_guard(false)
				_start_melee(d, pl)
				return
		_:
			# aggress / fury
			if guard:
				_set_guard(false)
			# a titan never lets a hero hide behind its legs for long
			if behind_t > 2.5 and A.get("rear_guard", false) and b.attack_cd <= 0.0:
				behind_t = 0.0
				_start_combo({"id": "rear", "name": "Удар назад", "steps": [{"a": "slam", "w": 0.75, "dmg": 1.2, "arc": 360.0, "aoe": 4.5, "heavy": true, "tele": true}]}, false)
				return
			# the closer dash ends in a blow while the hero is still in reach
			if _dash_follow > 0.0 and b.dash_t <= 0.0 and d <= reach + float(A.lunge) * 0.8 and b.attack_cd <= 0.0:
				_dash_follow = 0.0
				stats.dash_strike = int(stats.get("dash_strike", 0)) + 1
				_start_melee(d, pl)
				if not combo.is_empty():
					return
			if d > reach * 0.9:
				mv = _approach_dir(dir, pl, d)
				if d > 6.0:
					far_t += delta
				else:
					far_t = 0.0
				sprint = far_t > (0.5 if flags.has("kite") else 0.9)
				if d > 6.5 and d < 18.0 and _closer(d, dir, pl):
					return
				# kited by a shooter: «Натиск» — head down, guard up, straight in
				if d > reach + 2.0 and advance_t <= 0.0 and advance_cd <= 0.0 and ADVANCE_DR.has(arch) \
						and (flags.has("kite") or (_hit_by_pl < 0.8 and pl.is_ranged() and float(habits.ranged) + float(habits.spell) > 4.0)):
					_start_advance()
				if advance_t > 0.0:
					sprint = true
					if d <= reach + 0.8:
						_end_advance()
				# a backing-off hero is opened on only when the step-in can reach
				var away_v: float = Vector3(pl.velocity.x, 0.0, pl.velocity.z).dot((pl.global_position - b.global_position).normalized())
				# a shooter / caster holding its distance steps back the moment the
				# wind-up shows: open only from close, get there by sprint / dash
				var holds_range: bool = flags.has("kite") or flags.has("caster") \
						or (pl.is_ranged() and float(habits.ranged) + float(habits.spell) > float(habits.melee) + 2.0)
				var open_r: float = reach + float(A.lunge) * (0.45 if away_v > 1.5 or holds_range else 1.0)
				if d <= open_r and b.attack_cd <= 0.0 and _combo_cd <= 0.0:
					_start_melee(d, pl)
					return
			else:
				far_t = 0.0
				_start_melee(d, pl)
				if not combo.is_empty():
					return
	_sprint(sprint, delta)
	b.move_input = _unstick(mv, delta)

## «Натиск» (§3 adaptation to kiting, §11 distance control): a melee boss
## that keeps being shot from range lowers its head and pushes through —
## frontal projectiles and spells lose part of their force for up to 4 s.
## Bounded (cool-down 11 s on Обычный), visible (a pose and an aura), and it
## ends the moment the boss reaches the hero; never against melee blows.
const ADVANCE_DR := {"knight": 0.55, "brute": 0.4, "titan": 0.35, "beast": 0.3, "duelist": 0.3}

func _start_advance() -> void:
	advance_t = 4.0
	advance_cd = 11.0 * float(D.recover) / 1.25 + 4.0
	stats.advance = int(stats.get("advance", 0)) + 1
	if arch == "knight" and not two_handed and guard_broken_t <= 0.0:
		_set_guard(true)
	VFX.text(b.chest() + Vector3(0, 1.4, 0), "Натиск!", Color(1.0, 0.7, 0.35), 1.0)
	VFX.ring(b.global_position, 2.2 * b._scale(), Color(1.0, 0.6, 0.3), 0.5)

func _end_advance() -> void:
	advance_t = 0.0
	if arch == "knight" and guard and tactic != "defend" and tactic != "counter":
		_set_guard(false)

## «Отражение» (§7): a knight's shield, a duelist's blade, a titan's
## closing armour plates against a stream of bullets / arrows. Starts only
## after the boss has really been shot many times in a short while, lasts
## 2.5 s, frontal projectiles only (spells and melee pass), then a visible
## opening; cool-down 10 s on Обычный. Flank it — or wait it out.
const DEFLECT_DR := {"knight": 0.75, "duelist": 0.6, "titan": 0.5}

func _start_deflect() -> void:
	deflect_t = 2.5
	deflect_cd = 10.0 * float(D.recover) / 1.25 + 2.5
	_proj_heat = 0.0
	stats.deflect = int(stats.get("deflect", 0)) + 1
	if arch == "knight" and not two_handed and guard_broken_t <= 0.0:
		_set_guard(true)
	var txt := {"knight": "Щит против стрел!", "duelist": "Отбивает выстрелы!", "titan": "Броня смыкается!"}
	VFX.text(b.chest() + Vector3(0, 1.4, 0), str(txt.get(arch, "Отражение!")), Color(0.75, 0.85, 1.0), 1.0)

func deflect_dr(info: Dictionary) -> float:
	if info.get("melee", false) or str(info.get("school", "")) != "":
		return 0.0
	var is_proj: bool = str(info.get("proj", "")) != ""
	if is_proj:
		var srcp = info.get("src")
		if srcp != null and is_instance_valid(srcp) and srcp == _target():
			_proj_heat += 1.0
	if deflect_t <= 0.0 or not is_proj:
		return 0.0
	var src = info.get("src")
	if src == null or not is_instance_valid(src):
		return 0.0
	var to: Vector3 = src.global_position - b.global_position
	to.y = 0.0
	if to.length() < 0.1 or b.facing.dot(to.normalized()) < 0.3:
		return 0.0
	stats.deflect_soak = float(stats.get("deflect_soak", 0.0)) + float(info.get("amount", 0.0)) * float(DEFLECT_DR.get(arch, 0.0))
	if randf() < 0.15:
		VFX.parry_fx(b.chest() + to.normalized() * 0.8, to.normalized())
	return float(DEFLECT_DR.get(arch, 0.0))

func advance_dr(info: Dictionary) -> float:
	if advance_t <= 0.0 or info.get("melee", false):
		return 0.0
	var src = info.get("src")
	if src == null or not is_instance_valid(src):
		return 0.0
	var to: Vector3 = src.global_position - b.global_position
	to.y = 0.0
	if to.length() < 0.1 or b.facing.dot(to.normalized()) < 0.35:
		return 0.0                     # flanked or shot in the back: full damage
	stats.advance_soak = float(stats.get("advance_soak", 0.0)) + float(info.get("amount", 0.0)) * float(ADVANCE_DR.get(arch, 0.0))
	return float(ADVANCE_DR.get(arch, 0.0))

## Approach: toward where the hero will be; weave sideways while the hero
## is shooting at it (projectiles really miss a weaving body).
func _approach_dir(dir: Vector3, pl, d: float) -> Vector3:
	var lead := clampf(d / maxf(1.0, b.speed()), 0.0, 0.8) * (1.0 if flags.has("kite") else 0.5)
	var p: Vector3 = pl.global_position + Vector3(pl.velocity.x, 0.0, pl.velocity.z) * lead
	var to: Vector3 = p - b.global_position
	to.y = 0.0
	var mv: Vector3 = to.normalized() if to.length() > 0.1 else dir
	if _hit_by_pl < 1.5 and pl.is_ranged() and d > 5.0 and arch != "titan":
		var right: Vector3 = mv.cross(Vector3.UP).normalized()
		mv = (mv + right * sin(Time.get_ticks_msec() / 1000.0 * 3.2) * 0.55).normalized()
	return mv

## A rock, a tree or a wall between the boss and the hero: slide along it,
## and if the body still has not moved for a second, step around it.
func _unstick(mv: Vector3, delta: float) -> Vector3:
	if mv.length() < 0.1:
		_stuck_t = 0.0
		_stuck_pos = b.global_position
		return mv
	if _side_t > 0.0:
		_side_t -= delta
		return (mv * 0.35 + _side_dir).normalized() * mv.length()
	if b.is_on_wall():
		var n: Vector3 = b.get_wall_normal()
		n.y = 0.0
		if n.length() > 0.1 and mv.dot(n) < 0.0:
			var sl: Vector3 = mv.slide(n.normalized())
			if sl.length() > 0.2:
				mv = sl.normalized() * mv.length()
	_stuck_t += delta
	if _stuck_t >= 1.0:
		var moved: float = Vector2(b.global_position.x - _stuck_pos.x, b.global_position.z - _stuck_pos.z).length()
		if moved < 0.7 and b.dash_t <= 0.0:
			_side_dir = mv.cross(Vector3.UP).normalized() * (1.0 if randf() < 0.5 else -1.0)
			_side_t = 0.9
			stats.unstick = int(stats.get("unstick", 0)) + 1
		_stuck_t = 0.0
		_stuck_pos = b.global_position
	return mv

func _sprint(on: bool, delta: float) -> void:
	if on and b.stamina > 8.0:
		b.stamina -= 9.0 * delta
		stats.sprint_s = float(stats.sprint_s) + delta
		_sprint_t -= delta
		if _sprint_t <= 0.0 or not b.statuses.has("boss_sprint"):
			_sprint_t = 0.25
			b.apply_status("boss_sprint", 0.4, {"mods": {"speed": float(A.get("sprint", 1.3)) - 1.0}})

## Close the distance with what the body really allows: a physical dash or
## a leap (cool-down, stamina); abilities like charge / leap / dive come
## through the ability scoring with a bonus when the hero keeps away.
func _closer(d: float, dir: Vector3, pl) -> bool:
	if dash_cd > 0.0 or b.stamina < 25.0:
		return false
	match str(A.get("closer", "none")):
		"dash":
			var dist: float = minf(d - _reach() * 0.8, 7.5)
			if dist < 2.0:
				return false
			if b.dash_to(_aim_dir(pl, 0.3), dist, Motion.dash_dur(dist), "charge", 25.0):
				dash_cd = 6.0 * (0.7 if flags.has("kite") else 1.0)
				_dash_follow = Motion.dash_dur(dist) + 0.6
				stats.closers += 1
				return true
		"leap":
			if d < 9.0:
				dash_cd = 6.0
				stats.closers += 1
				_start_combo(DBBossStyles.COMBOS.beast[1], false)
				return true
	return false

## Guns and staffs: an aimed single shot (half a blow) between abilities.
func _basic_shot(pl) -> void:
	# only in the gaps between abilities (a cast coming up soon takes the turn)
	if b.brain != null and float(b.brain.global_cd) < 0.6:
		return
	var caster: bool = arch in ["caster", "summoner"]
	_shot_t = (2.4 if caster else 1.7) * (0.75 if fury_t > 0.0 else 1.0)
	var aim: Vector3 = _aim_dir(pl, 0.35)
	var kind := "magic" if arch in ["caster", "summoner"] else "bullet"
	var anim := "cast" if kind == "magic" else "shoot"
	b.face_dir(aim)
	stats.shots += 1
	b.start_action("skill", 0.55, 0.6, {"anim": anim, "cb": func():
		if not is_instance_valid(b) or b.is_dead:
			return
		var dmg: Dictionary = b.brain._dmg({"dmg": 0.45 if arch in ["caster", "summoner"] else 0.55})
		var col: Color = Combat.element_color(b.natural_dtype)
		Projectile.spawn(b, b.chest() + b.facing * 1.0, b.facing * (22.0 if kind == "magic" else 38.0), dmg, kind, {"range": 30.0, "color": col})
		Audio.play_sfx("fire_cast" if kind == "magic" else "gun_rifle", b.global_position, -4.0)})

# ------------------------------------------------------------------ combos
func _start_melee(d: float, pl) -> void:
	if b.attack_cd > 0.0 or b.busy() or _combo_cd > 0.0:
		return
	var lib: Array = DBBossStyles.combos_for(arch, two_handed)
	if lib.is_empty():
		return
	# choose a string: not one of the last two, guard breakers against a
	# blocker, long strings when the hero is recovering
	var best: Dictionary = {}
	var bs := -1.0
	for c in lib:
		var s := 1.0 + randf() * 0.6
		if str(c.id) in recent:
			s -= 0.9
		var has_heavy := false
		var has_feint := false
		for st in c.steps:
			if st.get("heavy", false) or st.get("bash", false):
				has_heavy = true
			if st.get("feint", false):
				has_feint = true
		if flags.has("blocker") and has_heavy:
			s += 0.7
		if (flags.has("side_l") or flags.has("side_r") or flags.has("melee")) and has_feint:
			s += 0.5 * float(D.feint) * 2.0
		if has_feint and randf() > float(D.feint) + 0.2:
			s -= 0.4
		if punish_t > 0.0:
			s += 0.15 * float(c.steps.size())
		if s > bs:
			bs = s
			best = c
	if best.is_empty():
		return
	_start_combo(best, punish_t > 0.0)
	if punish_t > 0.0:
		stats.punish += 1
		punish_t = 0.0

func _start_combo(c: Dictionary, fast: bool) -> void:
	var steps: Array = (c.steps as Array).duplicate(true)
	# harder settings and the fury / last stand add a step to long strings
	var extra := int(D.combo_bonus) + (1 if fury_t > 0.0 else 0) + phase_combo
	if extra > 0 and steps.size() >= 2:
		for i in mini(extra, 2):
			var s2: Dictionary = (steps[steps.size() - 2] as Dictionary).duplicate()
			s2.erase("feint")
			steps.insert(steps.size() - 1, s2)
	combo = {"id": str(c.id), "steps": steps, "i": 0, "gap": 0.0, "fast": fast}
	recent.push_front(str(c.id))
	if recent.size() > 2:
		recent.pop_back()
	stats.combos += 1
	var ids: Dictionary = stats.get("combo_ids", {})
	ids[str(c.id)] = int(ids.get(str(c.id), 0)) + 1
	stats["combo_ids"] = ids
	_combo_step()

func _combo_tick(delta: float, d: float, dir: Vector3, pl) -> void:
	b.move_input = Vector3.ZERO
	if not b.act.is_empty():
		return
	combo.gap = float(combo.gap) - delta
	if float(combo.gap) > 0.0:
		return
	combo.i = int(combo.i) + 1
	if int(combo.i) >= (combo.steps as Array).size():
		combo = {}
		b.attack_cd = 1.1 * float(D.recover) * (0.7 if fury_t > 0.0 else 1.0)
		_combo_cd = 0.4
		return
	# the hero left: the string ends (no swinging at empty air across the hall)
	if d > _reach() + float(A.lunge) + 0.6:
		combo = {}
		b.attack_cd = 0.35
		_combo_cd = 0.0
		stats.combo_cut = int(stats.get("combo_cut", 0)) + 1
		return
	_combo_step()

func _combo_step() -> void:
	var pl = _target()
	var st: Dictionary = combo.steps[int(combo.i)]
	var w: float = maxf(0.25, float(st.get("w", 0.45)) * float(D.tele) * (0.85 if fury_t > 0.0 else 1.0) * (0.8 if combo.get("fast", false) else 1.0) / phase_speed)
	var heavy: bool = st.get("heavy", false)
	var rec: float = (0.22 + 0.12 * float(st.get("dmg", 1.0))) * float(D.recover) * (1.35 if heavy else 1.0)
	if st.get("feint", false):
		rec = 0.05
	var dur := w + rec
	if pl != null:
		b.face_dir(_aim_dir(pl, 0.2))
	var step := st
	b.start_action("skill", dur, w / dur, {"anim": str(st.get("a", "slash")), "heavy": heavy, "track": true, "boss_step": true,
		"cb": func(): _strike(step)})
	combo.gap = 0.08 if not st.get("feint", false) else 0.0
	if st.get("tele", false):
		var r: float = float(st.get("aoe", 0.0))
		if r > 0.0:
			VFX.telegraph(b.global_position, r * maxf(1.0, b._scale() * 0.6), w, Color(1.0, 0.25, 0.1))
		else:
			VFX.telegraph(b.global_position, b.natural_range + 0.8 + float(st.get("r", 0.0)), w, Color(1.0, 0.25, 0.1), "cone", b.facing, float(st.get("arc", 120.0)))
	# the step-in: a short physical lunge toward the hero during the wind-up
	var lunge: float = float(st.get("lunge", 0.0))
	if pl != null and pl.global_position.distance_to(b.global_position) > _reach():
		# out of reach: every step carries the body forward (a physical step-in)
		lunge = maxf(lunge, float(A.lunge))
	if lunge > 0.0 and pl != null:
		var dd: float = pl.global_position.distance_to(b.global_position) - _reach() * 0.75
		var go := clampf(dd, 0.0, lunge)
		if go > 0.4:
			b.get_tree().create_timer(w * 0.45, false).timeout.connect(func():
				if is_instance_valid(b) and not b.is_dead and b.can_act():
					b.dash_to(b.facing, go, clampf(go / 14.0, 0.12, 0.3), "step"))
	if st.get("feint", false):
		stats.feints += 1
		# the wind-up is shown, then broken off: the real blow follows
		b.get_tree().create_timer(w * 0.7, false).timeout.connect(func():
			if is_instance_valid(b) and not b.is_dead and not combo.is_empty():
				b.act = {})

func _strike(st: Dictionary) -> void:
	if st.get("feint", false) or b.is_dead:
		return
	stats.swings += 1
	var mk := 0.7 if A.get("keep_away", false) else 1.0
	var info: Dictionary = b.brain._dmg({"dmg": float(st.get("dmg", 1.0)) * mk})
	info.melee = true
	info.knock = 6.5 if st.get("heavy", false) else 4.0
	if st.get("heavy", false):
		info.heavy = true
	var rng: float = b.natural_range + 0.8 + float(st.get("r", 0.0))
	var hits: Array = Combat.melee(b, rng, float(st.get("arc", 120.0)), info)
	var aoe: float = float(st.get("aoe", 0.0))
	if aoe > 0.0:
		var r2: float = aoe * maxf(1.0, b._scale() * 0.6)
		VFX.ground_impact(b.global_position + b.facing * 0.5, r2)
		VFX.shake(0.25)
		for a in Game.actors_near(b.global_position, r2 + 1.0):
			if a == b or a.is_dead or not Game.can_damage(b, a):
				continue
			var already := false
			for h in hits:
				if h.target == a:
					already = true
			if already:
				continue
			if a.global_position.distance_to(b.global_position) - a.radius() <= r2:
				var i2: Dictionary = info.duplicate()
				i2.melee = false
				i2.amount = float(info.amount) * 0.7
				if Combat.deal(b, a, i2) > 0.0:
					hits.append({"target": a})
	if st.get("bash", false):
		for h in hits:
			var t = h.target
			if is_instance_valid(t) and not t.is_dead:
				if t.get("blocking") == true:
					t.stamina -= 35.0      # a shield bash breaks a turtle's guard
				else:
					t.apply_status("stun", 0.35)
	Audio.play_sfx("swing_heavy", b.global_position, -2.0)
	if not hits.is_empty():
		stats.hits += 1

## Perfect parry by the hero (Clash): the string breaks, poise takes a big
## blow (a stagger when it is low), never an unconditional stun.
func on_perfect_parried() -> void:
	combo = {}
	parry_t = 0.0
	b.act = {}
	stats.perfect_parried = int(stats.get("perfect_parried", 0)) + 1
	if poise_immune <= 0.0:
		poise -= poise_max * 0.55
		poise_regen_t = 4.0
		if poise <= 0.0:
			break_poise("Сокрушающее парирование!")
			b.apply_status("vulnerable", 3.0)
			return
	if _stun_gap <= 0.0 and not b.statuses.has("staggered"):
		# a perfect parry of a heavy blow makes it reel — once in a while:
		# the next parries inside the gap open it up without a stun
		var dur := 1.5 * float(D.recover) / 1.25
		b.statuses["stun"] = {"t": dur}
		_stun_gap = dur + 6.0
		cc_gap = dur + 1.0
		b.apply_status("vulnerable", 3.0)
		return
	b.apply_status("exposed", 1.5)
	b.apply_status("vulnerable", 1.5)

# ------------------------------------------------------------------ arts
## Legendary Arts with real mana and cool-down through AbilityExec; the
## higher ones (7th–10th of a discipline) only from the second phase on and
## once per phase.
func _try_arts(d: float, dir: Vector3, pl) -> bool:
	if b.data == null or b.data.techniques.is_empty() or _arts_t > 0.0 or b.busy():
		return false
	_arts_t = 1.2
	var best := ""
	var bs := 0.0
	for id in b.data.techniques:
		var e: Dictionary = DBTechniques.get_t(str(id))
		if e.is_empty() or b.skill_cd.has(str(id)):
			continue
		var pos := int(e.get("pos", 1))
		if pos >= 7 and (b.phase < 1 or bool(b.get_meta("art_used_%d_%s" % [b.phase, id], false))):
			continue
		var r: Dictionary = AbilityAI.score(b, e, pl, d)
		var s: float = float(r.get("s", 0.0))
		if s > bs:
			bs = s
			best = str(id)
	if best == "" or bs < 0.35:
		return false
	if b.use_ability(best, dir):
		var e2: Dictionary = DBTechniques.get_t(best)
		if int(e2.get("pos", 1)) >= 7:
			b.set_meta("art_used_%d_%s" % [b.phase, best], true)
		_arts_t = float(D.arts_cd)
		stats.arts += 1
		stats.arts_by[best] = int(stats.arts_by.get(best, 0)) + 1
		VFX.text(b.chest() + Vector3(0, 1.7, 0), DBTechniques.name_of(best), Color(1.0, 0.85, 0.45), 1.2)
		return true
	return false

# ------------------------------------------------------------------ abilities
## Mana price of a boss ability (casters must budget; others pay nothing).
func ability_cost(typ: String) -> float:
	if not arch in ["caster", "summoner"]:
		return 0.0
	var k: float = {"fan": 0.06, "missiles": 0.09, "beam": 0.1, "nova": 0.12, "strikes": 0.13, "volley": 0.15, "slowzone": 0.1,
		"summon": 0.2, "shield": 0.22, "blink": 0.06, "mines": 0.1, "chain": 0.1, "portal": 0.0, "decoys": 0.12, "ethereal": 0.1,
		"regen": 0.18, "ages_wrath": 0.25, "echo_strike": 0.12, "web": 0.08, "roots": 0.1, "poison_zone": 0.1, "bone_wall": 0.08}.get(typ, 0.08)
	if not rune_ids.is_empty():
		k *= 0.5            # standing runes feed the caster
	return b.max_mana * k

## Situational weight from the mind (tactic, habits, chain, distance).
func ability_weight(typ: String, spec: Dictionary, d: float) -> float:
	var w := 1.0
	if flags.has("kite") and typ in DBBossStyles.CLOSERS:
		w += 0.6
	if flags.has("kite") and typ in ["fan", "missiles", "beam", "strikes", "volley", "rock_throw", "chain", "hook"]:
		w += 0.3
	if flags.has("melee") and typ in ["cleave", "spin", "nova", "slam", "quake", "tail", "pull"]:
		w += 0.35
	if flags.has("caster") and typ in ["charge", "leap", "hook", "blink", "dive"]:
		w += 0.3
	if not chain.is_empty():
		var want: String = chain[0]
		var fam: Array = DBBossStyles.CHAIN_PROJ if want == "proj" else DBBossStyles.CHAIN_STRONG
		w += 0.9 if typ in fam else -0.2
	if typ == "summon" and arch == "summoner" and b.phase >= 1:
		w += 0.2
	var cost := ability_cost(typ)
	if cost > b.mana:
		return 0.0
	if tactic == "retreat" and typ in ["blink", "shield", "summon", "slowzone"]:
		w += 0.4
	return maxf(0.0, w)

## After an ability: pay mana, advance the caster chain (area → projectile
## → strong), short global cool-down between chain links.
func on_ability(typ: String) -> float:
	var cost := ability_cost(typ)
	if cost > 0.0:
		b.mana = maxf(0.0, b.mana - cost)
		ManaSys.on_spent(b, cost, 2)
	var gcd := 1.8
	if arch in ["caster", "summoner"]:
		if not chain.is_empty():
			var want: String = chain[0]
			var fam: Array = DBBossStyles.CHAIN_PROJ if want == "proj" else DBBossStyles.CHAIN_STRONG
			if typ in fam:
				chain.pop_front()
				gcd = 0.7
		elif typ in DBBossStyles.CHAIN_AREA:
			chain = ["proj", "strong"]
			gcd = 0.7
	if fury_t > 0.0:
		gcd *= 0.7
	if chain.size() > 0 and gcd > 1.0:
		chain.clear()
	return gcd

## A blink buys distance, then the mage needs a moment to re-gather: no
## shots and no new cast for a short, readable window.
func after_blink() -> void:
	_shot_t = maxf(_shot_t, 1.2)
	if b.brain != null:
		b.brain.global_cd = maxf(b.brain.global_cd, 1.4 * float(D.recover))

# ================================================================== fury
func add_fury(v: float, why := "") -> void:
	fury = minf(100.0, fury + v)
	if why != "" and _line_t <= 0.0:
		VFX.text(b.chest() + Vector3(0, 1.5, 0), why, Color(1.0, 0.45, 0.3), 1.0)

func _enter_fury() -> void:
	fury = 0.0
	fury_t = 10.0
	stats.fury += 1
	combo = {}
	_set_guard(false)
	b.start_action("skill", 0.8, 0.9, {"anim": "roar"})
	b.apply_status("boss_fury", fury_t, {"mods": {"speed": 0.2, "aspd": 0.25}})
	VFX.text(b.chest() + Vector3(0, 1.8, 0), "ЯРОСТЬ", Color(1.0, 0.3, 0.2), 1.6)
	VFX.ring(b.global_position, 5.0, Color(1.0, 0.3, 0.15), 0.6)
	Audio.play_sfx("boss_roar", b.global_position)
	b.brain._rage_aura()
	_say("fury", true)

func _end_fury() -> void:
	stats.exhausted += 1
	exhausted_t = 3.5 * float(D.recover)
	fury_cd = float(D.fury_cd)
	b.apply_status("boss_exhausted", exhausted_t, {"mods": {"speed": -0.5}})
	b.apply_status("exposed", exhausted_t)
	VFX.text(b.chest() + Vector3(0, 1.6, 0), "Выдохся — бей!", Color(1.0, 0.9, 0.5), 1.3)
	var aura = b.rig.get_node_or_null("RageAura") if b.rig else null
	if aura != null and b.phase < 2:
		aura.queue_free()

# ================================================================== phases
## Phase style (§5): how the boss fights from now on.
func on_phase(i: int, ph: Dictionary) -> void:
	var st := str(ph.get("style", ""))
	poise_immune = 0.0
	poise = poise_max
	if st == "":
		return
	var nm: String = DBBossStyles.STYLE_NAMES.get(st, st)
	VFX.text(b.chest() + Vector3(0, 2.2, 0), nm, Color(1.0, 0.75, 0.4), 1.6)
	match st:
		"drop_guard", "chains":
			# the shield goes: two hands on the weapon, faster, longer strings
			two_handed = true
			_set_guard(false)
			phase_dmg *= 1.15
			phase_speed *= 1.15
			phase_combo = 1
			if b.data != null and not b.data.inv.equipped("off").is_empty():
				b.data.inv.unequip("off")
				if b.rig and b.rig.has_method("set_gear"):
					b.rig.set_gear(b.data.inv.equip)
		"shell_break":
			# the shell falls: armour halves, the body underneath is faster
			for pn in b.parts.keys():
				if float(b.parts[pn]) > 0.0:
					b.parts[pn] = 0.0
					if b.rig and b.rig.has_method("break_part"):
						b.rig.break_part(pn)
			b.stats["armor"] = float(b.stats.get("armor", 0.0)) * 0.5
			b.base_speed *= 1.25
			phase_speed *= 1.2
			poise_max *= 0.85
		"overclock", "afterburner", "second_stance":
			phase_speed *= 1.2
			phase_combo = 1
			sidestep_cd = 0.0
		"berserk", "unstable", "bleed":
			phase_dmg *= 1.15
			phase_combo = 1
			fury = minf(100.0, fury + 40.0)
		"runes":
			_raise_runes()
		"ritual":
			_start_ritual()
		"awaken", "devour", "core":
			phase_speed *= 1.12
			phase_dmg *= 1.08
		"last_stand":
			phase_combo = 2
			phase_dmg *= 1.1
			poise_max *= 1.3
			poise = poise_max
			fury = 100.0
			fury_cd = 0.0
			_say("last", true)

# ------------------------------------------------------------------ weak points
## Runes (archmage / mage bosses): pylons around the hall feed a ward; the
## ward is a damage reduction (never invulnerability) and ends when the
## runes are broken (a stagger and a fury) or burn out after 90 s.
func _raise_runes() -> void:
	rune_ids.clear()
	var c: Vector3 = b.arena_center if b.arena_center != Vector3.ZERO else b.global_position
	var a0 := randf() * TAU
	for k in 3:
		var a := a0 + TAU * k / 3.0
		var p: Vector3 = MagicFX.ground_point(c + Vector3(cos(a), 0, sin(a)) * 9.5)
		var con := BossConstruct.spawn(b, "rune", p, b.max_hp * 0.025, 90.0)
		if con != null:
			rune_ids.append(con.get_instance_id())
			stats.constructs += 1
	if not rune_ids.is_empty():
		b.apply_status("rune_ward", 90.0, {"mods": {"taken_pct": -0.35}})
		Events.banner.emit("%s поднимает руны" % b.display_name, "Пока руны стоят, его защита и мана сильнее. Разбейте пилоны!", Color(0.6, 0.8, 1.0))

## Ritual (necromancer / swarm): a construct raises servants and, if left
## standing for 35 s, completes the ritual (stronger blows for the phase).
func _start_ritual() -> void:
	var p: Vector3 = MagicFX.ground_point(b.global_position - b.facing * 4.0)
	var con := BossConstruct.spawn(b, "ritual", p, b.max_hp * 0.04, 35.0)
	if con != null:
		ritual_id = con.get_instance_id()
		stats.constructs += 1
		_say("ritual", true)
		Events.banner.emit("Ритуал!", "%s начинает ритуал. Уничтожьте конструкт, пока ритуал не завершён." % b.display_name, Color(0.6, 1.0, 0.5))

func on_construct_destroyed(con) -> void:
	stats.constructs_broken += 1
	var id: int = con.get_instance_id()
	if id in rune_ids:
		rune_ids.erase(id)
		if rune_ids.is_empty():
			b.statuses.erase("rune_ward")
			b._recalc_buffs()
			Events.banner.emit("Руны разбиты!", "%s потерял защиту рун." % b.display_name, Color(0.6, 0.8, 1.0))
			b.apply_status("exposed", 4.0)
			add_fury(40.0)
			poise_immune = 0.0
			break_poise("Руны разбиты!", 1.2)
	elif id == ritual_id:
		ritual_id = 0
		Events.banner.emit("Ритуал прерван!", "%s в ярости — и открыт для удара." % b.display_name, Color(0.6, 1.0, 0.5))
		add_fury(40.0)
		poise_immune = 0.0
		break_poise("Ритуал прерван!", 1.3)
		# servants bound to the ritual crumble with it
		for a in Game.actors_near(b.global_position, 40.0):
			if a != b and not a.is_dead and a.has_meta("boss_add") and int(a.get_meta("boss_add")) == b.get_instance_id() and a.has_meta("ritual_bound"):
				a.die(null)

func on_construct_expired(con) -> void:
	var id: int = con.get_instance_id()
	if id in rune_ids:
		rune_ids.erase(id)
		if rune_ids.is_empty():
			b.statuses.erase("rune_ward")
			b._recalc_buffs()
	elif id == ritual_id:
		ritual_id = 0
		empowered = true
		Events.banner.emit("Ритуал завершён", "%s наполнен силой до конца фазы." % b.display_name, Color(0.8, 0.4, 0.4))

func on_part_broken(_pn: String) -> void:
	add_fury(30.0)
	break_poise("Часть разрушена!", 0.9)

func on_shield_broken() -> void:
	add_fury(25.0)

func on_ally_killed(important: bool) -> void:
	add_fury(35.0 if important else 6.0)

# ------------------------------------------------------------------ lines
func _say(key: String, force := false) -> void:
	var lines: Dictionary = style.get("lines", {})
	if not lines.has(key) or _said.has(key):
		return
	if _line_t > 0.0 and not force:
		return
	_said[key] = true
	_line_t = 4.0
	Events.notify.emit("%s: «%s»" % [b.display_name, str(lines[key])], Color(1.0, 0.75, 0.55))

func on_engaged() -> void:
	_say("start", true)
	# an old humiliation (it lost to this hero before) feeds the fury
	if b.has_meta("rival_id"):
		var r: Dictionary = Rivals.get_rec(str(b.get_meta("rival_id")))
		if int(r.get("losses", 0)) > 0:
			add_fury(30.0)
		import_habits(r.get("habits", {}))

func on_low_hp() -> void:
	_say("low")
