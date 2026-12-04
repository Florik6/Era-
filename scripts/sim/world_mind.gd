class_name WorldMind
extends Node
## WORLD MIND 2.0 — the living director. An offline, rule-based mind of the
## world (state machines, utility scoring, persistent memory — no network,
## no language model needed):
##
##  * World Observer      — where the hero is, what he does, how fights go
##                          (fight log: hits and seconds to kill a boss,
##                          damage taken, magic and Legendary Arts used);
##  * Power Analyzer      — ACTUAL power (WMPower: real damage, gear, magic,
##                          defence, practical evidence) → five categories;
##  * Known Power         — what people KNOW: deeds become rumours only when
##                          someone witnessed them; rumours reach the nearest
##                          town, traders carry them to neighbours, guards
##                          report to the town's faction, guilds share it,
##                          mages feel loud magic (they learn the strength,
##                          not the place); each town exaggerates or
##                          underestimates in its own way;
##  * Karma               — kind or cruel deeds, separate from power and fame;
##  * World Pace          — calm / interest / tension / danger / climax /
##                          recovery; nothing starts during menus, cutscenes,
##                          fights or healing; no climax right after a climax;
##  * Contextual Director — scores every allowed scenario of the era by the
##                          real context (power, fame, karma, region, night,
##                          pace, faction stance, recent memory) and explains
##                          its choice in a decision log;
##  * NPC Initiative      — the initiator walks up, stops at talking distance
##                          and speaks: Согласиться / Подробнее / Предложить
##                          другого / Отказаться (+ prepare / scout for
##                          trials). A refusal does not end the NPC's story:
##                          it hires someone, goes alone, calls guards,
##                          keeps watching or postpones;
##  * Consequences        — results, refusals, karma and flags are kept in
##                          the profile and in the Chronicle (causal chains:
##                          a flag set by one scenario enables another).
## The hunts (WMHunt), the special cores (WMCores) and the divine trials
## (WMDivine) are separate modules owned by this node.

static var inst: WorldMind = null
static var stats := {"decisions": 0, "started": 0, "accepted": 0, "refused": 0, "alt": 0, "missed": 0, "done": 0, "failed": 0,
	"deeds": 0, "rumours": 0, "spread": 0, "observed": 0}

const PACE_NAMES := {"calm": "Спокойствие", "interest": "Интерес", "tension": "Напряжение", "danger": "Опасность", "climax": "Кульминация", "recovery": "Восстановление"}
## scenario categories allowed in each pace state
const PACE_CATS := {
	"calm": ["social", "explore", "economy", "odd", "history", "personal", "legend", "danger"],
	"interest": ["social", "explore", "economy", "odd", "history", "personal", "legend", "danger"],
	"tension": ["danger", "personal", "legend", "social"],
	"danger": [], "climax": [],
	"recovery": ["economy", "social"]}
## real seconds between World Mind scenarios (НАСТРОЙКИ → РАЗУМ МИРА → Динамические события)
const GAP := {"calm": 300.0, "balanced": 170.0, "active": 95.0}
const CLIMAX_GAP := 480.0          # no new legendary / danger climax this soon after one
const RECOVERY_AFTER_DANGER := 45.0
const RECOVERY_AFTER_CLIMAX := 120.0
const MEMORY_N := 10
const APPROACH_SPAWN := 30.0
const TALK_DIST := 3.2
const RUMOUR_SPEED := 6000.0      # metres of road per game day for news
const SPREAD_EVERY := 0.12        # game days between trader hops
const TOWN_R := 450.0             # who counts as "local" to a settlement
const MAGE_FACTIONS := ["ash_circle", "alchemists", "clockmakers", "engineers", "experimenters", "institute", "chronowalkers", "nexus"]

var world
var g := {}                  # cross-era state (Profile.world_mind)
var loc := {}                # this era's world (Game.world_state.world_mind)
var power := {}              # last evaluation (WMPower.evaluate)
var pace := "calm"
var pace_t := 0.0
var since_event := 0.0
var since_climax := 9999.0
var _rec_until := 0.0
var _obs_t := 0.0
var _pow_t := 0.0
var _dir_t := 0.0
var _spread_t := 0.0
var _was := ""                # last observed activity
var fights := {}              # boss actor_id -> {t0, hits, taken, name}
var events: Array = []        # live scenario instances
var decisions: Array = []     # explainable decision log
var cores                     # WMCores
var hunt                      # WMHunt
var divine                    # WMDivine
var forced_ctx := {}          # tests can pin context keys
var director_on := true       # tests drive scenarios by hand

# =================================================================== setup
func setup(w) -> void:
	world = w
	inst = self
	process_mode = Node.PROCESS_MODE_PAUSABLE
	# automated tests of other systems: no spontaneous scenarios (an NPC
	# walking up opens a dialog, and a dialog pauses the game). Not set on a phone.
	if OS.get_environment("ERA_WM_DIRECTOR") == "off":
		director_on = false
	g = Profile.world_mind
	_defaults()
	if Game.mode == "world":
		if not Game.world_state.has("world_mind"):
			Game.world_state["world_mind"] = {}
		loc = Game.world_state.world_mind
		for k in ["known_s", "rumours"]:
			if not loc.has(k):
				loc[k] = {} if k == "known_s" else []
	cores = WMCores.new(self)
	hunt = WMHunt.new(self)
	divine = WMDivine.new(self)
	Events.actor_damaged.connect(_on_damaged)
	Events.actor_killed.connect(_on_killed)
	Events.boss_engaged.connect(_on_boss_engaged)
	Events.boss_defeated.connect(_on_boss_defeated)
	Events.quest_completed.connect(_on_quest_completed)
	Events.chronicle.connect(_on_chronicle)
	Events.item_equipped.connect(_on_gear_changed)
	Events.level_up.connect(_on_gear_changed)
	call_deferred("_restore")

## After a load: World Mind quests in the journal get their live side back
## (trial foes, divine arenas); era-core scenarios rebuild in EraActivities.
func _restore() -> void:
	if world == null or world.quests == null:
		return
	for q in world.quests.active():
		if not q.has("wm_ev"):
			continue
		var sid := str(q.get("wm_sid", ""))
		var s := DBWorldMind.scen(sid)
		if s.is_empty() or not ev_by_id(str(q.wm_ev)).is_empty():
			continue
		var ev := {"id": str(q.wm_ev), "sid": sid, "state": "active", "t": 0.0, "npc": null, "data": {}, "far_t": 0.0, "wait_t": 0.0, "qid": str(q.id)}
		events.append(ev)
		if str(s.core) == "trial":
			cores.restore_trial(ev, q)
		elif str(s.core) == "divine":
			divine.restore(ev, q)

func _on_gear_changed(a, _x = null) -> void:
	if a == pl():
		_pow_t = 99.0

func _exit_tree() -> void:
	if inst == self:
		inst = null

func _defaults() -> void:
	var defs := {"ver": 1, "actual": {"tier": 1, "score": 0.0, "day": 0.0}, "peak_tier": 1, "karma": 0.0, "deeds": [],
		"practice": {"boss_kills": [], "bosses_total": 0, "elite_kills": 0}, "magic_uses": 0, "arts_uses": 0, "mythic_seen": 0,
		"known_f": {}, "scen": {}, "memory": [], "flags": {}, "cons": [], "hunts": {}, "hunters": {}, "hunt_seq": 0,
		"divine": {"wins": [], "open": {}, "refused": {}}, "fplan": {}, "bosses_era": {}, "kills_innocent": 0, "mercy": 0, "helped": 0}
	for k in defs:
		if not g.has(k):
			g[k] = defs[k]

func save_state() -> void:
	if Game.mode == "world":
		Game.world_state.world_mind = loc
	Profile.world_mind = g

func pl():
	return world.player if world != null else null

func setting(k: String, def: String) -> String:
	var v = Settings.get(k)
	return str(v) if v != null and str(v) != "" else def

## Notifications: all / major / min (НАСТРОЙКИ → РАЗУМ МИРА → Уведомления)
func say(text: String, col: Color, major := false) -> void:
	var lvl := setting("wm_notify", "all")
	if lvl == "min" and not major:
		return
	if lvl == "major" and not major and col.r < 0.95:
		return
	Events.notify.emit(text, col)

