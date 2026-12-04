class_name RelicHunters
extends Node
## FACTIONS & RIFTS §10 — relic hunters with a real inventory.
##  * every ruin hides a relic cache (re-filled every two days); the hero digs
##    it up by the touch button — or a relic hunter gets there first: hunters
##    walk to the nearest cache, dig for a few seconds and put the relic into
##    their own inventory (CharData, saved with their record);
##  * a hunter's finds can be bought (or the hero's rare finds sold to them);
##  * a slain hunter drops every relic he carried (other gear only sometimes).

const DIG_TIME := 6.0
const REFILL_DAYS := 2
const SEEK_R := 220.0

static var inst: RelicHunters = null

var world
var d := {}                 # {dug: {pid: day}, stats: {hero, hunters}}
var caches := {}            # pid -> EventObject
var digging := {}           # actor_id -> {pid, t}
var _t := 0.0

func setup(w) -> void:
	world = w
	inst = self
	if Game.mode != "world":
		return
	if not Game.world_state.has("relic_hunters"):
		Game.world_state["relic_hunters"] = {}
	d = Game.world_state.relic_hunters
	if not d.has("dug"):
		d["dug"] = {}
	if not d.has("stats"):
		d["stats"] = {"hero": 0, "hunters": 0}

func save_state() -> void:
	if Game.mode == "world":
		Game.world_state.relic_hunters = d

func pl():
	return world.player

static func is_relic(it: Dictionary) -> bool:
	return int(it.get("rarity", 0)) >= 2

func cache_ready(pid: String) -> bool:
	return Game.day() - int(d.dug.get(pid, -99)) >= REFILL_DAYS

# ------------------------------------------------------------------ caches at ruins
func _ensure_caches() -> void:
	for pid in world.poi_nodes.keys():
		var n = world.poi_nodes[pid]
		if n == null or not is_instance_valid(n) or n.type != "ruins":
			continue
		var c = caches.get(pid)
		if cache_ready(pid) and (c == null or not is_instance_valid(c)):
			var o := EventObject.new()
			o.kind = "item"
			o.label = "Раскопать тайник с реликвией"
			var id: String = pid
			o.on_use = func(a = null): dig(id, a if a != null else pl())
			n.add_child(o)
			o.global_position = n.global_position + Vector3(2.0, 0.05, 1.0)
			caches[pid] = o
	for pid in caches.keys():
		if not is_instance_valid(caches[pid]):
			caches.erase(pid)

func cache_pos(pid: String) -> Vector3:
	var c = caches.get(pid)
	return c.global_position if c != null and is_instance_valid(c) else Vector3.INF

## Dig up the relic of a ruin: the hero gets it into the bag, a hunter into his.
func dig(pid: String, who) -> Dictionary:
	if not cache_ready(pid) or who == null or not is_instance_valid(who):
		return {}
	var lvl: int = int(who.level)
	var it := {}
	for i in 6:
		it = ItemDB.random_for_era(Profile.current_era, lvl, "chest", 0.6)
		if is_relic(it):
			break
	if it.is_empty():
		return {}
	d.dug[pid] = Game.day()
	var c = caches.get(pid)
	if c != null and is_instance_valid(c):
		c.queue_free()
	caches.erase(pid)
	digging.erase(str(who.actor_id))
	var place: String = world.place_name(who.global_position)
	if who == pl():
		if not who.data.inv.add(it):
			world.loot.spawn_drop(it, who.global_position + Vector3(1, 0, 0))
		d.stats.hero = int(d.stats.get("hero", 0)) + 1
		Events.notify.emit("Вы раскопали реликвию: %s" % ItemDB.display_name(it), Color(1.0, 0.85, 0.45))
		Audio.play_sfx("chest_open", who.global_position)
	else:
		who.data.inv.add(it)
		if who.record.size() > 0:
			who.record.data = who.data.to_dict()
			who.record.rare_items = int(who.record.get("rare_items", 0)) + 1
		who.set_meta("relic_found", ItemDB.display_name(it))
		d.stats.hunters = int(d.stats.get("hunters", 0)) + 1
		if pl() and pl().global_position.distance_to(who.global_position) < 120.0:
			Events.notify.emit("%s раскопал(а) реликвию «%s» у руин — её можно перекупить или отобрать." % [who.display_name, ItemDB.display_name(it)], Color(1.0, 0.75, 0.4))
	Chronicle.record("item_found", [who], {"place": place, "extra": {"item": ItemDB.display_name(it), "rarity": int(it.get("rarity", 0))}})
	return it

