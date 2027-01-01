extends Node3D
## Sir's funeral at his house in Race Course (the user, 2027-01-01: "place his body in the ice box in the car parking
## slot, minimum 20–30 people"): in the car's place under the porch, the steel freezer box on its stand with him in
## it under the glass, in white, a garland over it; at his head his photo, framed and garlanded (road_banners.gd's
## print), and a brass lamp lit; plastic chairs on the lawn; two dozen people in white, the women sitting by him,
## the men standing about the yard and at the gate. Up while the story is at the funeral (FROM..UNTIL) and he's
## near; gone after. --funeralshot: up regardless, pictures of it, quit (testing).

const Actor := preload("res://scripts/story/actor.gd")
const SLOT := Vector3(947.75, 0.0, 1980.4)      # slice.json raghavan_house.park_car: the porch's car place
const GATE := Vector2(957.6, 1990.5)          # the gate (the story's "meet" there)
const FWD := Vector3(1, 0, 0)                   # from the house out to the gate
const FROM := 107                               # "they bring sir home this afternoon" ..
const UNTIL := 128                              # .. the next morning's paper, or he's been and gone
const SEEN := 113                               # (past the scene at the porch: once he rides away, it's over for him)
var _gone := false
const MEN := ["crowd_m1", "crowd_m2", "crowd_m3", "crowd_m4", "crowd_m5", "crowd_m6"]
const WOMEN := ["crowd_w1", "crowd_w2", "crowd_w3", "crowd_w4", "crowd_w5", "crowd_w6"]

var city
var _root: Node3D
var _t := 0.0


func _ready() -> void:
	if "--funeralshot" in OS.get_cmdline_user_args():
		_shots.call_deferred()


## (testing) the car put by the house so the city streams in there; pictures once it's up; quit.
func _shots() -> void:
	await get_tree().create_timer(3.0).timeout
	var car: Node3D = city.car
	car.freeze = true
	car.global_position = Vector3(962.0, 600.0, 1994.0)
	var t := 0.0
	while _root == null and t < 40.0:
		await get_tree().create_timer(0.5).timeout
		t += 0.5
	await get_tree().create_timer(6.0).timeout
	var cam := Camera3D.new()
	add_child(cam)
	cam.fov = 60.0
	cam.current = true
	var o := _root.global_position
	var views := [[o + Vector3(10.5, 1.7, 9.0), o + Vector3(2.0, 0.8, 1.0), "gate"],
		[o + Vector3(4.5, 2.3, 2.5), o + Vector3(0, 0.9, 0), "close"],
		[o + Vector3(3.0, 30.0, 2.0), o + Vector3(3.0, 0, 1.9), "top"],
		[o + Vector3(1.6, 1.5, -0.2), o + Vector3(-1.4, 0.95, 0), "photo"]]
	for v in views:
		cam.look_at_from_position(v[0], v[1], Vector3.UP)
		await get_tree().create_timer(1.0).timeout
		var dir := ProjectSettings.globalize_path("user://")
		get_viewport().get_texture().get_image().save_jpg("%s/funeral_%s.jpg" % [dir, v[2]], 0.85)
		print("FUNERALSHOT %s" % v[2])
	get_tree().quit()


func active() -> bool:
	if "--funeralshot" in OS.get_cmdline_user_args():
		return true
	var st = city.get("story")
	if st == null or not st.has_method("playing") or not st.playing():
		return false
	return int(st.step) >= FROM and int(st.step) < UNTIL and not _gone


func _process(dt: float) -> void:
	_t += dt
	if _t < 1.0:
		return
	_t = 0.0
	if _root != null:
		_liven(1.0)
	var me: Node3D = city.walker if city.walker else city.car
	var near: bool = "--funeralshot" in OS.get_cmdline_user_args() or (me != null and Vector2(me.global_position.x - SLOT.x, me.global_position.z - SLOT.z).length() < 350.0)
	var st = city.get("story")                      # (he was there for the scene and has ridden away: it's over)
	if _root != null and not near and st != null and int(st.step) >= SEEN:
		_gone = true
	var want: bool = active() and near and not city.indoors
	if want and _root == null:
		var g: float = city.streamer.height_at(GATE.x, GATE.y)   # (the ground at the gate: at the slot itself,
		#  the height found is the porch's roof over it)
		if is_nan(g):
			return                                       # (not loaded yet)
		_build(g)
	elif not want and _root != null:
		_root.queue_free()
		_root = null
		_living.clear()