func flag(k: String) -> bool:
	return g.flags.has(k)

func set_flag(k: String, v = true) -> void:
	g.flags[k] = v

func consequence(sid: String, text: String, kind := "event") -> void:
	g.cons.append({"day": Game.game_time, "era": Profile.current_era, "sid": sid, "text": text, "kind": kind})
	while g.cons.size() > 80:
		g.cons.pop_front()

func log_decision(entry: Dictionary) -> void:
	entry["day"] = snappedf(Game.game_time, 0.001)
	decisions.append(entry)
	while decisions.size() > 40:
		decisions.pop_front()

# =================================================================== observer
func _process(delta: float) -> void:
	if world == null or Game.mode != "world" or pl() == null or not is_instance_valid(pl()):
		return
	since_event += delta
	since_climax += delta
	pace_t += delta
	_obs_t += delta
	_pow_t += delta
	_dir_t += delta
	_spread_t += delta
	if _obs_t >= 0.25:
		var dt := _obs_t
		_obs_t = 0.0
		_observe()
		_tick_events(dt)
		if cores != null:
			cores.tick(dt)
		if divine != null:
			divine.tick(dt)
	if _pow_t >= 6.0:
		_pow_t = 0.0
		evaluate_power()
	if _spread_t >= 2.0:
		_spread_t = 0.0
		_deliver_rumours()
		if hunt != null:
			hunt.tick_world(2.0)
	if _dir_t >= 5.0:
		_dir_t = 0.0
		director_tick()

func busy_reason() -> String:
	if pl().is_dead:
		return "герой пал"
	if world.dimension != "":
		return "другое измерение"
	if world.ui != null and world.ui.top_name() != "":
		return "открыто меню"
	var cin = world.sys("cinematic") if world.has_method("sys") else null
	if cin != null and cin.has_method("is_playing") and cin.is_playing():
		return "кат-сцена"
	if pl().combat_t < 4.0:
		return "идёт бой"
	return ""

## Pace state machine (§20).
func _observe() -> void:
	var p = pl()
	var prev := pace
	var in_boss := false
	for bid in fights:
		in_boss = true
		break
	var trial_live: bool = cores != null and cores.climax_live()
	var nxt := pace
	if in_boss or trial_live or (divine != null and divine.live()):
		nxt = "climax"
	elif p.combat_t < 4.0:
		nxt = "danger"
	elif pace in ["danger", "climax"]:
		_rec_until = Game.game_time * Game.day_length + (RECOVERY_AFTER_CLIMAX if pace == "climax" else RECOVERY_AFTER_DANGER)
		nxt = "recovery"
	elif pace == "recovery" and Game.game_time * Game.day_length < _rec_until:
		nxt = "recovery"
	elif hunt != null and hunt.tension():
		nxt = "tension"
	elif _pending_interest():
		nxt = "interest"
	else:
		nxt = "calm"
	if p.hp < p.max_hp * 0.45 and nxt in ["calm", "interest"]:
		nxt = "recovery"          # the hero is healing: give him room
	if nxt != prev:
		if prev == "climax":
			since_climax = 0.0
		pace = nxt
		pace_t = 0.0
	# what the hero is doing (for the decision context)
	var act := "explore"
	if pace == "danger" or pace == "climax":
		act = "fight"
	elif CityPeace.inst != null and CityPeace.inst.city_at(p.global_position, 20.0) != null:
		act = "town"
	_was = act

## §33: a returning rival does not barge into another scene — World Mind
## picks the moment (no offer or approach pending, no hunter or trial on
## stage, no fight, no menu). "" = now is a good moment, else the reason.
func rival_moment(rid: String = "") -> String:
	var why := busy_reason()
	if why == "" and _pending_interest():
		why = "к герою уже идут с другим делом"
	if why == "" and hunt != null and not hunt.live.is_empty():
		why = "рядом охотник за героем"
	if why == "" and cores != null and cores.climax_live():
		why = "идёт особое испытание"
	if why != "":
		return why
	log_decision({"kind": "rival", "rid": rid, "why": "подходящий момент: герой свободен, вокруг тихо"})
	return ""

func _pending_interest() -> bool:
	for ev in events:
		if str(ev.state) in ["approach", "offer", "omen", "linger"]:
			return true
	return false

# =================================================================== power
func practice() -> Dictionary:
	return g.practice

func evaluate_power() -> Dictionary:
	power = WMPower.evaluate(pl(), g.practice)
	var t: int = int(power.get("tier", 1))
	var cur: int = int(g.actual.tier)
	# hysteresis: up at once, down only below the line by a margin
	if t < cur and float(power.score) > float(WMPower.TIER_AT[cur]) - 0.25:
		t = cur
	g.actual = {"tier": t, "score": float(power.get("score", 0.0)), "day": Game.game_time, "reasons": power.get("reasons", [])}
	g.peak_tier = maxi(int(g.peak_tier), t)
	return power

func actual_tier() -> int:
	if forced_ctx.has("tier"):
		return int(forced_ctx.tier)
	return int(g.actual.get("tier", 1))

# =================================================================== known power
## Every town has its own way of telling stories: −0.8 (underestimates) … +0.9 (exaggerates).
static func bias_of(key: String) -> float:
	return float(hash(key + "wm_bias") % 170) / 100.0 - 0.8

func _nearest_settlements(p: Vector3, n: int) -> Array:
	var arr: Array = []
	if world.gen == null:
		return arr
	for s in world.gen.settlements:
		arr.append([Vector2(s.pos.x, s.pos.y).distance_to(Vector2(p.x, p.z)), s])
	arr.sort_custom(func(a, b): return a[0] < b[0])
	return arr.slice(0, n)

func known_entry(sid: String) -> Dictionary:
	return loc.known_s.get(sid, {})

## What a settlement believes: the shown tier bent by its bias, less when sure.
func est_of(e: Dictionary, key: String) -> float:
	if e.is_empty():
		return 0.0
	var conf: float = float(e.get("conf", 0.0))
	return clampf(float(e.tier) + bias_of(key) * (1.15 - conf), 0.0, 5.0)

## Known power where the hero is now (local people, travellers on the roads).
func known_here(p = null) -> float:
	if forced_ctx.has("known"):
		return float(forced_ctx.known)
	var at: Vector3 = p if p is Vector3 else pl().global_position
	var near := _nearest_settlements(at, 2)
	if near.is_empty():
		return 0.0
	var s0 = near[0][1]
	if float(near[0][0]) < TOWN_R:
		return est_of(known_entry(s0.id), s0.id)
	# on the road: what the nearest towns say, a bit vaguer
	var acc := 0.0
	for x in near:
		acc += est_of(known_entry(x[1].id), x[1].id)
	return acc / float(near.size()) * 0.85

func known_by_faction(fid: String) -> float:
	var e: Dictionary = g.known_f.get(fid, {})
	return est_of(e, fid)

func mythic_known_here() -> bool:
	if forced_ctx.has("mythic"):
		return bool(forced_ctx.mythic)
	var near := _nearest_settlements(pl().global_position, 2)
	for x in near:
		if bool(known_entry(x[1].id).get("mythic", false)):
			return true
	for f in DBEras.factions_of(Profile.current_era):
		if bool(g.known_f.get(f, {}).get("mythic", false)):
			return true
	return false

