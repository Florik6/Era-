class_name WardLore
extends Node
## Where «Магия защиты» is learnt (Defence 3.0 §14). Nothing here is a text
## button that grants a stage: every path costs money, time, practice or a
## real fight.
##   * Archmage mentors (MagicLore) teach the basics, run a training session
##     once a day (game hours pass, mastery grows), sell the knowledge of
##     «Зеркальная завеса» to an adept and hold the trial of defence magic.
##   * Treatises: «Основы защитной магии» opens the school (or adds practice),
##     «Зеркальная завеса» gives the stage III knowledge.
##   * Ancient barriers in the Beasts' dungeons: an adept who can read them
##     learns «Астральная броня»; with the artifact focus and mastery 20 the
##     barrier starts the legendary trial of «Небесный отражатель».
##   * Trials: armed testers open fire for a set time. The hero has to keep
##     standing and his barriers must catch enough of the fire. A hero who
##     falls under 30 % health or runs away fails; testers vanish afterwards,
##     leave no loot and cannot be farmed.

static var inst: WardLore = null
const TRAIN_HOURS := 2.0
const TRAIN_XP := 220.0
## the testers by era: a crossbowman, a musketeer, a rifleman, a contractor, a combat robot
const TRIAL_SHOOTERS := ["mercenary", "musketeer_rogue", "mercenary_rifle", "merc_soldier", "combat_robot"]
const TRIAL := {
	"astral": {"title": "Испытание магии защиты", "dur": 25.0, "need": 240.0, "n": 3, "lvl": 12, "know": "ward_astral", "pts": 2,
		"won": "знание «Астральная броня»"},
	"celestial": {"title": "Испытание Небесного отражателя", "dur": 35.0, "need": 800.0, "n": 5, "lvl": 20, "know": "ward_celestial", "pts": 3,
		"won": "знание «Небесный отражатель»"},
}
const FAIL_HP := 0.3
const PREP := 3.0          # seconds between the testers taking their places and the first shot
const LEASH := 45.0

var world
var trial := {}           # the running trial
var pending := ""         # a trial promised by a mentor: starts once the hero is outside town
var _t := 0.0
var stats := {"opened": 0, "trained": 0, "treatises": 0, "taught": 0, "trials_started": 0, "trials_won": 0, "trials_failed": 0,
	"ancient_studied": 0, "refused": 0}

func setup(w) -> void:
	world = w
	inst = self
	process_mode = Node.PROCESS_MODE_PAUSABLE

func _exit_tree() -> void:
	_clear_shooters()
	if inst == self:
		inst = null

func _pl():
	return world.player if world != null and world.player != null and is_instance_valid(world.player) else null

# ------------------------------------------------------------------ mentors
## Options a MagicLore archmage adds to his dialog. Returns {opts, text}.
func mentor_options(_n) -> Dictionary:
	var pl = _pl()
	var out := {"opts": [], "text": ""}
	if pl == null:
		return out
	var d: CharData = pl.data
	var era := Profile.current_era
	var cur: String = DBEras.era(era).currency
	var lvl := DBWards.level(d)
	if lvl < 1:
		var price := 200 * (era + 1)
		out.opts.append({"text": "Магия защиты: основы (%d %s)" % [price, cur], "cb": func():
			if not _pay(d, price):
				return
			open_school(d, "наставник")})
		return out
	var tp := 90 * (era + 1)
	out.opts.append({"text": "Тренировка барьеров: %d ч (%d %s)" % [int(TRAIN_HOURS), tp, cur], "cb": func(): train(pl, tp)})
	if not d.knowledge.has("ward_mirror"):
		if lvl >= 6:
			var pm := 350 * (era + 1)
			out.opts.append({"text": "Учение: «Зеркальная завеса» (%d %s)" % [pm, cur], "cb": func():
				if not _pay(d, pm):
					return
				teach(d, "ward_mirror", "наставник")})
		else:
			out.text += "\n«Зеркальную завесу покажу, когда мастерство магии защиты дойдёт до 6»."
	if not d.knowledge.has("ward_astral"):
		if lvl >= int(TRIAL.astral.lvl):
			out.opts.append({"text": "Испытание магии защиты (выдержать обстрел)", "cb": func(): promise_trial(pl, "astral")})
		else:
			out.text += "\n«Испытание магии защиты — с мастерства %d: мои стрелки будут бить по-настоящему»." % int(TRIAL.astral.lvl)
	elif not d.knowledge.has("ward_celestial"):
		out.text += "\n«Небесный отражатель не преподают. Найди древний барьер в глубинах и артефакт-фокус — и выдержи то, что он тебе покажет»."
	return out

