extends Node
## FACTIONS & RIFTS §13 / control check 15 — the mobile HUD at a phone
## resolution (run under xvfb at 2340×1080, a 19.5:9 smartphone in landscape;
## headless it checks the same logic without frames).
## Every tap goes through the real input path of an Android build:
## Input.parse_input_event(InputEventScreenTouch) in window pixels → the
## engine's touch→mouse emulation → the HUD / touch controls.
##  * HUD in the world: journal button, faction card, current event card,
##    tracked objective; nothing overlaps the touch buttons; tap targets are
##    big enough;
##  * a reputation notice; journal, «Моя группировка» and the events list open
##    by a tap — exactly one screen per tap;
##  * a town herald's dialog; the control-point capture strip;
##  * a rift ring: the context «interact» button appears only at the portal,
##    a tap on it moves the hero into the rift; inside the world cards hide;
##    an expedition's results screen;
##  * fog (standard mode): an enemy 12 m away stays clearly visible.
## Frames are saved to SHOTS_DIR. No real phone or emulator is involved.
## Prints FR_SHOTS_DONE pass=N fail=M.

func _ready() -> void:
	seed(7171)
	get_tree().root.theme = UITheme.make()
	SaveSys.delete_all()
	Chronicle.clear()
	Profile.new_character("Странник", "warrior", false, {"skin": 2, "hair": 2, "hair_color": 1, "beard": 1, "cloth": 2})
	Profile.world_seed = 717171
	Profile.current_era = 0
	Settings.cinematics = 0
	Settings.fog_enabled = true
	Settings.fog_level = 2
	var h := H.new()
	get_tree().root.add_child.call_deferred(h)
	Game.start("world")

