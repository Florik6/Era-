class_name DBTechniques
## LEGENDARY ARTS — 100 legendary techniques in ten disciplines, on top of
## the 200 abilities of DBAbilities (they replace nothing). A technique is
## data like any ability ("kind": "technique") and runs through AbilityExec
## with its costs, cast (preparation) time and cool-down; its effect is a
## list of components — the existing ones (proj, beam, chain, zone, wave …)
## and the art components of ArtsFX (spiral cores, black flame, energy
## constructs, prisons, clones, avatars, portals, marks …), so the arts are
## not «one projectile in another colour».
##
## Every entry carries: id, name, description, effect (fx), learning
## conditions (req), mana, cool-down, preparation (cast), animation, sound,
## VFX (vis), hit state (hit), consequences (after), NPC rules (ai + npc) and
## what is saved (save). Learning is gated by real power: character level,
## class, weapon mastery or magic specialisation (school level + magic rank),
## the discipline mastery (techniques already known in it), art points,
## enough mana to cast it, a mentor or a rare scroll for the higher arts and
## a trial of the discipline for the tenth, supreme one.

const GROUPS := [
	{"id": "spiral", "name": "Спиральная энергия", "school": "air", "dtype": "energy", "col": Color(0.45, 0.82, 1.0), "anim": "palm", "sfx": "art_spiral", "rune": "wind"},
	{"id": "flame", "name": "Особое пламя", "school": "fire", "dtype": "fire", "col": Color(0.42, 0.12, 0.55), "anim": "seal", "sfx": "art_blackfire", "rune": "fire"},
	{"id": "storm", "name": "Молнии", "school": "lightning", "dtype": "lightning", "col": Color(0.62, 0.78, 1.0), "anim": "palm", "sfx": "art_chirp", "rune": "storm"},
	{"id": "elements", "name": "Стихии", "school": "earth", "dtype": "earth", "col": Color(0.4, 0.75, 0.9), "anim": "seal", "sfx": "art_tide", "rune": "stone"},
	{"id": "illusion", "name": "Иллюзии", "school": "dark", "dtype": "dark", "col": Color(0.85, 0.25, 0.35), "anim": "seal", "sfx": "art_mirror", "rune": "sigil"},
	{"id": "seal", "name": "Клоны и призывы", "school": "dark", "dtype": "dark", "col": Color(0.75, 0.6, 1.0), "anim": "seal", "sfx": "art_seal", "rune": "sigil"},
	{"id": "avatar", "name": "Энергетические аватары", "school": "light", "dtype": "energy", "col": Color(0.55, 0.45, 1.0), "anim": "channel", "sfx": "art_avatar", "rune": "sun"},
	{"id": "life", "name": "Некромантия и восстановление", "school": "necro", "dtype": "dark", "col": Color(0.85, 0.2, 0.3), "anim": "seal", "sfx": "art_pulse", "rune": "bone"},
	{"id": "space", "name": "Пространственные техники", "school": "spacetime", "dtype": "time", "col": Color(0.55, 1.0, 0.9), "anim": "seal", "sfx": "teleport", "rune": "clock"},
	{"id": "ascend", "name": "Высшие техники", "school": "best", "dtype": "energy", "col": Color(1.0, 0.85, 0.45), "anim": "channel", "sfx": "art_ascend", "rune": "sun"},
]

## Defaults by the position inside a discipline (1 … 10).
const TIER := [2, 2, 2, 3, 3, 3, 4, 4, 4, 5]
const MANA := [14.0, 18.0, 26.0, 28.0, 34.0, 40.0, 46.0, 54.0, 66.0, 120.0]
const CD := [5.0, 7.0, 10.0, 10.0, 12.0, 14.0, 16.0, 18.0, 24.0, 90.0]
const LVL := [6, 8, 10, 12, 14, 16, 18, 21, 24, 30]
const SLVL := [1, 2, 3, 4, 6, 7, 9, 11, 14, 20]
const MAST := [2, 3, 4, 5, 6, 7, 8, 9, 10, 12]
const RANK := [1, 1, 1, 2, 2, 2, 3, 3, 4, 5]
const KNOWN_IN_GROUP := [0, 1, 1, 2, 2, 3, 3, 4, 5, 6]
const PTS := [1, 1, 1, 2, 2, 2, 3, 3, 3, 5]

static var _all := {}
static var _order: Array = []

# ===================================================================== data
static func T(L: Array, n: int, slug: String, nm: String, desc: String, o: Dictionary) -> void:
	var gi := (n - 1) / 10
	var p := (n - 1) % 10
	var g: Dictionary = GROUPS[gi]
	var d := {"id": "lt_" + slug, "kind": "technique", "type": "active", "group": gi, "n": n, "pos": p + 1, "name": nm, "desc": desc,
		"school": g.school, "dtype": g.dtype, "tier": TIER[p], "mana": MANA[p], "cd": CD[p], "cast": 0.35 if p < 9 else 1.6,
		"anim": g.anim, "sfx": g.sfx, "vis": {"col": g.col, "shape": "art_" + slug, "rune": g.rune}, "fx": [],
		"hit": "", "after": "", "ai": {"use": "ranged", "rng": 12.0}, "npc": {"who": ["mage"], "lvl": LVL[p]}, "phys": false, "cls": []}
	for k in o:
		if k == "vis":
			for kk in o.vis:
				d.vis[kk] = o.vis[kk]
		else:
			d[k] = o[k]
	d["req"] = _req(d)
	if not d.has("save"):
		d["save"] = "Изучение хранится в персонаже (переходит между эпохами) и в журнале техник; действующий эффект в сохранение не попадает."
	L.append(d)

static func _req(d: Dictionary) -> Dictionary:
	var p: int = int(d.pos) - 1
	var r := {"lvl": int(d.get("lvl", LVL[p])), "group_known": KNOWN_IN_GROUP[p], "pts": PTS[p], "know": p >= 6, "trial": p == 9,
		"cls": d.get("cls", []), "prev": d.get("prev", "")}
	if bool(d.phys):
		r.mast = int(d.get("mast", MAST[p]))
	else:
		r.slvl = int(d.get("slvl", SLVL[p]))
		r.rank = int(d.get("rank", RANK[p]))
	if d.has("req2"):
		for k in d.req2:
			r[k] = d.req2[k]
	return r

static func all() -> Dictionary:
	if _all.is_empty():
		var L: Array = []
		_spiral(L)
		_flame(L)
		_storm(L)
		_elements(L)
		_illusion(L)
		_seal(L)
		_avatar(L)
		_life(L)
		_space(L)
		_ascend(L)
		for e in L:
			_all[e.id] = e
			_order.append(e.id)
	return _all

static func get_t(id: String) -> Dictionary:
	return all().get(id, {})

static func has(id: String) -> bool:
	return all().has(id)

static func ordered() -> Array:
	all()
	return _order

static func of_group(gi: int) -> Array:
	var out: Array = []
	for id in ordered():
		if int(_all[id].group) == gi:
			out.append(_all[id])
	return out

## How a technique is applied (the menu shows it; the HUD press follows it).
static func use_mode(e: Dictionary) -> String:
	if str(e.get("school", "")) == "heal" and str(e.id) == "lt_flesh_mend":
		return "лечение выбранной раны"
	var cs: Array = (e.get("fx", []) as Array).map(func(f): return str(f.c))
	if not ArtsFX.target_comp(e).is_empty():
		return "по цели перед героем"
	for c in cs:
		if c in ["a_avatar", "a_crown", "a_crown_elem", "a_ascend", "a_carapace", "a_titan_will"]:
			return "переключаемая форма (держится, тратит ману)"
		if c in ["a_clone", "a_decoy", "a_pact", "summon", "a_construct", "a_awaken"]:
			return "призыв / союзный объект"
		if c in ["a_blink", "a_return", "a_recall", "a_portal", "a_gate", "a_leap", "a_dash_hit", "a_pocket"]:
			return "перемещение"
		if c in ["a_barrier", "a_ward", "a_wall", "a_reflect", "a_mirrors", "a_orbit"]:
			return "защитный режим"
		if c in ["zone", "a_blackzone", "a_seal_area", "a_traps", "a_maze", "a_sigil", "a_star", "a_skypierce", "a_lava_slow", "a_mark"]:
			return "область на земле (у цели или впереди)"
		if c in ["a_hot", "a_mend", "a_rebirth", "a_cleanse", "a_dome_vis"]:
			return "лечение / восстановление"
		if c in ["buff", "a_imbue", "a_foresight", "a_exchange", "a_overview", "reveal"]:
			return "мгновенное усиление"
	return "мгновенное действие (прицел — направление героя)"

static func name_of(id: String) -> String:
	return str(get_t(id).get("name", id))

