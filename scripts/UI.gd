extends CanvasLayer
# All menus and HUD. Look and animations follow THE MAZE: drifting dark bg, letter-spaced title,
# sheen buttons, slide-up/down screen transitions, left/right name swap, tabs, toggles, pulse/blink.

signal start_game(params)
signal resume
signal restart
signal retry_seed
signal new_course
signal quit_menu
signal quit_app

const BG_SHADER = """
shader_type canvas_item;
void fragment() {
	vec2 uv = UV;
	vec3 col = mix(vec3(0.106, 0.09, 0.125), vec3(0.012, 0.012, 0.016), clamp(distance(uv, vec2(0.5, 0.0)) * 1.05, 0.0, 1.0));
	vec2 d = vec2(sin(TIME * 0.28) * 0.04, cos(TIME * 0.23) * 0.03);
	float g1 = smoothstep(0.45, 0.0, distance(uv, vec2(0.3, 0.2) + d));
	float g2 = smoothstep(0.5, 0.0, distance(uv, vec2(0.75, 0.7) - d));
	col += vec3(0.6, 0.08, 0.08) * g1 * 0.22 + vec3(0.24, 0.16, 0.35) * g2 * 0.2;
	float sl = step(2.0, mod(FRAGCOORD.y, 3.0));
	col += (1.0 - sl) * 0.025;
	COLOR = vec4(col, 1.0);
}
"""

var root
var screens = {}
var cur = ""
var level_i = 0
var name_lbl
var tag_lbl
var kicker_lbl
var chips = {}
var preview_vp
var preview_pivot
var slabs = []
var preview_time = 0.0
var hud
var time_lbl
var falls_lbl
var cp_lbl
var prog_bar
var toast_lbl
var flash
var fps_lbl
var hp_card
var hp_bar
var hp_lbl
var lvl_lbl
var best_lbl
var hud_lives = 5
var studs_card
var lives_lbl
var studs_lbl
var evt_card
var evt_name
var evt_text
var stam_card
var stam_bar
var npc_card
var npc_lbl
var win_labels = {}
var settings_from = "menu"
var menu_col
var menu_title
var swapping = false
var circle_tex = null
var tab_bodies = []
var tab_btns = []
var custom_widgets = {}
var custom_params_label
var npc_tog

func _ready():
	pause_mode = Node.PAUSE_MODE_PROCESS
	layer = 5
	root = Control.new()
	root.set_anchors_and_margins_preset(Control.PRESET_WIDE)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_build_menu()
	_build_diff()
	_build_custom()
	_build_settings()
	_build_pause()
	_build_win()
	_build_hud()
	for k in screens.keys():
		screens[k].visible = false

func H():
	return get_viewport().get_visible_rect().size.y

# ---------- widget helpers ----------
func _lbl(text, size, col = null, bold = true, spacing = 0, align = Label.ALIGN_CENTER):
	var l = Label.new()
	l.text = text
	l.align = align
	l.add_font_override("font", G.font(size, bold, spacing))
	l.add_color_override("font_color", col if col != null else G.TEXT)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _screen(overlay = false):
	var s = Control.new()
	s.set_anchors_and_margins_preset(Control.PRESET_WIDE)
	var bg = ColorRect.new()
	bg.set_anchors_and_margins_preset(Control.PRESET_WIDE)
	if overlay:
		bg.color = Color(0, 0, 0, 0.7)
	else:
		var m = ShaderMaterial.new()
		var sh = Shader.new()
		sh.code = BG_SHADER
		m.shader = sh
		bg.material = m
	s.add_child(bg)
	root.add_child(s)
	return s

func _center(s):
	var c = CenterContainer.new()
	c.set_anchors_and_margins_preset(Control.PRESET_WIDE)
	s.add_child(c)
	var v = VBoxContainer.new()
	v.alignment = BoxContainer.ALIGN_CENTER
	v.add_constant_override("separation", 6)
	c.add_child(v)
	return v

func _btn(text, kind = "", w = 300, h = 48, fs = 17):
	var b = FxButton.new()
	b.setup(text, kind, w, h, fs)
	return b

func _rule():
	var c = Control.new()
	c.rect_min_size = Vector2(190, 40)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var line = ColorRect.new()
	line.color = Color("7d2020")
	line.rect_position = Vector2(0, 19)
	line.rect_size = Vector2(190, 1)
	c.add_child(line)
	var dia = ColorRect.new()
	dia.color = G.RED
	dia.rect_size = Vector2(6, 6)
	dia.rect_pivot_offset = Vector2(3, 3)
	dia.rect_rotation = 45
	dia.rect_position = Vector2(92, 17)
	c.add_child(dia)
	return c

func _panel(w = 760):
	var p = PanelContainer.new()
	p.rect_min_size = Vector2(w, 0)
	p.add_stylebox_override("panel", G.sbox(Color(0.07, 0.065, 0.08, 0.97), Color("342d34"), 1, 40, Color(0, 0, 0, 0.6)))
	var v = VBoxContainer.new()
	v.add_constant_override("separation", 0)
	p.add_child(v)
	return [p, v]

func _pad(node, l = 22, t = 14, r = 22, b = 14):
	var m = MarginContainer.new()
	m.add_constant_override("margin_left", l)
	m.add_constant_override("margin_top", t)
	m.add_constant_override("margin_right", r)
	m.add_constant_override("margin_bottom", b)
	m.add_child(node)
	return m

