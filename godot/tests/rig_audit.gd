extends SceneTree
## The rig audit (docs/HUMANS_AUDIT_2026-11-27.md, stage A1): every person model in assets/people, its skeleton and
## skin, measured, one line each ("RIG {json}") and a summary by rig family:
##   family     mpfb (the 53-bone game rig: pelvis, spine_01..03, ..., ball_l/r), simple18 (Root > Hips > ... no
##              fingers), other (named by its root bone), none (a statue: no skeleton)
##   bones      count; fingers (bones per hand); twist bones (any named *twist*)
##   limbs      upper arm, forearm, thigh, shin lengths left and right (cm) and their difference (a broken or
##              mirrored-wrong rig shows here); the rest pose's ankle spacing (splayed legs) and arm angle (T/A pose)
##   axes       each long bone's rest direction against its child (a bone that doesn't point at its child: a bone
##              roll or orientation fault the clips must work around)
##   skin       vertices, unweighted (no bone), over four bones, weights not summing to 1, the biggest weight on a
##              bone that isn't near the vertex (a bad weight: the mesh tears when that bone moves)
##   face       blend shapes (expression units: blink, jaw...)
##   godot --headless --path godot --script tests/rig_audit.gd [-- --only story_karthik]

const DIR := "res://assets/people/"


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var only := ""
	for a in args:
		if a.begins_with("--only="):
			only = a.substr(7)
	var fams := {}
	var files := Array(DirAccess.get_files_at(DIR)).filter(func(f): return f.ends_with(".glb"))
	files.sort()
	for f in files:
		if only != "" and not f.begins_with(only):
			continue
		var r := _audit(DIR + f)
		print("RIG " + JSON.stringify(r))
		var fam: String = r.get("family", "?")
		if not fams.has(fam):
			fams[fam] = []
		fams[fam].append(f.get_basename())
	for fam in fams:
		print("RIGFAMILY %s (%d): %s" % [fam, fams[fam].size(), ", ".join(fams[fam])])
	quit()


