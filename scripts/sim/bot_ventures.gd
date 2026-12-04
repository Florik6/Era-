class_name BotVentures
extends Node
## FACTIONS & RIFTS §12 — bots use the new content by their own choice.
## Who does what depends on character (archetype), class, level, faction and
## current state (health, being in a fight):
##  * rift expeditions — a bold, healthy bot near an open rift walks into the
##    ring and vanishes from the world; after a while it comes back with a real
##    item in its saved inventory and experience, or never returns. Distant
##    records do the same in the background;
##  * era activities — characters take the activities of their era that fit
##    them (defenders defend, hunters hunt, seekers search, mages run the
##    devices) and gain renown and levels; the Chronicle tells about it;
##  * faction relations — activities done for an organisation build the
##    character's standing with it; a free character with enough standing joins;
##  * escorting allies — a caravan on the road picks up a fitting bot nearby
##    as a guard: it keeps beside the merchant, fights whoever attacks him,
##    falls back when badly hurt and is paid in experience and renown on arrival.
## (Bots also duel at tourneys, answer calls for defence and race the hero for
## hunt targets — EraActivities; dig relic caches — RelicHunters; fight over
## control points — Territory.)

const RIFT_DAYS := Vector2(0.08, 0.2)      # game days inside a rift
const RIFT_SEEK_R := 70.0
const BOLD := ["ambitious", "hunter", "treasure", "defender", "aggressive", "explorer"]
const ACT_FIT := {"defender": ["defend", "duel"], "ambitious": ["duel", "hunt", "clear"], "hunter": ["hunt", "clear"],
	"treasure": ["search", "expedition"], "explorer": ["search", "expedition", "activate"], "gatherer": ["search", "activate"],
	"aggressive": ["clear", "duel"], "vengeful": ["clear", "hunt"]}
const JOIN_STANDING := 30.0
const ESCORT := ["defender", "ambitious", "hunter", "aggressive", "vengeful"]
const ESCORT_SEEK_R := 70.0
const ESCORT_RETREAT := 0.3        # HP share at which an escort falls back

static var inst: BotVentures = null

var world
var d := {}          # {in_rift: {rec_id: {until, rift, pid, x, z}}, stats: {...}}
var _t := 0.0
var _bg := 0.0

func setup(w) -> void:
	world = w
	inst = self
	if Game.mode != "world":
		return
	if not Game.world_state.has("ventures"):
		Game.world_state["ventures"] = {}
	d = Game.world_state.ventures
	if not d.has("in_rift"):
		d["in_rift"] = {}
	if not d.has("stats"):
		d["stats"] = {"entered": 0, "returned": 0, "lost": 0, "acts": 0, "joined": 0}
	for k in ["escorts", "escorts_done", "escorts_fled"]:
		if not d.stats.has(k):
			d.stats[k] = 0
	if not Events.world_event_ended.is_connected(_on_event_ended):
		Events.world_event_ended.connect(_on_event_ended)

func save_state() -> void:
	if Game.mode == "world":
		Game.world_state.ventures = d

static func in_rift(r: Dictionary) -> bool:
	return r.get("in_rift", false) == true

func _rift_nodes() -> Array:
	var out: Array = []
	for pid in world.poi_nodes.keys():
		var n = world.poi_nodes[pid]
		if n != null and is_instance_valid(n) and n.type == "rift":
			out.append(n)
	return out

## Would this bot dare a rift now?
func wants_rift(n) -> bool:
	if n == null or not is_instance_valid(n) or n.is_dead or n.get("record") == null or not (n.record is Dictionary) or n.record.is_empty():
		return false
	var r: Dictionary = n.record
	if in_rift(r) or n.has_meta("act_q") or n.has_meta("act_rival") or n.has_meta("act_bot") or n.get("hunting_player") or n.hp < n.max_hp * 0.7:
		return false      # busy with an activity (a rival hunt, the lists) — not leaving for a rift now
	if n.get("brain") == null or n.brain.goal in ["fight", "flee"] or float(n.combat_t) < 5.0 or n.has_meta("escorting"):
		return false
	if not (str(r.get("archetype", "")) in BOLD or r.get("relic_hunter", false)):
		return false
	return int(n.level) >= world.spawner.era_level_range().x + 2

