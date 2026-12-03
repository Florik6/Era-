class_name Boss
extends Actor
## Boss actor: multi-phase fights driven by BossBrain, damageable parts,
## shields, form changes, arena effects, escape-and-return (nemesis) logic.

var boss_id := ""
var def := {}
var phase := 0
var brain = null
var parts := {}              # part -> hp
var disabled_abilities := {}
var engaged := false
var shield: BossShield = null   # magic shield state machine (see boss_shield.gd)
var shielded: bool:
	get:
		return shield != null and shield.is_active()
var _shield_txt_ms := 0
var arena_center := Vector3.ZERO
var lair_id := ""
var leash_radius := 0.0      # >0: never leaves its lair farther than this (world bosses)
var can_escape := true
var returning := false
var times_escaped := 0
var bonus_abilities: Array = []
var mind: BossMind = null     # Boss Combat Intelligence 2.0 (boss_mind.gd)

func setup_boss(id: String, lvl: int) -> void:
	shield = BossShield.new(self)
	boss_id = id
	# an own copy: phases get styles and extra stages per boss (BossMind)
	def = DBActors.bget(id).duplicate(true)
	def_id = id
	level = lvl
	display_name = def.name
	team = "boss"
	kind = "boss"
	elite = true
	actor_id = "boss_" + id
	natural_dtype = def.get("dtype", "blunt")
	natural_range = 3.2 * def.get("scale", 1.5) * 0.7
	base_speed = 4.6 * def.get("speed", 1.0)
	# the creature's own resistances (stone hide, fire body…) really apply
	resist = (def.get("res", {}) as Dictionary).duplicate()
	if def.rig in ["humanoid", "golem", "troll", "colossus"]:
		var r := HumanoidRig.new()
		var b := "normal"
		match def.rig:
			"golem": b = "golem"
			"troll": b = "bulky"
			"colossus": b = "colossus"
		if def.get("robot", false):
			b = "robot"
		r.setup({"build": b, "scale": def.get("scale", 1.6), "cloth_color": def.get("cloth", Color(0.3, 0.1, 0.1)),
			"body": def.get("body", Color(0.5, 0.5, 0.5)), "metal": def.get("metal", false), "glow": def.get("glow", Color(0, 0, 0, 0)),
			"hair": 0, "skin": 2, "armor": def.get("armor", ""), "hat": def.get("hat", "")})
		set_rig(r)
		if def.has("weapon"):
			data = CharData.new()
			data.level = lvl
			var w := ItemDB.create(def.weapon, 3, lvl, null, false)
			data.inv.add(w)
			data.inv.equip_item(w)
			r.set_gear(data.inv.equip)
	elif def.rig == "beast":
		var br := BeastRig.new()
		br.setup({"plan": def.get("plan", "giant"), "f": def.get("f", {}), "body": def.get("body", Color(0.5, 0.5, 0.5)), "accent": def.get("accent", Color(0.3, 0.3, 0.3)),
			"glow": def.get("glow", Color(1.0, 0.6, 0.2)), "metal": def.get("metal", false), "scale": def.get("scale", 2.0)})
		set_rig(br)
	else:
		var cr := CreatureRig.new()
		cr.setup({"rig": def.rig, "body": def.get("body", Color(0.5, 0.5, 0.5)), "scale": def.get("scale", 2.0), "glow": def.get("glow", Color(1, 1, 1)), "metal": def.get("metal", false)})
		set_rig(cr)
	# fighting character, phases, weak points, arts (BOSSES UNLEASHED)
	mind = BossMind.new(self)
	mind.setup()
	if not Events.actor_killed.is_connected(_on_any_killed):
		Events.actor_killed.connect(_on_any_killed)
	# health from the real damage of a hero of this level and the fight
	# length of the boss class; blows measured against the hero's health
	max_hp = BossBalance.boss_hp(id, def, lvl)
	hp = max_hp
	base_dmg = BossBalance.boss_base_dmg(self, def)
	stats = {"armor": 20.0 + lvl * 2.0, "base_hp": max_hp}
	var part_k: float = max_hp / maxf(1.0, float(def.hp) * (1.0 + 0.12 * (lvl - 1)))
	for pn in def.get("parts", {}):
		parts[pn] = float(def.parts[pn]) * (1.0 + 0.12 * (lvl - 1)) * clampf(part_k, 1.0, 3.0)
	mind.calibrate()

func _ready() -> void:
	super._ready()
	brain = BossBrain.new(self)
	if arena_center == Vector3.ZERO:
		arena_center = global_position

func recalc_stats() -> void:
	pass   # bosses keep their scripted stats

func weapon_range() -> float:
	return natural_range + 0.8

func is_ranged() -> bool:
	return false

func _physics_process(delta: float) -> void:
	if not is_dead and brain != null:
		brain.tick(delta)
	if shield != null and shield.state != BossShield.INACTIVE:
		shield.tick(delta)
	super._physics_process(delta)

