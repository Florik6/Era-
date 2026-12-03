class_name BossBalance
## Boss balance model (BOSSES UNLEASHED §6, §15). Health is not a number
## picked from a table: it is derived from the REAL damage a hero of that
## level deals (measured with tests/boss_probe.gd over five builds — sword
## and shield, two-hander, bow/rifle, daggers, fire mage — across all five
## eras) and the fight length the boss class should last:
##   mini 45–90 s · normal 2–4 min · strong dungeon 3–6 min ·
##   world 5–9 min · titan 6–12 min.
## Boss blows are measured against the HP of a hero of that level (a light
## blow ≈ 9 %, a heavy telegraphed one ≤ 35 %) instead of scaling
## blindly, and a volley's projectiles share one budget, so a single burst
## of bullets can no longer erase the hero in one frame.
## A single hit can take only a limited share of the boss's health (more
## while it is staggered or exposed), and the phase thresholds hold: one
## giant strike cannot skip a phase — no lone ability kills a boss.

## Target fight length (s) per boss class for the reference build, and the
## accepted range (used by tests and the report).
const TTK := {"mini": 65.0, "normal": 165.0, "strong": 240.0, "world": 380.0, "titan": 480.0}
const TTK_RANGE := {"mini": [45.0, 90.0], "normal": [120.0, 240.0], "strong": [180.0, 360.0], "world": [300.0, 540.0], "titan": [360.0, 720.0]}
## Per-hit damage cap (share of max HP): normal / while staggered or exposed.
const HIT_CAP := {"mini": [0.08, 0.12], "normal": [0.045, 0.075], "strong": [0.035, 0.06], "world": [0.03, 0.05], "titan": [0.025, 0.045]}
## Poise pool (share of the reference hero's 4 s of damage) per class.
const POISE := {"mini": 1.0, "normal": 1.4, "strong": 1.7, "world": 2.0, "titan": 2.6}

## «НАСТРОЙКИ → БОЙ → СЛОЖНОСТЬ БОССОВ». Difficulty is behaviour first:
## how fast the boss thinks and reacts, how often it may parry, how much it
## adapts, how short its recovery windows are, how long its strings get;
## health and damage change only a little.
const DIFF := {
	"normal": {"name": "Обычный", "think": 0.34, "react": 0.35, "parry_cd": 10.0, "sidestep_cd": 7.0, "adapt": 0.6, "adapt_cap": 0.2,
		"recover": 1.25, "hp": 1.0, "dmg": 1.0, "combo_bonus": 0, "fury_cd": 32.0, "tele": 1.0, "arts_cd": 30.0, "punish": 0.35, "feint": 0.25},
	"hard": {"name": "Сложный", "think": 0.28, "react": 0.55, "parry_cd": 8.0, "sidestep_cd": 5.5, "adapt": 0.8, "adapt_cap": 0.25,
		"recover": 1.1, "hp": 1.1, "dmg": 1.08, "combo_bonus": 0, "fury_cd": 28.0, "tele": 0.95, "arts_cd": 24.0, "punish": 0.55, "feint": 0.35},
	"legendary": {"name": "Легендарный", "think": 0.22, "react": 0.72, "parry_cd": 6.5, "sidestep_cd": 4.5, "adapt": 1.0, "adapt_cap": 0.3,
		"recover": 1.0, "hp": 1.2, "dmg": 1.16, "combo_bonus": 1, "fury_cd": 25.0, "tele": 0.9, "arts_cd": 20.0, "punish": 0.75, "feint": 0.45},
	"nightmare": {"name": "Кошмар", "think": 0.18, "react": 0.85, "parry_cd": 5.0, "sidestep_cd": 3.8, "adapt": 1.2, "adapt_cap": 0.35,
		"recover": 0.9, "hp": 1.3, "dmg": 1.25, "combo_bonus": 2, "fury_cd": 22.0, "tele": 0.85, "arts_cd": 16.0, "punish": 0.9, "feint": 0.55},
}
const DIFF_ORDER := ["normal", "hard", "legendary", "nightmare"]

## Probe-measured damage per second of a typical hero at level L.
## Base: ln-fit of the first measurement; ERA_K: the correction from the
## second, clean measurement (tests/boss_probe.gd, 15 core bosses × sword,
## two-hander, bow/firearm, fire mage; fresh bag, revived hero, no stray
## monsters). The mix weighs melee and ranged builds equally (geometric
## mean) but never so high that a melee hero's fight leaves the target
## window: k = min(mix, melee × 1.3). Firearms of eras 3–4 still kill
## faster than the window (see the report) — that is a weapon question,
## not something boss health should hide.
const ERA_L := [7.5, 14.5, 21.5, 28.5, 37.0]
const ERA_K := [1.0, 1.45, 1.3, 1.75, 2.5]