func _row(text, ctl):
	var h = HBoxContainer.new()
	h.add_constant_override("separation", 14)
	var l = _lbl(text.to_upper(), 15, Color("a89e94"), false, 2, Label.ALIGN_LEFT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	h.add_child(ctl)
	var m = _pad(h, 0, 8, 0, 8)
	return m

func _circle():
	if circle_tex:
		return circle_tex
	var img = Image.new()
	img.create(16, 16, false, Image.FORMAT_RGBA8)
	img.lock()
	for y in range(16):
		for x in range(16):
			var d = Vector2(x - 7.5, y - 7.5).length()
			var a = clamp(8.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(0.75, 0.22, 0.17, a))
	img.unlock()
	var t = ImageTexture.new()
	t.create_from_image(img, 0)
	circle_tex = t
	return t

func _toggle(init, cb):
	var b = Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.rect_min_size = Vector2(76, 30)
	b.add_font_override("font", G.font(14, true, 2))
	b.set_meta("on", init)
	_style_tog(b)
	b.connect("pressed", self, "_tog_pressed", [b, cb])
	return b

func _style_tog(b):
	var on = b.get_meta("on")
	b.text = "ON" if on else "OFF"
	var col = Color("ffd9a0") if on else Color("7b7269")
	b.add_color_override("font_color", col)
	b.add_color_override("font_color_hover", col)
	b.add_color_override("font_color_pressed", col)
	var st = G.sbox(Color(0.35, 0.22, 0.08, 0.4) if on else Color(0, 0, 0, 0.3), Color("8a5a26") if on else Color("3d353d"))
	for n in ["normal", "hover", "pressed", "focus"]:
		b.add_stylebox_override(n, st)

func _tog_pressed(b, cb):
	b.set_meta("on", not b.get_meta("on"))
	_style_tog(b)
	G.sfx("click")
	cb.call_func(b.get_meta("on"))

func _slider(mn, mx, step, val, cb, fmt = "%.1f"):
	var h = HBoxContainer.new()
	h.add_constant_override("separation", 10)
	var s = HSlider.new()
	s.min_value = mn
	s.max_value = mx
	s.step = step
	s.value = val
	s.rect_min_size = Vector2(200, 20)
	s.focus_mode = Control.FOCUS_NONE
	var sb = G.sbox(Color("3a323a"))
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	s.add_stylebox_override("slider", sb)
	var g1 = G.sbox(Color("7d2a22"))
	g1.content_margin_top = 2
	g1.content_margin_bottom = 2
	s.add_stylebox_override("grabber_area", g1)
	s.add_stylebox_override("grabber_area_highlight", g1)
	s.add_icon_override("grabber", _circle())
	s.add_icon_override("grabber_highlight", _circle())
	var v = _lbl(fmt % val, 14, Color("d8c8b6"), true, 0, Label.ALIGN_RIGHT)
	v.rect_min_size = Vector2(52, 0)
	s.connect("value_changed", self, "_slider_changed", [v, fmt, cb])
	h.add_child(s)
	h.add_child(v)
	return [h, s]

func _slider_changed(val, v, fmt, cb):
	v.text = fmt % val
	cb.call_func(val)

func _line_edit(text, w = 120):
	var e = LineEdit.new()
	e.text = text
	e.rect_min_size = Vector2(w, 30)
	e.align = LineEdit.ALIGN_CENTER
	e.add_font_override("font", G.font(16, true, 1))
	e.add_color_override("font_color", Color("cfc4b8"))
	e.add_stylebox_override("normal", G.sbox(Color(0, 0, 0, 0.35), Color("3d353d")))
	e.add_stylebox_override("focus", G.sbox(Color(0, 0, 0, 0.45), Color("c0392b")))
	return e

func _foot(buttons):
	var h = HBoxContainer.new()
	h.alignment = BoxContainer.ALIGN_END
	h.add_constant_override("separation", 10)
	for b in buttons:
		h.add_child(b)
	return _pad(h, 22, 14, 22, 14)

func _head(text):
	var l = _lbl(text, 20, Color("ded3c8"), true, 7, Label.ALIGN_LEFT)
	return _pad(l, 22, 16, 22, 12)

func _sep():
	var c = ColorRect.new()
	c.color = Color("2a242a")
	c.rect_min_size = Vector2(0, 1)
	return c

# ---------- screen transitions ----------
func go(name, down = false):
	var nxt = screens.get(name)
	var old = screens.get(cur)
	var h = H()
	if nxt:
		nxt.visible = true
		nxt.modulate.a = 0.0
		nxt.rect_position.y = -h if down else h
		G.anim(nxt, "rect_position:y", 0.0, 0.48, Tween.TRANS_CUBIC, Tween.EASE_OUT)
		G.anim(nxt, "modulate:a", 1.0, 0.4)
	if old and old != nxt:
		G.anim(old, "rect_position:y", h if down else -h, 0.42, Tween.TRANS_QUAD, Tween.EASE_IN)
		G.anim(old, "modulate:a", 0.0, 0.42)
		get_tree().create_timer(0.45).connect("timeout", self, "_hide_old", [old])
	cur = name
	if preview_vp:
		preview_vp.render_target_update_mode = Viewport.UPDATE_ALWAYS if name == "diff" else Viewport.UPDATE_DISABLED

func _hide_old(old):
	if screens.get(cur) != old:
		old.visible = false

func fade_to(name):
	# instant-ish cross fade used for overlays (pause/win)
	var nxt = screens.get(name)
	var old = screens.get(cur)
	if old and old != nxt:
		old.visible = false
	if nxt:
		nxt.visible = true
		nxt.rect_position.y = 0
		nxt.modulate.a = 0.0
		G.anim(nxt, "modulate:a", 1.0, 0.25)
	cur = name

func hide_all():
	for k in screens.keys():
		screens[k].visible = false
	cur = ""

func show_menu(first = false):
	_refresh_best()
	if first:
		menu_title.modulate.a = 0.0
		menu_title.rect_pivot_offset = menu_title.rect_size / 2
		menu_title.rect_scale = Vector2(1.08, 1.08)
		G.anim(menu_title, "modulate:a", 1.0, 0.8)
		G.anim(menu_title, "rect_scale", Vector2(1, 1), 0.9)
		var i = 0
		for c in menu_col.get_children():
			c.modulate.a = 0.0
			G.anim(c, "modulate:a", 1.0, 0.4, Tween.TRANS_CUBIC, Tween.EASE_OUT, 0.35 + i * 0.09)
			i += 1
		screens["menu"].visible = true
		screens["menu"].rect_position.y = 0
		screens["menu"].modulate.a = 1
		cur = "menu"
	else:
		go("menu", true)
	if hud:
		hud.visible = false

# ---------- menu ----------
func _build_menu():
	var s = _screen()
	screens["menu"] = s
	var v = _center(s)
	var brand = VBoxContainer.new()
	brand.add_constant_override("separation", 0)
	menu_title = brand
	var t = _lbl("PARKOUR", 92, G.CREAM, true, 14)
	t.add_color_override("font_color_shadow", Color(0.75, 0.12, 0.12, 0.5))
	t.add_constant_override("shadow_offset_x", 0)
	t.add_constant_override("shadow_offset_y", 3)
	brand.add_child(t)
	brand.add_child(_lbl("RANDOMLY GENERATED  ·  EVERY RUN IS NEW", 15, Color("8a8078"), false, 6))
	v.add_child(brand)
	v.add_child(_rule())
	menu_col = VBoxContainer.new()
	menu_col.add_constant_override("separation", 8)
	menu_col.alignment = BoxContainer.ALIGN_CENTER
	var b1 = _btn("Play", "primary")
	b1.connect("pressed", self, "_open_diff")
	var b2 = _btn("Settings")
	b2.connect("pressed", self, "_open_settings", ["menu"])
	menu_col.add_child(b1)
	menu_col.add_child(b2)
	if not OS.has_feature("web"):
		var b3 = _btn("Quit", "ghost", 220, 40, 14)
		b3.connect("pressed", self, "emit_signal", ["quit_app"])
		menu_col.add_child(b3)
	var best = _lbl("", 14, Color("6d645c"), false, 3)
	best.name = "best"
	menu_col.add_child(best)
	v.add_child(menu_col)
	var ver = _lbl("v" + G.VERSION, 13, Color("4d4740"), false, 4, Label.ALIGN_RIGHT)
	ver.set_anchors_and_margins_preset(Control.PRESET_BOTTOM_RIGHT)
	ver.margin_left = -200
	ver.margin_top = -30
	ver.margin_right = -18
	s.add_child(ver)

func _refresh_best():
	var parts = []
	for L in G.LEVELS:
		if L.id == "custom":
			continue
		if L.id == "endless":
			parts.append("ENDLESS %d" % G.best_score("endless"))
		else:
			parts.append("%s %s" % [L.name, G.fmt_time(G.best_time(L.id))])
	var b = menu_col.get_node("best")
	b.text = "BEST   " + "   ·   ".join(parts)

func _open_diff():
	G.sfx("click")
	level_i = 0 if level_i < 0 else level_i
	_show_level(0, true)
	go("diff")

func _open_settings(from):
	settings_from = from
	go("settings", from == "menu")
	_tab(0)

# ---------- difficulty / level select ----------
func _build_diff():
	var s = _screen()
	screens["diff"] = s
	var v = VBoxContainer.new()
	v.set_anchors_and_margins_preset(Control.PRESET_WIDE)
	v.add_constant_override("separation", 4)
	s.add_child(v)
	var top = Control.new()
	top.rect_min_size = Vector2(0, 34)
	v.add_child(top)
	kicker_lbl = _lbl("SELECT LEVEL", 14, Color("7a7168"), false, 8)
	v.add_child(kicker_lbl)
	var wrap = Control.new()
	wrap.rect_min_size = Vector2(0, 100)
	v.add_child(wrap)
	name_lbl = _lbl("EASY", 78, Color("f2e9e0"), true, 14)
	name_lbl.valign = Label.VALIGN_CENTER
	wrap.add_child(name_lbl)
	wrap.connect("resized", self, "_wrap_resized", [wrap])
	tag_lbl = _lbl("WARM UP", 14, Color("9b9188"), false, 6)
	v.add_child(tag_lbl)
	# 3D preview stage
	var stage = Control.new()
	stage.rect_min_size = Vector2(0, 260)
	v.add_child(stage)
	var vc = ViewportContainer.new()
	vc.stretch = true
	vc.rect_min_size = Vector2(660, 250)
	vc.set_anchors_and_margins_preset(Control.PRESET_CENTER)
	vc.margin_left = -330
	vc.margin_right = 330
	vc.margin_top = -125
	vc.margin_bottom = 125
	vc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(vc)
	_build_preview(vc)
	var al = _btn("<", "", 54, 54, 22)
	al.set_anchors_and_margins_preset(Control.PRESET_CENTER_LEFT)
	al.margin_left = 220
	al.margin_right = 274
	al.margin_top = -27
	al.margin_bottom = 27
	al.connect("pressed", self, "_step", [-1])
	stage.add_child(al)
	var ar = _btn(">", "", 54, 54, 22)
	ar.set_anchors_and_margins_preset(Control.PRESET_CENTER_RIGHT)
	ar.margin_left = -274
	ar.margin_right = -220
	ar.margin_top = -27
	ar.margin_bottom = 27
	ar.connect("pressed", self, "_step", [1])
	stage.add_child(ar)
	var cc = CenterContainer.new()
	v.add_child(cc)
	var hb = HBoxContainer.new()
	hb.add_constant_override("separation", 16)
	cc.add_child(hb)
	for k in ["platforms", "gaps", "checkpoints", "hazards", "best"]:
		var pc = PanelContainer.new()
		pc.add_stylebox_override("panel", G.sbox(Color(0.08, 0.07, 0.085, 0.75), Color("322b32")))
		pc.rect_min_size = Vector2(120, 0)
		var vb = VBoxContainer.new()
		vb.add_constant_override("separation", -2)
		var val = _lbl("-", 22, Color("e6d9cc"), true, 1)
		var cap = _lbl(k.to_upper(), 11, Color("7d746b"), false, 4)
		vb.add_child(val)
		vb.add_child(cap)
		pc.add_child(_pad(vb, 10, 6, 10, 6))
		hb.add_child(pc)
		chips[k] = val
	var sp = Control.new()
	sp.rect_min_size = Vector2(0, 10)
	v.add_child(sp)
	var ccn = CenterContainer.new()
	v.add_child(ccn)
	var hbn = HBoxContainer.new()
	hbn.add_constant_override("separation", 10)
	ccn.add_child(hbn)
	var nl = _lbl("NPC CHASER", 14, Color("a89e94"), false, 2, Label.ALIGN_LEFT)
	hbn.add_child(nl)
	npc_tog = _toggle(false, funcref(self, "_npc_toggled"))
	hbn.add_child(npc_tog)
	var cc2 = CenterContainer.new()
	v.add_child(cc2)
	var hb2 = HBoxContainer.new()
	hb2.add_constant_override("separation", 14)
	cc2.add_child(hb2)
	var back = _btn("Back", "ghost", 190, 46, 15)
	back.connect("pressed", self, "_diff_back")
	var go_b = _btn("Start", "primary", 190, 46, 15)
	go_b.connect("pressed", self, "_diff_start")
	hb2.add_child(back)
	hb2.add_child(go_b)

func _build_preview(vc):
	preview_vp = Viewport.new()
	preview_vp.size = Vector2(660, 250)
	preview_vp.own_world = true
	preview_vp.transparent_bg = true
	preview_vp.render_target_update_mode = Viewport.UPDATE_DISABLED
	vc.add_child(preview_vp)
	preview_pivot = Spatial.new()
	preview_vp.add_child(preview_pivot)
	for i in range(6):
		var m = MeshInstance.new()
		m.mesh = CubeMesh.new()
		var mat = SpatialMaterial.new()
		mat.flags_vertex_lighting = true
		m.material_override = mat
		preview_pivot.add_child(m)
		slabs.append(m)
	var cam = Camera.new()
	cam.translation = Vector3(0, 7.5, 11)
	cam.rotation_degrees = Vector3(-32, 0, 0)
	cam.fov = 45
	preview_vp.add_child(cam)
	var light = DirectionalLight.new()
	light.rotation_degrees = Vector3(-50, -30, 0)
	preview_vp.add_child(light)

func _update_preview():
	var L = G.LEVELS[level_i]
	var d = clamp((L.diff - 1.0) / 9.0, 0.0, 1.0)
	var x = -7.0
	for i in range(slabs.size()):
		var w = lerp(3.2, 1.5, d)
		var l = lerp(2.6, 1.5, d)
		var gap = lerp(0.6, 1.8, d) + (0.4 if i % 2 == 1 else 0.0)
		slabs[i].mesh.size = Vector3(l, 0.5, w)
		slabs[i].translation = Vector3(x + l * 0.5, sin(i * 1.3) * 0.5 * d + i * 0.12, sin(i * 0.9) * 1.1 * d)
		slabs[i].material_override.albedo_color = L.color.lightened(0.1 * (i % 2))
		x += l + gap
	preview_pivot.translation.x = 0
	preview_pivot.scale = Vector3(0.8, 0.8, 0.8)
	G.anim(preview_pivot, "scale", Vector3(1, 1, 1), 0.35, Tween.TRANS_BACK, Tween.EASE_OUT)

func _wrap_resized(wrap):
	name_lbl.rect_size = wrap.rect_size

func _step(dir):
	if swapping:
		return
	var n = G.LEVELS.size()
	level_i = (level_i + dir + n) % n
	G.sfx("swap")
	_show_level(level_i, false, dir)

func _show_level(i, instant = false, dir = 1):
	level_i = i
	if instant:
		_apply_level()
		return
	swapping = true
	G.anim(name_lbl, "modulate:a", 0.0, 0.22)
	G.anim(name_lbl, "rect_position:x", -dir * 70.0, 0.22, Tween.TRANS_QUAD, Tween.EASE_IN)
	get_tree().create_timer(0.22).connect("timeout", self, "_swap_in", [dir])

func _swap_in(dir):
	_apply_level()
	name_lbl.rect_position.x = dir * 70.0
	name_lbl.modulate.a = 0.0
	G.anim(name_lbl, "modulate:a", 1.0, 0.28)
	G.anim(name_lbl, "rect_position:x", 0.0, 0.28, Tween.TRANS_BACK, Tween.EASE_OUT)
	get_tree().create_timer(0.28).connect("timeout", self, "_swap_done")

func _swap_done():
	swapping = false

func _apply_level():
	var L = G.LEVELS[level_i]
	name_lbl.text = L.name
	name_lbl.rect_position.x = 0
	name_lbl.modulate.a = 1
	name_lbl.add_color_override("font_color", Color("f2e9e0").linear_interpolate(L.color, 0.35))
	tag_lbl.text = L.tag
	var cnt = L.count
	var cps = L.cps
	var mv = L.moving
	var cr = L.crumble
	if L.id == "custom":
		var c = G.s.custom
		cnt = c.count
		cps = c.cps if c.cp_on else 0
		mv = c.moving
		cr = c.crumble
		chips.gaps.text = "%d / 10" % int(c.diff)
	else:
		chips.gaps.text = "%d / 10" % int(L.diff)
	if L.id == "endless":
		chips.platforms.text = "INFINITE"
		chips.checkpoints.text = "EVERY 8"
		chips.hazards.text = "LAVA + SPINNERS"
		chips.best.text = str(G.best_score("endless"))
		chips.gaps.text = "RAMPS UP"
	else:
		chips.platforms.text = str(cnt)
		chips.checkpoints.text = str(cps) if cps > 0 else "OFF"
		var hz = []
		if mv:
			hz.append("MOVING")
		if cr:
			hz.append("CRUMBLE")
		if L.id in ["medium", "hard"]:
			hz.append("LAVA+SPIN")
		elif L.id == "easy":
			hz.append("LAVA")
		chips.hazards.text = " + ".join(hz) if hz.size() > 0 else "NONE"
		chips.best.text = G.fmt_time(G.best_time(L.id)) if L.id != "custom" else "--"
	var cap = chips.gaps.get_parent().get_child(1)
	cap.text = "DIFFICULTY"
	var bcap = chips.best.get_parent().get_child(1)
	bcap.text = "BEST SCORE" if L.id == "endless" else "BEST"
	if npc_tog:
		npc_tog.set_meta("on", G.s.npc.get(L.id, false))
		_style_tog(npc_tog)
	_update_preview()

func _npc_toggled(v):
	var L = G.LEVELS[level_i]
	G.s.npc[L.id] = v

func _diff_back():
	G.sfx("click")
	go("menu", true)

func _diff_start():
	var L = G.LEVELS[level_i]
	if L.id == "custom":
		go("custom")
		return
	var p = {"id": L.id, "name": L.name, "diff": L.diff, "count": L.count, "cps": L.cps, "moving": L.moving, "crumble": L.crumble, "color": L.color, "npc": G.s.npc.get(L.id, false)}
	emit_signal("start_game", p)

# ---------- custom ----------
func _build_custom():
	var s = _screen()
	screens["custom"] = s
	var v = _center(s)
	var pp = _panel(700)
	v.add_child(pp[0])
	var body = pp[1]
	body.add_child(_head("CUSTOM COURSE"))
	body.add_child(_sep())
	var rows = VBoxContainer.new()
	var c = G.s.custom
	var t1 = _toggle(c.cp_on, funcref(self, "_c_cp_on"))
	rows.add_child(_row("Checkpoints", t1))
	var st = HBoxContainer.new()
	st.add_constant_override("separation", 6)
	var minus = _btn("-", "", 34, 30, 18)
	var plus = _btn("+", "", 34, 30, 18)
	var le = _line_edit(str(c.cps), 70)
	le.connect("text_changed", self, "_c_cps_text")
	minus.connect("pressed", self, "_c_cps_step", [-1, le])
	plus.connect("pressed", self, "_c_cps_step", [1, le])
	st.add_child(minus)
	st.add_child(le)
	st.add_child(plus)
	custom_widgets["cps"] = le
	rows.add_child(_row("Number of checkpoints", st))
	var sl1 = _slider(10, 150, 1, c.count, funcref(self, "_c_count"), "%d")
	rows.add_child(_row("Length (platforms)", sl1[0]))
	var sl2 = _slider(1, 10, 1, c.diff, funcref(self, "_c_diff"), "%d")
	rows.add_child(_row("Difficulty", sl2[0]))
	rows.add_child(_row("Moving platforms", _toggle(c.moving, funcref(self, "_c_moving"))))
	rows.add_child(_row("Crumbling platforms", _toggle(c.crumble, funcref(self, "_c_crumble"))))
	rows.add_child(_row("Hazards (lava + spinners)", _toggle(c.hazards, funcref(self, "_c_hazards"))))
	rows.add_child(_row("NPC chaser", _toggle(c.npc, funcref(self, "_c_npc"))))
	var seed_e = _line_edit(str(c.seed), 160)
	seed_e.placeholder_text = "RANDOM"
	seed_e.connect("text_changed", self, "_c_seed")
	rows.add_child(_row("Seed (empty = random)", seed_e))
	body.add_child(_pad(rows, 22, 8, 22, 8))
	body.add_child(_sep())
	var back = _btn("Back", "ghost", 150, 42, 14)
	back.connect("pressed", self, "_custom_back")
	var go_b = _btn("Start", "primary", 170, 42, 14)
	go_b.connect("pressed", self, "_custom_start")
	body.add_child(_foot([back, go_b]))

func _c_cp_on(v):
	G.s.custom.cp_on = v
func _c_cps_text(t):
	var n = int(t) if t.is_valid_integer() else 0
	G.s.custom.cps = int(clamp(n, 0, 99))
func _c_cps_step(d, le):
	G.sfx("click")
	var n = int(clamp(G.s.custom.cps + d, 0, 99))
	G.s.custom.cps = n
	le.text = str(n)
func _c_count(v):
	G.s.custom.count = int(v)
func _c_diff(v):
	G.s.custom.diff = float(v)
func _c_moving(v):
	G.s.custom.moving = v
func _c_crumble(v):
	G.s.custom.crumble = v
func _c_hazards(v):
	G.s.custom.hazards = v
func _c_npc(v):
	G.s.custom.npc = v
func _c_seed(t):
	G.s.custom.seed = t

func _custom_back():
	G.save_settings()
	_apply_level()
	go("diff", true)

func _custom_start():
	G.save_settings()
	var c = G.s.custom
	var L = G.LEVELS[3]
	var p = {"id": "custom", "name": "CUSTOM", "diff": c.diff, "count": c.count, "cps": c.cps if c.cp_on else 0, "moving": c.moving, "crumble": c.crumble, "color": L.color, "npc": c.npc, "hazards": "all" if c.hazards else "none"}
	var sd = str(c.seed).strip_edges()
	if sd != "":
		p["seed"] = sd.hash() if not sd.is_valid_integer() else int(sd)
	emit_signal("start_game", p)

# ---------- settings ----------
var video_box
var key_btns = {}
var listening = ""
const TABS = ["GAME", "CONTROLS", "VIDEO", "AUDIO"]
const QUALITY = {
	"LOW": {"view_dist": 90.0, "culling": true, "fog": true, "msaa": 0, "decor": false, "filter": false},
	"MEDIUM": {"view_dist": 160.0, "culling": true, "fog": true, "msaa": 0, "decor": true, "filter": true},
	"HIGH": {"view_dist": 250.0, "culling": true, "fog": true, "msaa": 0, "decor": true, "filter": true},
	"ULTRA": {"view_dist": 400.0, "culling": true, "fog": true, "msaa": 2, "decor": true, "filter": true},
}

func _build_settings():
	var s = _screen()
	screens["settings"] = s
	var v = _center(s)
	var pp = _panel(760)
	v.add_child(pp[0])
	var body = pp[1]
	body.add_child(_head("SETTINGS"))
	var tabs = HBoxContainer.new()
	tabs.add_constant_override("separation", 2)
	for i in range(TABS.size()):
		var tb = Button.new()
		tb.text = TABS[i]
		tb.flat = true
		tb.focus_mode = Control.FOCUS_NONE
		tb.rect_min_size = Vector2(120, 38)
		tb.add_font_override("font", G.font(15, true, 4))
		tb.connect("pressed", self, "_tab", [i])
		tabs.add_child(tb)
		tab_btns.append(tb)
	body.add_child(_pad(tabs, 14, 0, 14, 0))
	body.add_child(_sep())
	var sc = ScrollContainer.new()
	sc.rect_min_size = Vector2(0, 330)
	sc.scroll_horizontal_enabled = false
	var holder = VBoxContainer.new()
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_pad(holder, 22, 6, 22, 6))
	body.add_child(sc)
	# GAME
	var g = VBoxContainer.new()
	g.add_child(_row("Mouse sensitivity", _slider(0.2, 3.0, 0.1, G.s.sens, funcref(self, "_s_sens"), "%.1f")[0]))
	g.add_child(_row("Invert Y", _toggle(G.s.invert, funcref(self, "_s_invert"))))
	g.add_child(_row("Start in first person", _toggle(G.s.fp, funcref(self, "_s_fp"))))
	# CONTROLS
	var c = VBoxContainer.new()
	for act in G.ACTIONS:
		var kb = _btn(G.key_name(act[0]), "", 170, 30, 14)
		kb.connect("pressed", self, "_listen", [act[0]])
		key_btns[act[0]] = kb
		c.add_child(_row(act[1], kb))
	var rd = _btn("Reset keys", "ghost", 170, 30, 14)
	rd.connect("pressed", self, "_reset_keys")
	c.add_child(_row("Defaults", rd))
	c.add_child(_lbl("CLICK A KEY, THEN PRESS THE NEW ONE  ·  ESC CANCELS  ·  ARROW KEYS ALWAYS MOVE", 12, Color("6b6259"), false, 2))
	# VIDEO
	video_box = VBoxContainer.new()
	_fill_video()
	# AUDIO
	var au = VBoxContainer.new()
	au.add_child(_row("Master volume", _slider(0.0, 1.0, 0.05, G.s.volume, funcref(self, "_s_vol"), "%.2f")[0]))
	tab_bodies = [g, c, video_box, au]
	for b2 in tab_bodies:
		holder.add_child(b2)
	body.add_child(_sep())
	var back = _btn("Back", "ghost", 150, 42, 14)
	back.connect("pressed", self, "_settings_back")
	body.add_child(_foot([back]))