# ------------------------------------------------------------------ I
static func _spiral(L: Array) -> void:
	T(L, 1, "spiral_core", "Спиральное ядро", "В ладони формируется вращающаяся энергетическая сфера; рывок к цели и сверлящий удар в упор с отбрасыванием.",
		{"cast": 0.55, "hit": "серия из 4 сверлящих касаний, затем отбрасывание на 6 м", "after": "персонаж на миг открыт после удара",
		"fx": [{"c": "a_spiral", "mode": "palm", "size": 0.32, "hits": 4, "reach": 6.0, "mult": 1.0, "knock": 9.0}], "dmg": 34.0,
		"ai": {"use": "melee", "rng": 6.0}, "npc": {"who": ["mage", "rogue", "boss", "legend"], "lvl": 6}})
	T(L, 2, "twin_core", "Двойное ядро", "Две сферы: первая сбивает защиту, вторая бьёт следом в ту же точку.",
		{"cast": 0.6, "hit": "два последовательных касания, второе оглушает на 0,6 с", "fx": [{"c": "a_spiral", "mode": "twin", "size": 0.3, "hits": 3, "reach": 6.0, "mult": 0.8, "knock": 6.0}],
		"dmg": 36.0, "prev": "lt_spiral_core", "ai": {"use": "melee", "rng": 6.0}, "npc": {"who": ["mage", "rogue", "boss", "legend"], "lvl": 8}})
	T(L, 3, "great_core", "Великое спиральное ядро", "Огромная сфера: мощный удар и кольцевая энергетическая волна вокруг точки попадания.",
		{"cast": 0.9, "hit": "сверлящий удар, волна 5 м сбивает с ног", "after": "земля под ударом трескается", "fx": [{"c": "a_spiral", "mode": "great", "size": 0.7, "hits": 5, "reach": 6.5, "mult": 1.4, "knock": 12.0, "wave": 5.0}],
		"dmg": 46.0, "prev": "lt_spiral_core", "ai": {"use": "burst", "rng": 6.5}, "npc": {"who": ["mage", "boss", "legend"], "lvl": 10}})
	T(L, 4, "cutting_vortex", "Режущий вихрь", "Спиральная энергия срывается с ладони пятью вращающимися режущими дугами, огибающими цель.",
		{"cast": 0.3, "anim": "throw", "hit": "кровотечение от каждой дуги", "fx": [{"c": "a_orbs", "mode": "blades", "n": 5, "spread": 50.0, "spd": 20.0, "rng": 16.0, "mult": 0.45, "curve": 2.2, "status": {"bleed": 4.0}}],
		"dmg": 30.0, "ai": {"use": "ranged", "rng": 14.0}, "npc": {"who": ["mage", "rogue", "boss"], "lvl": 12}})
	T(L, 5, "breaker_sphere", "Сфера разрушения", "Сфера, сверлящая защиту: снимает магические щиты и ломает возведённые укрепления и каменные стены.",
		{"cast": 0.8, "hit": "щиты и барьеры цели снимаются, броня −30% на 6 с", "after": "разрушает магические стены, укрепления и разрушаемые объекты рядом",
		"fx": [{"c": "a_spiral", "mode": "breaker", "size": 0.45, "hits": 4, "reach": 6.0, "mult": 1.1, "knock": 7.0, "break_r": 4.0}], "dmg": 40.0, "ai": {"use": "burst", "rng": 6.0}, "npc": {"who": ["mage", "boss", "legend"], "lvl": 14}})
	T(L, 6, "spiral_throw", "Спиральный бросок", "Стабилизированная сфера летит на ограниченные 16 м и в точке встречи затягивает и перемалывает врагов.",
		{"cast": 0.5, "anim": "throw", "hit": "затягивание и 5 сверлящих касаний", "fx": [{"c": "a_orbs", "mode": "throw", "n": 1, "spd": 15.0, "rng": 16.0, "mult": 1.2, "pull": 3.5, "r": 3.0}],
		"dmg": 44.0, "ai": {"use": "ranged", "rng": 15.0}, "npc": {"who": ["mage", "boss", "legend"], "lvl": 16}})
	T(L, 7, "vortex_rush", "Вихревой натиск", "Быстрый физический рывок сквозь пространство с вращающейся энергией в кулаке — удар на выходе из рывка.",
		{"cast": 0.2, "anim": "rush", "phys": true, "lvl": 10, "mast": 5, "cls": [], "hit": "пробивающий удар и отбрасывание", "after": "сильный расход выносливости", "stamina": 20.0,
		"fx": [{"c": "a_dash_hit", "dist": 9.0, "style": "charge", "r": 2.2, "mult": 1.3, "knock": 10.0, "trail": "spiral"}], "dmg": 38.0,
		"ai": {"use": "gap", "rng": 10.0}, "npc": {"who": ["rogue", "bandit", "warrior", "boss", "legend"], "lvl": 10}})
	T(L, 8, "core_split", "Расщепление ядра", "Один снаряд-ядро через полсекунды полёта распадается на шесть малых, каждое ищет свою цель.",
		{"cast": 0.45, "anim": "throw", "hit": "до шести попаданий малыми ядрами", "fx": [{"c": "a_orbs", "mode": "split", "n": 1, "split": 6, "spd": 16.0, "rng": 18.0, "mult": 0.55}],
		"dmg": 40.0, "ai": {"use": "aoe", "rng": 16.0}, "npc": {"who": ["mage", "boss", "legend"], "lvl": 21}})
	T(L, 9, "vortex_crown", "Корона вихря", "Вокруг персонажа 8 с вращаются четыре защитные сферы: сбивают вражеские снаряды и жалят подошедших.",
		{"cast": 0.3, "anim": "channel", "hit": "касание сферы отбрасывает", "after": "каждый сбитый снаряд гасит одну сферу", "fx": [{"c": "a_crown", "n": 4, "r": 1.7, "dur": 8.0, "mult": 0.35, "block": true}],
		"dmg": 24.0, "ai": {"use": "defend", "rng": 6.0}, "npc": {"who": ["mage", "boss", "legend"], "lvl": 24}})
	T(L, 10, "absolute_heart", "Сердце абсолютного вращения", "Высшая техника. Притягивающее поле, исполинская сфера над целью, три сверлящих пульса и кульминационный взрыв, оставляющий воронку.",
		{"cast": 1.8, "mana": 130.0, "cd": 110.0, "anim": "channel", "hit": "притяжение, сверление, взрыв 7 м с подбросом", "after": "истощение после применения; на месте взрыва — воронка",
		"fx": [{"c": "a_absolute", "r": 7.0, "rng": 14.0, "mult": 2.6}], "dmg": 70.0, "ai": {"use": "cataclysm", "rng": 14.0}, "npc": {"who": ["boss", "legend"], "lvl": 30}})

# ------------------------------------------------------------------ II
static func _flame(L: Array) -> void:
	T(L, 11, "black_spark", "Чёрная искра", "Взгляд мага на долю секунды задерживается на цели — и на ней вспыхивает чёрное пламя. Не гаснет от кувырка.",
		{"cast": 0.35, "anim": "seal", "hit": "чёрное пламя 6 с (урон огнём, −30% лечения), не снимается кувырком", "after": "пламя ограничено: не перекидывается на другие цели",
		"fx": [{"c": "a_gaze_fire", "rng": 16.0, "dur": 6.0, "dps": 0.35}], "dmg": 22.0, "ai": {"use": "open", "rng": 15.0}, "npc": {"who": ["mage", "boss", "legend"], "lvl": 6}})
	T(L, 12, "abyss_flame", "Пламя бездны", "Небольшая область чёрного пламени на 6 с: прожигает защиту и мешает лечению.",
		{"hit": "горение и −30% лечения внутри", "fx": [{"c": "a_blackzone", "at": "aim", "rng": 12.0, "r": 2.6, "dur": 6.0, "mult": 0.3}], "dmg": 22.0, "ai": {"use": "aoe", "rng": 11.0},
		"npc": {"who": ["mage", "boss", "legend"], "lvl": 8}})
	T(L, 13, "fire_spiral", "Огненная спираль", "Вращающееся кольцо чёрного пламени 4 с кружит вокруг мага и бьёт ближайшие цели по очереди.",
		{"anim": "channel", "hit": "до трёх целей за оборот, поджог", "fx": [{"c": "a_orbit", "n": 3, "r": 2.6, "dur": 4.0, "mult": 0.3, "status": {"burn": 5.0}}], "dmg": 26.0,
		"ai": {"use": "defend", "rng": 3.5}, "npc": {"who": ["mage", "boss", "legend"], "lvl": 10}})
	T(L, 14, "black_wall", "Стена чёрного огня", "Временная преграда 8 м на 7 с: сжигает пересекающих её и гасит вражеские снаряды.",
		{"anim": "seal", "hit": "сильное горение при пересечении", "after": "снаряды врагов сгорают в стене", "fx": [{"c": "a_wall", "len": 8.0, "dur": 7.0, "dist": 4.0, "mult": 0.45, "kind": "blackfire"}],
		"dmg": 26.0, "ai": {"use": "wall", "rng": 14.0}, "npc": {"who": ["mage", "boss"], "lvl": 12}})
	T(L, 15, "burning_blades", "Пылающие клинки", "Оружие на 12 с охватывает особое пламя: каждый удар добавляет урон огнём и чёрное пламя.",
		{"anim": "cast", "hit": "+35% урона огнём, чёрное пламя 2 с", "after": "огонь не работает с оружием дальнего боя", "fx": [{"c": "a_imbue", "dtype": "fire", "add": 0.35, "dur": 12.0, "status": "black_fire"}],
		"dmg": 0.0, "ai": {"use": "buff", "rng": 4.0}, "npc": {"who": ["warrior", "rogue", "mage", "boss", "legend"], "lvl": 14}})
	T(L, 16, "fire_dragon", "Огненный дракон", "Из печати поднимается крупная огненная конструкция-дракон, извиваясь, летит к цели и взрывается.",
		{"cast": 0.9, "anim": "seal", "vis": {"col": Color(1.0, 0.42, 0.12)}, "hit": "урон по пути змея, взрыв 4 м с поджогом", "after": "дракон огибает препятствия, но разрушается о стены", "fx": [{"c": "a_construct", "elem": "fire", "segs": 9, "spd": 13.0, "rng": 26.0, "r": 1.4, "mult": 1.5, "boom": 4.0}],
		"dmg": 46.0, "ai": {"use": "line", "rng": 22.0}, "npc": {"who": ["mage", "boss", "legend"], "lvl": 16}})
	T(L, 17, "fading_seal", "Печать угасания", "Печать на земле: до четырёх врагов в 6 м на 10 с теряют защиту от огня.",
		{"anim": "seal", "hit": "уязвимость к огню +35% на 10 с", "fx": [{"c": "a_seal_area", "r": 6.0, "max": 4, "dur": 10.0, "status": "fading_seal", "prm": {"vuln": {"fire": 0.35}}}], "dmg": 0.0,
		"ai": {"use": "open", "rng": 8.0}, "npc": {"who": ["mage", "boss", "legend"], "lvl": 18}})
	T(L, 18, "ash_wings", "Крылья пепла", "Огненные крылья толкают в длинный рывок; позади остаётся горящий след.",
		{"cast": 0.15, "anim": "rush", "hit": "поджог тех, кто пересечёт след", "after": "длинное перемещение без телепортации", "fx": [{"c": "a_dash_hit", "dist": 11.0, "style": "charge", "r": 0.0, "mult": 0.0, "trail": "fire", "wings": true}],
		"dmg": 20.0, "ai": {"use": "escape", "rng": 10.0}, "npc": {"who": ["mage", "boss", "legend"], "lvl": 21}})
	T(L, 19, "thousand_tongues", "Тысяча чёрных языков", "Серия из восьми огненных языков бьёт из земли по выбранной области — каждый с короткой меткой-предупреждением.",
		{"cast": 0.7, "anim": "channel", "hit": "каждый язык подбрасывает и поджигает", "fx": [{"c": "a_sigil", "kind": "tongue", "at": "aim", "rng": 16.0, "r": 6.0, "n": 8, "interval": 0.18, "hit_r": 1.6, "mult": 0.55}],
		"dmg": 40.0, "ai": {"use": "aoe", "rng": 15.0}, "npc": {"who": ["mage", "boss", "legend"], "lvl": 24}})
	T(L, 20, "last_star", "Пламя последней звезды", "Высшая техника. Огромная огненная печать, взрыв последней звезды и пылающая поверхность арены на 12 с.",
		{"cast": 2.0, "mana": 135.0, "cd": 110.0, "anim": "channel", "hit": "взрыв 9 м, затем горящая земля", "after": "поверхность арены пылает 12 с, остаются выжженные следы",
		"fx": [{"c": "a_star", "r": 9.0, "rng": 16.0, "mult": 2.4}], "dmg": 72.0, "ai": {"use": "cataclysm", "rng": 15.0}, "npc": {"who": ["boss", "legend"], "lvl": 30}})

