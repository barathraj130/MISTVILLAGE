extends Node
## (testing) --docshots=DIR: every paper the player is shown, one after another in the running city, a screenshot of
## each: the pocket papers from the story files (the warrant, the FIR, letters, job cards, cheques, notes), the forms he
## signs (tasks.gd "sign": the bank slip, the bail register, the jewel loan, the loan agreement), the interrogation
## table's exhibits (table.gd) and the torn letter put back together (jigsaw.gd). --docshots_ta: in Tamil as well.
## Started by hands.gd; quits when done.

const Tasks := preload("res://scripts/story/tasks.gd")
const Table := preload("res://scripts/story/table.gd")
const Jigsaw := preload("res://scripts/story/jigsaw.gd")
const Fluxora := preload("res://scripts/story/fluxora.gd")
const Wall := preload("res://scripts/story/wall.gd")
const Court := preload("res://scripts/story/court.gd")
const Dealer := preload("res://scripts/story/dealer.gd")
const Phone := preload("res://scripts/story/phone.gd")
const TA_IDS := ["warrant", "fir", "e16_patta", "cheque", "property_slip", "e11_jobcard", "selvi_note"]   # (Tamil: a few)
const JEWEL := {"header": {"en": "Kovai Nagar Co-operative Bank", "ta": "கோவை நகர் கூட்டுறவு வங்கி"},   # (money.gd's, built in code)
	"form": {"en": "JEWEL LOAN: APPRAISAL AND PLEDGE", "ta": "நகைக்கடன்: மதிப்பீடு மற்றும் அடமானம்"},
	"fields": [[{"en": "Item", "ta": "பொருள்"}, {"en": "Gold chain, 22 ct", "ta": "தங்க செயின், 22 கேரட்"}],
		[{"en": "Net weight", "ta": "நிகர எடை"}, "6.1 g"], [{"en": "Loan", "ta": "கடன்"}, "₹50,000"],
		[{"en": "Interest", "ta": "வட்டி"}, {"en": "12% a year, ₹500 a month", "ta": "ஆண்டுக்கு 12%, மாதம் ₹500"}],
		[{"en": "Redeem by", "ta": "மீட்க கடைசி"}, {"en": "six months", "ta": "ஆறு மாதம்"}]],
	"sign_label": {"en": "Signature of the pledger", "ta": "அடமானம் வைப்பவர் கையொப்பம்"},
	"seal": {"en": "BANK SEAL", "ta": "வங்கி முத்திரை"}, "task": "sign"}
const FILES := ["res://story/slice.json", "res://story/prologue.json", "res://story/fluxora.json", "res://story/jail.json"]

var dir := ""
var hands                                  # hands.gd
var only := ""                             # --docshots_only=ID: just that one (and its forms)


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--docshots_only="):
			only = a.get_slice("=", 1)
	DirAccess.make_dir_recursive_absolute(dir)
	_run.call_deferred()


var erps: Array = []
var court_spec := {}
var court_ev := {}


func _walk(o, items: Array, forms: Array, jigs: Array) -> void:
	if o is Dictionary:
		var it = o.get("item")
		if it is Dictionary and str(it.get("kind", "")) in ["paper", "cheque", "note"]:
			items.append(it)
		if str(o.get("task", "")) == "sign" or str(o.get("do", "")) == "jigsaw":
			(jigs if str(o.get("do", "")) == "jigsaw" else forms).append(o)
		if str(o.get("do", "")) == "erp" and o.has("paper"):
			erps.append(o)
		if str(o.get("do", "")) == "court" and o.has("claims"):
			court_spec = o
		if str(o.get("do", "")) == "evidence" and o.has("memory"):
			var m: Dictionary = o["memory"]
			court_ev[str(o["tag"])] = {"title": m.get("title", {}), "body": m.get("body", {}), "paid": false}
		for v in o.values():
			_walk(v, items, forms, jigs)
	elif o is Array:
		for v in o:
			_walk(v, items, forms, jigs)


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg("%s/%s.jpg" % [dir, name], 0.9)
	print("DOCSHOT %s" % name)