func _cycle(options, idx, cb, w = 170):
	var b = _btn(str(options[idx]), "", w, 30, 14)
	b.set_meta("i", idx)
	b.connect("pressed", self, "_cycle_pressed", [b, options, cb])
	return b

func _cycle_pressed(b, options, cb):
	var i = (b.get_meta("i") + 1) % options.size()
	b.set_meta("i", i)
	b.text = str(options[i]).to_upper()
	cb.call_func(i)

func _fill_video():
	for ch in video_box.get_children():
		video_box.remove_child(ch)
		ch.queue_free()
	var qs = ["LOW", "MEDIUM", "HIGH", "ULTRA", "CUSTOM"]
	var qi = qs.find(G.s.quality)
	video_box.add_child(_row("Quality preset", _cycle(qs, max(qi, 0), funcref(self, "_s_quality"))))
	video_box.add_child(_row("Field of view", _slider(60, 100, 1, G.s.fov, funcref(self, "_s_fov"), "%d")[0]))
	video_box.add_child(_row("Render distance", _slider(60, 400, 10, G.s.view_dist, funcref(self, "_s_vd"), "%d")[0]))
	video_box.add_child(_row("Distance culling", _toggle(G.s.culling, funcref(self, "_s_cull"))))
	video_box.add_child(_row("Fog", _toggle(G.s.fog, funcref(self, "_s_fog"))))
	video_box.add_child(_row("Background rocks", _toggle(G.s.decor, funcref(self, "_s_decor"))))
	video_box.add_child(_row("Texture filtering (next run)", _toggle(G.s.filter, funcref(self, "_s_filter"))))
	video_box.add_child(_row("Anti-aliasing", _cycle(["OFF", "2X", "4X"], int(G.s.msaa), funcref(self, "_s_msaa"))))
	video_box.add_child(_row("Brightness", _slider(0.7, 1.4, 0.05, G.s.brightness, funcref(self, "_s_bright"), "%.2f")[0]))
	video_box.add_child(_row("VSync", _toggle(G.s.vsync, funcref(self, "_s_vsync"))))
	var caps = [0, 30, 60, 120, 144]
	var ci = max(caps.find(int(G.s.fps_cap)), 0)
	var cb2 = _cycle(["UNLIMITED", "30", "60", "120", "144"], ci, funcref(self, "_s_cap"))
	video_box.add_child(_row("FPS limit", cb2))
	if not OS.has_feature("web"):
		video_box.add_child(_row("Fullscreen", _toggle(G.s.fullscreen, funcref(self, "_s_full"))))
	video_box.add_child(_row("Show FPS", _toggle(G.s.fps, funcref(self, "_s_fps"))))

