class_name QuestChains
extends Node
## FACTIONS & RIFTS §8 — the caravan chain branches by what happens on the road.
##  escort → ambush, and then one of:
##   * «предатель» — the caravan's own guard was paid by the bandits and turns
##     on the merchant and the hero;
##   * «раненый купец» — the merchant falls wounded instead of dying: bandage
##     him (talk) within 45 s or he bleeds out; bandaged, the caravan goes on;
##   * the thief grabs the cargo — caught on the spot it is returned; if he
##     escapes, a chase quest with a hidden search area and a time limit;
##     too slow → he sells the cargo to a fence in the nearest town: buy it
##     back, threaten the fence (his thugs fight), or hand him to the guards.

const WOUND_TIME := 45.0
const CHASE_TIME := 480.0

static var inst: QuestChains = null

var world
var wounded := {}           # actor_id -> {n, t, e}
var fences := {}            # qid -> fence NPC
var thugs := {}             # qid -> Array of thugs
var _t := 0.0

func setup(w) -> void:
	world = w
	inst = self
	if Game.mode != "world":
		return
	Events.actor_killed.connect(_on_killed)

func pl():
	return world.player

# ------------------------------------------------------------------ ambush variants
## Called by WorldDirector._ambush; returns the variant played.
func on_ambush(e: Dictionary, force := "") -> String:
	var v := force
	if v == "":
		var r := randf()
		v = "traitor" if r < 0.25 else ("wounded" if r < 0.6 else "thief")
	e.data.variant = v
	var leader = e.data.get("leader")
	match v:
		"traitor":
			var g = e.data.get("guard")
			if g != null and is_instance_valid(g) and not g.is_dead:
				g.team = "bandit"
				g.role = "enemy"
				g.display_name = "Предатель " + g.display_name
				if leader != null and is_instance_valid(leader):
					g.add_aggro(leader, 120.0)
				g.add_aggro(pl(), 300.0)
				Chronicle.record("betrayal", [g], {"pos_v3": g.global_position, "extra": {"who": g.display_name}})
				Events.banner.emit("Предательство!", "Охранник каравана заодно с бандитами — он нападает на купца!", Color(1.0, 0.45, 0.35))
		"wounded":
			if leader != null and is_instance_valid(leader):
				leader.set_meta("can_be_wounded", true)
	return v

func _process(delta: float) -> void:
	if Game.mode != "world" or world == null or pl() == null:
		return
	# merchants that may fall wounded instead of dying
	for a in Game.actors_near(pl().global_position, 160.0):
		if a.has_meta("can_be_wounded") and not a.is_dead and not a.has_meta("wounded") and a.hp < a.max_hp * 0.35:
			_wound(a)
	_t += delta
	if _t < 0.5:
		return
	var dt := _t
	_t = 0.0
	for id in wounded.keys():
		var w: Dictionary = wounded[id]
		var n = w.n
		if n == null or not is_instance_valid(n) or n.is_dead:
			wounded.erase(id)
			continue
		w.t = float(w.t) - dt
		n.move_input = Vector3.ZERO
		if w.t <= 0.0:
			wounded.erase(id)
			n.remove_meta("wounded")
			n.statuses.erase("invuln")
			n.die(null)
			Events.banner.emit("Купец истёк кровью", "Помощь не пришла вовремя.", Color(1.0, 0.45, 0.35))
	for qid in thugs.keys():
		var alive := 0
		for t in thugs[qid]:
			if is_instance_valid(t) and not t.is_dead:
				alive += 1
		if alive == 0:
			thugs.erase(qid)
			var f = fences.get(qid)
			var q: Dictionary = world.quests.by_id(qid)
			if not q.is_empty() and f != null and is_instance_valid(f):
				Events.notify.emit("«Ладно, ладно! Забирай!» — скупщик отдаёт краденое.", Color(0.8, 1.0, 0.7))
				_give_back(q, f)

func _wound(n) -> void:
	n.set_meta("wounded", true)
	n.remove_meta("can_be_wounded")
	n.hp = maxf(1.0, n.max_hp * 0.2)
	n.apply_status("invuln", 999.0)          # down on the ground: the bandits turn on the hero
	n.move_input = Vector3.ZERO
	if n.get("brain") != null:
		n.brain.goal = "idle"
		n.brain.path = []
	n.set_meta("talk_cb", bandage_dialog)
	wounded[str(n.actor_id)] = {"n": n, "t": WOUND_TIME}
	for a in Game.actors_near(n.global_position, 25.0):
		if not a.is_dead and Game.is_enemy(n, a):
			a.add_aggro(pl(), 60.0)
	Events.banner.emit("Купец ранен!", "Перевяжите его (поговорите с ним) за %d секунд, иначе он истечёт кровью." % int(WOUND_TIME), Color(1.0, 0.6, 0.35))

