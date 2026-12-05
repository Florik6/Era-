class_name Rivals
extends Node
## CHRONICLES OF RIVALS — long-lived personal stories of significant NPCs.
##
## Only significant characters get a record (named bosses, elites, legends,
## fighters who survived the player, allies who were saved or fought along).
## A record keeps compact memories of real encounters (place, who started,
## result, wounds, the element and weapon that beat them, mercy, betrayal),
## a relationship that changes only by events and personality, traits that
## drive real decisions, life state, wounds, appearance modules, learnt
## techniques, counters, gear, career and a revenge plan.
##
## Records live in the profile (Profile.rivals), so they cross eras. Rivals
## off-screen are simulated cheaply on a timer: recover → gather → train →
## seek news of the hero → travel → ready. An encounter needs real
## conditions (the rival is near, the hero is outside towns and homes, the
## global and per-rival pauses passed); rivals never appear out of thin air
## next to the hero — they are placed out of sight and walk in.

static var inst: Rivals = null
static var stats := {"created": 0, "retreats": 0, "escapes": 0, "returns": 0, "deaths": 0, "confirmed": 0, "survived": 0,
	"encounters": 0, "learned": 0, "intros": 0, "spared": 0, "heirs": 0, "allies": 0}

const MAX_RECORDS := 48
const GLOBAL_GAP_DAYS := 1.0       # at most one personal encounter a day
const RIVAL_GAP_DAYS := 2.0        # the same rival: at most every two days
const TRAVEL_M_PER_DAY := 4000.0
const SPAWN_DIST := 42.0
const LOW_HP := 0.22
const LEVEL_CAP_BONUS := 6
const HP_CAP := 1.5
const DMG_CAP := 1.35
const RESIST_CAP := 0.4

var world
var _t := 0.0
var _trail_t := 0.0
var active := {}          # rival id -> actor in the world
var sessions := {}        # rival id -> fight session

func setup(w) -> void:
	world = w
	inst = self
	Events.actor_killed.connect(_on_killed)
	process_mode = Node.PROCESS_MODE_PAUSABLE
	if Game.mode == "world":
		on_era_arrival(Profile.current_era)

func _exit_tree() -> void:
	if inst == self:
		inst = null

# ============================================================ storage
static func meta() -> Dictionary:
	if not Profile.rivals.has("_meta"):
		Profile.rivals["_meta"] = {"last_encounter": -99.0, "trail": [], "seq": 0}
	return Profile.rivals["_meta"]

static func get_rec(id: String) -> Dictionary:
	if id == "_meta":
		return {}
	return Profile.rivals.get(id, {})

static func all_recs() -> Array:
	var out: Array = []
	for k in Profile.rivals:
		if str(k) != "_meta":
			out.append(Profile.rivals[k])
	return out

static func rec_of(a) -> Dictionary:
	if a == null or not is_instance_valid(a) or not a.has_meta("rival_id"):
		return {}
	return get_rec(str(a.get_meta("rival_id")))

static func roll_traits(kind: String, rng: RandomNumberGenerator) -> Array:
	var pool: Array = RivalLines.TRAITS.keys()
	var first: String = {"bandit": "vengeful", "boss": "proud", "necromancer": "cold", "knight": "proud", "mage": "ambitious", "guard": "loyal"}.get(kind, str(pool[rng.randi() % pool.size()]))
	var out: Array = [first]
	var tries := 0
	while out.size() < 2 and tries < 20:
		tries += 1
		var t: String = pool[rng.randi() % pool.size()]
		var ok := not t in out
		for pair in RivalLines.INCOMPATIBLE:
			if (t in pair) and (str(pair[0]) in out or str(pair[1]) in out) and not (t == out[0]):
				ok = false
		if ok:
			out.append(t)
	return out

## A new significant character. kind: bandit / guard / mage / necromancer / knight / boss / ally / beast
static func create(nm: String, kind: String, def_id: String, extra: Dictionary = {}) -> Dictionary:
	var m := meta()
	m.seq = int(m.seq) + 1
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(nm + kind + str(m.seq) + str(Profile.world_seed))
	var id: String = extra.get("id", "rv_%d" % int(m.seq))
	var traits: Array = extra.get("traits", roll_traits(kind, rng))
	var boss := kind == "boss"
	var r := {"id": id, "name": nm, "epithet": "", "kind": kind, "def_id": def_id, "boss_id": extra.get("boss_id", ""),
		"class_id": extra.get("class_id", "warrior"), "level": int(extra.get("level", 5)), "base_level": int(extra.get("level", 5)),
		"era": Profile.current_era, "era_seen": Profile.current_era, "born_day": Game.game_time, "traits": traits,
		"state": "alive", "wounds": [], "look": {}, "gear": {"weapon": extra.get("weapon", ""), "armor_tier": 0},
		"techniques": extra.get("techniques", []), "counters": {}, "power": {"hp": 1.0, "dmg": 1.0},
		"rel": {"state": "indifferent", "respect": 0.0, "fear": 0.0, "envy": 0.0, "grudge": 0.0, "rivalry": 0.0, "trust": 0.0, "loyalty": 0.0},
		"memory": [], "known": {"look": [], "abilities": [], "location": "", "affiliation": ""},
		"encounters": 0, "wins": 0, "losses": 0, "retreats": 0, "spared": 0, "returns": 0,
		"max_returns": int(extra.get("max_returns", 2 if boss else 3)), "can_retreat": bool(extra.get("can_retreat", true)),
		"can_return": bool(extra.get("can_return", true)), "final": bool(extra.get("final", false)),
		"plan": {"stage": "none", "until": 0.0, "pos": extra.get("pos", [0.0, 0.0]), "target": [0.0, 0.0], "lair": extra.get("lair", [])},
		"last_meet": -99.0, "career": {"rank": "", "group": "", "faction": extra.get("faction", "")}, "followers": 0,
		"heir_of": extra.get("heir_of", ""), "heirs": [], "side": extra.get("side", "ally" if kind in ["ally", "guard"] else "enemy"),
		"met": 0, "long_lived": bool(extra.get("long_lived", kind in ["necromancer", "beast", "boss"] and extra.get("undying", false))),
		"phylactery": bool(extra.get("phylactery", false)), "link": extra.get("link", ""), "unconfirmed": false,
		"base_look": extra.get("base_look", {})}
	if Profile.rivals.size() > MAX_RECORDS:
		_prune()
	Profile.rivals[id] = r
	stats.created += 1
	return r

## Keep the chronicle compact: forget the least significant records.
static func _prune() -> void:
	var lst := all_recs()
	lst.sort_custom(func(a, b): return _weight(a) < _weight(b))
	for r in lst.slice(0, maxi(1, lst.size() - MAX_RECORDS + 4)):
		if _weight(r) < 2.0:
			Profile.rivals.erase(str(r.id))

static func _weight(r: Dictionary) -> float:
	var w := float(r.encounters) + float(r.losses) * 0.5 + absf(float(r.rel.grudge)) + float(r.rel.trust)
	if str(r.kind) == "boss":
		w += 10.0
	if str(r.state) in ["dead", "historical"]:
		w *= 0.5
	return w

static func full_name(r: Dictionary) -> String:
	return "%s, %s" % [r.name, r.epithet] if str(r.epithet) != "" else str(r.name)

# ============================================================ memory and relations
## A compact significant memory (never every hit).
static func remember(r: Dictionary, kind: String, extra: Dictionary = {}) -> Dictionary:
	var m := {"kind": kind, "day": snappedf(Game.game_time, 0.01), "era": Profile.current_era}
	for k in extra:
		m[k] = extra[k]
	var mem: Array = r.memory
	mem.append(m)
	while mem.size() > 24:
		mem.pop_front()
	return m

