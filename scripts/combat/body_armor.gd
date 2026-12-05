class_name BodyArmor
## PLAYER DEFENCE 3.0 — armour by body zone.
##
##  * 8 zones: голова, шея, грудь, живот, левая/правая рука, левая/правая нога.
##    The zone of a hit comes from the real hit point (projectiles, melee
##    strike points) or, without one, from the attack direction and height —
##    the same decision the Hardcore anatomy uses (one zone per hit, shared).
##  * Every worn piece covers some zones (a vest leaves the arms bare, plate
##    has a gorget, a helmet may guard the neck) with a coverage share: a hit
##    can find the gap.
##  * Material decides what it stops: leather and chain hold blades and
##    arrows, plate holds blades well but a modern bullet only a little,
##    ballistic vests stop bullets, energy suits stop pulses; magic passes
##    almost everything (that is what barriers are for).
##  * Each piece has durability: absorbing wears it (bullets wear it fastest),
##    a worn piece protects less, a broken one not at all until repaired
##    (a forge or workshop, or a repair kit). Weight slows the wearer.
##  * The general «armour» number still gives some toughness (a share of it);
##    the rest of the protection lives in the zones.

const ZONES := ["head", "neck", "chest", "abdomen", "arm_l", "arm_r", "leg_l", "leg_r"]
const ZONE_NAMES := {"head": "Голова", "neck": "Шея", "chest": "Грудь", "abdomen": "Живот", "arm_l": "Левая рука",
	"arm_r": "Правая рука", "leg_l": "Левая нога", "leg_r": "Правая нога"}
## damage classes the materials know
const CLASSES := ["blade", "blunt", "arrow", "ball", "bullet", "energy", "magic", "element"]
const CLASS_NAMES := {"blade": "клинки", "blunt": "дробящие удары", "arrow": "стрелы и болты", "ball": "старые пули (мушкет, пистоль)",
	"bullet": "современные пули", "energy": "энергоимпульсы и плазма", "magic": "магия", "element": "огонь, лёд, молния"}
const MAT := {
	"cloth": {"name": "ткань", "p": [0.10, 0.05, 0.05, 0.00, 0.00, 0.00, 0.00, 0.05], "w": 1.0},
	"robe": {"name": "зачарованная ткань", "p": [0.10, 0.05, 0.05, 0.00, 0.00, 0.05, 0.15, 0.10], "w": 1.0},
	"leather": {"name": "кожа", "p": [0.25, 0.15, 0.20, 0.05, 0.02, 0.00, 0.00, 0.08], "w": 3.0},
	"chain": {"name": "кольчуга", "p": [0.50, 0.15, 0.40, 0.15, 0.05, 0.00, 0.00, 0.05], "w": 8.0},
	"plate": {"name": "сталь / латы", "p": [0.70, 0.35, 0.75, 0.45, 0.15, 0.05, 0.00, 0.10], "w": 14.0},
	"soft": {"name": "мягкая баллистика", "p": [0.30, 0.15, 0.35, 0.55, 0.35, 0.05, 0.00, 0.10], "w": 4.0},
	"ballistic": {"name": "бронеплиты", "p": [0.35, 0.25, 0.55, 0.75, 0.55, 0.10, 0.00, 0.10], "w": 7.0},
	"energy": {"name": "энергоброня", "p": [0.55, 0.40, 0.70, 0.80, 0.70, 0.55, 0.10, 0.25], "w": 5.0},
}
const MODEL_MAT := {
	"cloth": "cloth", "hood": "cloth", "hat": "cloth", "trousers": "cloth", "poncho": "cloth", "robe": "robe",
	"leather": "leather", "gloves": "leather", "boots": "leather", "doublet": "leather", "coat": "leather", "goggles": "leather", "mask": "leather", "pith": "leather",
	"chain": "chain",
	"plate": "plate", "kettle": "plate", "greathelm": "plate", "gauntlets": "plate", "sabatons": "plate", "greaves_plate": "plate",
	"morion": "plate", "steam_suit": "plate", "greaves_mech": "plate",
	"jacket": "soft", "pants_armored": "soft",
	"vest": "ballistic", "tac_helm": "ballistic",
	"energy_armor": "energy", "exo": "energy", "visor": "energy", "greaves_phase": "energy", "robot": "energy", "android": "energy",
}
const ERA_MAT := ["leather", "leather", "plate", "soft", "energy"]
## wear per absorbed point by class (bullets chew armour fastest)
const WEAR := {"blade": 0.3, "blunt": 0.25, "arrow": 0.3, "ball": 0.5, "bullet": 0.6, "energy": 0.5, "magic": 0.2, "element": 0.2}
## the plain «armour» number keeps this share as general toughness for the hero
const GENERAL_SHARE := 0.35
const LAYER_ORDER := ["cloak", "body", "head", "hands", "legs", "feet"]

