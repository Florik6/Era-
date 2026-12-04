class_name ChallengeRun
extends Node3D
## One rare trial inside a Dimension arena (see Challenges). It owns the
## trial's rules (checked by the player's item use and ability use), its
## stages, the objective line, success / failure and the reward hand-off.

const SURVIVE_TIME := 90.0
const CHAMPION_TIME := 180.0

static var current: ChallengeRun = null

var dim
var id := ""
var rules: Array = []
var t := 0.0
var stage := 0
var score := 0
var foes: Array = []
var finished := false
var success := false
var _tick := 0.0
var _break_t := 0.0
# vault
var chests: Array = []
var curse := 0.0
var seal = null
var _curse_hit_t := 0.0
# survival
var safe_r := 0.0
var _safe_ring: Node3D
var _spawn_t := 0.0
var kills := 0
var _out_said_t := 0.0

## Is a rule of the running trial in force? (no_potions, no_magic, curse, shrinking)
static func rule(r: String) -> bool:
	return current != null and is_instance_valid(current) and not current.finished and r in current.rules

func setup(d, trial_id: String) -> void:
	dim = d
	id = trial_id
	var df: Dictionary = Challenges.DEFS.get(id, {})
	rules = df.get("rules", []).duplicate()
	current = self
	dim.title = df.get("name", "Испытание")
	dim.subtitle = df.get("desc", "")
	Events.actor_killed.connect(_on_killed)
	Events.chest_opened.connect(_on_chest)
	Events.player_died.connect(_on_player_died)

func _exit_tree() -> void:
	if current == self:
		current = null

func pl():
	return Game.world.player if Game.world else null

func lvl() -> int:
	return Game.world.spawner.level_near_player(0)

func start() -> void:
	match id:
		"champion":
			_champion()
		"waves":
			_wave(1)
		"vault":
			_vault()
		"survival":
			safe_r = dim.radius * 0.9
			_safe_ring = Node3D.new()
			add_child(_safe_ring)
			MeshLib.part(_safe_ring, MeshLib.torus(0.97, 1.0), MeshLib.glow(Color(0.4, 1.0, 0.7), 2.0), Vector3(0, 0.1, 0), Vector3.ZERO, Vector3.ONE, false)
			_safe_ring.global_position = dim.center
			Events.banner.emit("Разлом Выживания", "Держитесь в светлом круге %d секунд — он сжимается." % int(SURVIVE_TIME), Color(0.5, 1.0, 0.7))
		"master":
			_master(1)
	if id != "vault":
		# a way to give up (counts as a failed attempt)
		var rx = Dimension.DimensionExit.new()
		rx.dim = dim
		rx.retreat = true
		dim.add_child(rx)
		rx.global_position = dim.center + Vector3(3.5, 0, dim.radius * 0.7 + 1.5)
	if "no_potions" in rules or "no_magic" in rules:
		var r: Array = []
		if "no_potions" in rules:
			r.append("зелья запрещены")
		if "no_magic" in rules:
			r.append("магия запрещена")
		Events.notify.emit("Правила испытания: " + ", ".join(r), Color(1.0, 0.8, 0.4))

# ------------------------------------------------------------------ helpers
func _alive() -> Array:
	var out: Array = []
	for a in foes:
		if a != null and is_instance_valid(a) and not a.is_dead:
			out.append(a)
	return out

func _edge_pos(rf: float = 0.75) -> Vector3:
	var a := randf() * TAU
	var p: Vector3 = dim.center + Vector3(cos(a), 0, sin(a)) * dim.radius * rf
	p.y = dim.floor_y + 0.3
	return p

func _enemy(eid: String, p: Vector3, level: int):
	var m = Game.world.spawner.spawn_enemy(eid, p, level)
	if m == null:
		return null
	Game.world.spawner.normalize_to_era(m, Game.world.spawner.enemy_era(eid))
	m.team = "monster"
	if m is Monster:
		m.home = dim.center
		m.leash = dim.radius * 2.5
	m.add_aggro(pl(), 600.0)
	foes.append(m)
	return m

func _fighter(role: String, p: Vector3, level: int, nm: String):
	var fl: Array = Game.world.factions.list() if Game.world.factions else []
	if fl.is_empty():
		return null
	var s = Game.world.spawner.spawn_soldier(fl[0], role, p, level)
	if s == null:
		return null
	s.team = "monster"
	s.faction_id = ""
	s.squad = {}
	s.display_name = nm
	s.elite = true
	s.add_aggro(pl(), 900.0)
	foes.append(s)
	return s

func _pool() -> Array:
	var ed: Dictionary = DBEras.era(Profile.current_era)
	var pool: Array = Game.world.spawner.suitable(ed.enemies + ed.night_enemies)
	return pool if not pool.is_empty() else ed.enemies