# ------------------------------------------------------------------ III
static func _storm(L: Array) -> void:
	T(L, 21, "storm_palm", "Грозовая ладонь", "Быстрый удар открытой ладонью, заряженной током: оглушает и перескакивает на соседа.",
		{"cast": 0.1, "hit": "оглушение 0,8 с, малый разряд в соседнюю цель", "fx": [{"c": "a_palm", "r": 2.4, "mult": 1.0, "stun": 0.8, "arc": 1}], "dmg": 26.0,
		"ai": {"use": "melee", "rng": 2.4}, "npc": {"who": ["mage", "rogue", "warrior", "guard", "boss"], "lvl": 6}})
	T(L, 22, "lightning_spear", "Молниевое копьё", "Концентрированный направленный разряд пронзает линию врагов.",
		{"cast": 0.4, "anim": "throw", "hit": "пронзает всех на линии 18 м", "fx": [{"c": "beam", "rng": 18.0, "w": 0.9}], "dmg": 34.0,
		"ai": {"use": "line", "rng": 17.0}, "npc": {"who": ["mage", "boss", "legend"], "lvl": 8}})
	T(L, 23, "thunder_lunge", "Громовой выпад", "Рука трещит током, затем — стремительный физический рывок с пробивающим ударом.",
		{"cast": 0.6, "anim": "rush", "phys": true, "mast": 4, "lvl": 12, "hit": "пробивающий удар, оглушение 1 с", "after": "после выпада рука немеет: 2 с нельзя атаковать техникой снова (кулдаун)",
		"fx": [{"c": "a_dash_hit", "dist": 10.0, "style": "charge", "r": 2.0, "mult": 1.8, "knock": 5.0, "stun": 1.0, "trail": "lightning"}], "dmg": 44.0,
		"ai": {"use": "gap", "rng": 11.0}, "npc": {"who": ["rogue", "warrior", "mage", "bandit", "boss", "legend"], "lvl": 12}})
	T(L, 24, "branching_arc", "Разветвлённая дуга", "Электричество перескакивает между пятью близкими целями.",
		{"hit": "разряд по цепочке из пяти целей", "fx": [{"c": "chain", "rng": 14.0, "jumps": 4}], "dmg": 28.0,
		"ai": {"use": "aoe", "rng": 13.0}, "npc": {"who": ["mage", "boss", "legend"], "lvl": 12}})
	T(L, 25, "lightning_claws", "Когти молнии", "Четыре стремительных когтистых удара током, каждый следующий быстрее.",
		{"cast": 0.05, "phys": true, "mast": 5, "anim": "slash", "hit": "серия 4 ударов, последний отбрасывает", "fx": [{"c": "a_claws", "n": 4, "r": 2.6, "mult": 0.55, "interval": 0.14}], "dmg": 30.0,
		"ai": {"use": "melee", "rng": 2.6}, "npc": {"who": ["rogue", "warrior", "bandit", "boss"], "lvl": 14}})
	T(L, 26, "electric_double", "Электрический двойник", "Энергетическая иллюзия отвлекает врагов и разряжается при разрушении.",
		{"anim": "seal", "hit": "разряд 3,5 м при разрушении двойника", "fx": [{"c": "a_decoy", "life": 5.0, "burst": 1.4, "dtype": "lightning", "r": 3.5}], "dmg": 30.0,
		"ai": {"use": "escape", "rng": 6.0}, "npc": {"who": ["mage", "rogue", "boss"], "lvl": 16}})
	T(L, 27, "storm_carapace", "Грозовой панцирь", "10 с персонажа окружает панцирь из молний: −20% получаемого урона, ударившего вплотную бьёт током.",
		{"anim": "channel", "hit": "атакующего вплотную оглушает разрядом", "fx": [{"c": "a_carapace", "dur": 10.0, "reduce": 0.2, "shock": 0.5}], "dmg": 18.0,
		"ai": {"use": "defend", "rng": 4.0}, "npc": {"who": ["mage", "warrior", "guard", "boss", "legend"], "lvl": 18}})
	T(L, 28, "thousand_discharges", "Тысяча разрядов", "Двенадцать быстрых направленных импульсов за 1,2 с в цели перед персонажем.",
		{"cast": 0.2, "anim": "palm", "hit": "каждый импульс прерывает подготовку", "fx": [{"c": "a_barrage", "n": 12, "interval": 0.1, "rng": 14.0, "cone": 60.0, "mult": 0.28}], "dmg": 30.0,
		"ai": {"use": "ranged", "rng": 13.0}, "npc": {"who": ["mage", "boss", "legend"], "lvl": 21}})
	T(L, 29, "sky_piercer", "Небесный пронзатель", "Долгая подготовка: над целью сгущается гроза, затем столб молнии пронзает землю.",
		{"cast": 1.8, "anim": "channel", "hit": "огромный урон в 2,5 м, оглушение 1,5 с", "after": "подготовку можно сорвать ударом", "fx": [{"c": "a_skypierce", "rng": 20.0, "r": 2.5, "delay": 0.8, "mult": 2.6}],
		"dmg": 60.0, "ai": {"use": "burst", "rng": 19.0}, "npc": {"who": ["mage", "boss", "legend"], "lvl": 24}})
	T(L, 30, "thunder_lord", "Повелитель небесного грома", "Высшая техника. Огромный электрический символ 12 м; молнии бьют по врагам на арене одна за другой, финальный удар — в центр.",
		{"cast": 1.8, "mana": 130.0, "cd": 110.0, "anim": "channel", "hit": "8 последовательных ударов + центральный", "after": "все электрические устройства рядом искрят",
		"fx": [{"c": "a_sigil", "kind": "thunder", "at": "aim", "rng": 14.0, "r": 12.0, "n": 8, "interval": 0.3, "hit_r": 2.2, "mult": 1.1, "finale": 2.0}], "dmg": 60.0,
		"ai": {"use": "cataclysm", "rng": 14.0}, "npc": {"who": ["boss", "legend"], "lvl": 30}})