func take_damage(info: Dictionary) -> float:
	if is_dead:
		return 0.0
	var src = info.get("src")
	# the boss's own parry: a short, rate-limited window with an animation
	if mind != null and not invulnerable() and mind.try_parry(info):
		_engage(src)
		return 0.0
	# the shield is a pool of shield HP, not invulnerability
	if shield != null and shield.is_active():
		var passed := shield.absorb(info)
		if passed <= 0.0:
			if Time.get_ticks_msec() - _shield_txt_ms > 400:
				_shield_txt_ms = Time.get_ticks_msec()
				VFX.text(chest() + Vector3(0, 1, 0), "Щит %d%%" % roundi(shield.ratio() * 100.0), Color(0.7, 0.75, 1.0))
			_engage(src)
			return 0.0
		info = info.duplicate()
		info.amount = passed
	_engage(src)
	# parry stance (an ability): only blows from the front, at most three —
	# then the stance breaks and the boss is open (wait it out, flank it, cast)
	if statuses.has("parry_stance") and info.get("melee", false) and src != null and is_instance_valid(src):
		var to_s: Vector3 = src.global_position - global_position
		to_s.y = 0.0
		if to_s.length() < 0.1 or facing.dot(to_s.normalized()) > 0.3:
			var n_p := int(statuses.parry_stance.get("n", 0)) + 1
			statuses.parry_stance["n"] = n_p
			VFX.parry_fx(chest() + facing * 0.8, facing)
			VFX.text(chest() + Vector3(0, 1.0, 0), "Парировано!", Color(0.9, 0.9, 1.0))
			Audio.play_sfx("parry", global_position)
			if rig:
				rig.trigger("thrust")
			if src is Actor and global_position.distance_to(src.global_position) < natural_range + 2.0:
				Combat.deal(self, src, {"amount": base_dmg * 0.8, "dtype": natural_dtype, "src": self, "melee": true, "knock": 4.0})
			if n_p >= 3:
				statuses.erase("parry_stance")
				VFX.text(chest() + Vector3(0, 1.4, 0), "Стойка сломлена!", Color(1.0, 0.85, 0.4), 1.2)
				apply_status("exposed", 2.0)
			return 0.0
	info = info.duplicate()
	var amount: float = float(info.get("amount", 0.0))
	# a raised guard (knights, duelists): frontal blows lose most of their force
	if mind != null:
		amount = mind.try_block(info)
	# weak points: every destroyed part makes the boss take more damage
	if not parts.is_empty():
		var broken_n := 0
		for k in parts:
			if parts[k] <= 0.0:
				broken_n += 1
		amount *= 1.0 + 0.15 * broken_n
	# openings: a stagger, a failed parry / broken guard, exhaustion after fury
	if statuses.has("staggered"):
		amount *= 1.25
	elif statuses.has("exposed"):
		amount *= 1.2
	if mind != null:
		amount *= 1.0 - mind.adapt_resist(str(info.get("dtype", "slash")))
		amount *= 1.0 - mind.advance_dr(info)
		amount *= 1.0 - mind.deflect_dr(info)
	# no single blow erases a boss: a share cap per hit and phase gates
	amount = minf(amount, max_hp * BossBalance.hit_cap(self))
	var gate := _phase_gate_hp()
	var gated := false
	if gate > 0.0 and hp - amount < gate:
		amount = maxf(0.0, hp - gate)
		gated = true
	info.amount = amount
	var was_block := blocking
	blocking = false          # the boss's guard is handled above, not by the hero rules
	var dealt := super.take_damage(info) if amount > 0.0 else 0.0
	blocking = was_block
	if gated and brain != null:
		brain.call_deferred("_check_phase")
	if shield != null and shield.state == BossShield.CHARGING and dealt > 0.0:
		shield._charge_taken += dealt
		if shield._charge_taken >= max_hp * float(shield.spec.get("interrupt", 0.06)):
			shield.interrupt("сильный урон сорвал подготовку щита")
	var part_hit := false
	if dealt > 0.0 and not parts.is_empty():
		var pn := _part_hit(src)
		if pn != "" and parts[pn] > 0.0:
			part_hit = true
			parts[pn] -= dealt * 0.8
			if parts[pn] <= 0.0:
				_break_part(pn)
	if mind != null and dealt > 0.0 and not is_dead:
		mind.on_damaged(info, dealt, part_hit)
		if hp < max_hp * 0.2:
			mind.on_low_hp()
	return dealt