static var stats := {"hits": 0, "covered": 0, "gaps": 0, "absorbed": 0.0, "broke": 0, "repaired": 0, "by_zone": {}, "by_class": {}}

static func enabled_for(a) -> bool:
	return a != null and is_instance_valid(a) and a.is_player and a.data != null

static func material_of(it: Dictionary) -> String:
	var b := ItemDB.base(str(it.get("base", "")))
	var m := str(b.get("model", ""))
	var era := clampi(int(b.get("era", 0)), 0, 4)
	# gloves and boots follow their era (work gloves are leather, power gloves are energy-woven)
	if m == "gauntlets":
		return ["plate", "plate", "leather", "soft", "energy"][era]
	if m in ["gloves", "boots"]:
		return ["leather", "leather", "leather", "soft", "energy"][era]
	if MODEL_MAT.has(m):
		return MODEL_MAT[m]
	if m.begins_with("cloak"):
		return "cloth"
	return ERA_MAT[clampi(int(b.get("era", 0)), 0, 4)]

## Which zones a worn piece covers and how much of each (a hit may find the gap).
static func coverage(slot: String, model: String) -> Dictionary:
	match slot:
		"head":
			var c := {"head": 1.0}
			match model:
				"hood":
					c.head = 0.6
				"hat":
					c.head = 0.45
				"goggles":
					c.head = 0.3
				"mask":
					c.head = 0.75
				"tac_helm":
					c.head = 0.9
				"greathelm":
					c["neck"] = 0.7
				"visor":
					c["neck"] = 0.5
				"kettle", "morion", "pith":
					c["neck"] = 0.15
			return c
		"body":
			var arms := 0.6
			var neck := 0.0
			var belly := 1.0
			match model:
				"vest":
					arms = 0.0
					neck = 0.35
					belly = 0.9
				"plate", "steam_suit":
					arms = 0.75
					neck = 0.6
				"chain":
					arms = 0.8
					neck = 0.4
				"energy_armor", "exo", "robot", "android":
					arms = 0.9
					neck = 0.6
				"robe", "coat", "doublet", "leather", "cloth", "jacket":
					arms = 0.7
			var d := {"chest": 1.0, "abdomen": belly, "arm_l": arms, "arm_r": arms}
			if neck > 0.0:
				d["neck"] = neck
			return d
		"hands":
			var a := 0.55 if model == "gauntlets" else 0.3
			return {"arm_l": a, "arm_r": a}
		"legs":
			var l := 0.8 if model == "trousers" else 0.9
			return {"leg_l": l, "leg_r": l}
		"feet":
			return {"leg_l": 0.3, "leg_r": 0.3}
		"cloak":
			return {"chest": 0.15, "abdomen": 0.15}
	return {}

## The damage class of a hit (what kind of thing struck).
static func dmg_class(info: Dictionary) -> String:
	var dtype := str(info.get("dtype", "slash"))
	var proj := str(info.get("proj", ""))
	if str(info.get("school", "")) != "" or dtype in Hardcore.MAGIC_TYPES:
		return "magic"
	if proj in ["bullet", "pellet"]:
		return "ball" if int(info.get("wera", 3)) <= 1 else "bullet"
	if proj in ["pulse", "plasma", "spark"] or dtype == "energy":
		return "energy"
	if proj in ["arrow", "bolt"]:
		return "arrow"
	if dtype in ["blunt", "earth"]:
		return "blunt"
	if dtype in ["slash", "pierce", "air"]:
		return "blade"
	return "element"

