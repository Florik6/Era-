class_name CombatOverlay
extends CanvasLayer
## Screen-space combat accents under the HUD: a short faint flash for
## heavy finishers/parries/ultimates and anime-style speed lines for dashes.
## Both are brief and translucent so enemies and danger zones stay visible.
## DEFENCE 3.0: a damage direction indicator — when the hero is hit, an arc
## and a chevron at the edge of a circle around the screen centre point to
## where the blow / shot came from (relative to the camera), for ~1.3 s, and
## follow the attacker while they fade. Colour: red — close blow, amber —
## shot from afar, violet — magic; thicker for heavier hits.

var _flash: ColorRect
var _lines: Control
var _lines_t := 0.0
var _lines_dur := 0.3
var _lines_k := 1.0
var _seed := 0
var world
var _dirs: Control
## active indicators: {id, pos, src, t, k, col}
var hits: Array = []
const DIR_DUR := 1.3
static var shown := 0

func setup(w) -> void:
	world = w
	layer = 9
	_flash = ColorRect.new()
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(1, 1, 1, 0)
	add_child(_flash)
	_lines = Control.new()
	_lines.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lines.draw.connect(_draw_lines)
	add_child(_lines)
	_dirs = Control.new()
	_dirs.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dirs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dirs.draw.connect(_draw_dirs)
	add_child(_dirs)
	Events.actor_damaged.connect(_on_damaged)

func _exit_tree() -> void:
	if Events.actor_damaged.is_connected(_on_damaged):
		Events.actor_damaged.disconnect(_on_damaged)

func _on_damaged(tgt, amount: float, src, dtype: String) -> void:
	if world == null or tgt == null or tgt != world.get("player") or src == null or not is_instance_valid(src) or src == tgt or not (src is Node3D):
		return
	var d: float = (src.global_position - tgt.global_position).length()
	var col := Color(1.0, 0.22, 0.18)
	if dtype in Hardcore.MAGIC_TYPES or tgt.last_hit_school != "":
		col = Color(0.75, 0.4, 1.0)
	elif d > 4.0:
		col = Color(1.0, 0.68, 0.2)
	var k := clampf(amount / maxf(1.0, tgt.max_hp) * 6.0, 0.35, 1.0)
	var id: int = src.get_instance_id()
	for h in hits:
		if h.id == id:
			h.t = DIR_DUR
			h.k = maxf(float(h.k), k)
			h.col = col
			h.pos = src.global_position
			return
	shown += 1
	hits.append({"id": id, "src": weakref(src), "pos": src.global_position, "t": DIR_DUR, "k": k, "col": col})
	if hits.size() > 6:
		hits.pop_front()

## Screen angle (radians, 0 = up / straight ahead of the camera, clockwise) of a world point from the hero.
func dir_angle(pos: Vector3) -> float:
	var cam := get_viewport().get_camera_3d() if get_viewport() else null
	var pl = world.get("player") if world else null
	if cam == null or pl == null or not is_instance_valid(pl):
		return 0.0
	var to: Vector3 = pos - pl.global_position
	var f := -cam.global_basis.z
	f.y = 0.0
	var r := cam.global_basis.x
	r.y = 0.0
	if f.length() < 0.01 or r.length() < 0.01:
		return 0.0
	return atan2(to.dot(r.normalized()), to.dot(f.normalized()))

func _draw_dirs() -> void:
	if hits.is_empty():
		return
	var sz := _dirs.size
	var c := sz * 0.5
	var rad := minf(sz.x, sz.y) * 0.34
	for h in hits:
		var a := clampf(float(h.t) / DIR_DUR, 0.0, 1.0)
		var ang := dir_angle(h.pos)
		var sa := ang - PI * 0.5            # screen angle from +x (y down)
		var col: Color = h.col
		var k: float = h.k
		var spread := 0.22 + 0.12 * k
		var w := 5.0 + 7.0 * k
		_dirs.draw_arc(c, rad, sa - spread, sa + spread, 18, Color(col.r, col.g, col.b, 0.75 * a), w, true)
		var v := Vector2(cos(sa), sin(sa))
		var n := Vector2(-v.y, v.x)
		var tip := c + v * (rad + 26.0 + 6.0 * k)
		var base := c + v * (rad + 10.0)
		_dirs.draw_colored_polygon(PackedVector2Array([tip, base + n * (12.0 + 4.0 * k), base - n * (12.0 + 4.0 * k)]), Color(col.r, col.g, col.b, 0.9 * a))

func flash(c: Color, strength: float) -> void:
	if _flash == null:
		return
	_flash.color = Color(c.r, c.g, c.b, clampf(strength, 0.0, 0.35))
	var tw := _flash.create_tween()
	tw.tween_property(_flash, "color:a", 0.0, 0.16).set_trans(Tween.TRANS_SINE)

func speed_lines(dur: float, strength: float = 1.0) -> void:
	_lines_t = dur
	_lines_dur = maxf(0.05, dur)
	_lines_k = strength
	_seed = randi()

func _process(delta: float) -> void:
	if not hits.is_empty():
		var rd := delta / maxf(0.1, Engine.time_scale)       # real time: slow-mo does not freeze the warning
		for h in hits:
			h.t = float(h.t) - rd
			var s = h.src.get_ref()
			if s != null and is_instance_valid(s):
				h.pos = s.global_position
		hits = hits.filter(func(h): return float(h.t) > 0.0)
		_dirs.queue_redraw()
	if _lines_t > 0.0:
		_lines_t -= delta / maxf(0.1, Engine.time_scale)
		_lines.queue_redraw()
	elif _lines_t > -1.0:
		_lines_t = -2.0
		_lines.queue_redraw()

func _draw_lines() -> void:
	if _lines_t <= 0.0:
		return
	var sz := _lines.size
	var c := sz * 0.5
	var a := clampf(_lines_t / _lines_dur, 0.0, 1.0) * 0.35 * _lines_k
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed + int(_lines_t * 30.0)
	var n := 34
	var outer := sz.length() * 0.55
	for i in n:
		var ang := TAU * (float(i) + rng.randf() * 0.6) / n
		var dir := Vector2(cos(ang), sin(ang))
		var inner := outer * rng.randf_range(0.55, 0.78)
		var w := rng.randf_range(1.5, 4.0)
		_lines.draw_line(c + dir * inner, c + dir * outer, Color(1, 1, 1, a * rng.randf_range(0.5, 1.0)), w)
