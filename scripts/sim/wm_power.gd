class_name WMPower
extends RefCounted
## WORLD MIND 2.0 §3–§4 — Adaptive Power Evaluation.
##
## The level alone says little: a level-6 hero with a mythic staff out-damages
## a level-20 one in common gear. The analyzer measures what the hero can
## really do and compares it with an ORDINARY hero of the same era and level
## (common era weapon and armour):
##   * offense  — real weapon damage per second (damage, speed, mastery,
##                damage bonus, crits, mythic echoes and legendary procs),
##                spell power, area damage;
##   * magic    — schools, highest spell tier, mana pool, control / summons /
##                healing / shields among the known spells;
##   * defense  — health × armour, resistances, regeneration, shields;
##   * gear     — rarity, legendary abilities, mythic mechanics;
##   * practice — how the last fights really went (hits and seconds to kill a
##                boss, damage taken), fed by WorldMind's fight log.
## The result is a score on a log₂ scale (1 point = twice an ordinary hero)
## mapped to the five categories of §4. Injuries (Hardcore) lower it.

const TIER_NAMES := ["—", "Обычный путешественник", "Опытный боец", "Известный герой", "Легенда эпохи", "Аномальная сила"]
const TIER_SHORT := ["—", "I", "II", "III", "IV", "V"]
## score thresholds (log₂ of "times an ordinary hero", plus practical evidence)
const TIER_AT := [0.0, -99.0, 0.55, 1.25, 2.1, 3.1]

# mythic mechanics → extra share of weapon damage they really add
const MYTHIC_K := {"time_echo": 0.5, "rift_strike": 0.1, "soul_harvest": 0.15, "chrono_rewind": 0.0, "auto_parry": 0.0}
# legendary abilities → extra share (proc chance × proc size)
const ABILITY_K := {"chain_proc": 0.1, "phantom": 0.2, "explosive": 0.25, "execute": 0.15, "nova_kill": 0.15, "leech_mana": 0.0, "thorns": 0.05, "frost_aura": 0.05}

static var _ref_cache := {}

## Damage per second of the equipped weapon as the combat code applies it.
static func weapon_dps(a) -> Dictionary:
	var w: Dictionary = a.weapon() if a.has_method("weapon") else {}
	var b: Dictionary = ItemDB.base(str(w.get("base", ""))) if not w.is_empty() else {}
	var dmg: float = ItemDB.stat(w, "dmg") if not w.is_empty() else 6.0 + float(a.level)
	var spd: float = float(b.get("spd", 1.2))
	var mast: float = 1.0 + 0.035 * float(a.mastery_lvl()) if a.has_method("mastery_lvl") else 1.0
	var pct: float = 1.0 + a.stat("dmg_pct")
	var crit: float = 1.0 + clampf(0.05 + a.stat("crit"), 0.0, 0.8) * 0.75
	var mk: float = float(MYTHIC_K.get(str(w.get("mythic", "")), 0.0))
	var ak: float = float(ABILITY_K.get(str(w.get("ability", "")), 0.0))
	var base_dps := dmg * spd * mast * pct * crit
	return {"dmg": dmg, "spd": spd, "base": base_dps, "dps": base_dps * (1.0 + mk + ak), "mythic": str(w.get("mythic", "")),
		"ability": str(w.get("ability", "")), "rarity": int(w.get("rarity", 0)), "name": str(w.get("name", "")), "cat": str(b.get("cat", "")),
		"aoe": str(b.get("proj", "")) in ["magic", "plasma"] or str(w.get("ability", "")) in ["explosive", "nova_kill", "chain_proc"]}