## Relationship changes only from events, through the personality.
static func react(r: Dictionary, event: String) -> void:
	var rel: Dictionary = r.rel
	var tr: Array = r.traits
	match event:
		"defeat":
			rel.grudge += 0.5 * (2.0 if "vengeful" in tr else 1.0) * (1.4 if "obsessed" in tr else 1.0)
			rel.fear += 0.35 * (2.0 if "cowardly" in tr else 1.0)
			rel.rivalry += 0.3 + (0.3 if "proud" in tr or "ambitious" in tr else 0.0)
			rel.respect += 0.25 if "cold" in tr or "noble" in tr else 0.05
		"spared":
			if "proud" in tr:
				rel.grudge += 0.8          # mercy as humiliation
				rel.respect += 0.1
			if "noble" in tr:
				rel.respect += 0.8
				rel.grudge -= 0.35
				rel.trust += 0.3
			if "cold" in tr:
				rel.respect += 0.45
			if "cowardly" in tr:
				rel.fear += 0.5
				rel.grudge -= 0.2
			if "loyal" in tr:
				rel.trust += 0.4
			if "vengeful" in tr:
				rel.grudge += 0.3
			if not ("proud" in tr or "vengeful" in tr):
				rel.respect += 0.25
		"victory":
			rel.rivalry += 0.2
			rel.respect += 0.1
			rel.fear -= 0.2
		"saved":
			rel.trust += 0.8
			rel.loyalty += 0.4
			rel.grudge -= 0.5
		"together":
			rel.trust += 0.3
			rel.respect += 0.2
		"betrayed":
			rel.grudge += 1.3
			rel.trust = 0.0
			rel.loyalty = 0.0
		"death_of_master":
			rel.grudge += 1.2
		"left_for_dead":
			# he crawled back from the edge of death (an abyss, a body left unchecked): it is personal now
			rel.grudge += 0.3 if "cold" in tr or "noble" in tr else 0.45
			rel.rivalry += 0.3 if "proud" in tr or "ambitious" in tr else 0.1
	for k in ["respect", "fear", "envy", "grudge", "rivalry", "trust", "loyalty"]:
		rel[k] = clampf(float(rel[k]), -1.0, 3.0)
	rel.state = rel_state(r)

static func rel_state(r: Dictionary) -> String:
	var rel: Dictionary = r.rel
	var tr: Array = r.traits
	if float(rel.loyalty) > 1.0:
		return "loyalty"
	if float(rel.trust) > 0.8 and float(rel.grudge) < 0.4:
		return "trust"
	if float(rel.grudge) > 1.5:
		return "hatred" if not "vengeful" in tr else "revenge"
	if float(rel.grudge) > 1.0 and ("vengeful" in tr or "obsessed" in tr):
		return "revenge"
	if float(rel.respect) > 0.9 and float(rel.grudge) < 0.6 and int(r.spared) > 0:
		return "truce"
	if float(rel.fear) > 0.8 and float(rel.fear) > float(rel.grudge):
		return "fear"
	if float(rel.respect) > 0.6 and float(rel.respect) >= float(rel.grudge):
		return "respect"
	if float(rel.envy) > 0.6:
		return "envy"
	if float(rel.rivalry) > 0.7:
		return "rivalry"
	if float(rel.grudge) > 0.5:
		return "grudge"
	if int(r.met) > 0:
		return "interest"
	return "indifferent"

static func wants_revenge(r: Dictionary) -> bool:
	return str(r.side) == "enemy" and str(r.rel.state) in ["revenge", "hatred", "grudge", "rivalry", "envy"] and str(r.state) != "reconciled"

# ============================================================ binding an actor
## The rival's current state shown in the world: name, level, power,
## counters, techniques, gear and appearance modules.
static func bind(a, r: Dictionary) -> void:
	if a == null or not is_instance_valid(a):
		return
	a.set_meta("rival_id", str(r.id))
	a.display_name = full_name(r)
	# the same face as before (a new body would be a stranger)
	var bl: Dictionary = r.get("base_look", {})
	if not bl.is_empty() and a.get("rig") is HumanoidRig:
		a.rig.queue_free()
		var nr := HumanoidRig.new()
		nr.setup(bl.duplicate(true))
		a.set_rig(nr)
	if a.data != null:
		a.data.level = int(r.level)
		a.data.techniques = (r.techniques as Array).duplicate()
		var wpn := str(r.gear.weapon)
		if wpn != "" and ItemDB.has_base(wpn):
			var it := ItemDB.create(wpn, mini(4, 1 + int(r.returns)), int(r.level), null, false)
			a.data.inv.add(it)
			a.data.inv.equip_item(it)
		var arm_tier := int(r.gear.armor_tier)
		if arm_tier > 0:
			var ab: String = ["armor_leather", "armor_chain", "armor_plate", "armor_plate"][clampi(arm_tier, 0, 3)]
			if ItemDB.has_base(ab):
				var ai := ItemDB.create(ab, mini(4, arm_tier), int(r.level), null, false)
				a.data.inv.add(ai)
				a.data.inv.equip_item(ai)
		a.refresh_gear()
	a.max_hp = float(a.max_hp) * float(r.power.hp)
	a.hp = a.max_hp
	if float(r.power.dmg) > 1.0:
		a.apply_status("rival_power", 1.0e9, {"mods": {"dmg_pct": float(r.power.dmg) - 1.0}})
	for dt in r.counters:
		a.resist[str(dt)] = float(a.resist.get(str(dt), 0.0)) + float(r.counters[dt])
	if bool(r.get("ward_breaker", false)):
		a.set_meta("ward_breaker", true)      # learnt to break the hero's barriers (BulletBarrier)
	if a.rig != null and not r.look.is_empty():
		RivalLook.apply(a.rig, r.look)

# ============================================================ fights
static func session(r: Dictionary, started_by := "player") -> Dictionary:
	var s: Dictionary = inst.sessions.get(str(r.id), {}) if inst != null else {}
	if s.is_empty():
		s = {"start": Game.game_time, "started_by": started_by, "dmg": {}, "wounds": {}, "weapon": "", "inflicted": 0.0, "player_wound": ""}
		if inst != null:
			inst.sessions[str(r.id)] = s
	return s

## DEFENCE 3.0: the hero's bullet barrier caught a rival's blow (from Actor.take_damage).
static func on_warded(src, amount: float) -> void:
	if inst == null or src == null or not is_instance_valid(src) or not src.has_meta("rival_id") or amount <= 0.0:
		return
	var r := rec_of(src)
	if r.is_empty():
		return
	var s := session(r, "rival")
	s["warded"] = float(s.get("warded", 0.0)) + amount

## Every real hit between the hero and a rival (from Actor.take_damage).
static func on_hit(target, src, info: Dictionary, dealt: float) -> void:
	if inst == null or dealt <= 0.0:
		return
	if src != null and is_instance_valid(src) and src.get("is_player") == true and not target.has_meta("rival_id") and significant(target):
		track(target)
	if src != null and is_instance_valid(src) and src.get("is_player") == true and target.has_meta("rival_id"):
		var r := rec_of(target)
		if r.is_empty():
			return
		var s := session(r, "player")
		var dt := str(info.get("dtype", "slash"))
		s.dmg[dt] = float(s.dmg.get(dt, 0.0)) + dealt
		var w: Dictionary = src.weapon() if src.has_method("weapon") else {}
		s.weapon = str(ItemDB.base(str(w.get("base", ""))).get("name", "кулаки")) if not w.is_empty() else "кулаки"
		# a heavy blow leaves a wound in a real body zone (the same zones as Hardcore)
		var frac := dealt / maxf(1.0, float(target.max_hp))
		s.last_frac = frac
		if frac >= 0.12 or (float(target.hp) < float(target.max_hp) * 0.35 and frac >= 0.07):
			var zone := "chest"
			var hc = Game.world.sys("hardcore") if Game.world else null
			if hc != null:
				var dir: Vector3 = (target.global_position - src.global_position)
				zone = str(hc.zone_of(target, info, src, dir.normalized()).get("zone", "chest"))
			var sev := 1 if frac < 0.18 else (2 if frac < 0.3 else 3)
			if float(target.hp) <= float(target.max_hp) * 0.25:
				sev = maxi(sev, 2)
			var old: Dictionary = s.wounds.get(zone, {})
			s.wounds[zone] = {"zone": zone, "sev": maxi(sev, int(old.get("sev", 0))), "dtype": dt}
	elif src != null and is_instance_valid(src) and src.has_meta("rival_id") and target.get("is_player") == true:
		var r2 := rec_of(src)
		if r2.is_empty():
			return
		var s2 := session(r2, "rival")
		s2.inflicted = float(s2.inflicted) + dealt
		# the rival remembers only what it saw: a heavy wound it dealt itself
		if dealt >= float(target.max_hp) * 0.25 and Hardcore.active() and Hardcore.inst != null:
			s2.player_wound = str(Hardcore.inst.last_hit.get("zone", ""))

## Who deserves a personal story: bosses, elites, living legends, named
## people, and about one ordinary bandit in seven (they are not all rivals).
static func significant(a) -> bool:
	if a == null or not is_instance_valid(a) or a.is_dead or a.get("team") == "summon":
		return false
	if a is Boss:
		return true
	if a.get("elite") == true:
		return true
	var rec = a.get("record")
	if rec is Dictionary and (rec.get("legend", false) or rec.get("commander", false)):
		return true
	if a.has_meta("civic_id") or a.has_meta("rival_candidate"):
		return true
	if str(a.get("team")) == "bandit" and a.get("data") != null and a.data != null and int(a.data.level) >= 4:
		return absi(hash(str(a.actor_id))) % 7 == 0
	return false