# ================================================================== active bots → rifts
func _process(delta: float) -> void:
	if Game.mode != "world" or world == null or world.player == null or d.is_empty():
		return
	_t += delta
	_bg += delta
	if _t >= 1.0:
		_t = 0.0
		if world.dimension == "":
			_tick_active()
			_tick_escorts()
		_tick_returns()
	if _bg >= 6.0:
		_background(_bg)
		_bg = 0.0

func _tick_active() -> void:
	var rifts := _rift_nodes()
	if rifts.is_empty() or world.sim == null:
		return
	for id in world.sim.active.keys():
		var n = world.sim.active[id]
		if not is_instance_valid(n) or n.is_dead:
			continue
		var target = n.get_meta("venture_rift") if n.has_meta("venture_rift") else null
		if target != null and is_instance_valid(target):
			if not wants_rift(n) and n.brain.goal in ["fight", "flee"]:
				n.remove_meta("venture_rift")      # a fight comes first
				continue
			var dd: float = Vector2(n.global_position.x, n.global_position.z).distance_to(Vector2(target.global_position.x, target.global_position.z))
			if dd < 2.6:
				enter_rift(n, target)
			elif n.brain.goal != "travel" or n.brain.dest.distance_to(target.global_position) > 2.0:
				n.brain.walk_to(target.global_position, 30.0)
			continue
		if not wants_rift(n) or randf() > 0.08:
			continue
		for rn in rifts:
			if rn.global_position.distance_to(n.global_position) < RIFT_SEEK_R and int(rn._st().get("cleared_day", -99)) != Game.day():
				n.set_meta("venture_rift", rn)
				n.brain.walk_to(rn.global_position, 30.0)
				break

## The bot steps into the ring and leaves the world for a while.
func enter_rift(n, rn) -> void:
	var r: Dictionary = n.record
	world.sim._sync_back(n)
	var title: String = rn.rift_title() if rn.has_method("rift_title") else "Разлом"
	var days: float = randf_range(RIFT_DAYS.x, RIFT_DAYS.y)
	r["in_rift"] = true
	r.pos = [rn.global_position.x, rn.global_position.z]
	d.in_rift[str(r.id)] = {"until": Game.game_time + days, "rift": title, "pid": str(rn.data.get("id", "")), "x": rn.global_position.x, "z": rn.global_position.z}
	d.stats.entered = int(d.stats.entered) + 1
	VFX.ring(rn.global_position, 4.0, Color(0.65, 0.3, 1.0), 0.6)
	Audio.play_sfx("portal_enter", rn.global_position)
	Chronicle.record("rift_entered", [{"id": r.id, "name": r.name}], {"pos": r.pos, "extra": {"rift": title}})
	if world.player.global_position.distance_to(rn.global_position) < 60.0:
		Events.notify.emit("%s шагнул(а) в разлом «%s»." % [n.display_name, title], Color(0.75, 0.55, 1.0))
	world.sim.active.erase(str(r.id))
	n.queue_free()

## Records whose time inside is up come back — or not.
func _tick_returns() -> void:
	for id in d.in_rift.keys():
		var v: Dictionary = d.in_rift[id]
		if Game.game_time < float(v.until):
			continue
		d.in_rift.erase(id)
		var r: Dictionary = world.legends.record(id)
		if r.is_empty():
			continue
		r.erase("in_rift")
		resolve_rift(r, str(v.rift), Vector3(float(v.x), 0, float(v.z)))

