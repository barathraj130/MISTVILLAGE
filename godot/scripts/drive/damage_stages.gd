extends RefCounted
## How a vehicle looks after hits, in six stages (the user's damage sheet, 2026-12-08), for every vehicle (jeep.gd's
## own, the traffic's fleet): the dents themselves are dents.gd's, pressed in where it was hit; this is the rest.
##   0 Pristine    as built
##   1 Scuffed     fine scratches and road grime on the paint
##   2 Dented      more scratches, the grime up the lower panels
##   3 Crashed     heavy scratching; the windscreen cracked; the lamps dead
##   4 Wrecked     scraped bare in places, rust coming; the glass shattered, holes in it
##   5 Burnt-out   all of it charred black, rust-orange blooms; no glass, no tyres; smoke for a while
## By material name (the cars' own: Paint, Glass, Headlight, Tyre...); any vehicle model works.
##   stage_of(damage, burnt)   damage: jeep.gd's {front, rear, left, right} 0..1 → the stage
##   apply(root, stage, keep)  the look of that stage on every mesh under root; keep: {} kept per vehicle, holds the
##                             originals so apply(root, 0, keep) puts it back (a repair)

const STAGE_NAMES := ["Pristine", "Scuffed", "Dented", "Crashed", "Wrecked", "Burnt-out"]
const SCUFF := [0.0, 0.3, 0.55, 0.8, 1.0, 0.0]            # (how much of the overlay, by stage)

static var _scuff_sh: Shader
static var _burnt_sh: Shader
static var _glass_sh: Shader


static func stage_of(damage: Dictionary, burnt := false) -> int:
	if burnt:
		return 5
	var m := 0.0
	for k in damage:
		m = maxf(m, float(damage[k]))
	if m >= 0.7:
		return 4
	if m >= 0.45:
		return 3
	if m >= 0.2:
		return 2
	if m >= 0.05:
		return 1
	return 0


static func _kind(mat_name: String) -> String:
	var n := mat_name.to_lower()
	if n.contains("glass") or n.contains("window") or n.contains("screen"):
		return "glass"
	if n.contains("tyre") or n.contains("tire") or n.contains("rubber"):
		return "tyre"
	if n.contains("light") or n.contains("lamp") or n.contains("drl") or n.contains("indicator") or n.contains("lens") \
			or n.contains("reflector") or n.contains("reverse"):
		return "lamp"
	if n.contains("plate"):
		return "plate"
	return "body"


static func apply(root: Node3D, stage: int, keep: Dictionary, skip: Array = []) -> void:
	_shaders()
	if int(keep.get("_stage", 0)) == stage:
		return
	keep["_stage"] = stage
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or _skipped(mi, skip):
			continue
		var key := mi.get_instance_id()
		if not keep.has(key):                               # (the originals, once: every surface's material and the
			var orig := []                                  #  mesh instance's visibility)
			for i in mi.mesh.get_surface_count():
				orig.append(mi.get_surface_override_material(i))
			keep[key] = {"node": mi, "mats": orig, "visible": mi.visible}
		var rec: Dictionary = keep[key]
		mi.visible = bool(rec["visible"])
		for i in mi.mesh.get_surface_count():
			if stage == 0:                                  # (mended: as it was)
				mi.set_surface_override_material(i, rec["mats"][i] if i < rec["mats"].size() else null)
				continue
			var base: Material = rec["mats"][i] if i < rec["mats"].size() and rec["mats"][i] != null else mi.mesh.surface_get_material(i)
			var kind := _kind(base.resource_name if base else "") if base else "body"
			if kind == "body" and mi.name.to_lower().contains("glass"):
				kind = "glass"
			mi.set_surface_override_material(i, _look(base, kind, stage))