## The hero spared a beaten foe (NPC.spare).
static func on_spared(npc, by) -> void:
	if by == null or not is_instance_valid(by) or by.get("is_player") != true:
		return
	var r := rec_of(npc)
	if r.is_empty():
		if not significant(npc):
			return
		r = track(npc)
	stats.spared += 1
	r.spared = int(r.spared) + 1
	close_fight(r, "spared", npc.global_position)
	react(r, "spared")
	r.state = "recovering"
	r.plan = {"stage": "recover", "until": Game.game_time + recover_days(r), "pos": [npc.global_position.x, npc.global_position.z], "target": [0.0, 0.0], "lair": r.plan.get("lair", [])}
	if inst != null:
		inst.active.erase(str(r.id))
	if str(r.rel.state) in ["truce", "respect", "trust"] and ("noble" in r.traits or "loyal" in r.traits):
		r.side = "neutral"
		remember(r, "truce", {"text": "после пощады объявил перемирие"})

## Close a fight into one compact memory. result: retreat / spared / dead / victory
static func close_fight(r: Dictionary, result: String, pos: Vector3, extra: Dictionary = {}) -> Dictionary:
	var s := session(r)
	var dom := ""
	var best := 0.0
	var total := 0.0
	for k in s.dmg:
		total += float(s.dmg[k])
		if float(s.dmg[k]) > best:
			best = float(s.dmg[k])
			dom = str(k)
	if total <= 0.0 or best < total * 0.5:
		dom = ""          # no clear «element» beat him
	var wl: Array = []
	var wounds: Array = []
	for z in s.wounds:
		wl.append(str(z))
		wounds.append(s.wounds[z])
	wl.sort_custom(func(a, b): return int(s.wounds[a].sev) > int(s.wounds[b].sev))
	var place := Rivals.place_at(pos)
	var kind: String = str({"retreat": "retreat", "spared": "spared", "dead": "defeat", "victory": "victory", "fallen": "defeat"}.get(result, "fight"))
	var m := remember(r, kind, {"place": place, "result": result, "started_by": str(s.started_by), "wounds": wl,
		"player_dtype": dom, "weapon": str(s.weapon), "spared": result == "spared", "player_wound": str(s.player_wound),
		"warded": snappedf(float(s.get("warded", 0.0)), 1.0)})
	for k in extra:
		m[k] = extra[k]
	# wounds go into the record (worst per zone)
	var rw: Array = r.wounds
	for wd in wounds:
		var found := false
		for ow in rw:
			if str(ow.zone) == str(wd.zone):
				ow.sev = maxi(int(ow.sev), int(wd.sev))
				ow.dtype = wd.dtype
				ow.healed = false
				found = true
		if not found:
			rw.append({"zone": wd.zone, "sev": wd.sev, "dtype": wd.dtype, "day": Game.game_time, "healed": false, "permanent": false})
	r.encounters = int(r.encounters) + 1
	r.met = int(r.met) + 1
	r.last_meet = Game.game_time
	if result in ["retreat", "spared", "dead", "fallen"]:
		r.losses = int(r.losses) + 1
		if dom != "":
			var pd: Dictionary = r.get("player_dtypes", {})
			pd[dom] = int(pd.get(dom, 0)) + 1
			r.player_dtypes = pd
	elif result == "victory":
		r.wins = int(r.wins) + 1
	# what the hero now knows
	r.known.location = place
	if inst != null:
		inst.sessions.erase(str(r.id))
	return m

static func place_at(pos: Vector3) -> String:
	if Game.world and Game.world.has_method("place_name"):
		var p := str(Game.world.place_name(pos))
		if p != "":
			return p
	return "дороги"

# ============================================================ low health: decisions by personality
## How a significant enemy reacts when the fight turns against it.
static func choose_reaction(a, r: Dictionary) -> String:
	var tr: Array = r.traits
	if bool(r.final):
		return "last_attack" if "proud" in tr or "reckless" in tr else "rage"
	var can_flee: bool = bool(r.can_retreat) and int(r.returns) < int(r.max_returns)
	if a is Boss and Game.world != null and str(Game.world.dimension) != "":
		can_flee = false          # a closed arena (dungeon, rift): no way out — it fights to the end
	var allies := 0
	for o in Game.actors_near(a.global_position, 12.0):
		if o != a and not o.is_dead and str(o.team) == str(a.team) and o.get("is_player") != true:
			allies += 1
	if "reckless" in tr or "obsessed" in tr:
		return "rage"
	if "noble" in tr and int(r.met) >= 1 and a.has_method("start_yield"):
		return "yield"
	if "cowardly" in tr:
		return "retreat" if can_flee else ("yield" if a.has_method("start_yield") else "panic")
	if "loyal" in tr and allies > 0:
		return "defend"
	if ("cunning" in tr or "cold" in tr) and can_flee:
		return "retreat"
	if "proud" in tr:
		return "rage" if not can_flee or int(r.losses) == 0 else "retreat"
	if can_flee:
		return "retreat"
	return "last_attack" if not r.techniques.is_empty() else "defend"

func _react(a, r: Dictionary) -> void:
	var how := choose_reaction(a, r)
	a.set_meta("rival_react", how)
	match how:
		"retreat":
			begin_retreat(a, r)
		"rage":
			a.apply_status("rival_rage", 20.0, {"mods": {"dmg_pct": 0.25, "aspd": 0.3, "taken_pct": 0.15, "speed": 0.12}})
			VFX.text(a.chest() + Vector3(0, 0.8, 0), "Ярость!", Color(1.0, 0.3, 0.2))
			VFX.ring(a.global_position, 3.0, Color(1.0, 0.25, 0.15), 0.6)
			Audio.play_sfx("boss_roar", a.global_position, -4.0)
		"panic":
			a.set_meta("rival_panic", true)
			if a.get("brain") != null and a.brain.get("goal") != null:
				a.brain.goal = "flee"
				a.brain.threat = Game.player
			VFX.text(a.chest() + Vector3(0, 0.8, 0), "Нет-нет-нет!", Color(0.8, 0.8, 1.0))
		"defend":
			a.apply_status("rival_guard", 8.0, {"mods": {"taken_pct": -0.4}})
			for o in Game.actors_near(a.global_position, 18.0):
				if o != a and not o.is_dead and str(o.team) == str(a.team) and Game.player:
					o.add_aggro(Game.player, 30.0)
			VFX.text(a.chest() + Vector3(0, 0.8, 0), "Ко мне!", Color(1.0, 0.85, 0.5))
		"last_attack":
			_last_attack(a, r)
		"yield":
			a.start_yield()

## A rare strong attack at the end: telegraphed, dodgeable, never a sure kill.
func _last_attack(a, r: Dictionary) -> void:
	VFX.text(a.chest() + Vector3(0, 0.8, 0), "Последний удар!", Color(1.0, 0.6, 0.3))
	var p: Vector3 = Game.player.global_position if Game.player else a.global_position
	VFX.telegraph(p, 3.2, 0.9, Color(1.0, 0.45, 0.2))
	get_tree().create_timer(0.9, false).timeout.connect(func():
		if not is_instance_valid(a) or a.is_dead:
			return
		VFX.explosion(p, 3.2, Color(1.0, 0.5, 0.2))
		for t in Game.actors_near(p, 3.2):
			if t != a and not t.is_dead and Game.can_damage(a, t):
				var cap: float = float(t.max_hp) * 0.4
				var amt: float = minf(cap, float(a.max_hp) * 0.15 + 30.0)
				if t.get("is_player") == true:
					amt = minf(amt, maxf(0.0, float(t.hp) - 1.0))      # never a guaranteed kill
				Combat.deal(a, t, {"amount": amt, "dtype": "blunt", "src": a, "knock": 6.0}))

# ------------------------------------------------------------ retreat
## Visible retreat: a physical run (or a learnt teleport after a channel the
## hero can interrupt). The rival is gone only when out of reach.
func begin_retreat(a, r: Dictionary) -> void:
	stats.retreats += 1
	a.set_meta("rival_retreat", Game.game_time)
	a.set_meta("rival_ret_t", 0.0)
	a.set_meta("rival_hp_at_retreat", float(a.hp))
	Events.notify.emit("%s отступает!" % a.display_name, Color(1.0, 0.75, 0.45))
	if Motion.can_teleport(a) and a.get("data") != null:
		a.set_meta("rival_channel", 1.3)          # spatial retreat: interrupted by damage
		VFX.ring(a.global_position, 2.0, Color(0.6, 0.5, 1.0), 1.2)
		return
	a.apply_status("haste", 10.0, {"mods": {"speed": 0.35}})
	if a.get("brain") != null and a.brain.get("goal") != null:
		a.brain.goal = "flee"
		a.brain.threat = Game.player
	if a is Boss and a.get("brain") != null:
		a.brain.retreating = true
		Events.banner.emit("%s отступает!" % a.display_name, "Его ещё можно остановить", Color(1.0, 0.6, 0.3))