# ------------------------------------------------------------------ durability
static func dur_max(it: Dictionary) -> float:
	var b := ItemDB.base(str(it.get("base", "")))
	return roundf(30.0 + float(b.get("armor", 2.0)) * 5.0 * (1.0 + 0.1 * int(it.get("rarity", 0))))

static func dur_of(it: Dictionary) -> float:
	if not it.has("dur"):
		it["dur"] = dur_max(it)
	return float(it.dur)

static func dur_frac(it: Dictionary) -> float:
	return clampf(dur_of(it) / maxf(1.0, dur_max(it)), 0.0, 1.0)

static func broken(it: Dictionary) -> bool:
	return dur_of(it) <= 0.0

## Protection share of a piece against a class (quality and wear included).
static func piece_prot(it: Dictionary, cls: String) -> float:
	if it.is_empty() or broken(it):
		return 0.0
	var m: Dictionary = MAT.get(material_of(it), MAT.cloth)
	var p := float(m.p[CLASSES.find(cls)]) if CLASSES.has(cls) else 0.0
	var b := ItemDB.base(str(it.get("base", "")))
	var q := clampf(ItemDB.stat(it, "armor") / maxf(1.0, float(b.get("armor", 1.0))), 0.8, 1.3)
	if int(it.get("rarity", 0)) >= 3 and cls == "magic":
		p += 0.1           # an enchanted piece turns a little magic aside
	var f := dur_frac(it)
	if f < 0.3:
		p *= lerpf(0.4, 1.0, f / 0.3)    # dented, torn: less protection
	return clampf(p * q, 0.0, 0.92)

static func weight_of(it: Dictionary) -> float:
	if it.is_empty():
		return 0.0
	var b := ItemDB.base(str(it.get("base", "")))
	var share := {"body": 1.0, "head": 0.25, "hands": 0.18, "legs": 0.4, "feet": 0.2, "cloak": 0.1}
	return float(MAT.get(material_of(it), MAT.cloth).w) * float(share.get(str(b.get("slot", "")), 0.0))

static func total_weight(a) -> float:
	if a == null or a.data == null:
		return 0.0
	var w := 0.0
	for s in LAYER_ORDER:
		w += weight_of(a.data.inv.equipped(s))
	return w

## Heavy armour slows: beyond ~12 kg-units each unit costs 0.4 % speed.
static func speed_malus(a) -> float:
	return maxf(0.0, total_weight(a) - 12.0) * 0.004