static func magic(a) -> Dictionary:
	var out := {"schools": 0, "best_school": 0, "top_tier": 0, "spells": 0, "control": 0, "summon": 0, "heal": 0, "shield": 0, "aoe": 0, "mana": 0.0, "spell": 0.0}
	if a.data == null:
		return out
	out.mana = float(a.max_mana)
	out.spell = a.stat("spell")
	for s in a.data.schools:
		var lv: int = a.data.school_level(s)
		if lv > 0:
			out.schools += 1
			out.best_school = maxi(out.best_school, lv)
	var known: Array = a.data.spells if a.data.spells is Array else []
	for id in known:
		var ab: Dictionary = DBAbilities.get_ab(str(id))
		if ab.is_empty():
			continue
		out.spells += 1
		out.top_tier = maxi(out.top_tier, int(ab.get("tier", 0)))
		var tx: String = (str(ab.get("desc", "")) + " " + str(ab.get("name", ""))).to_lower()
		if "оглуш" in tx or "замедл" in tx or "заморо" in tx or "корн" in tx or "оцепен" in tx:
			out.control += 1
		if "призыв" in tx or "подним" in tx or "голем" in tx or "слуг" in tx:
			out.summon += 1
		if "лечен" in tx or "исцел" in tx or "восстанав" in tx:
			out.heal += 1
		if "щит" in tx or "барьер" in tx or "купол" in tx:
			out.shield += 1
		if "по площади" in tx or "вокруг" in tx or "волн" in tx or "дожд" in tx or "буря" in tx:
			out.aoe += 1
	return out

static func defense(a) -> Dictionary:
	var armor: float = a.stat("armor")
	var res := 0.0
	for k in ["res_fire", "res_ice", "res_lightning", "res_time"]:
		res += clampf(a.stat(k), 0.0, 0.8)
	res /= 4.0
	var ehp: float = a.max_hp * (1.0 + armor / 60.0) * (1.0 + res * 0.5)
	return {"ehp": ehp, "hp": a.max_hp, "armor": armor, "res": res, "regen": a.stat("regen")}

static func gear(a) -> Dictionary:
	var out := {"rarity_sum": 0, "legendary": 0, "mythic": 0, "mythic_names": [], "upgrades": 0}
	if a.data == null:
		return out
	for it in a.data.inv.all_equipped():
		if it.is_empty():
			continue
		out.rarity_sum += int(it.get("rarity", 0))
		if str(it.get("ability", "")) != "":
			out.legendary += 1
		if str(it.get("mythic", "")) != "":
			out.mythic += 1
			out.mythic_names.append(str(it.get("name", "")))
		out.upgrades += int(it.get("upgrade", 0))
	return out

## An ordinary hero of this era and level: the era's common weapons and armour.
static func ref_hero(era: int, lvl: int) -> Dictionary:
	var key := "%d_%d" % [era, lvl]
	if _ref_cache.has(key):
		return _ref_cache[key]
	var wd := 0.0
	var ws := 0.0
	var wn := 0
	var ar := 0.0
	var an := 0
	for id in ItemDB.BASES:
		var b: Dictionary = ItemDB.BASES[id]
		if int(b.get("era", -1)) != era:
			continue
		if str(b.get("slot", "")) == "main" and float(b.get("dmg", 0.0)) > 0.0:
			wd += float(b.dmg)
			ws += float(b.get("spd", 1.2))
			wn += 1
		elif str(b.get("slot", "")) in ["body", "chest", "armor"] and float(b.get("armor", 0.0)) > 0.0:
			ar += float(b.armor)
			an += 1
	var mult: float = ItemDB.RARITY_MULT[1] * (1.0 + 0.1 * (lvl - 1))
	var dmg: float = (wd / maxf(1.0, wn)) * mult if wn > 0 else 10.0 * mult
	var spd: float = ws / maxf(1.0, wn) if wn > 0 else 1.2
	var dps: float = dmg * spd * (1.0 + 0.035 * clampi(2 + lvl / 4, 2, 10)) * (1.0 + 0.05 * 0.75)
	var hp: float = 100.0 * 1.15 + (lvl - 1) * 14.0
	var armor: float = (ar / maxf(1.0, an)) * mult * 1.6 if an > 0 else 10.0 * mult
	var r := {"dps": dps, "ehp": hp * (1.0 + armor / 60.0), "dmg": dmg}
	_ref_cache[key] = r
	return r