## Outcome of a bot's expedition: survival depends on level against the era.
func resolve_rift(r: Dictionary, title: String, at: Vector3) -> bool:
	var lr: Vector2i = world.spawner.era_level_range()
	var edge: float = float(int(r.level) - lr.x) / maxf(1.0, float(lr.y - lr.x))
	var p_ok: float = clampf(0.55 + edge * 0.4 + float(r.get("hp_frac", 1.0)) * 0.05, 0.35, 0.92)
	if randf() < p_ok:
		var it: Dictionary = ItemDB.random_for_era(Profile.current_era, int(r.level), "elite", 0.35)
		if r.data.size() > 0 and not it.is_empty():
			var cd := CharData.new()
			cd.from_dict(r.data)
			cd.inv.add(it)
			r.data = cd.to_dict()
		world.sim._gain(r, 140)
		r.renown = float(r.get("renown", 0.0)) + 6.0
		r.pos = [at.x + randf_range(-4, 4), at.z + randf_range(-4, 4)]
		d.stats.returned = int(d.stats.returned) + 1
		Chronicle.record("rift_returned", [{"id": r.id, "name": r.name}], {"pos": r.pos, "extra": {"rift": title, "item": ItemDB.display_name(it) if not it.is_empty() else "—"}})
		return true
	d.stats.lost = int(d.stats.lost) + 1
	world.legends.on_death(r, "разлом «%s»" % title, "", at)
	Chronicle.record("rift_lost", [{"id": r.id, "name": r.name}], {"pos": [at.x, at.z], "extra": {"rift": title}})
	return false

# ================================================================== escorting allies
## Would this bot guard a caravan now? Character, health and current state decide.
func wants_escort(n) -> bool:
	if n == null or not is_instance_valid(n) or n.is_dead or n.get("brain") == null or not n.brain.has_method("walk_to"):
		return false
	var r: Dictionary = n.record if n.get("record") is Dictionary else {}
	if r.is_empty() or in_rift(r) or n.get("role") != "bot":
		return false
	if n.has_meta("act_q") or n.has_meta("act_rival") or n.has_meta("venture_rift") or n.has_meta("escorting") or n.has_meta("wounded"):
		return false
	if Game.is_enemy(n, world.player) or n.hp < n.max_hp * 0.6 or n.brain.goal in ["fight", "flee"]:
		return false
	return str(r.get("archetype", "")) in ESCORT

func _tick_escorts() -> void:
	if world.get("director") == null or world.director == null or world.sim == null:
		return
	for e in world.director.events:
		if str(e.get("type", "")) != "caravan":
			continue
		var leader = e.data.get("leader")
		if leader == null or not is_instance_valid(leader) or leader.is_dead:
			continue
		var g = e.data.get("bot_escort")
		if g == null or not is_instance_valid(g) or g.is_dead:
			e.data.erase("bot_escort")
			g = _find_escort(leader)
			if g == null:
				continue
			e.data["bot_escort"] = g
			g.set_meta("escorting", str(e.id))
			d.stats.escorts = int(d.stats.escorts) + 1
			if world.player.global_position.distance_to(leader.global_position) < 80.0:
				Events.notify.emit("%s присоединяется к охране каравана." % g.display_name, Color(0.6, 0.9, 1.0))
		_guard(e, g, leader)

func _find_escort(leader):
	var best = null
	var bd := ESCORT_SEEK_R
	for id in world.sim.active.keys():
		var n = world.sim.active[id]
		if not wants_escort(n):
			continue
		var dd: float = n.global_position.distance_to(leader.global_position)
		if dd < bd:
			bd = dd
			best = n
	return best

## One second of guard duty: fall back when badly hurt, fight whoever is on the
## merchant, otherwise keep at his side.
func _guard(e: Dictionary, g, leader) -> void:
	if g.hp < g.max_hp * ESCORT_RETREAT:
		_release(g)
		e.data.erase("bot_escort")
		d.stats.escorts_fled = int(d.stats.escorts_fled) + 1
		if world.player.global_position.distance_to(g.global_position) < 80.0:
			Events.notify.emit("%s тяжело ранен(а) и отходит от каравана." % g.display_name, Color(1.0, 0.7, 0.4))
		return
	var threat := false
	for a in Game.actors_near(leader.global_position, 14.0):
		if is_instance_valid(a) and not a.is_dead and a != g and Game.is_enemy(leader, a):
			g.add_aggro(a, 30.0)
			threat = true
	if g.brain.goal == "fight":
		return
	if threat:
		g.brain.think_t = 0.0      # someone is on the merchant: decide now, do not walk on
		return
	# keep pace: aim where the merchant will be in a second (this runs once a
	# second; a point taken where he stands now is already behind him). A short
	# errand keeps the bot thinking, so it still notices an attack on the way.
	var side: Vector3 = Vector3(2.5, 0, -1.5)
	var lv: Vector3 = leader.velocity if leader.get("velocity") is Vector3 else Vector3.ZERO
	lv.y = 0.0
	var dest: Vector3 = leader.global_position + side + lv
	if g.global_position.distance_to(dest) > 2.0:
		g.brain.walk_to(dest, 1.2)