func _tab(i):
	listening = ""
	for k in range(tab_bodies.size()):
		tab_bodies[k].visible = (k == i)
		var on = (k == i)
		tab_btns[k].add_color_override("font_color", Color("e8dccf") if on else Color("7b7269"))
		tab_btns[k].add_color_override("font_color_hover", Color("e8dccf"))
		tab_btns[k].add_color_override("font_color_pressed", Color("e8dccf"))
	G.sfx("click")

func _listen(action):
	listening = action
	for k in key_btns.keys():
		key_btns[k].text = G.key_name(k)
	key_btns[action].text = "PRESS A KEY..."

func _reset_keys():
	G.s.keys = G.DEFAULT_KEYS.duplicate()
	listening = ""
	for k in key_btns.keys():
		key_btns[k].text = G.key_name(k)

func _s_sens(v):
	G.s.sens = v
func _s_invert(v):
	G.s.invert = v
func _s_fp(v):
	G.s.fp = v
func _s_fov(v):
	G.s.fov = v
func _s_full(v):
	G.s.fullscreen = v
	G.apply_settings()
func _s_fps(v):
	G.s.fps = v
func _s_vol(v):
	G.s.volume = v
	G.apply_settings()
func _s_quality(i):
	var names = ["LOW", "MEDIUM", "HIGH", "ULTRA", "CUSTOM"]
	G.s.quality = names[i]
	if QUALITY.has(names[i]):
		for k in QUALITY[names[i]].keys():
			G.s[k] = QUALITY[names[i]][k]
		_fill_video()
