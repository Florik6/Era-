class_name DBBossStyles
## Fighting character of every boss (BOSSES UNLEASHED). A boss is not a bag
## of hit points with a list of spells: it has an archetype (how it moves,
## guards and closes distance), its own combo strings, a style change for
## each phase (the knight drops the shield, the titan loses its shell, the
## necromancer starts a ritual, the archmage raises runes), a weak-point
## mechanic, the Legendary Arts that fit it and its battle lines.
##
## The 16 core bosses are written by hand; the 40 Beasts of the Ages get
## theirs from their kind (knight, mage, titan, construct…) with overrides
## for the signature ones. Nothing here grants a boss an attack it does not
## have: combos are its own weapon / claws / body, abilities come from its
## data, arts only from the fitting discipline and within real level rules.

## Archetypes. range: preferred distance band; guard: share of frontal
## damage a raised guard stops; parry/block/sidestep: defensive tools it
## really has; closer: how it closes distance (a physical sprint / dash /
## leap — never an instant move); turn: degrees per second while winding
## up (tracking); lunge: step-in of a swing; poise: stagger resistance.
const ARCH := {
	"duelist": {"name": "Дуэлянт", "range": Vector2(0.0, 3.0), "aggr": 0.8, "guard": 0.55, "parry": true, "block": true, "sidestep": true,
		"closer": "dash", "turn": 320.0, "lunge": 3.0, "poise": 0.9, "sprint": 1.35, "keep_away": false},
	"knight": {"name": "Рыцарь", "range": Vector2(0.0, 3.5), "aggr": 0.6, "guard": 0.7, "parry": true, "block": true, "sidestep": false,
		"closer": "dash", "turn": 210.0, "lunge": 2.2, "poise": 1.2, "sprint": 1.3, "keep_away": false, "shield_proj": true},
	"brute": {"name": "Громила", "range": Vector2(0.0, 4.0), "aggr": 0.75, "guard": 0.0, "parry": false, "block": false, "sidestep": false,
		"closer": "sprint", "turn": 170.0, "lunge": 2.0, "poise": 1.35, "sprint": 1.35, "keep_away": false},
	"titan": {"name": "Титан", "range": Vector2(0.0, 6.0), "aggr": 0.55, "guard": 0.0, "parry": false, "block": false, "sidestep": false,
		"closer": "none", "turn": 75.0, "lunge": 0.8, "poise": 2.0, "sprint": 1.15, "keep_away": false, "rear_guard": true},
	"caster": {"name": "Маг", "range": Vector2(8.0, 14.0), "aggr": 0.5, "guard": 0.0, "parry": false, "block": false, "sidestep": true,
		"closer": "none", "turn": 260.0, "lunge": 1.0, "poise": 0.8, "sprint": 1.2, "keep_away": true},
	"summoner": {"name": "Призыватель", "range": Vector2(9.0, 15.0), "aggr": 0.4, "guard": 0.0, "parry": false, "block": false, "sidestep": true,
		"closer": "none", "turn": 220.0, "lunge": 1.0, "poise": 0.85, "sprint": 1.2, "keep_away": true},
	"gunner": {"name": "Стрелок", "range": Vector2(9.0, 17.0), "aggr": 0.6, "guard": 0.0, "parry": false, "block": false, "sidestep": true,
		"closer": "none", "turn": 270.0, "lunge": 1.4, "poise": 0.95, "sprint": 1.25, "keep_away": true},
	"beast": {"name": "Зверь", "range": Vector2(0.0, 4.0), "aggr": 0.85, "guard": 0.0, "parry": false, "block": false, "sidestep": true,
		"closer": "leap", "turn": 280.0, "lunge": 3.2, "poise": 1.1, "sprint": 1.4, "keep_away": false},
}

