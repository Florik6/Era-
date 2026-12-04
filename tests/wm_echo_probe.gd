extends Node
## WORLD MIND diagnosis: how much does the mythic «Эхо времени» really add?
## The echo must repeat the hit at 50 % of the damage the hit dealt.
## Prints ECHO_PROBE hits=… echo_ratio=… and ECHO_PROBE_DONE.

func _ready() -> void:
	seed(4242)
	get_tree().root.theme = UITheme.make()
	SaveSys.delete_all()
	Chronicle.clear()
	Profile.new_character("Маг", "mage", false, {"skin": 1, "hair": 1, "hair_color": 1, "beard": 0, "cloth": 0})
	Profile.world_seed = 4242
	Profile.current_era = 0
	Settings.cinematics = 0
	var h := H.new()
	get_tree().root.add_child.call_deferred(h)
	Game.start("world")

class H:
	extends Node
	var w
	var pl
	var log_hits: Array = []

	func rwait(s: float) -> void:
		await get_tree().create_timer(s, true, false, true).timeout

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		_run()

	func _run() -> void:
		await rwait(1.0)
		while Game.world == null or Game.world.player == null:
			await rwait(0.2)
		w = Game.world
		pl = w.player
		await rwait(1.5)
		var lvl := int(OS.get_environment("ECHO_LVL")) if OS.get_environment("ECHO_LVL") != "" else 20
		pl.level = lvl
		pl.data.level = lvl
		var it := ItemDB.create_unique("u_distortion_staff", lvl)
		pl.data.inv.add(it)
		pl.data.inv.equip_item(it)
		pl.refresh_gear()
		pl.data.add_mastery_xp("staff", 40000.0)
		Events.actor_damaged.connect(func(t, amt, src, dt): log_hits.append({"t": t, "amt": amt, "src": src, "dt": dt, "ms": Time.get_ticks_msec()}))
		var tgt = w.spawner.spawn_enemy("bandit", pl.global_position + Vector3(0, 0, 3), lvl)
		await rwait(0.2)
		if tgt.brain != null and tgt.brain.has_method("shutdown"):
			tgt.brain.shutdown()
		tgt.brain = null
		tgt.max_hp = 1.0e7
		tgt.hp = tgt.max_hp
		var ratios: Array = []
		var dmg := float(it.stats.get("dmg", 10.0))
		for i in 12:
			log_hits.clear()
			var info := {"amount": dmg, "dtype": "arcane" if false else "time", "cat": "staff", "melee": false, "proj": "magic", "src": pl}
			var dealt: float = Combat.deal(pl, tgt, info)
			await rwait(0.8)
			var echo := 0.0
			for h in log_hits:
				if h.t == tgt and h.ms > 0 and absf(h.amt - dealt) > 0.001:
					echo += h.amt
			ratios.append(echo / maxf(0.001, dealt))
			print("ECHO_PROBE hit=%.1f echo=%.1f ratio=%.2f" % [dealt, echo, echo / maxf(0.001, dealt)])
		var s := 0.0
		for r in ratios:
			s += r
		print("ECHO_PROBE lvl=%d dmg_pct=%.2f mastery=%d mean_ratio=%.2f (must be 0.50)" % [lvl, pl.stat("dmg_pct"), pl.data.mastery_level("staff"), s / ratios.size()])
		print("ECHO_PROBE_DONE")
		get_tree().quit()
