extends Node
## FACTIONS & RIFTS §8 + §10: dynamic caravan chains and relic hunters.
##  * relic caches at ruins: the hero digs one up; a relic hunter walks to
##    another and digs it first — the relic is really in his inventory; it can
##    be bought from him; slain, he drops every relic he carried;
##  * caravan ambush variants: a traitor guard; a wounded merchant (bandaged →
##    the caravan goes on, left alone → he bleeds out); the thief escapes →
##    a chase with a hidden area and a time limit → too slow: the cargo is at a
##    fence (buy back / threaten → his thugs fight); the thief caught → the
##    cargo drops.
## Prints CHAINS_DONE pass=N fail=M.

func _ready() -> void:
	seed(4141)
	get_tree().root.theme = UITheme.make()
	SaveSys.delete_all()
	Chronicle.clear()
	Profile.new_character("Странник", "warrior", false, {"skin": 1, "hair": 1, "hair_color": 1, "beard": 1, "cloth": 0})
	Profile.world_seed = 414141
	Profile.current_era = 0
	Settings.cinematics = 0
	var h := H.new()
	get_tree().root.add_child.call_deferred(h)
	Game.start("world")

class H:
	extends Node
	var pass_n := 0
	var fail_n := 0
	var notes: Array = []
	var w
	var pl
	var rh
	var qc
	func ck(nm: String, ok: bool, extra := "") -> void:
		if ok:
			pass_n += 1
		else:
			fail_n += 1
		print("CHECK ", "OK   " if ok else "FAIL ", nm, ("  (" + extra + ")") if extra != "" else "")
	func wait(s: float) -> void:
		await get_tree().create_timer(s, true, false, true).timeout
	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		Events.notify.connect(func(t, _c = null): notes.append(str(t)))
		Events.banner.connect(func(t, s, _c = null): notes.append(str(t) + " " + str(s)))
		_run()
	func noted(sub: String) -> bool:
		for n in notes:
			if sub in n:
				return true
		return false
	func put(p: Vector3) -> void:
		if w.terrain and w.terrain.has_method("force_load_around"):
			w.terrain.force_load_around(p)
		p.y = w.ground_height(p) + 0.3
		pl.global_position = p
		pl.velocity = Vector3.ZERO
	func close_ui() -> void:
		for i in 6:
			if w.ui.top_name() != "":
				w.ui.close_top()
				await get_tree().process_frame
	func ruins() -> Array:
		var out: Array = []
		var o := Vector2(pl.global_position.x, pl.global_position.z)
		for p in w.gen.pois:
			if p.type == "ruins":
				out.append(p)
		out.sort_custom(func(a, b): return Vector2(a.pos).distance_to(o) < Vector2(b.pos).distance_to(o))
		return out
	func caravan(variant: String) -> Dictionary:
		var p0: Vector3 = pl.global_position + Vector3(6, 0, 0)
		var q := {"id": "", "objectives": [{"pos": [p0.x + 200.0, p0.z], "from": [p0.x, p0.z]}]}
		w.director.start_caravan(q, true)
		var e: Dictionary = w.director.active_events()[-1]
		e.data.force_variant = variant
		w.director._ambush(e)
		return e
	func drop_with(base: String, c: Vector3, r: float) -> bool:
		for d in w.fx_root.get_children():
			if is_instance_valid(d) and d is ItemDrop and d.global_position.distance_to(c) < r and str(d.item.get("base", "")) == base:
				return true
		return false
	func wild() -> Vector3:
		return w.director._wild_or_ring(pl.global_position, 60.0, 120.0)

	func _run() -> void:
		await wait(4.0)
		w = Game.world
		pl = w.player
		rh = w.sys("relic_hunters")
		qc = w.sys("chains")
		pl.apply_status("invuln", 999999.0)
		pl.data.gold = 5000
		ck("relic hunters and quest chains are attached", rh != null and qc != null)
		var rs := ruins()
		ck("the world has ruins (%d)" % rs.size(), rs.size() >= 2)
		# ---------------------------------------------------------- 1. the hero digs a cache
		var R1: Dictionary = rs[0]
		put(Vector3(R1.pos.x + 6.0, 0, R1.pos.y))
		for i in 20:
			await wait(0.3)
			if rh.caches.has(R1.id):
				break
		ck("1) a relic cache waits at the ruins", rh.caches.has(R1.id) and is_instance_valid(rh.caches[R1.id]))
		var inv0: int = pl.data.inv.items.size()
		rh.caches[R1.id].interact(pl)
		await wait(0.3)
		var got := false
		for it in pl.data.inv.items:
			if RelicHunters.is_relic(it):
				got = true
		ck("…the hero digs up a relic into the bag", got and pl.data.inv.items.size() > inv0 and noted("Вы раскопали реликвию"))
		ck("…the cache is empty for now", not rh.cache_ready(R1.id) and not rh.caches.has(R1.id))
		# ---------------------------------------------------------- 2. a hunter gets there first
		var R2: Dictionary = rs[1]
		put(Vector3(R2.pos.x + 30.0, 0, R2.pos.y))
		for i in 20:
			await wait(0.3)
			if rh.caches.has(R2.id):
				break
		var cp: Vector3 = rh.cache_pos(R2.id)
		var rec: Dictionary = w.legends.new_record("Искатель Варн", {"level": 6, "archetype": "treasure", "class_id": "warrior", "relic_hunter": true})
		var hunter = w.spawner.spawn_bot(rec, cp + Vector3(-12, 0, 4))
		var d0: float = hunter.global_position.distance_to(cp)
		notes.clear()
		for i in 60:
			await wait(0.5)
			if not rh.cache_ready(R2.id):
				break
			# ruins have their own residents — keep the test about digging, not combat
			for a in Game.actors_near(cp, 40.0):
				if a != pl and a != hunter and not a.is_dead and Game.is_enemy(hunter, a):
					a.queue_free()
		var hfound := false
		for it in hunter.data.inv.items:
			if RelicHunters.is_relic(it):
				hfound = true
		ck("2) a relic hunter walks to the cache (%.0f m away) and digs it first" % d0, not rh.cache_ready(R2.id) and hfound and noted("раскопал(а) реликвию"))
		ck("…the relic is in his saved inventory (record)", rec.get("data", {}).size() > 0)
		# ---------------------------------------------------------- 3. talk and trade
		w.dialogs.open_npc(hunter)
		await wait(0.2)
		ck("3) talking: the hunter speaks of his finds and offers trade", w.ui.top_name() == "dialog")
		await close_ui()
		var relic: Dictionary = {}
		for it in hunter.data.inv.items:
			if RelicHunters.is_relic(it):
				relic = it
		rh.trade(hunter)
		await wait(0.2)
		ck("…his finds open in the trade window", w.ui.top_name() == "trade")
		await close_ui()
		var g0: int = pl.data.gold
		var hg0: int = hunter.data.gold
		var bought: bool = rh.buy(hunter, relic)
		var mine := false
		for it in pl.data.inv.items:
			if it.get("uid", -1) == relic.get("uid", -2):
				mine = true
		var his := false
		for it in hunter.data.inv.items:
			if it.get("uid", -1) == relic.get("uid", -2):
				his = true
		ck("…bought: gold to the hunter, the relic leaves his bag for ours", bought and pl.data.gold < g0 and hunter.data.gold > hg0 and mine and not his)
		# ---------------------------------------------------------- 4. a slain hunter drops his relics
		var r2 := {}
		for i in 6:
			r2 = ItemDB.random_for_era(0, 6, "chest", 0.9)
			if RelicHunters.is_relic(r2):
				break
		hunter.data.inv.add(r2)
		var hp: Vector3 = hunter.global_position
		hunter.die(pl)
		await wait(0.5)
		ck("4) a slain hunter drops every relic he carried", drop_with(str(r2.base), hp, 6.0))
		# ---------------------------------------------------------- 5. caravan: traitor
		put(wild())
		await wait(0.8)
		notes.clear()
		var e1 := caravan("traitor")
		var g = e1.data.guard
		ck("5) ambush variant «предатель»: the guard turns on the merchant", e1.data.variant == "traitor" and g.team == "bandit" and Game.is_enemy(g, e1.data.leader) and Game.is_enemy(g, pl) and noted("Предательство"))
		ck("…and no thief in this variant", e1.data.thief == null)
		for a in e1.actors:
			if is_instance_valid(a) and a != e1.data.leader and not a.is_dead:
				a.queue_free()
		e1.data.leader.queue_free()
		await wait(0.6)
		# ---------------------------------------------------------- 6. caravan: wounded merchant
		notes.clear()
		var e2 := caravan("wounded")
		var ld = e2.data.leader
		ld.hp = ld.max_hp * 0.3
		await wait(0.4)
		ck("6) ambush variant «раненый купец»: he falls wounded instead of dying", qc.is_wounded(ld) and not ld.is_dead and noted("Купец ранен"))
		var p_w: Vector3 = ld.global_position
		await wait(1.5)
		ck("…the caravan waits for him", ld.global_position.distance_to(p_w) < 1.0)
		w.dialogs.open_npc(ld)
		await wait(0.2)
		ck("…talking offers «Перевязать раны»", w.ui.top_name() == "dialog")
		await close_ui()
		ck("…bandaged: he is back on his feet", qc.bandage(ld) and not qc.is_wounded(ld) and ld.hp >= ld.max_hp * 0.55)
		for a in e2.actors:
			if is_instance_valid(a) and not a.is_dead:
				a.queue_free()
		await wait(0.4)
		notes.clear()
		var e3 := caravan("wounded")
		var ld3 = e3.data.leader
		ld3.hp = ld3.max_hp * 0.3
		await wait(0.4)
		qc.wounded[str(ld3.actor_id)].t = 0.3
		await wait(1.5)
		ck("…left without help, he bleeds out and the caravan is lost", ld3.is_dead and noted("истёк кровью") and not e3 in w.director.active_events())
		for a in e3.actors:
			if is_instance_valid(a) and not a.is_dead:
				a.queue_free()
		# ---------------------------------------------------------- 7. thief escapes → chase → fence (buy back)
		put(wild())
		await wait(0.8)
		notes.clear()
		var e4 := caravan("thief")
		var th = e4.data.thief
		ck("7) ambush variant «вор»: he grabs the cargo and runs", th != null and is_instance_valid(th) and not e4.data.stolen.is_empty())
		var stolen: Dictionary = e4.data.stolen.duplicate(true)
		put(th.global_position + Vector3(90, 0, 0))
		var q: Dictionary = {}
		for i in 20:
			await wait(0.3)
			for x in w.quests.active():
				if x.title == "Погоня за вором":
					q = x
			if not q.is_empty():
				break
		ck("…he escapes: a chase quest with a hidden search area and a time limit", not q.is_empty() and q.has("time_left") and q.objectives[0].has("area") and not q.objectives[0].has("pos"))
		q.tracked = true
		for x in w.quests.active():
			if x != q:
				x.tracked = false
		ck("…the minimap shows the search circle", w.quest_area() > 0.0)
		q.time_left = 0.6
		await wait(1.5)
		ck("…too slow: the cargo went to a fence — the quest goes on", q.state == "active" and q.chain.stage == "fence" and w.quests.current_obj(q).get("kind", "") == "recover" and noted("Вор сбыл добычу"))
		var town = null
		for s in w.gen.settlements:
			if s.id == q.chain.sid:
				town = s
		put(Vector3(town.pos.x + 4.0, 0, town.pos.y + 4.0))
		var fence = null
		for i in 30:
			await wait(0.3)
			for a in Game.actors_near(pl.global_position, 70.0):
				if str(a.get_meta("fence_qid", "")) == q.id:
					fence = a
			if fence != null:
				break
		ck("…a fence in «%s» has it" % town.get("name", "?"), fence != null)
		w.dialogs.open_npc(fence)
		await wait(0.2)
		ck("…his dialog: buy back / threaten / guards", w.ui.top_name() == "dialog")
		await close_ui()
		var g1: int = pl.data.gold
		var price_bb: int = qc.fence_price(q)
		var bb_ok: bool = qc.buy_back(q, fence)
		await wait(0.3)
		var back := false
		for it in pl.data.inv.items:
			if it.get("base", "") == stolen.base:
				back = true
		# the price is paid and the finished quest pays its own reward in the same
		# step, so the purse is g1 − price + reward (it may well grow)
		var g_expect: int = g1 - price_bb + int(q.get("reward", {}).get("gold", 0))
		ck("…bought back: the cargo is ours, the quest is done", bb_ok and back and pl.data.gold == g_expect and q.state == "done",
			"bought=%s back=%s gold %d→%d (expected %d: price %d, reward %d) state=%s base=%s" % [str(bb_ok), str(back), g1, pl.data.gold, g_expect, price_bb, int(q.get("reward", {}).get("gold", 0)), str(q.state), str(stolen.get("base", "-"))])
		# ---------------------------------------------------------- 8. fence threatened → thugs
		put(wild())
		await wait(0.6)
		var e5 := caravan("thief")
		var th5 = e5.data.thief
		put(th5.global_position + Vector3(90, 0, 0))
		var q5: Dictionary = {}
		for i in 20:
			await wait(0.3)
			for x in w.quests.active():
				if x.title == "Погоня за вором" and x != q:
					q5 = x
			if not q5.is_empty():
				break
		q5.time_left = 0.6
		await wait(1.5)
		var town5 = null
		for s in w.gen.settlements:
			if s.id == q5.chain.sid:
				town5 = s
		put(Vector3(town5.pos.x + 4.0, 0, town5.pos.y + 4.0))
		var f5 = null
		for i in 30:
			await wait(0.3)
			for a in Game.actors_near(pl.global_position, 70.0):
				if str(a.get_meta("fence_qid", "")) == q5.get("id", "-"):
					f5 = a
			if f5 != null:
				break
		notes.clear()
		qc.threaten(q5, f5)
		var th_list: Array = qc.thugs.get(q5.id, [])
		ck("8) threatening the fence: his thugs attack", th_list.size() == 2 and Game.is_enemy(pl, th_list[0]))
		for t in th_list:
			t.die(pl)
		await wait(1.2)
		ck("…thugs beaten: he hands the cargo over, the quest is done", q5.state == "done" and noted("скупщик отдаёт краденое"))
		# ---------------------------------------------------------- 9. the escaped thief caught
		put(wild())
		await wait(0.6)
		var trec: Dictionary = w.legends.new_record("Вор Кель", {"level": 4, "archetype": "opportunist", "class_id": "warrior"})
		var tbot = w.spawner.spawn_bot(trec, pl.global_position + Vector3(8, 0, 0))
		var loot := ItemDB.random_for_era(0, 5, "elite")
		tbot.data.inv.add(loot)
		trec.pos = [tbot.global_position.x, tbot.global_position.z]
		w.quests.start_thief_chase({"display_name": trec.name, "actor_id": trec.id, "pos": trec.pos}, loot)
		var q9: Dictionary = {}
		for x in w.quests.active():
			if x.get("chain", {}).get("thief", "") == trec.id:
				q9 = x
		var tp: Vector3 = tbot.global_position
		tbot.die(pl)
		await wait(0.8)
		ck("9) the thief caught: the cargo always drops and the chase is done", drop_with(str(loot.base), tp, 6.0) and q9.get("state", "") == "done")
		# ---------------------------------------------------------- 10. save
		var ok_save: bool = SaveSys.save_game()
		var ws: Dictionary = SaveSys.load_world_state(0)
		ck("10) dug caches are in the save", ok_save and ws.get("relic_hunters", {}).get("dug", {}).has(R1.id) and ws.get("relic_hunters", {}).get("dug", {}).has(R2.id))
		print("CHAINS_DONE pass=%d fail=%d" % [pass_n, fail_n])
		get_tree().quit()
