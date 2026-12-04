extends Node
## Demo scenarios of the Chronicles of Rivals, played in the real world with
## real hits, real retreats and real time passing:
##   RAVEN — three encounters: (1) daggers and quick sidesteps, an arm wound,
##   a visible retreat; (2) back with a bandage, new gear and a learnt art;
##   (3) a prosthesis, another art and his own band — then the outcome: a
##   final confirmed kill; the other outcomes (mercy → truce and abandoned
##   revenge, neutrality, an ally) shown on variants of his personality.
##   NECROMANCER — falls into a rift without any confirmation of death: a
##   survival check → he recovers in another underground region with a bone
##   prosthesis and a new skill and comes back; or he stays dead.
## Prints RIVAL_DEMOS_DONE pass=N fail=M.

func _ready() -> void:
	seed(777001)
	get_tree().root.theme = UITheme.make()
	SaveSys.delete_all()
	Chronicle.clear()
	Profile.new_character("Странник", "warrior", false, {"skin": 1, "hair": 1, "hair_color": 1, "beard": 1, "cloth": 0})
	TechKnow.debug_master_all(Profile.char)
	Profile.world_seed = 777001
	Profile.current_era = 0
	Settings.cinematics = 0
	var h := H.new()
	get_tree().root.add_child.call_deferred(h)
	Game.start("world")