func bandage_dialog(n) -> void:
	world.ui.open("dialog", {"title": n.display_name, "text": "«Я ранен… кровь не останавливается…»", "options": [
		{"text": "Перевязать раны", "cb": func(): bandage(n)},
		{"text": "Уйти", "cb": func(): pass}]})

func bandage(n) -> bool:
	if n == null or not is_instance_valid(n) or n.is_dead or not n.has_meta("wounded"):
		return false
	wounded.erase(str(n.actor_id))
	n.remove_meta("wounded")
	n.remove_meta("talk_cb")
	n.statuses.erase("invuln")
	n.hp = n.max_hp * 0.6
	VFX.text(n.chest(), "Перевязан", Color(0.6, 1.0, 0.6))
	Audio.play_sfx("heal", n.global_position)
	Events.notify.emit("Вы перевязали купца — караван может продолжать путь.", Color(0.6, 1.0, 0.6))
	return true

func is_wounded(n) -> bool:
	return n != null and is_instance_valid(n) and n.has_meta("wounded")

# ------------------------------------------------------------------ thief chase → fence
## The escaped thief: a hidden search area around his hideout and a time limit.
func on_chase_started(q: Dictionary, thief: Dictionary, stolen: Dictionary) -> void:
	var pos: Array = thief.get("pos", [])
	q["time_left"] = CHASE_TIME
	q["chain"] = {"stage": "chase", "item": stolen.duplicate(true), "thief": str(thief.get("actor_id", ""))}
	if pos.size() >= 2:
		var o: Dictionary = q.objectives[0]
		o["area"] = [float(pos[0]) + randf_range(-25, 25), float(pos[1]) + randf_range(-25, 25), 70.0]
		o.erase("pos")
	q.desc += " Он прячется где-то в отмеченной области. Если не успеть, он сбудет добычу скупщику."

## The chase timed out: the cargo is now at a fence in the nearest town.
func on_timeout(q: Dictionary) -> bool:
	var ch: Dictionary = q.get("chain", {})
	if ch.get("stage", "") != "chase":
		return false
	var from: Vector3 = pl().global_position
	var rec: Dictionary = world.legends.record(ch.thief) if world.legends else {}
	if not rec.is_empty():
		from = Vector3(rec.pos[0], 0, rec.pos[1])
		# the thief no longer carries it
		if rec.data.size() > 0:
			var cd := CharData.new()
			cd.from_dict(rec.data)
			cd.inv.remove(int(ch.item.get("uid", -1)))
			rec.data = cd.to_dict()
	var town = _nearest_town(from)
	if town == null:
		return false
	ch.stage = "fence"
	ch.sid = town.id
	q.erase("time_left")
	for o in q.objectives:
		o.done = true
	q.objectives.append({"kind": "recover", "text": "Вернуть «%s» у скупщика в «%s»" % [ItemDB.display_name(ch.item), town.get("name", "городе")], "need": 1, "cur": 0, "done": false, "pos": [town.pos.x, town.pos.y]})
	q.desc = "Вор успел продать добычу скупщику краденого в «%s». Выкупите её, пригрозите скупщику или сдайте его страже." % town.get("name", "городе")
	Events.banner.emit("Вор сбыл добычу", "Груз теперь у скупщика в «%s»." % town.get("name", "городе"), Color(1.0, 0.7, 0.4))
	Events.quest_updated.emit(q)
	if world.settlement_npcs.has(town.id):
		world.settlement_npcs[town.id].append_array(spawn_fences(town))
	return true

func _nearest_town(from: Vector3):
	var best = null
	var bd := INF
	for s in world.gen.settlements:
		if not str(s.get("type", "")) in ["city", "town", "port", "village", "castle", "fort"]:
			continue
		var dd: float = Vector2(from.x, from.z).distance_to(s.pos)
		if dd < bd:
			bd = dd
			best = s
	return best

## Fences for the active chains whose town this is (called when a town is populated).
func spawn_fences(s: Dictionary) -> Array:
	var out: Array = []
	for q in world.quests.active():
		var ch: Dictionary = q.get("chain", {})
		if ch.get("stage", "") != "fence" or ch.get("sid", "") != s.id:
			continue
		if fences.has(q.id) and is_instance_valid(fences[q.id]):
			continue
		var c := Vector3(s.pos.x, 0, s.pos.y)
		var p := c + Vector3(-9.0, 0, 7.0)
		p.y = world.ground_height(p)
		var f = world.spawner.spawn_villager({"id": s.id, "owner": ""}, p, "villager")
		if f == null:
			continue
		f.display_name = "Скупщик краденого"
		f.home = p
		if f.has_meta("job"):
			f.remove_meta("job")
		f.set_meta("fence_qid", q.id)
		f.set_meta("talk_cb", fence_dialog)
		world.spawner.name_tag(f, Color(0.9, 0.7, 0.4))
		fences[q.id] = f
		out.append(f)
	return out