## Combo strings by archetype. A step: a = animation, w = wind-up seconds,
## dmg = multiplier of the boss hit, arc / r (+reach), lunge = step-in m,
## heavy = a heavy blow (guard breaker, perfect-parry opens the boss),
## aoe = radius around the boss (slams), tele = ground warning, feint = the
## wind-up is shown and broken off (no damage, the next step comes fast),
## rear = hits behind the boss (tail / back stomp).
const COMBOS := {
	"duelist": [
		{"id": "weave", "name": "Клинковая вязь", "steps": [{"a": "thrust", "w": 0.4, "dmg": 0.8, "arc": 60.0, "lunge": 2.6}, {"a": "slash", "w": 0.34, "dmg": 0.8, "arc": 120.0}, {"a": "slash2", "w": 0.32, "dmg": 0.9, "arc": 120.0}]},
		{"id": "feint", "name": "Ложный выпад", "steps": [{"a": "thrust", "w": 0.45, "feint": true}, {"a": "thrust", "w": 0.28, "dmg": 1.2, "arc": 60.0, "lunge": 3.6}]},
		{"id": "squall", "name": "Шквал", "steps": [{"a": "slash", "w": 0.32, "dmg": 0.7, "arc": 120.0}, {"a": "slash2", "w": 0.3, "dmg": 0.7, "arc": 120.0}, {"a": "thrust", "w": 0.3, "dmg": 0.8, "arc": 60.0, "lunge": 2.0}, {"a": "overhead", "w": 0.55, "dmg": 1.3, "arc": 90.0, "heavy": true, "tele": true}]},
		{"id": "riposte_line", "name": "Встречный росчерк", "steps": [{"a": "slash2", "w": 0.3, "dmg": 0.9, "arc": 130.0, "lunge": 1.6}, {"a": "thrust", "w": 0.45, "feint": true}, {"a": "slash", "w": 0.3, "dmg": 1.0, "arc": 130.0}]},
	],
	"knight": [
		{"id": "bash_cut", "name": "Удар щитом и рубка", "steps": [{"a": "kick", "w": 0.45, "dmg": 0.55, "arc": 80.0, "lunge": 1.8, "bash": true}, {"a": "overhead", "w": 0.6, "dmg": 1.35, "arc": 90.0, "heavy": true, "tele": true}]},
		{"id": "double", "name": "Двойная рубка", "steps": [{"a": "slash", "w": 0.45, "dmg": 1.0, "arc": 120.0, "lunge": 1.4}, {"a": "slash2", "w": 0.42, "dmg": 1.1, "arc": 120.0}]},
		{"id": "crush", "name": "Сокрушение", "steps": [{"a": "overhead", "w": 0.8, "dmg": 1.8, "arc": 80.0, "heavy": true, "tele": true, "aoe": 2.2}]},
		{"id": "march", "name": "Натиск строя", "steps": [{"a": "thrust", "w": 0.4, "dmg": 0.9, "arc": 60.0, "lunge": 2.4}, {"a": "slash", "w": 0.5, "feint": true}, {"a": "overhead", "w": 0.5, "dmg": 1.3, "arc": 90.0, "heavy": true, "tele": true}]},
	],
	"knight_2h": [
		{"id": "reaper", "name": "Жатва", "steps": [{"a": "slash", "w": 0.4, "dmg": 1.1, "arc": 160.0, "lunge": 1.8}, {"a": "slash2", "w": 0.36, "dmg": 1.1, "arc": 160.0}, {"a": "overhead", "w": 0.55, "dmg": 1.6, "arc": 90.0, "heavy": true, "tele": true}]},
		{"id": "whirl", "name": "Вихрь двуручника", "steps": [{"a": "spin", "w": 0.55, "dmg": 1.0, "arc": 360.0, "tele": true}, {"a": "overhead", "w": 0.5, "dmg": 1.5, "arc": 80.0, "heavy": true, "lunge": 2.0, "tele": true}]},
		{"id": "feint2h", "name": "Обманный замах", "steps": [{"a": "overhead", "w": 0.5, "feint": true}, {"a": "slash", "w": 0.3, "dmg": 1.2, "arc": 150.0, "lunge": 2.6}]},
	],
	"brute": [
		{"id": "smash", "name": "Сокрушающий удар", "steps": [{"a": "slam", "w": 0.75, "dmg": 1.5, "arc": 360.0, "aoe": 3.0, "heavy": true, "tele": true}]},
		{"id": "swat_smash", "name": "Отмах и удар", "steps": [{"a": "slash", "w": 0.5, "dmg": 1.0, "arc": 150.0, "lunge": 1.6}, {"a": "slam", "w": 0.7, "dmg": 1.4, "arc": 360.0, "aoe": 2.6, "heavy": true, "tele": true}]},
		{"id": "sweep", "name": "Размашистая серия", "steps": [{"a": "slash", "w": 0.5, "dmg": 0.9, "arc": 170.0}, {"a": "slash2", "w": 0.45, "dmg": 0.9, "arc": 170.0}, {"a": "overhead", "w": 0.6, "dmg": 1.3, "arc": 90.0, "heavy": true, "lunge": 2.0, "tele": true}]},
	],
	"titan": [
		{"id": "stomp", "name": "Топот", "steps": [{"a": "slam", "w": 0.95, "dmg": 1.6, "arc": 360.0, "aoe": 5.0, "heavy": true, "tele": true}]},
		{"id": "sweep", "name": "Сметающий взмах", "steps": [{"a": "slash", "w": 0.85, "dmg": 1.3, "arc": 180.0, "r": 1.5, "tele": true}, {"a": "slash2", "w": 0.75, "dmg": 1.3, "arc": 180.0, "r": 1.5, "tele": true}]},
		{"id": "hammer", "name": "Молот", "steps": [{"a": "overhead", "w": 1.0, "dmg": 2.0, "arc": 70.0, "r": 2.0, "heavy": true, "tele": true, "aoe": 3.0}]},
	],
	"beast": [
		{"id": "maul", "name": "Растерзание", "steps": [{"a": "bite", "w": 0.38, "dmg": 0.9, "arc": 90.0, "lunge": 2.4}, {"a": "claw", "w": 0.3, "dmg": 0.8, "arc": 130.0}, {"a": "claw", "w": 0.3, "dmg": 0.8, "arc": 130.0}]},
		{"id": "pounce", "name": "Бросок", "steps": [{"a": "attack", "w": 0.55, "dmg": 1.3, "arc": 90.0, "lunge": 5.0, "heavy": true, "tele": true}]},
		{"id": "feint_bite", "name": "Ложный бросок", "steps": [{"a": "bite", "w": 0.4, "feint": true}, {"a": "claw", "w": 0.28, "dmg": 1.0, "arc": 140.0, "lunge": 2.8}, {"a": "bite", "w": 0.45, "dmg": 1.3, "arc": 90.0, "heavy": true, "tele": true}]},
	],
	"caster": [
		{"id": "staff", "name": "Удар посохом", "steps": [{"a": "slash", "w": 0.42, "dmg": 0.7, "arc": 120.0}, {"a": "thrust", "w": 0.4, "dmg": 0.8, "arc": 70.0, "lunge": 1.2}]},
	],
	"summoner": [
		{"id": "staff", "name": "Удар посохом", "steps": [{"a": "slash", "w": 0.45, "dmg": 0.7, "arc": 120.0}]},
	],
	"gunner": [
		{"id": "butt", "name": "Удар прикладом", "steps": [{"a": "kick", "w": 0.4, "dmg": 0.8, "arc": 90.0, "bash": true}, {"a": "thrust", "w": 0.4, "dmg": 0.9, "arc": 70.0, "lunge": 1.4}]},
	],
}

