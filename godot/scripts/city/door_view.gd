extends Node3D
## What's outside the door (the user, 2027-01-01: "allow player the game world, don't hide like this from door, every
## building in game"; "show exact correct world outside"). The rooms hang under the street, the city over them asleep
## (drawn, it took half of every frame), so through a doorway there was only a white glare. Now the street itself,
## live: a second camera stands at the building's real front door in the city and moves exactly as his camera does,
## as if the room were really there behind the door; what it sees is drawn in the doorway. Only while the doorway
## is open and on screen: then the city is shown to that camera alone (his own camera's far end is pulled in to the
## room, the city 200 m over it left out of his picture), lit by a sun of its own that lights the street and not the
## room (the room and the people in it on a layer of their own, ROOM_LAYER). The street's traffic and passers-by stay
## still while he's in, and out of it.
##   attach(city, room, door, out, street, street_out): door = the doorway's floor (world), out = the way out of it;
##   street = the building's front door in the city (its floor), street_out = the way out of it there.

const ROOM_LAYER := 1 << 19     # (render layer 20: the room, him and the people in it, unlit by the street's sun)
const NEAR := 16.0              # the doorway this near, and on screen: the street drawn through it
const SCALE := 0.45             # the street's picture, of the screen's size

var city
var street_xf := Transform3D()  # the street door (-Z: out of it), at the ground
var panels: Array = []          # the room's old daylight glare in the doorway: cut away
var _vp: SubViewport
var _cam: Camera3D
var _sun: DirectionalLight3D
var _env: Environment
var _quad: MeshInstance3D
var active := false
var _far := -1.0
var _main_cam: Camera3D
var _tag_t := 0.0
var _light_t := 0.0
var _tagged := {}               # node -> its layers before (him, the story's people)


static func attach(city_, room: Node3D, door: Vector3, out: Vector3, street: Vector3, street_out: Vector3) -> Node3D:
	var me = load("res://scripts/city/door_view.gd").new()
	me.name = "DoorView"
	me.city = city_
	room.add_child(me)
	var o := Vector3(out.x, 0.0, out.z).normalized()
	me.global_transform = Transform3D(Basis.looking_at(o, Vector3.UP), door)   # (-Z: out of the door)
	var so := Vector3(street_out.x, 0.0, street_out.z).normalized()
	var g: float = city_.streamer.height_at(street.x, street.z) if city_.get("streamer") else NAN
	me.street_xf = Transform3D(Basis.looking_at(so, Vector3.UP), Vector3(street.x, street.y if is_nan(g) else g, street.z))
	me.panels = _glare(room, door)
	me._cut_glare()
	me._build()
	me._door(room)
	return me


## The room's "daylight" panel in its doorway (tools/story_rooms.py, city_rooms.py): a glowing box just outside. It's
## one surface of the room's one mesh, shared with the windows' daylight, so it's not hidden: a hole is cut in it at
## the door (HOLE), the windows still bright. [mesh, surface] pairs with a vertex by the door.
static func _glare(room: Node3D, door: Vector3) -> Array:
	var out := []
	for mi in room.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null or not m.mesh is ArrayMesh:
			continue
		for si in m.mesh.get_surface_count():
			var mat := m.mesh.surface_get_material(si)
			if mat == null or not mat.resource_name.to_lower().begins_with("daylight"):
				continue
			var vs: PackedVector3Array = m.mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]
			var xf := m.global_transform
			for v in vs:
				var w := xf * v
				if Vector2(w.x - door.x, w.z - door.z).length() < 1.8 and absf(w.y - door.y) < 3.0:
					out.append([m, si])
					break
	return out


const HOLE := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform vec3 hole = vec3(0.0);
uniform float r = 1.4;
uniform float top = 2.8;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	if (length(wp.xz - hole.xz) < r && wp.y < hole.y + top) { discard; }
	ALBEDO = vec3(1.0, 0.98, 0.92) * 1.7;
}
"""


func _cut_glare() -> void:
	for p in panels:                                     # (the glare cut away at the door: the street there instead)
		var m := p[0] as MeshInstance3D
		if is_instance_valid(m) and m.get_surface_override_material(int(p[1])) == null:
			var sm := ShaderMaterial.new()
			var sh := Shader.new()
			sh.code = HOLE
			sm.shader = sh
			sm.set_shader_parameter("hole", global_position - global_basis.z * 0.6 - Vector3(0, 0.3, 0))
			m.set_surface_override_material(int(p[1]), sm)


const SHOW := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D street : filter_linear;
void fragment() {
	ALBEDO = texture(street, SCREEN_UV).rgb;
}
"""