func _tick_retreat(a, r: Dictionary, dt: float) -> void:
	var pl = Game.player
	if pl == null:
		return
	if a.has_meta("rival_channel"):
		var ch := float(a.get_meta("rival_channel")) - dt
		if float(a.hp) < float(a.get_meta("rival_hp_at_retreat")) - float(a.max_hp) * 0.08:
			a.remove_meta("rival_channel")        # interrupted: it has to run
			VFX.text(a.chest(), "Прервано!", Color(1.0, 0.8, 0.5))
			a.apply_status("haste", 10.0, {"mods": {"speed": 0.35}})
			if a.get("brain") != null and a.brain.get("goal") != null:
				a.brain.goal = "flee"
				a.brain.threat = pl
			return
		a.set_meta("rival_channel", ch)
		if ch <= 0.0:
			var away: Vector3 = (a.global_position - pl.global_position)
			away.y = 0
			var dest := Spells._safe_dest(a, a.global_position + away.normalized() * 14.0)
			Motion.blink(a, dest, "dark")
			_escaped(a, r)
		return
	# a physical run: bosses are steered here, NPC brains flee by themselves
	var away2: Vector3 = (a.global_position - pl.global_position)
	away2.y = 0
	if a is Boss or a.get("brain") == null:
		a.move_input = away2.normalized()
	var d: float = a.global_position.distance_to(pl.global_position)
	var los := Combat.line_of_sight(pl.chest(), a.chest())
	var unseen := float(a.get_meta("rival_unseen", 0.0))
	unseen = unseen + dt if not los else 0.0
	a.set_meta("rival_unseen", unseen)
	if d > 26.0 or (unseen > 2.5 and d > 14.0):
		_escaped(a, r)

func _escaped(a, r: Dictionary) -> void:
	stats.escapes += 1
	r.retreats = int(r.retreats) + 1
	close_fight(r, "retreat", a.global_position)
	react(r, "defeat")
	r.state = "recovering"
	r.hp_frac = clampf(float(a.hp) / maxf(1.0, float(a.max_hp)), 0.05, 1.0)
	r.plan = {"stage": "recover", "until": Game.game_time + recover_days(r), "pos": [a.global_position.x, a.global_position.z], "target": [0.0, 0.0], "lair": r.plan.get("lair", [])}
	_lose_gear(r)
	Chronicle.record("rival_escaped", [Game.player, {"id": r.id, "name": full_name(r)}], {"pos_v3": a.global_position, "text": "%s отступил(а) после боя с героем и скрылся(-ась)." % full_name(r)})
	if a is Boss and Game.world and Game.world.has_method("on_boss_escaped"):
		Game.world.on_boss_escaped(a, Game.player)
	# gone beyond the hero's sight: removed from the scene, kept in the world
	var mg = VFX.mgr()
	if mg:
		mg.emit(a.chest(), {"n": 16, "life": 1.2, "col": Color(0.5, 0.48, 0.45, 0.6), "ramp": "smoke", "size": 1.2, "shape": "sphere", "rad": 0.8, "v0": 0.5, "v1": 1.5, "curve": "puff"})
	active.erase(str(r.id))
	a.set_meta("rival_gone", true)
	a.queue_free()

## A rival who fled in a hurry loses part of the kit.
static func _lose_gear(r: Dictionary) -> void:
	if int(r.gear.armor_tier) > 0 and int(r.retreats) % 2 == 0:
		r.gear.armor_tier = int(r.gear.armor_tier) - 1
		r.lost_gear = true

static func recover_days(r: Dictionary) -> float:
	var worst := 0
	for w in r.wounds:
		if not bool(w.get("healed", false)):
			worst = maxi(worst, int(w.sev))
	return [0.4, 0.6, 1.5, 3.0][worst]

# ============================================================ deaths
func _on_killed(victim, killer) -> void:
	if victim == null or not is_instance_valid(victim) or not victim.has_meta("rival_id"):
		if victim != null and is_instance_valid(victim) and killer != null and is_instance_valid(killer) and killer.get("is_player") == true:
			_check_saved(victim)
		return
	var r := rec_of(victim)
	if r.is_empty():
		return
	active.erase(str(r.id))
	stats.deaths += 1
	var by_player: bool = killer != null and is_instance_valid(killer) and killer.get("is_player") == true
	var s0 := session(r)
	var executed: bool = victim.has_meta("rival_yield_seen") or victim.has_meta("executed") or victim.has_meta("finisher_kill") or float(s0.get("last_frac", 0.0)) >= 0.45
	if str(r.side) == "ally":
		close_fight(r, "dead", victim.global_position, {"killer": str(killer.display_name) if killer != null and is_instance_valid(killer) else ""})
		_confirm_death(r, victim.global_position, "fell_in_battle")
		return
	if executed or not by_player or not bool(r.can_return) or int(r.returns) >= int(r.max_returns) or bool(r.final):
		close_fight(r, "dead", victim.global_position)
		_confirm_death(r, victim.global_position, "executed" if executed else "slain")
		return
	# no certainty: the hero did not finish him off or check the body
	close_fight(r, "fallen", victim.global_position)
	react(r, "defeat")
	r.state = "fallen"
	r.unconfirmed = true
	r.fallen_day = Game.game_time
	r.fallen_pos = [victim.global_position.x, victim.global_position.z]
	victim.set_meta("rival_body", str(r.id))

## The hero checks the body / finishes him: certain death.
static func confirm_body(rid: String) -> void:
	var r := get_rec(rid)
	if r.is_empty() or str(r.state) != "fallen":
		return
	_confirm_death(r, Vector3(float(r.fallen_pos[0]), 0, float(r.fallen_pos[1])), "confirmed")

static func _confirm_death(r: Dictionary, pos: Vector3, how: String) -> void:
	stats.confirmed += 1
	# a necromancer bound to a phylactery may come back once through a ritual
	if bool(r.get("phylactery", false)) and int(r.returns) < int(r.max_returns):
		r.state = "recovering"
		r.phylactery = false
		r.necro_return = true
		r.power.hp = maxf(0.8, float(r.power.hp) - 0.1)
		remember(r, "ritual", {"place": place_at(pos), "text": "Филактерия вернула его из смерти"})
		r.plan = {"stage": "recover", "until": Game.game_time + 4.0, "pos": [pos.x, pos.z], "target": [0.0, 0.0], "lair": r.plan.get("lair", [])}
		return
	r.state = "dead"
	r.confirmed = true
	r.unconfirmed = false
	r.death = {"day": Game.game_time, "place": place_at(pos), "how": how}
	remember(r, "death", {"place": place_at(pos), "how": how})
	r.known.location = "погиб у «%s»" % place_at(pos)
	if int(r.encounters) >= 3 or str(r.kind) == "boss" or str(r.career.rank) != "":
		add_monument(r, pos)
	_plan_heir(r)

## Leaving a body unchecked: does he survive? (cunning / cowardly play dead)
static func resolve_fallen(r: Dictionary, reason := "left") -> bool:
	if str(r.state) != "fallen":
		return false
	var base := 0.5 if str(r.kind) == "boss" else 0.35
	if "cunning" in r.traits or "cowardly" in r.traits:
		base += 0.1
	if reason == "abyss":
		base = 0.6
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(r.id) + str(r.fallen_day) + reason)
	var lives: bool = (rng.randf() < base or bool(r.get("force_survive", false))) and not bool(r.get("force_dead", false))
	if lives:
		stats.survived += 1
		r.state = "recovering"
		var why: String = {"left": "игрок оставил его при смерти, не убедившись в гибели", "abyss": "падение не убило его — он выбрался в другом подземье",
			"evacuated": "союзники вынесли раненого"}.get(reason, "выжил")
		remember(r, "survived", {"place": place_at(Vector3(float(r.fallen_pos[0]), 0, float(r.fallen_pos[1]))), "reason": why})
		if reason != "evacuated":
			react(r, "left_for_dead")
		for w in r.wounds:
			w.sev = maxi(int(w.sev), 2)
		if r.wounds.is_empty():
			r.wounds.append({"zone": "chest", "sev": 3, "dtype": "blunt", "day": Game.game_time, "healed": false, "permanent": false})
		r.plan = {"stage": "recover", "until": Game.game_time + recover_days(r) + 1.0, "pos": r.fallen_pos, "target": [0.0, 0.0], "lair": r.plan.get("lair", [])}
		if reason == "abyss":
			r.plan.pos = [float(r.fallen_pos[0]) + 600.0, float(r.fallen_pos[1]) - 400.0]      # another underground region
	else:
		r.state = "dead"
		r.death = {"day": Game.game_time, "place": place_at(Vector3(float(r.fallen_pos[0]), 0, float(r.fallen_pos[1]))), "how": "unconfirmed"}
		_plan_heir(r)
	r.unconfirmed = not lives and false
	return lives