## Ability families for caster chains (area → projectile → strong blow).
const CHAIN_AREA := ["slowzone", "nova", "mines", "poison_zone", "web", "roots", "pull", "bone_wall"]
const CHAIN_PROJ := ["fan", "missiles", "chain", "rock_throw", "hook"]
const CHAIN_STRONG := ["volley", "strikes", "beam", "breath", "ages_wrath", "echo_strike", "quake", "cataclysm_quake"]
## Gap closers among the boss's own abilities (used against kiting).
const CLOSERS := ["charge", "leap", "dive", "burrow", "blink", "hook", "pull"]

## Hand-written characters of the core bosses (others are derived).
const CORE := {
	"executioner": {"arch": "knight", "two_handed": true, "styles": {1: "chains", 2: "berserk"}, "arts": ["lt_titan_fist", "lt_air_palm"],
		"lines": {"start": "Голову на плаху, путник.", "fury": "Плаха ждёт!", "adapt_kite": "Бегай — крюк тебя достанет.", "low": "Я казнил королей… и тебя казню!"}},
	"archmage": {"arch": "caster", "styles": {1: "rift", 2: "runes"}, "weak": "runes", "arts": ["lt_spiral_core", "lt_lightning_spear", "lt_fire_dragon"],
		"lines": {"start": "Время подчиняется мне.", "fury": "Довольно! Реальность треснет!", "adapt_melee": "Слишком близко, смертный.", "low": "Мой Круг… не простит…"}},
	"necro_lord": {"arch": "summoner", "styles": {1: "soul_shield", 2: "ritual"}, "weak": "ritual", "arts": ["lt_bone_ward", "lt_living_shadow", "lt_soul_bond"],
		"lines": {"start": "Ещё одна душа для Клинка.", "fury": "Мёртвые, восстаньте!", "ritual": "Ритуал начат — никто не прервёт его!", "low": "Смерть… лишь начало…"}},
	"powder_baron": {"arch": "gunner", "styles": {1: "crew", 2: "powder_keg"}, "arts": ["lt_wind_blades", "lt_vortex_rush"],
		"lines": {"start": "Пли!", "fury": "Весь порох в дело!", "adapt_melee": "Отойди от моего ствола!", "low": "Барон не сдаётся!"}},
	"alch_titan": {"arch": "brute", "styles": {1: "bleed", 2: "shell_break"}, "arts": ["lt_titan_fist"],
		"lines": {"start": "…ГРРРАААХ…", "fury": "…ВЕЛИКОЕ… ДЕЛАНИЕ…", "low": "…рас…пад…"}},
	"mech_duelist": {"arch": "duelist", "styles": {1: "second_stance", 2: "overclock"}, "arts": ["lt_thunder_lunge", "lt_vortex_rush"],
		"lines": {"start": "Дуэль. До последнего завода.", "fury": "Пружины на пределе!", "adapt_side": "Предсказуемо: вы снова уходите в ту же сторону.", "low": "Ошибка… невозможна…"}},
	"iron_magnate": {"arch": "gunner", "styles": {1: "automatons", 2: "afterburner"}, "arts": ["lt_storm_carapace", "lt_lightning_spear"],
		"lines": {"start": "Всё в Ферроград принадлежит мне. И ты тоже.", "fury": "Форсаж!", "adapt_kite": "Мои ракеты быстрее тебя.", "low": "Капитал… не умирает…"}},
	"steam_colossus": {"arch": "titan", "styles": {1: "steam", 2: "shell_break"}, "arts": [],
		"lines": {"start": "ПШШШ… КОЛОСС АКТИВИРОВАН.", "fury": "ДАВЛЕНИЕ КРИТИЧЕСКОЕ.", "low": "КОТЁЛ… ОТКАЗ…"}},
	"mech_lord": {"arch": "caster", "styles": {1: "grid", 2: "runes"}, "weak": "runes", "arts": ["lt_branching_arc", "lt_storm_carapace", "lt_thousand_discharges"],
		"lines": {"start": "Мои машины не знают усталости.", "fury": "Вся сеть — на тебя!", "adapt_melee": "Разряд для ближнего!", "low": "Ток… уходит…"}},
	"phantom_commander": {"arch": "gunner", "styles": {1: "reinforce", 2: "airstrike"}, "arts": ["lt_false_silhouette", "lt_decoy_double"],
		"lines": {"start": "Цель обнаружена.", "fury": "Огонь на поражение!", "adapt_kite": "Отходишь? Обходим с фланга.", "low": "Меня… не существует…"}},
	"exp_guardian": {"arch": "brute", "styles": {1: "unstable", 2: "shell_break"}, "arts": ["lt_titan_fist", "lt_storm_carapace"],
		"lines": {"start": "…СДЕРЖИВАНИЕ НАРУШЕНО…", "fury": "…ПОЛЕ… РАЗРУШЕНО…", "low": "…ядро…"}},
	"combat_complex": {"arch": "titan", "styles": {1: "drones", 2: "shell_break"}, "arts": [],
		"lines": {"start": "УГРОЗА ОПОЗНАНА. ПРОТОКОЛ ПОДАВЛЕНИЯ.", "fury": "ПРОТОКОЛ УНИЧТОЖЕНИЯ.", "adapt_element": "АДАПТАЦИЯ БРОНИ.", "low": "СИСТЕМЫ… ОТКАЗ…"}},
	"rift_archon": {"arch": "duelist", "styles": {1: "rift", 2: "overclock"}, "arts": ["lt_phase_step", "lt_space_mark", "lt_astral_knight_blade"],
		"lines": {"start": "Я стерегу грань между временами.", "fury": "Время распадается — и ты вместе с ним!", "adapt_side": "Я видел этот шаг тысячу раз.", "low": "Грань… рушится…"}},
	"synth_emperor": {"arch": "gunner", "styles": {1: "legion", 2: "core"}, "arts": ["lt_lightning_spear", "lt_storm_carapace", "lt_sky_piercer"],
		"lines": {"start": "Преклонись перед первым разумом.", "fury": "Боевое ядро загружено.", "adapt_element": "Защита перенастроена.", "low": "Империя… вечна…"}},
	"chrono_devourer": {"arch": "caster", "styles": {1: "devour", 2: "runes", 3: "last_stand"}, "weak": "runes", "arts": ["lt_space_mark", "lt_great_core", "lt_sky_beast_wrath"],
		"lines": {"start": "Твоя история будет вкусной.", "fury": "Я ПОГЛОЩУ ЭПОХИ!", "last": "Конец времени — это я!", "low": "Я… был… всем…"}},
	"chronos_avatar": {"arch": "caster", "styles": {2: "runes"}, "arts": ["lt_spiral_core", "lt_phase_step"],
		"lines": {"start": "Покажи, чего ты стоишь.", "fury": "Последнее испытание!", "low": "Ты достоин."}},
}

