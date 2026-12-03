extends Node
## LEGENDARY ARTS — HOTFIX 0.16.1 «learnt but not usable».
## The path of a real player, driven by TAPS (InputEventScreenTouch through
## the engine's input pipeline: GUI buttons get the emulated click, the HUD
## gets the touch), not by direct calls:
##   an existing 0.16.0 save (arts learnt, spells fill every cell, no panel)
##   → load → HUD «menu» → Пауза «Персонаж» → «Способности» →
##   «ЛЕГЕНДАРНЫЕ ТЕХНИКИ» → category → «НАЗНАЧИТЬ НА ПАНЕЛЬ» → cell →
##   back to the world → tap the HUD skill button → animation, VFX, effect,
##   mana, cool-down → save, restart (scene reload + profile from disk) →
##   still learnt and assigned → tap again.
## Then the same for a ranged art, a summon, a defence, a teleport, the
## avatar and the wound treatment (Hardcore medical menu), the refusal
## messages, and ALL 100: registry, learning, the list, assignment through
## the menu, a HUD tap, mana, cool-down, animation, VFX, a real effect, save.
## Prints USABLE_DONE.

const OLD := ["lt_spiral_core", "lt_black_spark", "lt_shadow_double", "lt_flesh_mend", "lt_phase_step", "lt_absolute_rune", "lt_astral_emperor"]

func _ready() -> void:
	seed(9191)
	get_tree().root.theme = UITheme.make()
	SaveSys.delete_all()
	Chronicle.clear()
	Profile.new_character("Хранитель техник", "mage", false, {"skin": 1, "hair": 1, "hair_color": 1, "beard": 1, "cloth": 0})
	TechKnow.debug_master_all(Profile.char)
	Profile.world_seed = 9191
	Profile.current_era = 0
	Profile.difficulty = "hardcore"
	Settings.cinematics = 0
	# an existing 0.16.0 save: the arts were learnt and paid for, the starting
	# spells fill all three cells, the file has no «Техники» panel
	var d: CharData = Profile.char
	d.level = 40
	for s in ["air", "fire", "lightning", "dark", "necro", "heal", "spacetime", "light", "earth"]:
		d.learn_school(s)
		d.schools[s].lvl = 20
	for id in OLD:
		d.techniques.append(id)
	var pd := Profile.to_dict()
	(pd.char as Dictionary).erase("arts_slots")
	pd.char["ab_page"] = 0
	pd["_version"] = 3
	SaveSys.write_json(SaveSys.PROFILE, pd)
	var pts_before := DBTechniques.art_points(d)
	# the game starts from that file
	SaveSys.load_profile()
	var h := H.new()
	h.process_mode = Node.PROCESS_MODE_ALWAYS
	h.pts_before = pts_before
	get_tree().root.add_child.call_deferred(h)
	Game.start("world")