static func ref_dps(lvl: float) -> float:
	var k := float(ERA_K[0])
	if lvl >= float(ERA_L[ERA_L.size() - 1]):
		k = float(ERA_K[ERA_K.size() - 1])
	elif lvl > float(ERA_L[0]):
		for i in range(1, ERA_L.size()):
			if lvl <= float(ERA_L[i]):
				var f: float = (lvl - float(ERA_L[i - 1])) / (float(ERA_L[i]) - float(ERA_L[i - 1]))
				k = exp(lerpf(log(float(ERA_K[i - 1])), log(float(ERA_K[i])), f))
				break
	return 29.0 * exp(0.124 * (lvl - 7.5)) * k

## HP of a typical hero at level L (class average, gear of the level).
static func ref_hero_hp(lvl: float) -> float:
	return (126.0 + 14.0 * (lvl - 1.0)) * 1.3

static func diff() -> Dictionary:
	var k := str(Settings.get("boss_difficulty")) if Settings.get("boss_difficulty") != null else "normal"
	return DIFF.get(k, DIFF.normal)

static func diff_id() -> String:
	var k := str(Settings.get("boss_difficulty")) if Settings.get("boss_difficulty") != null else "normal"
	return k if DIFF.has(k) else "normal"

## Boss class: core era bosses are «normal», the final devourer «strong»,
## Beasts of the Ages by their category (dungeon → strong, world, titan).
static func category(id: String, def: Dictionary) -> String:
	if def.get("beast", false):
		match str(def.get("cat", "dungeon")):
			"world":
				return "world"
			"titan":
				return "titan"
			"mini":
				return "mini"
		return "strong"
	if id == "chrono_devourer":
		return "strong"
	return "normal"

static var _peer_cache := {}

## Relative toughness inside its own era and class (0.8–1.25): a heavier
## boss of the same era stays heavier than its neighbours.
static func peer_share(id: String, def: Dictionary) -> float:
	var key := "%s:%d" % [category(id, def), int(def.get("era", 0))]
	if not _peer_cache.has(key):
		var sum := 0.0
		var n := 0
		for k in DBActors.BOSSES:
			var d: Dictionary = DBActors.BOSSES[k]
			if "%s:%d" % [category(k, d), int(d.get("era", 0))] == key:
				sum += float(d.hp)
				n += 1
		for k in DBBeasts.bosses():
			var d2: Dictionary = DBBeasts.bosses()[k]
			if "%s:%d" % [category(k, d2), int(d2.get("era", 0))] == key:
				sum += float(d2.hp)
				n += 1
		_peer_cache[key] = sum / maxf(1.0, float(n))
	var avg: float = _peer_cache[key]
	if avg <= 0.0:
		return 1.0
	return clampf(float(def.get("hp", avg)) / avg, 0.8, 1.25)

## Boss max HP at level lvl (rival / return history adds levels, not ×HP).
static func boss_hp(id: String, def: Dictionary, lvl: int) -> float:
	var cat := category(id, def)
	return ref_dps(float(lvl)) * float(TTK[cat]) * peer_share(id, def) * float(diff().hp)

## Level multiplier Combat.deal applies to this boss's blows (bosses that
## carry a weapon use the character formula, the others the creature one).
static func level_mult(b) -> float:
	if b.data != null:
		return 1.0 + 0.03 * float(b.level - 1)
	return 1.0 + 0.09 * float(b.level - 1)

## The boss's base blow: ≈ 9 % of a same-level hero's HP before armour.
## Abilities multiply it with their «dmg» (0.6–2.0).
static func boss_base_dmg(b, def: Dictionary) -> float:
	var share := 0.09
	var dmg_k := clampf(float(def.get("dmg", 30.0)) / _era_dmg(def), 0.85, 1.2)
	return ref_hero_hp(float(b.level)) * share * dmg_k * float(diff().dmg) / level_mult(b)

static func _era_dmg(def: Dictionary) -> float:
	if def.get("beast", false):
		return [29.0, 29.5, 30.5, 31.5, 32.0][clampi(int(def.get("era", 0)), 0, 4)]
	return [24.0, 43.0, 61.0, 85.0, 130.0][clampi(int(def.get("era", 0)), 0, 4)]

## Damage per projectile of a volley of n: the whole volley ≈ 2.2 blows.
static func per_projectile(n: int) -> float:
	return clampf(2.2 / maxf(1.0, float(n)), 0.25, 1.0)

## The largest share of max HP one hit may take right now.
static func hit_cap(b) -> float:
	var cat := str(b.get_meta("boss_cat", "normal"))
	var caps: Array = HIT_CAP.get(cat, HIT_CAP.normal)
	var open: bool = b.statuses.has("staggered") or b.statuses.has("exposed") or b.statuses.has("vulnerable")
	return float(caps[1] if open else caps[0])

## Poise pool: how much stagger damage the boss absorbs before it breaks.
static func poise_max(b) -> float:
	var cat := str(b.get_meta("boss_cat", "normal"))
	return ref_dps(float(b.level)) * 4.0 * float(POISE.get(cat, 1.4))
