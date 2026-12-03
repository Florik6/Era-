class_name DBShinobi
## SHINOBI ARTS — a separate system of mastery (0.17.0), on top of the 200
## abilities and the 100 Legendary Arts. Ten disciplines; the techniques run
## through AbilityExec like any ability ("kind": "technique", "sys":
## "shinobi") and spend the real mana pool. The extra measure is the hero's
## ENERGY CONTROL in each discipline: it grows with use and training, makes
## the arts a little cheaper, faster and stronger — never free.
##
## Learning is a real path, not a button: level, class affinity (warriors —
## body arts, rogues — movement and illusions, mages — complex energy arts,
## archers — eyes and precision), control of the discipline, techniques
## already known in it, a mentor or a rare scroll for the higher arts, and
## TRAINING sessions that cost hours of game time and mana.
##
## Player-facing names are original ERA names. The «ref» field keeps the
## design reference of each technique for the team only; it is never shown
## in the game.

const GROUPS := [
	{"id": "spiral", "name": "Вихревая энергия", "school": "air", "dtype": "energy", "col": Color(0.35, 0.72, 1.0), "aff": ["mage"], "anim": "palm", "sfx": "art_spiral", "rune": "wind"},
	{"id": "storm", "name": "Грозовые искусства", "school": "lightning", "dtype": "lightning", "col": Color(0.55, 0.75, 1.0), "aff": ["rogue", "mage"], "anim": "rush", "sfx": "art_chirp", "rune": "storm"},
	{"id": "blackfire", "name": "Чёрное солнце", "school": "fire", "dtype": "fire", "col": Color(0.3, 0.06, 0.4), "aff": ["mage"], "anim": "seal", "sfx": "art_blackfire", "rune": "fire"},
	{"id": "spirit", "name": "Стражи-духи", "school": "light", "dtype": "energy", "col": Color(0.62, 0.35, 1.0), "aff": ["mage", "warrior"], "anim": "channel", "sfx": "art_avatar", "rune": "sun"},
	{"id": "eyes", "name": "Искусства взгляда", "school": "dark", "dtype": "dark", "col": Color(0.9, 0.15, 0.2), "aff": ["archer", "rogue"], "anim": "seal", "sfx": "art_mirror", "rune": "sigil"},
	{"id": "gravity", "name": "Тяготение и переходы", "school": "spacetime", "dtype": "time", "col": Color(0.65, 0.55, 1.0), "aff": ["rogue", "mage", "warrior"], "anim": "seal", "sfx": "art_seal", "rune": "clock"},
	{"id": "elements", "name": "Огонь, вода и ветер", "school": "fire", "dtype": "fire", "col": Color(1.0, 0.5, 0.2), "aff": ["mage", "archer"], "anim": "seal", "sfx": "fire_cast", "rune": "fire"},
]

const TIER := [2, 2, 2, 3, 3, 3, 4, 4, 4, 5]
const MANA := [16.0, 22.0, 30.0, 32.0, 38.0, 44.0, 52.0, 60.0, 72.0, 130.0]
const CD := [5.0, 7.0, 10.0, 10.0, 12.0, 14.0, 16.0, 18.0, 24.0, 100.0]
const LVL := [5, 7, 9, 11, 13, 15, 18, 21, 24, 30]
const CTRL_REQ := [0, 0, 1, 2, 3, 4, 5, 6, 7, 9]
const KNOWN_IN_GROUP := [0, 1, 1, 2, 2, 3, 3, 4, 5, 6]
const TRAIN := [1, 1, 2, 2, 3, 3, 4, 4, 5, 6]        # training sessions to master a technique
## Energy control levels 0…10 by experience in the discipline.
const CTRL_XP := [0, 40, 100, 180, 280, 400, 550, 720, 920, 1150, 1400]
const TRAIN_HOURS := 2.0
const TRAIN_MANA := 0.3

static var _all := {}
static var _order: Array = []

# ===================================================================== data
static func S(L: Array, n: int, slug: String, ref: String, nm: String, desc: String, o: Dictionary) -> void:
	var gi := (n - 1) / 10
	var p := (n - 1) % 10
	var g: Dictionary = GROUPS[gi]
	var d := {"id": "sh_" + slug, "kind": "technique", "sys": "shinobi", "type": "active", "group": gi, "n": n, "pos": p + 1,
		"name": nm, "ref": ref, "desc": desc, "school": g.school, "dtype": g.dtype, "tier": TIER[p], "mana": MANA[p], "cd": CD[p],
		"cast": 0.35 if p < 9 else 1.8, "anim": g.anim, "sfx": g.sfx, "vis": {"col": g.col, "shape": "sh_" + slug, "rune": g.rune}, "fx": [],
		"hit": "", "after": "", "ai": {"use": "ranged", "rng": 12.0}, "npc": {"who": ["mage"], "lvl": LVL[p]}, "aff": g.aff, "phys": false,
		"save": "Освоение и контроль энергии хранятся в персонаже между эпохами; действующие эффекты в сохранение не попадают."}
	for k in o:
		if k == "vis":
			for kk in o.vis:
				d.vis[kk] = o.vis[kk]
		else:
			d[k] = o[k]
	d["req"] = {"lvl": int(d.get("lvl", LVL[p])), "ctrl": int(d.get("ctrl", CTRL_REQ[p])), "group_known": KNOWN_IN_GROUP[p],
		"train": int(d.get("train", TRAIN[p])), "know": p >= 7, "needs": d.get("needs", "")}
	L.append(d)

static func all() -> Dictionary:
	if _all.is_empty():
		var L: Array = []
		_spiral(L)
		_storm(L)
		_blackfire(L)
		_spirit(L)
		_eyes(L)
		_gravity(L)
		_elements(L)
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

static func name_of(id: String) -> String:
	return str(get_t(id).get("name", id))