## A rival fell into a chasm / rift: no body, no certainty.
static func fell(a, reason := "abyss") -> void:
	var r := rec_of(a)
	if r.is_empty():
		return
	close_fight(r, "fallen", a.global_position)
	react(r, "defeat")
	r.state = "fallen"
	r.fallen_day = Game.game_time
	r.fallen_pos = [a.global_position.x, a.global_position.z]
	r.unconfirmed = true
	if inst != null:
		inst.active.erase(str(r.id))
	resolve_fallen(r, reason)

# ------------------------------------------------------------ heirs
static func _plan_heir(r: Dictionary) -> void:
	if not str(r.kind) in ["necromancer", "mage", "knight", "boss", "bandit"] or str(r.heir_of) != "":
		return
	if not ("ambitious" in r.traits or "vengeful" in r.traits or str(r.kind) in ["necromancer", "knight"]):
		return
	var pend: Array = meta().get("heirs_pending", [])
	pend.append({"of": r.id, "day": Game.game_time + 2.5})
	meta().heirs_pending = pend

static func _make_heir(of_id: String) -> Dictionary:
	var m := get_rec(of_id)
	if m.is_empty():
		return {}
	var nm: String = {"necromancer": "Ученица", "knight": "Наследник", "mage": "Ученик", "boss": "Наследник", "bandit": "Брат"}.get(str(m.kind), "Ученик")
	var h := create("%s %s" % [nm, str(m.name)], str(m.kind) if str(m.kind) != "boss" else "knight", str(m.def_id),
		{"heir_of": str(m.id), "level": int(m.base_level) + 2, "class_id": str(m.class_id), "weapon": str(m.gear.weapon)})
	var inherit: Array = (m.techniques as Array).slice(0, 2)
	h.techniques = inherit
	h.epithet = "Наследник «%s»" % str(m.name)
	remember(h, "death_of_master", {"place": str(m.get("death", {}).get("place", "")), "master": str(m.name)})
	react(h, "death_of_master")
	(m.heirs as Array).append(str(h.id))
	h.plan = {"stage": "train", "until": Game.game_time + 1.0, "pos": m.plan.get("pos", [0.0, 0.0]), "target": [0.0, 0.0], "lair": []}
	h.state = "alive"
	stats.heirs += 1
	return h

# ============================================================ evolution (off-screen)
## Advance the off-screen plans of all rivals (called on a timer and when
## time passes: sleep, travel, tests).
func tick_world() -> void:
	var now := Game.game_time
	var pend: Array = meta().get("heirs_pending", [])
	for i in range(pend.size() - 1, -1, -1):
		if float(pend[i].day) <= now:
			_make_heir(str(pend[i].of))
			pend.remove_at(i)
	for r in all_recs():
		if str(r.state) == "fallen":
			if _body_near(r, 3.5):
				confirm_body(str(r.id))
				if Game.player != null and Game.player.is_player:
					Events.notify.emit("Вы убедились: %s мёртв." % str(r.name), Color(0.8, 0.8, 0.8))
			elif now - float(r.get("fallen_day", now)) > 0.25 or not _body_near(r, 60.0):
				resolve_fallen(r, "left")
		if not str(r.state) in ["recovering", "alive"] or str(r.side) != "enemy" or active.has(str(r.id)):
			continue
		if int(r.era_seen) != Profile.current_era:
			continue
		_advance(r, now)

func _body_near(r: Dictionary, dist: float) -> bool:
	var pl = Game.player
	if pl == null or not r.has("fallen_pos"):
		return false
	return Vector2(pl.global_position.x, pl.global_position.z).distance_to(Vector2(float(r.fallen_pos[0]), float(r.fallen_pos[1]))) < dist

func _advance(r: Dictionary, now: float) -> void:
	var p: Dictionary = r.plan
	var stage := str(p.get("stage", "none"))
	if stage == "none":
		if r.losses > 0 and wants_revenge(r) and int(r.returns) < int(r.max_returns) + 1:
			p.stage = "gather"
			p.until = now + 0.5
		return
	if now < float(p.get("until", 0.0)) and stage != "travel" and stage != "ready":
		return
	match stage:
		"recover":
			_heal(r)
			r.state = "alive"
			p.stage = "gather"
			p.until = now + 0.8
		"gather":
			_regear(r)
			p.stage = "train"
			p.until = now + 1.2
		"train":
			r.returns = int(r.returns) + 1
			r.level = mini(int(r.base_level) + LEVEL_CAP_BONUS, int(r.level) + 1 + (1 if "ambitious" in r.traits else 0))
			r.power.hp = minf(HP_CAP, float(r.power.hp) + 0.12)
			r.power.dmg = minf(DMG_CAP, float(r.power.dmg) + 0.08)
			_train(r)
			r.epithet = RivalLines.epithet_for(r)
			if not wants_revenge(r):
				p.stage = "none"
				if str(r.rel.state) in ["truce", "respect", "trust"] and ("noble" in r.traits or "cold" in r.traits):
					r.state = "reconciled"
					remember(r, "gave_up_revenge", {"text": "отказался от мести"})
				return
			p.stage = "seek"
			p.until = now + (0.5 if "cunning" in r.traits else 1.0)
			p.method = revenge_method(r)
		"seek":
			# news of the hero: the last place the hero was seen (a real trail)
			var tr: Array = meta().trail
			if tr.is_empty():
				return
			var last: Dictionary = tr.back()
			p.target = [float(last.x), float(last.z)]
			p.stage = "travel"
			remember(r, "learned_of_hero", {"place": str(last.get("place", ""))})
		"travel":
			var cur := Vector2(float(p.pos[0]), float(p.pos[1]))
			var tgt := Vector2(float(p.target[0]), float(p.target[1]))
			var dt_days := clampf(now - float(p.get("last_step", now)), 0.0, 2.0)
			p.last_step = now
			cur = cur.move_toward(tgt, TRAVEL_M_PER_DAY * dt_days)
			p.pos = [cur.x, cur.y]
			# new news of the hero while travelling
			var tr2: Array = meta().trail
			if not tr2.is_empty():
				var l2: Dictionary = tr2.back()
				p.target = [float(l2.x), float(l2.z)]
			if cur.distance_to(tgt) < 300.0:
				p.stage = "ready"
		"ready":
			_try_encounter(r)

static func _heal(r: Dictionary) -> void:
	var look: Dictionary = r.look
	for w in r.wounds:
		if bool(w.get("healed", false)):
			continue
		w.healed = true
		var z := str(w.zone)
		var sev := int(w.sev)
		if sev >= 3 and (z.begins_with("arm") or z.begins_with("leg")):
			w.permanent = true
			var pro: Dictionary = look.get("prosthesis", {})
			var kind := "bone" if str(r.kind) == "necromancer" else ("magic" if str(r.kind) == "mage" or "ambitious" in r.traits else ("mech" if Profile.current_era >= 2 else "bone"))
			if int(r.returns) == 0 and str(r.kind) in ["bandit", "guard", "knight"]:
				look["bandage"] = z            # first comes the bandage; the prosthesis later
			else:
				pro[z] = kind
				look.erase("bandage")
			look["prosthesis"] = pro
		elif sev >= 2 and (z.begins_with("arm") or z.begins_with("leg")):
			look["bandage"] = z
		if z == "head" and sev >= 2:
			var sc: Array = look.get("scars", [])
			if not "face" in sc:
				sc.append("face")
			look["scars"] = sc
			if sev >= 3:
				look["eye"] = "patch"
		if str(w.dtype) == "fire" and sev >= 2:
			look["burns"] = true
	# a bandaged limb that was badly hurt becomes a prosthesis on the next return
	var bz := str(look.get("bandage", ""))
	if bz != "" and int(r.returns) >= 1:
		for w2 in r.wounds:
			if str(w2.zone) == bz and bool(w2.get("permanent", false)):
				var pro2: Dictionary = look.get("prosthesis", {})
				pro2[bz] = "magic" if str(r.kind) != "necromancer" else "bone"
				look["prosthesis"] = pro2
				look.erase("bandage")
				break
	r.look = look
	r.hp_frac = 1.0