func _build() -> void:
	_vp = SubViewport.new()
	_vp.name = "Street"
	_vp.size = Vector2i(640, 360)
	_vp.use_hdr_2d = true                                # (its light as it is: his camera's tone mapping does it once)
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_vp.positional_shadow_atlas_size = 0                 # (the street lamps' shadows: not through a doorway)
	_vp.mesh_lod_threshold = 4.0                         # (far things simpler: it's a small picture)
	_cam = Camera3D.new()
	_cam.cull_mask = 0xFFFFF & ~ROOM_LAYER
	_vp.add_child(_cam)
	add_child(_vp)
	_env = Environment.new()
	_cam.environment = _env
	_sun = DirectionalLight3D.new()
	_sun.name = "StreetSun"
	_sun.light_cull_mask = 0xFFFFF & ~ROOM_LAYER
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 60.0
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.visible = false
	add_child(_sun)
	_quad = MeshInstance3D.new()
	_quad.name = "Doorway"
	var qm := QuadMesh.new()
	qm.size = Vector2(2.6, 3.2)
	_quad.mesh = qm
	var sm := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SHOW
	sm.shader = sh
	sm.set_shader_parameter("street", _vp.get_texture())
	_quad.material_override = sm
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_quad.layers = ROOM_LAYER
	_quad.position = Vector3(0.0, 1.6, -0.7)
	_quad.rotation.y = PI                                # (facing into the room)
	_quad.visible = false
	add_child(_quad)


## The street's light now, as outdoors (city_test _daylight with street_look): its sun and sky, copied.
func _light() -> void:
	if city == null or not city.has_method("_daylight"):
		return
	city.street_look = true
	city._daylight()
	var s: DirectionalLight3D = city.sun
	_sun.global_transform = s.global_transform
	_sun.light_energy = s.light_energy
	_sun.light_color = s.light_color
	var e: Environment = city.env
	var keep := _env
	_env = e.duplicate()
	_env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_env.tonemap_exposure = 1.0
	_env.glow_enabled = false
	_env.ssil_enabled = false
	_env.ssao_enabled = false
	_env.ssr_enabled = false
	_env.sdfgi_enabled = false
	_env.volumetric_fog_enabled = false                  # (a picture the size of a doorway: no need)
	_cam.environment = _env
	city.street_look = false
	city._daylight()


## Him, the room and the people in it on ROOM_LAYER: the street's sun doesn't light them.
func _tag() -> void:
	var room := get_parent()
	for n in room.find_children("*", "VisualInstance3D", true, false):
		if not n is Light3D and n != _quad:
			(n as VisualInstance3D).layers = ROOM_LAYER
	var who: Array = []
	if city.get("walker") and is_instance_valid(city.walker):
		who.append(city.walker)
	var st = city.get("story")
	if st and st.get("cast") is Dictionary:
		who.append_array((st.cast as Dictionary).values())
	for w in who:
		if not is_instance_valid(w):
			continue
		for n in (w as Node).find_children("*", "VisualInstance3D", true, false):
			if n is Light3D:
				continue
			if not _tagged.has(n):
				_tagged[n] = (n as VisualInstance3D).layers
			(n as VisualInstance3D).layers = ROOM_LAYER


func _exit_tree() -> void:
	for n in _tagged:                                    # (out: him and the people back as they were)
		if is_instance_valid(n):
			(n as VisualInstance3D).layers = _tagged[n]
	_tagged.clear()
	_set_active(false)


func _set_active(on: bool) -> void:
	if on == active:
		return
	active = on
	var s = city.get("streamer") if city else null
	if on:
		_main_cam = get_viewport().get_camera_3d()
		if _main_cam:
			_far = _main_cam.far
			_main_cam.far = minf(_far, 90.0)             # (the city over the room: not in his picture)
		_light()
		_tag()
		if s is Node3D:
			s.visible = true
		_sun.visible = true
		_quad.visible = true
		_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	else:
		if is_instance_valid(_main_cam) and _far > 0.0:
			_main_cam.far = _far
		_far = -1.0
		if _sun:
			_sun.visible = false
		if _quad:
			_quad.visible = false
		if _vp:
			_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		if s is Node3D and city.get("_city_off") == true and city.get("indoors") == true:
			s.visible = false