# ------------------------------------------------------------------ IV
static func _elements(L: Array) -> void:
	T(L, 31, "water_dragon", "Водяной дракон", "Из воды и влаги воздуха складывается водяной дракон и врезается в цель, смывая и замедляя.",
		{"cast": 0.9, "school": "ice", "dtype": "ice", "vis": {"col": Color(0.35, 0.65, 1.0)}, "hit": "отбрасывание, промокание и замедление", "after": "намокшие сильнее страдают от молний",
		"fx": [{"c": "a_construct", "elem": "water", "segs": 10, "spd": 12.0, "rng": 24.0, "r": 1.5, "mult": 1.4, "boom": 3.5}], "dmg": 42.0, "ai": {"use": "line", "rng": 20.0},
		"npc": {"who": ["mage", "boss", "legend"], "lvl": 8}})
	T(L, 32, "water_prison", "Водяная темница", "Цель заключена в водяную сферу: не двигается и не колдует, пока маг удерживает технику (до 4 с).",
		{"cast": 0.4, "school": "ice", "dtype": "ice", "vis": {"col": Color(0.35, 0.65, 1.0)}, "hit": "обездвиживание и безмолвие", "after": "маг сам неподвижен, пока держит темницу; сильный удар по магу её разрушает",
		"fx": [{"c": "a_prison", "kind": "water", "rng": 9.0, "dur": 4.0, "channel": true}], "dmg": 10.0, "ai": {"use": "open", "rng": 8.0}, "npc": {"who": ["mage", "boss"], "lvl": 10}})
	T(L, 33, "great_wave", "Великая волна", "Широкая магическая волна прокатывается вперёд, сбивая и унося врагов.",
		{"cast": 0.7, "school": "ice", "dtype": "ice", "vis": {"col": Color(0.35, 0.7, 1.0)}, "hit": "отбрасывание 10 м, промокание", "fx": [{"c": "a_wave", "len": 14.0, "width": 9.0, "spd": 11.0, "knock": 14.0, "mult": 0.8}],
		"dmg": 32.0, "ai": {"use": "aoe", "rng": 12.0}, "npc": {"who": ["mage", "boss", "legend"], "lvl": 12}})
	T(L, 34, "wind_blades", "Ветровые лезвия", "Пять направленных режущих потоков воздуха, пролетающих сквозь цели.",
		{"cast": 0.25, "school": "air", "dtype": "air", "anim": "throw", "vis": {"col": Color(0.85, 1.0, 0.95)}, "hit": "кровотечение, прошивают насквозь", "fx": [{"c": "a_orbs", "mode": "wind", "n": 5, "spread": 36.0, "spd": 26.0, "rng": 18.0, "mult": 0.5, "pierce": 2, "status": {"bleed": 3.0}}],
		"dmg": 28.0, "ai": {"use": "ranged", "rng": 16.0}, "npc": {"who": ["mage", "rogue", "archer", "bandit", "boss"], "lvl": 12}})
	T(L, 35, "air_palm", "Воздушная ладонь", "Удар ладонью выбрасывает плотную волну воздуха — противника отбрасывает и сбивает с ног.",
		{"cast": 0.15, "school": "air", "dtype": "air", "phys": true, "mast": 4, "vis": {"col": Color(0.85, 1.0, 0.95)}, "hit": "отбрасывание 9 м, сбивание с ног",
		"fx": [{"c": "cone", "r": 6.0, "ang": 45.0, "knock": 16.0, "status": {"knockdown": 0.8}}], "dmg": 24.0, "ai": {"use": "defend", "rng": 5.0}, "npc": {"who": ["guard", "warrior", "mage", "rogue", "boss"], "lvl": 14}})
	T(L, 36, "storm_leap", "Штормовой прыжок", "Порыв ветра подбрасывает вверх и вперёд — на уступ, крышу или камень. Высота ограничена.",
		{"cast": 0.1, "school": "air", "dtype": "air", "phys": true, "mast": 5, "anim": "cast", "vis": {"col": Color(0.85, 1.0, 0.95)}, "hit": "приземление сбивает ближайших", "after": "в воздухе нельзя менять направление",
		"fx": [{"c": "a_leap", "up": 9.5, "dist": 9.0, "land_r": 2.5, "mult": 0.5}], "dmg": 16.0, "ai": {"use": "escape", "rng": 6.0}, "npc": {"who": ["rogue", "archer", "mage", "boss"], "lvl": 16}})
	T(L, 37, "stone_dragon", "Каменный дракон", "Из земли поднимается каменная конструкция-дракон и проламывается сквозь врагов.",
		{"cast": 1.0, "vis": {"col": Color(0.65, 0.5, 0.35)}, "hit": "тяжёлые удары, сбивание с ног", "after": "оставляет борозду и обломки", "fx": [{"c": "a_construct", "elem": "stone", "segs": 8, "spd": 10.0, "rng": 22.0, "r": 1.6, "mult": 1.6, "boom": 3.0}],
		"dmg": 48.0, "ai": {"use": "line", "rng": 18.0}, "npc": {"who": ["mage", "boss", "legend"], "lvl": 18}})
	T(L, 38, "earth_prison", "Земляная тюрьма", "Вокруг противника вырастает кольцо настоящих каменных столбов: выйти можно, только сломав их.",
		{"cast": 0.6, "vis": {"col": Color(0.65, 0.5, 0.35)}, "hit": "запирает в кольце 6 с", "after": "столбы — разрушаемые объекты; крупные боссы ломают их быстрее",
		"fx": [{"c": "a_prison", "kind": "earth", "rng": 12.0, "dur": 6.0, "n": 8, "r": 1.8}], "dmg": 12.0, "ai": {"use": "open", "rng": 11.0}, "npc": {"who": ["mage", "boss", "legend"], "lvl": 21}})
	T(L, 39, "lava_flow", "Лавовый поток", "По линии вперёд разливается раскалённая магическая порода на 6 с.",
		{"cast": 0.6, "school": "earth", "dtype": "fire", "vis": {"col": Color(1.0, 0.4, 0.1)}, "hit": "горение и замедление в потоке", "after": "поток поджигает дерево",
		"fx": [{"c": "zone", "kind": "fire", "at": "line", "len": 12.0, "r": 1.6, "dur": 6.0, "mult": 0.35, "prm": {"lava": true}}, {"c": "a_lava_slow", "len": 12.0, "dur": 6.0}], "dmg": 30.0,
		"ai": {"use": "line", "rng": 11.0}, "npc": {"who": ["mage", "boss", "legend"], "lvl": 24}})
	T(L, 40, "four_streams", "Владыка четырёх потоков", "Высшая техника. Четыре стадии: волна, ветровые лезвия, каменное кольцо и лава — одна за другой.",
		{"cast": 1.6, "mana": 125.0, "cd": 110.0, "anim": "channel", "hit": "отбрасывание → порезы → заточение → горение", "after": "истощение",
		"fx": [{"c": "a_wave", "len": 14.0, "width": 10.0, "spd": 12.0, "knock": 10.0, "mult": 0.6, "dtype": "ice"}, {"c": "a_orbs", "mode": "wind", "n": 7, "spread": 60.0, "spd": 26.0, "rng": 18.0, "mult": 0.4, "pierce": 3, "t": 0.7, "dtype": "air"},
			{"c": "a_prison", "kind": "earth", "rng": 14.0, "dur": 4.0, "n": 8, "r": 2.2, "t": 1.3}, {"c": "zone", "kind": "fire", "at": "target", "rng": 14.0, "r": 3.0, "dur": 5.0, "mult": 0.5, "t": 1.9}],
		"dmg": 56.0, "ai": {"use": "cataclysm", "rng": 13.0}, "npc": {"who": ["boss", "legend"], "lvl": 30}})

# ------------------------------------------------------------------ V
static func _illusion(L: Array) -> void:
	T(L, 41, "mirror_gaze", "Зеркальный взгляд", "8 с глаза видят подготовку атак: опасные замахи подсвечиваются заранее, окно идеального уклонения шире.",
		{"cast": 0.1, "anim": "seal", "hit": "—", "fx": [{"c": "a_foresight", "dur": 8.0}], "dmg": 0.0, "ai": {"use": "buff", "rng": 10.0}, "npc": {"who": ["rogue", "mage", "boss", "legend"], "lvl": 6}})
	T(L, 42, "hunter_eye", "Глаз охотника", "Взгляд находит слабость цели: её самая слабая защита ослабевает ещё сильнее на 10 с.",
		{"cast": 0.2, "anim": "seal", "hit": "уязвимость +30% к самому слабому типу урона", "fx": [{"c": "a_expose", "rng": 18.0, "dur": 10.0, "vuln": 0.3}], "dmg": 0.0,
		"ai": {"use": "open", "rng": 16.0}, "npc": {"who": ["archer", "rogue", "mage", "boss"], "lvl": 8}})
	T(L, 43, "false_silhouette", "Ложный силуэт", "Зрительная иллюзия персонажа остаётся на месте, сам он на 2,5 с исчезает из виду.",
		{"cast": 0.05, "phys": true, "mast": 3, "anim": "seal", "hit": "враги переключаются на силуэт", "fx": [{"c": "a_decoy", "life": 4.0, "burst": 0.0}, {"c": "buff", "to": "self", "status": "stealth", "dur": 2.5}], "dmg": 0.0,
		"ai": {"use": "escape", "rng": 6.0}, "npc": {"who": ["rogue", "bandit", "mage", "boss"], "lvl": 10}})
	T(L, 44, "shadow_maze", "Лабиринт теней", "В области 6 м на 7 с встают обманные тени и ложные ориентиры — враги теряют направление.",
		{"cast": 0.5, "hit": "замешательство: блуждание и промахи", "after": "боссы лишь замедляются", "fx": [{"c": "a_maze", "at": "aim", "rng": 12.0, "r": 6.0, "dur": 7.0}], "dmg": 0.0,
		"ai": {"use": "aoe", "rng": 11.0}, "npc": {"who": ["mage", "boss", "legend"], "lvl": 12}})
	T(L, 45, "perception_seal", "Печать восприятия", "Печать обнаруживает скрытые магические объекты, тайники, ловушки и разломы в 40 м.",
		{"cast": 0.4, "hit": "—", "fx": [{"c": "reveal", "r": 40.0, "dur": 12.0, "what": "magic"}], "dmg": 0.0, "ai": {"use": "never"}, "npc": {"who": ["mage", "rogue"], "lvl": 14}})
	T(L, 46, "reflected_art", "Отражённая техника", "Воспроизводит простое магическое действие (I–II ступень), которое вы уже изучили, увидев его дважды против себя. Любую способность скопировать нельзя.",
		{"cast": 0.3, "hit": "как у отражённого заклинания, 80% силы", "after": "работает только с разрешёнными простыми заклинаниями", "fx": [{"c": "a_reflect", "pow": 0.8}], "dmg": 0.0,
		"ai": {"use": "never"}, "npc": {"who": ["mage", "legend"], "lvl": 16}})
	T(L, 47, "thousand_reflections", "Тысяча отражений", "Вокруг встают четыре иллюзорных силуэта; враги тратят удары на отражения.",
		{"cast": 0.4, "hit": "отвлечение до 4 врагов", "fx": [{"c": "a_mirrors", "n": 4, "life": 6.0}], "dmg": 0.0, "ai": {"use": "escape", "rng": 8.0}, "npc": {"who": ["mage", "rogue", "boss", "legend"], "lvl": 18}})
	T(L, 48, "unseen_threat", "Невидимая угроза", "Враги в 7 м на 8 с плохо определяют направление удара: их атаки часто уходят мимо.",
		{"cast": 0.35, "hit": "45% промахов у поражённых", "fx": [{"c": "a_misdirect", "r": 7.0, "dur": 8.0, "miss": 0.45}], "dmg": 0.0, "ai": {"use": "defend", "rng": 6.0}, "npc": {"who": ["mage", "rogue", "boss", "legend"], "lvl": 21}})
	T(L, 49, "lord_gaze", "Взгляд владыки", "Расширенное восприятие на 10 с: все враги в 45 м отмечены, шанс критического удара +15%.",
		{"cast": 0.3, "hit": "—", "fx": [{"c": "a_overview", "r": 45.0, "dur": 10.0}, {"c": "buff", "to": "self", "status": "lord_gaze", "dur": 10.0, "prm": {"mods": {"crit": 0.15}}}], "dmg": 0.0,
		"ai": {"use": "buff", "rng": 18.0}, "npc": {"who": ["mage", "archer", "boss", "legend"], "lvl": 24}})
	T(L, 50, "endless_mirror", "Бесконечное зеркало", "Высшая иллюзия. Купол зеркал 10 м на 6 с: подходящие цели застывают в иллюзии, боссы теряют направление и защищаются хуже.",
		{"cast": 1.6, "mana": 120.0, "cd": 110.0, "anim": "channel", "hit": "оцепенение иллюзией (не боссы), уязвимость +25%", "after": "маг удерживает купол и не может атаковать",
		"fx": [{"c": "a_mirror_arena", "r": 10.0, "dur": 6.0}], "dmg": 0.0, "ai": {"use": "cataclysm", "rng": 9.0}, "npc": {"who": ["boss", "legend"], "lvl": 30}})