# ------------------------------------------------------------------ zones
## The body zone of a hit: the real hit point when there is one, else the
## attack direction, relative height and side. Same rules as Hardcore.
static func zone_of(a, info: Dictionary, src, from_dir: Vector3, salt: int = 0) -> Dictionary:
	var right: Vector3 = a.facing.cross(Vector3.UP).normalized() if a.facing.length() > 0.1 else Vector3.RIGHT
	var sc: float = a._scale() if a.has_method("_scale") else 1.0
	if info.get("hit_pos") is Vector3:
		var hp: Vector3 = info.hit_pos
		var rel: Vector3 = hp - a.global_position
		var h := rel.y / sc
		var lat := Vector3(rel.x, 0, rel.z).dot(right) / sc
		# a flat shot passes at chest height: spread it over the body by where the path crossed
		if absf(h - 1.2) < 0.25 and info.get("proj", "") != "" and not info.get("melee", false):
			h = _spread_h(h, lat, info, salt)
			if h < 0.82 and absf(lat) < 0.08:
				lat = 0.1 if salt % 2 == 0 else -0.1      # a low shot takes either leg
		return {"zone": zone_from_point(h, lat), "how": "collision", "h": h, "lat": lat}
	var has_src: bool = src != null and is_instance_valid(src)
	var dtype: String = str(info.get("dtype", "slash"))
	if not has_src or (not info.get("melee", false) and from_dir.length() < 0.1):
		var side := "l" if (Engine.get_physics_frames() + salt) % 2 == 0 else "r"
		if dtype in ["fire", "ice", "poison"]:
			return {"zone": "leg_" + side, "how": "environment"}
		if dtype in ["lightning", "energy"]:
			return {"zone": ["head", "chest", "arm_r"][salt % 3], "how": "environment"}
		return {"zone": ["chest", "abdomen", "leg_" + side][salt % 3], "how": "environment"}
	var lat2 := from_dir.dot(right)
	var src_sc: float = src._scale() if src.has_method("_scale") else 1.0
	var src_h: float = src.global_position.y + 1.2 * src_sc
	var dh: float = (src_h - (a.global_position.y + 1.2 * sc)) / sc
	var w := {"head": 0.6, "neck": 0.15, "chest": 1.6, "abdomen": 1.3, "arm_l": 0.9, "arm_r": 0.9, "leg_l": 0.8, "leg_r": 0.8}
	if dh > 0.5:
		w.head *= 2.5
		w.neck *= 1.5
		w.chest *= 1.4
		w.leg_l *= 0.3
		w.leg_r *= 0.3
	elif dh < -0.35:
		w.leg_l *= 3.0
		w.leg_r *= 3.0
		w.abdomen *= 1.3
		w.head *= 0.15
		w.neck *= 0.2
	if lat2 > 0.35:
		w.arm_r *= 2.5
		w.leg_r *= 2.0
		w.arm_l *= 0.4
		w.leg_l *= 0.4
	elif lat2 < -0.35:
		w.arm_l *= 2.5
		w.leg_l *= 2.0
		w.arm_r *= 0.4
		w.leg_r *= 0.4
	if a.blocking:
		w.arm_l *= 2.0
	var total := 0.0
	for k in w:
		total += float(w[k])
	var seed_v: int = hash(str(src.get_instance_id()) + ":" + str(salt))
	var roll := float(absi(seed_v) % 10000) / 10000.0 * total
	var acc := 0.0
	for k in ZONES:
		acc += float(w[k])
		if roll <= acc:
			return {"zone": k, "how": "direction", "dh": dh, "lat": lat2}
	return {"zone": "chest", "how": "direction"}

## Flat projectiles all cross at chest height: an aiming error spreads them up and down the body.
static func _spread_h(h: float, lat: float, info: Dictionary, salt: int) -> float:
	var s := absi(hash(str(salt) + ":" + str(snappedf(lat, 0.01)) + str(info.get("proj", ""))))
	var r := float(s % 1000) / 1000.0
	# head 9 %, neck 3 %, chest 33 %, abdomen 25 %, legs 30 % (arms come from the side offset)
	if r < 0.09:
		return 1.6
	if r < 0.12:
		return 1.47
	if r < 0.45:
		return 1.25
	if r < 0.70:
		return 0.95
	return 0.5

static func zone_from_point(h: float, lat: float) -> String:
	var side := "r" if lat >= 0.0 else "l"
	if h >= 1.52:
		return "head"
	if h >= 1.40:
		return "neck" if absf(lat) < 0.2 else "arm_" + side
	if h >= 1.1:
		return "arm_" + side if absf(lat) > 0.24 else "chest"
	if h >= 0.82:
		return "arm_" + side if absf(lat) > 0.27 else "abdomen"
	return "leg_" + side