func _process(dt: float) -> void:
	if city == null:
		return
	var cam := get_viewport().get_camera_3d()
	var want := false
	if cam and (leaf_pivot == null or is_open or absf(_angle) > 0.05):
		var c := global_position - global_basis.z * wall_z + Vector3.UP * 1.1
		if cam.global_position.distance_to(c) < NEAR:
			for corner in [Vector3(-0.6, -1.0, 0), Vector3(0.6, -1.0, 0), Vector3(-0.6, 1.1, 0), Vector3(0.6, 1.1, 0), Vector3.ZERO]:
				if cam.is_position_in_frustum(c + global_basis * (corner * Vector3(opening / 1.2, 1.0, 1.0))):
					want = true
					break
	if cam != _main_cam and active:                      # (a cut to another camera: start again with it)
		_set_active(false)
	_set_active(want)
	if not active:
		return
	_tag_t -= dt
	if _tag_t <= 0.0:                                    # (new people in the room, a new cast: on the layer too)
		_tag_t = 1.0
		_tag()
	_light_t -= dt
	if _light_t <= 0.0:                                  # (the sun moves on)
		_light_t = 20.0
		_light()
	var vs := get_viewport().get_visible_rect().size
	var want_size := Vector2i(maxi(64, int(vs.x * SCALE)), maxi(36, int(vs.y * SCALE)))
	if _vp.size != want_size:
		_vp.size = want_size
	# the same camera, standing at the street door as his stands at this one
	var ref := Transform3D(global_basis, global_position - global_basis.z * wall_z)   # (the wall's face: the facade)
	var xf: Transform3D = street_xf * ref.affine_inverse() * cam.get_global_transform_interpolated()
	_cam.global_transform = xf
	_cam.fov = cam.fov
	_cam.keep_aspect = cam.keep_aspect
	_cam.far = 250.0
	var fwd := -xf.basis.z
	var to_door: float = (street_xf.origin - xf.origin).dot(fwd)
	_cam.near = clampf(to_door * 0.85, 0.05, 25.0)        # (nothing of the building's own inside between him and the door)
	_quad.position = Vector3(0.0, 1.2, -(wall_z + 2.2))   # (a little way out: someone on the doorstep is in front of it)
	_quad.scale = Vector3(9.0 / 2.6, 6.0 / 3.2, 1.0)


# ---- the door itself ----
## A wooden door in the doorway (the user, 2027-01-01: "don't show white flash in door, allow me to open and close and
## walk through door"): hinged at the jamb, E by it swings it open into the room, flat against the wall, or shut.
## Found from the room's own walls: the lintel straight out from the door mark, the jambs either side of it. A room
## built with its door standing open against the wall (story_rooms.py door_leaf) has that one cut away (HIDE), this
## one in its place.
const WOOD := "res://assets/models/textures/dark_timber_deck_base.jpg"
const SWING_SECS := 0.7
var opening := 1.0              # the doorway's width
var is_open := true
var leaf_pivot: Node3D
var _leaf_body: AnimatableBody3D
var _angle := 0.0               # the leaf's turn now (0: shut in the doorway)
var _open_angle := PI * 0.97
var _tw: Tween
var wall_z := 0.0               # the wall's inside face, along out (this node's -Z), from the door mark


func _ray(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b)
	q.collide_with_areas = false
	return space.intersect_ray(q)