## Somebody saw the hero do something notable. Only witnessed deeds spread.
func deed(kind: String, at: Vector3, weight: float = 1.0, text: String = "") -> void:
	var p = pl()
	if p == null:
		return
	if power.is_empty():
		evaluate_power()
	var shown: float = float(actual_tier())
	if kind in ["elite", "fight"]:
		shown = minf(shown, 2.5 + weight)
	var mythic: bool = str(p.weapon().get("mythic", "")) != ""
	var wit := 0
	for a in Game.actors_near(at, 35.0):
		if a == p or a.is_dead or a.get("kind") == "beast" or a.get("kind") == "boss":
			continue
		if a.get("role") in ["villager", "trader", "guard", "soldier", "bot", "enemy", "hunter"]:
			wit += 1
	stats.deeds += 1
	g.deeds.append({"kind": kind, "tier": shown, "w": weight, "day": Game.game_time, "era": Profile.current_era, "pos": [at.x, at.z], "wit": wit, "mythic": mythic, "text": text})
	while g.deeds.size() > 40:
		g.deeds.pop_front()
	if mythic and wit > 0:
		g.mythic_seen = int(g.mythic_seen) + 1
	# a loud deed of a strong mage is felt by mage guilds — strength, not place
	if (kind in ["boss", "magic"] and int(g.magic_uses) > 0 and shown >= 3.0) or (mythic and kind == "boss"):
		for f in DBEras.factions_of(Profile.current_era):
			if f in MAGE_FACTIONS:
				_learn_faction(f, shown, 0.25, mythic, "магическое наблюдение")
	if wit == 0:
		return
	var near := _nearest_settlements(at, 1)
	if near.is_empty():
		return
	var s = near[0][1]
	var delay: float = maxf(0.015, float(near[0][0]) / RUMOUR_SPEED)
	loc.rumours.append({"s": s.id, "tier": shown, "mythic": mythic, "conf": clampf(0.2 + 0.08 * wit * weight, 0.2, 0.6), "at": Game.game_time + delay, "src": "очевидцы", "kind": kind})
	stats.rumours += 1

func _learn_settlement(sid: String, tier: float, conf: float, mythic: bool, src: String) -> void:
	var e: Dictionary = loc.known_s.get(sid, {"tier": 0.0, "conf": 0.0, "mythic": false, "src": []})
	var c0: float = float(e.conf)
	e.tier = (float(e.tier) * c0 + tier * conf) / maxf(0.01, c0 + conf) if c0 > 0.0 else tier
	e.conf = clampf(c0 + conf * (1.0 - c0), 0.0, 1.0)
	e.mythic = bool(e.mythic) or mythic
	e.day = Game.game_time
	if not src in e.src:
		e.src.append(src)
	loc.known_s[sid] = e

func _learn_faction(fid: String, tier: float, conf: float, mythic: bool, src: String) -> void:
	if fid == "":
		return
	var e: Dictionary = g.known_f.get(fid, {"tier": 0.0, "conf": 0.0, "mythic": false, "src": []})
	var c0: float = float(e.conf)
	e.tier = (float(e.tier) * c0 + tier * conf) / maxf(0.01, c0 + conf) if c0 > 0.0 else tier
	e.conf = clampf(c0 + conf * (1.0 - c0), 0.0, 1.0)
	e.mythic = bool(e.mythic) or mythic
	e.day = Game.game_time
	if not src in e.src:
		e.src.append(src)
	g.known_f[fid] = e
	stats.observed += 1

## Rumours reach towns; traders carry them on; guards tell the town's faction.
func _deliver_rumours() -> void:
	var now := Game.game_time
	for i in range(loc.rumours.size() - 1, -1, -1):
		var r: Dictionary = loc.rumours[i]
		if float(r.at) > now:
			continue
		loc.rumours.remove_at(i)
		_learn_settlement(str(r.s), float(r.tier), float(r.conf), bool(r.mythic), str(r.src))
		var owner: String = world.factions.settlement_owner(str(r.s)) if world.factions else ""
		if owner != "":
			_learn_faction(owner, float(r.tier), float(r.conf) * 0.8, bool(r.mythic), "городская стража")
	if now - float(loc.get("spread_day", 0.0)) < SPREAD_EVERY or world.gen == null:
		return
	loc.spread_day = now
	# traders and travellers: every town that knows tells its two nearest neighbours
	var known_ids: Array = loc.known_s.keys()
	for sid in known_ids:
		var e: Dictionary = loc.known_s[sid]
		if float(e.conf) < 0.15:
			continue
		var s = world._settlement(str(sid))
		if s == null:
			continue
		var nb := _nearest_settlements(Vector3(s.pos.x, 0, s.pos.y), 3)
		for x in nb:
			if x[1].id == sid:
				continue
			var ex: Dictionary = loc.known_s.get(x[1].id, {})
			if not ex.is_empty() and float(ex.conf) >= float(e.conf) * 0.7:
				continue
			_learn_settlement(x[1].id, float(e.tier), float(e.conf) * 0.45, bool(e.mythic), "торговцы")
			stats.spread += 1
	# guilds: factions of the era share what their members heard
	for f in DBEras.factions_of(Profile.current_era):
		var ef: Dictionary = g.known_f.get(f, {})
		if ef.is_empty() or float(ef.conf) < 0.3:
			continue
		for o in DBEras.factions_of(Profile.current_era):
			if o != f and not world.factions.at_war(f, o) and float(g.known_f.get(o, {}).get("conf", 0.0)) < float(ef.conf) * 0.5:
				_learn_faction(o, float(ef.tier), float(ef.conf) * 0.3, bool(ef.mythic), "гильдии")

## A faction representative met the hero face to face: it now knows exactly.
func reveal_to(fid: String) -> void:
	_learn_faction(fid, float(actual_tier()), 0.9, str(pl().weapon().get("mythic", "")) != "", "личная встреча")
	var near := _nearest_settlements(pl().global_position, 1)
	if not near.is_empty():
		_learn_settlement(near[0][1].id, float(actual_tier()), 0.5, str(pl().weapon().get("mythic", "")) != "", "личная встреча")

# =================================================================== karma
func add_karma(v: float, why: String) -> void:
	g.karma = clampf(float(g.karma) + v, -50.0, 50.0)
	if absf(v) >= 2.0:
		consequence("karma", "%s (%+.0f)" % [why, v], "karma")

func karma() -> float:
	if forced_ctx.has("karma"):
		return float(forced_ctx.karma)
	return float(g.karma)

# =================================================================== event hooks
func _on_damaged(target, amount: float, src, dtype: String) -> void:
	var p = pl()
	if p == null or src == null or not is_instance_valid(src):
		return
	var s = src
	if s.get("owner_actor") != null and is_instance_valid(s.owner_actor):
		s = s.owner_actor
	if s == p:
		if not dtype in ["slash", "pierce", "blunt", "crush", "physical"]:
			g.magic_uses = int(g.magic_uses) + 1
		if target != null and is_instance_valid(target) and fights.has(target.actor_id):
			fights[target.actor_id].hits = int(fights[target.actor_id].hits) + 1
	elif target == p:
		for bid in fights:
			fights[bid].taken = float(fights[bid].taken) + amount

func _on_boss_engaged(boss) -> void:
	if boss == null or not is_instance_valid(boss):
		return
	fights[boss.actor_id] = {"t0": Time.get_ticks_msec(), "hits": 0, "taken": 0.0, "name": str(boss.display_name)}

func _on_boss_defeated(boss) -> void:
	if boss == null:
		return
	var id: String = str(boss.actor_id) if is_instance_valid(boss) else ""
	var f: Dictionary = fights.get(id, {})
	fights.erase(id)
	if f.is_empty():
		return
	var ttk := float(Time.get_ticks_msec() - int(f.t0)) / 1000.0
	var rec := {"hits": int(f.hits), "ttk": snappedf(ttk, 0.1), "taken": snappedf(float(f.taken) / maxf(1.0, pl().max_hp), 0.01), "name": str(f.name), "day": Game.game_time}
	g.practice.boss_kills.append(rec)
	while g.practice.boss_kills.size() > 12:
		g.practice.boss_kills.pop_front()
	g.practice.bosses_total = int(g.practice.bosses_total) + 1
	var ek := str(Profile.current_era)
	g.bosses_era[ek] = int(g.bosses_era.get(ek, 0)) + 1
	var at: Vector3 = boss.global_position if is_instance_valid(boss) else pl().global_position
	evaluate_power()
	deed("boss", at, 1.5, "победа над %s за %d уд. (%.0f с)" % [str(f.name), int(f.hits), ttk])
	if hunt != null:
		hunt.on_deed("leader" if int(f.hits) <= 3 else "boss", at)

