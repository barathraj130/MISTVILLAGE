extends SceneTree
## (testing) World physics, stage 6: the wind on light things (scripts/physics/wind.gd). A bottle, a bucket, a carton
## and a crate on a paved floor; the wind held at 0, 5, 10 and 16 m/s for 5 s each: how far each is carried. A
## crate never moves; the bottle first. The waves on water follow the wind (water_physics.gd wave_height). PHYSWIND
## lines.
const Profiles := preload("res://scripts/world/physics_profiles.gd")
const Wind := preload("res://scripts/physics/wind.gd")
const WaterPhysics := preload("res://scripts/physics/water_physics.gd")

class FakeSim:
	var weather := "clear"
	var minute := 600.0
	var wx := {"rain": 0.0}
class FakeFines:
	var sim := FakeSim.new()
class FakeCity:
	var fines := FakeFines.new()
	var indoors := false
	var walker: Node3D
	var car = null

var world: Node3D
var wind


func _init() -> void:
	world = Node3D.new()
	root.add_child(world)
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(200, 0.2, 200)
	cs.shape = bs
	sb.add_child(cs)
	sb.physics_material_override = PhysicsMaterial.new()
	world.add_child(sb)
	sb.position = Vector3(0, -0.1, 0)
	var city := FakeCity.new()
	city.walker = Node3D.new()
	world.add_child(city.walker)
	wind = Wind.new()
	wind.city = city
	world.add_child(wind)
	_run.call_deferred()


func _thing(kind: String, size: Vector3, at: Vector3, cyl := false) -> RigidBody3D:
	var rb := RigidBody3D.new()
	var cs := CollisionShape3D.new()
	if cyl:
		var c := CylinderShape3D.new()
		c.radius = size.x * 0.5
		c.height = size.y
		cs.shape = c
	else:
		var b := BoxShape3D.new()
		b.size = size
		cs.shape = b
	rb.add_child(cs)
	Profiles.apply(rb, kind)
	world.add_child(rb)
	rb.position = at
	rb.set_meta("kind", kind)
	return rb


func _wait(s: float) -> void:
	var t := 0.0
	while t < s:
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second


func _run() -> void:
	var things := [_thing("bottle", Vector3(0.08, 0.25, 0.08), Vector3(0, 0.04, 0), true), _thing("bucket", Vector3(0.3, 0.3, 0.3), Vector3(0, 0.15, 4), true),
		_thing("box", Vector3(0.4, 0.3, 0.3), Vector3(0, 0.15, 8)), _thing("crate", Vector3(0.5, 0.4, 0.5), Vector3(0, 0.2, 12))]
	(things[0] as RigidBody3D).rotation = Vector3(0, 0, PI / 2)   # (a bottle lying on its side)
	await _wait(1.0)
	for ws in [0.0, 5.0, 10.0, 16.0]:
		wind.override = ws
		var p0: Array = things.map(func(t): return (t as Node3D).global_position)
		await _wait(5.0)
		var line := []
		for i in things.size():
			var t: RigidBody3D = things[i]
			line.append("%s %.2f m" % [t.get_meta("kind"), Vector2(t.global_position.x - (p0[i] as Vector3).x, t.global_position.z - (p0[i] as Vector3).z).length()])
		print("PHYSWIND %4.0f m/s for 5 s: %s; waves on the tanks %.0f mm" % [ws, ", ".join(line), WaterPhysics.wave_height * 1000.0])
	print("PHYSWIND done")
	quit()