# ------------------------------------------------------------------ the hit
## Apply the zone armour to a physical / energy hit on the hero. Returns the
## damage that gets through; fills info.zone / info.armor_note for HUD and Hardcore.
static func protect(a, info: Dictionary, amt: float, from_dir: Vector3) -> float:
	if not enabled_for(a) or amt <= 0.0 or info.get("prescaled", false):
		return amt
	var cls := dmg_class(info)
	var pen := clampf(float(info.get("armor_pen", 0.0)), 0.0, 0.9)
	var src = info.get("src")
	if src != null and is_instance_valid(src) and src.has_method("hook") and src.data != null and not info.get("melee", false):
		pen = clampf(pen + src.hook("armor_pen"), 0.0, 0.9)
	if cls in ["magic", "element"] and not info.has("proj"):
		return amt          # armour zones are for blows and shots; spells meet the barriers
	stats.hits += 1
	var z: Dictionary = info.get("zone_pick", {})
	if z.is_empty():
		z = zone_of(a, info, info.get("src"), from_dir, stats.hits)
	var zone: String = z.zone
	info.zone = zone
	info.zone_how = z.get("how", "")
	stats.by_zone[zone] = int(stats.by_zone.get(zone, 0)) + 1
	stats.by_class[cls] = int(stats.by_class.get(cls, 0)) + 1
	var left := amt
	var covered := false
	var notes: Array = []
	for s in LAYER_ORDER:
		var it: Dictionary = a.data.inv.equipped(s)
		if it.is_empty():
			continue
		var b := ItemDB.base(str(it.get("base", "")))
		var cov: Dictionary = coverage(s, str(b.get("model", "")))
		var c := float(cov.get(zone, 0.0))
		if c <= 0.0 or randf() >= c:
			continue
		covered = true
		var p := piece_prot(it, cls) * (1.0 - pen)
		if p <= 0.0:
			if broken(it):
				notes.append("%s сломан" % str(it.get("name", b.get("name", ""))))
			continue
		var ab := left * p
		left -= ab
		stats.absorbed += ab
		var before := dur_of(it)
		it["dur"] = maxf(0.0, before - ab * float(WEAR.get(cls, 0.3)))
		notes.append("%s −%d" % [str(it.get("name", b.get("name", ""))), roundi(ab)])
		if before > 0.0 and float(it.dur) <= 0.0:
			stats.broke += 1
			Events.notify.emit("Броня разрушена: %s (%s) — нужен ремонт" % [str(it.get("name", b.get("name", ""))), ZONE_NAMES[zone]], Color(1.0, 0.55, 0.4))
		elif before >= dur_max(it) * 0.25 and float(it.dur) < dur_max(it) * 0.25:
			Events.notify.emit("Броня изношена: %s — %d%%" % [str(it.get("name", b.get("name", ""))), roundi(dur_frac(it) * 100.0)], Color(1.0, 0.8, 0.45))
	if covered:
		stats.covered += 1
	else:
		stats.gaps += 1
	info.armor_note = ", ".join(PackedStringArray(notes))
	return left

# ------------------------------------------------------------------ repair
## Repair price of a piece (gold) at a forge / workshop.
static func repair_cost(it: Dictionary) -> int:
	var b := ItemDB.base(str(it.get("base", "")))
	var miss := 1.0 - dur_frac(it)
	return maxi(0, ceili(float(b.get("value", 40)) * 0.35 * miss * (1.0 + 0.25 * int(it.get("rarity", 0)))))

## The most worn piece the wearer has on (empty when everything is whole).
static func most_worn(a) -> Dictionary:
	var best := {}
	var bf := 0.999
	for s in LAYER_ORDER:
		var it: Dictionary = a.data.inv.equipped(s)
		if it.is_empty() or not ItemDB.base(str(it.get("base", ""))).has("armor"):
			continue
		var f := dur_frac(it)
		if f < bf:
			bf = f
			best = it
	return best

## A repair kit's work on one piece: +40 % of its durability.
static func apply_kit(it: Dictionary) -> void:
	it["dur"] = minf(dur_max(it), dur_of(it) + dur_max(it) * 0.4)
	stats.repaired += 1

