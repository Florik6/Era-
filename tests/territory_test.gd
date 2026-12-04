extends Node
## FACTIONS & RIFTS §7 + control checks 11–12: control points in the living world.
##  * approaching a faction point brings out its garrison; they are peaceful
##    until the hero steps into the ring, then fight; capture is blocked
##    while they live;
##  * capture → hold phase with a counter-attack wave; leaving the zone for
##    too long breaks it; a held point gets an allied garrison, pays a daily
##    income and gives a combat bonus;
##  * the former owner sends a real squad to retake it; a contender bot near
##    the fight takes a side; beaten off → «удержана»; undefended → the point
##    changes owner (control check 11);
##  * the held-points limit blocks a new capture until one is abandoned;
##  * the HUD strip shows defenders / capture / hold / attack;
##  * the state is in the save; an older save keeps the points it owned.
## Prints TERRITORY_DONE pass=N fail=M.

func _ready() -> void:
	seed(8181)
	get_tree().root.theme = UITheme.make()
	SaveSys.delete_all()
	Chronicle.clear()
	Profile.new_character("Комендант", "warrior", false, {"skin": 1, "hair": 1, "hair_color": 1, "beard": 1, "cloth": 0})
	Profile.world_seed = 818181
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
	var tr
	var fs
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
	func cps() -> Array:
		var out: Array = []
		for p in w.gen.pois:
			if p.type == "cp" and fs.points.has(p.id):
				out.append(p)
		var o := Vector2(pl.global_position.x, pl.global_position.z)
		out.sort_custom(func(a, b): return Vector2(a.pos).distance_to(o) < Vector2(b.pos).distance_to(o))
		return out
	func node_of(pid: String):
		var n = w.poi_nodes.get(pid)
		return n if n != null and is_instance_valid(n) else null
	func go_to(p: Dictionary, off: Vector3) -> Node3D:
		var c := Vector3(p.pos.x, 0, p.pos.y)
		put(c + off)
		for i in 20:
			await wait(0.2)
			if node_of(p.id) != null:
				break
		return node_of(p.id)
	func hud_text() -> String:
		var h = w.hud
		return str(h.cap_lbl.text) if h.cap_box.visible else ""

	func _run() -> void:
		await wait(4.0)
		w = Game.world
		pl = w.player
		fs = w.factions
		tr = w.sys("territory")
		pl.apply_status("invuln", 999999.0)
		ck("territory subsystem is attached", tr != null and Territory.inst == tr)
		var all := cps()
		ck("the era has control points (%d)" % all.size(), all.size() >= 4)
		if tr == null or all.size() < 4:
			print("TERRITORY_DONE pass=%d fail=%d" % [pass_n, fail_n])
			get_tree().quit()
			return
		var f1: String = fs.list()[0]
		var P: Dictionary = all[0]
		fs.points[P.id].owner = f1
		var c := Vector3(P.pos.x, 0, P.pos.y)
		# ---------------------------------------------------------- 1. garrison on approach
		var poi = await go_to(P, Vector3(30, 0, 0))
		await wait(1.0)
		var r: Dictionary = tr._r(P.id)
		var defs: Array = Territory._alive(r.defenders)
		ck("1) approaching a «%s» point brings out its garrison (%d)" % [DBEras.faction(f1).name, defs.size()], poi != null and defs.size() >= 3)
		ck("…the garrison is peaceful while the hero stays outside the ring", not defs.is_empty() and not Game.is_enemy(pl, defs[0]))
		ck("…HUD: «Защитники»", "Защитники" in hud_text(), hud_text())
		var rep0: float = fs.rep(f1)
		put(poi.global_position + Vector3(1.5, 0, 0))
		await wait(2.0)
		ck("…stepping into the ring is an attack: they fight, the owner is angered", Game.is_enemy(pl, defs[0]) and fs.rep(f1) < rep0 and noted("защитники вступают в бой"))
		ck("…capture is blocked while they live (progress %.2f)" % r.progress, r.progress == 0.0)
		# ---------------------------------------------------------- 2. capture → hold
		for a in Territory._alive(r.defenders):
			a.die(pl)
		await wait(1.0)
		var p1: float = r.progress
		ck("2) garrison beaten: capture progresses (%.2f)" % p1, p1 > 0.0 and r.phase == "assault")
		ck("…HUD: «Захват N%»", "Захват" in hud_text(), hud_text())
		for i in 120:
			await wait(0.25)
			if r.phase == "hold":
				break
			if i % 8 == 7:
				var hs: Array = []
				for a in Game.actors_near(poi.global_position, 9.0):
					if not a.is_dead and a != pl and Game.is_enemy(pl, a):
						hs.append("%s(%s)" % [a.display_name, a.team])
				print("  hold-wait: phase=%s prog=%.2f dist=%.1f ts=%.2f hostile=%s" % [r.phase, r.progress, pl.global_position.distance_to(poi.global_position), Engine.time_scale, str(hs)])
		ck("…then the HOLD phase starts with a counter-attack wave (%d)" % Territory._alive(r.wave).size(), r.phase == "hold" and Territory._alive(r.wave).size() >= 3 and noted("Удержите точку"))
		ck("…the wave is hostile and comes at the ring", Territory._alive(r.wave).size() > 0 and Game.is_enemy(pl, Territory._alive(r.wave)[0]))
		await wait(0.6)
		ck("…HUD: «Удержание N/30 с»", "Удержание" in hud_text(), hud_text())
		# ---------------------------------------------------------- 3. leaving breaks it
		put(poi.global_position + Vector3(20, 0, 0))
		await wait(0.6)
		r.out_t = Territory.OUT_MAX - 0.3
		await wait(1.2)
		ck("3) leaving the zone for too long breaks the capture", r.phase == "" and r.progress == 0.0 and noted("захват сорван") and int(tr.d.stats.broken) >= 1)
		ck("…the wave stays on as the new garrison", Territory._alive(r.defenders).size() >= 1)
		# ---------------------------------------------------------- 4. capture for real
		for a in Territory._alive(r.defenders) + Territory._alive(r.wave):
			a.die(pl)
		put(poi.global_position + Vector3(1.0, 0, 0))
		for i in 60:
			await wait(0.25)
			if r.phase == "hold":
				break
			# a stray beast or bandit of the random world near the ring rightly
			# pauses the capture (rule checked in 1–2); clear them for this step
			var stray: Array = []
			for a in Game.actors_near(poi.global_position, 10.0):
				if not a.is_dead and a != pl and Game.is_enemy(pl, a):
					stray.append("%s(%s)" % [a.display_name, a.team])
					a.die(pl)
			if i % 8 == 7 or not stray.is_empty():
				print("  cap-wait: phase=%s prog=%.2f dist=%.1f stray=%s" % [r.phase, r.progress, pl.global_position.distance_to(poi.global_position), str(stray)])
		for a in Territory._alive(r.wave):
			a.die(pl)
		r.hold_t = Territory.HOLD_TIME - 0.4
		for i in 20:
			await wait(0.25)
			for a in Territory._alive(r.wave):
				if a.global_position.distance_to(poi.global_position) < 12.0:
					a.die(pl)
			if fs.point_owner(P.id) == "player":
				break
		ck("4) held to the end: the point is captured", fs.point_owner(P.id) == "player" and P.id in tr.held() and noted("Точка захвачена"))
		await wait(1.0)
		var hn: Array = []
		for a in Game.actors_near(poi.global_position, 30.0):
			if not a.is_dead and a != pl and Game.is_enemy(pl, a) and a.has_meta("cp_wave"):
				hn.append("%s/%s/%s" % [a.display_name, a.team, str(a.get_meta("cp_wave", "-"))])
		ck("…what is left of the counter-attack retreats (hostile near: %s)" % str(hn), hn.is_empty())
		var gar: Array = Territory._alive(r.garrison)
		ck("…an allied garrison takes it (%d)" % gar.size(), gar.size() >= 2 and gar[0].team == "player" and not Game.is_enemy(pl, gar[0]))
		var bonus: Dictionary = fs.player_bonus()
		ck("…it gives a combat bonus %s" % str(bonus), float(bonus.xp) + float(bonus.dmg) + float(bonus.armor) > 0.0)
		var g0: int = pl.data.gold
		tr.d.last_day = Game.day() - 1
		await wait(0.8)
		ck("…and a daily income (+%d gold)" % (pl.data.gold - g0), pl.data.gold > g0 and noted("Доход с территорий"))
		ck("…HUD: «Ваша точка · гарнизон»", "Ваша точка" in hud_text(), hud_text())
		# ---------------------------------------------------------- 5. retake + a bot takes a side
		var rec: Dictionary = w.legends.new_record("Странник Ольг", {"level": 6, "archetype": "aggressive", "class_id": "warrior"})
		var bot = w.spawner.spawn_bot(rec, poi.global_position + Vector3(-25, 0, 6))
		notes.clear()
		tr.start_retake(P.id)
		await wait(0.3)
		var att: Array = Territory._alive(r.retake)
		ck("5) the former owner sends a squad to retake it (%d)" % att.size(), att.size() >= 4 and att[0].global_position.distance_to(poi.global_position) > 20.0 and noted("Атака на вашу точку"))
		ck("…they are hostile to the hero and the garrison", not att.is_empty() and Game.is_enemy(pl, att[0]) and not gar.is_empty() and Game.is_enemy(gar[0], att[0]))
		await wait(0.4)
		ck("…HUD: «Атака на вашу точку»", "Атака" in hud_text() or "захватывают" in hud_text(), hud_text())
		for i in 12:
			await wait(0.5)
			if is_instance_valid(bot) and bot.has_meta("cp_side"):
				break
		var side: String = str(bot.get_meta("cp_side", "")) if is_instance_valid(bot) else ""
		ck("…a contender bot nearby joins the fight (side: %s) (control check 12)" % side, side != "" and ((side == "hero" and not att.is_empty() and Game.is_enemy(bot, att[0])) or (side == "enemy" and Game.is_enemy(bot, pl))))
		var bpos0: Vector3 = bot.global_position if is_instance_valid(bot) else Vector3.ZERO
		await wait(3.0)
		ck("…and moves towards the point", is_instance_valid(bot) and bot.global_position.distance_to(poi.global_position) < bpos0.distance_to(poi.global_position) - 1.0)
		for a in Territory._alive(r.retake):
			a.die(pl)
		await wait(1.0)
		ck("…beaten off: «Точка удержана»", fs.point_owner(P.id) == "player" and noted("Точка удержана") and int(tr.d.stats.defended) >= 1)
		# ---------------------------------------------------------- 6. undefended → owner changes
		notes.clear()
		tr.start_retake(P.id)
		await wait(0.3)
		put(poi.global_position + Vector3(40, 0, 0))
		for a in Territory._alive(r.garrison):
			a.die(null)
		if is_instance_valid(bot):
			bot.queue_free()
		for a in Territory._alive(r.retake):
			a.global_position = poi.global_position + Vector3(randf_range(-2, 2), 0.5, randf_range(-2, 2))
		r.retake_hold = Territory.RETAKE_HOLD - 1.0
		for i in 12:
			await wait(0.5)
			if fs.point_owner(P.id) != "player":
				break
		var nowner: String = fs.point_owner(P.id)
		ck("6) an undefended point is retaken: owner «%s» (control check 11)" % tr.owner_name(nowner), nowner != "player" and not P.id in tr.held() and noted("Точка потеряна") and int(tr.d.stats.lost) >= 1)
		await wait(0.4)
		ck("…the flag shows the new owner", poi._label != null and tr.owner_name(nowner) in poi._label.text or DBEras.faction(nowner).get("name", "Ничья") in poi._label.text, poi._label.text.replace("\n", " | "))
		# ---------------------------------------------------------- 7. far away: settled without the hero
		var Q: Dictionary = all[1]
		fs.points[Q.id].owner = "player"
		tr.d.held[Q.id] = {"prev": f1, "retake_t": 999.0, "day": Game.day()}
		var st0: int = int(tr.d.stats.defended) + int(tr.d.stats.lost)
		tr.start_retake(Q.id)
		ck("7) a retake far from the hero is settled by the garrison alone", int(tr.d.stats.defended) + int(tr.d.stats.lost) == st0 + 1 and Territory._alive(tr._r(Q.id).retake).is_empty())
		# ---------------------------------------------------------- 8. limit
		for k in [all[1], all[2], all[3]]:
			fs.points[k.id].owner = "player"
			tr.d.held[k.id] = {"prev": f1, "retake_t": 999.0, "day": Game.day()}
		ck("8) the held-points limit is %d (no organization)" % tr.limit(), tr.limit() == 2 and tr.held().size() >= tr.limit())
		# the lost point P: beat its new garrison and stand in the ring
		put(poi.global_position + Vector3(30, 0, 0))
		await wait(0.6)
		for a in Territory._alive(r.defenders) + Territory._alive(r.wave) + Territory._alive(r.retake):
			a.die(pl)
		r.spawned = true
		notes.clear()
		put(poi.global_position + Vector3(1.0, 0, 0))
		await wait(2.0)
		ck("…at the limit a new capture does not start", r.progress == 0.0 and noted("Предел удерживаемых точек"))
		ck("…HUD: «Предел точек»", "Предел" in hud_text(), hud_text())
		while tr.held().size() >= tr.limit():
			tr.abandon(tr.held()[0])
		# wandering bandits of the world also block a capture: clear them
		for a in Game.actors_near(poi.global_position, 12.0):
			if not a.is_dead and a != pl and Game.is_enemy(pl, a):
				a.die(pl)
		await wait(2.0)
		ck("…a point abandoned to free a slot → the capture starts (%.2f)" % r.progress, r.progress > 0.0 and noted("Вы оставили точку"))
		# ---------------------------------------------------------- 9. info dialog and «Моя группировка»
		tr.info_dialog(poi)
		await wait(0.2)
		ck("9) the point window explains capture, hold and benefits", w.ui.top_name() == "dialog")
		w.ui.close_top()
		await wait(0.1)
		var scr = w.ui.open("my_faction")
		await wait(0.2)
		var txt := ""
		if scr != null:
			for nd in scr.find_children("*", "", true, false):
				if nd is Label or nd is RichTextLabel or nd is Button:
					txt += str(nd.text) + " | "
		ck("…«Моя группировка» lists the held points with «Оставить»", "Удерживаемые точки" in txt and "Оставить" in txt, txt.substr(0, 200))
		w.ui.close_top()
		# ---------------------------------------------------------- 10. save + old save
		var ok_save: bool = SaveSys.save_game()
		var ws: Dictionary = SaveSys.load_world_state(0)
		var held_saved: Dictionary = ws.get("territory", {}).get("held", {})
		ck("10) saved: held points and statistics are in the save", ok_save and held_saved.size() == tr.d.held.size() and int(ws.get("territory", {}).get("stats", {}).get("captured", 0)) >= 1)
		var keep: Dictionary = tr.d
		Game.world_state.erase("territory")
		fs.points[all[3].id].owner = "player"
		tr.setup(w)
		ck("…an older save without this state keeps the points it owned", tr.d.held.has(all[3].id))
		print("TERRITORY_DONE pass=%d fail=%d" % [pass_n, fail_n])
		get_tree().quit()