## Beasts of the Ages: archetype from the creature kind, then overrides.
const BEAST_KIND := {"cave": "brute", "nest": "beast", "knight": "knight", "necro": "summoner", "forest": "brute", "mage": "caster",
	"dragon": "beast", "titan": "titan", "construct": "brute", "duelist": "duelist", "undead": "gunner", "energy": "caster",
	"commander": "gunner", "engineer": "summoner", "beast": "beast", "ai": "caster", "anomaly": "caster", "swarm": "summoner"}
const BEAST := {
	"garmon": {"styles": {1: "shell_break"}, "lines": {"start": "…Гармон рычит, камни осыпаются со спины…", "fury": "…земля дрожит от рёва…"}},
	"arktor": {"styles": {1: "drop_guard"}, "lines": {"start": "Арктор поднимает щит.", "fury": "Щит — прочь! Только клинок!"}},
	"flame_inquisitor": {"styles": {1: "drop_guard"}, "lines": {"start": "Покайся в огне.", "fury": "Очищение!"}},
	"bone_devourer": {"weak": "ritual", "styles": {1: "ritual"}, "lines": {"start": "Кости… ещё кости…", "ritual": "Ритуал костей начат!"}},
	"rune_archmage": {"weak": "runes", "styles": {1: "runes"}, "lines": {"start": "Руны помнят каждое слово.", "fury": "Руны, горите!"}},
	"glass_archon": {"weak": "runes", "styles": {1: "runes"}},
	"last_time_archmage": {"weak": "runes", "styles": {1: "runes"}, "lines": {"start": "Я — последний, кто помнит время.", "fury": "Время, остановись!"}},
	"tunnel_giant": {"arch": "brute", "styles": {1: "shell_break"}},
	"zero_parasite": {"arch": "beast"},
	"nanoswarm_queen": {"styles": {1: "ritual"}, "weak": "ritual"},
	"black_admiral": {"styles": {1: "overclock"}, "lines": {"start": "На абордаж!", "fury": "Пленных не брать!"}},
	"fallen_synthetic": {"styles": {1: "overclock"}},
	"crimson_dragon": {"weak": "scales"},
	"age_devourer": {"weak": "scales"},
	"project_chimera": {"weak": "scales"},
}

