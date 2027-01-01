extends Node3D
## Kanneer Anjali: the flex banners for Raghavan sir's death, as they go up across a Tamil town for a big man's
## passing (the user, 2027-01-01: "every road corner should say the death of him: banners at the main road joints, and
## on the way nearest his house every corner, for one day"). His photo, கண்ணீர் அஞ்சலி / KANNEER ANJALI, his name and
## years, the family of his firm at the foot. One picture, printed once (a photo of him drawn into it), on every banner.
## Where: at every junction of the main roads (trunk, primary, secondary), and at every corner of every road within
## NEAR of his house. One a junction: beside the road coming into it, a step back off the carriageway, turned to the
## traffic coming up to it; none where anything stands (a wall, a pole, a parked vehicle). When: the day of the
## funeral (the story's steps FROM..UNTIL); otherwise none. --banners: up regardless (testing), --bannershots:
## pictures of the nearest few, then quit.

const Surfaces := preload("res://scripts/surfaces.gd")
const Hud := preload("res://scripts/ui/hud_style.gd")
const Actor := preload("res://scripts/story/actor.gd")
const MAIN := ["trunk", "primary", "secondary"]
const HOUSE := Vector2(960.9, 1987.6)    # Race Course (slice.json places.raghavan_house)
const NEAR := 650.0
const FROM := 106                        # the morning of the funeral (the TV's bail news) ..
const UNTIL := 128                       # .. till the next morning's paper
const W := 3.2                           # the flex, metres
const H := 2.0
const APART := 30.0

var streamer
var car
var tex: Texture2D                       # the printed banner
var photo: Texture2D                     # his photo (the funeral's frame has it too)
var _seen := {}
var _pending: Array = []                 # [tile, junction point, dir into the road, tries]
var _placed := {}                        # 10 m key -> point
var _grid := {}
var _on := false
var _t := 0.0
var built: Array = []


func _ready() -> void:
	_print.call_deferred()


func active() -> bool:
	if "--banners" in OS.get_cmdline_user_args():
		return true
	var st = get_parent().get("story")
	if st == null or not st.has_method("playing") or not st.playing():
		return false
	return int(st.step) >= FROM and int(st.step) < UNTIL


func _process(dt: float) -> void:
	if streamer == null or tex == null:
		return
	_t += dt
	if _t < 0.5:
		_fit_some()
		return
	_t = 0.0
	var on := active()
	if on != _on:
		_on = on
		for b in built:
			if is_instance_valid(b):
				b.visible = on
	if not on:
		return
	var fresh: Array = []
	for k in streamer.loaded:
		var tile: Node3D = streamer.loaded[k]
		if _seen.get(k) != tile:
			_seen[k] = tile
			_grid_add(tile)
			fresh.append(tile)
	for tile in fresh:
		_plan(tile)
	for k in _seen.keys():
		if not streamer.loaded.has(k):
			_seen.erase(k)
	_fit_some()


func _fit_some() -> void:
	for n in 2:
		if _pending.is_empty():
			return
		var p: Array = _pending.pop_front()
		if is_instance_valid(p[0]) and not _fit(p):
			p[3] += 1
			if p[3] < 20:
				_pending.append(p)


## The junctions at this tile's road ends that get one.
func _plan(tile: Node3D) -> void:
	for r in tile.get_meta("roads", []):
		if r.get("fly", false) or r.has("edge"):
			continue
		var p: PackedFloat32Array = r["p"]
		var n := p.size() / 3
		if n < 2:
			continue
		var main: bool = str(r["c"]) in MAIN
		for end in [0, n - 1]:
			var e := Vector3(p[end * 3], p[end * 3 + 1], p[end * 3 + 2])
			var nb: int = 1 if end == 0 else n - 2
			var d := Vector3(p[nb * 3] - e.x, 0.0, p[nb * 3 + 2] - e.z)
			if d.length() < 0.5:
				continue
			d = d.normalized()
			if not main and Vector2(e.x, e.z).distance_to(HOUSE) > NEAR:
				continue
			if not _junction(e, d, r):
				continue
			var key := "%d,%d" % [roundi(e.x / 10.0), roundi(e.z / 10.0)]
			if _placed.has(key) or _near_one(e):
				continue
			_placed[key] = e
			_pending.append([tile, e, d, 0])