# ------------------------------------------------------------------ VI
static func _seal(L: Array) -> void:
	T(L, 51, "shadow_double", "Теневой двойник", "Создаёт временного двойника с вашим оружием на 15 с. Двойник физически ограничен: исчезает от одного сильного удара.",
		{"cast": 0.4, "hit": "двойник бьёт вашим оружием на 40% силы", "after": "двойник один", "fx": [{"c": "a_clone", "n": 1, "life": 15.0, "pow": 0.4, "mode": "fight"}], "dmg": 0.0,
		"ai": {"use": "summon", "rng": 14.0}, "npc": {"who": ["rogue", "mage", "boss", "legend"], "lvl": 6}})
	T(L, 52, "guardian_double", "Двойник-защитник", "Двойник встаёт рядом и принимает на себя половину урона, пока не развеется (10 с).",
		{"cast": 0.3, "hit": "50% урона по владельцу уходит в двойника", "fx": [{"c": "a_clone", "n": 1, "life": 10.0, "pow": 0.2, "mode": "guard"}], "dmg": 0.0,
		"ai": {"use": "defend", "rng": 6.0}, "npc": {"who": ["guard", "warrior", "mage", "boss"], "lvl": 8}})
	T(L, 53, "decoy_double", "Двойник-обманка", "Силуэт срывается с места и убегает в сторону, уводя за собой врагов.",
		{"cast": 0.05, "phys": true, "mast": 3, "hit": "враги гонятся за обманкой", "fx": [{"c": "a_decoy", "life": 4.0, "burst": 0.0, "run": 6.0}], "dmg": 0.0,
		"ai": {"use": "escape", "rng": 8.0}, "npc": {"who": ["rogue", "bandit", "mage", "boss"], "lvl": 10}})
	T(L, 54, "beast_pact", "Звериный договор", "Призывает союзного зверя из заключённых договоров (первый — волчий) на 25 с.",
		{"cast": 0.6, "anim": "summon", "hit": "зверь сражается за вас", "after": "договоры заключаются с побеждёнными зверями", "fx": [{"c": "a_pact", "n": 1, "life": 25.0}], "dmg": 0.0,
		"save": "Изучение и заключённые договоры хранятся в персонаже между эпохами.", "ai": {"use": "summon", "rng": 18.0}, "npc": {"who": ["archer", "mage", "boss", "legend"], "lvl": 12}})
	T(L, 55, "great_beast", "Призыв великого зверя", "Вызывает крупное существо из договора, увеличенное печатью, на 20 с.",
		{"cast": 1.2, "anim": "summon", "hit": "огромный зверь", "after": "только один великий зверь", "fx": [{"c": "a_pact", "n": 1, "life": 20.0, "great": true}], "dmg": 0.0,
		"ai": {"use": "summon", "rng": 18.0}, "npc": {"who": ["mage", "boss", "legend"], "lvl": 14}})
	T(L, 56, "binding_seal", "Связывающая печать", "Печать сковывает цель цепями: 3 с не может двигаться (боссы — 1 с).",
		{"cast": 0.3, "hit": "обездвиживание", "fx": [{"c": "a_bind", "rng": 12.0, "dur": 3.0}], "dmg": 8.0, "ai": {"use": "open", "rng": 11.0}, "npc": {"who": ["mage", "guard", "boss", "legend", "necromancer"], "lvl": 16}})
	T(L, 57, "suppression_seal", "Печать подавления", "8 с цель не может использовать заклинания и техники III ступени и выше, остальные стоят на 50% дороже.",
		{"cast": 0.3, "hit": "частичное подавление магии", "fx": [{"c": "a_suppress", "rng": 14.0, "dur": 8.0}], "dmg": 0.0, "ai": {"use": "interrupt", "rng": 13.0},
		"npc": {"who": ["mage", "guard", "boss", "legend", "necromancer"], "lvl": 18}})
	T(L, 58, "return_seal", "Печать возвращения", "Отзывает собственных призванных существ к владельцу и восстанавливает им 25% здоровья.",
		{"cast": 0.2, "hit": "—", "fx": [{"c": "a_recall", "heal": 0.25}], "dmg": 0.0, "ai": {"use": "never"}, "npc": {"who": ["mage", "necromancer", "boss"], "lvl": 21}})
	T(L, 59, "rune_chain", "Великая рунная цепь", "Рунические цепи приковывают до четырёх врагов к якорю: обездвиживание 2,5 с, урон по одному делится на всех.",
		{"cast": 0.6, "hit": "обездвиживание и общий урон (25%)", "fx": [{"c": "a_chains", "r": 8.0, "max": 4, "dur": 6.0, "root": 2.5}], "dmg": 14.0, "ai": {"use": "aoe", "rng": 8.0},
		"npc": {"who": ["mage", "boss", "legend", "necromancer"], "lvl": 24}})
	T(L, 60, "summon_cathedral", "Собор призывов", "Высшая техника. Огромный круг призыва: до трёх существ ваших договоров и один великий зверь на 25 с.",
		{"cast": 2.2, "mana": 140.0, "cd": 120.0, "anim": "summon", "hit": "группа призванных", "after": "истощение; лимит призывов мира не превышается",
		"fx": [{"c": "a_pact", "n": 3, "life": 25.0, "cathedral": true}], "dmg": 0.0, "ai": {"use": "summon", "rng": 18.0}, "npc": {"who": ["boss", "legend"], "lvl": 30}})

# ------------------------------------------------------------------ VII
static func _avatar(L: Array) -> void:
	T(L, 61, "ghost_hand", "Призрачная рука", "Над плечом возникает огромная энергетическая рука и обрушивает один удар.",
		{"cast": 0.45, "mana": 36.0, "hit": "сокрушающий удар 3 м, сбивание с ног", "fx": [{"c": "a_limb", "kind": "hand", "rng": 9.0, "r": 3.0, "mult": 1.3}], "dmg": 40.0,
		"ai": {"use": "burst", "rng": 9.0}, "npc": {"who": ["mage", "warrior", "boss", "legend"], "lvl": 8}})
	T(L, 62, "astral_ribs", "Астральные рёбра", "Частичная энергетическая конструкция-рёбра: принимает 60% урона, пока не сломается (запас 140 + 6×уровень). Тянет ману.",
		{"cast": 0.5, "mana": 45.0, "cd": 16.0, "hit": "—", "after": "−4 маны/с, 8 с; ломается при исчерпании запаса", "fx": [{"c": "a_avatar", "stage": "ribs", "dur": 8.0, "pool": 140.0, "absorb": 0.6, "drain": 4.0}],
		"dmg": 0.0, "ai": {"use": "defend", "rng": 8.0}, "npc": {"who": ["mage", "boss", "legend"], "lvl": 10}})
	T(L, 63, "ghost_guardian", "Призрачный страж", "Верхний контур стража: поглощает 50% урона и бьёт руками тех, кто подходит вплотную.",
		{"cast": 0.7, "mana": 55.0, "cd": 20.0, "hit": "удары рук стража отбрасывают", "after": "−6 маны/с, 10 с", "fx": [{"c": "a_avatar", "stage": "upper", "dur": 10.0, "pool": 200.0, "absorb": 0.5, "drain": 6.0, "strike": 0.6}],
		"dmg": 30.0, "ai": {"use": "defend", "rng": 6.0}, "npc": {"who": ["mage", "boss", "legend"], "lvl": 12}})
	T(L, 64, "titan_fist", "Кулак титана", "Исполинский энергетический кулак: тяжёлый удар с воронкой.",
		{"cast": 0.7, "mana": 52.0, "hit": "удар 4 м, оглушение 1 с, подброс", "after": "оставляет трещины", "fx": [{"c": "a_limb", "kind": "fist", "rng": 10.0, "r": 4.0, "mult": 1.8}], "dmg": 48.0,
		"ai": {"use": "burst", "rng": 10.0}, "npc": {"who": ["warrior", "mage", "boss", "legend"], "lvl": 14}})
	T(L, 65, "ancient_spirit_shield", "Щит древнего духа", "Аватар выставляет перед героем гигантский щит: спереди полностью блокирует снаряды и удары (запас 320).",
		{"cast": 0.4, "mana": 58.0, "cd": 20.0, "hit": "—", "after": "−6 маны/с, 7 с; сзади не защищает", "fx": [{"c": "a_avatar", "stage": "shield", "dur": 7.0, "pool": 320.0, "absorb": 1.0, "drain": 6.0, "front": true}],
		"dmg": 0.0, "ai": {"use": "defend", "rng": 14.0}, "npc": {"who": ["guard", "warrior", "mage", "boss", "legend"], "lvl": 16}})
	T(L, 66, "astral_knight_blade", "Клинок астрального рыцаря", "Энергетический рыцарь возникает за спиной и наносит широкий направленный удар клинком.",
		{"cast": 0.6, "mana": 60.0, "hit": "разрез 9 м дугой 140°", "fx": [{"c": "a_limb", "kind": "blade", "rng": 9.0, "r": 9.0, "ang": 140.0, "mult": 1.5}], "dmg": 46.0,
		"ai": {"use": "aoe", "rng": 8.0}, "npc": {"who": ["warrior", "mage", "boss", "legend"], "lvl": 18}})
	T(L, 67, "keeper_halfform", "Полуформа хранителя", "Вокруг героя встаёт верхняя часть гигантской фигуры: поглощает 55% урона и бьёт вместе с хозяином.",
		{"cast": 1.0, "mana": 75.0, "cd": 30.0, "hit": "каждый ваш удар повторяет рука хранителя", "after": "−8 маны/с, 12 с; разрушается", "fx": [{"c": "a_avatar", "stage": "half", "dur": 12.0, "pool": 360.0, "absorb": 0.55, "drain": 8.0, "strike": 0.8, "echo": 0.6}],
		"dmg": 38.0, "ai": {"use": "buff", "rng": 10.0}, "npc": {"who": ["mage", "boss", "legend"], "lvl": 21}})
	T(L, 68, "giant_wings", "Крылья исполина", "Аватар раскрывает энергетические крылья: длинный защищённый манёвр и удар при приземлении.",
		{"cast": 0.3, "mana": 60.0, "cd": 18.0, "anim": "channel", "hit": "приземление отбрасывает в 4 м", "after": "в полёте неуязвимость 0,6 с", "fx": [{"c": "a_leap", "up": 7.0, "dist": 15.0, "land_r": 4.0, "mult": 0.9, "wings": true, "invuln": 0.6}],
		"dmg": 30.0, "ai": {"use": "escape", "rng": 10.0}, "npc": {"who": ["mage", "boss", "legend"], "lvl": 24}})
	T(L, 69, "armed_keeper", "Вооружённый хранитель", "Полноразмерный ограниченный аватар с мечом: рубит, колет и прикрывает; поглощает 60% урона.",
		{"cast": 1.4, "mana": 95.0, "cd": 45.0, "hit": "разрез, укол и защита", "after": "−10 маны/с, 15 с; разрушается при исчерпании запаса", "fx": [{"c": "a_avatar", "stage": "full", "dur": 15.0, "pool": 560.0, "absorb": 0.6, "drain": 10.0, "strike": 1.1, "echo": 0.8}],
		"dmg": 50.0, "ai": {"use": "buff", "rng": 12.0}, "npc": {"who": ["boss", "legend"], "lvl": 26}})
	T(L, 70, "astral_emperor", "АСТРАЛЬНЫЙ ИМПЕРАТОР", "Высшая техника. Огромное энергетическое воплощение со своей моделью, короной, двумя клинками и анимациями: поглощает урон, рубит и выносит приговор.",
		{"cast": 2.4, "mana": 200.0, "cd": 160.0, "anim": "channel", "hit": "приговор императора: удар 8 м каждые 5 с", "after": "−14 маны/с, 18 с; разрушается; затем глубокое истощение",
		"fx": [{"c": "a_avatar", "stage": "emperor", "dur": 18.0, "pool": 1000.0, "absorb": 0.7, "drain": 14.0, "strike": 1.6, "echo": 1.0, "sentence": 2.2}], "dmg": 64.0,
		"ai": {"use": "cataclysm", "rng": 14.0}, "npc": {"who": ["boss", "legend"], "lvl": 32}})