func _floor(x: float, z: float, g: float) -> float:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, g + 0.9, z), Vector3(x, g - 2.0, z), 1)
	var hit := space.intersect_ray(q)
	return float(hit["position"].y) if not hit.is_empty() else g


func _mat(c: Color, metal := 0.0, rough := 0.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	return m


func _box(parent: Node3D, size: Vector3, at: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = m
	mi.position = at
	parent.add_child(mi)
	return mi


func _build(g: float) -> void:
	_root = Node3D.new()
	_root.name = "Funeral"
	add_child(_root)
	var y := _floor(SLOT.x, SLOT.z, g)
	var side := FWD.cross(Vector3.UP)                  # (local +X out to the gate, +Z toward the lawn)
	_root.global_transform = Transform3D(Basis(FWD, Vector3.UP, side), Vector3(SLOT.x, y, SLOT.z))
	var steel := _mat(Color(0.78, 0.8, 0.82), 0.85, 0.28)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.85, 0.92, 0.95, 0.18)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.05
	glass.metallic = 0.2
	var box := Node3D.new()                            # the freezer box, along the slot, his head to the house
	box.name = "FreezerBox"
	_root.add_child(box)
	for sx in [-0.95, 0.95]:
		for sz in [-0.28, 0.28]:
			_box(box, Vector3(0.05, 0.42, 0.05), Vector3(sx, 0.21, sz), steel)
	_box(box, Vector3(2.15, 0.34, 0.72), Vector3(0, 0.59, 0), steel)
	_box(box, Vector3(2.17, 0.03, 0.74), Vector3(0, 0.77, 0), _mat(Color(0.2, 0.2, 0.22), 0.5, 0.4))
	_box(box, Vector3(2.1, 0.3, 0.68), Vector3(0, 0.93, 0), glass)
	_box(box, Vector3(0.3, 0.12, 0.2), Vector3(0.8, 0.5, 0.37), _mat(Color(0.15, 0.15, 0.16)))   # (the cooler's panel)
	var him := Actor.new()                             # him, lying in white under the glass
	box.add_child(him)
	him.setup("story_raghavan", "raghavan_body", Callable(), Color("#9a958c"))
	if him.model:
		him.tint_cloth("top", Color(0.96, 0.96, 0.94))
		him.tint_cloth("pants", Color(0.93, 0.93, 0.9))
		him.play("Idle")
		for ap in him.model.find_children("*", "AnimationPlayer", true, false):
			(ap as AnimationPlayer).speed_scale = 0.0
	him.set_process(false)
	him.transform = Transform3D(Basis(Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector3(0, 1, 0)), Vector3(0.82, 0.78, 0.0))
	var orange := _mat(Color(0.98, 0.5, 0.08), 0.0, 0.8)
	var white := _mat(Color(0.98, 0.97, 0.9), 0.0, 0.8)
	var red := _mat(Color(0.75, 0.05, 0.1), 0.0, 0.8)
	var bead := SphereMesh.new()
	bead.radius = 0.045
	bead.height = 0.09
	for k in 40:                                       # a garland along the glass, an oval over him
		var a := TAU * k / 40.0
		var mi := MeshInstance3D.new()
		mi.mesh = bead
		mi.material_override = orange if k % 3 != 2 else white
		mi.position = Vector3(cos(a) * 0.85, 1.1, sin(a) * 0.26)
		box.add_child(mi)
	for k in 14:                                       # rose petals scattered on the glass
		var mi := MeshInstance3D.new()
		mi.mesh = bead
		mi.material_override = red
		mi.scale = Vector3(0.6, 0.3, 0.6)
		mi.position = Vector3(randf_range(-0.9, 0.9), 1.09, randf_range(-0.28, 0.28))
		box.add_child(mi)
	# his photo at his head, on a stool, facing out to the people; the lamp beside it
	var ph := Node3D.new()
	ph.position = Vector3(-1.45, 0, 0)
	_root.add_child(ph)
	_box(ph, Vector3(0.45, 0.6, 0.45), Vector3(0, 0.3, 0), _mat(Color(0.35, 0.22, 0.12)))
	_box(ph, Vector3(0.06, 0.62, 0.52), Vector3(0, 0.95, 0), _mat(Color(0.45, 0.3, 0.1), 0.4, 0.4))
	var pic := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.44, 0.53)
	pic.mesh = qm
	var pm := StandardMaterial3D.new()
	var bn = city.get("banners")
	pm.albedo_texture = bn.photo if bn and bn.photo else null
	pm.roughness = 0.4
	pic.material_override = pm
	pic.rotation.y = PI / 2.0                          # (facing +X: out)
	pic.position = Vector3(0.035, 0.95, 0)
	ph.add_child(pic)
	for k in 22:                                       # its garland: down both sides, meeting under it
		var u := float(k) / 21.0
		var mi := MeshInstance3D.new()
		mi.mesh = bead
		mi.material_override = orange if k % 2 == 0 else white
		var zz := lerpf(-0.3, 0.3, u)
		mi.position = Vector3(0.07, 1.27 - sin(u * PI) * 0.62, zz)
		ph.add_child(mi)
	var lamp := Node3D.new()                           # a brass kuthuvilakku, lit
	lamp.position = Vector3(-1.1, 0, 0.62)
	_root.add_child(lamp)
	var brass := _mat(Color(0.8, 0.6, 0.22), 0.9, 0.3)
	_box(lamp, Vector3(0.22, 0.05, 0.22), Vector3(0, 0.025, 0), brass)
	var stem := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.02
	cm.bottom_radius = 0.03
	cm.height = 0.7
	stem.mesh = cm
	stem.material_override = brass
	stem.position = Vector3(0, 0.4, 0)
	lamp.add_child(stem)
	_box(lamp, Vector3(0.2, 0.04, 0.2), Vector3(0, 0.76, 0), brass)
	var flame := OmniLight3D.new()
	flame.light_color = Color(1.0, 0.7, 0.35)
	flame.light_energy = 0.8
	flame.omni_range = 2.5
	flame.position = Vector3(0, 0.84, 0)
	lamp.add_child(flame)
	var fm := MeshInstance3D.new()
	var fs := SphereMesh.new()
	fs.radius = 0.02
	fs.height = 0.06
	fm.mesh = fs
	var fmat := StandardMaterial3D.new()
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.albedo_color = Color(1.0, 0.75, 0.3)
	fm.material_override = fmat
	fm.position = Vector3(0, 0.82, 0)
	lamp.add_child(fm)
	_people(g)
	print("FUNERAL up at %s" % str(_root.global_position.round()))


