class_name BossConstruct
extends Actor
## A destructible weak point of a boss fight: the rune pylons that feed a
## mage boss's ward, the necromancer's ritual construct. Big (2.6 m), glowing
## and static — any weapon or spell can break it, no tiny touch target. It
## lives a limited time (a ward never lasts forever, a ritual completes) and
## reports to the boss's mind when it breaks or burns out.

var boss = null
var role := "rune"           # rune | ritual
var life := 60.0
var _pulse_t := 0.0
var _raise_t := 6.0

static func spawn(bs, role_id: String, pos: Vector3, hp_v: float, life_s: float) -> BossConstruct:
	if Game.world == null or bs == null or not is_instance_valid(bs):
		return null
	var c := BossConstruct.new()
	c.boss = bs
	c.role = role_id
	c.life = life_s
	c.team = "boss"
	c.kind = "creature"
	c.def_id = "boss_construct"
	c.actor_id = "construct_%d" % randi()
	c.display_name = "Руна-пилон" if role_id == "rune" else "Ритуальный конструкт"
	c.level = int(bs.level)
	c.max_hp = maxf(60.0, hp_v)
	c.hp = c.max_hp
	c.base_speed = 0.0
	c.base_dmg = 0.0
	c.stats = {"armor": 10.0, "base_hp": c.max_hp}
	c.set_meta("no_loot", true)
	var r := CreatureRig.new()
	var col := Color(0.45, 0.7, 1.0) if role_id == "rune" else Color(0.45, 1.0, 0.5)
	r.setup({"rig": "obelisk", "body": Color(0.32, 0.3, 0.34), "glow": col, "scale": 1.3})
	c.set_rig(r)
	Game.world.add_child(c)
	c.global_position = pos
	c.reset_physics_interpolation()
	VFX.ring(pos, 2.0, col, 0.8)
	MagicFX.summon_circle(pos, 2.0, col)
	return c

func recalc_stats() -> void:
	pass

func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if is_dead:
		return
	life -= delta
	_pulse_t -= delta
	var alive_boss: bool = boss != null and is_instance_valid(boss) and not boss.is_dead
	if not alive_boss:
		die(null)
		return
	if _pulse_t <= 0.0:
		# a visible link to the boss: everyone sees what feeds it
		_pulse_t = 1.0
		var col := Color(0.5, 0.75, 1.0) if role == "rune" else Color(0.5, 1.0, 0.55)
		VFX.beam(chest() + Vector3(0, 0.8, 0), boss.chest(), col, 0.5, 0.06, false)
	if role == "ritual":
		_raise_t -= delta
		if _raise_t <= 0.0:
			_raise_t = 7.0
			_raise_servant()
	if life <= 0.0:
		if boss.get("mind") != null:
			boss.mind.on_construct_expired(self)
		is_dead = true
		VFX.burst(chest(), Color(0.6, 0.6, 0.7), 14, 0.35)
		queue_free()

## The ritual raises one servant at a time, within the boss's add cap.
func _raise_servant() -> void:
	if Game.world == null or Game.world.get("spawner") == null:
		return
	var n := 0
	for a in Game.actors_near(global_position, 40.0):
		if not a.is_dead and a.has_meta("boss_add") and int(a.get_meta("boss_add")) == boss.get_instance_id():
			n += 1
	if n >= 4:
		return
	var p: Vector3 = global_position + Vector3(randf_range(-3, 3), 0, randf_range(-3, 3))
	var m = Game.world.spawner.spawn_enemy("skeleton", p, maxi(1, int(boss.level) - 2))
	if m:
		m.team = "boss"
		m.set_meta("boss_add", boss.get_instance_id())
		m.set_meta("ritual_bound", true)
		MagicFX.summon_puff(p + Vector3(0, 1, 0), Color(0.5, 1.0, 0.55))

func _on_death(_killer) -> void:
	if boss != null and is_instance_valid(boss) and boss.get("mind") != null and life > 0.0:
		boss.mind.on_construct_destroyed(self)
	VFX.explosion(chest(), 2.5, Color(0.6, 0.8, 1.0) if role == "rune" else Color(0.5, 1.0, 0.5))
	Audio.play_sfx("robot_hit", global_position, -2.0)

func _corpse_time() -> float:
	return 1.5

func xp_value() -> int:
	return 10 + level * 3