## From the driver's seat (the user 2026-12-24: "add driver view more realstic"): the scuffs and scratches are for the
## outside of the panels, but the shell's inside faces carried them too (white streaks over the dash and pillars):
## off while he's in the seat view, back as they were after.
static func set_inside(root: Node3D, on: bool) -> void:
	if _scuff_sh == null:
		return
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var m := mi.get_surface_override_material(i)
			if m == null or not (m.next_pass is ShaderMaterial) or (m.next_pass as ShaderMaterial).shader != _scuff_sh:
				continue
			var o := m.next_pass as ShaderMaterial
			if on:
				if not o.has_meta("amount_out"):
					o.set_meta("amount_out", o.get_shader_parameter("amount"))
				o.set_shader_parameter("amount", 0.0)
			elif o.has_meta("amount_out"):
				o.set_shader_parameter("amount", o.get_meta("amount_out"))
				o.remove_meta("amount_out")


static func _skipped(n: Node, skip: Array) -> bool:
	for s in skip:
		if s != null and is_instance_valid(s) and (n == s or (s as Node).is_ancestor_of(n)):
			return true
	return false


## One surface's material for the stage: the original (0), the original with an overlay pass, or a replacement.
static func _look(base: Material, kind: String, stage: int) -> Material:
	if stage == 5:                                         # (burnt: everything charcoal; no glass, no tyres, no lamps)
		var b := ShaderMaterial.new()
		b.shader = _burnt_sh
		b.set_shader_parameter("gone", 1.0 if kind == "glass" or kind == "tyre" else 0.0)
		return b
	if kind == "glass":
		if stage < 3:
			return null
		var g := ShaderMaterial.new()
		g.shader = _glass_sh
		g.set_shader_parameter("shatter", 0.0 if stage == 3 else 1.0)
		return g
	if kind == "lamp" and stage >= 3:
		var l := StandardMaterial3D.new()
		l.albedo_color = Color(0.12, 0.12, 0.13)
		l.roughness = 0.6
		return l
	if kind == "body" and base != null:
		var m := base.duplicate() as Material
		var o := ShaderMaterial.new()
		o.shader = _scuff_sh
		o.set_shader_parameter("amount", SCUFF[stage])
		o.set_shader_parameter("rust", 0.0 if stage < 4 else 0.6)
		m.next_pass = o
		return m
	return null