func _custom_q():
	G.s.quality = "CUSTOM"
func _s_vd(v):
	G.s.view_dist = v
	_custom_q()
func _s_cull(v):
	G.s.culling = v
	_custom_q()
func _s_fog(v):
	G.s.fog = v
	_custom_q()
func _s_decor(v):
	G.s.decor = v
	_custom_q()
func _s_filter(v):
	G.s.filter = v
	_custom_q()
func _s_msaa(i):
	G.s.msaa = i
	G.apply_graphics(get_tree().root)
	_custom_q()
func _s_bright(v):
	G.s.brightness = v
func _s_vsync(v):
	G.s.vsync = v
	G.apply_graphics(get_tree().root)
func _s_cap(i):
	G.s.fps_cap = [0, 30, 60, 120, 144][i]
	G.apply_graphics(get_tree().root)

func _settings_back():
	listening = ""
	G.save_settings()
	if settings_from == "menu":
		go("menu", true)
	else:
		fade_to("pause")

# ---------- pause / win ----------
func _build_pause():
	var s = _screen(true)
	screens["pause"] = s
	var v = _center(s)
	var t = _lbl("PAUSED", 56, G.CREAM, true, 12)
	v.add_child(t)
	v.add_child(_rule())
	var rb = _btn("Resume", "primary")
	rb.connect("pressed", self, "emit_signal", ["resume"])
	var rs = _btn("Restart course")
	rs.connect("pressed", self, "emit_signal", ["restart"])
	var st = _btn("Settings")
	st.connect("pressed", self, "_pause_settings")
	var qm = _btn("Quit to menu", "ghost", 220, 40, 14)
	qm.connect("pressed", self, "emit_signal", ["quit_menu"])
	for b in [rb, rs, st, qm]:
		v.add_child(b)