func _pay(d: CharData, price: int) -> bool:
	if d.gold < price:
		Events.notify.emit("Не хватает денег", Color(1.0, 0.5, 0.4))
		return false
	d.gold -= price
	return true

static func open_school(d: CharData, how: String) -> bool:
	if not DBWards.open_school(d):
		return false
	if inst != null:
		inst.stats.opened += 1
	Events.banner.emit("Новая школа", "Магия защиты · пулевые барьеры (%s)" % how, Color(0.6, 0.85, 1.0))
	Audio.play_sfx("mastery_up")
	return true

static func teach(d: CharData, know: String, how: String) -> void:
	d.knowledge[know] = true
	if inst != null:
		inst.stats.taught += 1
	var nm: String = str({"ward_mirror": "Зеркальная завеса", "ward_astral": "Астральная броня", "ward_celestial": "Небесный отражатель"}.get(know, know))
	Events.notify.emit("Знание получено (%s): «%s» — теперь её можно изучить в книге магии защиты" % [how, nm], Color(0.65, 0.88, 1.0))
	Chronicle.record("knowledge", [Game.player] if Game.player else [], {"text": "%s постиг(ла) «%s» (%s)." % [d.name, nm, how], "extra": {"school": "ward"}})

## One training session with a mentor: game hours pass, practice grows; once a day.
func train(pl, price: int) -> String:
	var d: CharData = pl.data
	var why := ""
	if DBWards.level(d) < 1:
		why = "школа не открыта"
	elif pl.combat_t < 6.0:
		why = "тренировка — не в бою"
	elif int(d.ward.get("train_day", -1)) == int(Game.game_time):
		why = "сегодня вы уже тренировались — приходите завтра"
	elif d.gold < price:
		why = "не хватает денег"
	if why != "":
		stats.refused += 1
		Events.notify.emit("Тренировка: " + why, Color(1.0, 0.6, 0.45))
		return why
	d.gold -= price
	d.ward["train_day"] = int(Game.game_time)
	Game.game_time += TRAIN_HOURS / 24.0
	var g := DBWards.add_xp(d, TRAIN_XP)
	stats.trained += 1
	Events.notify.emit("Тренировка барьеров: %d ч, мастерство %d%s" % [int(TRAIN_HOURS), DBWards.level(d), ("  (+%d)" % g) if g > 0 else ""], Color(0.65, 0.88, 1.0))
	return ""

# ------------------------------------------------------------------ treatises
## Reading a defence treatise / focus. Returns {ok (consumed), msg}.
static func read(pl, item: Dictionary) -> Dictionary:
	var d: CharData = pl.data
	var b := ItemDB.base(str(item.get("base", "")))
	match str(b.get("lore", "")):
		"basics":
			if DBWards.level(d) < 1:
				open_school(d, "трактат")
				if inst != null:
					inst.stats.treatises += 1
				return {"ok": true, "msg": "Школа «Магия защиты» открыта: первый барьер можно изучить в книге."}
			var g := DBWards.add_xp(d, 160.0)
			return {"ok": true, "msg": "Вы перечитали основы защитной магии: мастерство %d%s" % [DBWards.level(d), ("  (+%d)" % g) if g > 0 else ""]}
		"ward_mirror":
			if d.knowledge.has("ward_mirror"):
				return {"ok": false, "msg": "Это знание уже ваше"}
			if DBWards.level(d) < 1:
				return {"ok": false, "msg": "Без основ защитной магии трактат непонятен"}
			teach(d, "ward_mirror", "трактат")
			DBWards.add_xp(d, 60.0)
			if inst != null:
				inst.stats.treatises += 1
			return {"ok": true, "msg": "Трактат прочитан."}
		"focus":
			return {"ok": false, "msg": "Фокус отзывается тихим звоном. Он нужен для легендарного испытания у древнего барьера (мастерство 20, знание «Астральной брони»)."}
	return {"ok": false, "msg": "Страницы истлели"}