func _run() -> void:
	var tree := get_tree()
	await tree.create_timer(14.0).timeout
	var items: Array = []
	var forms: Array = []
	var jigs: Array = []
	for f in FILES:
		_walk(JSON.parse_string(FileAccess.get_file_as_string(f)), items, forms, jigs)
	forms.append(JEWEL)
	var langs := ["en", "ta"] if "--docshots_ta" in OS.get_cmdline_user_args() else ["en"]
	var seen := {}
	for lang in langs:
		hands.lang = lang
		for it in items:
			var key := "%s_%s" % [str(it["id"]), str(it.get("title", {}).get("en", "")).md5_text().substr(0, 4) if it.get("title") is Dictionary else ""]
			if seen.has(key + lang) or (only != "" and str(it["id"]) != only) or (lang == "ta" and not str(it["id"]) in TA_IDS):
				continue
			seen[key + lang] = true
			hands.give(it)
			await tree.create_timer(0.9).timeout
			var n := int(seen.get(str(it["id"]) + "#" + lang, 0))
			seen[str(it["id"]) + "#" + lang] = n + 1
			await _shot("paper_%s%s_%s" % [str(it["id"]), "" if n == 0 else "_%d" % (n + 1), lang])
			hands.put_back()
			await tree.create_timer(0.2).timeout
	if only == "":                                       # the pocket, open: what he carries
		hands.lang = "en"
		hands.pocket_open = true
		await tree.create_timer(0.5).timeout
		await _shot("pocket_en")
		hands.pocket_open = false
	if only != "" and not only in ["forms", "table", "jigsaw", "erp", "wall", "court", "dealer", "phone"]:
		tree.quit()
		return
	var layer := CanvasLayer.new()
	layer.layer = 40
	add_child(layer)
	var form_seen := {}
	for lang in langs:
		if only != "" and only != "forms":
			break
		for spec in forms:
			var name := str(spec.get("form", {}).get("en", "form")).to_lower().replace(" ", "_").replace(":", "")
			if form_seen.has(name + lang):
				continue
			form_seen[name + lang] = true
			var t: Control = Tasks.new()
			layer.add_child(t)
			t.start("sign", spec, lang)
			await tree.create_timer(0.8).timeout
			await _shot("form_%s_%s" % [name, lang])
			t.queue_free()
			await tree.process_frame
	if only == "" or only == "table":
		for lang in langs:
			var tb: Control = Table.new()
			layer.add_child(tb)
			var lines: Array = []
			for ex in ["workphone", "still", "slip"]:
				lines.append({"who": "murugesan", "en": "", "ta": "", "exhibit": ex})
			tb.start({"lines": lines}, lang, false, -1)
			tb._on_table.clear()
			for ex in ["workphone", "still", "slip"]:
				tb._on_table.append(ex)
				tb._arrive[ex] = 1.0
			tb._i = lines.size() - 1
			await tree.create_timer(1.0).timeout
			await _shot("table_exhibits_%s" % lang)
			tb._waiting = true                                  # (his answer: the panel, the patience, the phone in the tray)
			tb._wait_t = 9.0
			await tree.create_timer(0.4).timeout
			await _shot("table_answer_%s" % lang)
			tb._drag = true                                     # (his phone held up to the inspector, nearly steady)
			tb._held = tb._show_zone().get_center()
			tb._steady = 0.6
			tb.skip = true
			tb.choice = -1
			await tree.create_timer(0.3).timeout
			tb.set_process(false)
			tb.queue_redraw()
			await _shot("table_show_%s" % lang)
			tb._drag = false
			tb._hover = "still"                                 # (the camera still, brought close to read)
			tb.queue_redraw()
			await _shot("table_read_%s" % lang)
			tb.queue_free()
	if only == "" or only == "jigsaw":
		for spec in jigs:
			var jg: Control = Jigsaw.new()
			layer.add_child(jg)
			var lines: Array = []
			for ln in spec.get("letter", []):
				lines.append(str(ln.get("en", "")) if ln is Dictionary else str(ln))
			jg.open(str(spec.get("title", {}).get("en", "")), lines, "", int(spec.get("cols", 3)), int(spec.get("rows", 3)), 7)
			await tree.create_timer(0.6).timeout
			await _shot("jigsaw_scattered_en")
			jg.solve_all()
			await tree.create_timer(0.6).timeout
			await _shot("jigsaw_whole_en")
			jg.queue_free()
	if only == "" or only == "erp":
		for spec in erps:
			var fx: Control = Fluxora.new()
			layer.add_child(fx)
			fx.set_anchors_preset(Control.PRESET_FULL_RECT)
			fx.open(str(spec.get("mode", "cash")), spec)
			await tree.create_timer(0.8).timeout
			await _shot("erp_%s_en" % str(spec.get("mode", "")))
			fx.queue_free()
	if (only == "" or only == "court") and not court_ev.is_empty():
		var ct: Control = Court.new()
		layer.add_child(ct)
		ct.start(court_spec if not court_spec.is_empty() else {"claims": [{"claim": {"en": "-"}}]}, court_ev, "en", false)
		ct._clock = 9.0
		for tag in ["E11", "E16"]:
			ct._inspect = ct._tags.find(tag)
			await tree.create_timer(0.6).timeout
			await _shot("court_%s_en" % tag)
		ct.queue_free()
	if only == "" or only == "wall":
		var wl: Control = Wall.new()
		layer.add_child(wl)
		var n := 0
		for it in items:
			if str(it["id"]) in ["warrant", "fir", "e16_patta", "e12_chats", "selvi_note", "cheque"]:
				wl.add(it)
				wl.state["pins"][str(it["id"])] = Vector2(0.15 + 0.17 * (n % 5), 0.3 + 0.32 * (n / 5))
				n += 1
		wl.open("en")
		await tree.create_timer(0.8).timeout
		await _shot("wall_en")
		wl._inspect = "fir"
		await tree.create_timer(0.4).timeout
		await _shot("wall_inspect_en")
		wl.queue_free()
	if only == "" or only == "dealer":                    # the showroom: a stand card, the finance desk
		var pro: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://story/prologue.json"))
		var models: Array = []
		var fin := {}
		for st in pro.get("steps", []):
			if str(st.get("do", "")) == "dealer":
				models = st.get("models", [])
			elif str(st.get("do", "")) == "finance_desk":
				fin = st
		for lang in langs:
			var dl: Control = Dealer.new()
			layer.add_child(dl)
			dl.lang = lang
			var pick: Dictionary = {}
			for m in models:
				if str(m.get("group", "")) == "scooter" and not m.get("display_only", false):
					pick = m
					break
			dl.open_card(pick)
			await tree.create_timer(0.6).timeout
			await _shot("dealer_card_%s" % lang)
			dl.open_card(models[1])
			await tree.create_timer(0.6).timeout
			await _shot("dealer_card_show_%s" % lang)
			dl.open_finance([{"model": pick, "trade_in": int(fin.get("trade_in", 0)), "rider": "karthik"}], fin["finance"], 30000)
			await tree.create_timer(0.6).timeout
			await _shot("dealer_finance_%s" % lang)
			dl.queue_free()
	if only == "" or only == "phone":                     # the alarm, and his phone: each app, the rider app, a call
		for lang in langs:
			var tk: Control = Tasks.new()
			layer.add_child(tk)
			tk.start("ready", {"chores": ["alarm"]}, lang)
			await tree.create_timer(0.8).timeout
			await _shot("phone_alarm_%s" % lang)
			var click := InputEventMouseButton.new()           # (a click on "Snooze", then on "Get up": they still work)
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = true
			click.position = (tk._chore_rects()["snooze"] as Rect2).get_center()
			tk._ready_input(click)
			var snoozed: int = tk.minutes
			click.position = (tk._chore_rects()["up"] as Rect2).get_center()
			tk._ready_input(click)
			print("DOCCHECK alarm snooze=%d chore=%d" % [snoozed, tk.chore])
			tk.queue_free()
			var ph: Control = Phone.new()
			layer.add_child(ph)
			ph.lang = lang
			var sc := get_tree().current_scene
			if sc and "fines" in sc:
				ph.city = sc
			ph.note({"en": "Drive Raghavan sir to the office in Gandhipuram, smoothly.", "ta": "ராகவன் சாரை காந்திபுரம் ஆஃபீஸுக்கு கூட்டிட்டு போங்க."}, false)
			ph.note({"en": "Pay Divya's college fees by Friday.", "ta": "வெள்ளிக்குள்ள திவ்யா காலேஜ் ஃபீஸ் கட்டணும்."}, false)
			ph.message({"en": "Divya", "ta": "திவ்யா"}, {"en": "Anna, fees on Friday. Don't forget!!", "ta": "அண்ணா, வெள்ளி ஃபீஸ்!!"}, "8:12 AM")
			ph.message({"en": "Amma", "ta": "அம்மா"}, {"en": "Eat something before you drive.", "ta": "ஓட்டறதுக்கு முன்னாடி ஏதாவது சாப்பிடு."}, "7:40 AM")
			ph.add_contact({"name": {"en": "Kathir (CCTV repair)", "ta": "கதிர் (CCTV ரிப்பேர்)"}, "number": "98431 •••••", "where": {"en": "Saibaba Colony, 10 AM – 7 PM", "ta": "சாயிபாபா காலனி, காலை 10 – இரவு 7"}})
			ph.add_contact({"name": {"en": "Raghavan sir", "ta": "ராகவன் சார்"}, "number": "94430 •••••", "where": {"en": "Race Course", "ta": "ரேஸ் கோர்ஸ்"}})
			ph.pin("office", {"en": "Raghavan & Sons, Gandhipuram", "ta": "ராகவன் & சன்ஸ், காந்திபுரம்"})
			ph.unread = 0
			ph.hold(true)
			ph._slide = 1.0
			for a in ["", "notes", "messages", "contacts", "map", "recorder"]:
				ph._open_app(a)
				ph._view = -1
				await tree.create_timer(0.4).timeout
				await _shot("phone_app_%s_%s" % ["home" if a == "" else a, lang])
			ph.rider_offer({"en": "QuickBite Rider", "ta": "குவிக்பைட் ரைடர்"}, [{"en": "Pickup 9:50 PM · Hotel Anna Mess, Gandhipuram", "ta": "பிக்கப் இரவு 9:50 · ஹோட்டல் அண்ணா மெஸ், காந்திபுரம்"}, {"en": "Drop by 10:20 PM · Saravanampatti", "ta": "டிராப் இரவு 10:20 · சரவணம்பட்டி"}, {"en": "Earn ₹64", "ta": "வருமானம் ₹64"}])
			ph._open_app("rider")
			await tree.create_timer(0.4).timeout
			await _shot("phone_rider_offer_%s" % lang)
			var got := []
			ph.rider_answer.connect(func(yes: bool): got.append(yes), CONNECT_ONE_SHOT)
			var tap := InputEventMouseButton.new()
			tap.button_index = MOUSE_BUTTON_LEFT
			tap.pressed = true
			tap.position = ph._rider_btn(1).get_center()
			ph._gui_input(tap)
			print("DOCCHECK rider accept=%s" % str(got))
			ph.rider_otp({"en": "QuickBite Rider", "ta": "குவிக்பைட் ரைடர்"}, [{"en": "Drop · 14, 3rd Street, Saravanampatti", "ta": "டிராப் · 14, 3வது தெரு, சரவணம்பட்டி"}], "5512")
			ph.rider["typed"] = "55"
			ph._open_app("rider")
			await tree.create_timer(0.4).timeout
			await _shot("phone_rider_otp_%s" % lang)
			ph.enable_nilam({"taluk": "Perur", "village": "Pudhur Vayal", "from": "112", "to": "118"})
			ph.nilam["from"] = "112"
			ph._open_app("nilam")
			await tree.create_timer(0.4).timeout
			await _shot("phone_nilam_%s" % lang)
			ph.call_from({"en": "Unknown number", "ta": "தெரியாத நம்பர்"})
			await tree.create_timer(0.6).timeout
			await _shot("phone_call_%s" % lang)
			ph.ringing = {}
			ph._ring_sound(false)
			ph.queue_free()
	tree.quit()
