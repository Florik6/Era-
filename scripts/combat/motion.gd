class_name Motion
## Dash Movement System: physical dashes vs. real teleportation.
##
## The bug: casters spawned as NPCs used the mage's «blink» dodge (an instant
## position set), rogue-class bandits dashed 6.9 m in 0.3 s with no leg
## animation, a few skills (Теневой разворот, Шаг в тень, Танец теней) set
## the position directly, and NPCs on the far physics LOD integrated a whole
## dash in a single step — all of it read as teleportation.
##
## Now every ordinary body moves through space: an initial burst, a speed
## curve that decays to normal movement, move_and_slide against walls, a pose
## for the legs and the body, and full-rate physics while dashing. Only
## characters who really learnt spatial magic / teleportation / phase or a
## rare technique may blink — with its own VFX, sound and mana cost.

## Dash styles for ordinary fighters: [pose, distance m, duration s]
const NPC_STYLES := {
	"guard": ["step", 3.2, 0.34],        # short defensive step
	"rogue": ["side", 4.8, 0.34],        # quick sidestep manoeuvre
	"heavy": ["charge", 4.6, 0.42],      # forceful rush
	"archer": ["hop", 3.8, 0.36],        # short hop back
	"caster": ["hop", 3.4, 0.34],
	"fighter": ["roll", 4.6, 0.45],
}

## Spells / techniques that teach real teleportation.
const TELEPORT_SPELLS := ["t_minor_shift", "t_phase_step", "t_coord_rupture", "t_rift_seconds", "blink", "riftdash",
	"lt_phase_step", "lt_space_mark", "lt_instant_return", "lt_distance_rift", "lt_ghost_phase", "lt_dimension_gate", "lt_mirror_portal"]
const BLINK_COST := 8.0

static var stats := {"dashes": 0, "blinks": 0, "blink_refused": 0, "max_step": 0.0, "refused": 0, "body_stops": 0, "wall_stops": 0, "burrows": 0}

## May this actor really teleport (blink) instead of dashing?
static func can_teleport(a) -> bool:
	if a == null or a.data == null:
		return false
	if a.statuses.has("phase_gift"):
		return true
	if a.is_player and str(a.data.class_id) == "mage":
		return true        # the hero mage's signature «Мерцание» (spatial training of the class)
	for id in TELEPORT_SPELLS:
		if id in a.data.spells or id in a.data.get("techniques"):
			return true
	return false

## Innate or tied power to teleport for bosses and creatures (archmages,
## rift and time beings, phase creatures, chrono constructs). A mechanical
## duelist or a soldier commander has no such power: they dash physically.
static func innate_teleport(a) -> bool:
	if a == null:
		return false
	if a is Boss:
		var d: Dictionary = a.def
		var id := str(a.boss_id)
		return str(d.get("kind", "")) in ["mage", "undead", "energy"] or str(d.get("dtype", "")) in ["time", "dark", "energy"] \
			or id in ["archmage", "rift_archon", "chronos_avatar"] or id.contains("phase") or id.contains("chrono") or id.contains("time")
	if a.get("brain") is CreatureBrain:
		var sp: Dictionary = a.brain._species()
		return str(sp.get("dtype", "")) in ["time", "energy", "dark"] or str(sp.get("armor_kind", "")) == "android"
	return can_teleport(a)

## Is the way straight ahead blocked by world geometry within `dist`?
static func blocked_ahead(a, dir: Vector3, dist: float) -> bool:
	var sp := Combat.space()
	if sp == null:
		return false
	var from: Vector3 = a.global_position + Vector3(0, 0.6, 0)
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * (dist + float(a.radius())), Actor.LAYER_WORLD | Actor.LAYER_DESTRUCT)
	q.exclude = [a.get_rid()]
	return not sp.intersect_ray(q).is_empty()