func _door(room: Node3D) -> void:
	await get_tree().physics_frame                       # (the room's walls in the physics world first)
	await get_tree().physics_frame
	if not is_inside_tree():
		return
	var space := get_world_3d().direct_space_state
	var out := -global_basis.z
	var side := global_basis.x
	var o := global_position
	var lint := _ray(space, o + Vector3.UP * 2.55 - out * 0.6, o + Vector3.UP * 2.55 + out * 2.0)
	if lint.is_empty():
		return
	wall_z = (Vector3(lint["position"]) - o).dot(out)
	var top := _ray(space, o + out * (wall_z + 0.06) + Vector3.UP * 1.0, o + out * (wall_z + 0.06) + Vector3.UP * 3.0)
	var h := (Vector3(top["position"]).y - o.y) if not top.is_empty() else 2.15
	var mid := o + out * (wall_z + 0.06) + Vector3.UP * 1.0
	var l := _ray(space, mid, mid - side * 1.6)
	var r := _ray(space, mid, mid + side * 1.6)
	var dl := (mid - Vector3(l["position"])).length() if not l.is_empty() else 0.5
	var dr := (Vector3(r["position"]) - mid).length() if not r.is_empty() else 0.5
	opening = clampf(dl + dr, 0.6, 2.0)
	var centre := mid + side * (dr - dl) / 2.0
	# the hinge: on the side a built-in open leaf stands (cut away), else the right jamb (seen from inside)
	var baked := _baked_leaf(room, centre, out, side)
	var hs: float = baked if baked != 0.0 else 1.0
	var hinge := centre + side * hs * opening / 2.0 - out * 0.06
	hinge.y = o.y
	leaf_pivot = Node3D.new()
	leaf_pivot.name = "DoorLeaf"
	add_child(leaf_pivot)
	leaf_pivot.global_transform = Transform3D(global_basis, hinge)
	var w := opening - 0.03
	var hh := minf(h, 2.7) - 0.03
	var wood := StandardMaterial3D.new()
	if ResourceLoader.exists(WOOD):
		wood.albedo_texture = load(WOOD)
	wood.albedo_color = Color(0.82, 0.7, 0.6)
	wood.roughness = 0.55
	var panel := StandardMaterial3D.new()
	panel.albedo_color = Color(0.3, 0.17, 0.08)
	panel.roughness = 0.45
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.8, 0.6, 0.25)
	brass.metallic = 1.0
	brass.roughness = 0.3
	var along := -hs                                     # (from the hinge across the doorway, in the pivot's own x)
	_box(leaf_pivot, Vector3(along * w / 2.0, hh / 2.0, -0.025), Vector3(w, hh, 0.045), wood)
	for zz in [0.55, 1.5]:
		for f in [-1.0, 1.0]:
			_box(leaf_pivot, Vector3(along * w / 2.0, zz * hh / 2.08, -0.025 + f * 0.026), Vector3(w - 0.2, 0.75 * hh / 2.08, 0.01), panel)
	for f in [-1.0, 1.0]:                                # the handle both sides, and the tower bolt inside
		_box(leaf_pivot, Vector3(along * (w - 0.09), 1.0, -0.025 + f * 0.04), Vector3(0.03, 0.14, 0.03), brass)
	_box(leaf_pivot, Vector3(along * (w - 0.09), 1.9, -0.025 + 0.035), Vector3(0.1, 0.02, 0.02), brass)
	_leaf_body = AnimatableBody3D.new()                  # (shut, it's solid: he and the camera stop at it)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(w, hh, 0.05)
	cs.shape = bs
	cs.position = Vector3(along * w / 2.0, hh / 2.0, -0.025)
	_leaf_body.add_child(cs)
	leaf_pivot.add_child(_leaf_body)
	# which way is into the room: the turn that puts the leaf's middle on the room side
	var test := Basis(Vector3.UP, PI / 2.0) * Vector3(along * w / 2.0, 0.0, 0.0)
	_open_angle = PI * 0.97 * (1.0 if test.z > 0.0 else -1.0)   # (the pivot's +Z is into the room)
	_set_angle(_open_angle if is_open else 0.0)