# ------------------------------------------------------------------ champion
func _champion() -> void:
	var c = _fighter("commander", dim.center + Vector3(0, 0.3, -dim.radius * 0.4), lvl() + 3, "Чемпион эпохи")
	if c:
		c.max_hp *= 1.8
		c.hp = c.max_hp
	stage = 1
	Events.banner.emit("Испытание Чемпиона", "Победите чемпиона за %d минуты. Зелья запрещены." % int(CHAMPION_TIME / 60.0), Color(1.0, 0.8, 0.35))

# ------------------------------------------------------------------ waves
func _wave(n: int) -> void:
	stage = n
	var pool := _pool()
	var cnt: int = [0, 3, 4, 5, 6, 4][n]
	for i in cnt:
		_enemy(pool[randi() % pool.size()], _edge_pos(), lvl() + n / 2)
	if n == 5:
		var e = _enemy(pool[pool.size() - 1], _edge_pos(0.6), lvl() + 3)
		if e:
			e.elite = true
			e.display_name = "Элита арены: " + e.display_name
			e.max_hp *= 2.5
			e.hp = e.max_hp
			e.base_dmg *= 1.3
	Events.banner.emit("Волна %d/5" % n, "Врагов: %d" % _alive().size(), Color(1.0, 0.7, 0.35))

# ------------------------------------------------------------------ vault
func _vault() -> void:
	var w = Game.world
	for i in 5:
		var a := TAU * i / 5.0 + 0.3
		var ch = load("res://scripts/world/chest.gd").new()
		ch.set("tier", "rich")
		ch.set("lvl", w.spawner.level_near_player(2))
		dim.add_child(ch)
		ch.global_position = dim.center + Vector3(cos(a), 0, sin(a)) * dim.radius * 0.6
		chests.append(ch)
	seal = EventObject.new()
	seal.kind = "monolith"
	seal.label = "Печать очищения"
	seal.on_use = func(_a = null):
		if seal.used:
			return
		seal.used = true          # one cleansing per vault
		Game.grid.remove(seal, "interact")
		curse = maxf(0.0, curse - 45.0)
		VFX.ring(seal.global_position, 6.0, Color(0.7, 1.0, 1.0), 0.9)
		Audio.play_sfx("heal", seal.global_position)
		Events.notify.emit("Печать очищения: проклятие ослабло (%d%%). Больше её не использовать." % int(curse), Color(0.7, 1.0, 1.0))
	dim.add_child(seal)
	seal.global_position = dim.center
	dim._open_exit()
	stage = 1
	Events.banner.emit("Проклятая Сокровищница", "Каждый открытый сундук усиливает проклятие и будит стражей. Выход открыт — уйти можно в любой момент.", Color(0.8, 0.55, 1.0))

func _on_chest(_a, ch) -> void:
	if finished or id != "vault" or not ch in chests:
		return
	score += 1
	curse = minf(100.0, curse + 18.0)
	var pool := _pool()
	for i in 2:
		_enemy(pool[randi() % pool.size()], ch.global_position + Vector3(randf_range(-3, 3), 0, randf_range(-3, 3)), lvl() + 1 + score / 2)
	Events.notify.emit("Сундук %d/5 открыт — проклятие %d%%, проснулись стражи!" % [score, int(curse)], Color(0.85, 0.55, 1.0))
	if score >= 5:
		var w = Game.world
		var it := ItemDB.random_for_era(Profile.current_era, w.player.level, "rift", 0.5)
		w.loot.spawn_drop(it, dim.center + Vector3(0, 0, 2.0))
		Events.banner.emit("Все сундуки вскрыты!", "Реликвия сокровищницы лежит у печати. Уходите, пока проклятие не убило вас.", Color(1.0, 0.8, 0.4))

# ------------------------------------------------------------------ master
func _master(n: int) -> void:
	stage = n
	var spec: Array = [[], ["heavy", "Мастер клинка"], ["archer", "Мастер стрелы"], ["mage", "Боевой маг"]][n]
	var m = _fighter(spec[0], dim.center + Vector3(0, 0.3, -dim.radius * 0.4), lvl() + 2 + n, spec[1])
	if m:
		m.max_hp *= 1.4
		m.hp = m.max_hp
	Events.banner.emit("Мастер %d/3: %s" % [n, spec[1]], "Только оружие — магия и зелья запрещены.", Color(1.0, 0.8, 0.35))