# ------------------------------------------------------------------ I · 1–10
static func _spiral(L: Array) -> void:
	S(L, 1, "vortex_core", "Rasengan", "Вихревое ядро", "В ладони закручивается сфера энергии в несколько слоёв, оплетённая голубыми нитями; рывок и направленный удар в упор с ударной волной.",
		{"cast": 0.6, "hit": "5 сверлящих касаний, отбрасывание, ударная волна 3 м", "fx": [{"c": "a_spiral", "mode": "great", "size": 0.36, "hits": 5, "reach": 6.0, "mult": 1.0, "knock": 9.0, "wave": 3.0, "threads": true}],
		"dmg": 36.0, "ai": {"use": "melee", "rng": 6.0}, "npc": {"who": ["mage", "rogue", "boss", "legend"], "lvl": 5}})
	S(L, 2, "great_vortex_core", "Oodama Rasengan", "Великое вихревое ядро", "Увеличенная сфера: дольше подготовка, больше маны — мощное свечение и спиральная ударная волна.",
		{"cast": 1.2, "mana": 34.0, "hit": "6 касаний, волна 5 м сбивает с ног", "after": "трещины в земле", "fx": [{"c": "a_spiral", "mode": "great", "size": 0.85, "hits": 6, "reach": 6.5, "mult": 1.5, "knock": 13.0, "wave": 5.0, "threads": true}],
		"dmg": 46.0, "ai": {"use": "burst", "rng": 6.5}, "npc": {"who": ["mage", "boss", "legend"], "lvl": 7}})
	S(L, 3, "gale_disc", "Rasenshuriken", "Кружащий диск ветра", "Вращающийся энергетический диск с четырьмя лопастями летит к цели; при попадании раскрывается в область множества мелких режущих ударов.",
		{"cast": 0.9, "anim": "throw", "hit": "область 3 м: 12 режущих ударов за 3 с", "after": "задетые разрезы кровоточат", "fx": [{"c": "s_disc", "spd": 16.0, "rng": 20.0, "r": 3.0, "ticks": 12, "dur": 3.0, "mult": 1.6}],
		"dmg": 44.0, "ai": {"use": "aoe", "rng": 18.0}, "npc": {"who": ["mage", "boss", "legend"], "lvl": 9}})
	S(L, 4, "spiral_twin", "", "Спиральный двойник", "Короткоживущий энергетический силуэт срывается к ближайшему врагу и повторяет подготовленный удар вихревого ядра.",
		{"cast": 0.5, "hit": "удар ядром от силуэта", "fx": [{"c": "s_spiral_double", "rng": 10.0, "mult": 0.8}], "dmg": 32.0, "ai": {"use": "melee", "rng": 9.0}, "npc": {"who": ["mage", "rogue", "boss"], "lvl": 11}})
	S(L, 5, "spiral_screen", "", "Спиральный заслон", "Вокруг корпуса 8 с вращается энергетический слой: снаряды теряют 60% урона, удары вплотную — 25%.",
		{"cast": 0.3, "anim": "channel", "hit": "—", "after": "заслон не держит магию по площади", "fx": [{"c": "s_layer", "kind": "spiral", "dur": 8.0, "proj": 0.6, "melee": 0.25}], "dmg": 0.0,
		"ai": {"use": "defend", "rng": 12.0}, "npc": {"who": ["mage", "warrior", "boss"], "lvl": 13}})
	S(L, 6, "double_spiral", "", "Двойная спираль", "Две малые сферы в обеих руках: два касания подряд, второе оглушает.",
		{"cast": 0.5, "hit": "два касания, оглушение 0,6 с", "fx": [{"c": "a_spiral", "mode": "twin", "size": 0.26, "hits": 3, "reach": 5.5, "mult": 0.75, "knock": 6.0, "threads": true}], "dmg": 34.0,
		"ai": {"use": "melee", "rng": 5.5}, "npc": {"who": ["mage", "rogue", "boss"], "lvl": 15}})
	S(L, 7, "vortex_throw", "", "Вихревой бросок", "Сфера летит по короткой дуге (до 10 м) и взрывается при попадании, затягивая врагов.",
		{"cast": 0.4, "anim": "throw", "hit": "затягивание и взрыв 3 м", "fx": [{"c": "a_orbs", "mode": "throw", "n": 1, "spd": 14.0, "rng": 10.0, "mult": 1.2, "pull": 3.0, "r": 3.0}], "dmg": 40.0,
		"ai": {"use": "ranged", "rng": 10.0}, "npc": {"who": ["mage", "rogue", "boss"], "lvl": 18}})
	S(L, 8, "stone_vortex_core", "", "Каменное ядро", "Вихревое ядро в кольце каменных осколков: удар в упор и веер осколков вокруг.",
		{"cast": 0.7, "school": "earth", "dtype": "earth", "vis": {"col": Color(0.7, 0.55, 0.38)}, "hit": "сверление + 8 осколков, сбивание с ног", "fx": [{"c": "a_spiral", "mode": "palm", "size": 0.38, "hits": 4, "reach": 6.0, "mult": 1.1, "knock": 8.0, "stone": true}, {"c": "s_shards", "n": 8, "t": 0.45, "mult": 0.35}],
		"dmg": 44.0, "ai": {"use": "melee", "rng": 6.0}, "npc": {"who": ["mage", "warrior", "boss"], "lvl": 21}})
	S(L, 9, "spiral_seal", "", "Печать спирали", "Малое ядро оставляет на цели метку на 6 с: следующая вихревая техника по ней сильнее на 50%.",
		{"cast": 0.25, "hit": "метка спирали", "fx": [{"c": "a_spiral", "mode": "palm", "size": 0.2, "hits": 2, "reach": 5.0, "mult": 0.5, "knock": 3.0, "mark": true}], "dmg": 24.0,
		"ai": {"use": "open", "rng": 5.0}, "npc": {"who": ["mage", "boss"], "lvl": 24}})
	S(L, 10, "galactic_spiral", "", "Галактическая спираль", "Высшая техника. Над целью раскручивается многослойная «галактика» — кольца, нити, ядро; она стягивает врагов и обрушивается мощным локальным ударом.",
		{"cast": 2.2, "mana": 150.0, "cd": 120.0, "anim": "channel", "hit": "притяжение 3 с, удар 8 м с подбросом", "after": "истощение; на месте удара — воронка", "fx": [{"c": "s_galaxy", "r": 8.0, "rng": 14.0, "mult": 2.8}],
		"dmg": 74.0, "ai": {"use": "cataclysm", "rng": 14.0}, "npc": {"who": ["boss", "legend"], "lvl": 30}})