func _on_killed(victim, killer) -> void:
	if victim == null or not is_instance_valid(victim) or pl() == null:
		return
	var k = killer
	if k != null and is_instance_valid(k) and k.get("owner_actor") != null and is_instance_valid(k.owner_actor):
		k = k.owner_actor
	if k != pl():
		return
	if victim.get("elite") == true and victim.get("kind") != "boss":
		g.practice.elite_kills = int(g.practice.elite_kills) + 1
		deed("elite", victim.global_position, 0.6)
	# karma: innocents and surrendered foes
	var role = victim.get("role")
	if role in ["villager", "trader"] or (role in ["guard", "soldier"] and not victim.get("hunting_player") and victim.last_attacker != pl() and victim.get("team") != "duel"):
		g.kills_innocent = int(g.kills_innocent) + 1
		add_karma(-3.0, "убит мирный человек: %s" % str(victim.display_name))
		if hunt != null:
			hunt.on_deed("crime", victim.global_position)
	elif victim.get("yielding") == true or victim.get("spared_by") == "player":
		add_karma(-2.0, "добит сдавшийся противник")

func _on_quest_completed(q: Dictionary) -> void:
	if q.has("wm_ev"):
		_ev_finished(str(q.wm_ev), "done", q)
	elif pl() != null:
		deed("quest", pl().global_position, 0.3)
		if str(q.get("type", "")) in ["help", "rescue", "escort", "defend"]:
			add_karma(1.0, "помощь людям")

func _on_chronicle(ev: Dictionary) -> void:
	var t := str(ev.get("type", ""))
	var actors: Array = ev.get("actors", [])
	match t:
		"mercy":
			if "player" in actors:
				g.mercy = int(g.mercy) + 1
				add_karma(2.0, "пощада поверженному")
		"help":
			if "player" in actors:
				g.helped = int(g.helped) + 1
				add_karma(1.0, "помощь")
		"duel", "challenge_won":
			if "player" in actors and pl() != null:
				deed("duel", pl().global_position, 0.8)
		"settlement_captured", "battle", "invasion":
			# the world moves without the hero — and leaves a need behind (§22)
			var sid := str(ev.get("extra", {}).get("settlement", ""))
			set_flag("shortage", {"day": Game.game_time, "settlement": sid, "why": t})
		"legend_died":
			set_flag("legend_fell", Game.game_time)
		"rift_cleared":
			if "player" in actors and pl() != null:
				deed("rift", pl().global_position, 0.6)

## Legendary Arts used by the hero (ArtsFX / LegendaryArts call this).
func note_art() -> void:
	g.arts_uses = int(g.arts_uses) + 1

# =================================================================== context & director
func context() -> Dictionary:
	var p = pl()
	var at := "wild"
	if CityPeace.inst != null and CityPeace.inst.city_at(p.global_position, 30.0) != null:
		at = "town"
	elif world.has_method("sys") and world.sys("road_encounters") != null and world.sys("road_encounters").has_method("nearest_road_point"):
		var rp: Vector2 = world.sys("road_encounters").nearest_road_point(Vector2(p.global_position.x, p.global_position.z))
		if rp.distance_to(Vector2(p.global_position.x, p.global_position.z)) < 14.0:
			at = "road"
	var inj := 0
	if p.data and p.data.injuries is Array:
		for x in p.data.injuries:
			if not bool(x.get("treated", false)):
				inj += 1
	var c := {"tier": actual_tier(), "known": known_here(), "fame": float(p.data.fame) if p.data else 0.0, "karma": karma(),
		"magic": int(g.magic_uses) >= 3 or WMPower.weapon_dps(p).cat == "staff", "mythic": mythic_known_here(),
		"boss": int(g.bosses_era.get(str(Profile.current_era), 0)), "at": at, "night": Game.is_night(), "injured": inj > 0 or p.hp < p.max_hp * 0.5,
		"hunted": hunt != null and hunt.active_count() > 0, "rival": _rival_ready() != "", "ally": _ally_record() != "",
		"era": Profile.current_era, "pace": pace, "arts": int(g.arts_uses), "past": _past_reference() != "",
		"hostile_fac": _hostile_faction() != "", "betrayer": false}
	for k in forced_ctx:
		c[k] = forced_ctx[k]
	return c

func _rival_ready() -> String:
	for r in Rivals.all_recs():
		if str(r.get("state", "")) == "alive" and str(r.get("side", "")) == "enemy" and str(r.get("plan", {}).get("stage", "")) == "ready" and int(r.get("era_seen", -1)) == Profile.current_era:
			if Rivals.inst == null or not Rivals.inst.active.has(str(r.id)):
				return str(r.id)
	return ""

func _ally_record() -> String:
	for r in Rivals.all_recs():
		if str(r.get("side", "")) == "ally" and str(r.get("state", "")) == "alive":
			return str(r.id)
	return ""

func _past_reference() -> String:
	if not Profile.hall_of_legends.is_empty():
		return str(Profile.hall_of_legends.back().get("name", ""))
	for r in Rivals.all_recs():
		if int(r.get("era_seen", Profile.current_era)) != Profile.current_era:
			return str(r.get("name", ""))
	return ""

func _hostile_faction() -> String:
	for f in DBEras.factions_of(Profile.current_era):
		if world.factions.rep(f) <= -25.0:
			return f
	return ""

## {ok, why} — the scenario's own conditions against the real context.
func eligible(sid: String, c: Dictionary) -> Dictionary:
	var s := DBWorldMind.scen(sid)
	if s.is_empty():
		return {"ok": false, "why": "нет сценария"}
	if int(s.e) != int(c.era):
		return {"ok": false, "why": "другая эпоха"}
	var st: Dictionary = g.scen.get(sid, {})
	if int(s.mx) > 0 and int(st.get("n", 0)) >= int(s.mx):
		return {"ok": false, "why": "лимит повторений"}
	if Game.game_time - float(st.get("last", -999.0)) < float(s.cd):
		return {"ok": false, "why": "перерыв %.1f дн." % (float(s.cd) - (Game.game_time - float(st.get("last", -999.0))))}
	var cn: Dictionary = s.c
	if cn.has("tier") and int(c.tier) < int(cn.tier):
		return {"ok": false, "why": "сила ниже %s" % WMPower.TIER_SHORT[int(cn.tier)]}
	if cn.has("tmax") and int(c.tier) > int(cn.tmax):
		return {"ok": false, "why": "герою это уже мелко"}
	if cn.has("known") and float(c.known) < float(cn.known) - 0.25:
		return {"ok": false, "why": "о герое здесь не знают (%.1f < %d)" % [float(c.known), int(cn.known)]}
	if cn.has("kmax") and float(c.known) > float(cn.kmax) + 0.25:
		return {"ok": false, "why": "герой слишком известен"}
	if cn.has("karma") and float(c.karma) < float(cn.karma):
		return {"ok": false, "why": "дурная слава"}
	if cn.has("kbad") and float(c.karma) > float(cn.kbad):
		return {"ok": false, "why": "слишком добрая слава"}
	for b in ["magic", "mythic", "night", "injured", "hunted", "rival", "ally", "past", "hostile_fac", "betrayer"]:
		if cn.get(b, false) and not bool(c.get(b, false)):
			return {"ok": false, "why": "нет условия «%s»" % b}
	if cn.has("boss") and int(c.boss) < int(cn.boss):
		return {"ok": false, "why": "мало побед над боссами"}
	if cn.has("arts") and int(c.arts) < int(cn.arts):
		return {"ok": false, "why": "мало легендарных техник"}
	if cn.has("at") and str(cn.at) != "any":
		var want := str(cn.at)
		if want == "wild" and str(c.at) == "town":
			return {"ok": false, "why": "не в городе"}
		if want == "town" and str(c.at) != "town":
			return {"ok": false, "why": "только в городе"}
	if cn.has("repmin"):
		if world.factions.rep(str(cn.repmin[0])) < float(cn.repmin[1]):
			return {"ok": false, "why": "фракция не доверяет"}
	if cn.has("repmax"):
		if world.factions.rep(str(cn.repmax[0])) > float(cn.repmax[1]):
			return {"ok": false, "why": "фракция дружелюбна"}
	if cn.has("flag") and not flag(str(cn.flag)):
		return {"ok": false, "why": "нет предыстории"}
	if cn.has("divine") and divine != null:
		var dv: Dictionary = divine.can_open(str(cn.divine), c)
		if not dv.ok:
			return dv
	if str(s.core) == "hunt_contract" and hunt != null:
		var hc: Dictionary = hunt.can_contract(str(s.p.get("kind", "")), c)
		if not hc.ok:
			return hc
	if str(s.core) in ["trial", "divine"] and setting("wm_trials", "normal") == "normal" and str(s.cat) == "legend" and int(c.tier) < 4 and not cn.has("tier"):
		return {"ok": false, "why": "испытания ограничены настройкой"}
	return {"ok": true, "why": ""}

