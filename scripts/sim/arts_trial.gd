class_name ArtsTrial
## The trial of a discipline (the gate of the tenth, supreme technique): a
## keeper of the discipline who knows its arts appears in a ring of runes
## and must be beaten. The reward is the mark of the trial, the scroll of
## the supreme technique and two art points — never the technique itself.

static var stats := {"started": 0, "won": 0}
static var keepers := {}

static func start(gi: int, pl) -> Node:
	if Game.world == null or pl == null or not is_instance_valid(pl):
		return null
	var old = keepers.get(gi)
	if old != null and is_instance_valid(old) and not old.is_dead:
		return old
	var g: Dictionary = DBTechniques.GROUPS[gi]
	var pos: Vector3 = pl.global_position + pl.facing * 12.0
	pos.y = Game.world.ground_height(pos)
	var k = Game.world.spawner.spawn_enemy("trial_keeper", pos, maxi(12, pl.level))
	if k == null:
		return null
	k.display_name = "Хранитель направления «%s»" % str(g.name)
	k.set_meta("art_trial", gi)
	k.set_meta("art_mentor", true)
	for e in DBTechniques.of_group(gi):
		if int(e.pos) <= 8:
			k.data.techniques.append(str(e.id))
	var sch := str(g.school)
	if sch != "best":
		k.data.learn_school(sch)
		k.data.schools[sch].lvl = 22
	k.max_hp = 1100.0 + 70.0 * float(pl.level)
	k.hp = k.max_hp
	k.add_aggro(pl, 120.0)
	Game.world.spawner.name_tag(k, g.col)
	MagicFX.ground_rune(pos, str(g.rune), g.col, 9.0, 8.0, 0.4, 1.2)
	keepers[gi] = k
	stats.started += 1
	k.died.connect(func(_a, killer): _won(gi, killer))
	Events.banner.emit("Испытание направления «%s»" % str(g.name), "Одолейте Хранителя", g.col)
	return k

static func _won(gi: int, killer) -> void:
	var pl = Game.player
	if pl == null or not is_instance_valid(pl) or pl.data == null:
		return
	var g: Dictionary = DBTechniques.GROUPS[gi]
	var d: CharData = pl.data
	d.knowledge["trial_art_" + str(g.id)] = true
	d.knowledge["art_pts_bonus"] = int(d.knowledge.get("art_pts_bonus", 0)) + 2
	var supreme: Dictionary = DBTechniques.of_group(gi).back()
	d.inv.add(DBTechniques.scroll(str(supreme.id)))
	stats.won += 1
	Chronicle.record("trial", [pl], {"text": "%s прошёл(а) испытание направления «%s»." % [Profile.char.name, str(g.name)], "extra": {"art_group": gi}})
	Events.banner.emit("Испытание пройдено", "Направление «%s»: путь к высшей технике открыт" % str(g.name), g.col)
