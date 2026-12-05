class_name DBWards
## ПЕРСОНАЖ → СПОСОБНОСТИ → МАГИЯ ЗАЩИТЫ → ПУЛЕВЫЕ БАРЬЕРЫ (Defence 3.0).
##
## A school of its own, open to any class and any era: five barrier stages
## (Ученик → Легендарный) and ten supporting skills. Entries are ordinary
## DBAbilities records (kind "ward", ids "bw_…"), so the panel, the HUD
## button, mana, cool-downs, saving and the NPC magic AI all work with them;
## the barrier itself lives in BulletBarrier (one per caster, a real state machine).
##
## Progress: «мастерство магии защиты» (CharData.ward = {lvl, xp, pts}) grows
## by practice (every absorbed hit, every cast), by training with a mage
## teacher and by treatises; a level gives a ward point. The higher stages
## also need knowledge (a teacher, a treatise, an ancient barrier, a trial,
## an artifact) — a novice cannot take «Небесный отражатель» at once.

const RANKS := ["Ученик", "Адепт", "Мастер", "Архимаг", "Легендарный"]
## damage classes the barriers know (§19)
const CLASSES := ["arrow", "ball", "bullet", "special", "energy", "plasma", "blade", "blunt", "explosion", "element", "magic"]
const CLASS_NAMES := {"arrow": "стрелы и болты", "ball": "старые пули", "bullet": "огнестрел", "special": "спецбоеприпасы",
	"energy": "энергоимпульсы", "plasma": "плазма", "blade": "удары клинком", "blunt": "дробящие удары", "explosion": "взрывы",
	"element": "огонь, лёд, молния", "magic": "проклятия и тёмная магия"}
## share of a hit the barrier can catch, by stage I…V (the rest bypasses it)
const COVER := {
	"arrow": [1.0, 1.0, 1.0, 1.0, 1.0],
	"ball": [1.0, 1.0, 1.0, 1.0, 1.0],
	"bullet": [1.0, 1.0, 1.0, 1.0, 1.0],
	"special": [0.7, 0.85, 1.0, 1.0, 1.0],
	"energy": [0.3, 0.5, 0.7, 0.85, 1.0],
	"plasma": [0.2, 0.4, 0.6, 0.75, 0.9],
	"blade": [0.2, 0.35, 0.5, 0.7, 0.8],
	"blunt": [0.15, 0.3, 0.45, 0.65, 0.75],
	"explosion": [0.3, 0.5, 0.6, 0.8, 0.9],
	"element": [0.0, 0.2, 0.35, 0.5, 0.6],
	"magic": [0.0, 0.0, 0.2, 0.35, 0.5],
}
## durability lost per absorbed point by class (special rounds chew a barrier)
const DRAIN := {"arrow": 0.9, "ball": 1.0, "bullet": 1.0, "special": 1.5, "energy": 1.2, "plasma": 1.5, "blade": 0.8, "blunt": 1.0,
	"explosion": 1.3, "element": 1.3, "magic": 1.4}
## after any barrier ends no barrier can be raised for this long (no chaining into immortality)
const GLOBAL_LOCK := 4.0

## Stages: mana (base 200 pool), duration, cool-down, preparation, durability
## (base + per ward level), absorbed share of what is caught, ricochet chance,
## mana upkeep per second, requirements.
const STAGES := [
	{"id": "bw_weak", "n": 1, "name": "Слабый магический щит", "mana": 15.0, "dur": 5.0, "cd": 14.0, "cast": 0.3,
		"hp": 45.0, "hp_lvl": 3.0, "absorb": 0.55, "absorb_lvl": 0.0, "absorb_cap": 0.55, "rico": 0.0, "upkeep": 0.0,
		"wlvl": 1, "pts": 1, "know": "", "layers": 1,
		"desc": "Полупрозрачная поверхность на 5 с: ловит пули, стрелы и часть ударов, но пропускает почти половину урона. Слабая прочность, без отражения."},
	{"id": "bw_dense", "n": 2, "name": "Уплотнённый барьер", "mana": 35.0, "dur": 8.0, "cd": 18.0, "cast": 0.4,
		"hp": 110.0, "hp_lvl": 6.0, "absorb": 0.72, "absorb_lvl": 0.006, "absorb_cap": 0.85, "rico": 0.0, "upkeep": 0.0,
		"wlvl": 4, "pts": 1, "know": "",
		"desc": "Плотная оболочка с рунами на 8 с: поглощает 70–85 % пойманного урона (растёт с мастерством), заметно прочнее, красиво рассыпается при разрушении."},
	{"id": "bw_mirror", "n": 3, "name": "Зеркальная завеса", "mana": 60.0, "dur": 10.0, "cd": 24.0, "cast": 0.5,
		"hp": 200.0, "hp_lvl": 9.0, "absorb": 0.9, "absorb_lvl": 0.0, "absorb_cap": 0.9, "rico": 0.35, "upkeep": 0.0,
		"wlvl": 8, "pts": 2, "know": "ward_mirror",
		"desc": "Многогранная завеса на 10 с: поглощает 90 %, часть пуль рикошетит в пространство — теряя энергию и без наведения во врага."},
	{"id": "bw_astral", "n": 4, "name": "Астральная броня", "mana": 100.0, "dur": 12.0, "cd": 35.0, "cast": 0.6,
		"hp": 380.0, "hp_lvl": 12.0, "absorb": 1.0, "absorb_lvl": 0.0, "absorb_cap": 1.0, "rico": 0.15, "upkeep": 2.0,
		"wlvl": 14, "pts": 2, "know": "ward_astral",
		"desc": "Оболочка по контуру тела на 12 с: пока у неё есть прочность, обычные пули и стрелы не отнимают здоровья. Держится на мане (2 в секунду)."},
	{"id": "bw_celestial", "n": 5, "name": "Небесный отражатель", "mana": 160.0, "dur": 15.0, "cd": 60.0, "cast": 0.8,
		"hp": 260.0, "hp_lvl": 8.0, "absorb": 1.0, "absorb_lvl": 0.0, "absorb_cap": 1.0, "rico": 0.45, "upkeep": 4.0,
		"wlvl": 20, "pts": 3, "know": "ward_celestial", "layers": 3,
		"desc": "Три слоя с вращающимися знаками на 15 с: полностью поглощают обычные пули, отражают часть, держат и энергетические атаки; при пробитии слоя — реактивная волна. Не спасает от антимагии, ударов титанов и катаклизмов."},
]

