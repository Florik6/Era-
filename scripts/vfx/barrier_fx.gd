class_name BarrierFX
extends Node3D
## Visuals of the bullet barriers (Defence 3.0). Cheap for Android: a few
## unshaded meshes with one fresnel shader, no lights, no particles that live
## long. Rules never read anything from here.
##   I   «Слабый магический щит»  — a faint translucent sphere
##   II  «Уплотнённый барьер»     — a denser sphere with a turning band of runes
##   III «Зеркальная завеса»      — a faceted, mirror-bright polyhedron
##   IV  «Астральная броня»       — a glowing shell along the body's contour
##   V   «Небесный отражатель»    — three large layers and rotating sigil rings
## Hits flash and ripple where they strike; a worn barrier turns orange-red,
## flickers and shows cracks; breaking scatters shards and a wave.

const SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;
uniform vec4 col : source_color = vec4(0.5, 0.8, 1.0, 1.0);
uniform float fill = 0.05;
uniform float rim_k = 0.8;
uniform float pulse = 0.0;
uniform float flicker = 0.0;
uniform float facets = 0.0;
void fragment() {
	float r = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 2.0);
	float f = 1.0 - flicker * step(0.5, fract(TIME * 9.0 + UV.y * 3.0)) * 0.6;
	float facet = facets * step(0.92, fract(UV.x * 12.0)) + facets * step(0.92, fract(UV.y * 8.0));
	ALBEDO = col.rgb * (fill + r * rim_k + pulse * 0.6 + facet * 0.35) * f;
}
"""
const COLORS := [Color(0.55, 0.8, 1.0), Color(0.55, 0.65, 1.0), Color(0.85, 0.95, 1.0), Color(1.0, 0.9, 0.6), Color(1.0, 0.82, 0.45)]
static var _shader: Shader

var stage := 1
var owner_actor = null
var mats: Array = []
var spinners: Array = []
var cracks: Node3D
var _pulse := 0.0
var _frac := 1.0
var _layers := 1

static func _mat(c: Color, fill: float, rim: float, facets := 0.0) -> ShaderMaterial:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("col", c)
	m.set_shader_parameter("fill", fill)
	m.set_shader_parameter("rim_k", rim)
	m.set_shader_parameter("facets", facets)
	return m

## Build the barrier visual on `a` for stage n (returns the node, child of the actor).
static func build(a, n: int) -> BarrierFX:
	if a == null or not is_instance_valid(a):
		return null
	stop_charge(a)
	var fx := BarrierFX.new()
	fx.stage = n
	fx.owner_actor = a
	fx.name = "BarrierFX"
	a.add_child(fx)
	var sc: float = a._scale() if a.has_method("_scale") else 1.0
	fx.position = Vector3(0, 1.0 * sc, 0)
	fx._make(sc)
	fx.scale = Vector3.ONE * 0.2
	var tw := fx.create_tween()
	tw.tween_property(fx, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return fx

func _make(sc: float) -> void:
	var c: Color = COLORS[clampi(stage, 1, 5) - 1]
	match stage:
		1:
			var m := _mat(c, 0.03, 0.55)
			mats.append(m)
			MeshLib.part(self, MeshLib.sphere(1.05 * sc, 18, 10), m, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, false)
		2:
			var m2 := _mat(c, 0.06, 0.9)
			mats.append(m2)
			MeshLib.part(self, MeshLib.sphere(1.1 * sc, 20, 12), m2, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, false)
			var band := Node3D.new()
			add_child(band)
			var rm := _mat(c.lightened(0.3), 0.5, 0.6)
			mats.append(rm)
			for i in 10:
				var ang := TAU * i / 10.0
				MeshLib.part(band, MeshLib.box(Vector3(0.12, 0.2, 0.02) * sc), rm, Vector3(cos(ang), 0.0, sin(ang)) * 1.08 * sc, Vector3(0, -rad_to_deg(ang) + 90.0, 0), Vector3.ONE, false)
			spinners.append([band, 0.9])
		3:
			var m3 := _mat(c, 0.08, 1.1, 1.0)
			mats.append(m3)
			var s := MeshLib.sphere(1.15 * sc, 8, 4)     # few segments: a faceted, mirror-like polyhedron
			MeshLib.part(self, s, m3, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, false)
			var inner := _mat(Color(0.7, 0.85, 1.0), 0.02, 0.4)
			mats.append(inner)
			var p := MeshLib.part(self, MeshLib.sphere(1.0 * sc, 6, 3), inner, Vector3.ZERO, Vector3(0, 30, 0), Vector3.ONE, false)
			spinners.append([p, -0.5])
		4:
			var m4 := _mat(c, 0.1, 1.2)
			mats.append(m4)
			# along the body's contour: a capsule hugging the silhouette, a halo over the head
			MeshLib.part(self, MeshLib.capsule(0.45 * sc, 1.95 * sc), m4, Vector3(0, -0.05 * sc, 0), Vector3.ZERO, Vector3.ONE, false)
			var hm := _mat(c.lightened(0.2), 0.6, 0.5)
			mats.append(hm)
			var halo := MeshLib.part(self, MeshLib.torus(0.18 * sc, 0.22 * sc), hm, Vector3(0, 0.95 * sc, 0), Vector3.ZERO, Vector3.ONE, false)
			spinners.append([halo, 1.5])
		_:
			for i in 3:
				var ml := _mat(c.lerp(Color(1, 1, 1), 0.15 * i), 0.03 + 0.02 * i, 0.7 + 0.15 * i)
				mats.append(ml)
				MeshLib.part(self, MeshLib.sphere((1.35 + 0.17 * i) * sc, 22, 12), ml, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, false)
			var sm := _mat(Color(1.0, 0.92, 0.6), 0.7, 0.5)
			mats.append(sm)
			for j in 3:
				var ring := Node3D.new()
				add_child(ring)
				ring.rotation_degrees = Vector3(60.0 * j, 0, 25.0 * j)
				MeshLib.part(ring, MeshLib.torus(1.62 * sc, 1.68 * sc), sm, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, false)
				for k in 6:
					var ang2 := TAU * k / 6.0
					MeshLib.part(ring, MeshLib.prism(Vector3(0.14, 0.14, 0.03) * sc), sm, Vector3(cos(ang2), 0.0, sin(ang2)) * 1.65 * sc, Vector3(90, 0, 0), Vector3.ONE, false)
				spinners.append([ring, 0.6 + 0.35 * j])
	cracks = Node3D.new()
	cracks.visible = false
	add_child(cracks)
	var cm := _mat(Color(1.0, 0.5, 0.3), 0.9, 0.2)
	mats.append(cm)
	var rad := 1.1 * sc if stage != 4 else 0.5 * sc
	for i in 7:
		var d := Vector3(randf_range(-1, 1), randf_range(-0.6, 0.8), randf_range(-1, 1)).normalized()
		var crack := MeshLib.part(cracks, MeshLib.box(Vector3(0.025, randf_range(0.35, 0.7), 0.01) * sc), cm, d * rad, Vector3(randf_range(0, 360), randf_range(0, 360), randf_range(0, 360)), Vector3.ONE, false)
		crack.look_at_from_position(d * rad, d * rad * 2.0, Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT)

func _process(delta: float) -> void:
	for sp in spinners:
		if is_instance_valid(sp[0]):
			sp[0].rotate_y(float(sp[1]) * delta)
	if _pulse > 0.0:
		_pulse = maxf(0.0, _pulse - delta * 4.0)
		for m in mats:
			(m as ShaderMaterial).set_shader_parameter("pulse", _pulse)

## Durability share, elapsed share and layers left (called each frame by BulletBarrier).
func set_state(frac: float, _elapsed: float, layers: int) -> void:
	if absf(frac - _frac) < 0.01 and layers == _layers:
		return
	_frac = frac
	var base: Color = COLORS[clampi(stage, 1, 5) - 1]
	var c := base.lerp(Color(1.0, 0.45, 0.25), clampf((0.5 - frac) * 2.0, 0.0, 1.0))
	for i in mats.size():
		if i < mats.size() - 1:
			(mats[i] as ShaderMaterial).set_shader_parameter("col", c)
			(mats[i] as ShaderMaterial).set_shader_parameter("flicker", 1.0 if frac < 0.25 else 0.0)
	if cracks != null:
		cracks.visible = frac < 0.35
	if stage == 5 and layers < _layers:
		# the outer layer gives way
		var shells: Array = get_children().filter(func(ch): return ch is MeshInstance3D)
		var idx := shells.size() - 1 - (3 - layers - 1)
		if idx >= 0 and idx < shells.size():
			shells[idx].visible = false
	_layers = layers

# ------------------------------------------------------------------ one-shots
## A strike on the surface: a flash, a ripple, sparks.
static var flashes := 0         # hit flashes shown (tests, diagnostics)

static func hit(w, at: Vector3, nrm: Vector3, amount: float, frac: float) -> void:
	flashes += 1
	var fx = w.fx
	if fx != null and is_instance_valid(fx):
		fx._pulse = minf(1.0, 0.5 + amount / 40.0)
	var c: Color = COLORS[clampi(int(w.stage), 1, 5) - 1].lerp(Color(1.0, 0.5, 0.3), clampf((0.5 - frac) * 2.0, 0.0, 1.0))
	VFX.burst(at, c.lightened(0.3), 6 + mini(10, int(amount / 6.0)), 0.18)
	VFX.ring(at, 0.35 + minf(0.6, amount / 60.0), c, 0.25)
	VFX.flash(at, c, 0.06, 1.5)

## The barrier shatters: shards and a wave.
static func shatter(a, n: int) -> void:
	if a == null or not is_instance_valid(a):
		return
	var c: Color = COLORS[clampi(n, 1, 5) - 1]
	var p: Vector3 = a.chest()
	VFX.burst(p, c.lightened(0.4), 26, 0.35)
	VFX.burst(p, Color(1.0, 0.95, 0.85), 14, 0.2)
	VFX.shock(a.global_position + Vector3(0, 0.6, 0), 2.2 + 0.4 * n, c, 0.35)

## Preparation glow while the barrier is being raised.
static func charge(a, n: int, ct: float) -> void:
	if a == null or not is_instance_valid(a) or ct <= 0.05:
		return
	stop_charge(a)
	var g := Node3D.new()
	g.name = "BarrierCharge"
	a.add_child(g)
	g.position = Vector3(0, 1.0, 0)
	var m := _mat(COLORS[clampi(n, 1, 5) - 1], 0.2, 0.6)
	var ring := MeshLib.part(g, MeshLib.torus(0.7, 0.78), m, Vector3.ZERO, Vector3(90, 0, 0), Vector3.ONE, false)
	ring.scale = Vector3.ONE * 1.6
	var tw := g.create_tween()
	tw.tween_property(ring, "scale", Vector3.ONE * 0.6, ct)
	tw.tween_callback(g.queue_free)

static func stop_charge(a) -> void:
	if a == null or not is_instance_valid(a):
		return
	var g = a.get_node_or_null("BarrierCharge")
	if g != null:
		g.queue_free()