# ------------------------------------------------------------------ II · 11–20
static func _storm(L: Array) -> void:
	S(L, 11, "singing_palm", "Chidori", "Поющая ладонь грома", "Энергия молнии с птичьим треском собирается в ладони — затем настоящий стремительный рывок и пробивающий удар.",
		{"cast": 0.7, "phys": false, "hit": "пробивающий удар, оглушение 1 с", "after": "рука немеет — короткая перезарядка не сбрасывается", "fx": [{"c": "a_dash_hit", "dist": 10.0, "style": "charge", "r": 2.0, "mult": 1.8, "knock": 5.0, "stun": 1.0, "trail": "lightning", "chirp": true}],
		"dmg": 46.0, "ai": {"use": "gap", "rng": 11.0}, "npc": {"who": ["rogue", "mage", "boss", "legend"], "lvl": 5}})
	S(L, 12, "storm_spill", "Chidori Nagashi", "Грозовой разлив", "Электричество разливается по телу и бьёт всех вокруг на 3,5 м.",
		{"cast": 0.2, "anim": "channel", "hit": "оглушение 0,8 с всех рядом", "fx": [{"c": "s_discharge", "r": 3.5, "mult": 0.9, "stun": 0.8}], "dmg": 30.0, "ai": {"use": "defend", "rng": 3.5},
		"npc": {"who": ["rogue", "mage", "warrior", "boss"], "lvl": 7}})
	S(L, 13, "storm_spear", "Chidori Spear", "Копьё грозовой ладони", "Из руки вытягивается узкое электрическое копьё на 9 м и пронзает всех на линии.",
		{"cast": 0.3, "anim": "palm", "hit": "пронзание линии 9 м", "fx": [{"c": "beam", "rng": 9.0, "w": 0.6}], "dmg": 36.0, "ai": {"use": "line", "rng": 9.0}, "npc": {"who": ["rogue", "mage", "boss"], "lvl": 9}})
	S(L, 14, "storm_needles", "Chidori Senbon", "Грозовые иглы", "Семь тонких электрических игл веером; каждая жалит и слегка оглушает.",
		{"cast": 0.25, "anim": "throw", "hit": "до 7 попаданий", "fx": [{"c": "a_orbs", "mode": "needles", "n": 7, "spread": 30.0, "spd": 30.0, "rng": 16.0, "mult": 0.3, "status": {"stun": 0.15}}], "dmg": 30.0,
		"ai": {"use": "ranged", "rng": 15.0}, "npc": {"who": ["rogue", "archer", "mage", "boss"], "lvl": 11}})
	S(L, 15, "lightning_cleaver", "Raikiri", "Рассекающий молнию", "Долгая собранная подготовка с особой стойкой — и один точечный удар страшной силы по одной цели.",
		{"cast": 1.2, "anim": "rush", "hit": "огромный урон по одной цели, оглушение 1,5 с", "after": "после удара — 1,5 с уязвимости", "fx": [{"c": "s_point_strike", "dist": 5.0, "mult": 3.0, "stun": 1.5}], "dmg": 50.0,
		"ai": {"use": "burst", "rng": 6.0}, "npc": {"who": ["rogue", "mage", "boss", "legend"], "lvl": 13}})
	S(L, 16, "thunder_beast", "Kirin", "Небесный зверь-гром", "Высокоуровневая техника. Нужна гроза (дождь/шторм) или «грозовой заряд» от другой молниевой техники за последние 30 с. Цель отмечается заранее — и с неба падает зверь из молнии.",
		{"cast": 1.0, "mana": 70.0, "cd": 40.0, "hit": "огромный урон 5 м", "after": "игрок видит предупреждение 2,5 с", "needs": "storm", "fx": [{"c": "s_kirin", "rng": 22.0, "r": 5.0, "warn": 2.5, "mult": 3.2}],
		"dmg": 60.0, "ai": {"use": "burst", "rng": 20.0}, "npc": {"who": ["mage", "boss", "legend"], "lvl": 15}})
	S(L, 17, "plasma_step", "", "Плазменный шаг", "Короткий физический рывок с электрическими следами; задетые получают плазменный ожог.",
		{"cast": 0.1, "phys": true, "anim": "rush", "hit": "плазменный ожог", "fx": [{"c": "a_dash_hit", "dist": 7.0, "style": "side", "r": 1.8, "mult": 0.9, "knock": 3.0, "trail": "lightning", "status": {"burn": 6.0}}], "dmg": 28.0,
		"ai": {"use": "gap", "rng": 8.0}, "npc": {"who": ["rogue", "warrior", "bandit", "boss"], "lvl": 18}})
	S(L, 18, "storm_wall", "", "Грозовая стена", "Перед персонажем на 6 с встаёт стена молний: пересекающих бьёт током, снаряды сгорают.",
		{"cast": 0.4, "hit": "оглушение при пересечении", "fx": [{"c": "a_wall", "len": 7.0, "dur": 6.0, "dist": 3.0, "mult": 0.4, "kind": "storm"}], "dmg": 26.0, "ai": {"use": "wall", "rng": 14.0},
		"npc": {"who": ["mage", "boss"], "lvl": 21}})
	S(L, 19, "storm_cage", "", "Грозовая клетка", "Вокруг подходящей цели смыкается кольцо разрядов на 4 с: внутри — импульсы, выход сквозь кольцо бьёт током.",
		{"cast": 0.5, "hit": "импульсы с оглушением 0,4 с", "fx": [{"c": "s_storm_cage", "rng": 12.0, "r": 2.5, "dur": 4.0, "mult": 0.25}], "dmg": 20.0, "ai": {"use": "open", "rng": 11.0},
		"npc": {"who": ["mage", "boss", "legend"], "lvl": 24}})
	S(L, 20, "heaven_storm", "", "Небесный шторм", "Высшая техника. На земле загораются пять зон — предупреждение 1,5 с — и молнии бьют в них одна за другой.",
		{"cast": 1.8, "mana": 135.0, "cd": 110.0, "anim": "channel", "hit": "5 ударов молнии по зонам, оглушение", "after": "истощение", "fx": [{"c": "s_zones_strike", "n": 5, "r": 3.0, "rng": 16.0, "warn": 1.5, "interval": 0.35, "mult": 1.6}],
		"dmg": 60.0, "ai": {"use": "cataclysm", "rng": 15.0}, "npc": {"who": ["boss", "legend"], "lvl": 30}})

# ------------------------------------------------------------------ III · 21–30
static func _blackfire(L: Array) -> void:
	S(L, 21, "black_sun_gaze", "Amaterasu", "Пламя чёрного солнца", "На выбранной цели вспыхивает необычное чёрное пламя: периодический урон 7 с. Его гасят вода, лёд, очищение и защитные барьеры.",
		{"cast": 0.4, "hit": "чёрное пламя 7 с", "after": "вода/лёд/очищение снимают пламя", "fx": [{"c": "a_gaze_fire", "rng": 18.0, "dur": 7.0, "dps": 0.4}], "dmg": 26.0, "ai": {"use": "open", "rng": 17.0},
		"npc": {"who": ["mage", "boss", "legend"], "lvl": 5}})
	S(L, 22, "flame_shaping", "Kagutsuchi", "Покорение чёрного пламени", "Подчиняет уже горящее чёрное пламя рядом: оно стягивается в шипы и бьёт врагов. Без чёрного пламени поблизости не работает.",
		{"cast": 0.3, "hit": "шипы из существующего пламени", "needs": "black_fire", "fx": [{"c": "s_shape_flame", "r": 10.0, "mult": 1.2}], "dmg": 30.0, "ai": {"use": "aoe", "rng": 10.0},
		"npc": {"who": ["mage", "boss", "legend"], "lvl": 7}})
	S(L, 23, "black_flame_blade", "", "Клинок чёрного пламени", "На 12 с в руке возникает клинок из тёмного пламени: удары добавляют урон огнём и чёрное пламя.",
		{"cast": 0.3, "anim": "cast", "hit": "+40% урона огнём, чёрное пламя 2 с", "fx": [{"c": "a_imbue", "dtype": "fire", "add": 0.4, "dur": 12.0, "status": "black_fire"}, {"c": "s_flame_blade", "dur": 12.0}], "dmg": 0.0,
		"ai": {"use": "buff", "rng": 4.0}, "npc": {"who": ["warrior", "rogue", "mage", "boss"], "lvl": 9}})
	S(L, 24, "black_sun_arrow", "", "Стрела чёрного солнца", "Направленный тёмно-огненный снаряд; поражённого охватывает горение.",
		{"cast": 0.3, "anim": "throw", "hit": "горение 4 с", "fx": [{"c": "a_orbs", "mode": "arrow", "n": 1, "spd": 30.0, "rng": 24.0, "mult": 1.1, "status": {"burn": 8.0}}], "dmg": 34.0,
		"ai": {"use": "ranged", "rng": 22.0}, "npc": {"who": ["archer", "mage", "boss"], "lvl": 11}})
	S(L, 25, "abyss_flame_armor", "", "Доспех пламени бездны", "10 с тело окутывает слой чёрного пламени: −15% получаемого урона, ударившего вплотную охватывает пламя.",
		{"cast": 0.3, "anim": "channel", "hit": "—", "fx": [{"c": "s_layer", "kind": "blackfire", "dur": 10.0, "proj": 0.15, "melee": 0.15, "thorns": true}], "dmg": 0.0, "ai": {"use": "defend", "rng": 5.0},
		"npc": {"who": ["mage", "warrior", "boss"], "lvl": 13}})
	S(L, 26, "dark_fire_ring", "", "Кольцо тёмного огня", "Вокруг пользователя на 5 с поднимается кольцо огня: опасна полоса кольца, а не середина.",
		{"cast": 0.4, "hit": "горение в полосе кольца", "fx": [{"c": "s_fire_ring", "r": 4.0, "w": 1.2, "dur": 5.0, "mult": 0.35}], "dmg": 26.0, "ai": {"use": "defend", "rng": 4.5}, "npc": {"who": ["mage", "boss"], "lvl": 15}})
	S(L, 27, "eclipse_claws", "", "Когти затмения", "Серия из четырёх коротких разрезов; каждый оставляет на земле след чёрного пламени.",
		{"cast": 0.05, "anim": "slash", "phys": true, "hit": "4 разреза, следы пламени", "fx": [{"c": "a_claws", "n": 4, "r": 2.6, "mult": 0.55, "interval": 0.14, "black_marks": true}], "dmg": 32.0,
		"ai": {"use": "melee", "rng": 2.6}, "npc": {"who": ["rogue", "warrior", "boss"], "lvl": 18}})
	S(L, 28, "burning_cage", "", "Пылающая клетка", "Восемь огненных столбов смыкаются вокруг области: пересечение обжигает, внутри жарко.",
		{"cast": 0.6, "hit": "горение внутри и на выходе", "fx": [{"c": "s_flame_cage", "rng": 12.0, "r": 3.5, "n": 8, "dur": 6.0, "mult": 0.3}], "dmg": 28.0, "ai": {"use": "open", "rng": 11.0},
		"npc": {"who": ["mage", "boss", "legend"], "lvl": 21}})
	S(L, 29, "black_flame_throne", "", "Трон чёрного пламени", "Усиление мастера на 12 с: техники «Чёрного солнца» на 30% сильнее и на 20% дешевле.",
		{"cast": 0.6, "anim": "channel", "hit": "—", "after": "после — 8 с без усиления огня", "fx": [{"c": "buff", "to": "self", "status": "flame_throne", "dur": 12.0, "prm": {"group_pow": {"blackfire": 0.3}, "group_cost": {"blackfire": 0.2}}}, {"c": "s_throne_vis", "dur": 12.0}],
		"dmg": 0.0, "ai": {"use": "buff", "rng": 12.0}, "npc": {"who": ["mage", "boss", "legend"], "lvl": 24}})
	S(L, 30, "great_black_sun", "", "Великое чёрное солнце", "Высшая техника. Огромный магический круг, из которого поднимаются пять тёмных огненных вихрей и кружат по арене 8 с.",
		{"cast": 2.2, "mana": 145.0, "cd": 120.0, "anim": "channel", "hit": "вихри поджигают и затягивают", "after": "длительное восстановление, истощение", "fx": [{"c": "s_vortices", "r": 10.0, "rng": 14.0, "n": 5, "dur": 8.0, "mult": 0.5}],
		"dmg": 66.0, "ai": {"use": "cataclysm", "rng": 14.0}, "npc": {"who": ["boss", "legend"], "lvl": 30}})