## Default phase style of an archetype for its second / third phase.
const ARCH_STYLES := {"duelist": ["second_stance", "overclock"], "knight": ["drop_guard", "berserk"], "brute": ["berserk", "shell_break"],
	"titan": ["shell_break", "awaken"], "caster": ["runes", "awaken"], "summoner": ["ritual", "awaken"], "gunner": ["reinforce", "afterburner"],
	"beast": ["berserk", "awaken"]}

const STYLE_NAMES := {"drop_guard": "сбрасывает щит — двуручный натиск", "shell_break": "панцирь разрушен — быстрее и злее",
	"ritual": "начинает ритуал — уничтожьте конструкт", "runes": "поднимает руны — разбейте их, чтобы снять защиту",
	"overclock": "перегрузка механизмов", "second_stance": "вторая стойка", "berserk": "впадает в неистовство",
	"awaken": "пробуждение", "last_stand": "последний рубеж", "rift": "разрыв реальности", "chains": "срывает цепи",
	"soul_shield": "щит из душ", "crew": "зовёт команду", "powder_keg": "пороховой ад", "bleed": "истекает алхимией",
	"automatons": "прячется за автоматами", "afterburner": "форсаж", "steam": "стравливает пар", "grid": "сеть ловушек",
	"reinforce": "вызывает подкрепление", "airstrike": "наводит удар", "unstable": "выходит из-под контроля",
	"drones": "выпускает дронов", "legion": "зовёт Легион", "core": "боевое ядро", "devour": "поглощает эпохи"}