# ------------------------------------------------------------------ VIII
static func _life(L: Array) -> void:
	T(L, 71, "vital_seal", "Печать жизненной энергии", "12 с всё лечение, получаемое персонажем, на 30% сильнее.",
		{"school": "heal", "dtype": "light", "vis": {"col": Color(1.0, 0.45, 0.5)}, "hit": "—", "fx": [{"c": "buff", "to": "self", "status": "vital_seal", "dur": 12.0, "prm": {"mods": {"heal_in": 0.3}}}], "dmg": 0.0,
		"ai": {"use": "buff", "rng": 10.0}, "npc": {"who": ["mage", "necromancer", "boss"], "lvl": 6}})
	T(L, 72, "crimson_mend", "Багровое восстановление", "Постепенно восстанавливает здоровье (3%/с, не более 24% за применение); после — 10 с лечение слабее.",
		{"school": "necro", "hit": "—", "after": "«багровая усталость»: −30% лечения 10 с", "fx": [{"c": "a_hot", "pct": 0.03, "dur": 8.0, "cap": 0.24}], "dmg": 0.0,
		"ai": {"use": "heal", "rng": 6.0}, "npc": {"who": ["mage", "necromancer", "boss"], "lvl": 8}})
	T(L, 73, "soul_bond", "Связь душ", "Связывает душу мага с врагом на 10 с: 30% урона, получаемого магом, переходит на связанного.",
		{"school": "necro", "hit": "общий урон", "after": "связь рвётся на расстоянии больше 20 м", "fx": [{"c": "a_soul_link", "rng": 14.0, "dur": 10.0, "share": 0.3}], "dmg": 0.0,
		"ai": {"use": "open", "rng": 13.0}, "npc": {"who": ["necromancer", "mage", "boss", "legend"], "lvl": 10}})
	T(L, 74, "living_shadow", "Ожившая тень", "Тень мага отделяется и сражается рядом 15 с.",
		{"school": "necro", "anim": "summon", "hit": "тень бьёт тьмой", "fx": [{"c": "summon", "id": "living_shadow", "n": 1, "life": 15.0, "limit": 1, "at": "front"}], "dmg": 0.0,
		"ai": {"use": "summon", "rng": 16.0}, "npc": {"who": ["necromancer", "mage", "rogue", "boss"], "lvl": 12}})
	T(L, 75, "bone_ward", "Печать костяного стража", "Ставит костяной тотем-страж на 15 с: перехватывает снаряды и замедляет врагов рядом. Его можно разбить.",
		{"school": "necro", "anim": "summon", "hit": "замедление в 4 м", "after": "тотем имеет прочность", "fx": [{"c": "a_ward", "life": 15.0, "hp": 160.0, "r": 4.0}], "dmg": 0.0,
		"ai": {"use": "defend", "rng": 10.0}, "npc": {"who": ["necromancer", "mage", "boss"], "lvl": 14}})
	T(L, 76, "healing_dome", "Исцеляющий купол", "Купол 4 м на 8 с: союзники внутри постепенно восстанавливают здоровье.",
		{"school": "heal", "dtype": "light", "vis": {"col": Color(1.0, 0.75, 0.6)}, "hit": "—", "fx": [{"c": "zone", "kind": "heal", "at": "self", "r": 4.0, "dur": 8.0, "prm": {"hps_pct": 0.025}}, {"c": "a_dome_vis", "r": 4.0, "dur": 8.0}],
		"dmg": 0.0, "ai": {"use": "heal", "rng": 6.0}, "npc": {"who": ["mage", "boss"], "lvl": 16}})
	T(L, 77, "forbidden_exchange", "Запретный обмен", "Отдаёт 20% текущего здоровья: следующая техника или заклинание в течение 10 с сильнее на 45%.",
		{"school": "necro", "mana": 10.0, "cd": 40.0, "hit": "—", "after": "нельзя опуститься ниже 30% здоровья; в Hardcore — истощение 20 с", "fx": [{"c": "a_exchange", "hp": 0.2, "pow": 0.45, "dur": 10.0}], "dmg": 0.0,
		"ai": {"use": "buff", "rng": 12.0}, "npc": {"who": ["necromancer", "boss", "legend"], "lvl": 18}})
	T(L, 78, "flesh_mend", "Восстановление плоти", "Hardcore: ускоряет заживление выбранной (или худшей) травмы и унимает кровотечение. Вне Hardcore — лечит 15%.",
		{"school": "heal", "dtype": "light", "vis": {"col": Color(1.0, 0.65, 0.6)}, "cast": 1.0, "hit": "—", "after": "не лечит заражение и не сращивает несложенный перелом", "fx": [{"c": "a_mend", "heal": 0.7}], "dmg": 0.0,
		"ai": {"use": "heal", "rng": 4.0}, "npc": {"who": ["mage", "boss"], "lvl": 21}})
	T(L, 79, "strength_return", "Печать возвращения сил", "Снимает временные негативные эффекты (замедление, яд, горение, слабость, оцепенение…) и возвращает 30 выносливости и немного маны.",
		{"school": "heal", "dtype": "light", "vis": {"col": Color(1.0, 0.9, 0.6)}, "hit": "—", "after": "мана возвращается в пределах общего лимита восстановления", "fx": [{"c": "a_cleanse", "stamina": 30.0, "mana": 0.12}], "dmg": 0.0,
		"ai": {"use": "heal", "rng": 4.0}, "npc": {"who": ["mage", "boss", "legend"], "lvl": 24}})
	T(L, 80, "great_rebirth", "ВЕЛИКОЕ ВОЗРОЖДЕНИЕ", "Высшая техника. Стабилизирует тяжелораненых союзников в 10 м: поднимает здоровье до 40%, останавливает кровотечения, ускоряет восстановление. Смерть не отменяет.",
		{"school": "heal", "dtype": "light", "cast": 2.0, "mana": 130.0, "cd": 140.0, "vis": {"col": Color(1.0, 0.85, 0.6)}, "hit": "—", "after": "погибших не поднимает; истощение",
		"fx": [{"c": "a_rebirth", "r": 10.0, "floor": 0.4, "regen": 10.0}], "dmg": 0.0, "ai": {"use": "heal", "rng": 10.0}, "npc": {"who": ["boss", "legend"], "lvl": 30}})

