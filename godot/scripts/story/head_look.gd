extends SkeletonModifier3D
## Where a person's head is turned, after their clip has posed them (Godot's modifier stack: it runs on the pose the
## animation left): toward `target` (a point in the world, the one they're with), plus a feeling's own attitude:
## `pitch` (degrees, + down), `away` (degrees turned off the target, now one side, now the other: glancing away),
## `tilt` (degrees, the head on one side). All eased (nothing snaps), and limited as a neck is (60° each way, 35° up
## or down). `weight` 0 leaves the clip's head as it is. scripts/story/acting.gd drives it.

var target := Vector3.INF
var max_yaw := 1.05                  # how far round (rad): 60° (a glance); 2.0 to look behind (look_back)
## (2026-11-27, stage A5) the turn shared down the spine as a person's is: the chest a little, the neck more, the head
## most; a glance stays mostly in the head, a look behind brings the shoulders round. (Before: the head alone.)
const SHARE := [["spine_03", 0.15, 0.1], ["neck_01", 0.30, 0.35], ["head", 0.55, 0.55]]   # bone, yaw part, pitch part
var pitch := 0.0
var away := 0.0
var tilt := 0.0
var weight := 0.0
var _yaw := 0.0
var _pitch := 0.0
var _tilt := 0.0
var _w := 0.0


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	var hb := sk.find_bone("head")
	if hb < 0:
		return
	var dt := get_process_delta_time()
	var k := 1.0 - exp(-dt * 5.0)
	_w = lerpf(_w, weight if target != Vector3.INF else 0.0, k)
	if _w < 0.01:
		return
	var head := sk.get_bone_global_pose(hb)
	var want_yaw := 0.0
	var want_pitch := 0.0
	if target != Vector3.INF:                            # (skeleton space: +Z ahead, +Y up)
		var d := (sk.global_transform.affine_inverse() * target) - head.origin
		var flat := Vector2(d.x, d.z)
		want_yaw = clampf(atan2(d.x, d.z), -max_yaw, max_yaw)
		want_pitch = clampf(-atan2(d.y, maxf(flat.length(), 0.01)), -0.6, 0.6)
	want_yaw = clampf(want_yaw + deg_to_rad(away), -max_yaw, max_yaw)
	want_pitch = clampf(want_pitch + deg_to_rad(pitch), -0.6, 0.6)
	_yaw = lerpf(_yaw, want_yaw, k)
	_pitch = lerpf(_pitch, want_pitch, k)
	_tilt = lerpf(_tilt, deg_to_rad(tilt), k)
	# (the head as the clip has it is roughly ahead: the turn is laid over it, each bone its share about its own joint;
	#  the tilt is the head's alone)
	for part in SHARE:
		var b := sk.find_bone(part[0])
		if b < 0:
			continue
		var g := sk.get_bone_global_pose(b)
		var q := Quaternion(Vector3.UP, _yaw * _w * float(part[1])) * Quaternion(Vector3.RIGHT, _pitch * _w * float(part[2]))
		if part[0] == "head":
			q = q * Quaternion(Vector3.FORWARD, _tilt * _w)
		sk.set_bone_global_pose(b, Transform3D(Basis(q) * g.basis, g.origin))
	# and the head kept level ear to ear unless a feeling tilts it (the user, 2026-12-22: sat at breakfast turned to
	# Amma his head lay over to one side: a turn about the body's up, on a head already bowed, rolls it; eat_ik.gd
	# levels it the same way)
	if absf(tilt) < 0.5:
		var hp := sk.get_bone_global_pose(hb)
		var hx := hp.basis.x.normalized()
		if hx.dot(Vector3.RIGHT) < 0.0:
			hx = -hx
		var hz := hp.basis.z.normalized()
		var flat_x := Vector3(hx.x, 0.0, hx.z)
		if flat_x.length() > 0.2:
			var ang := hx.signed_angle_to(flat_x.normalized(), hz) * _w
			sk.set_bone_global_pose(hb, Transform3D(Basis(Quaternion(hz, ang)) * hp.basis, hp.origin))