static func _regear(r: Dictionary) -> void:
	r.gear.armor_tier = mini(3, int(r.gear.armor_tier) + 1)
	r.look["armor_tier"] = int(r.gear.armor_tier)
	var upgrades := {"dagger_iron": "dagger_curved", "dagger_curved": "blade_tactical", "sword_iron": "sword_steel", "sword_steel": "greatsword", "staff_oak": "staff_alchemical", "bow_short": "bow_long"}
	var w := str(r.gear.weapon)
	if upgrades.has(w) and int(ItemDB.base(str(upgrades[w])).get("era", 0)) <= Profile.current_era:
		r.gear.weapon = upgrades[w]          # never an anachronism: only weapons of this era
	elif w == "":
		r.gear.weapon = {"bandit": "dagger_curved", "mage": "staff_alchemical", "necromancer": "staff_oak", "knight": "sword_steel"}.get(str(r.kind), "")
	remember(r, "new_gear", {"item": str(ItemDB.base(str(r.gear.weapon)).get("name", ""))})
	# allies: the ambitious, the cunning and the proud gather a band (≤ 3)
	if ("cunning" in r.traits or "ambitious" in r.traits or "proud" in r.traits or "obsessed" in r.traits) and int(r.losses) >= 1:
		r.followers = mini(3, int(r.followers) + 1)
		remember(r, "gathered", {"n": int(r.followers)})

## Learn a technique / a counter — only within real limits (level, class,
## time, a mentor for higher techniques).
static func _train(r: Dictionary) -> void:
	var learnt := ""
	for id in DBTechniques.rival_path(r):
		if id in r.techniques:
			continue
		var why := DBTechniques.npc_block(r, id)
		if why == "":
			(r.techniques as Array).append(id)
			learnt = id
			stats.learned += 1
			break
	if learnt != "":
		remember(r, "learned", {"technique": DBTechniques.name_of(learnt)})
	# a counter to what beat him last time (not to everything)
	var m := RivalLines.last_fight(r)
	# DEFENCE 3.0: his blows died on the hero's bullet barrier — he comes back a shield-breaker
	if float(m.get("warded", 0.0)) >= 60.0 and not bool(r.get("ward_breaker", false)):
		r["ward_breaker"] = true
		stats.learned += 1
		remember(r, "counter", {"against": "барьер"})
	var dom := str(m.get("player_dtype", ""))
	if dom != "" and ("cold" in r.traits or "cunning" in r.traits or int(r.returns) >= 1):
		var c: Dictionary = r.counters
		c[dom] = minf(RESIST_CAP, float(c.get(dom, 0.0)) + 0.25)
		r.counters = c
		if dom in ["fire", "lightning", "ice"]:
			r.look["glow"] = {"fire": "#66ccff", "lightning": "#cc99ff", "ice": "#ff9955"}[dom]
		remember(r, "counter", {"against": dom})

# ============================================================ encounters
## How this rival takes revenge (by personality; never inside the hero's
## home or a peaceful town): an open challenge, an ambush on the road, hired
## blades, a magic duel.
static func revenge_method(r: Dictionary) -> String:
	var tr: Array = r.traits
	if str(r.kind) in ["mage", "necromancer"] and ("proud" in tr or "ambitious" in tr or "cold" in tr):
		return "duel"
	if "noble" in tr or "proud" in tr:
		return "challenge"
	if "cowardly" in tr:
		return "hired"
	return "ambush"

func _try_encounter(r: Dictionary) -> void:
	var pl = Game.player
	if pl == null or pl.is_dead or world == null or world.mode != "world" or str(world.dimension) != "":
		return
	var now := Game.game_time
	if now - float(meta().last_encounter) < GLOBAL_GAP_DAYS or now - float(r.last_meet) < RIVAL_GAP_DAYS:
		return
	if CityPeace.inst != null and CityPeace.inst.in_peace_zone(pl.global_position):
		return          # towns stay peaceful: he waits outside
	if Housing.inst != null and Housing.inst.player_home != null:
		return          # never inside the hero's home
	var near := Vector2(float(r.plan.pos[0]), float(r.plan.pos[1])).distance_to(Vector2(pl.global_position.x, pl.global_position.z))
	if near > 400.0:
		return          # not in this region yet
	# World Mind picks the moment: not in the middle of another scene
	if WorldMind.inst != null and WorldMind.inst.world == world and WorldMind.inst.rival_moment(str(r.id)) != "":
		return
	spawn_for_encounter(r)

## Place the rival out of the hero's sight and let him walk in.
func spawn_for_encounter(r: Dictionary):
	var pl = Game.player
	var cam_dir := Vector3(0, 0, 1)
	if world.get("cam") != null:
		cam_dir = Vector3(sin(world.cam.yaw), 0, cos(world.cam.yaw))
	var method := str(r.plan.get("method", "ambush"))
	var pos: Vector3 = pl.global_position + cam_dir * SPAWN_DIST      # behind the camera (an ambush walks in)
	if method in ["challenge", "duel"]:
		pos = pl.global_position - cam_dir * 26.0                     # a challenge stands in plain sight
	pos.y = world.ground_height(pos)
	if method == "hired":
		# a coward pays others; the record remembers who sent them
		for i in 2 + mini(1, int(r.returns)):
			var h = world.spawner.spawn_enemy("bandit", pos + Vector3(2.0 * i, 0, 0), maxi(1, int(r.level)))
			if h:
				h.display_name = "Наёмник «%s»" % str(r.name)
				h.set_meta("hired_by", str(r.id))
				h.add_aggro(pl, 90.0)
		remember(r, "hired", {"n": 2 + mini(1, int(r.returns))})
		meta().last_encounter = Game.game_time
		r.last_meet = Game.game_time
		r.plan.stage = "seek"
		r.plan.until = Game.game_time + 2.0
		stats.encounters += 1
		return null
	var a = null
	if str(r.kind) == "boss" and str(r.boss_id) != "":
		a = world.spawner.spawn_boss(str(r.boss_id), pos, int(r.level), int(r.returns))
	else:
		a = world.spawner.spawn_enemy(str(r.def_id), pos, int(r.level))
	if a == null:
		return null
	bind(a, r)
	a.set_meta("rival_intro", true)
	active[str(r.id)] = a
	r.state = "alive"
	r.plan.stage = "none"
	meta().last_encounter = Game.game_time
	r.last_meet = Game.game_time
	stats.encounters += 1
	stats.returns += 1
	# followers he gathered
	for i in mini(3, int(r.followers)):
		var f = world.spawner.spawn_enemy(str(r.def_id), pos + Vector3(2.0 * (i + 1), 0, 1.5), maxi(1, int(r.level) - 2))
		if f:
			f.add_aggro(pl, 90.0)
	if method in ["challenge", "duel"]:
		a.set_meta("rival_challenge", true)          # waits for the hero to come closer
		Events.notify.emit("%s ждёт вас и вызывает на бой." % full_name(r), Color(1.0, 0.75, 0.5))
	else:
		a.add_aggro(pl, 180.0)
	return a

func _intro(a, r: Dictionary) -> void:
	stats.intros += 1
	a.remove_meta("rival_intro")
	var title := full_name(r).to_upper()
	var sub := ""
	var lf := RivalLines.last_fight(r)
	if not lf.is_empty():
		sub = "Пережил поражение у «%s»" % str(lf.get("place", "дороги"))
	Events.banner.emit(title, sub, Color(1.0, 0.55, 0.35))
	if a.has_meta("rival_challenge"):
		a.remove_meta("rival_challenge")
		if Game.player:
			a.add_aggro(Game.player, 180.0)
	var line := RivalLines.intro_line(r)
	VFX.text(a.chest() + Vector3(0, 1.2, 0), line, Color(1.0, 0.85, 0.7), 0.6)
	Events.notify.emit("%s: %s" % [r.name, line], Color(1.0, 0.8, 0.6))
	r.last_line = line
	CombatFeel.punch(0.08, 0.4)
	# the hero now sees how he changed
	r.known.look = RivalLook.describe(r.look)
	r.known.abilities = (r.techniques as Array).map(func(x): return DBTechniques.name_of(str(x)))
	Chronicle.record("rival_returned", [Game.player, {"id": r.id, "name": full_name(r)}], {"pos_v3": a.global_position, "text": "%s вернулся(-ась) и снова встал(а) на пути героя." % full_name(r)})