func _audit(path: String) -> Dictionary:
	var out := {"file": path.get_file()}
	var ps := load(path) as PackedScene
	if ps == null:
		out["error"] = "won't load"
		return out
	var root := ps.instantiate()
	var sks := root.find_children("*", "Skeleton3D", true, false)
	var meshes := root.find_children("*", "MeshInstance3D", true, false)
	var aps := root.find_children("*", "AnimationPlayer", true, false)
	out["clips"] = (aps[0] as AnimationPlayer).get_animation_list().size() if not aps.is_empty() else 0
	if sks.is_empty():
		out["family"] = "none"
		root.free()
		return out
	var sk := sks[0] as Skeleton3D
	var n := sk.get_bone_count()
	out["bones"] = n
	var names: Array = []
	for i in n:
		names.append(sk.get_bone_name(i))
	if n == 53 and sk.find_bone("spine_03") >= 0 and sk.find_bone("ball_l") >= 0:
		out["family"] = "mpfb"
	elif sk.find_bone("Hips") >= 0 and n <= 24:
		out["family"] = "simple%d" % n
	else:
		out["family"] = "sketchfab%d" % n if path.get_file().begins_with("sfa_") else "other:" + str(names[0])
	out["fingers_per_hand"] = names.filter(func(b): return str(b).ends_with("_l") and (str(b).begins_with("index") or str(b).begins_with("middle")
		or str(b).begins_with("ring") or str(b).begins_with("pinky") or str(b).begins_with("thumb"))).size()
	out["twist"] = names.filter(func(b): return "twist" in str(b).to_lower()).size()
	var limb := {"upperarm": ["upperarm", "lowerarm"], "forearm": ["lowerarm", "hand"], "thigh": ["thigh", "calf"], "shin": ["calf", "foot"]}
	if out["family"] != "mpfb":
		limb = {"upperarm": ["UpperArm", "LowerArm"], "forearm": ["LowerArm", "Hand"], "thigh": ["Thigh", "Shin"], "shin": ["Shin", "Foot"]}
	var lens := {}
	var worst_diff := 0.0
	for k in limb:
		var ls := []
		for sd in (["_l", "_r"] if out["family"] == "mpfb" else [".L", ".R"]):
			var a := sk.find_bone(limb[k][0] + sd)
			var b := sk.find_bone(limb[k][1] + sd)
			if a < 0 or b < 0:
				continue
			ls.append((sk.get_bone_global_rest(b).origin - sk.get_bone_global_rest(a).origin).length() * 100.0)
		if ls.size() == 2:
			lens[k] = [snappedf(ls[0], 0.1), snappedf(ls[1], 0.1)]
			worst_diff = maxf(worst_diff, absf(ls[0] - ls[1]))
	out["limbs_cm"] = lens
	out["limb_lr_diff_cm"] = snappedf(worst_diff, 0.01)
	var fl := sk.find_bone("foot_l") if out["family"] == "mpfb" else sk.find_bone("Foot.L")
	var fr := sk.find_bone("foot_r") if out["family"] == "mpfb" else sk.find_bone("Foot.R")
	if fl >= 0 and fr >= 0:
		out["rest_ankles_apart_cm"] = snappedf((sk.get_bone_global_rest(fl).origin - sk.get_bone_global_rest(fr).origin).length() * 100.0, 0.1)
	var ua := sk.find_bone("upperarm_l") if out["family"] == "mpfb" else sk.find_bone("UpperArm.L")
	var la := sk.find_bone("lowerarm_l") if out["family"] == "mpfb" else sk.find_bone("LowerArm.L")
	if ua >= 0 and la >= 0:
		var d := sk.get_bone_global_rest(la).origin - sk.get_bone_global_rest(ua).origin
		out["rest_arm_down_deg"] = snappedf(rad_to_deg(Vector2(Vector2(d.x, d.z).length(), -d.y).angle()), 1.0)   # 0: T-pose, 90: hanging
	var off_axis: Array = []                                # bones whose own +Y (Godot's bone axis) misses their child
	for i in n:
		var kids := sk.get_bone_children(i)
		if kids.size() != 1:
			continue
		var g := sk.get_bone_global_rest(i)
		var to := sk.get_bone_global_rest(kids[0]).origin - g.origin
		if to.length() < 0.03:
			continue
		var ang := rad_to_deg(g.basis.y.normalized().angle_to(to.normalized()))
		if ang > 10.0:
			off_axis.append("%s %d°" % [sk.get_bone_name(i), int(ang)])
	out["axis_off_child"] = off_axis
	var verts := 0
	var unweighted := 0
	var bad_sum := 0
	var far := 0
	var shapes := 0
	for mi in meshes:
		var m := (mi as MeshInstance3D).mesh
		if m == null or not m is ArrayMesh:
			continue
		shapes = maxi(shapes, (m as ArrayMesh).get_blend_shape_count())
		var skin := (mi as MeshInstance3D).skin
		for si in m.get_surface_count():
			var arr := m.surface_get_arrays(si)
			var bones = arr[Mesh.ARRAY_BONES]
			var weights = arr[Mesh.ARRAY_WEIGHTS]
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			if bones == null or weights == null or vs.is_empty():
				continue
			var per := (weights as PackedFloat32Array).size() / vs.size()
			verts += vs.size()
			for v in vs.size():
				var s := 0.0
				var top := 0.0
				var tb := -1
				for k in per:
					var wv: float = weights[v * per + k]
					s += wv
					if wv > top:
						top = wv
						tb = bones[v * per + k]
				if s < 0.001:
					unweighted += 1
				elif absf(s - 1.0) > 0.02:
					bad_sum += 1
				if tb >= 0 and skin and tb < skin.get_bind_count() and v % 7 == 0:   # (a sample: the strongest bone far away)
					var bone_i := skin.get_bind_bone(tb) if skin.get_bind_bone(tb) >= 0 else sk.find_bone(skin.get_bind_name(tb))
					if bone_i >= 0:
						var bp := (mi as MeshInstance3D).transform.affine_inverse() * sk.get_bone_global_rest(bone_i).origin
						var tip := bp
						var kids2 := sk.get_bone_children(bone_i)
						if kids2.size() > 0:
							tip = (mi as MeshInstance3D).transform.affine_inverse() * sk.get_bone_global_rest(kids2[0]).origin
						if _seg_dist(vs[v], bp, tip) > 0.35:
							far += 1
	out["verts"] = verts
	out["unweighted"] = unweighted
	out["weights_not_1"] = bad_sum
	out["weight_far_from_bone_sampled"] = far
	out["blend_shapes"] = shapes
	root.free()
	return out


func _seg_dist(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
	return (a + ab * t).distance_to(p)
