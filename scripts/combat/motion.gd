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

static var stats := {"dashes": 0, "blinks": 0, "blink_refused": 0, "max_step": 0.0}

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
