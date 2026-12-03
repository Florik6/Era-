class_name RivalLines
## Chronicles of Rivals — personalities, relationship states, epithets and
## the line templates. Lines are filled ONLY from memories that exist in the
## rival's record (place, wound, the element that beat him, how many times):
## no rival ever talks about an encounter that did not happen. A local
## language model (ERA Living Minds) is optional; these templates are the
## offline default and the deterministic rules stay in Rivals.

const TRAITS := {
	"proud": "Гордый", "cowardly": "Трусливый", "vengeful": "Мстительный", "cold": "Хладнокровный",
	"reckless": "Безрассудный", "cunning": "Хитрый", "loyal": "Верный", "ambitious": "Честолюбивый",
	"noble": "Благородный", "obsessed": "Одержимый",
}
## pairs that cannot live in one person
const INCOMPATIBLE := [["proud", "cowardly"], ["reckless", "cold"], ["noble", "cunning"], ["loyal", "obsessed"], ["cowardly", "reckless"]]

const REL_NAMES := {
	"indifferent": "Равнодушие", "interest": "Интерес", "respect": "Уважение", "fear": "Страх", "envy": "Зависть",
	"grudge": "Обида", "rivalry": "Соперничество", "hatred": "Ненависть", "revenge": "Жажда мести",
	"truce": "Осторожное перемирие", "trust": "Доверие", "loyalty": "Преданность",
}

const EPITHETS := {
	"survived": ["Несломленный", "Выживший", "Упрямый", "Вернувшийся"],
	"scarred": ["Меченый", "Шрам", "Обожжённый", "Однорукий"],
	"rage": ["Неистовый", "Бешеный"],
	"cunning": ["Лис", "Тень", "Хитрец"],
	"necro": ["Восставший", "Пепельный", "Костяной"],
	"proud": ["Гордец", "Непобеждённый"],
}

const ZONE_WORDS := {"head": "голову", "chest": "грудь", "abdomen": "живот", "arm_l": "левую руку", "arm_r": "правую руку",
	"leg_l": "левую ногу", "leg_r": "правую ногу"}
const DTYPE_WORDS := {"fire": "огнём", "ice": "льдом", "lightning": "молнией", "dark": "тьмой", "light": "светом",
	"slash": "клинком", "pierce": "остриём", "blunt": "ударами", "energy": "энергией", "time": "временем", "earth": "камнем"}

## Intro sets by mood: {place} {wound} {dtype} {times} {name} are filled from real memories.
const INTRO := {
	"revenge": [
		"«{wound_line}Теперь моя очередь, {name}».",
		"«Я ждал этого с самого «{place}». Никто не уйдёт живым».",
		"«{times} раз ты меня победил. Сегодня — последний»."],
	"anger": [
		"«Опять ты! После «{place}» я поклялся, что встречу тебя снова».",
		"«{wound_line}Помнишь? Я — помню»."],
	"mockery": [
		"«А, тот самый, что прогнал меня у «{place}». Посмотрим, как ты теперь заговоришь».",
		"«Ты стал медленнее, {name}. Или это я стал быстрее?»"],
	"respect": [
		"«Ты пощадил меня у «{place}». Я не забыл. Но сегодня — бой честный».",
		"«Достойный противник. Я многому научился с нашей прошлой встречи»."],
	"fear": [
		"«Только не ты… Я не искал этой встречи!»",
		"«Держись от меня подальше, {name}! После «{place}» с меня довольно»."],
	"deal": [
		"«Постой. Может, договоримся? После «{place}» я понял, что драться с тобой — дорого».",
		"«{times} встречи — и всё в твою пользу. Предлагаю перемирие»."],
	"prove": [
		"«У «{place}» тебе повезло. Сейчас я докажу, кто сильнее».",
		"«{dtype_line}Больше это не сработает»."],
	"first": [
		"«Кошелёк или жизнь, путник».",
		"«Ты не местный. Здесь нужно платить за дорогу»."],
}
## Allies who remember
const ALLY := {
	"saved": ["«Ты спас меня у «{place}». Я в долгу перед тобой».", "«Я помню, как ты пришёл на помощь у «{place}»."],
	"together": ["«Снова вместе, как у «{place}»?»", "«С тобой я не боюсь любой драки»."],
	"rank": ["«Меня теперь зовут {rank}. Не без твоей помощи»."],
}

static func epithet_for(r: Dictionary) -> String:
	var pool: Array = EPITHETS.survived
	if str(r.get("kind", "")) == "necromancer":
		pool = EPITHETS.necro
	elif not r.get("look", {}).get("prosthesis", {}).is_empty() or r.get("look", {}).get("scars", []).size() > 0:
		pool = EPITHETS.scarred
	elif "cunning" in r.traits:
		pool = EPITHETS.cunning
	elif "proud" in r.traits:
		pool = EPITHETS.proud
	return str(pool[absi(hash(str(r.id) + str(r.get("returns", 0)))) % pool.size()])

## The last real memory of a fight with the player (or {}).
static func last_fight(r: Dictionary) -> Dictionary:
	var mem: Array = r.get("memory", [])
	for i in range(mem.size() - 1, -1, -1):
		var m: Dictionary = mem[i]
		if str(m.get("kind", "")) in ["defeat", "retreat", "spared", "victory", "fight"]:
			return m
	return {}

static func fill(tpl: String, r: Dictionary) -> String:
	var m := last_fight(r)
	var place := str(m.get("place", "дороги"))
	var wound_line := ""
	var wz: Array = m.get("wounds", [])
	if not wz.is_empty():
		wound_line = "%s мне тогда повредил ты. " % str(ZONE_WORDS.get(str(wz[0]), "тело")).capitalize()
	var dl := ""
	var dom := str(m.get("player_dtype", ""))
	if dom != "":
		dl = "Ты одолел меня %s. " % str(DTYPE_WORDS.get(dom, "силой"))
	var t := tpl.replace("{place}", place).replace("{wound_line}", wound_line).replace("{dtype_line}", dl)
	t = t.replace("{times}", str(int(r.get("losses", 0)))).replace("{name}", Profile.char.name if Profile.char else "путник")
	t = t.replace("{rank}", str(r.get("career", {}).get("rank", "")))
	return t

## Mood of the next meeting from the relationship and the personality.
static func mood(r: Dictionary) -> String:
	if last_fight(r).is_empty():
		return "first"
	var st := str(r.rel.get("state", "indifferent"))
	if st in ["revenge", "hatred"]:
		return "revenge"
	if st == "fear":
		return "fear"
	if st in ["respect", "truce"]:
		return "respect"
	if "cunning" in r.traits and int(r.get("losses", 0)) >= 2:
		return "deal"
	if st in ["rivalry", "envy"]:
		return "prove"
	if "proud" in r.traits:
		return "mockery"
	return "anger"

static func intro_line(r: Dictionary) -> String:
	var md := mood(r)
	var pool: Array = INTRO.get(md, INTRO.anger)
	var i := absi(hash(str(r.id) + str(r.get("returns", 0)) + md)) % pool.size()
	return fill(str(pool[i]), r)

static func ally_line(r: Dictionary) -> String:
	var pool: Array = ALLY.together
	if str(r.get("career", {}).get("rank", "")) != "" and not bool(r.get("rank_told", false)):
		pool = ALLY.rank
	else:
		for m in r.get("memory", []):
			if str(m.get("kind", "")) == "saved":
				pool = ALLY.saved
	return fill(str(pool[absi(hash(str(r.id) + str(r.get("met", 0)))) % pool.size()]), r)