## Another road meeting this one's end (a crossing or a side road joining), not this road going on.
func _junction(e: Vector3, d: Vector3, mine: Dictionary) -> bool:
	var c := Vector2i(floori(e.x / 40.0), floori(e.z / 40.0))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for g in _grid.get(c + Vector2i(dx, dz), []):
				if g[0] == mine:
					continue
				if (g[1] as Vector2).distance_to(Vector2(e.x, e.z)) < 12.0 and absf((g[2] as Vector3).dot(d)) < 0.8:
					return true
	return false


func _grid_add(tile: Node3D) -> void:
	for r in tile.get_meta("roads", []):
		if r.get("fly", false):
			continue
		var p: PackedFloat32Array = r["p"]
		var n := p.size() / 3
		for i in n:
			var a := maxi(i - 1, 0)
			var b := mini(i + 1, n - 1)
			var dd := Vector3(p[b * 3] - p[a * 3], 0, p[b * 3 + 2] - p[a * 3 + 2])
			if dd.length() < 0.1:
				continue
			var c := Vector2i(floori(p[i * 3] / 40.0), floori(p[i * 3 + 2] / 40.0))
			if not _grid.has(c):
				_grid[c] = []
			_grid[c].append([r, Vector2(p[i * 3], p[i * 3 + 2]), dd.normalized()])


func _near_one(at: Vector3) -> bool:
	for q in _placed.values():
		if Vector2((q as Vector3).x - at.x, (q as Vector3).z - at.z).length() < APART:
			return true
	return false


func _road_at(space: PhysicsDirectSpaceState3D, w: Vector3):
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(w + Vector3.UP * 8.0, w - Vector3.UP * 8.0, 1))
	if hit.is_empty():
		return null
	var sn = Surfaces.shape_node(hit)
	var surf := str((sn as Node).get_meta("surface", "")) if sn is Node else ""
	return [surf in ["asphalt", "earth", "gravel"], hit["position"]]


## Set one up by the road coming into the junction e (d: along that road away from it): false to try again later.
func _fit(p: Array) -> bool:
	var tile: Node3D = p[0]
	var e: Vector3 = p[1]
	var d: Vector3 = p[2]
	var space := get_world_3d().direct_space_state
	for along in [10.0, 14.0, 7.0]:
		for s in [Vector3(d.z, 0.0, -d.x), Vector3(-d.z, 0.0, d.x)]:
			var base: Vector3 = e + d * along
			var edge := -1.0
			for k in 60:                                 # the carriageway's edge that side
				var rr = _road_at(space, base + s * (k * 0.25))
				if rr == null:
					return false                         # (not loaded yet)
				if not rr[0]:
					edge = k * 0.25
					break
			if edge < 0.0:
				continue
			var at: Vector3 = base + s * (edge + 1.4)
			var g = _road_at(space, at)
			if g == null:
				return false
			if g[0]:
				continue                                 # (another road there)
			at.y = (g[1] as Vector3).y
			var n: Vector3 = (-s * 0.55 + d * 0.85).normalized()   # turned to those coming up to the junction
			var xf := Transform3D(Basis.looking_at(-n, Vector3.UP), at)
			if not _clear(space, xf):
				continue
			_build(tile, xf)
			return true
	return true                                          # (nowhere free by this junction: none)


func _clear(space: PhysicsDirectSpaceState3D, xf: Transform3D) -> bool:
	var sh := BoxShape3D.new()
	sh.size = Vector3(W + 0.6, 2.8, 0.9)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sh
	q.transform = Transform3D(xf.basis, xf.origin + Vector3.UP * 1.9)
	if car:
		q.exclude = [(car as CollisionObject3D).get_rid()]
	for r in space.intersect_shape(q, 8):
		var sn = Surfaces.shape_node(r)
		if sn is Node and str((sn as Node).get_meta("surface", "")) != "":
			continue                                     # (the ground: a slope, a kerb)
		return false
	return true