## Fitting Legendary Arts by archetype (bosses without hand-picked ones).
const ARCH_ARTS := {"duelist": ["lt_thunder_lunge", "lt_vortex_rush", "lt_wind_blades"], "knight": ["lt_air_palm", "lt_storm_carapace", "lt_titan_fist"],
	"brute": ["lt_titan_fist"], "titan": [], "caster": ["lt_spiral_core", "lt_lightning_spear", "lt_great_core"],
	"summoner": ["lt_bone_ward", "lt_living_shadow", "lt_rune_chain"], "gunner": ["lt_wind_blades", "lt_storm_carapace"], "beast": []}

## The fighting character for a boss id (archetype, styles, arts, lines…).
static func style_of(id: String, def: Dictionary) -> Dictionary:
	var out := {"arch": "brute", "two_handed": false, "styles": {}, "weak": "", "arts": [], "lines": {}}
	if CORE.has(id):
		var c: Dictionary = CORE[id]
		for k in c:
			out[k] = c[k]
		return out
	out.arch = _derive_arch(def)
	var o: Dictionary = BEAST.get(id, {})
	for k in o:
		out[k] = o[k]
	if (out.styles as Dictionary).is_empty():
		var st: Array = ARCH_STYLES.get(str(out.arch), ["berserk", "awaken"])
		out.styles = {1: str(st[0])}
		if not (def.get("parts", {}) as Dictionary).is_empty() and str(out.arch) in ["brute", "titan"]:
			out.styles = {1: "shell_break"}
	if (out.arts as Array).is_empty():
		out.arts = ARCH_ARTS.get(str(out.arch), []).duplicate()
	return out

static func _derive_arch(def: Dictionary) -> String:
	if def.get("beast", false):
		var k := str(def.get("kind", ""))
		if str(def.get("cat", "")) == "titan":
			return "titan"
		if def.get("caster", false):
			return "caster"
		return str(BEAST_KIND.get(k, "beast"))
	if def.get("caster", false):
		return "caster"
	match str(def.get("rig", "")):
		"colossus":
			return "titan"
		"golem", "troll":
			return "brute"
	var cat := str(ItemDB.base(str(def.get("weapon", ""))).get("cat", "")) if def.has("weapon") else ""
	if cat in ["firearm", "bow", "crossbow"]:
		return "gunner"
	if cat == "staff":
		return "caster"
	if float(def.get("speed", 1.0)) >= 1.1:
		return "duelist"
	return "knight"

## Combo library for a boss of an archetype (knights that dropped the
## shield or fight two-handed get the two-handed strings).
static func combos_for(arch: String, two_handed: bool) -> Array:
	if arch == "knight" and two_handed:
		return COMBOS.knight_2h
	return COMBOS.get(arch, COMBOS.brute)