## The people: the women sitting by him on mats, either side of the box; chairs on the lawn with men on them; men
## standing in twos and threes in the yard and by the gate, all in white, facing him.
## Alive, not statues (the user, 2027-01-01: "why they stand still, make them talk or something"): the men standing
## turn to the one beside them and talk, nod, fold their hands, shake their heads; now and then one looks to him in
## the box. On the chairs and the mats, a word to the next one now and then. Every few seconds each, by turns.
var _living: Array = []
const STAND_DO := ["Talk", "Talk", "Talk", "Nod", "HandsFront", "HandsBehind", "Shake", "Idle", "Comfort"]


func _liven(dt: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for L in _living:
		var a = L["a"]
		if not is_instance_valid(a):
			continue
		L["t"] -= dt
		if L["t"] > 0.0:
			continue
		L["t"] = rng.randf_range(4.0, 10.0)
		if L["pose"] == "Idle":
			var near: Node3D = null                  # the nearest one standing: turned to them, a word
			var best := 2.6
			for M in _living:
				if M != L and M["pose"] == "Idle" and is_instance_valid(M["a"]):
					var dd: float = (M["a"] as Node3D).position.distance_to(a.position)
					if dd < best:
						best = dd
						near = M["a"]
			if near != null and rng.randf() < 0.8:
				a.face(near.global_position)
			else:
				a.face(_root.global_position)        # (to him)
			a.play(STAND_DO[rng.randi() % STAND_DO.size()])
		else:
			a.play("SitTalk" if rng.randf() < 0.35 else "Sit")


func _people(g: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 61
	var mat := _mat(Color(0.55, 0.35, 0.2), 0.0, 0.9)
	var spots: Array = []                              # [local x, local z, sex, pose]
	for k in 4:                                        # women sitting by him, both sides
		spots.append([-0.6 + k * 0.55, -0.95, "w", "Sit"])
		spots.append([-0.6 + k * 0.55, 0.95, "w", "Sit"])
	for row in 2:                                      # on chairs on the lawn side
		for k in 4:
			spots.append([1.8 + row * 0.9, 2.0 + k * 0.7, "m" if (row + k) % 3 != 0 else "w", "Chair"])
	var stand := [[3.6, 0.6], [4.1, 1.2], [3.9, -0.1], [5.6, 0.2], [6.1, 0.8], [6.0, -0.6], [7.6, 1.0], [7.9, 0.3],
		[2.6, 1.6], [3.2, 2.1], [8.6, -1.2], [8.9, -2.0]]
	for p in stand:
		spots.append([p[0], p[1], "m" if rng.randf() < 0.75 else "w", "Idle"])
	var seat_m := _mat(Color(0.92, 0.92, 0.9), 0.0, 0.5)
	var n := 0
	for sp in spots:
		var lp := Vector3(float(sp[0]), 0.0, float(sp[1]))
		var wp: Vector3 = _root.global_transform * lp
		var fy := _floor(wp.x, wp.z, g)
		var a := Actor.new()
		_root.add_child(a)
		var list: Array = WOMEN if sp[2] == "w" else MEN
		a.setup(str(list[rng.randi() % list.size()]), "mourner_%d" % n, Callable())
		n += 1
		if a.model == null:
			a.queue_free()
			continue
		_in_white(a.model, rng)
		var to := Vector3(0.0, 0.0, 0.0) - lp           # (facing him)
		var yaw := atan2(to.x, to.z) + rng.randf_range(-0.35, 0.35)
		var pose := str(sp[3])
		var dy := 0.0
		if pose == "Sit":                              # on a mat on the floor
			_box(_root, Vector3(0.6, 0.01, 0.6), Vector3(lp.x, fy - _root.global_position.y + 0.005, lp.z), mat)
			dy = -0.42
		elif pose == "Chair":
			var c := Node3D.new()
			c.position = Vector3(lp.x, fy - _root.global_position.y, lp.z)
			c.rotation.y = yaw
			_root.add_child(c)
			_box(c, Vector3(0.44, 0.05, 0.44), Vector3(0, 0.43, 0), seat_m)
			_box(c, Vector3(0.44, 0.45, 0.05), Vector3(0, 0.68, -0.2), seat_m)
			for lx in [-0.19, 0.19]:
				for lz in [-0.19, 0.19]:
					_box(c, Vector3(0.035, 0.43, 0.035), Vector3(lx, 0.215, lz), seat_m)
			pose = "Sit"
		a.position = Vector3(lp.x, fy - _root.global_position.y + dy, lp.z)
		a.rotation.y = yaw
		a.floor_y = fy + dy                          # (under the porch roof: this floor, not the roof)
		a.play(pose)
		_living.append({"a": a, "pose": str(sp[3]), "t": rng.randf_range(1.0, 6.0), "lp": lp})
	print("FUNERAL %d people" % n)


## Their clothes in white (shirts, trousers, churidars, dupattas), each a little off-white.
func _in_white(model: Node3D, rng: RandomNumberGenerator) -> void:
	var c := Color(0.95, 0.95, 0.92).lerp(Color(0.88, 0.87, 0.82), rng.randf())
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m3 := mi as MeshInstance3D
		for i in m3.mesh.get_surface_count():
			var mat := m3.get_active_material(i)
			if not (mat is BaseMaterial3D):
				continue
			var nm := mat.resource_name.to_lower()
			for part in ["top", "pants", "churidar", "dupatta", "kurti", "saree"]:
				if nm.begins_with(part):
					var dup := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
					dup.albedo_color = c if not nm.ends_with("border") else Color(0.75, 0.6, 0.3)
					dup.albedo_texture = null if nm.begins_with("saree") or nm.begins_with("churidar") else dup.albedo_texture
					m3.set_surface_override_material(i, dup)
					break
