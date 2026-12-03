extends Node
## A woman sits down on a bench (--womansit): a woman of the crowd in a saree (crowd_w1) walks up the street to a
## bench a few metres in front of Karthik, turns round, sits down (crowd/SitDown: her own legs, the lean from the
## hips, her hands on her thighs: tools/motionbricks/), sits a while, gets up (crowd/StandUp) and walks on.
## Seen from in front of the bench (Karthik out of the way); a picture every half second, womansit_NN.jpg in user://,
## then the game quits (--womansitstay: it doesn't, and the camera stays).

const SitPerson := preload("res://scripts/people/sit_person.gd")
const NpcLoco := preload("res://scripts/people/npc_loco.gd")
const WHO := "crowd_w1"
const SEAT_H := 0.4                  # (the bench's top: her hips seated are 0.39 m up)

var city: Node
var _shots := 0
var _shooting := false
var _w: Node3D = null                # (her hips, each frame while she sits and gets up: the most they move in a frame)
var _sk: Skeleton3D = null
var _pelvis := -1
var _prev := Vector3.INF
var _watch := false
var _most := 0.0
var _most_at := ""
var _phase := ""


func _process(dt: float) -> void:
	if not _watch or _sk == null or not is_instance_valid(_sk):
		return
	var p := _sk.global_transform * _sk.get_bone_global_pose(_pelvis).origin
	if _prev != Vector3.INF:
		var d := p.distance_to(_prev) / maxf(dt, 0.001)   # (m/s: frame times vary, a speed doesn't)
		if d > _most:
			_most = d
			_most_at = _phase
	_prev = p


func _ready() -> void:
	_run()


func _run() -> void:
	var tree := get_tree()
	var waited := 0.0                                      # (out of the car and on his feet: city_test.gd gets him out)
	while city.get("walker") == null and waited < 60.0:
		await tree.create_timer(0.5).timeout
		waited += 0.5
	await tree.create_timer(3.0).timeout
	var me: Node3D = city.walker if city.get("walker") else null
	if me == null:
		print("WOMANSIT no Karthik on foot")
		tree.quit()
		return
	me.set_physics_process(false)
	me.visible = false                                     # (out of the picture: the scene is hers; and his car,
	if city.get("car") and city.car is Node3D:             #  parked beside him)
		(city.car as Node3D).visible = false
	var y: float = me.global_position.y
	var f := -me.global_basis.z if not me.has_method("forward") else me.call("forward") as Vector3
	f = Vector3(f.x, 0.0, f.z).normalized()
	var pick := _clear_place(me, f, y)                     # (a stretch with nothing solid in it: no cars, walls)
	f = pick[1]
	var side := f.cross(Vector3.UP).normalized()
	var seat: Vector3 = pick[0]
	var seated_yaw := atan2(-f.x, -f.z)                    # (seated, she faces back the way Karthik looks: at us)
	var face := Vector3(sin(seated_yaw), 0.0, cos(seated_yaw))
	var bench := MeshInstance3D.new()                      # (a plain bench: a slab on two legs)
	var top := BoxMesh.new()
	top.size = Vector3(1.5, 0.06, 0.42)
	bench.mesh = top
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.42, 0.27, 0.15)
	wood.roughness = 0.8
	bench.material_override = wood
	add_child(bench)
	bench.global_transform = Transform3D(Basis.looking_at(face, Vector3.UP), seat - face * 0.08 + Vector3.UP * (SEAT_H - 0.03))
	for sx in [-0.6, 0.6]:
		var leg := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(0.06, SEAT_H - 0.06, 0.36)
		leg.mesh = lm
		leg.material_override = wood
		bench.add_child(leg)
		leg.position = Vector3(sx, -(SEAT_H - 0.06) * 0.5 - 0.03, 0.0)
	var cam := Camera3D.new()
	cam.fov = 45.0
	add_child(cam)
	cam.global_position = seat + face * 3.4 + side * 1.4 + Vector3.UP * 1.25
	cam.look_at(seat + face * 0.4 + Vector3.UP * 0.65, Vector3.UP)
	cam.make_current()
	var w := (load("res://assets/people/%s.glb" % WHO) as PackedScene).instantiate() as Node3D
	w.set_meta("sex", "w")
	add_child(w)
	w.global_position = seat + side * 3.4 + face * 0.6
	w.global_position.y = y
	NpcLoco.add_for(w, WHO)
	print("WOMANSIT seat at %s; she starts %.1f m off" % [str(seat.snapped(Vector3.ONE * 0.01)), (w.global_position - seat).length()])
	_shoot()
	_sk = w.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	_pelvis = _sk.find_bone("pelvis")
	_phase = "walking"
	var sitting := func():                                 # (watched from when she turns round to the seat)
		while w.global_position.distance_to(seat + Vector3(sin(seated_yaw), 0, cos(seated_yaw)) * SitPerson.SIT_BACK) > 0.05:
			await get_tree().process_frame
		_watch = true
		_phase = "sitting down"
	sitting.call()
	await SitPerson.sit_down(w, seat, seated_yaw, "w", "Sit")   # (her own seated clip: hands on her thighs, breathing;
	                                                       #  crowd/SitWait stretches the legs out, the saree flat along the ground)
	print("WOMANSIT seated at %s" % str(w.global_position.snapped(Vector3.ONE * 0.01)))
	_phase = "seated"
	await tree.create_timer(3.0).timeout
	_phase = "getting up"
	await SitPerson.stand_up(w)
	_watch = false
	print("WOMANSIT her hips at most %.2f m/s (%s), sitting down to standing up" % [_most, _most_at])
	print("WOMANSIT up at %s" % str(w.global_position.snapped(Vector3.ONE * 0.01)))
	var ap := w.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer   # (and on her way)
	var away := w.global_position - side * 4.5
	await SitPerson._turn_to(w, atan2(-side.x, -side.z), 0.5)
	var walk := NpcLoco.clip(w, "Walk")
	if ap.has_animation(walk):
		ap.get_animation(walk).loop_mode = Animation.LOOP_LINEAR
		ap.play(walk, 0.3)
		var st := NpcLoco.stride(w, walk)
		ap.speed_scale = 1.0 / st if st > 0.0 else 1.0
	var tw := w.create_tween()
	tw.tween_property(w, "global_position", away, 4.5)
	await tw.finished
	_shooting = false
	print("WOMANSIT done, %d pictures" % _shots)
	if not "--womansitstay" in OS.get_cmdline_user_args():
		tree.quit()