# ------------------------------------------------------------------ ancient barriers
## An ancient barrier in a dungeon (EventObject). `key` identifies it.
func study_ancient(pl, key: String) -> String:
	var d: CharData = pl.data
	var lvl := DBWards.level(d)
	var msg := ""
	if lvl < 1:
		msg = "Древние знаки молчат: нужна хотя бы основа магии защиты"
	else:
		if not d.ward.has("ancient"):
			d.ward["ancient"] = {}
		var seen: Dictionary = d.ward.ancient
		if not d.knowledge.has("ward_astral"):
			if lvl >= 10:
				teach(d, "ward_astral", "древний барьер")
				DBWards.add_xp(d, 300.0)
				seen[key] = true
				stats.ancient_studied += 1
				msg = "Вы прочли древний барьер."
			elif not seen.has(key):
				seen[key] = true
				DBWards.add_xp(d, 150.0)
				stats.ancient_studied += 1
				msg = "Знаки слишком сложны (нужно мастерство 10), но кое-что вы поняли: мастерство %d" % DBWards.level(d)
			else:
				msg = "Чтобы понять этот барьер, нужно мастерство магии защиты 10"
		elif not d.knowledge.has("ward_celestial"):
			if lvl >= int(TRIAL.celestial.lvl) and d.inv.count("ward_focus") > 0:
				msg = "Фокус вспыхивает — древний барьер будит своих стражей!" if start_trial(pl, "celestial") else ""
			else:
				msg = "Легендарное испытание этого барьера: мастерство %d (сейчас %d) и артефакт-фокус%s" % [int(TRIAL.celestial.lvl), lvl, "" if d.inv.count("ward_focus") > 0 else " (его нет)"]
		elif not seen.has(key):
			seen[key] = true
			DBWards.add_xp(d, 120.0)
			stats.ancient_studied += 1
			msg = "Ещё один древний барьер: мастерство %d" % DBWards.level(d)
		else:
			msg = "Этот барьер вам больше нечему научить"
	if msg != "":
		Events.notify.emit(msg, Color(0.65, 0.88, 1.0))
	return msg

# ------------------------------------------------------------------ trials
## A mentor's trial is held outside the town walls (the testers really shoot).
func promise_trial(pl, kind: String) -> void:
	pending = kind
	if CityPeace.inst != null and CityPeace.inst.in_peace_zone(pl.global_position):
		Events.notify.emit("«Выйди за городские стены — мои стрелки будут ждать тебя там»", Color(0.65, 0.88, 1.0))
	else:
		start_trial(pl, kind)

func start_trial(pl, kind: String) -> bool:
	if not trial.is_empty():
		Events.notify.emit("Испытание уже идёт", Color(1.0, 0.6, 0.45))
		return false
	var spec: Dictionary = TRIAL.get(kind, {})
	if spec.is_empty() or pl == null:
		return false
	if CityPeace.inst != null and CityPeace.inst.in_peace_zone(pl.global_position):
		Events.notify.emit("Испытание с оружием в городе запрещено — выйдите за стены", Color(1.0, 0.6, 0.45))
		return false
	pending = ""
	var era := clampi(Profile.current_era, 0, TRIAL_SHOOTERS.size() - 1)
	var shooters: Array = []
	var fw: Vector3 = pl.facing
	fw.y = 0
	if fw.length() < 0.1:
		fw = Vector3.FORWARD
	fw = fw.normalized()
	var n := int(spec.n)
	for i in n:
		var ang := lerpf(-0.9, 0.9, float(i) / maxf(1.0, float(n - 1)))
		var p: Vector3 = pl.global_position + fw.rotated(Vector3.UP, ang) * (15.0 + 2.0 * (i % 2))
		if world.has_method("ground_height"):
			p.y = world.ground_height(p)
		var id: String = TRIAL_SHOOTERS[mini(era + (1 if kind == "celestial" and i % 2 == 1 else 0), TRIAL_SHOOTERS.size() - 1)]
		var s = world.spawner.spawn_enemy(id, p, maxi(3, int(pl.level)))
		if s == null:
			continue
		s.display_name = "Стрелок-испытатель"
		s.set_meta("no_loot", true)
		s.set_meta("ward_trial", kind)
		s.set_meta("fp_stance", "aggressive")
		s.apply_status("invuln", float(spec.dur) + PREP + 6.0)   # a tester is not a target: the trial is about holding
		if s.get("brain") != null:
			s.brain.hold(PREP)                                 # weapons down until the signal
		world.spawner.name_tag(s, Color(0.65, 0.88, 1.0))
		shooters.append(s)
	if shooters.is_empty():
		return false
	trial = {"kind": kind, "t": -PREP, "armed": false, "dur": float(spec.dur), "need": float(spec.need), "shooters": shooters,
		"abs0": float(BulletBarrier.absorbed_by.get(str(pl.actor_id), 0.0)), "pos": pl.global_position, "said": 0}
	stats.trials_started += 1
	Events.banner.emit(str(spec.title), "Огонь через %d с — поднимите барьер. Продержитесь %d с: барьеры должны поймать %d урона" % [int(PREP), int(spec.dur), int(spec.need)], Color(0.65, 0.88, 1.0))
	return true

