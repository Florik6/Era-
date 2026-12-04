class_name EscapePortal
extends Node3D
## FACTIONS & RIFTS §6 — a wounded boss flees through a portal it tears open.
##  * the portal opens a few metres away from the hero; the boss RUNS to it
##    (no instant vanish) and can still be cut down on the way;
##  * once it is through, the ring stays open for OPEN_TIME seconds:
##    «Преследовать» (touch button or walking through) takes the hero after
##    it into a separate arena where the boss is still wounded — a won chase
##    pays a pursuit bonus;
##  * if nobody follows, the portal collapses: the boss has escaped (the
##    nemesis/lair logic remembers it and it returns later).

const OPEN_TIME := 30.0

var boss: Boss
var hunter = null
var interact_radius := 3.5
var state := "waiting"      # waiting (boss running) → open (boss through) → closed
var hp_kept := 0.0          # the wounds it carried through the portal
var t := 0.0
var _ring: Node3D
var _label: Label3D

static func open_for(b: Boss, from_actor) -> EscapePortal:
	var w = Game.world
	if w == null or b == null or not is_instance_valid(b):
		return null
	var away: Vector3 = b.global_position - (from_actor.global_position if from_actor != null and is_instance_valid(from_actor) else b.global_position + Vector3(0, 0, 1))
	away.y = 0
	away = away.normalized() if away.length() > 0.1 else Vector3(1, 0, 0)
	var p: Vector3 = b.global_position + away * 7.0
	p.y = w.ground_height(p)
	var ep := EscapePortal.new()
	ep.boss = b
	ep.hunter = from_actor
	w.poi_root.add_child(ep)
	ep.global_position = p
	b.set_meta("flee_portal", ep)
	b.can_escape = false
	return ep

func _ready() -> void:
	var c := Color(0.75, 0.3, 1.0)
	_ring = Node3D.new()
	add_child(_ring)
	MeshLib.part(_ring, MeshLib.torus(1.7, 2.0), MeshLib.glow(c, 3.2), Vector3(0, 2.2, 0), Vector3(90, 0, 0))
	MeshLib.part(_ring, MeshLib.cyl(1.7, 1.7, 0.05, 20), MeshLib.mat(Color(0.3, 0.05, 0.45, 0.55), 0.0, 1.0, 2.0, true), Vector3(0, 2.2, 0), Vector3(90, 0, 0))
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.font_size = 40
	_label.pixel_size = 0.006
	_label.outline_size = 10
	_label.modulate = c.lightened(0.3)
	_label.position.y = 4.8
	add_child(_label)
	var l := OmniLight3D.new()
	l.light_color = c
	l.light_energy = 2.2
	l.omni_range = 9.0
	l.position.y = 2.0
	add_child(l)
	VFX.ring(global_position, 5.0, c, 0.9)
	Audio.play_sfx("portal_open", global_position)
	var nm: String = boss.display_name if boss and is_instance_valid(boss) else "Босс"
	Events.banner.emit("%s рвёт пространство!" % nm, "Он бежит к порталу — остановите его или преследуйте.", Color(0.85, 0.5, 1.0))

func _exit_tree() -> void:
	Game.grid.remove(self, "interact")

func can_interact(_a) -> bool:
	return state == "open"

func interact_label() -> String:
	return "Преследовать: " + (boss.display_name if boss and is_instance_valid(boss) else "беглеца")

func interact(a) -> void:
	if a != null and a.is_player and state == "open":
		pursue()

func _process(delta: float) -> void:
	if _ring:
		_ring.rotation.y += delta * 1.4
	t += delta
	var w = Game.world
	match state:
		"waiting":
			if boss == null or not is_instance_valid(boss) or boss.is_dead:
				_collapse("")            # stopped on the way: it died or was caught
				return
			_label.text = "Портал беглеца"
			boss.combat_t = 0.0             # fleeing is still the fight: no out-of-combat healing on the run
			var to: Vector3 = global_position - boss.global_position
			to.y = 0
			if to.length() < 1.5:
				_absorb()
			elif t > 12.0:
				_collapse("")            # it could not reach the portal (blocked): the fight goes on
				boss.remove_meta("flee_portal")
				boss.can_escape = false
		"open":
			var left := OPEN_TIME - t
			_label.text = "Преследовать: %d с" % int(ceilf(left))
			if left <= 0.0:
				_escaped()
				return
			# walking through the ring follows, too
			var pl = w.player if w else null
			if pl and is_instance_valid(pl) and not pl.is_dead and w.dimension == "":
				var d := Vector2(pl.global_position.x - global_position.x, pl.global_position.z - global_position.z).length()
				var v: Vector3 = pl.velocity
				if d < 1.4 and Vector2(v.x, v.z).length() > 0.5:
					pursue()

## The boss steps through: it is kept (wounded, hidden) until the chase or the escape.
func _absorb() -> void:
	state = "open"
	t = 0.0
	hp_kept = boss.hp
	boss.remove_meta("flee_portal")
	MagicFX.blink_out(boss, "dark")
	Audio.play_sfx("teleport", boss.global_position)
	boss.visible = false
	boss.apply_status("invuln", 9999.0)
	boss.set_meta("in_escape_portal", true)
	boss.move_input = Vector3.ZERO
	boss.process_mode = Node.PROCESS_MODE_DISABLED
	Game.grid.insert_deferred(self, "interact")
	Events.notify.emit("%s скрылся в портале. Он ранен — у вас %d секунд, чтобы последовать за ним." % [boss.display_name, int(OPEN_TIME)], Color(0.85, 0.6, 1.0))

func pursue() -> void:
	var w = Game.world
	if state != "open" or w == null or w.dimension != "" or boss == null or not is_instance_valid(boss):
		return
	state = "closed"
	boss.process_mode = Node.PROCESS_MODE_INHERIT
	boss.visible = true
	boss.statuses.erase("invuln")
	boss.hp = minf(boss.hp, hp_kept)        # no healing on the other side
	boss.combat_t = 0.0                     # the chase goes on: no out-of-combat regeneration in the arena
	boss.remove_meta("in_escape_portal")
	boss.set_meta("pursued", true)
	if boss.brain and boss.brain.get("escape_checked") != null:
		boss.brain.escape_checked = true
	boss.add_aggro(w.player, 120.0)
	Chronicle.record("boss_pursuit", [w.player, boss], {"pos_v3": global_position})
	w.enter_dimension("pursuit", {"boss": boss, "return_pos": global_position + Vector3(0, 0, 4)})
	queue_free()

func _escaped() -> void:
	state = "closed"
	var w = Game.world
	if boss and is_instance_valid(boss):
		Events.banner.emit("%s сбежал!" % boss.display_name, "Портал схлопнулся. Он вернётся — и запомнит вас.", Color(1.0, 0.6, 0.3))
		boss.process_mode = Node.PROCESS_MODE_INHERIT
		if w and w.has_method("on_boss_escaped"):
			w.on_boss_escaped(boss, hunter)
		boss.queue_free()
	_collapse("")

func _collapse(msg: String) -> void:
	state = "closed"
	if msg != "":
		Events.notify.emit(msg, Color(0.85, 0.6, 1.0))
	VFX.ring(global_position, 4.0, Color(0.6, 0.3, 0.9), 0.6)
	queue_free()