## Round Karthik, nearest first: a place for the bench (and her walk to it from 4.5 m off, and the camera 3.4 m in
## front) where nothing solid stands from knee height up: no parked car, no wall, no stall. [seat, the way into it].
func _clear_place(me: Node3D, f: Vector3, y: float) -> Array:
	var space := me.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(10.0, 1.55, 2.2)                    # (across: her walk and the bench; from 25 cm up: a kerb,
	                                                       #  the slope of the road; a planter or a stone still counts)
	q.shape = box
	q.collision_mask = 0xFFFF
	q.exclude = [me.get_rid()]
	if city.get("car") and city.car is CollisionObject3D:  # (his own car, just got out of: it'll be moved off)
		q.exclude.append((city.car as CollisionObject3D).get_rid())
	for dist in [3.0, 5.0, 7.0, 9.0, 12.0, 15.0, 20.0]:
		for k in 12:
			var ang := k * TAU / 12.0
			var dir := f.rotated(Vector3.UP, ang)
			var seat: Vector3 = me.global_position + dir * float(dist)
			seat.y = y
			var face := -dir                               # (the bench faces back toward him: the camera's side)
			var side := dir.cross(Vector3.UP).normalized()
			var c: Vector3 = seat + face * 0.4 + side * 2.1 + Vector3.UP * 1.03
			q.transform = Transform3D(Basis.looking_at(face, Vector3.UP), c)
			var hits := space.intersect_shape(q, 8)
			if "--womansitdebug" in OS.get_cmdline_user_args() and dist == 3.0 and k < 4:
				var what := []
				for h in hits:
					what.append("%s (%s)" % [str(h["collider"].name) if h["collider"] else "?", str(h["collider"].get_class()) if h["collider"] else "?"])
				print("WOMANSIT probe %.0f° hits %s" % [rad_to_deg(ang), str(what)])
			var solid := 0
			for h in hits:                                 # (his own car, just got out of, doesn't count)
				if h["collider"] != city.get("car"):
					solid += 1
			var cam_at: Vector3 = seat + face * 3.4 + side * 1.4 + Vector3.UP * 1.25
			var ray := PhysicsRayQueryParameters3D.create(seat + Vector3.UP * 0.8, cam_at)
			ray.exclude = q.exclude
			var seen := space.intersect_ray(ray).is_empty()  # (the camera's place, and nothing between it and her)
			if solid == 0 and seen:
				print("WOMANSIT a clear place %.0f m off, %.0f° round" % [float(dist), rad_to_deg(ang)])
				return [seat, dir]
	print("WOMANSIT no clear place: in front of him")
	return [me.global_position + f * 3.0, f]


func _shoot() -> void:
	_shooting = true
	while _shooting:
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.resize(img.get_width() / 2, img.get_height() / 2)
		img.save_jpg(ProjectSettings.globalize_path("user://womansit_%02d.jpg" % _shots), 0.85)
		_shots += 1
		await get_tree().create_timer(0.5).timeout