## Utility of an eligible scenario in this context (§18): not a dice roll —
## every factor is a reason, and the reasons are logged.
func utility(sid: String, c: Dictionary) -> Dictionary:
	var s := DBWorldMind.scen(sid)
	var u: float = float(s.w)
	var why: Array = []
	var cat := str(s.cat)
	var tier: int = int(c.tier)
	var need: int = int(s.c.get("tier", 0))
	if not cat in PACE_CATS.get(str(c.pace), []):
		return {"u": 0.0, "why": ["ритм «%s» не допускает «%s»" % [PACE_NAMES.get(str(c.pace), "?"), cat]]}
	# fit to power: strong heroes get serious matters, weak ones local ones
	if need > 0:
		u *= 1.0 + 0.35 * float(mini(need, tier))
		why.append("по силе (%s)" % WMPower.TIER_SHORT[tier])
	elif tier >= 4 and cat in ["economy", "explore"]:
		u *= 0.6
	elif tier <= 2 and cat in ["social", "economy", "explore"]:
		u *= 1.4
		why.append("подходит начинающему")
	# fame: people come to the famous
	if s.c.has("known"):
		u *= 1.0 + 0.2 * clampf(float(c.known) - float(s.c.known), 0.0, 2.0)
		why.append("известность здесь %.1f" % float(c.known))
	# karma: the good get pleas, the cruel get ultimatums
	var kk: float = float(c.karma)
	if int(s.karma) > 0 and kk >= 3.0:
		u *= 1.25
		why.append("добрая слава")
	if int(s.karma) < 0 and kk <= -3.0:
		u *= 1.3
		why.append("сомнительная слава")
	if s.who in ["villager", "healer", "priest"] and kk <= -8.0:
		u *= 0.3
		why.append("простые люди боятся")
	# the hero's state
	if bool(c.injured) and s.get("p", {}).get("kind", "") == "healer":
		u *= 3.0
		why.append("герой ранен")
	if bool(c.injured) and cat in ["danger", "legend"]:
		u *= 0.4
	if bool(c.night) and sid in ["m14", "m18", "i50", "r32"]:
		u *= 1.5
	# region
	if str(c.at) == "town" and cat in ["danger"] and s.who == "omen":
		u *= 0.3        # no shoot-outs in the streets: threats come outside
	if str(c.at) == "town" and cat in ["social", "economy"]:
		u *= 1.3
	# pace: a calm stretch makes room for something bigger
	if str(c.pace) == "calm" and since_event > 2.0 * gap():
		if cat in ["danger", "legend", "personal"]:
			u *= 1.3
	if cat in ["legend", "danger"] and since_climax < CLIMAX_GAP:
		u *= 0.15
		why.append("недавно была кульминация")
	# memory: what happened recently is not repeated without a reason (§19)
	var mem: Array = g.memory
	var idx := mem.find(sid)
	if idx >= 0:
		u *= 0.15 + 0.08 * float(mem.size() - 1 - idx)
		why.append("недавно уже было")
	for m in mem.slice(maxi(0, mem.size() - 3)):
		var ms := DBWorldMind.scen(str(m))
		if not ms.is_empty() and str(ms.cat) == cat:
			u *= 0.75
	# faction stance (§25)
	var f := str(s.f)
	if f != "":
		var rep: float = world.factions.rep(f)
		if int(s.rep) > 0:
			u *= clampf(1.0 + rep / 300.0, 0.4, 1.6)
		var plan: Dictionary = g.fplan.get(f, {})
		if str(plan.get("plan", "")) in ["recruit", "negotiate"] and str(s.core) in ["offer", "watch", "demonstrate"]:
			u *= 1.5
			why.append("планы «%s»" % DBEras.faction(f).get("name", f))
	# refused before: the NPC tries less often
	u *= 1.0 / (1.0 + 0.5 * float(g.scen.get(sid, {}).get("refused", 0)))
	return {"u": u, "why": why}

func gap() -> float:
	return float(GAP.get(setting("wm_events", "balanced"), 170.0))

func director_tick() -> void:
	if not director_on:
		return
	# one conversation at a time; at most two running matters (a prepared
	# trial may wait for days — it must not freeze the world)
	if _pending_interest() or events.size() >= 2:
		return
	var b := busy_reason()
	if b != "":
		return
	if since_event < gap():
		return
	var pick := choose()
	if pick != "":
		start_scenario(pick)

## Score every scenario of the era; pick among the best (variety without chaos).
func choose(ctx := {}) -> String:
	var c: Dictionary = ctx if not ctx.is_empty() else context()
	var scored: Array = []
	var rejected := {}
	for sid in DBWorldMind.of_era(int(c.era)):
		var e := eligible(sid, c)
		if not e.ok:
			rejected[sid] = e.why
			continue
		var u := utility(sid, c)
		if float(u.u) <= 0.01:
			rejected[sid] = ", ".join(u.why)
			continue
		scored.append([float(u.u) * randf_range(0.85, 1.15), sid, u.why])
	stats.decisions += 1
	if scored.is_empty():
		log_decision({"pick": "", "ctx": _ctx_brief(c), "rejected": rejected.size()})
		return ""
	scored.sort_custom(func(a, b): return a[0] > b[0])
	var top: Array = scored.slice(0, 3)
	var tot := 0.0
	for x in top:
		tot += float(x[0])
	var r := randf() * tot
	var pick: Array = top[0]
	for x in top:
		r -= float(x[0])
		if r <= 0.0:
			pick = x
			break
	log_decision({"pick": pick[1], "u": snappedf(float(pick[0]), 0.01), "why": pick[2], "ctx": _ctx_brief(c),
		"top": top.map(func(x): return "%s=%.2f" % [x[1], x[0]]), "rejected": rejected.size()})
	return str(pick[1])

func _ctx_brief(c: Dictionary) -> String:
	return "сила %s, известность %.1f, карма %+.0f, %s, %s" % [WMPower.TIER_SHORT[clampi(int(c.tier), 0, 5)], float(c.known), float(c.karma),
		{"town": "город", "wild": "глушь", "road": "дорога"}.get(str(c.at), "?"), PACE_NAMES.get(str(c.pace), "?")]

# =================================================================== scenario instances
func start_scenario(sid: String, forced := false) -> Dictionary:
	var s := DBWorldMind.scen(sid)
	if s.is_empty():
		return {}
	if not forced:
		var e := eligible(sid, context())
		if not e.ok:
			return {}
	var ev := {"id": Game.new_uid("wm"), "sid": sid, "state": "approach", "t": 0.0, "npc": null, "data": {}, "far_t": 0.0, "wait_t": 0.0}
	events.append(ev)
	since_event = 0.0
	g.memory.append(sid)
	while g.memory.size() > MEMORY_N:
		g.memory.pop_front()
	stats.started += 1
	match str(s.who):
		"omen":
			_omen(ev)
		"bandit":
			cores.start_parley(ev)
		"rival":
			cores.start_rival(ev)
		_:
			if str(s.core) == "watch":
				cores.start_watch(ev)
			else:
				_approach(ev)
	return ev

func ev_by_id(id: String) -> Dictionary:
	for ev in events:
		if str(ev.id) == id:
			return ev
	return {}