# ============================================================ allies
func _check_saved(victim) -> void:
	for o in Game.actors_near(victim.global_position, 10.0):
		if o == victim or o.is_dead or o.get("is_player") == true or o.data == null:
			continue
		if o.last_attacker == victim and float(o.hp) < float(o.max_hp) * 0.6 and Game.player and not Game.is_enemy(o, Game.player):
			note_ally(o, "saved")

## A friendly NPC who was saved / fought along becomes a remembered ally.
static func note_ally(npc, kind: String) -> Dictionary:
	var r := rec_of(npc)
	if r.is_empty():
		var role := str(npc.get("role"))
		r = create(str(npc.display_name), "guard" if role in ["guard", "soldier"] else "ally", str(npc.get("def_id")),
			{"side": "ally", "level": int(npc.data.level) if npc.data else 3, "link": str(npc.get_meta("civic_id", npc.actor_id)), "faction": str(npc.get("faction_id"))})
		npc.set_meta("rival_id", str(r.id))
		stats.allies += 1
	remember(r, kind, {"place": place_at(npc.global_position)})
	react(r, kind)
	r.met = int(r.met) + 1
	return r

## Careers of allies over time (a guard becomes a captain).
static func advance_careers() -> void:
	for r in all_recs():
		if str(r.side) != "ally" or str(r.state) != "alive":
			continue
		var days := Game.game_time - float(r.born_day)
		var deeds := 0
		for m in r.memory:
			if str(m.kind) in ["saved", "together"]:
				deeds += 1
		var rank := ""
		if str(r.kind) == "guard":
			if days >= 3.0 and deeds >= 2:
				rank = "капитан стражи"
			elif days >= 1.0 and deeds >= 1:
				rank = "сержант стражи"
		if rank != "" and rank != str(r.career.rank):
			r.career.rank = rank
			r.rank_told = false
			remember(r, "promotion", {"rank": rank})

## An ally meets the hero again: greeting from memory, a joint task offer.
func greet_ally(npc, r: Dictionary) -> void:
	var line := RivalLines.ally_line(r)
	r.rank_told = true
	VFX.text(npc.chest() + Vector3(0, 1.0, 0), line, Color(0.75, 1.0, 0.75), 1.1)
	Events.notify.emit("%s узнаёт вас: %s" % [r.name, line], Color(0.75, 1.0, 0.75))
	if str(r.career.rank) != "":
		npc.display_name = "%s, %s" % [r.name, r.career.rank]
	if npc.get("dialog_kind") != null and str(npc.dialog_kind) == "":
		npc.dialog_kind = "talk"
		if npc.has_method("_update_interact_grid"):
			npc._update_interact_grid()
	npc.set_meta("talk_cb", func(n):
		var opts: Array = [{"text": "Совместное задание: пойдём вместе", "cb": func(): _ally_join(n, r)}]
		var teach := mentor_offer(r)
		if teach != "":
			opts.append({"text": "Научи меня технике «%s»" % DBTechniques.name_of(teach), "cb": func(): teach_hero(r, teach)})
		opts.append({"text": "Уйти", "cb": func(): pass})
		world.ui.open("dialog", {"title": n.display_name, "text": line, "options": opts}))

## A trusted ally who knows a technique may teach it (the mentor's knowledge
## for the higher arts); the hero still has to meet the other conditions.
static func mentor_offer(r: Dictionary) -> String:
	if Game.player == null or Game.player.data == null or float(r.rel.trust) < 0.8:
		return ""
	var d: CharData = Game.player.data
	for id in r.techniques:
		if not str(id) in d.techniques and not d.knowledge.has("know_" + str(id)):
			return str(id)
	return ""

static func teach_hero(r: Dictionary, id: String) -> void:
	if Game.player == null or Game.player.data == null:
		return
	Game.player.data.knowledge["know_" + id] = true
	remember(r, "taught", {"technique": DBTechniques.name_of(id)})
	Events.banner.emit("Наставник: %s" % str(r.name), "«%s» — теперь её можно изучить" % DBTechniques.name_of(id), Color(0.75, 1.0, 0.75))

func _ally_join(n, r: Dictionary) -> void:
	n.set_meta("ally_follow", Game.game_time + 0.05)
	if n.get("brain") != null and n.brain.has_method("follow"):
		n.brain.follow(Game.player)
	elif n.get("brain") != null and n.brain.get("goal") != null:
		n.brain.goal = "follow"
	remember(r, "together", {"place": place_at(n.global_position)})
	react(r, "together")
	Events.notify.emit("%s идёт с вами." % r.name, Color(0.75, 1.0, 0.75))

# ============================================================ eras
## Five eras: mortals do not live for centuries — their memory survives in
## heirs, orders and records; long-lived beings (liches, dragons, synthetics,
## time travellers) carry their own memory forward.
func on_era_arrival(era: int) -> void:
	for r in all_recs():
		var seen := int(r.era_seen)
		if era <= seen:
			continue
		if bool(r.long_lived) or bool(r.get("time_traveler", false)):
			r.era_seen = era
			remember(r, "crossed_ages", {"era": era})
			continue
		if str(r.state) in ["alive", "recovering", "reconciled"]:
			r.state = "historical"
			r.history = "прожил свою жизнь в эпохе «%s»" % DBEras.era(seen).name
			_legacy(r, era)
		r.era_seen = era

static func _legacy(r: Dictionary, era: int) -> void:
	var famous: bool = str(r.career.rank) != "" or int(r.followers) >= 2 or int(r.encounters) >= 2
	if not famous:
		return
	var friendly: bool = str(r.rel.state) in ["respect", "truce", "trust", "loyalty"] or str(r.state) == "reconciled" or str(r.side) == "ally"
	var order := create("Орден «%s»" % str(r.name), "order", str(r.def_id), {"side": "ally" if friendly else "enemy", "level": int(r.base_level) + 8})
	order.era = era
	order.era_seen = era
	order.heir_of = str(r.id)
	order.state = "alive"
	order.epithet = ""
	remember(order, "founded_by", {"founder": full_name(r), "era": int(r.era)})
	order.rel.respect = 0.8 if friendly else 0.0
	order.rel.grudge = 0.0 if friendly else 1.1
	order.rel.state = rel_state(order)
	(r.heirs as Array).append(str(order.id))
	add_monument(r, Vector3(float(r.plan.pos[0]), 0, float(r.plan.pos[1])))

# ------------------------------------------------------------ monuments
## Famous figures get a monument (a statue on a pedestal, the CC0 «blocky»
## knight / wizard model turned to stone — see ASSETS_REGISTRY). Monuments
## stay in the world in later eras: legacy outlives the person.
const MONUMENT_MODELS := {"knight": "res://assets/thirdparty/vuena_blocky_characters/blocky_03_knight.glb",
	"wizard": "res://assets/thirdparty/vuena_blocky_characters/blocky_05_wizard.glb"}
var _mon_nodes := {}

static func add_monument(r: Dictionary, pos: Vector3) -> Dictionary:
	var mons: Array = meta().get("monuments", [])
	for m in mons:
		if str(m.of) == str(r.id):
			return m
	var model := "wizard" if str(r.kind) in ["mage", "necromancer"] else "knight"
	var m2 := {"of": str(r.id), "name": full_name(r), "pos": [pos.x, pos.z], "era": Profile.current_era, "model": model,
		"friendly": str(r.side) == "ally" or str(r.rel.state) in ["respect", "truce", "trust", "loyalty"]}
	mons.append(m2)
	while mons.size() > 12:
		mons.pop_front()
	meta().monuments = mons
	return m2

func _monuments_tick() -> void:
	var pl = Game.player
	if pl == null or world == null or world.get("fx_root") == null:
		return
	var mons: Array = meta().get("monuments", [])
	for i in mons.size():
		var m: Dictionary = mons[i]
		var key := str(m.of)
		var p := Vector3(float(m.pos[0]), 0, float(m.pos[1]))
		var d := Vector2(p.x - pl.global_position.x, p.z - pl.global_position.z).length()
		var nd = _mon_nodes.get(key)
		if d < 140.0 and int(m.era) <= Profile.current_era and (nd == null or not is_instance_valid(nd)):
			_mon_nodes[key] = build_monument(m)
		elif d > 220.0 and nd != null and is_instance_valid(nd):
			nd.queue_free()
			_mon_nodes.erase(key)

