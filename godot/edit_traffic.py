with open('/Users/barathraj/Downloads/mist-village/godot/scripts/city/city_traffic.gd', 'r') as f:
    content = f.read()

target = 'var _ab := {}                              # (testing --trafficab: the cost per tick, optimised and not, in turns)\n\n\nfunc _physics_process(delta: float) -> void:'
replacement = '''var _ab := {}                              # (testing --trafficab: the cost per tick, optimised and not, in turns)

# Route profiling
var _route_assign_time := 0.0
var _route_assign_count := 0
var _recalc_count := 0
var _route_match_count := 0
var _route_mismatch_count := 0
var _stats_timer := 0.0
var _profile_routes := false

func _physics_process(delta: float) -> void:'''

new_content = content.replace(target, replacement)

with open('/Users/barathraj/Downloads/mist-village/godot/scripts/city/city_traffic.gd', 'w') as f:
    f.write(new_content)

print('Done' if new_content != content else 'Not found')