# ------------------------------------------------------------------ IV · 31–40
static func _spirit(L: Array) -> void:
	S(L, 31, "spirit_ribs", "Susanoo (ribs)", "Рёбра стража-духа", "Частичная защитная конструкция: энергетические рёбра поглощают 55% урона (запас 150 + 6×уровень). Тянет ману.",
		{"cast": 0.5, "mana": 46.0, "cd": 16.0, "hit": "—", "after": "−4 маны/с, 9 с", "fx": [{"c": "s_spirit", "stage": "ribs", "dur": 9.0, "pool": 150.0, "absorb": 0.55, "drain": 4.0}], "dmg": 0.0,
		"ai": {"use": "defend", "rng": 8.0}, "npc": {"who": ["mage", "warrior", "boss", "legend"], "lvl": 5}})
	S(L, 32, "spirit_skeleton", "Susanoo (skeletal)", "Каркас стража-духа", "Крупный полупрозрачный каркас защитника со своим скелетом и движениями: бьёт подошедших, поднимает руки, закрывая от снарядов.",
		{"cast": 0.9, "mana": 70.0, "cd": 26.0, "hit": "удары каркаса", "after": "−7 маны/с, 12 с; не помещается в тесных помещениях", "fx": [{"c": "s_spirit", "stage": "skeletal", "dur": 12.0, "pool": 320.0, "absorb": 0.55, "drain": 7.0, "strike": 0.8, "scale": 2.4}],
		"dmg": 36.0, "ai": {"use": "buff", "rng": 10.0}, "npc": {"who": ["mage", "warrior", "boss", "legend"], "lvl": 7}})
	S(L, 33, "spirit_armored", "Susanoo (armored)", "Латный страж-дух", "Каркас одевается в энергетические латы на костях: больше запас, защита от снарядов спереди.",
		{"cast": 1.2, "mana": 90.0, "cd": 36.0, "hit": "удары латного стража", "after": "−9 маны/с, 14 с", "needs": "", "fx": [{"c": "s_spirit", "stage": "armored", "dur": 14.0, "pool": 520.0, "absorb": 0.62, "drain": 9.0, "strike": 1.0, "scale": 2.8}],
		"dmg": 44.0, "ai": {"use": "buff", "rng": 12.0}, "npc": {"who": ["mage", "warrior", "boss", "legend"], "lvl": 9}})
	S(L, 34, "spirit_perfect", "Susanoo (perfect)", "Совершенный страж-дух", "Редчайшая высшая форма: огромный энергетический воплощённый страж с крыльями и короной. Нужно большое открытое пространство.",
		{"cast": 2.4, "mana": 210.0, "cd": 150.0, "anim": "channel", "hit": "удары исполина", "after": "−16 маны/с, 20 с; в помещении и среди домов не призывается", "fx": [{"c": "s_spirit", "stage": "perfect", "dur": 20.0, "pool": 1100.0, "absorb": 0.7, "drain": 16.0, "strike": 1.6, "scale": 4.2, "open": 9.0}],
		"dmg": 66.0, "ai": {"use": "cataclysm", "rng": 14.0}, "npc": {"who": ["boss", "legend"], "lvl": 11}})
	S(L, 35, "spirit_sword", "", "Меч стража-духа", "Крупный направленный удар энергетическим клинком. Только при активном страже-духе.",
		{"cast": 0.5, "needs": "spirit", "hit": "разрез 10 м дугой 150°", "fx": [{"c": "s_spirit_weapon", "kind": "sword", "r": 10.0, "ang": 150.0, "mult": 1.7}], "dmg": 50.0, "ai": {"use": "aoe", "rng": 9.0},
		"npc": {"who": ["mage", "warrior", "boss", "legend"], "lvl": 13}})
	S(L, 36, "spirit_bow", "", "Лук стража-духа", "Страж-дух натягивает огромный лук: три мощных выстрела по целям. Только при активном страже-духе.",
		{"cast": 0.7, "needs": "spirit", "hit": "3 энергетические стрелы", "fx": [{"c": "s_spirit_weapon", "kind": "bow", "n": 3, "rng": 28.0, "mult": 1.2}], "dmg": 46.0, "ai": {"use": "ranged", "rng": 26.0},
		"npc": {"who": ["mage", "archer", "boss", "legend"], "lvl": 15}})
	S(L, 37, "eight_face_mirror", "Yata Mirror", "Зеркало восьми граней", "Особая защита на 6 с: магический урон спереди слабее на 60%. Физический урон и удары со спины проходят — это не абсолютная защита.",
		{"cast": 0.3, "hit": "—", "fx": [{"c": "s_mirror_guard", "dur": 6.0, "cut": 0.6}], "dmg": 0.0, "ai": {"use": "defend", "rng": 16.0}, "npc": {"who": ["mage", "boss", "legend"], "lvl": 18}})
	S(L, 38, "sealing_sleep_blade", "Totsuka", "Клинок печати сна", "Редкий удар-печать: обычного противника запечатывает (оцепенение 3 с, безмолвие 6 с), босса — лишь безмолвие 1,5 с и урон. Никогда не побеждает мгновенно.",
		{"cast": 0.6, "hit": "печать", "fx": [{"c": "s_seal_blade", "rng": 8.0, "mult": 1.2}], "dmg": 40.0, "ai": {"use": "open", "rng": 8.0}, "npc": {"who": ["mage", "boss", "legend"], "lvl": 21}})
	S(L, 39, "thunder_lord_arrow", "Indra's Arrow", "Стрела громового владыки", "Исключительно сильный выстрел: только при латном или совершенном страже-духе и не меньше 60% маны.",
		{"cast": 1.8, "mana": 110.0, "cd": 90.0, "needs": "spirit_armored", "hit": "линия 32 м огромного урона", "fx": [{"c": "s_spirit_weapon", "kind": "indra", "rng": 32.0, "mult": 3.4}], "dmg": 70.0,
		"ai": {"use": "line", "rng": 30.0}, "npc": {"who": ["boss", "legend"], "lvl": 24}})
	S(L, 40, "giant_rift", "", "Разлом исполина", "Высшая техника. Страж-дух обрушивает тяжёлый удар на отмеченную область — масштабная ударная волна.",
		{"cast": 1.6, "mana": 130.0, "cd": 100.0, "needs": "spirit", "hit": "волна 9 м, оглушение, подброс", "after": "истощение", "fx": [{"c": "s_spirit_weapon", "kind": "rift", "r": 9.0, "rng": 12.0, "mult": 2.6}], "dmg": 64.0,
		"ai": {"use": "cataclysm", "rng": 12.0}, "npc": {"who": ["boss", "legend"], "lvl": 30}})

