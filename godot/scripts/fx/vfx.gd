extends RefCounted
## One way for every script to make a visual effect (the user, 2026-12-15: the toolkit first): a burst of
## particles at a point, made here (no files), gone by itself when it's done. Small and quiet, never in the way.
##   Vfx.spawn(self, "dust", pos)                    a puff of dust (a fall, a kick, a car off the road)
##   Vfx.spawn(self, "sparks", pos, normal, 1.5)     bigger, thrown along the surface's normal
## Presets (PRESETS): dust, smoke, sparks, splash, glass, debris, hit (a blow landing: a small burst of dust).
## Also the shared pieces drive_fx.gd builds its trails from: soft_dot() and quad().
## --vfxlog: each effect printed (testing).

const PRESETS := {
	# amount, life (s), size (m), colour, speed [min, max], gravity (y), spread (°), grow (×), additive
	"dust":   [18, 1.6, 0.7, Color(0.62, 0.52, 0.4, 0.35), [0.6, 1.6], 0.2, 70.0, 2.6, false],
	"smoke":  [14, 2.6, 0.9, Color(0.35, 0.35, 0.37, 0.35), [0.4, 1.0], 0.5, 25.0, 3.0, false],
	"sparks": [22, 0.45, 0.06, Color(1.0, 0.75, 0.35, 1.0), [3.0, 7.0], -9.8, 55.0, 0.4, true],
	"splash": [24, 0.7, 0.12, Color(0.8, 0.86, 0.92, 0.6), [1.5, 3.5], -9.8, 40.0, 0.7, false],
	"glass":  [26, 1.1, 0.05, Color(0.85, 0.92, 0.95, 0.85), [1.5, 4.0], -9.8, 60.0, 1.0, true],
	"debris": [16, 1.3, 0.09, Color(0.32, 0.28, 0.24, 1.0), [1.5, 3.5], -9.8, 50.0, 1.0, false],
	"hit":    [8, 0.5, 0.35, Color(0.75, 0.7, 0.62, 0.3), [0.6, 1.4], 0.0, 80.0, 2.0, false],
}

static var _dot: Texture2D


## A round soft dot (no file): puffs are round, not square.
static func soft_dot() -> Texture2D:
	if _dot:
		return _dot
	var n := 32
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var d := Vector2(x - n * 0.5 + 0.5, y - n * 0.5 + 0.5).length() / (n * 0.5)
			var a := clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a * a * (3.0 - 2.0 * a)))
	_dot = ImageTexture.create_from_image(img)
	return _dot


## A camera-facing particle quad in that colour (additive: it glows, as sparks do).
static func quad(size: float, col: Color, additive := false) -> QuadMesh:
	var qm := QuadMesh.new()
	qm.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if additive else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = col
	m.albedo_texture = soft_dot()
	m.vertex_color_use_as_albedo = true
	m.disable_receive_shadows = true
	qm.material = m
	return qm


static func spawn(from: Node, effect: String, at: Vector3, normal := Vector3.UP, scale := 1.0) -> CPUParticles3D:
	if "--vfxlog" in OS.get_cmdline_user_args():
		print("VFX %s at %s" % [effect, str(at.round())])
	if from == null or not from.is_inside_tree() or not PRESETS.has(effect):
		return null
	var pr: Array = PRESETS[effect]
	var p := CPUParticles3D.new()
	p.name = "Vfx_" + effect
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = maxi(1, int(round(int(pr[0]) * clampf(scale, 0.5, 3.0))))
	p.lifetime = float(pr[1])
	p.mesh = quad(float(pr[2]) * scale, pr[3], bool(pr[8]))
	p.direction = Vector3.UP
	p.spread = float(pr[6])
	p.initial_velocity_min = float(pr[4][0]) * sqrt(scale)
	p.initial_velocity_max = float(pr[4][1]) * sqrt(scale)
	p.gravity = Vector3(0, float(pr[5]), 0)
	p.damping_min = 0.5
	p.damping_max = 2.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.08 * scale
	var c := Curve.new()                                 # (grows or shrinks over its life)
	c.add_point(Vector2(0, 0.6))
	c.add_point(Vector2(1, float(pr[7])))
	p.scale_amount_curve = c
	var g := Gradient.new()                              # (in quickly, out slowly)
	g.set_color(0, Color(1, 1, 1, 0))
	g.add_point(0.1, Color(1, 1, 1, 1))
	g.set_color(g.get_point_count() - 1, Color(1, 1, 1, 0))
	p.color_ramp = g
	var host: Node = from.get_tree().current_scene if from.get_tree().current_scene else from.get_tree().root
	host.add_child(p)
	var up := normal.normalized() if normal.length() > 0.01 else Vector3.UP
	var side := Vector3.RIGHT if absf(up.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var x := (side - up * side.dot(up)).normalized()     # (the burst's up along the normal)
	p.global_transform = Transform3D(Basis(x, up, x.cross(up)), at)
	p.emitting = true
	p.finished.connect(p.queue_free)
	return p