func _pause_settings():
	settings_from = "pause"
	fade_to("settings")
	_tab(0)

func show_pause():
	fade_to("pause")

func _build_win():
	var s = _screen(true)
	screens["win"] = s
	var v = _center(s)
	var pp = _panel(560)
	v.add_child(pp[0])
	var body = pp[1]
	var title = _lbl("COURSE COMPLETE", 40, Color("f2e9e0"), true, 8)
	win_labels["title"] = title
	body.add_child(_pad(title, 20, 22, 20, 4))
	var sub = _lbl("", 14, G.GOLD, false, 5)
	win_labels["sub"] = sub
	body.add_child(sub)
	body.add_child(_pad(_rule(), 0, 0, 0, 0))
	var hb = HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGN_CENTER
	hb.add_constant_override("separation", 14)
	for k in ["time", "falls", "seed"]:
		var pc = PanelContainer.new()
		pc.add_stylebox_override("panel", G.sbox(Color(0.08, 0.07, 0.085, 0.75), Color("322b32")))
		pc.rect_min_size = Vector2(150, 0)
		var vb = VBoxContainer.new()
		vb.add_constant_override("separation", -2)
		var val = _lbl("-", 26, Color("e6d9cc"), true, 1)
		vb.add_child(val)
		var cap2 = _lbl(k.to_upper(), 11, Color("7d746b"), false, 4)
		vb.add_child(cap2)
		pc.add_child(_pad(vb, 10, 8, 10, 8))
		hb.add_child(pc)
		win_labels[k] = val
		win_labels[k + "_cap"] = cap2
	body.add_child(_pad(hb, 20, 6, 20, 16))
	var b1 = _btn("New course", "primary", 150, 44, 14)
	b1.connect("pressed", self, "emit_signal", ["new_course"])
	var b2 = _btn("Retry seed", "", 150, 44, 14)
	b2.connect("pressed", self, "emit_signal", ["retry_seed"])
	var b3 = _btn("Menu", "ghost", 120, 44, 14)
	b3.connect("pressed", self, "emit_signal", ["quit_menu"])
	var h2 = HBoxContainer.new()
	h2.alignment = BoxContainer.ALIGN_CENTER
	h2.add_constant_override("separation", 10)
	h2.add_child(b1)
	h2.add_child(b2)
	h2.add_child(b3)
	body.add_child(_pad(h2, 20, 4, 20, 22))

func show_win(t, falls, newbest, name, seed_v):
	win_labels.title.text = "COURSE COMPLETE"
	win_labels.time_cap.text = "TIME"
	win_labels.sub.text = ("NEW BEST TIME  ·  " if newbest else "") + name
	win_labels.time.text = G.fmt_time(t)
	win_labels.falls.text = str(falls)
	win_labels.seed.text = str(seed_v)
	var sc = screens["win"]
	fade_to("win")
	var pnl = sc.get_child(1).get_child(0)
	pnl.rect_pivot_offset = pnl.rect_size / 2
	pnl.rect_scale = Vector2(0.9, 0.9)
	G.anim(pnl, "rect_scale", Vector2(1, 1), 0.45, Tween.TRANS_BACK, Tween.EASE_OUT)