## Repair worn pieces. kit: a repair kit restores a share of one piece; else full repair for gold.
static func repair(a, it: Dictionary, kit := false) -> String:
	if it.is_empty() or not ItemDB.base(str(it.get("base", ""))).has("armor"):
		return "это не броня"
	if dur_frac(it) >= 0.999:
		return "не нуждается в ремонте"
	if kit:
		if a.data.inv.count("repair_kit") <= 0:
			return "нет ремкомплекта"
		a.data.inv.consume("repair_kit", 1)
		apply_kit(it)
	else:
		var c := repair_cost(it)
		if a.data.gold < c:
			return "не хватает золота (нужно %d)" % c
		a.data.gold -= c
		it["dur"] = dur_max(it)
		stats.repaired += 1
	if a.has_method("refresh_gear"):
		a.refresh_gear()
	return ""

# ------------------------------------------------------------------ UI text
## Item card lines: material, durability, weight, zones and what it holds.
static func item_lines(it: Dictionary) -> String:
	var b := ItemDB.base(str(it.get("base", "")))
	var mat: Dictionary = MAT.get(material_of(it), MAT.cloth)
	var f := dur_frac(it)
	var dcol := "ff6a5a" if broken(it) else ("ffb070" if f < 0.3 else "cfe8ff")
	var t := "[color=#%s]Материал: %s · прочность %d/%d%s · вес %.1f[/color]\n" % [dcol, mat.name, roundi(dur_of(it)), roundi(dur_max(it)),
		" — СЛОМАНО" if broken(it) else "", weight_of(it)]
	var zones: Array = []
	var cov := coverage(str(b.get("slot", "")), str(b.get("model", "")))
	for z in ZONES:
		if float(cov.get(z, 0.0)) > 0.0:
			zones.append("%s %d%%" % [ZONE_NAMES[z].to_lower(), roundi(float(cov[z]) * 100.0)])
	t += "[color=#aac4dd]Закрывает: %s[/color]\n" % ", ".join(PackedStringArray(zones))
	var parts: Array = []
	for cls in ["blade", "arrow", "ball", "bullet", "energy", "magic"]:
		parts.append("%s %d%%" % [CLASS_NAMES[cls], roundi(piece_prot(it, cls) * 100.0)])
	t += "[color=#aac4dd]Держит: %s[/color]\n" % ", ".join(PackedStringArray(parts))
	return t

## What protects a zone: pieces, coverage, protection per class.
static func zone_report(a, zone: String) -> Dictionary:
	var pieces: Array = []
	var through := {}
	for cls in CLASSES:
		through[cls] = 1.0
	for s in LAYER_ORDER:
		var it: Dictionary = a.data.inv.equipped(s) if a != null and a.data != null else {}
		if it.is_empty():
			continue
		var b := ItemDB.base(str(it.get("base", "")))
		var c := float(coverage(s, str(b.get("model", ""))).get(zone, 0.0))
		if c <= 0.0:
			continue
		pieces.append({"name": str(it.get("name", b.get("name", ""))), "cov": c, "mat": MAT.get(material_of(it), MAT.cloth).name, "dur": dur_frac(it), "broken": broken(it), "it": it})
		for cls in CLASSES:
			through[cls] = float(through[cls]) * (1.0 - piece_prot(it, cls) * c)
	var prot := {}
	for cls in CLASSES:
		prot[cls] = 1.0 - float(through[cls])
	return {"pieces": pieces, "prot": prot}

static func zone_text(a, zone: String) -> String:
	var r := zone_report(a, zone)
	var t := "[b]Защита: %s[/b]\n" % ZONE_NAMES.get(zone, zone)
	if r.pieces.is_empty():
		t += "[color=#ff9a6a]Не прикрыта бронёй.[/color]\n"
	for p in r.pieces:
		t += "• %s — %s, покрытие %d%%, прочность %s\n" % [p.name, p.mat, roundi(float(p.cov) * 100.0), ("[color=#ff6a5a]сломано[/color]" if p.broken else "%d%%" % roundi(float(p.dur) * 100.0))]
	var parts: Array = []
	for cls in ["blade", "arrow", "ball", "bullet", "energy", "magic"]:
		parts.append("%s %d%%" % [CLASS_NAMES[cls], roundi(float(r.prot[cls]) * 100.0)])
	t += "Ожидаемая защита: " + ", ".join(PackedStringArray(parts)) + "\n"
	return t
