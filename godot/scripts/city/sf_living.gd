extends RefCounted
## The living Sketchfab people (tools/sketchfab_living.py: sfa_<name>.glb): real-looking people on the game's bones
## with the game's clips (their own Idle, Talk, Walk... and the gestures, crowd_clips.gd's "crowd/..." the same clips)
## and a face (face.gd's units). Each stands in near Karthik for its still figure far off (sf_<name>.glb in the street's
## crowd, city_streamer.gd SF_PEOPLE), the same person; a saree woman also comes in colours (sfa_<name>_t<i>.jpg: her
## texture with the saree's hues turned; the far figure "sf_<name>@<i>" wears the same).
##   names()             the ones built
##   make(name, tint)    one, ready: clips looping, in that colour (0: as made)
##   tints(name)         its colours (1, 2, ...)
##   living(kind)        the living name for a far figure's kind name ("sf_woman_saree_yellow@2" → that, 2), or ""

const PEOPLE := {"woman_saree_yellow": "w", "woman_saree_pink": "w", "woman_saree_green": "w", "woman_office": "w",
	"woman_office2": "w", "man_kurta_blue": "m", "man_kurta_red": "m", "man_suit": "m", "man_office": "m",
	"man_old_coat": "m"}
const PATH := "res://assets/people/sfa_%s.glb"
## The street's women a little taller than they were built (the user, 2026-12-30: "make the women taller"; they were
## 1.53-1.61 m beside men of 1.76-1.90): every woman of the crowd, the street's figures and the Sketchfab women, alive or
## still, by the same, so a figure swapped for a living one doesn't change height. Not the story's own women (Amma,
## Divya, Selvi: their scenes are fitted to them).
const WOMAN_TALL := 1.08
const WOMAN_FILES := ["crowd_w", "sfa_woman_", "sf_woman_", "street_woman_", "street_rider_woman_", "person_woman_"]


## A street woman's model (by its file under assets/people): to be made taller.
static func woman_file(path: String) -> bool:
	if not path.begins_with("res://assets/people/") or "--oldwomen" in OS.get_cmdline_user_args():
		return false
	var f := path.get_file()
	for w in WOMAN_FILES:
		if f.begins_with(w):
			return true
	return false
const TINT := "res://assets/people/sfa_%s_t%d.jpg"

## The crowd women who wear a saree (crowd_cast.py w1, w2, w3, w6): wherever one of them would be made, one of the real
## saree women is made instead (saree_woman), in one of her colours; in a crowd, her lighter copy (sfa_<name>_lo.glb).
const SAREE_CROWD := []                                  # (none since 2026-12-07: those four wear the churidar now,
                                                          #  the user's "change all saree women to chutidar")
const SAREE := ["woman_saree_yellow", "woman_saree_pink", "woman_saree_green"]

static var _scenes := {}
static var _tints := {}


## One of the real saree women, picked by n (any whole number: the same n, the same woman), in a colour; light: her
## crowd copy if it's built. null if none is built.
static func saree_woman(n: int, light := true) -> Node3D:
	var nm: String = SAREE[posmod(n, SAREE.size())]
	var ts: Array = [0] + tints(nm)
	var tint: int = ts[posmod(n / SAREE.size(), ts.size())]
	if light and ResourceLoader.exists(PATH % (nm + "_lo")):
		return make(nm + "_lo", tint)
	return make(nm, tint)


static func names() -> Array:
	return PEOPLE.keys().filter(func(n): return ResourceLoader.exists(PATH % n))


static func sex(name: String) -> String:
	return PEOPLE.get(name, "m")


static func tints(name: String) -> Array:
	if not _tints.has(name):
		var t := []
		for i in range(0, 8):
			if ResourceLoader.exists(TINT % [name, i]):
				t.append(i + 1)
		_tints[name] = t
	return _tints[name]


static func living(kind: String) -> Array:
	if not kind.begins_with("sf_"):
		return ["", 0]
	var nm := kind.substr(3).get_slice("@", 0)
	var t := int(kind.get_slice("@", 1)) if kind.contains("@") else 0
	if PEOPLE.has(nm) and ResourceLoader.exists(PATH % nm):
		return [nm, t]
	return ["", 0]


static func make(name: String, tint := 0) -> Node3D:
	if not ResourceLoader.exists(PATH % name):
		return null
	if not _scenes.has(name):
		_scenes[name] = load(PATH % name)
	var n := (_scenes[name] as PackedScene).instantiate() as Node3D
	for a in n.find_children("*", "AnimationPlayer", true, false):
		for clip in (a as AnimationPlayer).get_animation_list():
			(a as AnimationPlayer).get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	var base := name.trim_suffix("_lo")                 # (a crowd copy wears the full one's colours)
	if tint > 0 and ResourceLoader.exists(TINT % [base, tint - 1]):
		retexture(n, load(TINT % [base, tint - 1]) as Texture2D)
	n.set_meta("sex", sex(base))
	n.set_meta("living", base)
	return n


## Every textured material of a model given another texture (a colour variant: the same layout, other hues).
static func retexture(model: Node, tex: Texture2D) -> void:
	if tex == null:
		return
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m3 := mi as MeshInstance3D
		for i in m3.mesh.get_surface_count():
			var mat := m3.get_active_material(i)
			var at: Texture2D = (mat as BaseMaterial3D).albedo_texture if mat is BaseMaterial3D else null
			# (only the saree's own texture: the colour picture is made from it, the same size; a model with many
			#  textures, her skin and hair, keeps the rest)
			if at != null and at.get_width() == tex.get_width() and at.get_height() == tex.get_height():
				var dup := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
				dup.albedo_texture = tex
				m3.set_surface_override_material(i, dup)
