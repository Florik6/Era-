extends Node
## Boss duel probe (diagnostics, not a pass/fail suite): a hero of the
## boss's own level with era gear of the chosen build fights each boss.
## The hero is driven like a player: it walks, attacks, uses its panel and
## (mode "skilled") dodges readable wind-ups. Writes one line per fight:
## PROBE id|build|mode|lvl|ttk|hero_dead|hero_hp_lost%|boss_hits|swings|whiffs|
##       stun_s|idle_far_s|abil_uses|phase|dps|whiff detail
## Env: PROBE_BOSSES=all|core|beasts|id,id  PROBE_BUILD=sword|heavy|bow|dagger|fire
##      PROBE_MODE=tank|skilled  PROBE_TIMEOUT=seconds (default 240)

func _ready() -> void:
	seed(4242)
	get_tree().root.theme = UITheme.make()
	SaveSys.delete_all()
	Chronicle.clear()
	var build := OS.get_environment("PROBE_BUILD")
	if build == "":
		build = "sword"
	var cls: String = {"sword": "warrior", "heavy": "warrior", "bow": "archer", "dagger": "rogue", "fire": "mage"}.get(build, "warrior")
	Profile.new_character("Испытатель", cls, false, {"skin": 1, "hair": 1, "hair_color": 1, "beard": 1, "cloth": 0})
	Profile.world_seed = 424242
	Profile.current_era = 0
	Settings.cinematics = 0
	var h := H.new()
	h.build = build
	get_tree().root.add_child.call_deferred(h)
	Game.start("world")

