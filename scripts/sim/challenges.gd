class_name Challenges
extends Node
## FACTIONS & RIFTS §11 — rare trials. An arbiter in every town offers five
## trials, each a separate arena with its own rules (ChallengeRun):
##  * Испытание Чемпиона — a duel with the era's champion, no potions, 3 minutes;
##  * Арена Пяти Волн — five growing waves, the last one led by an elite;
##  * Проклятая Сокровищница — cursed chests: every one opened feeds the curse
##    and wakes guardians; a single cleansing seal; leave whenever you dare;
##  * Разлом Выживания — 90 seconds in a shrinking safe zone under endless spawns;
##  * Испытание Мастера — three masters in a row, weapon only (no magic, no potions).
## Requirements (level, weapon mastery), one rewarded attempt per trial a day,
## records, first-win titles; a win counts as a heroic deed for promotion.

const DEFS := {
	"champion": {"name": "Испытание Чемпиона", "desc": "Поединок с чемпионом эпохи. Зелья запрещены, на бой — 3 минуты.", "lvl": 4, "rules": ["no_potions"], "radius": 22.0, "gold": 90, "title": "Победитель чемпиона"},
	"waves": {"name": "Арена Пяти Волн", "desc": "Пять волн врагов, каждая сильнее прежней; пятую ведёт элитный боец.", "lvl": 3, "rules": [], "radius": 30.0, "gold": 70, "title": "Гладиатор пяти волн"},
	"vault": {"name": "Проклятая Сокровищница", "desc": "Пять проклятых сундуков. Каждый открытый усиливает проклятие и будит стражей. Печать очищения — одна. Уйти можно в любой момент.", "lvl": 6, "rules": ["curse"], "radius": 26.0, "gold": 40, "title": "Взломщик проклятий"},
	"survival": {"name": "Разлом Выживания", "desc": "Продержитесь 90 секунд: враги приходят без конца, безопасный круг сжимается.", "lvl": 6, "rules": ["shrinking"], "radius": 32.0, "gold": 110, "title": "Выживший в разломе"},
	"master": {"name": "Испытание Мастера", "desc": "Три мастера подряд — клинок, стрела и боевая магия. Только оружие: магия и зелья запрещены. Нужна мастерская владения оружием (уровень 3).", "lvl": 8, "rules": ["no_magic", "no_potions"], "radius": 24.0, "gold": 150, "title": "Мастер оружия", "mastery": 3},
}
const ORDER := ["waves", "champion", "vault", "survival", "master"]
const ARBITER_TYPES := ["city", "town", "port", "castle", "fort"]

static var inst: Challenges = null

var world
var d := {}

func setup(w) -> void:
	world = w
	inst = self
	if Game.mode != "world":
		return
	if not Game.world_state.has("challenges"):
		Game.world_state["challenges"] = {}
	d = Game.world_state.challenges
	for k in ["rec", "last_day"]:
		if not d.has(k):
			d[k] = {}
	# towns populated before this subsystem was ready get their arbiter now
	for sid in world.settlement_npcs.keys():
		var s = world._settlement(sid)
		if s != null:
			world.settlement_npcs[sid].append_array(spawn_arbiter(s))

func save_state() -> void:
	if Game.mode == "world":
		Game.world_state.challenges = d

func rec(id: String) -> Dictionary:
	if not d.rec.has(id):
		d.rec[id] = {"wins": 0, "tries": 0, "best": 0}
	return d.rec[id]

# ------------------------------------------------------------------ arbiter
func spawn_arbiter(s: Dictionary) -> Array:
	if Game.mode != "world" or not str(s.get("type", "")) in ARBITER_TYPES:
		return []
	var c := Vector3(s.pos.x, 0, s.pos.y)
	var a := float(hash(s.id + "arb") % 628) / 100.0
	var p := c + Vector3(cos(a), 0, sin(a)) * 11.0
	p.y = world.ground_height(p)
	var n = world.spawner.spawn_villager({"id": s.id, "owner": world.factions.settlement_owner(s.id) if world.factions else ""}, p, "villager")
	if n == null:
		return []
	n.set_meta("arbiter", true)
	n.set_meta("talk_cb", arbiter_dialog)
	n.home = p
	if n.has_meta("job"):
		n.remove_meta("job")
	n.display_name = "%s · Арбитр испытаний" % n.display_name
	world.spawner.name_tag(n, Color(1.0, 0.8, 0.35))
	return [n]

func markers() -> Array:
	var out: Array = []
	for sid in world.settlement_npcs:
		for n in world.settlement_npcs[sid]:
			if is_instance_valid(n) and not n.is_dead and n.has_meta("arbiter"):
				out.append({"pos": Vector2(n.global_position.x, n.global_position.z), "kind": "arbiter", "name": "Арбитр испытаний", "color": Color(1.0, 0.8, 0.35)})
	return out