func show_over(score_v, falls, newbest, seed_v):
	win_labels.title.text = "CAUGHT!"
	win_labels.sub.text = ("NEW BEST SCORE  ·  " if newbest else "") + "ENDLESS"
	win_labels.time.text = str(score_v)
	win_labels.time_cap.text = "PLATFORMS"
	win_labels.falls.text = str(falls)
	win_labels.seed.text = str(seed_v)
	var sc = screens["win"]
	fade_to("win")
	var pnl = sc.get_child(1).get_child(0)
	pnl.rect_pivot_offset = pnl.rect_size / 2
	pnl.rect_scale = Vector2(0.9, 0.9)
	G.anim(pnl, "rect_scale", Vector2(1, 1), 0.45, Tween.TRANS_BACK, Tween.EASE_OUT)

# ---------- HUD ----------
func _card():
	var p = PanelContainer.new()
	p.add_stylebox_override("panel", G.sbox(Color(0.07, 0.06, 0.07, 0.68), Color(1, 1, 1, 0.07), 1, 14, Color(0, 0, 0, 0.4)))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p

func _build_hud():
	hud = Control.new()
	hud.set_anchors_and_margins_preset(Control.PRESET_WIDE)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.visible = false
	root.add_child(hud)
	var c1 = _card()
	c1.rect_position = Vector2(16, 16)
	var v1 = VBoxContainer.new()
	v1.add_constant_override("separation", -2)
	v1.add_child(_lbl("TIME", 11, Color("8b8178"), false, 5, Label.ALIGN_LEFT))
	time_lbl = _lbl("00:00.00", 30, Color("e4d9cd"), true, 1, Label.ALIGN_LEFT)
	v1.add_child(time_lbl)
	falls_lbl = _lbl("FALLS 0", 12, Color("b9a06a"), false, 3, Label.ALIGN_LEFT)
	v1.add_child(falls_lbl)
	c1.add_child(_pad(v1, 14, 8, 24, 9))
	hud.add_child(c1)
	var c2 = _card()
	c2.set_anchors_and_margins_preset(Control.PRESET_TOP_RIGHT)
	c2.margin_left = -230
	c2.margin_right = -16
	c2.margin_top = 16
	c2.margin_bottom = 90
	var v2 = VBoxContainer.new()
	v2.add_constant_override("separation", 2)
	v2.add_child(_lbl("CHECKPOINT", 11, Color("8b8178"), false, 5, Label.ALIGN_RIGHT))
	cp_lbl = _lbl("-", 24, Color("e4d9cd"), true, 1, Label.ALIGN_RIGHT)
	v2.add_child(cp_lbl)
	prog_bar = ProgressBar.new()
	prog_bar.max_value = 1.0
	prog_bar.step = 0.001
	prog_bar.percent_visible = false
	prog_bar.rect_min_size = Vector2(190, 5)
	prog_bar.add_stylebox_override("bg", G.sbox(Color(0, 0, 0, 0.6), Color("332c33")))
	prog_bar.add_stylebox_override("fg", G.sbox(Color("7db35c")))
	v2.add_child(prog_bar)
	c2.add_child(_pad(v2, 14, 8, 14, 10))
	hud.add_child(c2)
	toast_lbl = _lbl("", 54, G.CREAM, true, 10)
	toast_lbl.set_anchors_and_margins_preset(Control.PRESET_CENTER_TOP)
	toast_lbl.margin_left = -500
	toast_lbl.margin_right = 500
	toast_lbl.margin_top = 150
	toast_lbl.margin_bottom = 230
	toast_lbl.modulate.a = 0.0
	hud.add_child(toast_lbl)
	flash = ColorRect.new()
	flash.set_anchors_and_margins_preset(Control.PRESET_WIDE)
	flash.color = Color(0.7, 0.05, 0.05, 1)
	flash.modulate.a = 0.0
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(flash)
	fps_lbl = _lbl("", 13, Color("8b8178"), false, 2, Label.ALIGN_RIGHT)
	fps_lbl.set_anchors_and_margins_preset(Control.PRESET_BOTTOM_RIGHT)
	fps_lbl.margin_left = -140
	fps_lbl.margin_top = -28
	fps_lbl.margin_right = -16
	hud.add_child(fps_lbl)
	# health bar (top-left, under the time card)
	hp_card = _card()
	hp_card.set_anchors_and_margins_preset(Control.PRESET_CENTER_BOTTOM)
	hp_card.margin_left = -190
	hp_card.margin_right = 190
	hp_card.margin_top = -104
	hp_card.margin_bottom = -62
	var vh = VBoxContainer.new()
	vh.add_constant_override("separation", 2)
	hp_bar = ProgressBar.new()
	hp_bar.max_value = 100.0
	hp_bar.step = 0.1
	hp_bar.value = 100.0
	hp_bar.percent_visible = false
	hp_bar.rect_min_size = Vector2(320, 16)
	hp_bar.add_stylebox_override("bg", G.sbox(Color(0, 0, 0, 0.6), Color("332c33")))
	hp_bar.add_stylebox_override("fg", G.sbox(Color("2fbf3f")))
	vh.add_child(hp_bar)
	hp_lbl = _lbl("100%", 14, Color("e8e8ea"), true, 2)
	vh.add_child(hp_lbl)
	hp_card.add_child(_pad(vh, 10, 6, 10, 7))
	hud.add_child(hp_card)
	# stage / lives / studs (top-left, under the health card)
	var c3 = _card()
	c3.set_anchors_and_margins_preset(Control.PRESET_BOTTOM_LEFT)
	c3.margin_left = 16
	c3.margin_right = 250
	c3.margin_top = -96
	c3.margin_bottom = -16
	var v3 = VBoxContainer.new()
	v3.add_constant_override("separation", -4)
	lvl_lbl = _lbl("STAGE 1", 30, Color("ffffff"), true, 1, Label.ALIGN_LEFT)
	v3.add_child(lvl_lbl)
	best_lbl = _lbl("HIGH SCORE 0", 12, Color("c8c8cc"), false, 2, Label.ALIGN_LEFT)
	v3.add_child(best_lbl)
	c3.add_child(_pad(v3, 16, 6, 18, 8))
	hud.add_child(c3)
	studs_card = _card()
	studs_card.set_anchors_and_margins_preset(Control.PRESET_BOTTOM_RIGHT)
	studs_card.margin_left = -190
	studs_card.margin_right = -16
	studs_card.margin_top = -74
	studs_card.margin_bottom = -16
	studs_lbl = _lbl("0", 26, Color("f2c14e"), true, 1, Label.ALIGN_RIGHT)
	studs_card.add_child(_pad(studs_lbl, 18, 6, 16, 8))
	hud.add_child(studs_card)
	# event banner (top center, under the chaser card)
	evt_card = _card()
	evt_card.set_anchors_and_margins_preset(Control.PRESET_CENTER_TOP)
	evt_card.margin_left = -230
	evt_card.margin_right = 230
	evt_card.margin_top = 80
	evt_card.margin_bottom = 148
	var ve = VBoxContainer.new()
	ve.add_constant_override("separation", 0)
	evt_name = _lbl("", 22, Color("ffb347"), true, 4)
	ve.add_child(evt_name)
	evt_text = _lbl("", 13, Color("cfc6bd"), false, 2)
	ve.add_child(evt_text)
	evt_card.add_child(_pad(ve, 18, 8, 18, 10))
	evt_card.modulate.a = 0.0
	hud.add_child(evt_card)
	# stamina bar (bottom center)
	stam_card = _card()
	stam_card.set_anchors_and_margins_preset(Control.PRESET_CENTER_BOTTOM)
	stam_card.margin_left = -140
	stam_card.margin_right = 140
	stam_card.margin_top = -54
	stam_card.margin_bottom = -16
	var vs = VBoxContainer.new()
	vs.add_constant_override("separation", 2)
	stam_bar = ProgressBar.new()
	stam_bar.max_value = 100.0
	stam_bar.step = 0.1
	stam_bar.value = 100.0
	stam_bar.percent_visible = false
	stam_bar.rect_min_size = Vector2(250, 7)
	stam_bar.add_stylebox_override("bg", G.sbox(Color(0, 0, 0, 0.6), Color("332c33")))
	stam_bar.add_stylebox_override("fg", G.sbox(Color("5aa7e8")))
	vs.add_child(stam_bar)
	stam_card.add_child(_pad(vs, 10, 8, 10, 9))
	hud.add_child(stam_card)
	# npc countdown card (top center)
	npc_card = _card()
	npc_card.set_anchors_and_margins_preset(Control.PRESET_CENTER_TOP)
	npc_card.margin_left = -150
	npc_card.margin_right = 150
	npc_card.margin_top = 16
	npc_card.margin_bottom = 70
	var vn = VBoxContainer.new()
	vn.add_constant_override("separation", -2)
	npc_lbl = _lbl("NPC IN 0:00", 20, Color("e4d9cd"), true, 2)
	vn.add_child(npc_lbl)
	npc_card.add_child(_pad(vn, 16, 6, 16, 8))
	npc_card.visible = false
	hud.add_child(npc_card)