class H:
	extends Node
	var pass_n := 0
	var fail_n := 0
	var rv: Rivals
	var banners: Array = []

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
		Events.banner.connect(func(t, s, _c): banners.append([t, s]))
		_run()

	func outside_town(w, from: Vector3) -> Vector3:
		for k in 60:
			var c: Vector3 = from + Vector3(80.0 + 30.0 * k, 0, 50.0 + 20.0 * k)
			if CityPeace.inst == null or not CityPeace.inst.in_peace_zone(c, 60.0):
				c.y = w.ground_height(c) + 0.2
				return c
		return from

	## A real blow from the hero into a body zone (arm_r by the hit point).
	func strike(pl, t, frac: float, zone := "arm_r") -> void:
		var right: Vector3 = t.facing.cross(Vector3.UP).normalized()
		var hp: Vector3 = t.global_position + Vector3(0, 1.2, 0) + right * (0.35 if zone == "arm_r" else -0.35)
		Combat.deal(pl, t, {"amount": t.max_hp * frac, "dtype": "slash", "src": pl, "melee": true, "hit_pos": hp, "proc": false})

	## Let off-screen time pass for the rivals (days), as on a long journey.
	func pass_days(days: float, step := 0.25) -> void:
		var n := int(days / step)
		for i in n:
			Game.game_time += step
			rv.tick_world()

	## Wait until the rival of `rid` appears and introduces himself.
	func await_return(rid: String, pl) -> Object:
		for i in 40:
			# days pass in this loop without frames: the hero's last fight is long over
			# (World Mind lets the rival come only when the hero is free, §23)
			pl.combat_t = 99.0
			rv._process(0.1)
			var a = rv.active.get(rid)
			if a != null and is_instance_valid(a):
				return a
			Game.game_time += 0.25
			rv.tick_world()
		return null

	func _run() -> void:
		await wait(3.0)
		var w = Game.world
		var pl = Game.player
		w.director._t = -100000.0
		for sn in ["events2", "beasts"]:
			if w.sys(sn):
				w.sys(sn).enabled = false
		rv = w.sys("rivals")
		rv.set_process(false)
		pl.global_position = outside_town(w, pl.global_position)
		await wait(0.5)
		pl.apply_status("invuln", 999999.0)
		pl.data.level = 14
		pl.recalc_stats()
		rv._record_trail()
		# ================================================================ RAVEN · 1
		print("--- RAVEN: encounter 1 (daggers and sidesteps)")
		var raven = w.spawner.spawn_enemy("bandit", pl.global_position + pl.facing * 7.0, 9)
		await wait(0.3)
		var it := ItemDB.create("dagger_iron", 1, 9, null, false)
		raven.data.inv.add(it)
		raven.data.inv.equip_item(it)
		raven.data.class_id = "rogue"
		raven.refresh_gear()
		raven._mstyle = {}
		var r := Rivals.create("Равен", "bandit", "bandit", {"id": "rv_raven", "traits": ["cunning", "vengeful"], "level": 9, "weapon": "dagger_iron", "class_id": "rogue"})
		r.base_look = (raven.rig as HumanoidRig).look.duplicate(true)
		raven.set_meta("rival_id", "rv_raven")
		raven.display_name = "Равен"
		rv.active["rv_raven"] = raven
		raven.add_aggro(pl, 60.0)
		ck("Raven fights with daggers and dashes like a rogue (quick sidesteps, never a teleport)", Motion.npc_style(raven)[0] == "side" and not Motion.can_teleport(raven))
		for i in 10:
			if raven.hp <= raven.max_hp * 0.2:
				break
			strike(pl, raven, 0.2)
			rv._process(0.05)
		ck("heavy blows to his right arm are remembered as a wound in that zone", Rivals.session(r).wounds.has("arm_r"), str(Rivals.session(r).wounds.keys()))
		rv._process(0.05)
		ck("at low health the cunning Raven chooses to retreat", str(raven.get_meta("rival_react", "")) == "retreat" and raven.has_meta("rival_retreat"))
		var start_d: float = raven.global_position.distance_to(pl.global_position)
		for i in 90:
			await get_tree().physics_frame
			rv._process(1.0 / 30.0)
			if not is_instance_valid(raven):
				break
		ck("…he runs off in plain sight and only then vanishes from the scene", not is_instance_valid(raven) or raven.global_position.distance_to(pl.global_position) > start_d + 4.0)
		for i in 300:
			if str(r.state) == "recovering":
				break
			if is_instance_valid(raven):
				raven.global_position += (raven.global_position - pl.global_position).normalized() * 0.5
			await get_tree().physics_frame
			rv._process(1.0 / 30.0)
		ck("encounter 1 ends in a retreat memory with the arm wound", str(r.state) == "recovering" and RivalLines.last_fight(r).kind == "retreat" and "arm_r" in RivalLines.last_fight(r).wounds)
		var place1 := str(RivalLines.last_fight(r).place)
		# ================================================================ RAVEN · 2
		print("--- RAVEN: encounter 2 (bandage, new gear, a learnt art)")
		pl.global_position += Vector3(30, 0, 10)
		pl.global_position.y = w.ground_height(pl.global_position) + 0.2
		rv._record_trail()
		var raven2 = await await_return("rv_raven", pl)
		ck("days later Raven comes back by himself (recover → gather → train → seek → travel)", raven2 != null)
		if raven2 == null:
			print("RIVAL_DEMOS_DONE pass=%d fail=%d" % [pass_n, fail_n + 1])
			get_tree().quit()
			return
		ck("…with the same face (base look kept)", (raven2.rig as HumanoidRig).look.get("skin") == r.base_look.get("skin"))
		ck("…a bandage on the wounded arm", str(r.look.get("bandage", "")) == "arm_r")
		ck("…new gear (armour, a better dagger)", int(r.gear.armor_tier) >= 1 and str(r.gear.weapon) == "dagger_curved")
		ck("…and a learnt art within the NPC rules (an energy rush)", "lt_vortex_rush" in r.techniques, str(r.techniques))
		raven2.global_position = pl.global_position + pl.facing * 10.0
		banners.clear()
		rv._process(0.1)
		var intro_ok := false
		for b in banners:
			if str(b[0]).begins_with("РАВЕН") and str(b[1]).contains(place1):
				intro_ok = true
		ck("the re-encounter intro: «РАВЕН, …» / «Пережил поражение у …» — from the real place", intro_ok, str(banners))
		ck("…his line uses only real memories", str(r.get("last_line", "")) != "" and (str(r.last_line).contains(place1) or str(r.last_line).contains("правую руку") or str(r.last_line).contains("раз")), str(r.get("last_line", "")))
		ck("…he can use what he learnt (the AI sees the art)", "lt_vortex_rush" in AbilityAI.candidates(raven2))
		for i in 10:
			if raven2.hp <= raven2.max_hp * 0.2:
				break
			strike(pl, raven2, 0.34)
			rv._process(0.05)
		for i in 300:
			if str(r.state) == "recovering":
				break
			if is_instance_valid(raven2):
				raven2.global_position += (raven2.global_position - pl.global_position).normalized() * 0.5
			await get_tree().physics_frame
			rv._process(1.0 / 30.0)
		ck("encounter 2: beaten again, the arm is crippled for good", str(r.state) == "recovering" and int(r.losses) >= 2 and r.wounds.any(func(x): return str(x.zone) == "arm_r" and int(x.sev) >= 3))
		# ================================================================ RAVEN · 3
		print("--- RAVEN: encounter 3 (prosthesis, a new art, his band)")
		pl.global_position += Vector3(-25, 0, 30)
		pl.global_position.y = w.ground_height(pl.global_position) + 0.2
		rv._record_trail()
		var bandits0 := 0
		for o in Game.actors_near(pl.global_position, 80.0):
			if not o.is_dead and str(o.team) == "bandit":
				bandits0 += 1
		var raven3 = await await_return("rv_raven", pl)
		ck("Raven returns a third time", raven3 != null)
		if raven3 != null:
			ck("…the arm is now a prosthesis, not a bandage", (r.look.get("prosthesis", {}) as Dictionary).has("arm_r") and not r.look.has("bandage"), str(r.look))
			var pro_nodes := 0
			for n in raven3.rig.find_children("*", "", true, false):
				if n.is_in_group(RivalLook.GROUP) or n.is_in_group("rival_recolored"):
					pro_nodes += 1
			ck("…visible on his body (recoloured limb and joint rings)", pro_nodes >= 2, "%d" % pro_nodes)
			ck("…another art learnt", r.techniques.size() >= 2, str(r.techniques))
			await wait(0.4)
			var bandits1 := 0
			for o in Game.actors_near(raven3.global_position, 12.0):
				if not o.is_dead and str(o.team) == "bandit" and o != raven3:
					bandits1 += 1
			ck("…and he brought his own band", int(r.followers) >= 1 and bandits1 >= 1, "followers %d, near %d" % [int(r.followers), bandits1])
			ck("growth stays within limits (level ≤ base + 6)", int(r.level) <= int(r.base_level) + Rivals.LEVEL_CAP_BONUS)
			# outcome: a final kill the hero makes sure of
			raven3.set_meta("executed", true)
			Combat.deal(pl, raven3, {"amount": 999999.0, "dtype": "slash", "src": pl})
			await wait(0.2)
			ck("OUTCOME — the final confirmed kill: Raven is dead for good", str(r.state) == "dead" and bool(r.get("confirmed", false)))
			pass_days(10.0)
			ck("…and he never comes back", str(r.state) == "dead" and not rv.active.has("rv_raven"))
		# the other outcomes, on variants of his personality
		var npc = w.spawner.spawn_enemy("bandit", pl.global_position + Vector3(5, 0, 0), 9)
		await wait(0.3)
		var vn := Rivals.create("Равен (благородный)", "bandit", "bandit", {"traits": ["noble", "loyal"], "level": 9})
		npc.set_meta("rival_id", str(vn.id))
		vn.losses = 1
		Rivals.on_spared(npc, pl)
		ck("OUTCOME — mercy: a noble Raven calls a truce and steps aside (neutral)", str(vn.side) == "neutral" and str(vn.rel.state) in ["truce", "respect", "trust"], "%s %s" % [vn.side, vn.rel.state])
		var vc := Rivals.create("Равен (хладнокровный)", "bandit", "bandit", {"traits": ["cold", "cunning"], "level": 9})
		vc.losses = 1
		vc.spared = 2
		Rivals.react(vc, "spared")
		Rivals.react(vc, "spared")
		vc.plan = {"stage": "train", "until": 0.0, "pos": [0.0, 0.0], "target": [0.0, 0.0], "lair": []}
		vc.state = "recovering"
		rv._advance(vc, Game.game_time)
		ck("OUTCOME — he abandons revenge after being spared twice (respect outweighs the grudge)", str(vc.state) == "reconciled" and vc.memory.any(func(m): return str(m.kind) == "gave_up_revenge"), "%s %s" % [vc.state, vc.rel.state])
		var g = w.spawner.spawn_enemy("bandit", pl.global_position + Vector3(-5, 0, 0), 9)
		await wait(0.3)
		g.team = "player"
		var va := Rivals.note_ally(g, "saved")
		Rivals.note_ally(g, "together")
		ck("OUTCOME — an ally: saved and fought along, he trusts the hero", str(va.side) == "ally" and str(va.rel.state) in ["trust", "loyalty"], str(va.rel.state))
		npc.queue_free()
		g.queue_free()
		# ================================================================ NECROMANCER
		print("--- NECROMANCER: falls into a rift without a confirmed death")
		for branch in ["survives", "dies"]:
			var nec = w.spawner.spawn_enemy("necro_acolyte", pl.global_position + pl.facing * 8.0, 14)
			await wait(0.3)
			var rn := Rivals.create("Мортан" if branch == "survives" else "Мортан-II", "necromancer", "necro_acolyte", {"traits": ["cold", "ambitious"], "level": 14, "class_id": "mage"})
			rn.base_look = (nec.rig as HumanoidRig).look.duplicate(true)
			nec.set_meta("rival_id", str(rn.id))
			rv.active[str(rn.id)] = nec
			for i in 2:
				var right: Vector3 = nec.facing.cross(Vector3.UP).normalized()
				Combat.deal(pl, nec, {"amount": nec.max_hp * 0.45, "dtype": "slash", "src": pl, "melee": true, "hit_pos": nec.global_position + Vector3(0, 1.2, 0) - right * 0.35})
			if branch == "survives":
				rn.force_survive = true
			else:
				rn.force_dead = true
			var fall_pos: Vector3 = nec.global_position
			Rivals.fell(nec, "abyss")
			nec.queue_free()
			ck("[%s] the fall leaves no body: the death is not confirmed — a survival check decides" % branch, rn.memory.any(func(m): return str(m.kind) == "defeat") and str(rn.state) in ["recovering", "dead"])
			if branch == "survives":
				ck("…he survived and crawled out in another underground region", str(rn.state) == "recovering" and Vector2(float(rn.plan.pos[0]), float(rn.plan.pos[1])).distance_to(Vector2(fall_pos.x, fall_pos.z)) > 300.0 and rn.memory.back().kind == "survived")
				rn.plan.pos = [pl.global_position.x + 150.0, pl.global_position.z]      # his road leads back to the hero
				rv._record_trail()
				var back = await await_return(str(rn.id), pl)
				ck("…recovers with a bone prosthesis on the shattered arm", (rn.look.get("prosthesis", {}) as Dictionary).get("arm_l", "") == "bone", str(rn.look))
				ck("…masters a new necromantic art", "lt_living_shadow" in rn.techniques, str(rn.techniques))
				ck("…and returns to the hero", back != null and is_instance_valid(back), "%s %s %s last_enc=%.2f now=%.2f town=%s" % [rn.state, str(rn.plan), rn.rel.state, float(Rivals.meta().last_encounter), Game.game_time, str(CityPeace.inst.in_peace_zone(pl.global_position)) if CityPeace.inst else "-"])
				if back != null:
					back.queue_free()
			else:
				ck("…or he stays dead: the abyss took him", str(rn.state) == "dead")
				pass_days(8.0)
				ck("…and the dead never comes back", str(rn.state) == "dead" and not rv.active.has(str(rn.id)))
		print("RIVAL_STATS ", Rivals.stats)
		print("RIVAL_DEMOS_DONE pass=%d fail=%d" % [pass_n, fail_n])
		get_tree().quit()