# ------------------------------------------------------------------ V · 41–50
static func _eyes(L: Array) -> void:
	S(L, 41, "mirror_memory_eye", "Sharingan", "Глаз зеркальной памяти", "Особое восприятие на 15 с: подготовка вражеских атак видна заранее. Тянет ману.",
		{"cast": 0.1, "mana": 14.0, "cd": 20.0, "hit": "—", "after": "−2 маны/с", "fx": [{"c": "s_eye", "state": "eye_mirror", "dur": 15.0, "drain": 2.0}], "dmg": 0.0, "ai": {"use": "buff", "rng": 12.0},
		"npc": {"who": ["rogue", "archer", "mage", "boss", "legend"], "lvl": 5}})
	S(L, 42, "shattered_mirror_eye", "Mangekyo Sharingan", "Глаз расколотого зеркала", "Редкое усиленное состояние на 12 с: открывает особые техники взгляда. Тянет много маны, после — 20 с усталости глаз.",
		{"cast": 0.3, "mana": 30.0, "cd": 45.0, "hit": "—", "after": "−5 маны/с; усталость глаз 20 с", "fx": [{"c": "s_eye", "state": "eye_shatter", "dur": 12.0, "drain": 5.0, "strain": 20.0}], "dmg": 0.0,
		"ai": {"use": "buff", "rng": 14.0}, "npc": {"who": ["rogue", "mage", "boss", "legend"], "lvl": 7}})
	S(L, 43, "white_eye", "Byakugan", "Белый глаз", "Расширенное восприятие на 20 с в радиусе 35 м (не на всю карту): враги, скрытые объекты и слабые места тех, кто ближе 12 м.",
		{"cast": 0.2, "mana": 18.0, "cd": 30.0, "hit": "—", "after": "−2 маны/с", "fx": [{"c": "s_eye", "state": "eye_white", "dur": 20.0, "drain": 2.0, "r": 35.0}], "dmg": 0.0, "ai": {"use": "buff", "rng": 30.0},
		"npc": {"who": ["archer", "rogue", "boss", "legend"], "lvl": 9}})
	S(L, 44, "inner_moon", "Tsukuyomi", "Внутренняя луна", "Сильная иллюзия при открытом «Глазе расколотого зеркала»: обычный противник застывает в кошмаре 3 с и затем в страхе; босс — лишь замедлен.",
		{"cast": 0.2, "needs": "eye_shatter", "hit": "кошмар 3 с + страх 3 с", "fx": [{"c": "s_inner_moon", "rng": 12.0, "dur": 3.0}], "dmg": 10.0, "ai": {"use": "open", "rng": 11.0},
		"npc": {"who": ["rogue", "mage", "boss", "legend"], "lvl": 11}})
	S(L, 45, "thread_of_will", "Kotoamatsukami", "Нить воли", "Крайне редкое влияние на решение одного NPC: враждебный обычный человек прекращает бой и уходит; затаивший обиду соперник объявляет перемирие. Не действует на боссов, легенд и сюжетных персонажей; раз в игровые сутки.",
		{"cast": 1.0, "mana": 60.0, "cd": 60.0, "hit": "смена решения NPC", "after": "раз в сутки; личность не переписывается", "fx": [{"c": "s_will_thread", "rng": 10.0}], "dmg": 0.0, "ai": {"use": "never"},
		"npc": {"who": ["legend"], "lvl": 13}})
	S(L, 46, "near_fold", "Kamui (near)", "Складка пространства", "Настоящая пространственная способность при открытом «расколотом» глазе: на 1,2 с тело уходит в складку (неуязвимо) и проявляется в 4 м по направлению.",
		{"cast": 0.05, "needs": "eye_shatter", "mana": 34.0, "cd": 10.0, "hit": "—", "fx": [{"c": "s_fold_near", "dur": 1.2, "dist": 4.0}], "dmg": 0.0, "ai": {"use": "escape", "rng": 5.0},
		"npc": {"who": ["rogue", "mage", "boss", "legend"], "lvl": 13}})
	S(L, 47, "far_fold", "Kamui (far)", "Дальняя складка", "На допустимой дистанции (до 15 м) возникает кратковременная пространственная воронка: затягивает и скручивает 2,5 с. Нужен «расколотый» глаз.",
		{"cast": 0.6, "needs": "eye_shatter", "hit": "затягивание и урон", "fx": [{"c": "s_fold_far", "rng": 15.0, "r": 2.6, "dur": 2.5, "mult": 0.3}], "dmg": 36.0, "ai": {"use": "aoe", "rng": 14.0},
		"npc": {"who": ["rogue", "mage", "boss", "legend"], "lvl": 15}})
	S(L, 48, "fate_undo", "Izanagi", "Отмена рока", "Редкая техника: 8 с один смертельный удар не убивает — здоровье возвращается к 50%, тело — на место применения. Тратит «свет глаза» (1 в игровые сутки). Мировую историю не отменяет.",
		{"cast": 0.2, "mana": 40.0, "cd": 120.0, "hit": "—", "needs": "eye_light", "fx": [{"c": "s_fate_undo", "dur": 8.0}], "dmg": 0.0, "ai": {"use": "never"}, "npc": {"who": ["legend"], "lvl": 18}})
	S(L, 49, "illusion_loop", "Izanami", "Петля иллюзии", "Цель застревает в петле 6 с, повторяя одно и то же (обездвижена, безмолвна). Выход предусмотрен: удар с другой стороны, чем первый, или — для героя — два уклонения подряд.",
		{"cast": 0.4, "needs": "eye_shatter", "hit": "петля до 6 с", "fx": [{"c": "s_loop", "rng": 12.0, "dur": 6.0}], "dmg": 0.0, "ai": {"use": "open", "rng": 11.0}, "npc": {"who": ["mage", "boss", "legend"], "lvl": 21}})
	S(L, 50, "ring_path_eye", "Rinnegan", "Глаз кольцевых путей", "Высшая способность восприятия на 15 с: техники тяготения дешевле на 40% и быстрее восстанавливаются, открывает «Ядро притяжения» и «Печать невесомости». Только для редких мастеров.",
		{"cast": 1.0, "mana": 60.0, "cd": 120.0, "hit": "—", "after": "−6 маны/с", "fx": [{"c": "s_eye", "state": "eye_ring", "dur": 15.0, "drain": 6.0, "r": 30.0}], "dmg": 0.0, "ai": {"use": "buff", "rng": 16.0},
		"npc": {"who": ["boss", "legend"], "lvl": 30}})