class H:
	extends Node
	var pass_n := 0
	var fail_n := 0
	var dummies: Array = []
	var pts_before := 0
	var shots := OS.get_environment("USABLE_SHOTS")
	var mid_shot := ""
	var mid_at := -1.0          # seconds after the tap for the mid-act picture (default: cast + 0.35)

	func ck(nm: String, ok: bool, extra := "") -> void:
		if ok:
			pass_n += 1
		else:
			fail_n += 1
		print("CHECK ", "OK   " if ok else "FAIL ", nm, ("  (" + extra + ")") if extra != "" else "")

	func _ready() -> void:
		_run()

	func frames(n: int) -> void:
		for i in n:
			await get_tree().process_frame

	func wait(s: float) -> void:
		await get_tree().create_timer(s, true, false, false).timeout

	# ------------------------------------------------------------ fingers
	## A finger tap: the touch event (the HUD reads it) and the click Android
	## emulates from it for the GUI (emulate_mouse_from_touch = true), pushed
	## into the viewport like the OS input is.
	func tap(pos: Vector2) -> void:
		var vp := get_viewport()
		var e := InputEventScreenTouch.new()
		e.index = 0
		e.position = pos
		e.pressed = true
		vp.push_input(e, true)
		var m := InputEventMouseButton.new()
		m.button_index = MOUSE_BUTTON_LEFT
		m.position = pos
		m.global_position = pos
		m.pressed = true
		m.button_mask = MOUSE_BUTTON_MASK_LEFT
		vp.push_input(m, true)
		await frames(2)
		var r := InputEventScreenTouch.new()
		r.index = 0
		r.position = pos
		r.pressed = false
		vp.push_input(r, true)
		var mr := InputEventMouseButton.new()
		mr.button_index = MOUSE_BUTTON_LEFT
		mr.position = pos
		mr.global_position = pos
		mr.pressed = false
		vp.push_input(mr, true)
		await frames(3)

	## The finger scrolls the list to the control, then taps its centre.
	func tap_control(c: Control) -> bool:
		if c == null or not is_instance_valid(c) or not c.is_visible_in_tree():
			return false
		var p := c.get_parent()
		while p != null:
			if p is ScrollContainer:
				(p as ScrollContainer).ensure_control_visible(c)
				break
			p = p.get_parent()
		await frames(3)
		await tap(c.get_global_rect().get_center())
		return true

	func button_with(root: Node, part: String) -> Button:
		if root == null:
			return null
		for b in root.find_children("*", "Button", true, false):
			if b.is_visible_in_tree() and str(b.text).contains(part):
				return b
		return null

	func top() -> Control:
		var ui = Game.world.ui
		return ui.stack.back() if not ui.stack.is_empty() else null

	func touch() -> Node:
		return Game.world.touch

	## Tap the HUD skill button of cell `i` (0–3) like a finger would.
	func tap_skill(i: int) -> bool:
		var tc = touch()
		var nm := "skill%d" % (i + 1)
		await frames(2)
		if not tc.buttons[nm].visible:
			return false
		await tap(tc.buttons[nm].pos)
		return true

	func close_all_ui() -> void:
		# the close cross of each screen, like the player does
		var guard := 0
		while Game.ui_is_open() and guard < 8:
			guard += 1
			var s := top()
			var x := button_with(s, "×")
			if x != null:
				await tap_control(x)
			else:
				Game.world.ui.close_top()
			await frames(4)

	# ------------------------------------------------------------ world helpers
	func clear_dummies() -> void:
		for dm in dummies:
			if is_instance_valid(dm) and not dm.is_dead:
				AbilityExec.despawn(dm)
		dummies.clear()

	func spawn_dummies(n: int, dist := 6.0) -> Array:
		var pl = Game.player
		clear_dummies()
		for i in n:
			var p: Vector3 = pl.global_position + pl.facing * dist + pl.facing.cross(Vector3.UP) * (float(i) - (n - 1) * 0.5) * 1.6
			var m = Game.world.spawner.spawn_enemy("bandit", p, 6)
			if m:
				m.max_hp = 6000.0
				m.hp = 6000.0
				m.team = "bandit"
				m.apply_status("root", 9999.0)
				if m.get("brain") != null and m.brain.has_method("shutdown"):
					m.brain.shutdown()
				m.brain = null
				m.move_input = Vector3.ZERO
				dummies.append(m)
		return dummies

	func dummy_hp() -> float:
		var s := 0.0
		for dm in dummies:
			if is_instance_valid(dm) and not dm.is_dead:
				s += dm.hp
		return s

	func reset_player(pl) -> void:
		pl.skill_cd.clear()
		pl.act = {}
		pl.max_mana = 4000.0
		pl.mana = pl.max_mana
		pl.stamina = pl.max_stamina
		for k in ["exhausted", "silenced", "root", "stasis", "astral_drained", "crimson_fatigue", "art_suppressed", "art_holding", "stun"]:
			pl.statuses.erase(k)
		# what an earlier art left on the hero (a regeneration, a bond, a buff) must
		# not be credited to the next one: every art starts from a clean hero
		for k in pl.statuses.keys():
			if k != "invuln":            # the test hero stays invulnerable, as set at the start
				pl.statuses.erase(k)
		pl.hp = pl.max_hp
		pl.shield_hp = 0.0
		if Hardcore.inst != null:
			Hardcore.inst.list().clear()
		var wt = Game.world.weather if Game.world != null else null
		if wt != null:
			wt.auto_cycle = false
			if wt.current != "clear":
				wt.set_weather("clear", 9999.0)
		pl.mana_delay_t = 0.0
		AbilityExec._high_until.clear()
		ArtsFX.end_avatar(pl, "")

	func fx_count() -> int:
		return Game.world.fx_root.get_child_count()

	## VFX made during an act: nodes added under the fx root (even short flashes
	## gone by the second snapshot) and spell-VFX calls that reached the particle
	## manager (pooled particles add no node).
	var fx_spawned := 0
	var _fx_root_seen = null
	func _on_fx_child(_n) -> void:
		fx_spawned += 1
	func watch_fx() -> void:
		var r = Game.world.fx_root
		if r != _fx_root_seen and is_instance_valid(r):
			r.child_entered_tree.connect(_on_fx_child)
			_fx_root_seen = r
	## Standing objects a technique puts into the world (walls, portals, mazes,
	## wards, domes, crowns, constructs, orbs).
	## The standing objects of arts (walls, portals, mazes, wards, domes, crowns,
	## constructs, spheres) by instance: a NEW one counts even when an older one
	## vanishes at the same moment.
	func art_objects() -> Array:
		var out: Array = []
		for ch in Game.world.fx_root.get_children():
			if ch is ArtsFX.ArtWall or ch is ArtsFX.PortalPair or ch is ArtsFX.Maze or ch is ArtsFX.Ward or ch is ArtsFX.Barrier \
				or ch is ArtsFX.Crown or ch is ArtsFX.Construct or ch is ArtsFX.Orb:
				out.append(ch.get_instance_id())
		return out

	func new_objs(a: Dictionary, b: Dictionary) -> bool:
		return (b.objs as Array).any(func(x): return not x in (a.objs as Array))

	## Stone walls and prisons left by the previous art would block the line of
	## sight to the next art's targets: they crumble (the game's own way) first.
	func clear_art_leftovers() -> void:
		for st in StoneStructure.live.duplicate():
			if is_instance_valid(st):
				st.crumble()
		# an open mirror portal would carry the next art's targets 30 m away:
		# it closes the way it does when its time runs out
		for ch in Game.world.fx_root.get_children():
			if ch is ArtsFX.PortalPair:
				ch.life = 0.0
		# wild foes wandering in (a golem, a deserter) would hit the hero and their
		# statuses would be credited to the art: the test spot is an empty arena
		var pl = Game.player
		for a in Game.actors_near(pl.global_position, 45.0):
			if a != pl and not a in dummies and not a.is_dead and Game.is_enemy(pl, a):
				AbilityExec.despawn(a)

	var spawn_pos: Array = []
	var dmg_log: Array = []
	func _on_dmg(t, amount: float, src, dtype: String) -> void:
		if t in dummies and dmg_log.size() < 12:
			dmg_log.append("%.0f %s from %s" % [amount, dtype, str(src.get("display_name") if src != null and is_instance_valid(src) else "null")])
	func construct_diag(pl) -> String:
		var out: Array = ["facing %s" % str(pl.facing.snapped(Vector3.ONE * 0.01)), "dummies at spawn %s" % str(spawn_pos)]
		for ch in Game.world.fx_root.get_children():
			if ch is ArtsFX.Construct:
				out.append("construct pos %s vel %s dist %.1f dead %s" % [str(ch.global_position.snapped(Vector3.ONE * 0.1)), str(ch.vel.snapped(Vector3.ONE * 0.1)), ch.dist, str(ch.dead)])
		for dm in dummies:
			if is_instance_valid(dm):
				out.append("dummy %s hp %.0f" % [str(dm.global_position.snapped(Vector3.ONE * 0.1)), dm.hp])
		return "; ".join(out)

	## What stands on the line in front of the hero (a construct ends on it).
	func path_diag(pl) -> String:
		var sp := Combat.space()
		if sp == null:
			return "no space"
		var from: Vector3 = pl.global_position + pl.facing * 1.5 + Vector3(0, 1.4, 0)
		var r := sp.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + pl.facing * 10.0, Actor.LAYER_WORLD | Actor.LAYER_DESTRUCT))
		if r.is_empty():
			return "clear 10 m; pos %s; %s" % [str(pl.global_position), construct_diag(pl)]
		return "blocked at %.1f m by %s (%s); pos %s" % [from.distance_to(r.position), str(r.collider.name), r.collider.get_class(), str(pl.global_position)]

	## Why an art showed no effect (printed only for a failure).
	func diag(pl, e: Dictionary) -> String:
		var parts: Array = []
		for dm in dummies:
			if not is_instance_valid(dm):
				parts.append("dummy freed")
				continue
			var to: Vector3 = dm.global_position - pl.global_position
			parts.append("d=%.1f dead=%s grid=%s los=%s ang=%.0f" % [to.length(), str(dm.is_dead), str(Game.actors_near(dm.global_position, 1.0).has(dm)),
				str(Combat.line_of_sight(pl.chest(), dm.chest())), rad_to_deg(pl.facing.angle_to(Vector3(to.x, 0, to.z).normalized()))])
		var tgt = ArtsFX._target(pl, pl.facing, 12.0, 45.0)
		return "paused=%s ui=%s dead=%s hp=%.0f/%.0f st=%s target=%s act=%s stones=%d %s" % [str(get_tree().paused), str(Game.ui_is_open()), str(pl.is_dead), pl.hp, pl.max_hp, str(pl.statuses.keys()), str(tgt != null), str(pl.act.get("name", "")), StoneStructure.live.size(), "; ".join(parts)]

	## Hardcore wounds as one number: severity, bleeding and healing progress.
	func wounds_sig() -> float:
		var v := 0.0
		if Hardcore.inst != null:
			for x in Hardcore.inst.list():
				v += float(x.sev) * 100.0 + float(x.bleed) * 10.0 - float(x.get("heal", 0.0))
		return v

	## Where the hero's newest wound came from (not counted as an art effect).
	func wound_from() -> String:
		if Hardcore.inst == null or Hardcore.inst.list().is_empty():
			return "?"
		var x: Dictionary = Hardcore.inst.list()[-1]
		return "%s %s «%s»" % [str(x.get("zone", "")), str(x.get("type", "")), str(x.get("src", x.get("cause", "")))]

	func svfx_sum() -> int:
		if VFX.mgr() == null:
			return 0
		var n := 0
		for k in SpellVFX.counts:
			n += int(SpellVFX.counts[k])
		return n

	func snap() -> Dictionary:
		var st := {}
		for dm in dummies:
			if is_instance_valid(dm):
				for k in dm.statuses:
					st[str(dm.actor_id) + "|" + k] = float(dm.statuses[k].get("t", 0.0))
		var pl = Game.player
		var pst := {}
		for k in pl.statuses:
			pst[k] = float(pl.statuses[k].get("t", 0.0))
		return {"hp": dummy_hp(), "st": st, "pst": pst, "summons": AbilityExec.world_summons(), "terrain": StoneStructure.spawned, "pos": pl.global_position,
			"zones": Game.world.zones.size(), "shield": pl.shield_hp, "php": pl.hp, "fx": fx_count(), "art": int(ArtsFX.stats.runs),
			"blinks": int(Motion.stats.blinks), "marks": ArtsFX.marks.size(), "stam": pl.stamina, "av": ArtsFX.avatar_of(pl) != null,
			"spawned": fx_spawned, "svfx": svfx_sum(), "objs": art_objects(), "inj": wounds_sig(), "max_hp": float(pl.max_hp),
			"recalled": int(ArtsFX.stats.recalled)}

	const COST_STATUSES := ["exhausted", "crimson_fatigue", "legend_fatigue", "astral_drained"]

	func changed(a: Dictionary, b: Dictionary) -> bool:
		var new_st := false
		for k in b.st:
			if not a.st.has(k) or float(b.st[k]) > float(a.st[k]) + 0.05:
				new_st = true
		for k in b.pst:
			if k in COST_STATUSES:
				continue          # the price of an art (exhaustion, fatigue) is not its effect
			if not a.pst.has(k) or float(b.pst[k]) > float(a.pst[k]) + 0.05:
				new_st = true
		for k in a.pst:
			if not b.pst.has(k) and k == "slow":
				new_st = true
		# a heal must beat what the body regains by itself (1 % of max hp)
		var healed: bool = b.php > a.php + maxf(1.0, float(a.max_hp) * 0.01)
		# a summon counts when one APPEARS (one from an earlier art expiring is not this art's work)
		return b.hp < a.hp - 0.5 or new_st or b.summons > a.summons or b.recalled > a.recalled or b.terrain != a.terrain or b.pos.distance_to(a.pos) > 0.8 \
			or b.zones != a.zones or b.shield != a.shield or healed or b.blinks != a.blinks or b.marks != a.marks \
			or b.stam > a.stam + 5.0 or b.av != a.av or new_objs(a, b) or float(b.inj) < float(a.inj) - 0.01

	## What changed between two snapshots, in words (for the per-art report line).
	func what_changed(a: Dictionary, b: Dictionary) -> Array:
		var out: Array = []
		if b.hp < a.hp - 0.5:
			out.append("урон %.0f" % (a.hp - b.hp))
		var sts: Array = []
		for k in b.st:
			if not a.st.has(k) or float(b.st[k]) > float(a.st[k]) + 0.05:
				var nm := str(k).get_slice("|", 1)
				if not nm in sts:
					sts.append(nm)
		if not sts.is_empty():
			out.append("статус цели " + ",".join(sts))
		var psts: Array = []
		for k in b.pst:
			if not a.pst.has(k) or float(b.pst[k]) > float(a.pst[k]) + 0.05:
				psts.append(str(k) + (" (цена)" if k in COST_STATUSES else ""))
		if a.pst.has("slow") and not b.pst.has("slow"):
			psts.append("-slow")
		if not psts.is_empty():
			out.append("статус героя " + ",".join(psts))
		if b.summons > a.summons:
			out.append("призыв +%d" % (b.summons - a.summons))
		if b.recalled > a.recalled:
			out.append("призванные отозваны к герою (%d)" % (b.recalled - a.recalled))
		if b.terrain != a.terrain:
			out.append("камень/ландшафт")
		if b.blinks != a.blinks:
			out.append("телепорт")
		elif b.pos.distance_to(a.pos) > 0.8:
			out.append("перемещение %.1f м" % b.pos.distance_to(a.pos))
		if b.zones != a.zones:
			out.append("зона")
		if b.shield != a.shield:
			out.append("щит")
		if b.php > a.php + maxf(1.0, float(a.max_hp) * 0.01):
			out.append("лечение +%.0f" % (b.php - a.php))
		if b.marks != a.marks:
			out.append("метка")
		if b.stam > a.stam + 5.0:
			out.append("выносливость +%.0f" % (b.stam - a.stam))
		if b.av != a.av:
			out.append("аватар")
		if new_objs(a, b):
			out.append("объект техники")
		if float(b.inj) < float(a.inj) - 0.01:
			out.append("рана вылечена")
		elif float(b.inj) > float(a.inj) + 0.01:
			out.append("(герой ранен: %s)" % wound_from())
		return out

	## One HUD use of the art in cell `cell`: tap, then watch the act (animation),
	## the art runs (VFX), mana and cool-down; returns the facts.
	func hud_use(id: String, cell: int, settle := 1.6) -> Dictionary:
		var pl = Game.player
		var e: Dictionary = DBAbilities.get_ab(id)
		watch_fx()
		var s0 := snap()
		var m0: float = pl.mana
		var tapped := await tap_skill(cell)
		var anim := ""
		var runs0 := int(ArtsFX.stats.runs) + int(AbilityExec.stats.casts)
		for i in 12:
			if not pl.act.is_empty() and str(pl.act.get("data", {}).get("ab", "")) == id:
				anim = str(pl.act.data.get("anim", ""))
				break
			await get_tree().physics_frame
		var cd_started: bool = pl.skill_cd.has(id)
		var m1: float = pl.mana
		var total_wait: float = AbilityExec.cast_time(pl, e) + settle + (1.4 if int(e.get("pos", 0)) == 10 else 0.0)
		# a snapshot in the middle of the act (short effects: a 1.5 s pocket, a
		# flash of a portal) and, with screenshots on, the picture of it
		var t1: float = minf(AbilityExec.cast_time(pl, e) + 0.35 if mid_at < 0.0 else mid_at, total_wait)
		mid_at = -1.0
		# the world is sampled every 0.25 s through the act: a short effect (a 1.5 s
		# pocket, a flash of a portal) is seen even when the act started late
		var samples: Array = []
		var tt := 0.0
		var shot_done := false
		while tt < total_wait - 0.01:
			var step := minf(0.25, total_wait - tt)
			if not shot_done and tt + step >= t1:
				step = maxf(0.0, t1 - tt)
			await wait(step)
			tt += step
			samples.append(snap())
			if not shot_done and tt >= t1 - 0.001:
				shot_done = true
				if mid_shot != "" and shots != "":
					await shot(mid_shot)
					mid_shot = ""
		var s1 := snap()
		var s_mid: Dictionary = samples[samples.size() / 2] if not samples.is_empty() else s1
		var eff_any := changed(s0, s1)
		var what_all: Array = what_changed(s0, s1)
		for sm in samples:
			if changed(s0, sm):
				eff_any = true
			what_all = _merge(what_changed(s0, sm), what_all)
		return {"tapped": tapped, "anim": anim, "cd": cd_started, "mana_spent": m0 - m1, "cost": AbilityExec.mana_cost(pl, e),
			"vfx": s1.fx > s0.fx or s1.art > s0.art or s1.spawned > s0.spawned or s1.svfx > s0.svfx, "effect": eff_any, "s0": s0, "s1": s1, "s_mid": s_mid, "runs": int(ArtsFX.stats.runs) + int(AbilityExec.stats.casts) > runs0,
			"what": what_all}

	func _merge(a: Array, b: Array) -> Array:
		var out: Array = b.duplicate()
		for x in a:
			var key := str(x).split(" ")[0]
			var have := false
			for y in out:
				if str(y).split(" ")[0] == key:
					have = true
			if not have:
				out.append(x)
		return out

	# ============================================================ the run
	var start_home := Vector3.ZERO
	var start_dir := Vector3.FORWARD
	func _run() -> void:
		await wait(3.0)
		var w = Game.world
		var pl = Game.player
		start_home = pl.global_position       # the town square the test starts on (flat, open)
		start_dir = pl.facing
		var d: CharData = pl.data
		pl.apply_status("invuln", 999999.0)
		w.director._t = -100000.0
		for sn in ["events2", "beasts", "rivals"]:
			if w.sys(sn):
				w.sys(sn).set_process(false)
				if w.sys(sn).get("enabled") != null:
					w.sys(sn).enabled = false
		if w.get("sim"):
			w.sim.set_process(false)
		# ------------------------------------------------ 1. the old save
		ck("old save: every learnt art is still learnt (nothing to buy again)", OLD.all(func(x): return x in d.techniques), str(d.techniques))
		ck("old save: art points are not lost", DBTechniques.art_points(d) == pts_before, "%d vs %d" % [DBTechniques.art_points(d), pts_before])
		var panel := d.art_panel()
		ck("old save: migration put the learnt arts on the «Техники» panel", panel.size() == 4 and panel.all(func(x): return str(x) in OLD), str(panel))
		ck("old save: the spells of Набор 1 are untouched", d.active_slots(pl.mastery_cat()).size() >= 3 and d.ab_page == 0, str(d.active_slots(pl.mastery_cat())))
		# the HUD: ⇄ is visible (arts are learnt)
		await frames(3)
		ck("HUD: the panel switch «⇄» is shown once an art is learnt", touch().buttons.skill_page.visible)
		# ------------------------------------------------ 2. the menu path by taps
		reset_player(pl)
		var hud_menu: Control = null
		for b in w.hud.find_children("*", "", true, false):
			if b.get_class() == "Button" or b is BaseButton:
				if str(b.get("kind")) == "menu":
					hud_menu = b
		if hud_menu == null:
			for b in w.hud.find_children("*", "BaseButton", true, false):
				if b.get("icon_kind") == "menu" or str(b.name).contains("menu"):
					hud_menu = b
		var opened_pause := false
		if hud_menu != null:
			await tap_control(hud_menu)
			await frames(15)
			opened_pause = Game.ui_is_open() and Game.world.ui.top_name() == "pause"
		if not opened_pause:
			Game.world.ui.open("pause")
			await frames(15)
		ck("HUD «menu» opens the pause menu", opened_pause, "fallback used" if not opened_pause else "")
		if shots != "":
			await shot("usable_m1_pause_menu")
		await tap_control(button_with(top(), "Персонаж"))
		await frames(15)
		ck("Пауза → «Персонаж»", Game.world.ui.top_name() == "character", Game.world.ui.top_name())
		await tap_control(button_with(top(), "Способности"))
		await frames(15)
		ck("Персонаж → «Способности»", Game.world.ui.top_name() == "skills", Game.world.ui.top_name())
		if shots != "":
			await shot("usable_m2_abilities_screen")
		await tap_control(button_with(top(), "ЛЕГЕНДАРНЫЕ ТЕХНИКИ"))
		await frames(15)
		ck("Способности → «ЛЕГЕНДАРНЫЕ ТЕХНИКИ»", Game.world.ui.top_name() == "arts", Game.world.ui.top_name())
		var arts := top()
		if shots != "":
			await shot("usable_m3_arts_categories")
		var cats_ok := true
		for g in DBTechniques.GROUPS:
			cats_ok = cats_ok and button_with(arts, str(g.name)) != null
		ck("ten categories on the screen (Спиральная энергия … Высшие техники)", cats_ok and button_with(arts, "Молнии") != null and button_with(arts, "Стихии") != null and button_with(arts, "Клоны и призывы") != null)
		await tap_control(button_with(arts, "Изученные"))
		await frames(6)
		var learnt_cards := 0
		for id in OLD:
			if arts.find_child("card_" + id, true, false) != null:
				learnt_cards += 1
		ck("«Изученные»: every learnt art is listed (they never disappear)", learnt_cards == OLD.size(), "%d / %d" % [learnt_cards, OLD.size()])
		if shots != "":
			await shot("usable_m4_learnt_cards")
		var card: Control = arts.find_child("card_lt_spiral_core", true, false)
		var card_txt := ""
		if card != null:
			for l in card.find_children("*", "Label", true, false):
				card_txt += str(l.text) + " | "
		ck("a card shows status, mana, cool-down, how it is applied, weapon and class, usability, the panel place", card_txt.contains("Изучено") and card_txt.contains("мана") and card_txt.contains("КД") and card_txt.contains("Применение") \
			and card_txt.contains("оружие") and card_txt.contains("класс") and (card_txt.contains("готова") or card_txt.contains("сейчас")) and card_txt.contains("панел"), card_txt.substr(0, 300))
		# assign «Спиральное ядро» to cell 3 (replacing what is there) by taps
		await tap_control(arts.find_child("assign_lt_spiral_core", true, false))
		await frames(8)
		var cell_btn: Control = arts.find_child("cell_2", true, false)
		ck("«НАЗНАЧИТЬ НА ПАНЕЛЬ» asks for the cell (4 cells with what is in them)", cell_btn != null and arts.find_child("cell_3", true, false) != null)
		if shots != "":
			await shot("usable_m5_choose_cell")
		await tap_control(cell_btn)
		await frames(8)
		ck("the tap on the cell assigns the art there (and the HUD switches to «Техники»)", str(d.art_panel()[2]) == "lt_spiral_core" and d.ab_page == CharData.ARTS_PAGE, str(d.art_panel()))
		await close_all_ui()
		ck("back in the world (every screen closed by its cross)", not Game.ui_is_open())
		# ------------------------------------------------ 3. use from the HUD by a tap
		reset_player(pl)
		spawn_dummies(1, 2.2)
		await wait(0.3)
		pl.face_dir((dummies[0].global_position - pl.global_position).normalized())
		await frames(3)
		ck("HUD: cell 3 shows «Спиральное ядро»", touch().buttons.skill3.visible and str(d.active_slots(pl.mastery_cat())[2]) == "lt_spiral_core")
		if shots != "":
			await shot("usable_01_hud_panel")
		mid_shot = "usable_02_spiral_core_hit"
		mid_at = AbilityExec.cast_time(pl, DBAbilities.get_ab("lt_spiral_core")) * 0.85     # the sphere in the palm, the rush
		var r := await hud_use("lt_spiral_core", 2)
		ck("TAP «Спиральное ядро»: the hero plays its animation (palm), the sphere VFX runs, the dummy is hit", r.tapped and r.anim != "" and r.vfx and r.s1.hp < r.s0.hp - 1.0, "anim=%s vfx=%s hp %.0f→%.0f" % [r.anim, r.vfx, r.s0.hp, r.s1.hp])
		ck("…mana is spent (its price) and the cool-down starts", r.mana_spent >= r.cost * 0.9 and r.cd, "spent %.1f of %.1f, cd %s" % [r.mana_spent, r.cost, r.cd])
		if shots != "":
			await shot("usable_02b_after_spiral_cooldown")
		# refusal messages instead of silence
		var notes: Array = []
		var cb := func(t, _c): notes.append(str(t))
		Events.notify.connect(cb)
		await tap_skill(2)
		await frames(4)
		ck("a second tap during the cool-down says «способность восстанавливается — N с»", notes.any(func(t): return t.contains("восстанавливается")), str(notes))
		notes.clear()
		pl.skill_cd.clear()
		pl.mana = 1.0
		pl.mana_delay_t = 99.0
		await tap_skill(2)
		await frames(4)
		ck("without mana: «недостаточно маны: требуется N»", notes.any(func(t): return t.contains("недостаточно маны: требуется")), str(notes))
		notes.clear()
		reset_player(pl)
		pl.apply_status("stun", 2.0)
		await tap_skill(2)
		await frames(4)
		ck("stunned: «невозможно использовать во время оглушения»", notes.any(func(t): return t.contains("во время оглушения")), str(notes))
		pl.statuses.erase("stun")
		notes.clear()
		reset_player(pl)
		clear_dummies()
		var bs_cell := d.art_panel().find("lt_black_spark")
		if bs_cell < 0:
			d.assign_art("lt_black_spark", 0)
			bs_cell = 0
		await tap_skill(bs_cell)
		await frames(4)
		ck("a target art with nobody in front: «выберите цель» (and no mana is taken)", notes.any(func(t): return t.contains("выберите цель")) and pl.mana >= pl.max_mana - 1.0, str(notes))
		Events.notify.disconnect(cb)
		# ------------------------------------------------ 4. ranged / summon / defence / teleport / avatar
		reset_player(pl)
		if shots != "":
			await wait(4.0)        # let the refusal messages of the previous step fade from the picture
		spawn_dummies(1, 4.5)
		await wait(0.3)
		pl.face_dir((dummies[0].global_position - pl.global_position).normalized())
		mid_shot = "usable_03_black_spark"
		mid_at = AbilityExec.cast_time(pl, DBAbilities.get_ab("lt_black_spark")) + 0.8
		r = await hud_use("lt_black_spark", bs_cell)
		var bf: bool = is_instance_valid(dummies[0]) and (dummies[0].statuses.has("black_fire") or r.s1.hp < r.s0.hp - 1.0)
		ck("TAP «Чёрная искра» (ranged, on a target): a real black flame on the target", r.tapped and r.cd and bf and r.vfx, "st=%s" % str(dummies[0].statuses.keys() if is_instance_valid(dummies[0]) else []))
		for pair in [["lt_shadow_double", "summon"], ["lt_absolute_rune", "defence"], ["lt_phase_step", "teleport"]]:
			var tid: String = pair[0]
			reset_player(pl)
			for m in AbilityExec.live_summons(pl):
				AbilityExec.despawn(m)
			spawn_dummies(1, 7.0)
			await wait(0.3)
			pl.face_dir((dummies[0].global_position - pl.global_position).normalized())
			var c := d.art_panel().find(tid)
			if c < 0:
				d.assign_art(tid, 1)
				c = 1
			var sum0 := AbilityExec.live_summons(pl).size()
			var b0 := int(Motion.stats.blinks)
			var p0: Vector3 = pl.global_position
			if pair[1] == "defence":
				mid_shot = "usable_04b_absolute_rune"
			r = await hud_use(tid, c)
			match pair[1]:
				"summon":
					var live := AbilityExec.live_summons(pl)
					var real_ally: bool = live.size() > sum0 and live.any(func(m): return m is Actor and is_instance_valid(m) and not m.is_dead and not Game.is_enemy(pl, m))
					ck("TAP «Теневой двойник»: a temporary ALLIED ACTOR appears (not just an animation)", r.tapped and real_ally and r.cd, "summons %d→%d" % [sum0, live.size()])
					if shots != "":
						await shot("usable_04_shadow_double")
				"defence":
					var dome := false
					for ch in w.fx_root.get_children():
						if ch is ArtsFX.Barrier:
							dome = true
					ck("TAP «Руна абсолютной защиты»: a real dome stands (absorbs damage)", r.tapped and dome and r.cd)
				"teleport":
					ck("TAP «Фазовый шаг»: a real learnt teleport (blink counted, ~7 m)", r.tapped and int(Motion.stats.blinks) == b0 + 1 and pl.global_position.distance_to(p0) > 4.0, "%.1f m" % pl.global_position.distance_to(p0))
		# the avatar
		reset_player(pl)
		spawn_dummies(2, 5.0)
		await wait(0.3)
		pl.face_dir((dummies[0].global_position - pl.global_position).normalized())
		var ac := d.art_panel().find("lt_astral_emperor")
		if ac < 0:
			d.assign_art("lt_astral_emperor", 3)
			ac = 3
		mid_shot = "usable_05a_astral_emperor_rises"
		r = await hud_use("lt_astral_emperor", ac, 3.0)
		var av = ArtsFX.avatar_of(pl)
		var meshes := 0
		if av != null:
			meshes = av.find_children("*", "MeshInstance3D", true, false).size()
		ck("TAP «Астральный Император»: an energy avatar with a model stands and acts (hits the dummies)", r.tapped and av != null and meshes >= 6 and r.s1.hp < r.s0.hp - 1.0, "meshes %d, hp %.0f→%.0f" % [meshes, r.s0.hp, r.s1.hp])
		if shots != "":
			await shot("usable_05_astral_emperor")
		# a toggle form: the second tap of its button takes it off
		var tn: Array = []
		var tcb := func(t, _c): tn.append(str(t))
		Events.notify.connect(tcb)
		await tap_skill(ac)
		await frames(6)
		Events.notify.disconnect(tcb)
		ck("a second TAP on «Астральный Император» takes the form off (toggle), with a message", ArtsFX.avatar_of(pl) == null and tn.any(func(x): return x.contains("форма снята")), str(tn))
		ArtsFX.end_avatar(pl, "")
		# the wound treatment through the Hardcore medical menu
		reset_player(pl)
		clear_dummies()
		var inj: Dictionary = Hardcore.inst.add_injury("leg_l", "cut", 2, "тест") if Hardcore.inst else {}
		var sev0 := int(inj.get("sev", 0))
		var bleed0 := int(inj.get("bleed", 0))
		var heal0 := float(inj.get("heal", 0.0))
		Game.world.ui.open("skills")
		await frames(15)
		var heal_tab_idx := -1
		var tabs: TabContainer = top().find_children("*", "TabContainer", true, false)[0]
		for i in tabs.get_tab_count():
			if tabs.get_tab_title(i) == "Лечение":
				heal_tab_idx = i
		if heal_tab_idx >= 0:
			tabs.current_tab = heal_tab_idx
		await frames(6)
		var mend_btn := button_with(top(), "Восстановление плоти")
		ck("Hardcore medical menu lists «Восстановление плоти» for the chosen wound", heal_tab_idx >= 0 and mend_btn != null)
		if shots != "":
			await shot("usable_06_flesh_mend_wound_menu")
		if mend_btn != null:
			await tap_control(mend_btn)
			await frames(10)
		var after: Dictionary = {}
		for x in Hardcore.inst.list() if Hardcore.inst else []:
			if int(x.id) == int(inj.get("id", -1)):
				after = x
		ck("…the tap treats THAT wound (bleeding stopped or severity lower), mana spent, cool-down", not inj.is_empty() and (after.is_empty() or int(after.get("sev", 9)) < sev0 or int(after.get("bleed", 0)) < bleed0 or float(after.get("heal", 0.0)) > heal0 + 0.1) and pl.skill_cd.has("lt_flesh_mend"),
			"before sev %d bleed %d → %s" % [sev0, bleed0, str(after)])
		await close_all_ui()
		# ------------------------------------------------ 5. save → restart → still there
		var panel_before := d.art_panel().duplicate()
		var techs_before := d.techniques.duplicate()
		ck("save", SaveSys.save_game())
		SaveSys.load_profile()
		Game.start("world")
		await wait(1.0)
		var guard := 0
		while (Game.player == null or not is_instance_valid(Game.player) or Game.world == null) and guard < 200:
			guard += 1
			await frames(2)
		await wait(2.0)
		pl = Game.player
		d = pl.data
		pl.apply_status("invuln", 999999.0)
		ck("after a restart the arts are still learnt", techs_before.all(func(x): return x in d.techniques))
		ck("…and still assigned to the same cells", d.art_panel() == panel_before, "%s vs %s" % [str(d.art_panel()), str(panel_before)])
		d.ab_page = CharData.ARTS_PAGE
		reset_player(pl)
		spawn_dummies(1, 2.2)
		await wait(0.3)
		pl.face_dir((dummies[0].global_position - pl.global_position).normalized())
		r = await hud_use("lt_spiral_core", d.art_panel().find("lt_spiral_core"))
		ck("…and a tap uses it again after the restart", r.tapped and r.cd and r.s1.hp < r.s0.hp - 1.0)
		# ------------------------------------------------ 6. ALL 100
		if OS.get_environment("USABLE_SKIP_ALL") == "":
			await all_hundred()
		print("USABLE_DONE pass=%d fail=%d" % [pass_n, fail_n])
		get_tree().quit()

	func shot(nm: String) -> void:
		await frames(4)
		var img := get_viewport().get_texture().get_image()
		if img != null:
			img.save_png("res://reports/screenshots/%s.png" % nm)

	# ============================================================ all 100
	func all_hundred() -> void:
		var pl = Game.player
		var d: CharData = pl.data
		var w = Game.world
		var all := DBTechniques.all()
		var ids := DBTechniques.ordered()
		# registry
		var uniq := {}
		for id in ids:
			uniq[id] = true
		ck("registry: 100 techniques, unique ids, all reachable through DBAbilities", ids.size() == 100 and uniq.size() == 100 and ids.all(func(x): return DBAbilities.has(x)))
		var src := FileAccess.get_file_as_string("res://scripts/combat/arts_fx.gd") + FileAccess.get_file_as_string("res://scripts/combat/ability_exec.gd")
		var no_handler: Array = []
		var passives: Array = []
		var anims_bad: Array = []
		var rig_src := FileAccess.get_file_as_string("res://scripts/actors/humanoid_rig.gd")
		for id in ids:
			var e: Dictionary = all[id]
			if str(e.type) != "active":
				passives.append(id)
			for f in e.fx:
				var c := str(f.c)
				if not (src.contains("\"%s\":" % c) or src.contains("\"%s\"" % c)):
					no_handler.append("%s:%s" % [id, c])
			if rig_src != "" and not rig_src.contains("\"%s\"" % str(e.anim)):
				anims_bad.append("%s:%s" % [id, e.anim])
		ck("every effect component of every technique has a handler", no_handler.is_empty(), str(no_handler.slice(0, 8)))
		ck("no passive techniques in the real implementation (all 100 are actives with a button)", passives.is_empty(), str(passives))
		ck("every technique's animation exists in the humanoid rig", rig_src == "" or anims_bad.is_empty(), str(anims_bad.slice(0, 8)))
		# learning all 100 for real (prerequisites granted the way the game grants them)
		d.techniques.clear()
		d.arts_slots = ["", "", "", ""]
		d.level = 60
		d.knowledge["art_pts_bonus"] = 400
		for s in DBAbilities.SCHOOL_ORDER:
			d.learn_school(s)
			d.schools[s].lvl = 24
		for c in DBAbilities.WEAPON_CATS:
			d.mastery_of(c).lvl = 24
		for sp in DBAbilities.of_kind("spell"):
			if int(sp.tier) <= 5 and not sp.id in d.spells:
				d.spells.append(sp.id)
		for id in ids:
			d.knowledge["know_" + id] = true
		for g in DBTechniques.GROUPS:
			d.knowledge["trial_art_" + str(g.id)] = true
		pl.recalc_stats()
		pl.max_mana = 4000.0
		var not_learnt: Array = []
		for pass_i in 3:
			for id in ids:
				if id in d.techniques:
					continue
				if not DBTechniques.learn(d, id, pl, "test") and pass_i == 2:
					not_learnt.append("%s(%s)" % [id, DBTechniques.block_learn(d, id, pl)])
		ck("all 100 can be learnt through the normal learning rules", not_learnt.is_empty(), str(not_learnt.slice(0, 6)))
		for id in ids:
			if not id in d.techniques:
				d.techniques.append(id)
		var listed: Array = []
		var assigned_ui: Array = []
		var tapped_bad: Array = []
		var mana_bad: Array = []
		var cd_bad: Array = []
		var anim_bad: Array = []
		var vfx_bad: Array = []
		var effect_bad: Array = []
		var fire_low := ""
		for sp in DBAbilities.school_spells("fire"):
			if int(sp.tier) <= 2:
				fire_low = sp.id
				break
		var only := OS.get_environment("USABLE_ONLY")
		var arts = null
		TimeFX.inst.set_base(2.0)
		# every art is tried from the same spot: rushes, teleports and knock-backs of
		# the earlier ones would otherwise walk the hero onto a ledge, a roof or a slope
		var home: Vector3 = start_home
		if not Events.actor_damaged.is_connected(_on_dmg):
			Events.actor_damaged.connect(_on_dmg)
		for n in ids.size():
			var id: String = ids[n]
			if only != "" and not id in only.split(","):
				continue
			var e: Dictionary = all[id]
			var cell := n % 4
			# assignment through the menu: the category tab, the card's button, the cell
			if arts == null or not is_instance_valid(arts) or not Game.ui_is_open():
				arts = Game.world.ui.open("arts")
				await frames(12)
			var tab_b := button_with(arts, "%s " % str(DBTechniques.GROUPS[int(e.group)].name))
			if tab_b != null and int(arts.get("_tab")) != int(e.group):
				await tap_control(tab_b)
				await frames(4)
			var cardn: Control = arts.find_child("card_" + id, true, false)
			if cardn != null:
				listed.append(id)
			var asb: Control = arts.find_child("assign_" + id, true, false)
			if asb != null:
				await tap_control(asb)
				await frames(4)
				var cb2: Control = arts.find_child("cell_%d" % cell, true, false)
				if cb2 != null:
					await tap_control(cb2)
					await frames(4)
			if str(d.art_panel()[cell]) == id:
				assigned_ui.append(id)
			else:
				d.assign_art(id, cell)
			# the world: conditions of the art, then the HUD tap
			if id in ["lt_instant_return", "lt_reflected_art", "lt_return_seal"] or n % 10 == 9:
				await close_all_ui()
				arts = null
			elif Game.ui_is_open():
				await close_all_ui()
				arts = null
			d.ab_page = CharData.ARTS_PAGE
			reset_player(pl)
			Game.world._teleport(pl, home)
			pl.face_dir(start_dir)
			if id != "lt_return_seal":
				# every summon in the world (the hero's and any other owner's): a stray
				# ally hitting the new targets would be credited to the next art
				for k in AbilityExec._summons.keys():
					for m in (AbilityExec._summons[k] as Array).duplicate():
						if is_instance_valid(m) and not m.is_dead:
							AbilityExec.despawn(m)
			for z in w.zones.duplicate():
				if is_instance_valid(z):
					z.queue_free()
			clear_art_leftovers()
			var use_ai := str(e.ai.get("use", ""))
			var melee: bool = (use_ai == "melee" and float(e.ai.get("rng", 6.0)) <= 3.0) or (use_ai == "defend" and float(e.ai.get("rng", 6.0)) <= 6.0)
			# a melee art with a lunge (reach > 3 m) is tried from inside its reach, as a player would
			var dist := 2.2 if melee else (minf(4.5, float(e.ai.get("rng", 6.0)) - 1.5) if use_ai == "melee" else 6.0)
			spawn_dummies(3, dist)
			await wait(0.15)
			spawn_pos = dummies.map(func(dm): return dm.global_position.snapped(Vector3.ONE * 0.1) if is_instance_valid(dm) else Vector3.ZERO)
			if id == "lt_return_seal":
				var wolf := Spells.summon(pl, "wolf", 1, pl.global_position + pl.facing * -8.0, 20.0)
				AbilityExec._summons[pl.actor_id] = AbilityExec.live_summons(pl) + wolf
			var to: Vector3 = dummies[1].global_position - pl.global_position if dummies.size() > 1 else pl.facing
			to.y = 0
			pl.face_dir(to.normalized())
			match id:
				"lt_reflected_art":
					ArtsFX.seen[pl.actor_id] = {fire_low: 2, "_last": fire_low}
				"lt_instant_return":
					d.assign_art("lt_space_mark", (cell + 1) % 4)
					await hud_use("lt_space_mark", (cell + 1) % 4, 0.2)
					d.assign_art(id, cell)
					pl.skill_cd.clear()
					pl.global_position += pl.facing.cross(Vector3.UP) * 8.0
				"lt_crimson_mend", "lt_great_rebirth", "lt_healing_dome":
					pl.hp = pl.max_hp * 0.3
				"lt_flesh_mend":
					# Hardcore: the art treats a wound (not hit points), so there must be one
					pl.hp = pl.max_hp * 0.3
					if Hardcore.inst != null:
						Hardcore.inst.add_injury("arm_r", "cut", 2, "тест")
				"lt_strength_return":
					pl.stamina = 5.0
					pl.apply_status("slow", 20.0, {"f": 0.5})
				"lt_forbidden_exchange", "lt_titan_last_will":
					pl.hp = pl.max_hp
			await frames(2)
			pl.combat_t = 0.0          # in a fight, as in real use: no out-of-combat regeneration
			dmg_log.clear()
			var r := await hud_use(id, cell)
			if OS.get_environment("USABLE_DMGLOG") != "" and id in OS.get_environment("USABLE_DMGLOG").split(","):
				print("DMGLOG %s %s" % [id, str(dmg_log)])
			if not r.tapped:
				tapped_bad.append(id)
			if not r.cd:
				cd_bad.append(id)
			if r.mana_spent < float(r.cost) * 0.8 and float(e.mana) > 0.0:
				mana_bad.append("%s(%.0f/%.0f)" % [id, r.mana_spent, r.cost])
			if r.anim == "" and r.cd:
				anim_bad.append(id)
			if not r.vfx:
				vfx_bad.append(id)
			var eff: bool = r.effect
			if id == "lt_perception_seal":
				eff = AbilityExec.last_reveal.has(pl.actor_id)
			if not eff:
				effect_bad.append(id)
			var what: Array = r.what
			if id == "lt_perception_seal" and eff:
				what.append("раскрытие скрытого")
			print("ART %s|%s|%s|%s|%.0f/%.0f|%s|%s|%s|%s" % [id, str(e.get("pos", n + 1)), str(e.name), r.anim,
				r.mana_spent, r.cost, "КД" if r.cd else "-", "VFX" if r.vfx else "-", "; ".join(what), "OK" if eff and r.cd and r.vfx and r.anim != "" else "FAIL"])
			if not eff:
				print("ART_DIAG %s %s" % [id, diag(pl, e)])
			if (e.fx as Array).any(func(f): return str(f.c) == "a_construct") and not str(what).contains("урон"):
				print("ART_PATH %s %s" % [id, path_diag(pl)])
			if id == "lt_astral_emperor" or str(DBTechniques.use_mode(e)).begins_with("переключаемая"):
				ArtsFX.end_avatar(pl, "")
			if id == "lt_dimension_gate":
				# the gate keeps throwing foes 40 m away for 12 s (timers, no node to
				# close): the next arts' targets must not walk into it
				await wait(float((e.fx as Array)[0].get("dur", 12.0)) + 0.5)
		var total := 100 if only == "" else only.split(",").size()
		ck("all %d are listed in the menu" % total, listed.size() == total, str(total - listed.size()))
		ck("all %d are assigned to the panel by taps in the menu («НАЗНАЧИТЬ» → cell)" % total, assigned_ui.size() == total, "%d" % assigned_ui.size())
		ck("all %d have a visible HUD button that takes the tap" % total, tapped_bad.is_empty(), str(tapped_bad))
		ck("all %d spend their mana" % total, mana_bad.is_empty(), str(mana_bad))
		ck("all %d start their cool-down (i.e. really started)" % total, cd_bad.is_empty(), str(cd_bad))
		ck("all %d play an animation on the hero" % total, anim_bad.is_empty(), str(anim_bad))
		ck("all %d produce VFX" % total, vfx_bad.is_empty(), str(vfx_bad))
		ck("all %d change the world (damage / status / ally / terrain / movement / heal / shield / avatar)" % total, effect_bad.is_empty(), str(effect_bad))
		# save of the full panel
		var dd := d.to_dict()
		var back := CharData.new()
		back.from_dict(dd)
		ck("the panel and all 100 learnt arts survive a save / load", back.art_panel() == d.art_panel() and back.techniques.size() == 100)
		TimeFX.inst.set_base(1.0)