# ------------------------------------------------------------------ IX
static func _space(L: Array) -> void:
	T(L, 81, "phase_step", "Фазовый шаг", "Короткая настоящая телепортация на 7 м — только для тех, кто изучил технику. Свой звук, вспышка и расход маны.",
		{"cast": 0.05, "mana": 16.0, "cd": 4.0, "hit": "—", "after": "0,2 с неуязвимости; сквозь стены не переносит", "fx": [{"c": "a_blink", "dist": 7.0, "invuln": 0.2}], "dmg": 0.0,
		"ai": {"use": "escape", "rng": 6.0}, "npc": {"who": ["mage", "boss", "legend"], "lvl": 6}})
	T(L, 82, "space_mark", "Пространственная метка", "Оставляет на земле пространственную метку на 3 минуты (одна).",
		{"cast": 0.2, "mana": 10.0, "cd": 3.0, "hit": "—", "after": "метка исчезает при смене мира, измерения или эпохи", "fx": [{"c": "a_mark", "life": 180.0}], "dmg": 0.0, "ai": {"use": "never"},
		"save": "Изучение хранится в персонаже; сама метка временная и в сохранение не попадает.", "npc": {"who": ["mage", "boss"], "lvl": 8}})
	T(L, 83, "instant_return", "Мгновенное возвращение", "После 0,6 с концентрации переносит к своей метке (до 60 м). Урон прерывает концентрацию.",
		{"cast": 0.6, "mana": 30.0, "cd": 14.0, "prev": "lt_space_mark", "hit": "—", "after": "без метки не работает", "fx": [{"c": "a_return", "max": 60.0}], "dmg": 0.0,
		"ai": {"use": "never"}, "npc": {"who": ["mage", "boss"], "lvl": 10}})
	T(L, 84, "distorted_blade", "Искажённый клинок", "Локальный пространственный разрез вдоль линии 10 м: игнорирует половину брони.",
		{"cast": 0.35, "anim": "slash", "hit": "разрез пространства, пробивание брони 50%", "fx": [{"c": "a_rift_cut", "len": 10.0, "delay": 0.3, "mult": 1.2}], "dmg": 40.0,
		"ai": {"use": "line", "rng": 10.0}, "npc": {"who": ["mage", "rogue", "boss", "legend"], "lvl": 12}})
	T(L, 85, "pocket_shelter", "Карманное укрытие", "Персонаж на 1,5 с уходит в карманное пространство: недосягаем, но и сам ничего не делает; возвращается на то же место.",
		{"cast": 0.05, "mana": 30.0, "cd": 18.0, "hit": "—", "after": "после выхода 1 с нельзя повторить защиту", "fx": [{"c": "a_pocket", "dur": 1.5}], "dmg": 0.0,
		"ai": {"use": "escape", "rng": 5.0}, "npc": {"who": ["mage", "boss", "legend"], "lvl": 14}})
	T(L, 86, "mirror_portal", "Зеркальный портал", "Соединяет вас и точку прицела (до 18 м по открытому пути) парой порталов на 10 с: союзники и враги проходят насквозь.",
		{"cast": 0.6, "mana": 44.0, "cd": 22.0, "hit": "перемещение через портал", "after": "порталы не открываются в стенах и за препятствиями", "fx": [{"c": "a_portal", "rng": 18.0, "dur": 10.0}], "dmg": 0.0,
		"ai": {"use": "never"}, "npc": {"who": ["mage", "boss", "legend"], "lvl": 16}})
	T(L, 87, "distance_rift", "Разрыв дистанции", "Короткий пространственный переход за спину цели (до 14 м) и удар из разрыва.",
		{"cast": 0.25, "mana": 34.0, "hit": "удар со спины", "after": "переход виден: в точке выхода заранее раскрывается разрыв", "fx": [{"c": "a_gap", "rng": 14.0, "mult": 1.3}], "dmg": 36.0,
		"ai": {"use": "gap", "rng": 14.0}, "npc": {"who": ["mage", "rogue", "boss", "legend"], "lvl": 18}})
	T(L, 88, "ghost_phase", "Призрачная фаза", "3 с физические удары проходят сквозь персонажа (−90% физ. урона), но магия ранит на 25% сильнее.",
		{"cast": 0.05, "mana": 40.0, "cd": 20.0, "hit": "—", "after": "магия бьёт сильнее", "fx": [{"c": "buff", "to": "self", "status": "ghost_phase", "dur": 3.0, "prm": {"vuln": {"slash": -0.9, "pierce": -0.9, "blunt": -0.9, "fire": 0.25, "ice": 0.25, "lightning": 0.25, "dark": 0.25, "light": 0.25, "energy": 0.25, "time": 0.25}, "ghost": true}}],
		"dmg": 0.0, "ai": {"use": "defend", "rng": 4.0}, "npc": {"who": ["mage", "rogue", "boss", "legend"], "lvl": 21}})
	T(L, 89, "two_worlds_seal", "Печать двух миров", "Область 6 м на 8 с, где пространство тонко: вражеские снаряды искривляются и гаснут, врагов внутри рывками смещает, скрытые разломы проявляются.",
		{"cast": 0.8, "hit": "смещение врагов, гашение снарядов", "fx": [{"c": "a_anomaly", "at": "aim", "rng": 12.0, "r": 6.0, "dur": 8.0}], "dmg": 18.0, "ai": {"use": "aoe", "rng": 11.0},
		"npc": {"who": ["mage", "boss", "legend"], "lvl": 24}})
	T(L, 90, "dimension_gate", "ВРАТА ИЗМЕРЕНИЙ", "Высшая техника. Большой портал на 12 с: обычных врагов затягивает и выбрасывает за 40 м, союзники могут пройти к вашей метке или на 40 м вперёд. Боссов лишь замедляет.",
		{"cast": 2.0, "mana": 130.0, "cd": 120.0, "anim": "channel", "hit": "перенос врагов прочь", "after": "истощение", "fx": [{"c": "a_gate", "rng": 12.0, "dur": 12.0, "r": 3.0}], "dmg": 0.0,
		"ai": {"use": "cataclysm", "rng": 11.0}, "npc": {"who": ["boss", "legend"], "lvl": 30}})

# ------------------------------------------------------------------ X
static func _ascend(L: Array) -> void:
	T(L, 91, "legend_breath", "Дыхание легенды", "12 с: урон +20%, скорость +15%, скорость атак +20%, получаемый урон −10%. После — 6 с вялости.",
		{"cast": 0.2, "phys": true, "mast": 6, "lvl": 18, "anim": "roar", "hit": "—", "after": "вялость: −30% скорости атак 6 с",
		"fx": [{"c": "buff", "to": "self", "status": "legend_breath", "dur": 12.0, "prm": {"mods": {"dmg_pct": 0.2, "speed": 0.15, "aspd": 0.2, "taken_pct": -0.1}, "after": "legend_fatigue"}}], "dmg": 0.0,
		"ai": {"use": "buff", "rng": 10.0}, "npc": {"who": ["warrior", "rogue", "archer", "mage", "knight", "boss", "legend"], "lvl": 18}})
	T(L, 92, "elemental_crown", "Стихийный венец", "Объединяет две ваших сильнейших стихийных школы: 10 с каждый удар несёт урон обеих стихий.",
		{"cast": 0.5, "hit": "+20% урона каждой из двух стихий", "after": "нужны две изученные стихийные школы", "req2": {"schools2": 6}, "fx": [{"c": "a_crown_elem", "dur": 10.0, "add": 0.2}], "dmg": 0.0,
		"ai": {"use": "buff", "rng": 10.0}, "npc": {"who": ["mage", "boss", "legend"], "lvl": 21}})
	T(L, 93, "absolute_rune", "Руна абсолютной защиты", "Мощный разрушаемый купол 4 м на 10 с: гасит снаряды, союзники внутри получают на 70% меньше урона, пока купол цел (запас 600).",
		{"cast": 0.8, "hit": "—", "after": "купол разрушается при исчерпании запаса", "fx": [{"c": "a_barrier", "r": 4.0, "dur": 10.0, "pool": 600.0, "reduce": 0.7}], "dmg": 0.0,
		"ai": {"use": "defend", "rng": 10.0}, "npc": {"who": ["mage", "guard", "boss", "legend"], "lvl": 22}})
	T(L, 94, "sky_beast_wrath", "Гнев небесного зверя", "Энергетическое существо исполинских размеров проносится по полю на 30 м, сминая всех на пути.",
		{"cast": 1.2, "hit": "огромный урон и отбрасывание по полосе 4 м", "fx": [{"c": "a_construct", "elem": "beast", "segs": 6, "spd": 18.0, "rng": 30.0, "r": 2.2, "mult": 2.0, "boom": 5.0, "straight": true}], "dmg": 56.0,
		"ai": {"use": "line", "rng": 26.0}, "npc": {"who": ["mage", "boss", "legend"], "lvl": 24}})
	T(L, 95, "thousand_seals", "Тысяча печатей", "Восемь печатей-ловушек вокруг точки: каждая сковывает и взрывается при приближении врага; через 6 с оставшиеся детонируют цепью.",
		{"cast": 1.0, "hit": "обездвиживание + взрыв", "fx": [{"c": "a_traps", "at": "aim", "rng": 12.0, "n": 8, "r": 5.0, "arm": 0.6, "life": 6.0, "mult": 0.8}], "dmg": 40.0,
		"ai": {"use": "aoe", "rng": 11.0}, "npc": {"who": ["mage", "boss", "legend"], "lvl": 24}})
	T(L, 96, "reflection_lord", "Владыка отражений", "Три сильных, но ограниченных зеркальных бойца: бьют вашим оружием и исчезают после двух полученных ударов.",
		{"cast": 1.0, "hit": "три двойника на 70% силы", "after": "не больше трёх, 12 с", "fx": [{"c": "a_clone", "n": 3, "life": 12.0, "pow": 0.7, "mode": "fight", "hits": 2}], "dmg": 0.0,
		"ai": {"use": "summon", "rng": 14.0}, "npc": {"who": ["boss", "legend"], "lvl": 26}})
	T(L, 97, "astral_awakening", "Астральное пробуждение", "15 с усиленного магического состояния: техники и заклинания на 30% дешевле и быстрее, сила +25%. После — 10 с мана не восстанавливается.",
		{"cast": 0.8, "mana": 30.0, "cd": 120.0, "hit": "—", "after": "10 с без восстановления маны", "fx": [{"c": "a_awaken", "dur": 15.0}], "dmg": 0.0,
		"ai": {"use": "buff", "rng": 14.0}, "npc": {"who": ["mage", "boss", "legend"], "lvl": 26}})
	T(L, 98, "element_schism", "Великий раскол стихий", "Арена 12 м раскалывается: кольца огня, льда, молнии и камня бьют одно за другим.",
		{"cast": 1.5, "mana": 110.0, "cd": 70.0, "anim": "channel", "hit": "горение → замедление → оглушение → сбивание", "fx": [{"c": "a_schism", "r": 12.0, "rng": 14.0, "mult": 0.9}], "dmg": 50.0,
		"ai": {"use": "cataclysm", "rng": 13.0}, "npc": {"who": ["boss", "legend"], "lvl": 28}})
	T(L, 99, "titan_last_will", "Последняя воля титана", "Одна исключительно мощная атака: стоит половину максимума маны и 30% текущего здоровья.",
		{"cast": 1.4, "mana": 0.0, "cd": 300.0, "anim": "slam", "hit": "удар 6 м огромной силы", "after": "истощение 12 с", "fx": [{"c": "a_titan_will", "r": 6.0, "rng": 8.0, "mana_pct": 0.5, "hp_pct": 0.3}], "dmg": 120.0,
		"ai": {"use": "burst", "rng": 8.0}, "npc": {"who": ["boss", "legend"], "lvl": 28}})
	T(L, 100, "true_ascension", "ИСТИННОЕ ВОСХОЖДЕНИЕ", "Редчайшая высшая техника: объединяет мастерство трёх направлений в кратковременную легендарную форму на 15 с.",
		{"cast": 2.4, "mana": 180.0, "cd": 600.0, "anim": "channel", "hit": "легендарная форма: урон +30%, получаемый урон −20%, спиральные искры при ударах", "after": "глубокое истощение 15 с",
		"req2": {"groups3": 3}, "fx": [{"c": "a_ascend", "dur": 15.0}], "dmg": 40.0, "ai": {"use": "buff", "rng": 12.0}, "npc": {"who": ["legend"], "lvl": 34}})

# ===================================================================== learning
static func group_school(d: CharData, e: Dictionary) -> String:
	var s := str(e.get("school", ""))
	if s == "best":
		return d.best_school() if d != null else ""
	return s

static func known_in_group(d: CharData, gi: int) -> int:
	var n := 0
	for id in d.techniques:
		if int(get_t(str(id)).get("group", -1)) == gi:
			n += 1
	return n