# ------------------------------------------------------------------ VI · 51–60
static func _gravity(L: Array) -> void:
	S(L, 51, "heaven_repulsion", "Shinra Tensei", "Отталкивание небес", "Направленная сила отталкивания во все стороны на 8 м: враги и снаряды отлетают.",
		{"cast": 0.3, "anim": "channel", "hit": "отбрасывание 10 м", "fx": [{"c": "s_repulse", "r": 8.0, "knock": 18.0, "mult": 0.8}], "dmg": 30.0, "ai": {"use": "defend", "rng": 6.0},
		"npc": {"who": ["mage", "warrior", "boss", "legend"], "lvl": 5}})
	S(L, 52, "thousand_pull", "Bansho Ten'in", "Притяжение тысячи", "Притягивает подходящую цель к пользователю — она физически проходит путь (стены и тела останавливают).",
		{"cast": 0.3, "hit": "притягивание на 1 м от пользователя", "fx": [{"c": "s_pull", "rng": 14.0}], "dmg": 10.0, "ai": {"use": "open", "rng": 13.0}, "npc": {"who": ["mage", "warrior", "boss", "legend"], "lvl": 7}})
	S(L, 53, "gravity_core", "Chibaku Tensei", "Ядро притяжения", "Высшая техника под открытым небом: над полем зажигается ядро тяготения, собирает камни и врагов в ком на 4 с, затем обрушивает обломки. Требует «Глаза кольцевых путей».",
		{"cast": 2.0, "mana": 140.0, "cd": 120.0, "needs": "eye_ring", "anim": "channel", "hit": "подъём и удержание 4 с, обломки", "after": "истощение", "fx": [{"c": "s_gravity_core", "rng": 14.0, "r": 7.0, "dur": 4.0, "mult": 1.6, "open": 10.0}],
		"dmg": 60.0, "ai": {"use": "cataclysm", "rng": 14.0}, "npc": {"who": ["boss", "legend"], "lvl": 9}})
	S(L, 54, "flash_mark", "Hiraishin", "Мгновенный переход к метке", "Настоящая телепортация к своей метке (до 70 м). Первое применение без метки только ставит метку — без неё перенестись нельзя.",
		{"cast": 0.05, "mana": 24.0, "cd": 6.0, "hit": "—", "after": "метка пропадает при смене мира или эпохи", "fx": [{"c": "s_flash_mark", "max": 70.0}], "dmg": 0.0, "ai": {"use": "never"},
		"npc": {"who": ["rogue", "mage", "boss", "legend"], "lvl": 11}})
	S(L, 55, "body_flicker", "Shunshin", "Мерцание тела", "Исключительно быстрый физический рывок на 12 м с остаточными силуэтами. Это не телепорт: тело проходит весь путь.",
		{"cast": 0.05, "phys": true, "mana": 12.0, "cd": 4.0, "stamina": 18.0, "anim": "rush", "hit": "—", "fx": [{"c": "s_flicker", "dist": 12.0}], "dmg": 0.0, "ai": {"use": "gap", "rng": 12.0},
		"npc": {"who": ["rogue", "warrior", "archer", "bandit", "guard", "boss", "legend"], "lvl": 5}})
	S(L, 56, "substitution", "Kawarimi", "Подмена", "Готовит подмену на 30 с: следующий сильный удар (от 12% здоровья) приходится в подставленное бревно, а персонаж уже в 3 м сбоку.",
		{"cast": 0.4, "mana": 20.0, "cd": 24.0, "hit": "—", "after": "одна подмена за применение", "fx": [{"c": "s_substitute", "dur": 30.0}], "dmg": 0.0, "ai": {"use": "defend", "rng": 10.0},
		"npc": {"who": ["rogue", "warrior", "bandit", "boss", "legend"], "lvl": 13}})
	S(L, 57, "pact_summoning", "Kuchiyose", "Призыв по договору", "Вызывает освоенное существо-помощника ERA — Пепельную рысь — на 30 с.",
		{"cast": 0.8, "anim": "summon", "hit": "рысь сражается рядом", "fx": [{"c": "summon", "id": "ash_lynx", "n": 1, "life": 30.0, "limit": 1, "at": "front"}], "dmg": 0.0, "ai": {"use": "summon", "rng": 16.0},
		"npc": {"who": ["archer", "rogue", "mage", "boss"], "lvl": 15}})
	S(L, 58, "ancient_guardian", "", "Призыв древнего стража", "Из печати встаёт временный каменный страж с рунами: отвлекает врагов и бьёт тяжело (25 с).",
		{"cast": 1.2, "anim": "summon", "hit": "страж притягивает внимание врагов", "fx": [{"c": "s_guardian", "life": 25.0}], "dmg": 0.0, "ai": {"use": "summon", "rng": 16.0},
		"npc": {"who": ["mage", "boss", "legend"], "lvl": 18}})
	S(L, 59, "space_chain", "", "Пространственная цепь", "Энергетическая связь с целью на 6 с: дальше 6 м от якоря она уйти не может — цепь тянет обратно.",
		{"cast": 0.4, "hit": "привязь 6 м", "fx": [{"c": "s_tether", "rng": 12.0, "len": 6.0, "dur": 6.0}], "dmg": 12.0, "ai": {"use": "open", "rng": 11.0}, "npc": {"who": ["mage", "rogue", "boss", "legend"], "lvl": 21}})
	S(L, 60, "zero_gravity_seal", "", "Печать невесомости", "Высшая техника: в области 7 м враги на 3 с теряют вес и беспомощно повисают, снаряды в ней замедляются. Требует «Глаза кольцевых путей».",
		{"cast": 1.6, "mana": 130.0, "cd": 110.0, "needs": "eye_ring", "anim": "channel", "hit": "невесомость 3 с", "after": "истощение", "fx": [{"c": "s_zero_g", "at": "aim", "rng": 12.0, "r": 7.0, "dur": 3.0}], "dmg": 20.0,
		"ai": {"use": "cataclysm", "rng": 12.0}, "npc": {"who": ["boss", "legend"], "lvl": 30}})