func show_hud(total_cps, npc_on = false, endless = false):
	hud.visible = true
	cp_lbl.text = "0 / %d" % total_cps if total_cps > 0 else "OFF"
	time_lbl.text = "00:00.00"
	falls_lbl.text = "FALLS 0"
	prog_bar.value = 0
	hp_bar.value = 100.0
	hp_lbl.text = "100%"
	stam_bar.value = 100.0
	stam_card.modulate.a = 0.0
	npc_card.visible = npc_on
	lvl_lbl.text = "STAGE 1"
	best_lbl.text = "HIGH SCORE 0"
	studs_lbl.text = "0"
	evt_card.modulate.a = 0.0
	if endless:
		cp_lbl.text = "SCORE 0"
	toast("READY", Color("d8cfc4"))

func hud_stats(level, lives, studs, best = 0):
	lvl_lbl.text = "STAGE %d" % level
	best_lbl.text = "HIGH SCORE %d" % max(best, level)
	hud_lives = lives
	if lives <= 1:
		hp_lbl.add_color_override("font_color", Color("ff6a55"))
	elif lives <= 2:
		hp_lbl.add_color_override("font_color", Color("ffb347"))
	else:
		hp_lbl.add_color_override("font_color", Color("e8e8ea"))
	studs_lbl.text = str(studs)

func event_card(name, text):
	evt_name.text = name
	evt_text.text = text
	evt_card.modulate.a = 0.0
	G.anim(evt_card, "modulate:a", 1.0, 0.25)
	G.anim(evt_card, "modulate:a", 0.0, 0.6, Tween.TRANS_CUBIC, Tween.EASE_IN, 4.0, 1.0)

func hud_vitals(hp, stamina, sliding):
	hp_bar.value = hp
	hp_lbl.text = "%d%%    x%d" % [int(round(hp)), hud_lives]
	stam_bar.value = stamina
	var want_a = 1.0 if (sliding or stamina < 99.9) else 0.0
	if abs(stam_card.modulate.a - want_a) > 0.02:
		stam_card.modulate.a = lerp(stam_card.modulate.a, want_a, 0.2)

func npc_update(state, t):
	if not npc_card.visible:
		return
	if state == "wait":
		npc_lbl.text = "CHASE IN %d:%02d" % [int(t) / 60, int(t) % 60]
		npc_lbl.add_color_override("font_color", Color("e4d9cd"))
	elif state == "rush":
		npc_lbl.text = "IT'S COMING!"
		npc_lbl.add_color_override("font_color", Color("ff6a55"))
	else:
		npc_lbl.text = ""

func toast(text, col = null):
	toast_lbl.text = text
	toast_lbl.add_color_override("font_color", col if col != null else G.CREAM)
	toast_lbl.rect_pivot_offset = Vector2(500, 40)
	toast_lbl.rect_scale = Vector2(1.35, 1.35)
	toast_lbl.modulate.a = 0.0
	G.anim(toast_lbl, "modulate:a", 1.0, 0.18)
	G.anim(toast_lbl, "rect_scale", Vector2(1, 1), 0.3, Tween.TRANS_BACK, Tween.EASE_OUT)
	G.anim(toast_lbl, "modulate:a", 0.0, 0.5, Tween.TRANS_CUBIC, Tween.EASE_IN, 1.3, 1.0)

func flash_red():
	flash.modulate.a = 0.55
	G.anim(flash, "modulate:a", 0.0, 0.6)

func hud_update(t, falls, prog, cp, total, endless = false, score_v = 0):
	time_lbl.text = G.fmt_time(t)
	falls_lbl.text = "FALLS %d" % falls
	prog_bar.value = prog
	if endless:
		cp_lbl.text = "SCORE %d" % score_v
	elif total > 0:
		cp_lbl.text = "%d / %d" % [cp, total]
	if G.s.fps:
		fps_lbl.text = "%d FPS" % Engine.get_frames_per_second()
	else:
		fps_lbl.text = ""

func _process(delta):
	if preview_pivot and cur == "diff":
		preview_pivot.rotation.y += delta * 0.35
		preview_pivot.rotation.y = fmod(preview_pivot.rotation.y, TAU)

func _input(ev):
	if listening != "" and ev is InputEventKey and ev.pressed and not ev.echo:
		get_tree().set_input_as_handled()
		if ev.scancode != KEY_ESCAPE:
			for k in G.s.keys.keys():
				if G.s.keys[k] == ev.scancode and k != listening:
					G.s.keys[k] = G.s.keys[listening]
			G.s.keys[listening] = ev.scancode
		listening = ""
		for k in key_btns.keys():
			key_btns[k].text = G.key_name(k)
		return
	if cur == "diff" and ev is InputEventKey and ev.pressed and not ev.echo:
		if ev.scancode == KEY_LEFT:
			_step(-1)
		elif ev.scancode == KEY_RIGHT:
			_step(1)
		elif ev.scancode == KEY_ESCAPE:
			_diff_back()