## Ten supporting skills (§10). Effects are read by BulletBarrier.
const PASSIVES := [
	{"id": "bw_p_runic", "name": "Рунная устойчивость", "wlvl": 3, "pts": 1, "req": "bw_weak", "desc": "Прочность барьеров +20 %."},
	{"id": "bw_p_focus", "name": "Магическая концентрация", "wlvl": 4, "pts": 1, "req": "bw_weak", "desc": "Подготовка барьера на 35 % быстрее."},
	{"id": "bw_p_economy", "name": "Экономия энергии", "wlvl": 5, "pts": 1, "req": "bw_weak", "desc": "Барьеры стоят на 15 % меньше маны (вместе с другими скидками — не дешевле 60 %)."},
	{"id": "bw_p_stable", "name": "Стабильный купол", "wlvl": 6, "pts": 1, "req": "bw_dense", "desc": "Слабые попадания (до 6 % прочности) снимают на 40 % меньше прочности."},
	{"id": "bw_p_reflect", "name": "Отражающий импульс", "wlvl": 9, "pts": 1, "req": "bw_mirror", "desc": "Шанс рикошета +15 % (без наведения)."},
	{"id": "bw_p_restore", "name": "Восстановление оболочки", "wlvl": 10, "pts": 2, "req": "bw_dense", "desc": "Один раз за барьер: при прочности ниже 35 % за 20 маны восстанавливает 25 % прочности."},
	{"id": "bw_p_energy", "name": "Энергетическая реакция", "wlvl": 11, "pts": 1, "req": "bw_dense", "desc": "Барьер ловит на 25 % больше энергоимпульсов и плазмы."},
	{"id": "bw_p_guardian", "name": "Сфера хранителя", "wlvl": 12, "pts": 2, "req": "bw_mirror", "desc": "Барьер прикрывает и союзника в 4 м (общая прочность)."},
	{"id": "bw_p_lastlayer", "name": "Последний слой", "wlvl": 15, "pts": 2, "req": "bw_mirror", "desc": "Один раз за барьер: остаток удара, разбившего его, тоже поглощается."},
	{"id": "bw_p_will", "name": "Воля архимага", "wlvl": 18, "pts": 2, "req": "bw_astral", "desc": "Перезарядка барьеров на 20 % короче, пауза между барьерами 3 с вместо 4. Ограничения остаются."},
]

## Where the knowledge for the higher stages comes from (shown in the book).
const KNOW_SOURCES := {
	"ward_mirror": "наставник-маг в городе, трактат «Зеркальная завеса» или практика (мастерство 12)",
	"ward_astral": "архимаг-наставник, древний барьер в подземелье или испытание магии защиты",
	"ward_celestial": "испытание легендарного уровня у древнего барьера и артефакт-фокус",
}

static var _all := {}

static func all() -> Dictionary:
	if _all.is_empty():
		for s in STAGES:
			var e: Dictionary = s.duplicate(true)
			e.kind = "ward"
			e.type = "active"
			e.tier = 0
			e.rank = RANKS[int(s.n) - 1]
			e.anim = "cast"
			e.stamina = 0.0
			e.fx = [{"c": "barrier", "stage": int(s.n)}]
			e.vis = {"col": Color(0.6, 0.85, 1.0), "shape": "ward"}
			e.sfx = ""
			e.ai = {"use": "ward"}
			_all[e.id] = e
		for p in PASSIVES:
			var e2: Dictionary = p.duplicate(true)
			e2.kind = "ward"
			e2.type = "passive"
			e2.tier = 0
			e2.fx = []
			e2.mana = 0.0
			e2.cd = 0.0
			_all[e2.id] = e2
	return _all