# ------------------------------------------------------------------ VII · 61–70
static func _elements(L: Array) -> void:
	S(L, 61, "great_fireball", "Goukakyuu", "Великий огненный шар", "С выраженной подготовкой (вдох, печать) выдыхается крупный огненный шар — взрыв 4 м.",
		{"cast": 0.8, "hit": "взрыв 4 м, поджог", "fx": [{"c": "a_orbs", "mode": "fireball", "n": 1, "spd": 15.0, "rng": 20.0, "mult": 1.4, "r": 4.0}], "dmg": 40.0, "ai": {"use": "aoe", "rng": 18.0},
		"npc": {"who": ["mage", "boss", "legend"], "lvl": 5}})
	S(L, 62, "phoenix_flames", "Housenka", "Пламя феникса", "Серия из пяти небольших огненных снарядов по изогнутым траекториям.",
		{"cast": 0.4, "anim": "throw", "hit": "до 5 поджогов", "fx": [{"c": "a_orbs", "mode": "fireflies", "n": 5, "spread": 60.0, "spd": 18.0, "rng": 18.0, "mult": 0.45, "curve": 1.6, "status": {"burn": 5.0}}], "dmg": 32.0,
		"ai": {"use": "ranged", "rng": 16.0}, "npc": {"who": ["mage", "archer", "boss"], "lvl": 7}})
	S(L, 63, "dragon_flame_stream", "", "Великое драконье пламя", "Направленный поток огня катится вперёд, принимая форму движущегося дракона.",
		{"cast": 0.8, "vis": {"col": Color(1.0, 0.42, 0.12)}, "hit": "поток 16 м, горение", "fx": [{"c": "a_construct", "elem": "fire", "segs": 12, "spd": 14.0, "rng": 16.0, "r": 1.6, "mult": 1.3, "boom": 3.0, "straight": true}, {"c": "zone", "kind": "fire", "at": "line", "len": 14.0, "r": 1.4, "dur": 4.0, "mult": 0.25}],
		"dmg": 44.0, "ai": {"use": "line", "rng": 15.0}, "npc": {"who": ["mage", "boss", "legend"], "lvl": 9}})
	S(L, 64, "water_serpent", "Suiryuudan", "Водный змей", "Магическая водная конструкция-змей атакует обозначенную цель, смывая и замедляя; гасит чёрное пламя на задетых.",
		{"cast": 0.9, "school": "ice", "dtype": "ice", "vis": {"col": Color(0.3, 0.6, 1.0)}, "hit": "отбрасывание, промокание", "fx": [{"c": "a_construct", "elem": "water", "segs": 11, "spd": 12.0, "rng": 24.0, "r": 1.5, "mult": 1.4, "boom": 3.5}],
		"dmg": 42.0, "ai": {"use": "line", "rng": 20.0}, "npc": {"who": ["mage", "boss", "legend"], "lvl": 11}})
	S(L, 65, "water_wall", "", "Водяная стена", "Кратковременная водная преграда: гасит снаряды и огонь, пересекающие её промокают и замедляются.",
		{"cast": 0.4, "school": "ice", "dtype": "ice", "vis": {"col": Color(0.3, 0.6, 1.0)}, "hit": "промокание, замедление", "fx": [{"c": "a_wall", "len": 7.0, "dur": 6.0, "dist": 3.0, "mult": 0.15, "kind": "water"}], "dmg": 12.0,
		"ai": {"use": "wall", "rng": 14.0}, "npc": {"who": ["mage", "boss"], "lvl": 13}})
	S(L, 66, "hidden_mist", "Kirigakure", "Скрытый туман", "Локальная область тумана 8 м на 10 с: внутри никто не видит дальше 3 м, враги снаружи теряют тех, кто в тумане. Экран не закрывается целиком.",
		{"cast": 0.5, "school": "ice", "dtype": "ice", "vis": {"col": Color(0.85, 0.9, 0.95)}, "hit": "потеря целей дальше 3 м", "fx": [{"c": "s_mist", "r": 8.0, "dur": 10.0, "see": 3.0}], "dmg": 0.0, "ai": {"use": "escape", "rng": 8.0},
		"npc": {"who": ["rogue", "mage", "boss"], "lvl": 15}})
	S(L, 67, "wind_edge", "", "Ветряное лезвие", "Один быстрый направленный воздушный разрез, проходящий сквозь цели.",
		{"cast": 0.15, "school": "air", "dtype": "air", "vis": {"col": Color(0.85, 1.0, 0.95)}, "hit": "кровотечение, пробивает 3 цели", "fx": [{"c": "a_orbs", "mode": "wind", "n": 1, "spd": 34.0, "rng": 20.0, "mult": 1.0, "pierce": 3, "status": {"bleed": 4.0}}], "dmg": 30.0,
		"ai": {"use": "line", "rng": 18.0}, "npc": {"who": ["archer", "rogue", "mage", "boss"], "lvl": 18}})
	S(L, 68, "vacuum_bullets", "", "Вакуумные пули", "Пять небольших воздушных ударов быстрой очередью.",
		{"cast": 0.2, "school": "air", "dtype": "air", "vis": {"col": Color(0.85, 1.0, 0.95)}, "hit": "5 ударов, отталкивание", "fx": [{"c": "s_air_bullets", "n": 5, "interval": 0.09, "rng": 16.0, "mult": 0.35}], "dmg": 28.0,
		"ai": {"use": "ranged", "rng": 15.0}, "npc": {"who": ["archer", "mage", "boss"], "lvl": 21}})
	S(L, 69, "great_wind_breakthrough", "", "Великий прорыв ветра", "Мощная направленная волна ветра: сбивает с ног и уносит.",
		{"cast": 0.6, "school": "air", "dtype": "air", "vis": {"col": Color(0.85, 1.0, 0.95)}, "hit": "отбрасывание, сбивание", "fx": [{"c": "a_wave", "len": 14.0, "width": 8.0, "spd": 14.0, "knock": 16.0, "mult": 0.7, "dtype": "air"}], "dmg": 34.0,
		"ai": {"use": "aoe", "rng": 12.0}, "npc": {"who": ["mage", "archer", "boss", "legend"], "lvl": 24}})
	S(L, 70, "steam_dragon", "", "Паровой дракон", "Высшая комбинированная техника воды, жара и ветра: большая паровая конструкция проносится вперёд и оставляет обжигающий пар.",
		{"cast": 1.6, "mana": 125.0, "cd": 100.0, "school": "fire", "dtype": "fire", "vis": {"col": Color(0.92, 0.94, 0.96)}, "anim": "channel", "hit": "ошпаривание, пар ослепляет", "after": "истощение",
		"fx": [{"c": "a_construct", "elem": "steam", "segs": 12, "spd": 13.0, "rng": 24.0, "r": 2.0, "mult": 1.8, "boom": 4.5, "straight": true}, {"c": "s_steam_trail", "len": 22.0, "dur": 6.0, "t": 0.3}], "dmg": 58.0,
		"ai": {"use": "cataclysm", "rng": 20.0}, "npc": {"who": ["boss", "legend"], "lvl": 30}})

# ===================================================================== control
static func ctrl_level(d: CharData, gi: int) -> int:
	if d == null:
		return 0
	var x := float(d.shinobi_ctrl.get(str(gi), 0.0))
	var lv := 0
	for i in CTRL_XP.size():
		if x >= float(CTRL_XP[i]):
			lv = i
	return lv

static func add_ctrl(d: CharData, gi: int, xp: float) -> int:
	var before := ctrl_level(d, gi)
	d.shinobi_ctrl[str(gi)] = float(d.shinobi_ctrl.get(str(gi), 0.0)) + xp
	return ctrl_level(d, gi) - before

static func known_in_group(d: CharData, gi: int) -> int:
	var n := 0
	for id in d.shinobi:
		if int(get_t(str(id)).get("group", -1)) == gi:
			n += 1
	return n

static func has_affinity(d: CharData, e: Dictionary) -> bool:
	return d.class_id in (e.get("aff", []) as Array)

## The control a character needs for `e` (outside the class affinity: +2).
static func ctrl_needed(d: CharData, e: Dictionary) -> int:
	return int(e.req.ctrl) + (0 if has_affinity(d, e) else 2)

static func train_needed(d: CharData, e: Dictionary) -> int:
	var t := int(e.req.train)
	return t if has_affinity(d, e) else int(ceil(float(t) * 1.5))

# ===================================================================== learning
## Why technique `id` cannot be TRAINED yet ("" = training may start).
static func block_train(d: CharData, id: String) -> String:
	var e := get_t(id)
	if e.is_empty():
		return "нет такой техники"
	if id in d.shinobi:
		return "уже освоено"
	var r: Dictionary = e.req
	if d.level < int(r.lvl):
		return "нужен уровень %d" % int(r.lvl)
	var need := ctrl_needed(d, e)
	if ctrl_level(d, int(e.group)) < need:
		return "нужен контроль энергии «%s» %d (есть %d)%s" % [str(GROUPS[int(e.group)].name), need, ctrl_level(d, int(e.group)), "" if has_affinity(d, e) else " — техника вне сродства вашего класса"]
	if known_in_group(d, int(e.group)) < int(r.group_known):
		return "нужно освоить %d техн. направления «%s»" % [int(r.group_known), str(GROUPS[int(e.group)].name)]
	if bool(r.know) and not (d.knowledge.has("know_" + id) or d.knowledge.has("tome_" + id)):
		return "нужен наставник или редкий свиток"
	return ""

