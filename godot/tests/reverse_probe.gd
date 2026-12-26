extends Node
## (testing, --reverseprobe) From a stop, the brake held as a player holds S: when the box goes into reverse and when
## the car starts back ("REVERSE ..."). The user, 2026-12-26: "i need little more time to take reverse".
var city: Node
var _t := 0.0
var _held := -1.0
var _gear_at := -1.0


func _physics_process(dt: float) -> void:
	_t += dt
	var car = city.car
	if car == null or not city.driving or _t < 8.0:
		return
	if _held < 0.0:
		if absf(float(car.speed)) < 0.1:
			_held = 0.0
			Input.action_press("brake")
			print("REVERSE brake held, gear %d" % int(car.gear))
		return
	_held += dt
	if _gear_at < 0.0 and int(car.gear) == 0:
		_gear_at = _held
		print("REVERSE into reverse after %.2f s" % _held)
	if float(car.speed) < -0.5:
		print("REVERSE rolling back at %.2f s (%.1f m/s)" % [_held, float(car.speed)])
		Input.action_release("brake")
		get_tree().quit()
	elif _held > 6.0:
		print("REVERSE no reverse in 6 s")
		Input.action_release("brake")
		get_tree().quit()