# ------------------------------------------------------------------ tick
func _process(delta: float) -> void:
	if finished or pl() == null or Game.world.dimension != "challenge":
		return
	t += delta
	if id == "vault":
		_vault_tick(delta)
	elif id == "survival":
		_survival_tick(delta)
	_tick += delta
	if _tick < 0.4:
		return
	_tick = 0.0
	match id:
		"champion":
			if _alive().is_empty() and stage == 1:
				score = 1
				_finish(true)
			elif t >= CHAMPION_TIME:
				_finish(false, "Время вышло.")
		"waves":
			if _alive().is_empty():
				_break_t += 0.4
				if stage >= 5:
					score = 5
					_finish(true)
				elif _break_t >= 3.0:
					_break_t = 0.0
					score = stage
					_wave(stage + 1)
		"master":
			if _alive().is_empty():
				_break_t += 0.4
				if stage >= 3:
					score = 3
					_finish(true)
				elif _break_t >= 2.0:
					_break_t = 0.0
					score = stage
					_master(stage + 1)

func _vault_tick(delta: float) -> void:
	curse = minf(100.0, curse + delta * 0.8)
	_curse_hit_t += delta
	if curse >= 60.0 and _curse_hit_t >= 1.0:
		_curse_hit_t = 0.0
		var k := 0.015 if curse < 100.0 else 0.05
		pl().take_damage({"amount": pl().max_hp * k, "dtype": "dark", "src": null, "curse": true})
		VFX.text(pl().chest(), "Проклятие", Color(0.75, 0.4, 1.0), 0.8)

func _survival_tick(delta: float) -> void:
	var k := clampf(t / SURVIVE_TIME, 0.0, 1.0)
	safe_r = lerpf(dim.radius * 0.9, 10.0, k)
	if _safe_ring:
		_safe_ring.scale = Vector3(safe_r, 1.0, safe_r)
	var off: Vector3 = pl().global_position - dim.center
	off.y = 0
	_out_said_t -= delta
	if off.length() > safe_r:
		_curse_hit_t += delta
		if _curse_hit_t >= 0.5:
			_curse_hit_t = 0.0
			pl().take_damage({"amount": pl().max_hp * 0.02, "dtype": "dark", "src": null})
			if _out_said_t <= 0.0:
				_out_said_t = 3.0
				Events.notify.emit("Вы вне безопасного круга — вернитесь!", Color(1.0, 0.45, 0.35))
	_spawn_t -= delta
	if _spawn_t <= 0.0:
		_spawn_t = lerpf(4.0, 1.5, k)
		var pool := _pool()
		for i in (1 if k < 0.5 else 2):
			_enemy(pool[randi() % pool.size()], _edge_pos(clampf(safe_r / dim.radius + 0.1, 0.4, 0.9)), lvl() + int(k * 3.0))
	score = int(t)
	if t >= SURVIVE_TIME:
		score = int(SURVIVE_TIME)
		for a in _alive():
			VFX.burst(a.chest(), Color(0.5, 1.0, 0.7), 10, 0.3)
			a.queue_free()
		_finish(true)

func _on_killed(victim, _killer) -> void:
	if victim in foes:
		kills += 1

func _on_player_died() -> void:
	if not finished:
		_finish(false, "Вы пали.")

# ------------------------------------------------------------------ end
func _finish(ok: bool, why: String = "") -> void:
	if finished:
		return
	finished = true
	success = ok
	dim.done = true
	if id != "vault":
		dim._open_exit()
	if ok:
		Audio.play_sfx("capture")
		Events.banner.emit("Испытание пройдено", "%s — выход открыт." % dim.title, Color(0.6, 1.0, 0.6))
	else:
		Events.banner.emit("Испытание провалено", why, Color(1.0, 0.5, 0.4))
	if Challenges.inst != null:
		Challenges.inst.on_result(id, ok, score)

## The vault ends when the hero walks out: the chests opened are the score.
func on_leave() -> void:
	if finished:
		return
	if id == "vault":
		finished = true
		success = score > 0
		if Challenges.inst != null:
			Challenges.inst.on_result(id, success, score)
	else:
		_finish(false, "Вы покинули арену.")

func objective_text() -> String:
	var nm: String = dim.title
	if finished:
		return "[color=#9dffb0]%s: %s — выход открыт[/color]" % [nm, "пройдено" if success else "провалено"]
	match id:
		"champion":
			return "[color=#ffd36b]%s:[/color] победите чемпиона · ⏱ %d с" % [nm, int(maxf(0.0, CHAMPION_TIME - t))]
		"waves":
			return "[color=#ffd36b]%s:[/color] волна %d/5 · врагов %d" % [nm, stage, _alive().size()]
		"vault":
			return "[color=#c9a0ff]%s:[/color] сундуков %d/5 · проклятие %d%% · печать: %s" % [nm, score, int(curse), "есть" if seal != null and is_instance_valid(seal) and not seal.used else "использована"]
		"survival":
			return "[color=#9dffb0]%s:[/color] продержитесь %d с · круг %d м · убито %d" % [nm, int(maxf(0.0, SURVIVE_TIME - t)), int(safe_r), kills]
		"master":
			return "[color=#ffd36b]%s:[/color] мастер %d/3" % [nm, stage]
	return nm