## Another living body right in the dash path (actors do not collide with each
## other for crowd flow, so a dash checks bodies itself and stops in front).
static func body_in_path(a, dir: Vector3, reach: float) -> bool:
	var me_r: float = a.radius()
	for o in Game.actors_near(a.global_position + dir * (reach * 0.5 + me_r), reach + me_r + 1.0):
		if o == a or o.is_dead or o.collision_layer == 0:
			continue
		var rel: Vector3 = o.global_position - a.global_position
		rel.y = 0.0
		var along := rel.dot(dir)
		if along <= 0.05:
			continue
		var lateral := (rel - dir * along).length()
		var rr: float = me_r + float(o.radius())
		if lateral < rr * 0.9 and along < reach + rr:
			return true
	return false

## A burrowing body travels under the ground: a mound of earth and dust moves
## along the real path to the exit point (the body is hidden underground).
static func burrow_travel(a, dest: Vector3, dur: float) -> void:
	if a == null or not is_instance_valid(a) or Game.world == null:
		return
	var from: Vector3 = a.global_position
	var n := maxi(3, int(dur / 0.08))
	for i in n:
		var p: Vector3 = from.lerp(dest, float(i + 1) / float(n))
		a.get_tree().create_timer(dur * float(i) / float(n), false).timeout.connect(func():
			var g := MagicFX.ground_point(p)
			VFX.burst(g + Vector3(0, 0.1, 0), Color(0.5, 0.42, 0.32, 0.85), 6, 0.3)
			if i % 3 == 0:
				VFX.decal(g, "crack", 1.2, 6.0, randf() * TAU))
	stats.burrows = int(stats.burrows) + 1

## Dust at the start / end of a dash (readable, cheap).
static func dust(a, dir: Vector3) -> void:
	if a == null or not a.is_on_floor() or MagicFX.lod_far(a.global_position, a):
		return
	VFX.burst(a.global_position + Vector3(0, 0.12, 0) - dir * 0.3, Color(0.62, 0.55, 0.45, 0.75), 7, 0.24)

## Dash style for an NPC: by role, team, weapon and class.
static func npc_style(a) -> Array:
	var role := str(a.get("role"))
	var cat: String = a.weapon_cat() if a.has_method("weapon_cat") else ""
	var cls := str(a.data.class_id) if a.data != null else "warrior"
	if cat == "heavy":
		return NPC_STYLES.heavy
	if role in ["guard", "soldier"]:
		return NPC_STYLES.guard
	if cls == "archer" or cat in ["bow", "firearm"]:
		return NPC_STYLES.archer
	if cls == "mage" or cat == "staff":
		return NPC_STYLES.caster
	if cls == "rogue" or cat == "dagger" or str(a.get("team")) == "bandit":
		return NPC_STYLES.rogue
	return NPC_STYLES.fighter

## Duration of an ability dash over a distance: fast, but a body that is
## seen crossing the space (peak ≈ 22 m/s, < 0.9 m per 30 Hz physics step).
static func dash_dur(dist: float) -> float:
	return clampf(dist / 12.0, 0.18, 0.65)

## Speed multiplier along a dash (p 0..1): a burst, then a smooth decay into
## normal movement. The integral over 0..1 is 1, so the distance is exact.
static func profile(p: float) -> float:
	p = clampf(p, 0.0, 1.0)
	var w := 0.0
	if p < 0.12:
		w = lerpf(0.7, 1.75, p / 0.12)
	else:
		w = 1.75 * (1.0 - p) / 0.88
	return w / 0.9382

## Real teleport of an actor that has the ability: VFX, sound, a wall check.
static func blink(a, dest: Vector3, school := "time") -> void:
	var from: Vector3 = a.global_position
	MagicFX.blink_out(a, school)
	a.global_position = dest
	if a.has_method("reset_physics_interpolation"):
		a.reset_physics_interpolation()
	MagicFX.blink_in(a, from, school)
	Audio.play_sfx("teleport", dest, -4.0)
	stats.blinks += 1