func _release(g) -> void:
	if g == null or not is_instance_valid(g):
		return
	g.remove_meta("escorting")
	if g.get("brain") != null and g.brain.goal == "travel":
		g.brain.goal = "idle"

## The caravan is over: a guard who saw it home is paid in experience and renown.
func _on_event_ended(e: Dictionary) -> void:
	if world == null or str(e.get("type", "")) != "caravan":
		return
	var g = e.get("data", {}).get("bot_escort")
	if g == null or not is_instance_valid(g):
		return
	_release(g)
	var leader = e.data.get("leader")
	var arrived: bool = false
	if leader != null and is_instance_valid(leader) and not leader.is_dead:
		var dv: Vector3 = e.data.dest - leader.global_position
		arrived = Vector2(dv.x, dv.z).length() < 14.0
	if not arrived or g.is_dead:
		return
	var r: Dictionary = g.record if g.get("record") is Dictionary else {}
	if r.is_empty():
		return
	# a live bot: its own CharData is the truth, the record is synced from it
	if g.get("data") != null:
		g.data.add_xp(60)
		g.level = g.data.level
	world.sim._sync_back(g)
	r.renown = float(r.get("renown", 0.0)) + 2.0
	d.stats.escorts_done = int(d.stats.escorts_done) + 1
	Chronicle.record("activity_done", [{"id": r.id, "name": r.name}], {"pos": r.pos, "extra": {"activity": "охрана каравана"}})

# ================================================================== background: activities and standing
func _background(dt: float) -> void:
	if world.legends == null or world.legends.recs.is_empty():
		return
	var ids: Array = world.legends.recs.keys()
	var acts: Array = EraActivities.of_era(Profile.current_era)
	for i in 3:
		var r: Dictionary = world.legends.recs[ids[randi() % ids.size()]]
		if not r.get("alive", true) or in_rift(r) or world.sim.active.has(r.id) or r.get("role", "") == "boss":
			continue
		if randf() > 0.06 * dt:
			continue
		var fit: Array = ACT_FIT.get(str(r.get("archetype", "")), [])
		if fit.is_empty():
			continue
		var choices: Array = acts.filter(func(a): return str(EraActivities.ACTS[a].core) in fit)
		if choices.is_empty():
			continue
		do_activity(r, str(choices[randi() % choices.size()]))

## A background character takes an era activity: success by level, standing
## with the organisation that offers it; enough standing makes a free one join.
func do_activity(r: Dictionary, id: String) -> bool:
	var df: Dictionary = EraActivities.ACTS.get(id, {})
	if df.is_empty():
		return false
	var lr: Vector2i = world.spawner.era_level_range()
	var ok: bool = randf() < clampf(0.5 + float(int(r.level) - lr.x) * 0.04, 0.3, 0.9)
	if not ok:
		return false
	world.sim._gain(r, 50)
	r.renown = float(r.get("renown", 0.0)) + 2.0
	var fid: String = str(df.fac)
	if not r.has("standing"):
		r["standing"] = {}
	r.standing[fid] = float(r.standing.get(fid, 0.0)) + 10.0
	d.stats.acts = int(d.stats.acts) + 1
	Chronicle.record("activity_done", [{"id": r.id, "name": r.name}], {"pos": r.pos, "extra": {"activity": df.name}})
	if str(r.get("faction", "")) == "" and float(r.standing[fid]) >= JOIN_STANDING and r.get("role", "") != "soldier":
		r.faction = fid
		d.stats.joined = int(d.stats.joined) + 1
		Chronicle.record("faction_join", [{"id": r.id, "name": r.name}], {"extra": {"faction": DBEras.faction(fid).name}})
	return true