class H:
	extends Node
	var build := "sword"
	var mode := "skilled"
	var timeout := 240.0
	var spot := Vector3.ZERO
	var boss = null
	var pl = null
	# per-fight counters
	var hits_on_hero := 0
	var dmg_to_hero := 0.0
	var dmg_to_boss := 0.0
	var swings := 0
	var whiffs := 0
	var whiff_info: Array = []
	var _pending: Array = []      # swings waiting for a hit: {t, d, ang}
	var stun_s := 0.0
	var idle_far_s := 0.0
	var in_range_s := 0.0
	var _last_act_id := -1
	var _skill_t := 0.0
	var _dodge_cd := 0.0
	var _cur_act = null
	var _cur_done := false
	var _last_hit_t := -9.0
	var _last_phase := 0
	var _last_used := {}
	var _last_mind := {}
	var _trace := OS.get_environment("PROBE_TRACE") == "1"
	var t_fight := 0.0
	var _bmax := 0.0
	var _bdmg := 0.0

	const W := {
		"sword": ["sword_steel", "rapier", "saber_cavalry", "katana_ceramic", "blade_energy"],
		"heavy": ["greatsword", "axe_boarding", "steam_hammer", "baton_shock", "blade_energy"],
		"bow": ["bow_long", "crossbow_heavy", "rifle_lever", "carbine", "pulse_rifle"],
		"dagger": ["dagger_curved", "dagger_curved", "knife_trench", "blade_tactical", "blade_tactical"],
		"fire": ["staff_oak", "staff_alchemical", "tesla_staff", "focus_arcane", "staff_chrono"],
	}
	const ARMOR := [["armor_chain", "helm_kettle", "gauntlets_steel", "boots_steel"], ["armor_cuirass", "helm_morion", "gloves_duelist", "boots_riding"],
		["armor_coat", "helm_pith", "gloves_work", "boots_hob"], ["vest_kevlar", "helm_tactical", "gloves_tactical", "boots_combat"],
		["armor_energy", "helm_visor", "gloves_power", "boots_grav"]]

	func rwait(s: float) -> void:
		await get_tree().create_timer(s, true, false, false).timeout
	func frames(n: int) -> void:
		for i in n:
			await get_tree().physics_frame

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		var m := OS.get_environment("PROBE_MODE")
		if m != "":
			mode = m
		var to := OS.get_environment("PROBE_TIMEOUT")
		if to != "":
			timeout = float(to)
		Events.actor_damaged.connect(_on_dmg)
		_run()

	var _hero_log: Array = []
	var _src_dmg := {}

	func _on_dmg(t, amount: float, src, _dt: String) -> void:
		if t == pl:
			var sn: String = "null"
			if src != null and is_instance_valid(src):
				sn = "%s/%s/%s" % [str(src.get("def_id")), str(src.get("team")), src.get_class()]
			_hero_log.append("%.1f:%.0f:%s:%s:hp%.0f" % [t_fight, amount, sn, _dt, pl.hp])
			var bk: String = _dt + ("/" + str(boss.act.get("data", {}).get("anim", "-")) if boss != null and is_instance_valid(boss) else "")
			_src_dmg[bk] = float(_src_dmg.get(bk, 0.0)) + amount
			if _hero_log.size() > 8:
				_hero_log.pop_front()
		if boss == null or not is_instance_valid(boss):
			return
		if t == pl and src == boss:
			hits_on_hero += 1
			dmg_to_hero += amount
			_pending.clear()
			_last_hit_t = t_fight
		elif t == pl and src != null and is_instance_valid(src) and src.team == "boss":
			dmg_to_hero += amount
		elif t == boss and src == pl:
			dmg_to_boss += amount
			var hk: String = "hero:" + _dt + "/" + str(pl.act.get("name", "-")) + ":" + str(pl.act.get("data", {}).get("id", pl.act.get("data", {}).get("anim", "")))
			_src_dmg[hk] = float(_src_dmg.get(hk, 0.0)) + amount

	func open_spot() -> void:
		var w = Game.world
		var space = pl.get_world_3d().direct_space_state
		for tries in 80:
			var a := randf() * TAU
			var p: Vector3 = pl.global_position + Vector3(cos(a), 0, sin(a)) * randf_range(40.0, 160.0)
			w.terrain.force_load_around(p)
			p.y = w.ground_height(p) + 0.2
			if w.is_water(p):
				continue
			var clear := true
			for k in 12:
				var d := Vector3(cos(k * TAU / 12.0), 0, sin(k * TAU / 12.0))
				var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 1.0, 0), p + Vector3(0, 1.0, 0) + d * 16.0, 1)
				q.exclude = [pl.get_rid()]
				if not space.intersect_ray(q).is_empty():
					clear = false
					break
			if clear and absf(w.ground_height(p + Vector3(8, 0, 0)) - w.ground_height(p - Vector3(8, 0, 0))) < 1.5 and absf(w.ground_height(p + Vector3(0, 0, 8)) - w.ground_height(p - Vector3(0, 0, 8))) < 1.5:
				spot = p
				return
		spot = pl.global_position

	func gear_up(lvl: int, era: int) -> void:
		var d: CharData = pl.data
		d.level = lvl
		for s in ItemDB.SLOTS:
			d.inv.unequip(s)
		d.inv.items.clear()           # a fresh bag every fight (ammo must fit)
		var wb: String = W[build][clampi(era, 0, 4)]
		var wi := ItemDB.create(wb, 2, lvl, null, false)
		# PROBE_WEAPON=u_distortion_staff (a unique) or r5:staff_oak (a random
		# mythic of that base): the "mythic staff kills a boss in two hits" check
		var pw := OS.get_environment("PROBE_WEAPON")
		if pw.begins_with("r5:"):
			var rr := RandomNumberGenerator.new()
			rr.seed = 77
			wi = ItemDB.create(pw.substr(3), 5, lvl, rr, false)
		elif pw != "":
			wi = ItemDB.create_unique(pw, lvl)
		if pw != "":
			print("PROBE_WEAPON %s dmg=%.1f mythic=%s ability=%s mods=%s stats=%s" % [wi.name, float(wi.stats.get("dmg", 0.0)), str(wi.mythic), str(wi.ability), str(wi.mods), str(wi.stats)])
		d.inv.add(wi)
		d.inv.equip_item(wi)
		var arm: Array = ARMOR[clampi(era, 0, 4)]
		for k in arm.size():
			var ab: String = arm[k]
			if build == "fire" and k == 0:
				ab = "robe_mage"
			var ai := ItemDB.create(ab, 1, lvl, null, false)
			d.inv.add(ai)
			d.inv.equip_item(ai)
		if build == "sword" and era < 4:
			var sh := ItemDB.create("shield_kite", 1, lvl, null, false)
			d.inv.add(sh)
			d.inv.equip_item(sh)
		for e in range(0, era + 1):
			TechKnow.setup_new(d, e)
		TechKnow.debug_master_all(d)
		var ak := Ammo.kind_of(wi)
		if ak != "":
			var st := ItemDB.create(ak, 0, 1)
			st.qty = 2000
			d.inv.add(st)
		for i in 3:
			d.inv.add(ItemDB.create("potion_hp", 0, 1))
		# mastery of the main weapon and class skills a hero of this level has
		var cat: String = pl.mastery_cat()
		var target_m := clampi(2 + lvl / 4, 2, 10)
		var guard := 0
		while d.mastery_level(cat) < target_m and guard < 60:
			guard += 1
			d.add_mastery_xp(cat, DBSkills.mastery_xp_needed(d.mastery_level(cat)))
		if build == "fire":
			d.learn_school("fire")
			var g2 := 0
			while d.school_level("fire") < clampi(1 + lvl / 5, 1, 8) and g2 < 60:
				g2 += 1
				d.add_school_xp("fire", DBSkills.mastery_xp_needed(d.school_level("fire")))
		d.auto_learn()
		d.class_pts = lvl
		d.auto_learn_abilities(2)
		d.auto_slots(cat)
		pl.refresh_gear()
		pl.hp = pl.max_hp
		pl.mana = pl.max_mana
		pl.stamina = pl.max_stamina
		if Ammo.has_mag(pl.weapon_base()):
			Ammo.finish_reload(pl)

	func _run() -> void:
		await rwait(1.5)
		pl = Game.player
		Settings.cinematics = 0
		open_spot()
		var ids: Array = []
		var sel := OS.get_environment("PROBE_BOSSES")
		if sel == "" or sel == "core":
			for k in DBActors.BOSSES:
				if k != "chronos_avatar":
					ids.append(k)
		if sel == "beasts" or sel == "all":
			for k in DBBeasts.bosses():
				ids.append(k)
		if sel == "all":
			for k in DBActors.BOSSES:
				if k != "chronos_avatar":
					ids.append(k)
		if not sel in ["", "core", "beasts", "all"]:
			ids = Array(sel.split(","))
		for id in ids:
			await fight(str(id))
		print("PROBE_DONE n=%d" % ids.size())
		get_tree().quit()

	func boss_level(d: Dictionary) -> int:
		var ranges := [Vector2i(1, 12), Vector2i(8, 20), Vector2i(15, 28), Vector2i(22, 36), Vector2i(30, 48)]
		var e := clampi(int(d.get("era", 0)), 0, 4)
		var r: Vector2i = ranges[e]
		if d.get("beast", false):
			return clampi(r.x + 3 + (3 if str(d.get("cat", "")) == "titan" else (2 if str(d.get("cat", "")) == "world" else 0)), r.x, r.y)
		return clampi(r.x + int(d.get("lvl", 6)), r.x, r.y)

	func fight(id: String) -> void:
		var d: Dictionary = DBActors.bget(id, {})
		if d.is_empty():
			print("PROBE ", id, "|missing")
			return
		var lvl := boss_level(d)
		var era := clampi(int(d.get("era", 0)), 0, 4)
		# no carry-over from the previous fight: back from a boss dimension,
		# leftover adds / zones / constructs removed
		if Game.world.dimension != "":
			Game.world.leave_dimension(true)
			await frames(5)
			open_spot()
		for a in Game.actors_near(spot, 120.0):
			if a != pl and not a.is_dead and a.team == "boss":
				a.queue_free()
		for z in Game.world.get_children():
			if z is Zone:
				z.queue_free()
		gear_up(lvl, era)
		pl.statuses.clear()
		pl.skill_cd.clear()
		Game.world._teleport(pl, spot + Vector3(0, 0, 14))
		await frames(3)
		boss = Game.world.spawner.spawn_boss(id, spot, lvl)
		boss.can_escape = false
		# a measurement duel: no rival reaction at low health (a retreat that
		# leaves the scene would read as a kill, a rage changes the damage taken)
		boss.set_meta("rival_react", "probe")
		_bmax = boss.max_hp
		_bdmg = boss.base_dmg
		if boss.brain:
			boss.brain.escape_checked = true
		await frames(3)
		hits_on_hero = 0
		dmg_to_hero = 0.0
		dmg_to_boss = 0.0
		swings = 0
		whiffs = 0
		whiff_info = []
		_pending = []
		stun_s = 0.0
		idle_far_s = 0.0
		in_range_s = 0.0
		_last_act_id = -1
		_cur_act = null
		_last_phase = 0
		_last_used = {}
		_last_mind = {}
		_hero_log = []
		_src_dmg = {}
		t_fight = 0.0
		var hp0: float = pl.max_hp
		var hero_lost := 0.0
		var hero_dead := -1.0
		var potions := 0
		var dt := 1.0 / float(Engine.physics_ticks_per_second)
		while t_fight < timeout:
			await get_tree().physics_frame
			t_fight += dt
			if not is_instance_valid(boss) or boss.is_dead:
				break
			if pl.is_dead:
				hero_dead = t_fight
				print("PROBE_DEATH %s|%s|%s" % [id, build, " ; ".join(_hero_log)])
				break
			_track_boss(dt)
			_drive_hero(dt)
			if int(t_fight * 30.0) % 15 == 0:
				# a clean duel: wandering world monsters are kept out of the arena
				for a in Game.actors_near(pl.global_position, 70.0):
					if a != pl and a != boss and not a.is_dead and a.team != "boss" and a.kind != "boss" and Game.is_enemy(pl, a):
						a.queue_free()
			if _trace and int(t_fight * 30.0) % 30 == 0:
				var tm = boss.get("mind")
				print("TR t=%.0f d=%.1f bhp=%.0f%% hhp=%.0f%% tac=%s bact=%s hact=%s bmp=%.0f st=%s bp=%.1f,%.1f,%.1f hp=%.1f,%.1f,%.1f wall=%s mi=%.2f" % [t_fight, pl.global_position.distance_to(boss.global_position),
					100.0 * boss.hp / boss.max_hp, 100.0 * pl.hp / pl.max_hp, (tm.tactic if tm != null else "-"), str(boss.act.get("name", "")) + ":" + str(boss.act.get("data", {}).get("anim", "")),
					str(pl.act.get("name", "")), boss.mana, ",".join(boss.statuses.keys()), boss.global_position.x, boss.global_position.y, boss.global_position.z,
					pl.global_position.x, pl.global_position.y, pl.global_position.z, str(boss.is_on_wall()), boss.move_input.length()])
			if pl.hp < pl.max_hp * 0.3 and potions < 3:
				var before: float = pl.hp
				pl.quick_potion()
				if pl.hp > before:
					potions += 1
		var phase: int = _last_phase
		var used: Dictionary = _last_used
		var ab_n := 0
		for k in used:
			ab_n += int(used[k])
		var boss_hp_left: float = (boss.hp / boss.max_hp) if is_instance_valid(boss) and not boss.is_dead else 0.0
		var ms: Dictionary = _last_mind
		var mind_s := "sw%d/h%d cb%d ft%d pr%d/%d bl%d gb%d ss%d pb%d cc%d fu%d ex%d ad%d pu%d ar%d sh%d cl%d sp%.0f con%d/%d T%s" % [int(ms.get("swings", 0)), int(ms.get("hits", 0)),
			int(ms.get("combos", 0)), int(ms.get("feints", 0)), int(ms.get("parries", 0)), int(ms.get("parry_try", 0)), int(ms.get("blocks", 0)), int(ms.get("guard_breaks", 0)),
			int(ms.get("sidesteps", 0)), int(ms.get("poise_breaks", 0)), int(ms.get("cc_shrugged", 0)), int(ms.get("fury", 0)), int(ms.get("exhausted", 0)), int(ms.get("adapt", 0)),
			int(ms.get("punish", 0)), int(ms.get("arts", 0)), int(ms.get("shots", 0)), int(ms.get("closers", 0)), float(ms.get("sprint_s", 0.0)),
			int(ms.get("constructs_broken", 0)), int(ms.get("constructs", 0)), str(ms.get("tactics", {})).replace(" ", "")]
		print("PROBE_MIND %s|%s|heroHP=%.0f|%s" % [id, build, hp0, mind_s])
		var srcs: Array = []
		for k in _src_dmg:
			srcs.append("%s=%.0f" % [k, _src_dmg[k]])
		print("PROBE_SRC %s|%s|%s" % [id, build, " ".join(srcs)])
		_src_dmg = {}
		print("PROBE %s|%s|%s|L%d|ttk=%.1f|dead=%s|hero_lost=%d%%|pots=%d|boss_hits=%d|swings=%d|whiffs=%d|stun=%.1f|far=%.1f|inrange=%.1f|abil=%d|phase=%d|boss_left=%d%%|dps=%.0f|hp=%.0f|bdmg=%.0f|%s|%s" % [
			id, build, mode, lvl, t_fight, ("%.1f" % hero_dead) if hero_dead >= 0.0 else "no", int(round(dmg_to_hero / hp0 * 100.0)), potions, hits_on_hero, swings, whiffs,
			stun_s, idle_far_s, in_range_s, ab_n, phase, int(boss_hp_left * 100.0), dmg_to_boss / maxf(1.0, t_fight), _bmax, _bdmg, str(used), str(whiff_info.slice(0, 6))])
		# clean up the arena
		if is_instance_valid(boss):
			boss.queue_free()
		for a in Game.actors_near(spot, 60.0):
			if a != pl and not a.is_dead and a.team == "boss":
				a.queue_free()
		for z in get_tree().get_nodes_in_group("zones"):
			z.queue_free()
		if pl.is_dead:
			pl.respawn_at(spot + Vector3(0, 0, 14))
			await frames(5)
		pl.hp = pl.max_hp
		await frames(10)

	## Boss bookkeeping: swings started / landed, stun time, time spent far
	## from the hero while not acting (navigation / reach problems).
	func _track_boss(dt: float) -> void:
		var to: Vector3 = pl.global_position - boss.global_position
		to.y = 0
		var dist := to.length()
		var reach: float = boss.natural_range + 0.6
		if not boss.can_act():
			stun_s += dt
		elif boss.act.is_empty() and not boss.brain.casting:
			if dist > reach + 0.5:
				idle_far_s += dt
		if dist <= reach + 0.8:
			in_range_s += dt
		# a melee swing reached its impact: did the hero get hurt within 0.35 s?
		if not boss.act.is_empty():
			if not is_same(boss.act, _cur_act):
				_cur_act = boss.act
				_cur_done = false
			if boss.act.get("done", false) and not _cur_done:
				_cur_done = true
				var anim: String = str(boss.act.get("data", {}).get("anim", ""))
				if anim in ["slash", "overhead", "slash2", "thrust", "slam", "bite", "claw", "stomp"]:
					swings += 1
					var ang: float = rad_to_deg(boss.facing.angle_to(to.normalized())) if dist > 0.1 else 0.0
					if t_fight - _last_hit_t > 0.12:
						_pending.append({"t": t_fight, "d": dist, "ang": ang, "anim": anim, "inv": pl.invulnerable(), "blk": pl.blocking, "reach": reach})
		_last_phase = boss.phase
		_last_used = boss.brain.used.duplicate()
		if boss.get("mind") != null:
			_last_mind = boss.mind.stats.duplicate(true)
		for p in _pending.duplicate():
			if t_fight - float(p.t) > 0.35:
				_pending.erase(p)
				if not p.inv:
					whiffs += 1
					if whiff_info.size() < 12:
						whiff_info.append("%s d=%.1f/%.1f a=%d" % [p.anim, p.d, p.reach, int(p.ang)])

	## The hero plays: approach, attack, use the panel, dodge readable wind-ups.
	func _drive_hero(dt: float) -> void:
		var to: Vector3 = boss.global_position - pl.global_position
		to.y = 0
		var dist := to.length()
		var dir: Vector3 = to.normalized() if dist > 0.05 else pl.facing
		var ranged: bool = pl.is_ranged()
		var want: float = pl.weapon_range() * 0.75 if not ranged else clampf(pl.weapon_range() * 0.5, 7.0, 13.0)
		var mv := Vector3.ZERO
		if dist > want + 0.4:
			mv = dir
		elif ranged and dist < want - 3.0:
			mv = -dir
		elif ranged:
			mv = dir.cross(Vector3.UP) * (1.0 if int(t_fight / 3.0) % 2 == 0 else -1.0)
		_dodge_cd -= dt
		if mode == "skilled" and _dodge_cd <= 0.0 and not boss.act.is_empty() and boss.can_act():
			var a: Dictionary = boss.act
			var anim: String = str(a.get("data", {}).get("anim", ""))
			var near: bool = dist < boss.natural_range + 3.5 or anim in ["cast", "roar"]
			# a readable wind-up: dodge across it shortly before the impact
			var left: float = float(a.dur) * float(a.impact) - float(a.t)
			if near and not a.get("done", false) and left < 0.35 and left > 0.05 and randf() < 0.75:
				var side: Vector3 = dir.cross(Vector3.UP) * (1.0 if randf() < 0.5 else -1.0)
				# closing on a ranged foe a player rolls diagonally FORWARD, not just aside
				if dist > want + 2.0 and not ranged:
					side = (side * 0.6 + dir * 0.8).normalized()
				if pl.dodge(side):
					_dodge_cd = 0.6
		pl.scripted_move = mv
		pl.face_dir(dir)
		if dist <= pl.weapon_range() + 1.2 or ranged:
			pl.attack(dir)
		_skill_t -= dt
		if _skill_t <= 0.0:
			_skill_t = 0.4
			for i in pl.data.page_slot_count():
				if pl.press_slot(i, dir):
					break