class H:
	extends Node
	var pass_n := 0
	var fail_n := 0
	var dir := ""
	var render := false
	var w
	var pl
	var tc
	var notes: Array = []
	func ck(nm: String, ok: bool, extra := "") -> void:
		if ok:
			pass_n += 1
		else:
			fail_n += 1
		print("CHECK ", "OK   " if ok else "FAIL ", nm, ("  (" + extra + ")") if extra != "" else "")
	func wait(s: float) -> void:
		await get_tree().create_timer(s, true, false, true).timeout
	func shot(nm: String) -> void:
		if not render:
			return
		for i in 3:
			await RenderingServer.frame_post_draw
		var img: Image = get_viewport().get_texture().get_image()
		img.save_jpg(dir + "/" + nm + ".jpg", 0.82)
		print("SHOT ", nm, " ", img.get_size())
	func noted(sub: String) -> bool:
		for n in notes:
			if sub in n:
				return true
		return false
	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		render = DisplayServer.get_name() != "headless"
		dir = OS.get_environment("SHOTS_DIR")
		if dir == "":
			dir = "user://fr_shots"
		DirAccess.make_dir_recursive_absolute(dir)
		Events.notify.connect(func(t, _c = null): notes.append(str(t)))
		_run()

	## A finger tap at a canvas point, through the OS input path (window pixels).
	func touch(canvas_pos: Vector2, idx := 0) -> void:
		var win: Vector2 = get_viewport().get_final_transform() * canvas_pos
		var e := InputEventScreenTouch.new()
		e.index = idx
		e.position = win
		e.pressed = true
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await get_tree().physics_frame
		await get_tree().physics_frame
		var r := InputEventScreenTouch.new()
		r.index = idx
		r.position = win
		r.pressed = false
		Input.parse_input_event(r)
		Input.flush_buffered_events()
		await get_tree().process_frame
		await get_tree().process_frame
	func tap_ctrl(c: Control) -> void:
		await touch(c.get_global_rect().get_center())
	func put(p: Vector3) -> void:
		if w.dimension == "" and w.terrain and w.terrain.has_method("force_load_around"):
			w.terrain.force_load_around(p)
		p.y = w.ground_height(p) + 0.3 if w.dimension == "" else p.y
		pl.global_position = p
		pl.velocity = Vector3.ZERO
	func close_ui() -> void:
		for i in 5:
			if w.ui.top_name() != "":
				w.ui.close_top()
				await get_tree().process_frame
		await wait(0.2)
	func clear_foes(c: Vector3, r: float) -> void:
		for a in Game.actors_near(c, r):
			if a != pl and is_instance_valid(a) and not a.is_dead and Game.is_enemy(pl, a):
				a.queue_free()
	func journal_btn() -> Control:
		for b in w.hud.find_children("*", "Button", true, false):
			if str(b.get("kind")) == "journal":
				return b
		return null
	## Do two screen rects (canvas) overlap any visible touch button circle?
	func overlaps_touch(r: Rect2) -> String:
		if tc == null:
			return ""
		for nm in tc.buttons.keys():
			var b: Dictionary = tc.buttons[nm]
			if not b.get("visible", true):
				continue
			var p: Vector2 = b.pos
			var rad: float = float(b.r)
			var cx: float = clampf(p.x, r.position.x, r.end.x)
			var cy: float = clampf(p.y, r.position.y, r.end.y)
			if Vector2(cx, cy).distance_to(p) < rad:
				return nm
		return ""

	func _run() -> void:
		await wait(4.0)
		w = Game.world
		pl = w.player
		tc = w.touch
		pl.apply_status("invuln", 999999.0)
		pl.data.gold = 3000
		if tc:
			tc.visible = true
		var vp: Vector2 = get_viewport().get_visible_rect().size
		var win: Vector2 = Vector2(DisplayServer.window_get_size())
		print("window ", win, " canvas ", vp)
		ck("phone landscape canvas (aspect %.2f, window %dx%d)" % [vp.x / vp.y, int(win.x), int(win.y)], not render or vp.x / vp.y > 2.0)
		# ---------------------------------------------------------- state: member, tracked activity, an event
		w.factions.st["steel_lion"].trial_done = true
		w.factions.join("steel_lion")
		w.factions.add_rep("steel_lion", 60.0, "тест")
		var ea = w.sys("era_acts")
		var q: Dictionary = ea.start("monster_hunt")
		if not q.is_empty():
			w.quests.track(q.id)
		var e2 = w.sys("events2")
		var ev_ok := false
		if w.director != null:
			var wild: Vector3 = w.director._wild_pos(pl.global_position, 120.0, 200.0)
			if wild != Vector3.INF:
				w.director._start("meteor", wild)
				ev_ok = true
			w.director._t = -100000.0     # no further random events: their banners would skew the timing checks
		await wait(1.5)
		var hud = w.hud
		# under software rendering the first frames after loading can stall
		# (shader compilation): give the HUD up to 5 s to show the cards
		for i in 20:
			if hud.fac_card.visible and hud.event_card.visible:
				break
			await wait(0.25)
		ck("HUD: faction card shows organisation and rank", hud.fac_card.visible and "Стального Льва" in hud.fac_lbl.text and "Новобранец" in hud.fac_lbl.text, hud.fac_lbl.text)
		ck("HUD: current event card is shown", ev_ok and hud.event_card.visible, hud.event_lbl.text.replace("\n", " | "))
		ck("HUD: tracked objective pill", hud.objective_pill.visible, hud.objective_short.text)
		var jb := journal_btn()
		ck("HUD: journal button is on screen", jb != null and jb.is_visible_in_tree())
		# layout on a phone: cards and top buttons must not sit under the thumbs
		var bad: Array = []
		for c in [hud.fac_card, hud.event_card, hud.objective_pill, jb, hud.minimap]:
			if c != null and c.is_visible_in_tree():
				var o: String = overlaps_touch(c.get_global_rect())
				if o != "":
					bad.append("%s×%s" % [c.name, o])
		ck("…no HUD card overlaps a touch button", bad.is_empty(), str(bad))
		var small: Array = []
		if jb != null:
			for b in jb.get_parent().get_children():
				if b is Control and b.visible:
					# the canvas is 720 units tall; on a 6.5" 19.5:9 phone that is ≈ 72 mm,
					# so 1 unit ≈ 0.1 mm: 60 units ≈ 6 mm, a comfortable finger target
					var sz: Vector2 = (b as Control).get_global_rect().size
					if minf(sz.x, sz.y) < 60.0:
						small.append("%s %s" % [b.name, str(sz)])
		ck("…top buttons are finger-sized on a phone (≥ 6 mm)", small.is_empty(), str(small))
		ck("…context only: no interact button with nothing to use", tc == null or not tc.buttons.interact.visible or pl.interact_target != null)
		await shot("fr_01_hud_world")
		# ---------------------------------------------------------- reputation notice
		notes.clear()
		w.factions.add_rep("steel_lion", 15.0, "охота")
		await wait(0.4)
		ck("a reputation change shows a notice", noted("Стальн") or noted("епутац") or noted("+15"), str(notes))
		await shot("fr_02_rep_notice")
		# a tutorial tip waits while a centre banner is on screen
		await wait(3.2)
		Profile.hints_shown.erase("night")
		hud.hints._queue.clear()
		hud.hints._t = 0.0
		hud.hints.visible = false
		# start from an empty centre: earlier banners (the event, the reputation) are done
		hud._banner_queue.clear()
		hud._banner_t = 0.0
		Events.banner.emit("Проверка", "баннер в центре", Color(1, 1, 1))
		await wait(0.1)
		hud.hints.show_tip("night")
		await wait(0.8)
		var tip_during: bool = hud.hints.visible and "Наступила ночь" in hud.hints._label.text
		var waited := false
		for i in 40:
			await wait(0.25)
			if hud.hints.visible and "Наступила ночь" in hud.hints._label.text:
				waited = true
				break
		ck("a tutorial tip waits for the centre banner, then shows", not tip_during and waited, "during %s, shown %s, banner_t %.2f, queued %d, ui %s" % [str(tip_during), str(waited), hud._banner_t, hud._banner_queue.size(), w.ui.top_name()])
		var hb: Rect2 = hud.hints.get_global_rect()
		ck("…the tip lets taps through and does not cover the cards", hud.hints.mouse_filter == Control.MOUSE_FILTER_IGNORE and not hb.intersects(hud.fac_card.get_global_rect()) and not hb.intersects(hud.event_card.get_global_rect()), "tip %s card %s" % [str(hb), str(hud.fac_card.get_global_rect())])
		# ---------------------------------------------------------- taps
		await wait(1.5)
		if jb != null:
			await tap_ctrl(jb)
		await wait(0.4)
		ck("tap on the journal button opens the journal (one screen)", w.ui.top_name() == "journal" and w.ui.stack.size() == 1, "%s %d" % [w.ui.top_name(), w.ui.stack.size()])
		await shot("fr_03_journal")
		await close_ui()
		await tap_ctrl(hud.fac_card)
		await wait(0.4)
		ck("tap on the faction card opens «Моя группировка» (one screen)", w.ui.top_name() == "my_faction" and w.ui.stack.size() == 1, "%s %d" % [w.ui.top_name(), w.ui.stack.size()])
		await shot("fr_04_my_faction")
		await close_ui()
		# the meteor may already be over (its star elite slain by someone nearby):
		# then a time-bound event (a magic storm) gives the card something to list
		if not hud.event_card.visible:
			w.director._start("magic_storm", pl.global_position)
			for i in 16:
				if hud.event_card.visible:
					break
				await wait(0.25)
		await tap_ctrl(hud.event_card)
		await wait(0.4)
		ck("tap on the event card lists the current events (one dialog)", w.ui.top_name() == "dialog" and w.ui.stack.size() == 1, "%s %d" % [w.ui.top_name(), w.ui.stack.size()])
		await shot("fr_05_events")
		await close_ui()
		# ---------------------------------------------------------- herald
		var hn = null
		for sid in w.settlement_npcs:
			for n in w.settlement_npcs[sid]:
				if is_instance_valid(n) and n.has_meta("herald"):
					hn = n
		if hn != null:
			put(hn.global_position + Vector3(2.2, 0, 0.6))
			await wait(0.5)
			w.dialogs.open_npc(hn)
			await wait(0.4)
		ck("a town herald offers today's activities", hn != null and w.ui.top_name() == "dialog")
		await shot("fr_06_herald")
		await close_ui()
		# ---------------------------------------------------------- control point capture strip
		var cp: Dictionary = {}
		var best := INF
		for p in w.gen.pois:
			if p.type == "cp" and w.factions.points.has(p.id):
				var dd: float = Vector2(p.pos).distance_to(Vector2(pl.global_position.x, pl.global_position.z))
				if dd < best:
					best = dd
					cp = p
		var tr = w.sys("territory")
		if not cp.is_empty() and tr != null:
			var c := Vector3(cp.pos.x, 0, cp.pos.y)
			put(c + Vector3(28, 0, 0))
			var node = null
			for i in 25:
				await wait(0.2)
				node = w.poi_nodes.get(cp.id)
				if node != null and is_instance_valid(node):
					break
			await wait(1.0)
			var r: Dictionary = tr._r(cp.id)
			for a in Territory._alive(r.get("defenders", [])):
				a.die(pl)
			if node != null:
				put(node.global_position + Vector3(1.2, 0, 0))
			for i in 16:
				await wait(0.25)
				if float(r.get("progress", 0.0)) > 0.15:
					break
			ck("standing in a beaten point: the capture strip shows progress", hud.cap_box.visible and hud.cap_bar.visible and hud.cap_bar.value > 0.0, hud.cap_lbl.text)
			ck("…the capture strip does not overlap a touch button", overlaps_touch(hud.cap_box.get_global_rect()) == "", overlaps_touch(hud.cap_box.get_global_rect()))
			var hint_hit: bool = hud.hints.visible and hud.hints.get_global_rect().intersects(hud.cap_box.get_global_rect())
			ck("…nor sits under a tutorial hint", not hint_hit, "hint %s strip %s" % [str(hud.hints.get_global_rect()), str(hud.cap_box.get_global_rect())])
			await shot("fr_07_capture")
			put(c + Vector3(60, 0, 0))
			await wait(0.5)
		else:
			ck("standing in a beaten point: the capture strip shows progress", false, "no control point")
		# ---------------------------------------------------------- rift: context button → inside → results
		var wild2: Vector3 = w.director._wild_pos(pl.global_position, 160.0, 240.0)
		if wild2 == Vector3.INF:
			wild2 = pl.global_position + Vector3(220, 0, 0)
		put(wild2)
		await wait(2.0)
		clear_foes(pl.global_position, 70.0)
		var p0: Vector3 = pl.global_position + Vector3(14, 0, 0)
		var rift := Poi.create({"id": Game.new_uid("shot_rift"), "type": "rift", "pos": Vector2(p0.x, p0.z), "name": "Разлом", "data": {"rift_kind": "forgotten"}}, w)
		w.poi_root.add_child(rift)
		rift.global_position = Vector3(p0.x, w.ground_height(p0), p0.z)
		put(rift.global_position + Vector3(12, 0, 0))
		await wait(0.6)
		ck("away from the ring there is no interact button", tc == null or not tc.buttons.interact.visible, str(pl.interact_target))
		put(rift.global_position + Vector3(2.5, 0, 0))
		await wait(0.6)
		ck("at the ring the context button «Войти: …» appears", tc != null and tc.buttons.interact.visible and pl.interact_label().begins_with("Войти"), pl.interact_label())
		await shot("fr_08_portal_button")
		pl.statuses.erase("invuln")
		if tc != null:
			await touch(tc.buttons.interact.pos, 3)
		await wait(1.8)
		pl.apply_status("invuln", 999999.0)
		ck("a finger tap on it moves the hero into the rift", w.dimension == "forgotten", w.dimension)
		ck("…inside, the world cards (faction, events) are hidden", not hud.fac_card.visible and not hud.event_card.visible)
		await shot("fr_09_inside_rift")
		# the rift is cleared: loot picked up inside → back at the ring → results
		if w.dimension != "":
			var shard: Dictionary = ItemDB.create("chrono_shard", 0, 1)
			pl.data.inv.add(shard)
			w._track_rift_pick(pl, shard)
			pl.data.gold += 120
			w.dim_node.done = true
			w.dim_node.finish_and_leave()
			await wait(1.4)
		var rl: Array = Game.world_state.get("rift_log", [])
		ck("cleared and back: the «Итоги разлома» screen lists time, kills, gold and items", w.dimension == "" and w.ui.top_name() == "dialog" and rl.size() > 0 and int(rl[-1].gold) >= 120 and (rl[-1].items as Array).size() >= 1, str(rl.back() if rl.size() > 0 else {}))
		await shot("fr_10_rift_results")
		await close_ui()
		# ---------------------------------------------------------- fog: a foe 12 m away
		Settings.fog_enabled = true
		Settings.fog_level = 2
		var foe = w.spawner.spawn_enemy(DBEras.era(0).enemies[0], pl.global_position + pl.facing.normalized() * 12.0, 1)
		if foe != null:
			foe.apply_status("stun", 30.0)
		await wait(1.5)
		var env: Environment = w.env.environment
		var fog_ok: bool = not env.fog_enabled or env.fog_mode != Environment.FOG_MODE_DEPTH or env.fog_depth_begin > 14.0
		ck("fog (standard): an enemy 12 m away is inside the clear radius", fog_ok, "mode %d begin %.0f" % [env.fog_mode, env.fog_depth_begin])
		await shot("fr_11_fog_standard")
		print("FR_SHOTS_DONE pass=%d fail=%d" % [pass_n, fail_n])
		get_tree().quit()