## The initiator: somebody suitable already near (in town), or a newcomer who
## arrives on foot from out of sight — never out of thin air at the hero's side.
func _approach(ev: Dictionary) -> void:
	var s := DBWorldMind.scen(str(ev.sid))
	if s.is_empty():
		_ev_finished(str(ev.id), "missed")
		return
	var w: Dictionary = DBWorldMind.WHO.get(str(s.who), DBWorldMind.WHO.villager)
	var p = pl()
	var npc = null
	# only a plain local (a resident, a guard, a trader) is borrowed from the street; a scholar,
	# a mage, an envoy come on purpose — a passer-by does not suddenly become one
	var near: Array = Game.actors_near(p.global_position, 40.0) if str(s.who) in ["villager", "guard", "merchant"] else []
	for a in near:
		if a == p or a.is_dead or a.get("brain") == null or not a.brain.has_method("walk_to"):
			continue
		if a.get("role") != str(w.role) or Game.is_enemy(a, p) or a.has_meta("wm_ev") or a.has_meta("act_q") or a.has_meta("herald") or a.get("hunting_player"):
			continue
		if a.has_meta("talk_cb") or a.get("record") is Dictionary and not a.record.is_empty():
			continue
		# actors owned by another scene (road encounters, world events, wounded, story leaders) are not borrowed
		if a.has_meta("renc") or a.has_meta("ev2") or a.has_meta("leaves") or a.has_meta("wounded") or a.has_meta("story_leader") or a.has_meta("wm_group"):
			continue
		npc = a
		break
	if npc == null:
		npc = _spawn_initiator(s, w)
	if npc == null:
		_ev_finished(str(ev.id), "missed")
		return
	npc.set_meta("wm_ev", ev.id)
	ev.npc = npc
	ev.state = "approach"
	VFX.text(npc.global_position + Vector3(0, 2.4, 0), ["Постойте!", "Эй! Подождите!", "Можно вас на минуту?"][randi() % 3], w.col, 0.9)
	say("%s направляется к вам." % npc.display_name, w.col)

func _spawn_initiator(s: Dictionary, w: Dictionary):
	var p = pl()
	var dir := Vector3(0, 0, 1)
	if world.get("cam") != null:
		dir = Vector3(sin(world.cam.yaw), 0, cos(world.cam.yaw))
	var pos: Vector3 = p.global_position + dir.rotated(Vector3.UP, randf_range(-0.6, 0.6)) * APPROACH_SPAWN
	if cores != null and not cores.in_bounds(pos):
		pos = p.global_position - dir * APPROACH_SPAWN       # the map ends ahead: he comes from behind the hero's back road
	if world.terrain and world.terrain.has_method("force_load_around"):
		world.terrain.force_load_around(pos)
	pos.y = world.ground_height(pos)
	var fac := str(s.f)
	var npc = null
	if str(s.who) in ["knight", "guard"] and fac != "" and world.factions.rep(fac) >= 0.0:
		var unit := "infantry"
		npc = world.spawner.spawn_soldier(fac, unit, pos, world.spawner.level_near_player(1))
	else:
		var owner: String = fac if fac != "" and world.factions.rep(fac) >= -10.0 else ""
		npc = world.spawner.spawn_villager({"id": "", "owner": owner}, pos, str(w.role) if str(w.role) in ["villager", "trader", "guard"] else "villager")
	if npc == null:
		return null
	npc.display_name = "%s · %s" % [str(w.title), npc.display_name]
	npc.home = pos
	if npc.has_meta("job"):
		npc.remove_meta("job")
	world.spawner.name_tag(npc, w.col)
	npc.set_meta("wm_spawned", true)
	return npc

func _omen(ev: Dictionary) -> void:
	var s := DBWorldMind.scen(str(ev.sid))
	ev.state = "omen"
	VFX.ring(pl().global_position + Vector3(0, 0.1, 0), 9.0, DBWorldMind.WHO.omen.col, 1.2)
	Events.banner.emit(str(s.n), str(s.say), DBWorldMind.WHO.omen.col)
	ev.wait_t = 0.0

func _tick_events(dt: float) -> void:
	var p = pl()
	for ev in events.duplicate():
		ev.t = float(ev.t) + dt
		match str(ev.state):
			"approach":
				var npc = ev.npc
				if npc == null or not is_instance_valid(npc) or npc.is_dead:
					_ev_finished(str(ev.id), "missed")
					continue
				if npc.get("brain") == null or not npc.brain.has_method("walk_to"):
					# another system took the initiator over (froze it for its own scene): find someone else
					npc.remove_meta("wm_ev")
					ev.repick = int(ev.get("repick", 0)) + 1
					# a gang's own parley (no scenario behind it) has nobody else to send
					if int(ev.repick) > 2 or DBWorldMind.scen(str(ev.sid)).is_empty():
						_refused(ev, "missed")
					else:
						_approach(ev)
					continue
				var d: float = npc.global_position.distance_to(p.global_position)
				if d > 75.0:
					ev.far_t = float(ev.far_t) + dt
					if float(ev.far_t) > 20.0:
						_refused(ev, "missed")
						continue
				else:
					ev.far_t = 0.0
				if d > TALK_DIST:
					if npc.brain.goal != "travel" or npc.brain.dest.distance_to(p.global_position) > 2.0:
						var to: Vector3 = p.global_position + (npc.global_position - p.global_position).normalized() * 2.2
						npc.brain.walk_to(to, 1.5)
					if ev.t > 90.0:
						_refused(ev, "missed")
					continue
				npc.brain.hold(3.0)
				npc.move_input = Vector3.ZERO
				if npc.has_method("face_towards"):
					npc.face_towards(p.global_position)
				if busy_reason() == "":
					open_offer(ev)
				else:
					ev.wait_t = float(ev.wait_t) + dt
					if float(ev.wait_t) > 45.0:
						_refused(ev, "missed")
			"omen":
				ev.wait_t = float(ev.wait_t) + dt
				if busy_reason() == "" and float(ev.wait_t) > 2.0:
					open_offer(ev)
				elif float(ev.wait_t) > 120.0:
					_ev_finished(str(ev.id), "missed")
			"offer":
				if world.ui.top_name() != "dialog" and float(ev.get("offer_t", 0.0)) + 1.0 < float(ev.t):
					# dialog closed without a choice: the NPC waits a little, then leaves
					ev.state = "linger"
					ev.wait_t = 0.0
			"linger":
				ev.wait_t = float(ev.wait_t) + dt
				var npc2 = ev.npc
				if npc2 != null and is_instance_valid(npc2) and not npc2.is_dead and npc2.global_position.distance_to(p.global_position) < TALK_DIST + 1.0 and float(ev.wait_t) > 3.0 and busy_reason() == "":
					open_offer(ev)
				elif float(ev.wait_t) > 40.0:
					_refused(ev, "missed")
			"active":
				var q: Dictionary = world.quests.by_id(str(ev.get("qid", ""))) if str(ev.get("qid", "")) != "" else {}
				if str(ev.get("qid", "")) != "" and q.is_empty():
					_ev_finished(str(ev.id), "failed")
				elif not q.is_empty() and str(q.get("state", "")) == "failed":
					_ev_finished(str(ev.id), "failed")
				elif str(ev.get("qid", "")) == "" and not cores.has_live(str(ev.id)) and world.ui.top_name() != "dialog":
					# a conversation closed without an answer: the matter is dropped
					ev.idle_t = float(ev.get("idle_t", 0.0)) + dt
					if float(ev.idle_t) > 15.0:
						_ev_finished(str(ev.id), "refused")