## One training session: game hours pass, mana is spent, progress grows.
## Returns "" or the reason it is refused. a: the training actor (the hero).
static func train(a, id: String) -> String:
	if not enabled:
		return "искусства шиноби ещё в разработке"
	if a == null or not is_instance_valid(a) or a.get("data") == null:
		return "некому тренироваться"
	var d: CharData = a.data
	var why := block_train(d, id)
	if why != "":
		return why
	if a.combat_t < 6.0 or _enemies_near(a, 15.0):
		return "в бою не тренируются"
	var cost: float = a.max_mana * TRAIN_MANA
	if a.mana < cost:
		return "нужно маны для тренировки: %d" % int(cost)
	a.mana -= cost
	ManaSys.on_spent(a, cost, 2)
	Game.game_time += TRAIN_HOURS / 24.0
	var e := get_t(id)
	d.shinobi_train[id] = int(d.shinobi_train.get(id, 0)) + 1
	add_ctrl(d, int(e.group), 20.0)
	stats.sessions += 1
	if int(d.shinobi_train[id]) >= train_needed(d, e):
		d.shinobi.append(id)
		journal_add(id, "training")
		d.auto_assign_art(id)
		stats.learned += 1
	return ""

static var stats := {"sessions": 0, "learned": 0, "uses": 0}

## The Shinobi Arts are still in development (techniques 71–100 wait for the
## rest of the design): hidden from players until finished; tests switch it on.
static var enabled := false

static func _enemies_near(a, r: float) -> bool:
	for o in Game.actors_near(a.global_position, r):
		if o != a and not o.is_dead and Game.is_enemy(a, o) and o.aggro.has(a.actor_id):
			return true
	return false

static func journal_add(id: String, source: String) -> void:
	var j: Array = Profile.legacy.get("shinobi_journal", [])
	for x in j:
		if str(x.id) == id:
			return
	j.append({"id": id, "era": Profile.current_era, "day": snappedf(Game.game_time, 0.01), "source": source, "uses": 0})
	Profile.legacy["shinobi_journal"] = j

## Using a technique feeds the control of its discipline.
static func on_use(a, e: Dictionary) -> void:
	if a == null or a.get("data") == null or a.data == null:
		return
	stats.uses += 1
	var up := add_ctrl(a.data, int(e.group), 6.0 + 2.0 * float(e.tier))
	if up > 0 and a.get("is_player") == true:
		Events.notify.emit("Контроль энергии «%s» — уровень %d" % [str(GROUPS[int(e.group)].name), ctrl_level(a.data, int(e.group))], Color(0.6, 0.85, 1.0))
	if a.get("is_player") == true:
		for x in Profile.legacy.get("shinobi_journal", []):
			if str(x.id) == str(e.id):
				x.uses = int(x.get("uses", 0)) + 1

## Control effects: cheaper (≤ −20%), faster (≤ −15%), stronger (≤ +20%).
static func cost_mult(a, e: Dictionary) -> float:
	if a == null or a.get("data") == null or a.data == null:
		return 1.0
	var m := 1.0 - 0.02 * float(ctrl_level(a.data, int(e.group)))
	for k in a.statuses:
		var gc = a.statuses[k].get("group_cost")
		if gc is Dictionary:
			m *= 1.0 - float(gc.get(str(GROUPS[int(e.group)].id), 0.0))
	if int(e.group) == 5 and a.statuses.has("eye_ring"):
		m *= 0.6
	return maxf(0.6, m)

static func cast_mult(a, e: Dictionary) -> float:
	if a == null or a.get("data") == null or a.data == null:
		return 1.0
	return 1.0 - 0.015 * float(ctrl_level(a.data, int(e.group)))

static func power_mult(a, e: Dictionary) -> float:
	if a == null or a.get("data") == null or a.data == null:
		return 1.0
	var m := 1.0 + 0.02 * float(ctrl_level(a.data, int(e.group)))
	for k in a.statuses:
		var gp = a.statuses[k].get("group_pow")
		if gp is Dictionary:
			m *= 1.0 + float(gp.get(str(GROUPS[int(e.group)].id), 0.0))
	return m

## Special conditions: an active state or a weather (see `needs`).
static func need_block(a, e: Dictionary) -> String:
	var nd := str(e.get("needs", ""))
	match nd:
		"":
			return ""
		"eye_shatter", "eye_ring":
			return "" if a.statuses.has(nd) else "нужен активный «%s»" % ("Глаз расколотого зеркала" if nd == "eye_shatter" else "Глаз кольцевых путей")
		"spirit":
			return "" if ShinobiFX.spirit_of(a) != null else "нужен активный страж-дух"
		"spirit_armored":
			var sp = ShinobiFX.spirit_of(a)
			if sp == null or not str(sp.stage) in ["armored", "perfect"]:
				return "нужен латный или совершенный страж-дух"
			if a.mana < a.max_mana * 0.6:
				return "нужно не меньше 60% маны"
			return ""
		"storm":
			var raining: bool = Game.world != null and Game.world.get("weather") != null and Game.world.weather.is_raining()
			return "" if raining or a.statuses.has("storm_charge") else "нужна гроза или грозовой заряд (молниевая техника за 30 с)"
		"black_fire":
			return "" if ShinobiFX.black_fire_near(a, 10.0) else "рядом нет чёрного пламени"
		"eye_light":
			if a.get("data") == null or a.data == null:
				return ""
			return "" if Game.game_time - float(a.data.knowledge.get("eye_light_day", -9.0)) >= 1.0 else "«свет глаза» восстановится через сутки"
	return ""

# ===================================================================== NPCs
static func npc_block(who, id: String) -> String:
	var e := get_t(id)
	if e.is_empty():
		return "нет такой техники"
	var lvl := 1
	var cls := "warrior"
	var kind := ""
	if who is Dictionary:
		lvl = int(who.get("level", 1))
		cls = str(who.get("class_id", "warrior"))
		kind = str(who.get("kind", ""))
	elif who != null and is_instance_valid(who):
		lvl = int(who.data.level) if who.get("data") != null and who.data != null else 1
		cls = str(who.data.class_id) if who.get("data") != null and who.data != null else "warrior"
		kind = "boss" if who is Boss else ("legend" if who.get("record") is Dictionary and who.record.get("legend", false) else str(who.get("role")))
		if str(who.get("team")) == "bandit" and kind != "legend":
			kind = "bandit"
	var npc: Dictionary = e.npc
	if not (cls in npc.who or kind in npc.who):
		return "не подходит по классу"
	if lvl < int(npc.lvl):
		return "мал уровень"
	if int(e.pos) >= 8 and not kind in ["boss", "legend"]:
		return "нужен наставник"
	if int(e.pos) == 10 and not kind in ["boss", "legend"]:
		return "только боссы и живые легенды"
	return ""

## A fresh NPC may know one or two arts of its kind (never all).
static func seed_npc(a, chance := 0.06) -> void:
	if not enabled:
		return
	if a == null or a.get("data") == null or a.data == null or randf() > chance:
		return
	var n := 0
	var ids := ordered().duplicate()
	ids.shuffle()
	for id in ids:
		if n >= 2:
			break
		if npc_block(a, str(id)) == "" and int(get_t(str(id)).pos) <= 7:
			a.data.shinobi.append(str(id))
			n += 1