func _build(tile: Node3D, xf: Transform3D) -> void:
	var b := Node3D.new()
	b.name = "KanneerAnjali"
	tile.add_child(b)
	b.global_transform = xf
	b.visible = _on
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.32, 0.33, 0.35)
	steel.metallic = 0.6
	steel.roughness = 0.5
	var body := StaticBody3D.new()
	b.add_child(body)
	for sx in [-1.0, 1.0]:
		var pole := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.045
		cm.bottom_radius = 0.045
		cm.height = 3.6
		pole.mesh = cm
		pole.material_override = steel
		pole.position = Vector3(sx * (W * 0.5 + 0.05), 1.8, 0.0)
		pole.visibility_range_end = 360.0
		b.add_child(pole)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(0.12, 3.6, 0.12)
		cs.shape = bs
		cs.position = pole.position
		body.add_child(cs)
	var face := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(W, H)
	face.mesh = qm
	var fm := StandardMaterial3D.new()
	fm.albedo_texture = tex
	fm.roughness = 0.75
	fm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	face.material_override = fm
	face.position = Vector3(0, 1.35 + H * 0.5, 0.02)
	face.visibility_range_end = 360.0
	b.add_child(face)
	var back := MeshInstance3D.new()                     # (a flex's back: plain, the frame behind it)
	var bm := BoxMesh.new()
	bm.size = Vector3(W + 0.08, H + 0.08, 0.04)
	back.mesh = bm
	back.material_override = steel
	back.position = Vector3(0, 1.35 + H * 0.5, -0.01)
	back.visibility_range_end = 360.0
	b.add_child(back)
	built.append(b)
	print("BANNER at %s" % str(xf.origin.round()))


# ---- the print ----
## His photo (head and shoulders, as on the papers), then the banner drawn round it; both kept as pictures.
func _print() -> void:
	var pv := SubViewport.new()
	pv.size = Vector2i(400, 480)
	pv.own_world_3d = true
	pv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(pv)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.78, 0.8, 0.82)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.72, 0.7)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	pv.add_child(we)
	var kl := DirectionalLight3D.new()
	kl.rotation_degrees = Vector3(-25, 30, 0)
	pv.add_child(kl)
	var fl := DirectionalLight3D.new()
	fl.rotation_degrees = Vector3(-10, -40, 0)
	fl.light_energy = 0.45
	pv.add_child(fl)
	var a := Actor.new()
	pv.add_child(a)
	a.setup("story_raghavan", "raghavan", Callable(), Color("#9a958c"))
	a.tint_cloth("top", Color(0.95, 0.95, 0.93))
	var cam := Camera3D.new()
	cam.fov = 17.0
	pv.add_child(cam)
	cam.look_at_from_position(Vector3(0.12, 1.58, 1.7), Vector3(0, 1.53, 0), Vector3.UP)
	cam.current = true
	for i in 6:
		await get_tree().process_frame
	photo = ImageTexture.create_from_image(pv.get_texture().get_image())
	pv.queue_free()
	var bv := SubViewport.new()
	bv.size = Vector2i(1280, 800)
	bv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(bv)
	var c := Control.new()
	c.size = Vector2(1280, 800)
	c.draw.connect(_draw_print.bind(c))
	bv.add_child(c)
	for i in 3:
		await get_tree().process_frame
	var img := bv.get_texture().get_image()
	img.generate_mipmaps()
	tex = ImageTexture.create_from_image(img)
	bv.queue_free()
	if "--bannerprint" in OS.get_cmdline_user_args():     # (testing: the print itself)
		img.save_jpg(ProjectSettings.globalize_path("user://kanneer_anjali.jpg"), 0.9)
		print("BANNER print saved")