static func art_points_total(d: CharData) -> int:
	return maxi(0, (d.level - 4) / 2) + int(d.knowledge.get("art_pts_bonus", 0))

static func art_points_spent(d: CharData) -> int:
	var n := 0
	for id in d.techniques:
		n += int(get_t(str(id)).get("req", {}).get("pts", 0))
	return n

static func art_points(d: CharData) -> int:
	return art_points_total(d) - art_points_spent(d)

static func best_melee_mastery(d: CharData) -> int:
	var best := 0
	for c in DBAbilities.WEAPON_CATS:
		best = maxi(best, d.mastery_level(c))
	return best

## Why the hero (or any CharData) cannot learn technique `id` now ("" = can).
## `a` (optional) is the actor: its mana pool must hold the price.
static func block_learn(d: CharData, id: String, a = null) -> String:
	var e := get_t(id)
	if e.is_empty():
		return "нет такой техники"
	if id in d.techniques:
		return "уже изучено"
	var r: Dictionary = e.req
	if d.level < int(r.lvl):
		return "нужен уровень %d" % int(r.lvl)
	if not (r.cls as Array).is_empty() and not d.class_id in r.cls:
		return "только для классов: %s" % ", ".join((r.cls as Array).map(func(c): return DBSkills.CLASSES.get(c, {}).get("name", c)))
	if r.has("mast") and best_melee_mastery(d) < int(r.mast):
		return "нужно мастерство оружия %d" % int(r.mast)
	if r.has("slvl"):
		var sch := group_school(d, e)
		if sch == "" or not d.knows_school(sch):
			return "нужна магическая специализация: %s" % DBAbilities.school_info(str(e.school)).get("name", "любая школа") if str(e.school) != "best" else "нужна изученная школа магии"
		if d.school_level(sch) < int(r.slvl):
			return "нужно мастерство школы «%s» %d" % [DBAbilities.school_info(sch).get("name", sch), int(r.slvl)]
		if d.magic_rank() < int(r.rank):
			return "нужен ранг «%s»" % DBAbilities.RANK_NAMES[int(r.rank)]
	if str(r.prev) != "" and not str(r.prev) in d.techniques:
		return "сначала изучите «%s»" % name_of(str(r.prev))
	if known_in_group(d, int(e.group)) < int(r.group_known):
		return "мастерство направления: нужно знать %d техн. «%s»" % [int(r.group_known), GROUPS[int(e.group)].name]
	if r.has("schools2"):
		var good := 0
		for s in d.schools:
			if DBSkills.SCHOOLS.has(s) and int(d.schools[s].lvl) >= int(r.schools2):
				good += 1
		if good < 2:
			return "нужны две стихийные школы с мастерством %d" % int(r.schools2)
	if r.has("groups3"):
		var gs := 0
		for gi in GROUPS.size():
			if gi != int(e.group) and known_in_group(d, gi) >= 3:
				gs += 1
		if gs < int(r.groups3):
			return "нужно по 3 техники в %d разных направлениях" % int(r.groups3)
	if bool(r.know) and not (d.knowledge.has("know_" + id) or d.knowledge.has("tome_" + id)):
		return "нужен наставник или редкий свиток техники"
	if bool(r.trial) and not d.knowledge.has("trial_art_" + str(GROUPS[int(e.group)].id)):
		return "нужно пройти испытание направления"
	if art_points(d) < int(r.pts):
		return "нужно очков техник: %d (есть %d)" % [int(r.pts), art_points(d)]
	if a != null and is_instance_valid(a) and float(e.mana) > float(a.max_mana) + 0.5:
		return "запас маны мал для этой техники (%d / %d)" % [int(a.max_mana), int(e.mana)]
	return ""

static func learn(d: CharData, id: String, a = null, source := "self") -> bool:
	if block_learn(d, id, a) != "":
		return false
	d.techniques.append(id)
	journal_add(id, source)
	# the learnt art takes a free cell of the «Техники» panel at once
	var cell := d.auto_assign_art(id)
	if d == Profile.char and str(get_t(id).get("type", "active")) == "active":
		if cell >= 0 and d.techniques.size() == 1:
			d.ab_page = CharData.ARTS_PAGE          # the very first art: show its panel right away
		if cell >= 0:
			Events.notify.emit("«%s» на панели «Техники», ячейка %d (кнопка ⇄ на экране)" % [name_of(id), cell + 1], Color(0.6, 0.9, 1.0))
		else:
			Events.notify.emit("«%s» изучена. Панель «Техники» занята — назначьте её в меню техник" % name_of(id), Color(0.9, 0.8, 0.45))
	if id == "lt_beast_pact" and not d.knowledge.has("pact_wolf"):
		d.knowledge["pact_wolf"] = true
	return true

## Journal of learnt techniques (profile-level: survives eras and the
## character's own record).
static func journal_add(id: String, source: String) -> void:
	var j: Array = Profile.legacy.get("arts_journal", [])
	for x in j:
		if str(x.id) == id:
			return
	j.append({"id": id, "era": Profile.current_era, "day": snappedf(Game.game_time, 0.01), "source": source, "uses": 0})
	Profile.legacy["arts_journal"] = j

static func journal_use(id: String) -> void:
	for x in Profile.legacy.get("arts_journal", []):
		if str(x.id) == id:
			x.uses = int(x.get("uses", 0)) + 1
			return

## A rare scroll of a technique (the knowledge for the higher arts).
static func scroll(id: String) -> Dictionary:
	var it := ItemDB.create("arcane_treatise", 2, 1, null, false)
	it.knowledge = "tome_" + id
	it.name = "Свиток техники «%s»" % name_of(id)
	return it

## A boss may carry a rare scroll of a higher technique (7th–9th).
static func boss_scroll_drop(pos: Vector3) -> void:
	if Game.world == null or Game.world.get("loot") == null or randf() > 0.3:
		return
	var gi := randi() % GROUPS.size()
	var e: Dictionary = of_group(gi)[6 + randi() % 3]
	Game.world.loot.spawn_drop(scroll(str(e.id)), pos + Vector3(-1.0, 0, 0.6))

# ===================================================================== NPCs
## May an NPC / rival learn `id`? who: a rival record or an actor.
## Rules: level, class or kind, the discipline (school for magic, weapon
## mastery for physical arts), a mentor for the higher arts, the supreme
## arts only for bosses and living legends. Returns "" when allowed.
static func npc_block(who, id: String) -> String:
	var e := get_t(id)
	if e.is_empty():
		return "нет такой техники"
	var lvl := 1
	var cls := "warrior"
	var kind := ""
	var mentor := false
	if who is Dictionary:
		lvl = int(who.get("level", 1))
		cls = str(who.get("class_id", "warrior"))
		kind = str(who.get("kind", ""))
		mentor = bool(who.get("mentor", false)) or kind in ["boss", "legend"]
	elif who != null and is_instance_valid(who):
		lvl = int(who.data.level) if who.get("data") != null and who.data != null else int(who.get("level"))
		cls = str(who.data.class_id) if who.get("data") != null and who.data != null else "warrior"
		kind = "boss" if who is Boss else ("legend" if who.get("record") is Dictionary and who.record.get("legend", false) else str(who.get("role")))
		mentor = kind in ["boss", "legend"] or who.has_meta("art_mentor")
	var npc: Dictionary = e.npc
	var who_ok: Array = npc.who
	var matches := cls in who_ok or kind in who_ok or (kind == "bandit" and "rogue" in who_ok and cls == "rogue")
	if kind == "necromancer" and "necromancer" in who_ok:
		matches = true
	if not matches:
		return "не подходит по классу"
	if lvl < int(npc.lvl):
		return "мал уровень"
	var p := int(e.pos)
	if p >= 7 and not mentor and not bool(e.phys):
		return "нужен наставник"      # physical arts are learnt by long practice
	if p == 10 and not kind in ["boss", "legend"]:
		return "только боссы и живые легенды"
	return ""

## Order in which a rival of this kind tries to grow (see Rivals._train).
static func rival_path(r: Dictionary) -> Array:
	match str(r.get("kind", "")):
		"bandit":
			return ["lt_vortex_rush", "lt_decoy_double", "lt_wind_blades", "lt_thunder_lunge", "lt_false_silhouette", "lt_lightning_claws", "lt_legend_breath"]
		"guard", "ally":
			return ["lt_storm_palm", "lt_air_palm", "lt_storm_carapace", "lt_guardian_double", "lt_binding_seal", "lt_ancient_spirit_shield", "lt_legend_breath"]
		"knight", "order":
			return ["lt_air_palm", "lt_storm_carapace", "lt_ghost_hand", "lt_titan_fist", "lt_legend_breath", "lt_astral_knight_blade"]
		"mage":
			return ["lt_spiral_core", "lt_twin_core", "lt_lightning_spear", "lt_phase_step", "lt_great_core", "lt_branching_arc", "lt_fire_dragon"]
		"necromancer":
			return ["lt_living_shadow", "lt_crimson_mend", "lt_soul_bond", "lt_bone_ward", "lt_binding_seal", "lt_forbidden_exchange", "lt_rune_chain"]
		"boss", "beast":
			return ["lt_titan_fist", "lt_great_core", "lt_storm_carapace", "lt_fire_dragon", "lt_sky_beast_wrath"]
	return ["lt_storm_palm", "lt_legend_breath"]

## Give a fresh NPC the arts it may plausibly know (few, never all): a
## seasoned guard knows a basic palm, a gifted rogue a dash, a necromancer
## seals, an experienced mage the spiral core, a rare archmage an avatar.
static func seed_npc(a, chance := 0.25) -> void:
	if a == null or a.get("data") == null or a.data == null or randf() > chance:
		return
	var known := 0
	for id in rival_path({"kind": _kind_of(a)}):
		if known >= 2:
			break
		if npc_block(a, id) == "" and not id in a.data.techniques:
			a.data.techniques.append(id)
			known += 1

static func _kind_of(a) -> String:
	if a is Boss:
		return "boss"
	var role := str(a.get("role"))
	if role in ["guard", "soldier"]:
		return "guard"
	if a.data != null and a.data.knows_school("necro"):
		return "necromancer"
	if a.data != null and str(a.data.class_id) == "mage":
		return "mage"
	if str(a.get("team")) == "bandit":
		return "bandit"
	return "knight"