static func get_w(id: String) -> Dictionary:
	return all().get(id, {})

static func has(id: String) -> bool:
	return all().has(id)

static func stage(n: int) -> Dictionary:
	return get_w(str(STAGES[clampi(n, 1, 5) - 1].id))

static func stage_ids() -> Array:
	return STAGES.map(func(s): return str(s.id))

static func passive_ids() -> Array:
	return PASSIVES.map(func(p): return str(p.id))

# ------------------------------------------------------------------ mastery
static func ward_of(d: CharData) -> Dictionary:
	if d.ward.is_empty():
		d.ward = {"lvl": 0, "xp": 0, "pts": 0}
	return d.ward

static func level(d: CharData) -> int:
	return int(ward_of(d).get("lvl", 0)) if d != null else 0

## Open the school (mage class at creation, a teacher, a treatise).
static func open_school(d: CharData) -> bool:
	var w := ward_of(d)
	if int(w.lvl) >= 1:
		return false
	w.lvl = 1
	w.pts = int(w.get("pts", 0)) + 1
	return true

## Practice and study: experience of «мастерство магии защиты». Returns levels gained.
static func add_xp(d: CharData, amount: float) -> int:
	var w := ward_of(d)
	if int(w.lvl) < 1 or amount <= 0.0:
		return 0
	w.xp = int(w.xp) + int(ceilf(amount))
	var g := 0
	while int(w.xp) >= DBSkills.mastery_xp_needed(int(w.lvl)) and int(w.lvl) < 30:
		w.xp = int(w.xp) - DBSkills.mastery_xp_needed(int(w.lvl))
		w.lvl = int(w.lvl) + 1
		w.pts = int(w.get("pts", 0)) + 1
		g += 1
	if g > 0 and int(w.lvl) >= 12 and not d.knowledge.has("ward_mirror"):
		d.knowledge["ward_mirror"] = true        # long practice teaches the mirror on its own
	return g

## Why `id` cannot be learnt now ("" = it can).
static func block_learn(d: CharData, id: String) -> String:
	var e := get_w(id)
	if e.is_empty():
		return "нет такого умения"
	if id in d.wards:
		return "уже изучено"
	var w := ward_of(d)
	if int(w.lvl) < 1:
		return "школа «Магия защиты» не открыта: наставник-маг или трактат «Основы защитной магии»"
	if int(w.lvl) < int(e.wlvl):
		return "нужно мастерство магии защиты %d (сейчас %d)" % [int(e.wlvl), int(w.lvl)]
	if e.type == "active" and int(e.n) > 1:
		var prev: String = str(STAGES[int(e.n) - 2].id)
		if not prev in d.wards:
			return "сначала изучите «%s»" % get_w(prev).name
	if e.type == "passive" and str(e.get("req", "")) != "" and not str(e.req) in d.wards:
		return "нужно умение «%s»" % get_w(str(e.req)).name
	if str(e.get("know", "")) != "" and not d.knowledge.has(str(e.know)):
		return "нужно знание: %s" % KNOW_SOURCES.get(str(e.know), str(e.know))
	if int(e.n if e.type == "active" else 0) == 5 and d.magic_rank() < 5:
		return "нужен ранг мага «%s»" % DBAbilities.RANK_NAMES[5]
	if int(w.get("pts", 0)) < int(e.pts):
		return "нужно очков магии защиты: %d (есть %d)" % [int(e.pts), int(w.get("pts", 0))]
	return ""

static func learn(d: CharData, id: String) -> bool:
	if block_learn(d, id) != "":
		return false
	var e := get_w(id)
	var w := ward_of(d)
	w.pts = int(w.pts) - int(e.pts)
	d.wards.append(id)
	return true

## NPC mages: the stages their level / mastery / history allow (never above `max_stage`).
static func npc_learn(d: CharData, max_stage: int) -> void:
	var w := ward_of(d)
	w.lvl = maxi(int(w.lvl), [0, 1, 4, 8, 14, 20][clampi(max_stage, 0, 5)])
	for i in clampi(max_stage, 0, 5):
		var id: String = str(STAGES[i].id)
		if not id in d.wards:
			d.wards.append(id)
	if max_stage >= 3 and not "bw_p_runic" in d.wards:
		d.wards.append("bw_p_runic")

static func knows(d: CharData, id: String) -> bool:
	return d != null and id in d.wards

## The best barrier stage the character knows (0 = none).
static func best_stage(d: CharData) -> int:
	var b := 0
	if d == null:
		return 0
	for s in STAGES:
		if str(s.id) in d.wards:
			b = int(s.n)
	return b