# ------------------------------------------------------------------ hunters race for the caches
func hunters_near(p: Vector3, r: float) -> Array:
	var out: Array = []
	for a in Game.actors_near(p, r):
		if is_instance_valid(a) and not a.is_dead and a.get("relic_hunter") == true:
			out.append(a)
	return out

func _process(delta: float) -> void:
	if Game.mode != "world" or world == null or d.is_empty() or pl() == null or world.dimension != "":
		return
	_t += delta
	if _t < 1.0:
		return
	var dt := _t
	_t = 0.0
	_ensure_caches()
	for h in hunters_near(pl().global_position, SEEK_R):
		if h.get("brain") == null or h.brain.get("goal") in ["fight", "flee"] or h.get("yielding"):
			continue
		if float(h.combat_t) < 3.0:
			# attacked while digging: drop the shovel and let the brain answer
			if h.brain.goal == "hold":
				h.brain.goal = "idle"
				h.brain.think_t = 0.0
			continue
		var best := ""
		var bd := SEEK_R
		for pid in caches.keys():
			var cp := cache_pos(pid)
			if cp == Vector3.INF:
				continue
			var dd: float = h.global_position.distance_to(cp)
			if dd < bd:
				bd = dd
				best = pid
		if best == "":
			continue
		var key := str(h.actor_id)
		if bd < 3.0:
			var dg: Dictionary = digging.get(key, {"pid": best, "t": 0.0})
			if dg.pid != best:
				dg = {"pid": best, "t": 0.0}
			dg.t = float(dg.t) + dt
			digging[key] = dg
			h.move_input = Vector3.ZERO
			if h.brain.has_method("hold"):
				h.brain.hold(1.5)
			if h.has_method("start_action") and h.act.is_empty():
				h.start_action("work", 0.6, 0.35, {"anim": "overhead"})
			if float(dg.t) >= DIG_TIME:
				dig(best, h)
		else:
			digging.erase(key)
			if h.brain.has_method("walk_to") and (h.brain.goal != "travel" or h.brain.dest.distance_to(cache_pos(best)) > 1.5):
				h.brain.walk_to(cache_pos(best), 30.0)

# ------------------------------------------------------------------ trade
## Items a hunter carries that are not on him (his finds and spare gear).
func finds(n) -> Array:
	if n == null or n.data == null:
		return []
	return n.data.inv.items.duplicate()

func trade(n) -> void:
	var items := finds(n)
	world.ui.open("trade", {"title": "Находки охотника: " + n.display_name, "items": items, "price_mult": 1.3, "sell": true, "sell_mult": 0.5, "npc": n,
		"buy_cb": func(it): return buy(n, it),
		"sell_cb": func(it): sold(n, it)})

func buy(n, it: Dictionary) -> bool:
	var price := int(ItemDB.value(it) * 1.3)
	var pd: CharData = pl().data
	if pd.gold < price or pd.inv.is_full():
		return false
	var taken: Dictionary = n.data.inv.remove(int(it.get("uid", -1)))
	if taken.is_empty():
		return false
	pd.inv.add(taken)
	pd.gold -= price
	n.data.gold += price
	if n.record.size() > 0:
		n.record.data = n.data.to_dict()
	return true

func sold(n, it: Dictionary) -> void:
	n.data.inv.add(it.duplicate(true))
	n.data.gold = maxi(0, n.data.gold - int(ItemDB.value(it) * 0.5))
	if n.record.size() > 0:
		n.record.data = n.data.to_dict()

func talk_lines(n) -> String:
	var rel := 0
	for it in finds(n):
		if is_relic(it):
			rel += 1
	var t := "«Реликвий при мне: %d. " % rel
	if n.has_meta("relic_found"):
		t += "Последняя находка — «%s». " % str(n.get_meta("relic_found"))
	var best := ""
	var bd := INF
	for pid in caches.keys():
		var dd: float = n.global_position.distance_to(cache_pos(pid))
		if dd < bd:
			bd = dd
			best = pid
	if best != "":
		t += "Иду к руинам «%s» — там ещё не копали.»" % world.factions.points.get(best, {}).get("name", world.place_name(cache_pos(best)))
	else:
		t += "Ближайшие руины уже раскопаны.»"
	return t