# =================================================================== the conversation
func open_offer(ev: Dictionary, details := false) -> void:
	var s := DBWorldMind.scen(str(ev.sid))
	if str(ev.sid).begins_with("_") or str(s.get("core", "")) == "parley":
		ev.state = "offer"
		ev.offer_t = ev.t
		cores.parley_dialog(ev)
		return
	if str(s.get("core", "")) == "watch":
		ev.state = "offer"
		ev.offer_t = ev.t
		cores.watch_dialog(ev)
		return
	if str(s.get("core", "")) in ["hunt_contract", "cross"]:
		# a warning, not a request: the threat exists whether the hero agrees or not
		var id0: String = ev.id
		var npc0 = ev.npc
		var title0: String = npc0.display_name if npc0 != null and is_instance_valid(npc0) else str(s.n)
		cores.run(ev)
		var info := ""
		for h in hunt.active_list():
			if str(h.sid) == str(s.get("id", ev.sid)) or str(h.sid) == str(ev.sid):
				info = "Заказчик: %s. Причина: %s." % [DBEras.faction(str(h.fac)).get("name", "неизвестен"), DBWorldMind.HUNT_REASONS.get(str(h.reason), "?")]
		world.ui.open("dialog", {"title": title0, "text": "[i]«%s»[/i]%s" % [str(s.say), ("\n\n" + info) if info != "" else ""],
			"portrait_color": DBWorldMind.WHO.get(str(s.who), {}).get("col", Color(0.9, 0.7, 0.6)),
			"options": [{"text": "Понятно, буду настороже"}]})
		if npc0 != null and is_instance_valid(npc0):
			_release_npc(npc0)
		if not ev_by_id(id0).is_empty():
			_ev_finished(id0, "started")
		return
	var npc = ev.npc
	var who_name: String = npc.display_name if npc != null and is_instance_valid(npc) else DBWorldMind.WHO.get(str(s.who), {}).get("title", "Знамение")
	ev.state = "offer"
	ev.offer_t = ev.t
	var txt := "[i]«%s»[/i]\n\n%s" % [str(s.say), str(s.d)] if str(s.say) != "" else str(s.d)
	var why := _why_me(s)
	if why != "":
		txt += "\n\n[color=#9ab]%s[/color]" % why
	if details:
		txt += "\n\n" + details_text(s)
	var id: String = ev.id
	var opts: Array = [{"text": "Согласиться", "cb": func(): accept(id)}]
	if not details:
		opts.append({"text": "Подробнее", "cb": func(): open_offer(ev_by_id(id), true), "close": true})
	if str(s.core) in ["trial", "divine"]:
		opts.append({"text": "Подготовиться (позже)", "cb": func(): prepare(id)})
		opts.append({"text": "Разузнать о противнике", "cb": func(): scout(id)})
	var other = _other_candidate()
	if str(s.alt) in ["hire_bot", "alone", "guards", "pay"]:
		opts.append({"text": "Предложить другого" + ("" if other != null else " (некого)"), "cb": func(): suggest_other(id), "disabled": other == null})
	opts.append({"text": "Отказаться", "cb": func(): _refused(ev_by_id(id), "refused")})
	world.ui.open("dialog", {"title": "%s · %s" % [who_name, str(s.n)], "text": txt, "portrait_color": DBWorldMind.WHO.get(str(s.who), {}).get("col", Color(0.8, 0.8, 0.8)), "options": opts})

## Why this NPC came to THIS hero — said aloud, so the logic is visible.
func _why_me(s: Dictionary) -> String:
	var parts: Array = []
	var c: Dictionary = s.c
	if c.has("known"):
		parts.append("о вас здесь говорят (известность %.1f)" % known_here())
	if c.get("magic", false):
		parts.append("видели вашу магию")
	if c.get("mythic", false):
		parts.append("слышали о вашем мифическом оружии")
	if c.has("tier"):
		parts.append("ищут бойца не слабее категории %s" % WMPower.TIER_SHORT[int(c.tier)])
	if c.has("karma") and karma() > 2.0:
		parts.append("вас знают как честного человека")
	if parts.is_empty():
		return ""
	return "Почему вы: " + ", ".join(parts) + "."

func details_text(s: Dictionary) -> String:
	var lines: Array = []
	lines.append("[b]Суть:[/b] %s" % CORE_TEXT.get(str(s.core), str(s.core)))
	var diff: int = int(s.c.get("tier", 1))
	var tier := actual_tier()
	var risk := "лёгкое для вас" if tier > diff + 1 else ("по силам" if tier >= diff else "опасное")
	lines.append("[b]Опасность:[/b] %s (нужна категория %s, у вас %s)" % [risk, WMPower.TIER_SHORT[clampi(diff, 1, 5)], WMPower.TIER_SHORT[tier]])
	var rw: Array = []
	if int(s.gold) > 0:
		rw.append("%d зол." % (int(s.gold) * (Profile.current_era + 1)))
	if str(s.item) != "":
		rw.append({"chest": "добыча", "elite": "редкий предмет", "rift": "предмет разлома"}.get(str(s.item), str(s.item)))
	if int(s.rep) != 0 and str(s.f) != "":
		rw.append("репутация «%s» %+d" % [DBEras.faction(str(s.f)).get("name", s.f), int(s.rep)])
	if int(s.fame) > 0:
		rw.append("слава +%d" % int(s.fame))
	lines.append("[b]Награда:[/b] %s" % (", ".join(rw) if not rw.is_empty() else "сведения и последствия"))
	lines.append("[b]Если откажетесь:[/b] %s" % ALT_TEXT.get(str(s.alt), "ничего не изменится"))
	return "\n".join(lines)

const CORE_TEXT := {"duel": "поединок до сдачи", "hunt": "выследить цель по следам", "defend": "защитить людей от волн врагов",
	"search": "найти предметы в опасном месте", "clear": "разбить противников", "activate": "запустить устройство и удержать зону",
	"expedition": "экспедиция в разлом", "trial": "особое испытание с сильным противником", "parley": "переговоры",
	"watch": "наблюдатель следует за вами", "service": "услуга или сведения", "demonstrate": "показать силу на испытательном стенде",
	"offer": "предложение организации", "ambush": "подготовленная засада", "hunt_contract": "на вас открыта охота",
	"rival": "старый враг", "ally": "союзник", "divine": "божественное испытание", "cross": "аномалия времени"}
const ALT_TEXT := {"hire_bot": "наймут другого бойца — справится ли он, неизвестно", "alone": "пойдут сами, на свой страх и риск",
	"guards": "позовут стражу", "observe": "продолжат наблюдать за вами издалека", "wait": "предложение повторят позже",
	"pay": "заплатят кому-то другому", "hostile": "организация затаит обиду", "none": "ничего"}

func _other_candidate():
	for a in Game.actors_near(pl().global_position, 160.0):
		if a == pl() or a.is_dead or a.get("role") != "bot" or Game.is_enemy(a, pl()):
			continue
		if a.has_meta("act_q") or a.has_meta("wm_ev") or a.has_meta("escorting") or a.has_meta("venture_rift"):
			continue
		return a
	return null

func accept(id: String) -> void:
	var ev := ev_by_id(id)
	if ev.is_empty():
		return
	var s := DBWorldMind.scen(str(ev.sid))
	stats.accepted += 1
	ev.state = "active"
	_scen_stat(str(ev.sid)).accepted = int(_scen_stat(str(ev.sid)).get("accepted", 0)) + 1
	if str(s.f) != "":
		reveal_to(str(s.f))
	var ok: bool = cores.run(ev)
	if not ok:
		_ev_finished(id, "failed")
		return
	var npc = ev.npc
	if npc != null and is_instance_valid(npc):
		VFX.text(npc.global_position + Vector3(0, 2.4, 0), "Спасибо!", Color(0.7, 1.0, 0.7), 0.8)
		_release_npc(npc)

## Trials can be prepared for: the challenge waits at its place (§30 IV).
func prepare(id: String) -> void:
	var ev := ev_by_id(id)
	if ev.is_empty():
		return
	ev["prepared"] = true
	say("Испытание подождёт: место отмечено, приходите, когда будете готовы.", Color(0.85, 0.75, 1.0), true)
	accept(id)

## Scouting reveals the foe's mechanics — and weakens its resistance to the
## hero's element (it can no longer surprise him).
func scout(id: String) -> void:
	var ev := ev_by_id(id)
	if ev.is_empty():
		return
	var s := DBWorldMind.scen(str(ev.sid))
	ev["scouted"] = true
	var info: String = cores.scout_text(s) if str(s.core) == "trial" else divine.scout_text(str(s.p.get("id", "")))
	world.ui.open("dialog", {"title": "Сведения о противнике", "text": info, "portrait_color": Color(0.7, 0.8, 1.0),
		"options": [{"text": "Принять вызов", "cb": func(): accept(id)}, {"text": "Подготовиться (позже)", "cb": func(): prepare(id)}, {"text": "Отказаться", "cb": func(): _refused(ev_by_id(id), "refused")}]})

func suggest_other(id: String) -> void:
	var ev := ev_by_id(id)
	if ev.is_empty():
		return
	var other = _other_candidate()
	if other == null:
		_refused(ev, "refused")
		return
	ev.data["other"] = other.display_name
	var npc = ev.npc
	if npc != null and is_instance_valid(npc):
		VFX.text(npc.global_position + Vector3(0, 2.4, 0), "Хорошо, поговорю с %s." % other.display_name, Color(0.9, 0.9, 0.7), 0.8)
		if npc.get("brain") != null:
			npc.brain.walk_to(other.global_position, 30.0)
		npc.remove_meta("wm_ev")
	if other.get("brain") != null and other.brain.has_method("walk_to"):
		other.brain.walk_to(npc.global_position if npc != null and is_instance_valid(npc) else other.global_position, 12.0)
	_resolve_alt(ev, "hire_bot", other)
	_ev_finished(id, "redirected")