func _draw_print(c: Control) -> void:
	var w := 1280.0
	var h := 800.0
	var gold := Color(0.98, 0.8, 0.25)
	c.draw_rect(Rect2(0, 0, w, h), Color(0.05, 0.05, 0.06))
	for i in 24:                                         # a dark red glow behind it, as the flex printers do
		var k := float(i) / 24.0
		c.draw_rect(Rect2(0, h * k, w, h / 24.0 + 1.0), Color(0.22, 0.02, 0.03).lerp(Color(0.05, 0.03, 0.03), k))
	c.draw_rect(Rect2(18, 18, w - 36, h - 36), gold, false, 6.0)
	c.draw_rect(Rect2(30, 30, w - 60, h - 60), Color(gold, 0.5), false, 2.0)
	var ta := Hud.font(800)
	var md := Hud.font(600)
	var rg := Hud.font(500)
	c.draw_string(ta, Vector2(0, 150), "கண்ணீர் அஞ்சலி", HORIZONTAL_ALIGNMENT_CENTER, w, 104, gold)
	c.draw_string(md, Vector2(0, 205), "KANNEER ANJALI", HORIZONTAL_ALIGNMENT_CENTER, w, 40, Color(1, 1, 1, 0.92))
	var pr := Rect2(90, 250, 340, 408)                   # his photo, a garland over its corners
	c.draw_rect(pr.grow(10), Color(0.96, 0.95, 0.92))
	if photo:
		c.draw_texture_rect(photo, pr, false)
	var gr := pr.grow(16)                                # a garland round the frame: down both sides, meeting below
	var pts: Array[Vector2] = []
	for k in 14:
		pts.append(Vector2(gr.position.x, gr.position.y + gr.size.y * 0.92 * k / 13.0))
	for k in 9:
		var u := float(k + 1) / 10.0
		pts.append(Vector2(lerpf(gr.position.x, gr.end.x, u), gr.end.y - 10.0 + sin(u * PI) * 26.0))
	for k in 14:
		pts.append(Vector2(gr.end.x, gr.position.y + gr.size.y * 0.92 * (13 - k) / 13.0))
	for k in pts.size():
		c.draw_circle(pts[k], 12.0, Color(0.98, 0.55, 0.1) if k % 2 == 0 else Color(0.98, 0.97, 0.92))
	var x := 480.0
	c.draw_string(ta, Vector2(x, 350), "ஆர். ராகவன்", HORIZONTAL_ALIGNMENT_LEFT, w - x - 60, 84, Color(1, 1, 1))
	c.draw_string(md, Vector2(x, 420), "R. RAGHAVAN", HORIZONTAL_ALIGNMENT_LEFT, w - x - 60, 52, Color(1, 1, 1, 0.95))
	c.draw_string(md, Vector2(x, 500), "1964  –  2026", HORIZONTAL_ALIGNMENT_LEFT, w - x - 60, 56, gold)
	c.draw_string(rg, Vector2(x, 560), "நிறுவனர், ராகவன் டெவலப்பர்ஸ்", HORIZONTAL_ALIGNMENT_LEFT, w - x - 60, 30, Color(1, 1, 1, 0.85))
	c.draw_string(rg, Vector2(x, 600), "Founder, Raghavan Developers", HORIZONTAL_ALIGNMENT_LEFT, w - x - 60, 28, Color(1, 1, 1, 0.75))
	c.draw_rect(Rect2(30, h - 118, w - 60, 88), Color(0.55, 0.04, 0.06))
	c.draw_string(md, Vector2(0, h - 80), "ஆழ்ந்த இரங்கலுடன்  ·  ராகவன் டெவலப்பர்ஸ் குடும்பம்", HORIZONTAL_ALIGNMENT_CENTER, w, 32, Color(1, 1, 1))
	c.draw_string(rg, Vector2(0, h - 44), "With deepest sorrow  ·  the Raghavan Developers family", HORIZONTAL_ALIGNMENT_CENTER, w, 26, Color(1, 1, 1, 0.85))