## Damage that does not come through take_damage — burning, poison, bleed
## ticks, thorns — obeys the same rules: adaptation, a per-tick cap (a DoT
## ticks twice a second) and the phase gate. A DoT cannot skip a phase.
func _apply_raw_damage(amount: float, src, dtype: String, quiet: bool = false, info: Dictionary = {}) -> float:
	if (info.is_empty() or info.get("part_break", false)) and mind != null and not is_dead and amount > 0.0:
		if info.is_empty():
			amount *= 1.0 - mind.adapt_resist(dtype)
			amount = minf(amount, max_hp * BossBalance.hit_cap(self) * 0.25)
		var gate := _phase_gate_hp()
		if gate > 0.0 and hp - amount < gate:
			amount = maxf(0.0, hp - gate)
			if brain != null:
				brain.call_deferred("_check_phase")
		if amount <= 0.0:
			return 0.0
	return super._apply_raw_damage(amount, src, dtype, quiet, info)

func _engage(src) -> void:
	if not engaged and src != null:
		engaged = true
		Events.boss_engaged.emit(self)
		if mind != null:
			mind.on_engaged()

## HP at which the next phase begins (0 when there is none).
func _phase_gate_hp() -> float:
	var ph: Array = def.get("phases", [])
	if phase + 1 < ph.size():
		return float(ph[phase + 1].hp) * max_hp
	return 0.0

func _part_hit(src) -> String:
	if src == null or not is_instance_valid(src):
		return ""
	var local: Vector3 = (src.global_position - global_position).rotated(Vector3.UP, -rig.rotation.y)
	# named weak points (Beasts of the Ages): left / right / back by where the blow comes from
	for k in parts:
		if parts[k] <= 0:
			continue
		if str(k).ends_with("back") and local.z > 0.8:
			return k
		if str(k).ends_with("_l") and local.x < 0.0 and local.z <= 0.8:
			return k
		if str(k).ends_with("_r") and local.x >= 0.0 and local.z <= 0.8:
			return k
	if local.z > 1.0 and parts.has("boiler") and parts.boiler > 0:
		return "boiler"
	if local.x < 0 and parts.has("left_arm") and parts.left_arm > 0:
		return "left_arm"
	if parts.has("right_arm") and parts.right_arm > 0:
		return "right_arm"
	for k in parts:
		if parts[k] > 0:
			return k
	return ""

func _break_part(pn: String) -> void:
	rig.break_part(pn)
	for ab in def.abilities:
		if def.abilities[ab].get("part", "") == pn:
			disabled_abilities[ab] = true
	_apply_raw_damage(max_hp * 0.04, null, "blunt", false, {"part_break": true})
	if mind != null:
		mind.on_part_broken(pn)
	else:
		apply_status("stun", 2.0)
	VFX.explosion(chest(), 3.0, Color(1.0, 0.6, 0.2))
	Audio.play_sfx("robot_hit", global_position)
	var names := {"left_arm": "левая рука", "right_arm": "правая рука", "boiler": "котёл", "plate_l": "левая пластина", "plate_r": "правая пластина",
		"plate_back": "спинной панцирь", "flask_l": "левая колба", "flask_r": "правая колба", "gear_l": "левая шестерня", "gear_r": "правая шестерня",
		"module_l": "левый модуль", "module_r": "правый модуль", "module_back": "спинной модуль", "rune_l": "левая руна", "rune_r": "правая руна", "rune_back": "спинная руна",
		"scale_l": "чешуя левого бока", "scale_r": "чешуя правого бока", "scale_back": "спинная чешуя", "crystal_l": "левый кристалл",
		"crystal_r": "правый кристалл", "crystal_back": "спинной кристалл", "growth0": "нарост", "growth1": "нарост", "growth2": "нарост"}
	Events.banner.emit("Часть разрушена!", "%s: %s" % [display_name, names.get(pn, pn)], Color(1.0, 0.7, 0.3))
	Profile.milestone("boss_part")

func _corpse_time() -> float:
	return 12.0

func _on_death(killer) -> void:
	if shield != null:
		shield.clear()
	# its summons and constructs do not outlive it (no endless adds)
	# (a wide net: a servant that chased the hero across the hall counts too)
	for a in Game.actors_near(global_position, 250.0):
		if a != self and not a.is_dead and a.has_meta("boss_add") and int(a.get_meta("boss_add")) == get_instance_id():
			AbilityExec.despawn(a)
	super._on_death(killer)

func _exit_tree() -> void:
	if shield != null:
		shield.clear()
	super._exit_tree()

## An ally of the boss fell (§13 fury trigger): its servants, the shield's
## guardians. A guardian or a strong ally counts much more than a skeleton.
func _on_any_killed(victim, _killer) -> void:
	if mind == null or is_dead or victim == null or victim == self or not is_instance_valid(victim):
		return
	var mine: bool = victim.has_meta("boss_add") and int(victim.get_meta("boss_add")) == get_instance_id()
	var guardian: bool = shield != null and shield.guardians.has(victim)
	if mine or guardian:
		mind.on_ally_killed(guardian or float(victim.max_hp) > max_hp * 0.06)