func _refused(ev: Dictionary, how: String) -> void:
	if ev.is_empty():
		return
	var s := DBWorldMind.scen(str(ev.sid))
	if s.is_empty():
		# a spontaneous matter (a gang that wanted to talk): it just ends
		if ev.npc != null and is_instance_valid(ev.npc) and str(ev.get("group", "")) != "" and cores != null:
			cores._group_stance(str(ev.group), "leave")
		_ev_finished(str(ev.id), how)
		return
	if how == "missed":
		stats.missed += 1
	else:
		stats.refused += 1
		_scen_stat(str(ev.sid)).refused = int(_scen_stat(str(ev.sid)).get("refused", 0)) + 1
	var npc = ev.npc
	if npc != null and is_instance_valid(npc) and not npc.is_dead:
		VFX.text(npc.global_position + Vector3(0, 2.4, 0), "Что ж… найду другой выход." if how == "refused" else "Не дождался…", Color(0.9, 0.85, 0.7), 0.8)
	_resolve_alt(ev, str(s.alt), null)
	_ev_finished(str(ev.id), how)

## The NPC goes on with its own plan (§11–§12): the refusal has consequences.
func _resolve_alt(ev: Dictionary, alt: String, who) -> void:
	var s := DBWorldMind.scen(str(ev.sid))
	var sid := str(ev.sid)
	var npc = ev.npc
	var npc_name: String = npc.display_name if npc != null and is_instance_valid(npc) else "Заказчик"
	stats.alt += 1
	match alt:
		"hire_bot":
			var hero = who if who != null else _other_candidate()
			var hn: String = hero.display_name if hero != null and is_instance_valid(hero) else "наёмник из таверны"
			var lv: int = int(hero.level) if hero != null and is_instance_valid(hero) else maxi(1, int(pl().level) - 2)
			var ok: bool = randf() < clampf(0.35 + 0.05 * float(lv - int(pl().level) + 4), 0.15, 0.85)
			var res := "%s нанял(а) %s. %s" % [npc_name, hn, ("Дело сделано — %s вернулся с наградой." % hn) if ok else ("%s вернулся ни с чем и ранен." % hn)]
			consequence(sid, res, "alt")
			if hero != null and is_instance_valid(hero) and hero.get("record") is Dictionary and not hero.record.is_empty():
				hero.record.renown = float(hero.record.get("renown", 0.0)) + (6.0 if ok else -2.0)
			Chronicle.record("story", [{"id": "wm", "name": npc_name}], {"text": res})
			if not ok:
				set_flag("unsolved_" + sid, Game.game_time)
		"alone":
			var ok2 := randf() < 0.3
			var res2 := "%s пошёл(а) сам(а). %s" % [npc_name, "Вернулся(-ась) живым(-ой), хоть и с трудом." if ok2 else "Больше его никто не видел."]
			consequence(sid, res2, "alt")
			Chronicle.record("story", [{"id": "wm", "name": npc_name}], {"text": res2})
			if npc != null and is_instance_valid(npc) and not ok2 and npc.has_meta("wm_spawned"):
				npc.set_meta("wm_leave", true)
			if not ok2:
				set_flag("lost_" + sid, Game.game_time)
		"guards":
			var res3 := "%s позвал(а) стражу. Отряд выступил." % npc_name
			consequence(sid, res3, "alt")
			_send_guards(npc)
		"observe":
			var f := str(s.f)
			if f != "":
				_learn_faction(f, float(actual_tier()), 0.25, str(pl().weapon().get("mythic", "")) != "", "наблюдение издалека")
				g.fplan[f] = {"plan": "observe", "day": Game.game_time}
			consequence(sid, "%s продолжает наблюдать издалека." % npc_name, "alt")
		"wait":
			var st := _scen_stat(sid)
			st.last = Game.game_time - float(s.cd) + 0.4      # offered again in ~0.4 day
			st.n = maxi(0, int(st.get("n", 0)) - 1)
			consequence(sid, "Предложение «%s» отложено." % str(s.n), "alt")
		"pay":
			consequence(sid, "%s заплатил(а) другим. Цены в округе выросли." % npc_name, "alt")
			set_flag("prices_up", Game.game_time)
		"hostile":
			var f2 := str(s.f)
			if f2 != "":
				world.factions.add_rep(f2, -10.0, "отказ от предложения")
			consequence(sid, "Отказ задел организацию.", "alt")
		_:
			pass

func _send_guards(npc) -> void:
	if npc == null or not is_instance_valid(npc):
		return
	var fid: String = ""
	var c = CityPeace.inst.city_at(npc.global_position, 200.0) if CityPeace.inst != null else null
	if c != null:
		fid = world.factions.settlement_owner(str(c.get("id", ""))) if world.factions else ""
	if fid == "":
		var fs: Array = DBEras.factions_of(Profile.current_era)
		fid = str(fs[0]) if not fs.is_empty() else ""
	if fid == "":
		return
	for i in 2:
		var gd = world.spawner.spawn_soldier(fid, "infantry", npc.global_position + Vector3(2.0 * i - 1.0, 0, 2.0), world.spawner.level_near_player(0))
		if gd != null and gd.brain != null and gd.brain.has_method("walk_to"):
			gd.brain.walk_to(npc.global_position + Vector3(randf_range(-40, 40), 0, randf_range(-40, 40)), 30.0)

func _release_npc(npc) -> void:
	if npc == null or not is_instance_valid(npc):
		return
	if npc.has_meta("wm_ev"):
		npc.remove_meta("wm_ev")
	if npc.get("brain") != null and npc.brain.has_method("walk_to"):
		npc.brain.walk_to(npc.home if npc.home != Vector3.ZERO else npc.global_position, 20.0)

func _scen_stat(sid: String) -> Dictionary:
	if not g.scen.has(sid):
		g.scen[sid] = {"n": 0, "last": -999.0, "refused": 0, "done": 0, "failed": 0}
	return g.scen[sid]

## The scenario is over (or never began): count, reward, remember.
func _ev_finished(id: String, result: String, q := {}) -> void:
	var ev := ev_by_id(id)
	if ev.is_empty():
		return
	events.erase(ev)
	var sid := str(ev.sid)
	var s := DBWorldMind.scen(sid)
	if s.is_empty():
		# a spontaneous matter (a gang that chose to talk): no scenario record
		if ev.npc != null and is_instance_valid(ev.npc) and ev.npc.has_meta("wm_ev"):
			ev.npc.remove_meta("wm_ev")
		if cores != null:
			cores.cleanup(ev)
		return
	var st := _scen_stat(sid)
	st.last = Game.game_time
	if result in ["done", "failed", "refused", "redirected", "started"]:
		st.n = int(st.get("n", 0)) + 1
	if ev.npc != null and is_instance_valid(ev.npc):
		_release_npc(ev.npc)
	if cores != null:
		cores.cleanup(ev)
	match result:
		"done":
			stats.done += 1
			st.done = int(st.get("done", 0)) + 1
			if pl() != null and pl().data:
				pl().data.fame = float(pl().data.fame) + float(s.get("fame", 0))
			if int(s.get("karma", 0)) != 0:
				add_karma(float(s.karma), str(s.n))
			if str(s.f) != "" and q.is_empty() and int(s.get("rep", 0)) != 0:
				world.factions.add_rep(str(s.f), float(s.rep), str(s.n))
			if str(s.p.get("flag", "")) != "":
				set_flag(str(s.p.flag), Game.game_time)
			deed(str(s.cat), pl().global_position, 0.8 if str(s.cat) == "legend" else 0.4, str(s.n))
			consequence(sid, "«%s» — выполнено." % str(s.n), "done")
			Chronicle.record("story", [pl()], {"text": "%s: %s" % [Profile.char.name, str(s.n)], "extra": {"wm": sid}})
			if str(s.cat) == "legend":
				since_climax = 0.0
		"failed":
			stats.failed += 1
			st.failed = int(st.get("failed", 0)) + 1
			consequence(sid, "«%s» — провалено." % str(s.n), "failed")
		_:
			pass