static func _shaders() -> void:
	if _scuff_sh != null:
		return
	_scuff_sh = Shader.new()
	_scuff_sh.code = """shader_type spatial;
// Scratches, grime and rust over the paint (an overlay pass: the paint is the pass under it).
render_mode blend_mix, depth_draw_never, cull_back;
uniform float amount = 0.5;
uniform float rust = 0.0;
varying vec3 wp;
varying vec3 lp;
varying vec3 ln;
float h(vec3 p) { return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453); }
float n3(vec3 p) {
	vec3 i = floor(p); vec3 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h(i), h(i + vec3(1,0,0)), f.x), mix(h(i + vec3(0,1,0)), h(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(h(i + vec3(0,0,1)), h(i + vec3(1,0,1)), f.x), mix(h(i + vec3(0,1,1)), h(i + vec3(1,1,1)), f.x), f.y), f.z);
}
void vertex() { lp = VERTEX; ln = NORMAL; wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
// short thin scratches at random angles: one per cell (of "size" metres), on the panel's own plane
float scratches(vec2 uv, float size, float seed) {
	vec2 c = floor(uv / size);
	float best = 0.0;
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec2 cc = c + vec2(float(x), float(y));
		float r = h(vec3(cc, seed));
		if (r > 0.75) continue;                                          // (not every cell has one)
		float ang = h(vec3(cc, seed + 1.0)) * 3.14159;
		vec2 dir = vec2(cos(ang), sin(ang));
		vec2 ctr = (cc + vec2(h(vec3(cc, seed + 2.0)), h(vec3(cc, seed + 3.0)))) * size;
		vec2 d = uv - ctr;
		float along = dot(d, dir);
		float across = abs(dot(d, vec2(-dir.y, dir.x)));
		float len = size * (0.4 + 0.9 * h(vec3(cc, seed + 4.0)));
		float w = 0.0035 + 0.005 * h(vec3(cc, seed + 5.0));
		float s = (1.0 - smoothstep(w * 0.4, w, across)) * (1.0 - smoothstep(len * 0.7, len, abs(along)));
		best = max(best, s * (0.55 + 0.45 * r));
	}
	return best;
}
void fragment() {
	// scratches: long thin streaks, along the car (its local x and z), in clusters
	float cluster = smoothstep(0.6 - amount * 0.45, 0.75, n3(lp * 1.4));
	vec3 an = abs(normalize(ln));                                           // (the panel's plane: side, top or end)
	vec2 uv = an.y > max(an.x, an.z) ? lp.xz : (an.x > an.z ? lp.zy : lp.xy);
	float streak = max(scratches(uv, 0.16, 1.0), scratches(uv * 1.3 + 3.1, 0.11, 7.0) * 0.8) * cluster;
	// grime: from the sills up, more with damage
	float grime = smoothstep(0.55 + amount * 0.7, 0.05, lp.y) * (0.45 + 0.55 * n3(lp * 5.0)) * amount * 1.3;
	// rust: blooms where it was scraped bare
	float r = rust * smoothstep(0.62, 0.8, n3(lp * 3.3 + 7.0)) * cluster;
	vec3 col = vec3(0.86, 0.85, 0.82);
	float a = streak * amount;
	col = mix(col, vec3(0.2, 0.16, 0.11), clamp(grime / max(a + grime, 0.001), 0.0, 1.0));
	a = max(a, grime * 0.85);
	col = mix(col, vec3(0.42, 0.18, 0.07), r);
	a = max(a, r * 0.9);
	ALBEDO = col;
	ROUGHNESS = 0.85;
	ALPHA = clamp(a, 0.0, 1.0);
}
"""
	_burnt_sh = Shader.new()
	_burnt_sh.code = """shader_type spatial;
// Burnt out: charcoal and ash, rust-orange where the paint burnt off; glass and tyres gone.
render_mode cull_disabled;
uniform float gone = 0.0;
varying vec3 lp;
float h(vec3 p) { return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453); }
float n3(vec3 p) {
	vec3 i = floor(p); vec3 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h(i), h(i + vec3(1,0,0)), f.x), mix(h(i + vec3(0,1,0)), h(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(h(i + vec3(0,0,1)), h(i + vec3(1,0,1)), f.x), mix(h(i + vec3(0,1,1)), h(i + vec3(1,1,1)), f.x), f.y), f.z);
}
void vertex() { lp = VERTEX; }
void fragment() {
	if (gone > 0.5) { discard; }
	float n = n3(lp * 4.0) * 0.6 + n3(lp * 13.0) * 0.4;
	vec3 col = mix(vec3(0.035, 0.033, 0.032), vec3(0.16, 0.15, 0.14), smoothstep(0.35, 0.75, n));
	col = mix(col, vec3(0.38, 0.13, 0.05), smoothstep(0.66, 0.86, n3(lp * 2.2 + 3.0)) * 0.8);
	ALBEDO = col;
	ROUGHNESS = 0.97;
}
"""
	_glass_sh = Shader.new()
	_glass_sh.code = """shader_type spatial;
// Cracked (0) or shattered (1) glass: a web of cracks round an impact; shattered, holes where it fell in.
render_mode blend_mix, cull_disabled, depth_draw_opaque;
uniform float shatter = 0.0;
varying vec3 lp;
vec2 hh(vec2 p) { p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3))); return fract(sin(p) * 43758.5453); }
void vertex() { lp = VERTEX; }
void fragment() {
	vec2 p = vec2(lp.x + lp.z, lp.y) * 9.0;
	vec2 i = floor(p); vec2 f = fract(p);
	float d1 = 9.0; float d2 = 9.0; vec2 id = vec2(0.0);
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec2 g = vec2(float(x), float(y)); vec2 o = hh(i + g); float d = length(g + o - f);
		if (d < d1) { d2 = d1; d1 = d; id = i + g; } else if (d < d2) { d2 = d; }
	}
	float crack = 1.0 - smoothstep(0.0, 0.05, d2 - d1);
	if (shatter > 0.5 && hh(id).x > 0.55) { discard; }
	ALBEDO = mix(vec3(0.16, 0.18, 0.2), vec3(0.85, 0.88, 0.9), crack);
	ROUGHNESS = 0.2;
	ALPHA = mix(0.55, 0.95, crack);
}
"""