## Progress of the running trial (0..1 of the needed absorption), -1 if none.
func trial_progress() -> float:
	var pl = _pl()
	if trial.is_empty() or pl == null:
		return -1.0
	return clampf((float(BulletBarrier.absorbed_by.get(str(pl.actor_id), 0.0)) - float(trial.abs0)) / maxf(1.0, float(trial.need)), 0.0, 1.0)

func _process(delta: float) -> void:
	var pl = _pl()
	if pl == null:
		return
	if trial.is_empty():
		if pending != "":
			_t += delta
			if _t >= 1.0:
				_t = 0.0
				if CityPeace.inst == null or not CityPeace.inst.in_peace_zone(pl.global_position):
					start_trial(pl, pending)
		return
	if not trial.has("kind"):
		trial = {}                       # never keep a half-written trial around
		return
	trial.t = float(trial.get("t", 0.0)) + delta
	if pl.global_position.distance_to(trial.pos) > LEASH:
		_finish(false, "вы покинули площадку")
		return
	if not bool(trial.get("armed", true)):
		if float(trial.t) < 0.0:
			return
		trial.armed = true
		Events.notify.emit("Испытание: огонь!", Color(1.0, 0.75, 0.45))
		for s in trial.get("shooters", []):
			if s != null and is_instance_valid(s) and not s.is_dead:
				s.add_aggro(pl, 600.0)
				if s.get("brain") != null and s.brain.has_method("_fp_on") and s.brain._fp_on():
					s.brain.fp.on_damaged(pl)                  # they know who they are shooting at
	var got := float(BulletBarrier.absorbed_by.get(str(pl.actor_id), 0.0)) - float(trial.abs0)
	if int(trial.t / 5.0) > int(trial.said):
		trial.said = int(trial.t / 5.0)
		Events.notify.emit("Испытание: %d с из %d · поймано %d / %d" % [int(trial.t), int(trial.dur), int(got), int(trial.need)], Color(0.65, 0.88, 1.0))
	if pl.is_dead or pl.hp < pl.max_hp * FAIL_HP:
		_finish(false, "вы не устояли под огнём")
	elif float(trial.t) >= float(trial.dur):
		if got >= float(trial.need):
			_finish(true, "")
		else:
			_finish(false, "барьеры поймали %d из %d" % [int(got), int(trial.need)])

func _finish(won: bool, why: String) -> void:
	var pl = _pl()
	var kind := str(trial.kind)
	var spec: Dictionary = TRIAL[kind]
	_clear_shooters()
	trial = {}
	if pl == null:
		return
	var d: CharData = pl.data
	if won:
		stats.trials_won += 1
		teach(d, str(spec.know), "испытание")
		DBWards.ward_of(d).pts = int(DBWards.ward_of(d).get("pts", 0)) + int(spec.pts)
		DBWards.add_xp(d, 400.0)
		d.knowledge["ward_trial_" + kind] = true
		Events.banner.emit("Испытание пройдено", "%s · +%d очков магии защиты" % [str(spec.won), int(spec.pts)], Color(0.65, 0.88, 1.0))
		Chronicle.record("trial", [pl], {"text": "%s выдержал(а) «%s»." % [d.name, str(spec.title)], "extra": {"school": "ward"}})
	else:
		stats.trials_failed += 1
		Events.banner.emit("Испытание провалено", why, Color(1.0, 0.55, 0.45))

func _clear_shooters() -> void:
	if trial.is_empty():
		return
	for s in trial.get("shooters", []):
		if s != null and is_instance_valid(s):
			VFX.burst(s.chest(), Color(0.65, 0.88, 1.0), 10, 0.25)
			s.queue_free()

## A tester never counts as a real kill or a real enemy for other systems.
static func is_tester(a) -> bool:
	return a != null and is_instance_valid(a) and a.has_meta("ward_trial")