func fence_price(q: Dictionary) -> int:
	return int(ItemDB.value(q.chain.item) * 0.8) + 20 * (Profile.current_era + 1)

func fence_dialog(f) -> void:
	var q: Dictionary = world.quests.by_id(str(f.get_meta("fence_qid", "")))
	if q.is_empty() or q.state != "active":
		world.ui.open("dialog", {"title": f.display_name, "text": "«Ничего не знаю, ничего не видел»."})
		return
	var price := fence_price(q)
	var it_name := ItemDB.display_name(q.chain.item)
	var has_guards := false
	for a in Game.actors_near(f.global_position, 60.0):
		if a.get("role") == "guard" and not a.is_dead:
			has_guards = true
			break
	var opts: Array = [
		{"text": "Выкупить «%s» за %d" % [it_name, price], "cb": func(): buy_back(q, f), "disabled": pl().data.gold < price},
		{"text": "Пригрозить скупщику", "cb": func(): threaten(q, f)},
		{"text": "Сдать скупщика страже", "cb": func(): report(q, f), "disabled": not has_guards},
		{"text": "Уйти", "cb": func(): pass}]
	world.ui.open("dialog", {"title": f.display_name, "text": "«%s? Хорошая вещица. Досталась честно… почти. Хотите — продам»." % it_name, "options": opts})

func buy_back(q: Dictionary, f) -> bool:
	var price := fence_price(q)
	if pl().data.gold < price:
		return false
	pl().data.gold -= price
	_give_back(q, f)
	return true

func threaten(q: Dictionary, f) -> void:
	var era_d: Dictionary = DBEras.era(Profile.current_era)
	var bandits: Array = era_d.enemies.filter(func(x): return DBActors.ENEMIES[x].team == "bandit")
	if bandits.is_empty():
		_give_back(q, f)
		return
	var list: Array = []
	for i in 2:
		var p: Vector3 = f.global_position + Vector3(randf_range(-4, 4), 0, randf_range(3, 6))
		var t = world.spawner.spawn_enemy(bandits[randi() % bandits.size()], p, world.spawner.level_near_player(0))
		if t:
			t.display_name = "Громила скупщика"
			t.add_aggro(pl(), 120.0)
			list.append(t)
	thugs[q.id] = list
	Events.notify.emit("«Ребята, проводите гостя!» — громилы скупщика нападают.", Color(1.0, 0.55, 0.4))

func report(q: Dictionary, f) -> void:
	var owner_f: String = world.factions.settlement_owner(str(f.get("settlement_id")))
	if owner_f != "":
		world.factions.add_rep(owner_f, 10.0, "сдали скупщика")
	Events.notify.emit("Стража забирает скупщика; краденое возвращено вам.", Color(0.7, 1.0, 0.7))
	_give_back(q, f)
	f.queue_free()

func _give_back(q: Dictionary, f) -> void:
	var it: Dictionary = q.chain.item.duplicate(true)
	it.uid = ItemDB.next_uid()
	if not pl().data.inv.add(it):
		world.loot.spawn_drop(it, pl().global_position)
	q.chain.stage = "done"
	if f != null and is_instance_valid(f):
		f.remove_meta("talk_cb")
	world.quests.advance(q, "recover")

# ------------------------------------------------------------------ the thief killed: the cargo always drops
func _on_killed(victim, _killer) -> void:
	if victim == null or not is_instance_valid(victim) or world.quests == null:
		return
	# the kill also completes the chase quest (QuestSystem may handle it first),
	# so look through the finished quests as well
	for q in world.quests.quests + world.quests.done:
		var ch: Dictionary = q.get("chain", {})
		if ch.get("stage", "") == "chase" and ch.get("thief", "") == str(victim.actor_id):
			var uid := int(ch.item.get("uid", -1))
			if victim.data != null:
				victim.data.inv.remove(uid)
			world.loot.spawn_drop(ch.item.duplicate(true), victim.global_position + Vector3(0.8, 0, 0))
			ch.stage = "done"
			Events.notify.emit("Украденный груз выпал у вора — подберите его.", Color(0.8, 1.0, 0.7))
