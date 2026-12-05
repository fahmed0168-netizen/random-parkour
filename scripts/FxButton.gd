extends Button
class_name FxButton
# Button styled like THE MAZE menu: sheen sweep on hover, lift, glow, press squish.

var kind = ""
var sheen
var tw

func setup(txt, k = "", w = 300, h = 48, fsize = 17):
	kind = k
	text = txt.to_upper()
	focus_mode = Control.FOCUS_NONE
	rect_min_size = Vector2(w, h)
	rect_clip_content = true
	add_font_override("font", G.font(fsize, true, 4))
	var base = Color(0.13, 0.115, 0.14, 0.92)
	var border = Color("3b343c")
	var col = G.TEXT
	if k == "primary":
		base = Color(0.3, 0.09, 0.07, 0.95)
		border = Color("7d2a22")
		col = Color("f3e7dd")
	elif k == "ghost":
		col = G.DIM
	add_color_override("font_color", col)
	add_color_override("font_color_hover", Color(1, 1, 1))
	add_color_override("font_color_pressed", Color(1, 1, 1))
	add_stylebox_override("normal", G.sbox(base, border))
	add_stylebox_override("hover", G.sbox(base.lightened(0.05), Color("8f2a24"), 1, 14, Color(0.67, 0.14, 0.12, 0.28)))
	add_stylebox_override("pressed", G.sbox(base.darkened(0.2), Color("8f2a24")))
	add_stylebox_override("focus", G.sbox(Color(0, 0, 0, 0)))
	var grad = Gradient.new()
	grad.offsets = PoolRealArray([0.0, 0.5, 1.0])
	grad.colors = PoolColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.14), Color(1, 1, 1, 0)])
	var gt = GradientTexture.new()
	gt.gradient = grad
	sheen = TextureRect.new()
	sheen.texture = gt
	sheen.expand = true
	sheen.stretch_mode = TextureRect.STRETCH_SCALE
	sheen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheen.rect_size = Vector2(w * 0.45, h)
	sheen.rect_position = Vector2(-w * 0.6, 0)
	add_child(sheen)
	connect("mouse_entered", self, "_hover")
	connect("mouse_exited", self, "_unhover")
	connect("button_down", self, "_down")
	connect("button_up", self, "_up")
	connect("pressed", self, "_pressed_sfx")
	connect("resized", self, "_pivot")
	_pivot()
	return self

func _pivot():
	rect_pivot_offset = rect_size / 2
	if sheen:
		sheen.rect_size = Vector2(rect_size.x * 0.45, rect_size.y)

func _tw():
	if tw == null:
		tw = Tween.new()
		add_child(tw)
	tw.stop_all()
	tw.remove_all()
	return tw

func _hover():
	if disabled:
		return
	G.sfx("hover")
	var t = _tw()
	t.interpolate_property(sheen, "rect_position:x", -rect_size.x * 0.6, rect_size.x * 1.2, 0.45, Tween.TRANS_SINE, Tween.EASE_IN_OUT)
	t.interpolate_property(self, "rect_scale", rect_scale, Vector2(1.03, 1.03), 0.16, Tween.TRANS_BACK, Tween.EASE_OUT)
	t.start()

func _unhover():
	var t = _tw()
	t.interpolate_property(self, "rect_scale", rect_scale, Vector2(1, 1), 0.16, Tween.TRANS_CUBIC, Tween.EASE_OUT)
	t.start()

func _down():
	var t = _tw()
	t.interpolate_property(self, "rect_scale", rect_scale, Vector2(0.985, 0.985), 0.06)
	t.start()

func _up():
	var t = _tw()
	var hov = get_global_rect().has_point(get_global_mouse_position())
	t.interpolate_property(self, "rect_scale", rect_scale, Vector2(1.03, 1.03) if hov else Vector2(1, 1), 0.1)
	t.start()

func _pressed_sfx():
	G.sfx("click")
