extends Node
## Third-party assets of 0.16.0: the registry matches the build. Every file
## listed exists and loads (textures, sounds, glTF characters with their
## animations), every resource carries its licence file (CC0), every sound
## and texture is really used by the game code, and the monument built from
## a character model appears in the world. Prints ASSETS_DONE pass=N fail=M.

func _ready() -> void:
	get_tree().root.theme = UITheme.make()
	SaveSys.delete_all()
	Profile.new_character("Странник", "warrior", false, {"skin": 1, "hair": 1, "hair_color": 1, "beard": 1, "cloth": 0})
	Profile.world_seed = 5151
	Settings.cinematics = 0
	var h := H.new()
	get_tree().root.add_child.call_deferred(h)
	Game.start("world")

class H:
	extends Node
	var pass_n := 0
	var fail_n := 0

	func ck(nm: String, ok: bool, extra := "") -> void:
		if ok:
			pass_n += 1
		else:
			fail_n += 1
		print("CHECK ", "OK   " if ok else "FAIL ", nm, ("  (" + extra + ")") if extra != "" else "")

	func wait(s: float) -> void:
		await get_tree().create_timer(s, true, false, true).timeout

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		_run()

	func _run() -> void:
		await wait(2.5)
		var txt := FileAccess.get_file_as_string("res://assets/thirdparty/registry.json")
		var reg = JSON.parse_string(txt)
		ck("the registry of installed resources exists and parses", reg is Dictionary and reg.has("resources"))
		if not (reg is Dictionary):
			print("ASSETS_DONE pass=%d fail=%d" % [pass_n, fail_n + 1])
			get_tree().quit()
			return
		var code := ""
		for f in ["res://scripts/combat/arts_fx.gd", "res://scripts/sim/rivals.gd"]:
			code += FileAccess.get_file_as_string(f)
		var missing: Array = []
		var bad_lic: Array = []
		var unused: Array = []
		var n_files := 0
		for r in reg.resources:
			var lic := FileAccess.get_file_as_string("res://" + str(r.license_file))
			if not lic.contains("CC0") or str(r.license) != "CC0-1.0" or str(r.source) == "" or str(r.commit).length() < 40:
				bad_lic.append(r.id)
			for f in r.files:
				n_files += 1
				var path := "res://" + str(f)
				if not ResourceLoader.exists(path):
					missing.append(f)
					continue
				var res = load(path)
				if res == null:
					missing.append(f)
				var stem := str(f).get_file().get_basename()
				if str(f).ends_with(".wav") and not code.contains("\"%s\"" % stem):
					unused.append(stem)
				if str(f).ends_with(".png") and not code.contains("\"%s\"" % stem):
					unused.append(stem)
		ck("every registered file (%d) exists in the build and loads" % n_files, missing.is_empty(), str(missing))
		ck("every resource has its CC0 licence file, source URL and exact commit", bad_lic.is_empty(), str(bad_lic))
		ck("every registered sound and texture is used by the game code", unused.is_empty(), str(unused))
		var snd = load("res://assets/audio/sfx/k_punch_heavy.wav")
		ck("converted sounds are real audio streams (WAV 22 kHz mono)", snd is AudioStreamWAV and (snd as AudioStreamWAV).mix_rate == 22050 and not (snd as AudioStreamWAV).stereo)
		var ps = load("res://assets/thirdparty/vuena_blocky_characters/blocky_03_knight.glb")
		var anims: Array = []
		if ps is PackedScene:
			var n: Node = ps.instantiate()
			var aps := n.find_children("*", "AnimationPlayer", true, false)
			if not aps.is_empty():
				anims = Array((aps[0] as AnimationPlayer).get_animation_list())
			ck("the character model has a skeleton and its animations", not n.find_children("*", "Skeleton3D", true, false).is_empty() and "idle" in anims and "punch" in anims, str(anims))
			n.free()
		else:
			ck("the character model has a skeleton and its animations", false, "not a scene")
		var t0 := ArtsFX.tex_flashes
		ArtsFX.tex_flash(Game.player.global_position + Vector3(0, 1.5, 2), "effect_4", 2.0, Color(0.5, 0.8, 1.0))
		ck("VFX textures render as art flashes", ArtsFX.tex_flashes == t0 + 1 and ArtsFX.tex_mat("effect_4", Color.WHITE).albedo_texture != null)
		var rec := Rivals.create("Хельга Несокрушимая", "knight", "bandit", {"traits": ["noble", "loyal"], "side": "ally"})
		var m := Rivals.add_monument(rec, Game.player.global_position + Vector3(6, 0, 6))
		var nd := Rivals.build_monument(m)
		var statue := nd != null and not nd.find_children("*", "Skeleton3D", true, false).is_empty() and not nd.find_children("*", "Label3D", true, false).is_empty()
		ck("a famous rival's monument stands in the world (stone statue of the model + inscription)", statue)
		ck("monuments are kept in the profile (they outlive the era)", (Rivals.meta().get("monuments", []) as Array).size() >= 1 and Profile.to_dict().rivals._meta.has("monuments"))
		print("ASSETS_DONE pass=%d fail=%d" % [pass_n, fail_n])
		get_tree().quit()