static func build_monument(m: Dictionary) -> Node3D:
	if Game.world == null:
		return null
	var root := Node3D.new()
	Game.world.fx_root.add_child(root)
	var p := Vector3(float(m.pos[0]), 0, float(m.pos[1]))
	p.y = Game.world.ground_height(p) if Game.world.has_method("ground_height") else 0.0
	root.global_position = p
	var stone := MeshLib.mat(Color(0.58, 0.56, 0.52), 0.0, 0.95)
	MeshLib.part(root, MeshLib.box(Vector3(1.8, 1.0, 1.8)), stone, Vector3(0, 0.5, 0))
	MeshLib.part(root, MeshLib.box(Vector3(1.5, 0.2, 1.5)), stone, Vector3(0, 1.1, 0))
	var path: String = MONUMENT_MODELS.get(str(m.model), MONUMENT_MODELS.knight)
	if ResourceLoader.exists(path):
		var ps = load(path)
		if ps is PackedScene:
			var statue: Node3D = ps.instantiate()
			root.add_child(statue)
			statue.position = Vector3(0, 1.2, 0)
			statue.scale = Vector3.ONE * 1.25
			var marble := MeshLib.mat(Color(0.78, 0.76, 0.72) if bool(m.get("friendly", false)) else Color(0.32, 0.3, 0.3), 0.0, 0.8)
			for mi in statue.find_children("*", "MeshInstance3D", true, false):
				(mi as MeshInstance3D).material_override = marble
			var aps := statue.find_children("*", "AnimationPlayer", true, false)
			if not aps.is_empty():
				var ap: AnimationPlayer = aps[0]
				var pose := "cheer" if bool(m.get("friendly", false)) else "punch"
				if ap.has_animation(pose):
					ap.play(pose)
					ap.seek(ap.get_animation(pose).length * 0.45, true)
					ap.pause()          # a statue: one frozen moment
	var lb := Label3D.new()
	lb.text = "В память о «%s»" % str(m.name)
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb.font_size = 42
	lb.pixel_size = 0.006
	lb.position = Vector3(0, 0.6, 1.0)
	lb.modulate = Color(1.0, 0.9, 0.7)
	root.add_child(lb)
	return root

# ============================================================ beasts of the ages
## Rules for each of the 40 beast bosses (DBBeasts), from what the beast is:
## titans are final (they die for good); world beasts roam and may retreat
## to recover once; dungeon lords can only fall back deeper into their own
## lair. Conditions, changes on return and what it may learn are listed.
static func beast_rules(id: String) -> Dictionary:
	var e: Dictionary = DBBeasts.boss(id)
	if e.is_empty():
		return {}
	var cat := str(e.get("cat", "dungeon"))
	var r := {"id": id, "name": str(e.name), "era": int(e.era), "cat": cat}
	match cat:
		"titan":
			r.merge({"can_retreat": false, "can_return": false, "max_returns": 0, "retreat_to": "—",
				"conditions": "не отступает: бьётся до конца", "changes": "—", "learnable": [], "final_death": true})
		"world":
			r.merge({"can_retreat": true, "can_return": true, "max_returns": 1, "retreat_to": "своё логово / дальние земли",
				"conditions": "≤ 22% здоровья, путь отхода открыт, не загнан в угол", "changes": "шрамы и наросты на ранах, сильнее на 1 ступень, ярость при встрече",
				"learnable": ["lt_titan_fist", "lt_storm_carapace"] if int(e.era) >= 1 else ["lt_titan_fist"], "final_death": false})
		_:
			r.merge({"can_retreat": true, "can_return": true, "max_returns": 1, "retreat_to": "глубже в своё подземелье",
				"conditions": "≤ 22% здоровья и есть проход вглубь логова; в закрытой арене — не отступает", "changes": "залеченные раны, восстановленная броня, новая фаза атак",
				"learnable": [], "final_death": false})
	return r

# ============================================================ runtime
func _process(delta: float) -> void:
	if Game.player == null or not is_instance_valid(Game.player):
		return
	_t += delta
	_trail_t += delta
	for id in active.keys():
		var a = active[id]
		if a == null or not is_instance_valid(a) or a.is_dead:
			active.erase(id)
			continue
		var r := get_rec(str(id))
		if r.is_empty():
			continue
		if a.has_meta("rival_intro") and a.global_position.distance_to(Game.player.global_position) < 22.0 and Combat.line_of_sight(Game.player.chest(), a.chest()):
			_intro(a, r)
		if a.has_meta("rival_retreat"):
			_tick_retreat(a, r, delta)
		elif not a.has_meta("rival_react") and float(a.hp) <= float(a.max_hp) * LOW_HP and float(a.hp) > 0.0:
			_react(a, r)
		if a.get("yielding") == true and not a.has_meta("rival_yield_seen"):
			a.set_meta("rival_yield_seen", true)
	if _trail_t >= 4.0:
		_trail_t = 0.0
		_record_trail()
		_watch_spawned()
		_monuments_tick()
	if _t >= 3.0:
		_t = 0.0
		tick_world()
		advance_careers()

## Where the hero was seen: the rivals' only source of news.
func _record_trail() -> void:
	var pl = Game.player
	var tr: Array = meta().trail
	var last: Dictionary = tr.back() if not tr.is_empty() else {}
	if not last.is_empty() and Vector2(float(last.x), float(last.z)).distance_to(Vector2(pl.global_position.x, pl.global_position.z)) < 60.0:
		return
	tr.append({"x": pl.global_position.x, "z": pl.global_position.z, "day": Game.game_time, "place": place_at(pl.global_position)})
	while tr.size() > 12:
		tr.pop_front()

## Known rivals / allies spawned by the world (legends, civic people): bind
## and greet when they are near.
func _watch_spawned() -> void:
	for n in Game.actors_near(Game.player.global_position, 20.0):
		if n == Game.player or n.is_dead or not n.has_meta("rival_id"):
			continue
		var r := rec_of(n)
		if r.is_empty() or str(r.side) != "ally":
			continue
		if Game.game_time - float(r.get("greeted", -9.0)) > 0.5:
			r.greeted = Game.game_time
			greet_ally(n, r)

## Track an engaged significant enemy (boss, elite, legend, a named foe).
static func track(a, kind := "") -> Dictionary:
	if a == null or not is_instance_valid(a):
		return {}
	var r := rec_of(a)
	if not r.is_empty():
		if inst != null:
			inst.active[str(r.id)] = a
		return r
	var k := kind
	if k == "":
		if a is Boss:
			k = "boss"
		elif a.data != null and str(a.data.class_id) == "mage":
			k = "necromancer" if str(a.get("def_id")).contains("necro") else "mage"
		else:
			k = "bandit"
	var extra := {"level": int(a.data.level) if a.get("data") != null and a.data != null else int(a.get("level")) if a.get("level") != null else 5,
		"class_id": str(a.data.class_id) if a.get("data") != null and a.data != null else "warrior",
		"pos": [a.global_position.x, a.global_position.z]}
	if a is Boss:
		var rules := boss_rules(a)
		for kk in rules:
			extra[kk] = rules[kk]
		extra["boss_id"] = str(a.boss_id)
	if a.get("data") != null and a.data != null:
		var w: Dictionary = a.data.inv.equipped("main")
		extra["weapon"] = str(w.get("base", ""))
	if a.get("rig") is HumanoidRig:
		extra["base_look"] = (a.rig as HumanoidRig).look.duplicate(true)
	r = create(str(a.display_name), k, str(a.get("def_id")), extra)
	bind_light(a, r)
	if inst != null:
		inst.active[str(r.id)] = a
	return r

## Mark an actor as this rival without re-equipping (first meeting).
static func bind_light(a, r: Dictionary) -> void:
	a.set_meta("rival_id", str(r.id))

## Per-boss rules: final story bosses never come back.
static func boss_rules(b) -> Dictionary:
	var era_bosses: Array = DBEras.era(Profile.current_era).get("bosses", [])
	var final: bool = str(b.boss_id) == "chronos_avatar" or (not era_bosses.is_empty() and str(era_bosses.back()) == str(b.boss_id))
	var d: Dictionary = b.def if b.get("def") != null else {}
	if d.get("beast", false) and DBBeasts.has_boss(str(b.boss_id)):
		var br := beast_rules(str(b.boss_id))
		return {"final": bool(br.final_death) or final, "can_return": bool(br.can_return) and not final, "can_retreat": bool(br.can_retreat) and not final,
			"max_returns": int(br.max_returns), "lair": [b.global_position.x, b.global_position.z], "phylactery": false}
	return {"final": final, "can_return": not final, "can_retreat": not final and not d.get("immobile", false), "max_returns": 2,
		"lair": [b.global_position.x, b.global_position.z], "phylactery": str(d.get("school", "")) == "necro" or str(b.boss_id).contains("lich")}