## {ok, reason} — can the hero enter trial `id` now?
func can_start(id: String) -> Dictionary:
	var df: Dictionary = DEFS.get(id, {})
	if df.is_empty():
		return {"ok": false, "reason": "Нет такого испытания."}
	var pl = world.player
	if world.dimension != "":
		return {"ok": false, "reason": "Сначала вернитесь в мир."}
	if pl.level < int(df.lvl):
		return {"ok": false, "reason": "Нужен уровень %d." % int(df.lvl)}
	if df.has("mastery"):
		var cat: String = pl.weapon_cat()
		if cat == "" or pl.data.mastery_level(cat) < int(df.mastery):
			return {"ok": false, "reason": "Нужно владение оружием в руке на уровне %d (сейчас %d)." % [int(df.mastery), pl.data.mastery_level(cat) if cat != "" else 0]}
	if int(d.last_day.get(id, -99)) == Game.day():
		return {"ok": false, "reason": "Сегодня вы уже проходили это испытание — приходите завтра."}
	return {"ok": true, "reason": ""}

func arbiter_dialog(n = null) -> void:
	var lines: Array = []
	var opts: Array = []
	for id in ORDER:
		var df: Dictionary = DEFS[id]
		var r := rec(id)
		var cs := can_start(id)
		lines.append("[b]%s[/b] — %s\n   [color=#aaaaaa]Уровень %d · побед %d · рекорд %s[/color]%s" % [df.name, df.desc, int(df.lvl), int(r.wins), _best_text(id, int(r.best)),
			("" if cs.ok else "\n   [color=#ff8a7a]%s[/color]" % cs.reason)])
		var tid: String = id
		opts.append({"text": df.name, "cb": func(): start(tid), "disabled": not cs.ok})
	opts.append({"text": "Уйти", "cb": func(): pass})
	world.ui.open("dialog", {"title": "Арбитр испытаний", "text": "Испытания проходят на отдельных аренах со своими правилами. Награда — раз в день за каждое; первая победа приносит титул.\n\n" + "\n".join(lines),
		"portrait_color": Color(1.0, 0.8, 0.35), "options": opts})

static func _best_text(id: String, best: int) -> String:
	if best <= 0:
		return "—"
	match id:
		"waves": return "волна %d/5" % best
		"vault": return "сундуков %d/5" % best
		"survival": return "%d с" % best
		"master": return "мастеров %d/3" % best
	return "победа"

func start(id: String) -> bool:
	var cs := can_start(id)
	if not cs.ok:
		Events.notify.emit(cs.reason, Color(1.0, 0.6, 0.4))
		return false
	if world.ui and world.ui.top_name() != "":
		world.ui.close_top()
	d.last_day[id] = Game.day()
	rec(id).tries = int(rec(id).tries) + 1
	world.enter_dimension("challenge", {"challenge": id, "return_pos": world.player.global_position})
	return world.dimension == "challenge"

# ------------------------------------------------------------------ results
## Called by ChallengeRun when the trial ends. `score` = waves / chests / seconds / masters.
func on_result(id: String, success: bool, score: int) -> void:
	var df: Dictionary = DEFS.get(id, {})
	var r := rec(id)
	r.best = maxi(int(r.best), score)
	if not success:
		Events.notify.emit("«%s»: испытание провалено (%s)." % [df.get("name", id), _best_text(id, score)], Color(1.0, 0.55, 0.4))
		return
	r.wins = int(r.wins) + 1
	var first: bool = int(r.wins) == 1
	var pl = world.player
	var era := Profile.current_era
	var gold := int(df.get("gold", 60)) * (1 + era) * (2 if first else 1)
	if id == "vault":
		gold *= maxi(1, score)
	pl.data.gold += gold
	var xp: int = 120 * (1 + era) + 40 * int(pl.level)
	if pl.has_method("gain_xp"):
		pl.gain_xp(xp)
	if id == "master":
		var cat: String = pl.weapon_cat()
		if cat != "":
			pl.gain_mastery(cat, 60.0)
	Chronicle.record("challenge_won", [pl], {"extra": {"trial": df.get("name", id)}})
	if first:
		Profile.unlock("trial_" + id)
		Events.banner.emit("Титул: «%s»" % df.get("title", ""), "Первая победа в испытании «%s»" % df.get("name", id), Color(1.0, 0.85, 0.35))
	# a won trial is a heroic deed for promotion in an organization
	if FactionOps.inst != null and FactionOps.inst.world == world:
		FactionOps.inst.d.deeds["trial"] = int(FactionOps.inst.d.deeds.get("trial", 0)) + 1
		var m: String = world.factions.member_of()
		if m != "":
			world.factions.add_rep(m, 15.0, "победа в испытании")
	Events.notify.emit("Награда за «%s»: +%d золота, +%d опыта" % [df.get("name", id), gold, xp], Color(1.0, 0.85, 0.4))