## Full evaluation. `practice` comes from WorldMind's fight log:
## {boss_kills: [{hits, ttk, taken}], elite_kills, recent_dmg_taken_frac}.
static func evaluate(a, practice: Dictionary = {}) -> Dictionary:
	if a == null or not is_instance_valid(a):
		return {"score": 0.0, "tier": 1}
	var era: int = Profile.current_era
	var lvl: int = int(a.level)
	var ref := ref_hero(era, lvl)
	var wd := weapon_dps(a)
	var mg := magic(a)
	var df := defense(a)
	var gr := gear(a)
	# magic adds to offense through spell power and the best spells known
	var spell_k: float = 1.0 + mg.spell * 0.6 + mg.top_tier * 0.08 + mg.aoe * 0.03
	var off_dps: float = maxf(wd.dps, wd.dps * 0.5 + wd.base * 0.5 * spell_k) if wd.cat == "staff" or mg.spells > 0 else wd.dps
	if wd.aoe:
		off_dps *= 1.12
	var r_off: float = off_dps / maxf(1.0, ref.dps)
	# DEFENCE 3.0: bullet barriers — each stage known makes the hero harder to shoot down
	var ward_st: int = DBWards.best_stage(a.data) if a.data != null else 0
	var r_def: float = df.ehp / maxf(1.0, ref.ehp) * (1.0 + mg.shield * 0.05 + mg.heal * 0.05 + df.regen * 0.01) * (1.0 + 0.06 * ward_st)
	# injuries weaken the hero for real (Hardcore)
	var inj := 0
	if a.data and a.data.injuries is Array:
		for x in a.data.injuries:
			if not bool(x.get("treated", false)):
				inj += 1
	var inj_k: float = maxf(0.5, 1.0 - 0.08 * inj)
	var ratio: float = pow(maxf(0.05, r_off), 0.65) * pow(maxf(0.05, r_def), 0.35) * inj_k
	var score: float = log(maxf(0.05, ratio)) / log(2.0)
	var reasons: Array = []
	reasons.append("урон ×%.1f обычного героя" % r_off)
	reasons.append("живучесть ×%.1f" % r_def)
	if wd.mythic != "":
		reasons.append("мифическое оружие «%s»" % wd.name)
	if mg.top_tier >= 4:
		reasons.append("высшая магия (ступень %d)" % mg.top_tier)
	if ward_st >= 3:
		reasons.append("пулевые барьеры («%s»)" % DBWards.stage(ward_st).name)
	if inj > 0:
		reasons.append("травмы: %d" % inj)
	# practical evidence: how the last boss fights really went
	var bk: Array = practice.get("boss_kills", [])
	var fast := 0
	var quick := 0
	for k in bk.slice(maxi(0, bk.size() - 5)):
		if int(k.get("hits", 99)) <= 3 or float(k.get("ttk", 999.0)) < 8.0:
			fast += 1
		elif int(k.get("hits", 99)) <= 8 or float(k.get("ttk", 999.0)) < 25.0:
			quick += 1
	var prac := 0.0
	if fast >= 1:
		prac += 1.0 + 0.35 * mini(3, fast - 1)
		reasons.append("боссы падают за %s удара" % ("2–3" if fast > 0 else "?"))
	elif quick >= 2:
		prac += 0.6
		reasons.append("боссы падают быстро")
	prac += 0.12 * mini(5, int(practice.get("bosses_total", 0)))
	prac += 0.03 * mini(10, int(practice.get("elite_kills", 0)))
	score += prac
	var tier := 1
	for t in range(5, 0, -1):
		if score >= TIER_AT[t]:
			tier = t
			break
	return {"score": snappedf(score, 0.01), "ratio": snappedf(ratio, 0.01), "tier": tier, "r_off": snappedf(r_off, 0.01), "r_def": snappedf(r_def, 0.01),
		"weapon": wd, "magic": mg, "defense": df, "gear": gr, "practice": prac, "injuries": inj, "reasons": reasons, "ref": ref, "ward": ward_st}

static func tier_name(t: int) -> String:
	return TIER_NAMES[clampi(t, 0, 5)]