func _box(parent: Node3D, at: Vector3, size: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = at
	parent.add_child(mi)


func _set_angle(a: float) -> void:
	_angle = a
	if leaf_pivot:
		leaf_pivot.rotation = Vector3(0.0, a, 0.0)


## E by the door: open it or shut it (its hinge creaks, the latch clicks).
func toggle(open_it := not is_open) -> void:
	if leaf_pivot == null or open_it == is_open:
		return
	is_open = open_it
	if _tw:
		_tw.kill()
	_tw = create_tween()
	_tw.tween_method(_set_angle, _angle, _open_angle if is_open else 0.0, SWING_SECS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	load("res://scripts/audio/sfx.gd").play(self, "gate_latch", global_position, -6.0 if is_open else -3.0)   # (its latch)


## Shut, at once (someone's knocking at it).
func shut_now() -> void:
	is_open = false
	if _tw:
		_tw.kill()
	_set_angle(0.0)


## He's by the door, inside: E does it (the prompt's words).
func near(p: Vector3) -> bool:
	if leaf_pivot == null:
		return false
	var d := p - global_position
	var along := d.dot(-global_basis.z)
	return Vector2(d.x, d.z).length() < 1.5 and along < wall_z + 0.2 and along > wall_z - 1.5 and absf(d.dot(global_basis.x)) < opening / 2.0 + 0.6


func prompt(lang := "en") -> String:
	if lang == "ta":
		return "E: கதவ மூடுங்க" if is_open else "E: கதவ திறங்க"
	return "E: close the door" if is_open else "E: open the door"


## He's walked out through the open doorway (past the wall's inside face).
func walked_out(p: Vector3) -> bool:
	if leaf_pivot == null or not is_open or _angle == 0.0:
		return false
	var d := p - global_position
	return d.dot(-global_basis.z) > wall_z - 0.3 and absf(d.dot(global_basis.x)) < opening / 2.0


## A door built standing open against the wall (door_teak, door_panel and its brass, within a leaf's width of the
## doorway, on the wall's inside face): cut away. Returns which side it was on (+1 / -1 along side), 0 with none.
func _baked_leaf(room: Node3D, centre: Vector3, out: Vector3, side: Vector3) -> float:
	var found := 0.0
	for mi in room.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null or not m.mesh is ArrayMesh:
			continue
		for si in m.mesh.get_surface_count():
			var mat := m.mesh.surface_get_material(si)
			if mat == null:
				continue
			var nm := mat.resource_name.to_lower()
			if not (nm.begins_with("door_teak") or nm.begins_with("door_panel") or nm.begins_with("brass")):
				continue
			var vs: PackedVector3Array = m.mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]
			var xf := m.global_transform
			var hit := 0.0
			for v in vs:
				var wv := xf * v
				var dz := (wv - centre).dot(out)
				var dx := (wv - centre).dot(side)
				if dz > -0.2 and dz < 0.05 and absf(dx) > opening / 2.0 - 0.05 and absf(dx) < opening / 2.0 + 1.3 and wv.y - global_position.y < 2.2:
					hit = signf(dx)
					break
			if hit == 0.0:
				continue
			if nm.begins_with("door_teak") or nm.begins_with("door_panel"):
				found = hit
			var cut := _cut_material(mat as BaseMaterial3D)
			if cut:
				var box_c := centre + side * hit * (opening / 2.0 + 0.62) - out * 0.08
				box_c.y = global_position.y + 1.1
				cut.set_shader_parameter("box_c", box_c)
				cut.set_shader_parameter("box_x", side)
				cut.set_shader_parameter("box_z", out)
				cut.set_shader_parameter("box_h", Vector3(0.66, 1.12, 0.13))
				m.set_surface_override_material(si, cut)
	return found


const HIDE := """
shader_type spatial;
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform bool has_tex = false;
uniform vec4 col : source_color = vec4(1.0);
uniform vec3 uv_scale = vec3(1.0);
uniform vec3 uv_offset = vec3(0.0);
uniform float rough = 0.5;
uniform float metal = 0.0;
uniform vec3 box_c; uniform vec3 box_x; uniform vec3 box_z; uniform vec3 box_h;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec3 d = wp - box_c;
	if (abs(dot(d, box_x)) < box_h.x && abs(d.y) < box_h.y && abs(dot(d, box_z)) < box_h.z) { discard; }
	vec4 c = col;
	if (has_tex) { c *= texture(tex, UV * uv_scale.xy + uv_offset.xy); }
	ALBEDO = c.rgb;
	ROUGHNESS = rough;
	METALLIC = metal;
}
"""


static func _cut_material(m: BaseMaterial3D) -> ShaderMaterial:
	if m == null:
		return null
	var sh := Shader.new()
	sh.code = HIDE
	var sm := ShaderMaterial.new()
	sm.shader = sh
	sm.set_shader_parameter("col", m.albedo_color)
	sm.set_shader_parameter("has_tex", m.albedo_texture != null)
	if m.albedo_texture:
		sm.set_shader_parameter("tex", m.albedo_texture)
	sm.set_shader_parameter("uv_scale", m.uv1_scale)
	sm.set_shader_parameter("uv_offset", m.uv1_offset)
	sm.set_shader_parameter("rough", m.roughness)
	sm.set_shader_parameter("metal", m.metallic)
	return sm
