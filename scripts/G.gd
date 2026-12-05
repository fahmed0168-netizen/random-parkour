extends Node
# Global helpers: settings, fonts, styles, synthesized sounds, level table.

const VERSION = "1.0.0"
const RED = Color("c0392b")
const GOLD = Color("c9a24a")
const TEXT = Color("cfc6bd")
const DIM = Color("8e857c")
const CREAM = Color("efe6dd")

const LEVELS = [
	{"id": "easy", "name": "EASY", "tag": "WARM UP", "diff": 2.0, "count": 25, "cps": 4, "moving": false, "crumble": false, "color": Color("5fb3a3")},
	{"id": "medium", "name": "MEDIUM", "tag": "KEEP YOUR BALANCE", "diff": 5.0, "count": 40, "cps": 3, "moving": true, "crumble": true, "color": Color("d9a441")},
	{"id": "hard", "name": "HARD", "tag": "NO MERCY", "diff": 9.0, "count": 60, "cps": 2, "moving": true, "crumble": true, "color": Color("d0524a")},
	{"id": "custom", "name": "CUSTOM", "tag": "BUILD YOUR OWN", "diff": 5.0, "count": 40, "cps": 3, "moving": true, "crumble": true, "color": Color("8e7cc3")},
]

var s = {
	"sens": 1.0, "fov": 75.0, "invert": false, "volume": 0.8, "fullscreen": false, "fps": false,
	"bests": {},
	"custom": {"cp_on": true, "cps": 3, "count": 40, "diff": 5.0, "moving": true, "crumble": true, "seed": ""},
}
var fonts = {}
var sounds = {}
var players = []
var grid_tex = null
var rng = RandomNumberGenerator.new()

func _ready():
	rng.randomize()
	load_settings()
	apply_settings()
	_build_sounds()
	for i in range(6):
		var p = AudioStreamPlayer.new()
		add_child(p)
		players.append(p)

# ---------- settings ----------
func load_settings():
	var cf = ConfigFile.new()
	if cf.load("user://settings.cfg") != OK:
		return
	for k in s.keys():
		if cf.has_section_key("s", k):
			var v = cf.get_value("s", k)
			if typeof(v) == typeof(s[k]):
				if typeof(v) == TYPE_DICTIONARY:
					for kk in v.keys():
						s[k][kk] = v[kk]
				else:
					s[k] = v

func save_settings():
	var cf = ConfigFile.new()
	for k in s.keys():
		cf.set_value("s", k, s[k])
	cf.save("user://settings.cfg")

func apply_settings():
	AudioServer.set_bus_volume_db(0, linear2db(max(0.0001, s.volume)))
	if not OS.has_feature("web"):
		OS.window_fullscreen = s.fullscreen

func best_time(id):
	return s.bests.get(id, -1.0)

func set_best(id, t):
	var b = best_time(id)
	if b < 0 or t < b:
		s.bests[id] = t
		save_settings()
		return true
	return false

func fmt_time(t):
	if t < 0:
		return "--:--.--"
	var m = int(t / 60.0)
	var sec = t - m * 60
	return "%02d:%05.2f" % [m, sec]

# ---------- fonts ----------
func font(size, bold = true, spacing = 0):
	var key = "%d_%s_%d" % [size, str(bold), spacing]
	if fonts.has(key):
		return fonts[key]
	var f = DynamicFont.new()
	var data = DynamicFontData.new()
	data.font_path = "res://fonts/Rajdhani-Bold.ttf" if bold else "res://fonts/Rajdhani-Medium.ttf"
	f.font_data = data
	f.size = size
	f.extra_spacing_char = spacing
	fonts[key] = f
	return f

# ---------- styles ----------
func sbox(bg, border = Color(0, 0, 0, 0), bw = 1, shadow = 0, shadow_col = Color(0, 0, 0, 0)):
	var b = StyleBoxFlat.new()
	b.bg_color = bg
	b.border_color = border
	b.set_border_width_all(bw)
	b.shadow_size = shadow
	b.shadow_color = shadow_col
	return b

func grid_texture():
	if grid_tex:
		return grid_tex
	var img = Image.new()
	img.create(64, 64, false, Image.FORMAT_RGB8)
	img.lock()
	for y in range(64):
		for x in range(64):
			var c = Color(1, 1, 1)
			var edge = min(min(x, 63 - x), min(y, 63 - y))
			if edge < 2:
				c = Color(0.62, 0.62, 0.66)
			elif edge < 3:
				c = Color(0.88, 0.88, 0.9)
			else:
				var n = 0.94 + 0.06 * float((x * 7 + y * 13) % 5) / 4.0
				c = Color(n, n, n)
			img.set_pixel(x, y, c)
	img.unlock()
	img.generate_mipmaps()
	var t = ImageTexture.new()
	t.create_from_image(img, Texture.FLAG_REPEAT | Texture.FLAG_FILTER | Texture.FLAG_MIPMAPS)
	grid_tex = t
	return t

# ---------- sound ----------
func _tone(f0, f1, dur, vol, kind = 0):
	var rate = 22050
	var n = int(rate * dur)
	var data = PoolByteArray()
	var phase = 0.0
	for i in range(n):
		var t = float(i) / n
		var f = lerp(f0, f1, t)
		phase += f / rate
		var v = 0.0
		if kind == 0:
			v = sin(phase * TAU)
		elif kind == 1:
			v = 1.0 if fmod(phase, 1.0) < 0.5 else -1.0
			v *= 0.5
		else:
			v = rand_range(-1, 1)
		var env = min(1.0, t * 30.0) * pow(1.0 - t, 1.6)
		var iv = int(clamp(v * env * vol, -1, 1) * 32000)
		data.append(iv & 0xff)
		data.append((iv >> 8) & 0xff)
	var st = AudioStreamSample.new()
	st.format = AudioStreamSample.FORMAT_16_BITS
	st.mix_rate = rate
	st.stereo = false
	st.data = data
	return st

func _build_sounds():
	sounds["click"] = _tone(520, 380, 0.07, 0.5, 1)
	sounds["hover"] = _tone(900, 1000, 0.04, 0.18, 0)
	sounds["jump"] = _tone(260, 520, 0.14, 0.45, 0)
	sounds["land"] = _tone(140, 70, 0.09, 0.5, 2)
	sounds["cp"] = _tone(660, 990, 0.35, 0.5, 0)
	sounds["fall"] = _tone(400, 60, 0.45, 0.5, 1)
	sounds["win"] = _tone(520, 1040, 0.7, 0.5, 0)
	sounds["crumble"] = _tone(180, 90, 0.25, 0.4, 2)
	sounds["swap"] = _tone(300, 600, 0.1, 0.35, 0)

func sfx(name):
	if not sounds.has(name):
		return
	for p in players:
		if not p.playing:
			p.stream = sounds[name]
			p.play()
			return

# ---------- tween helper (Godot 3) ----------
func anim(node, prop, to, dur, trans = Tween.TRANS_CUBIC, ease_t = Tween.EASE_OUT, delay = 0.0, from = null):
	var t = Tween.new()
	node.add_child(t)
	var f = from if from != null else node.get_indexed(prop)
	t.interpolate_property(node, prop, f, to, dur, trans, ease_t, delay)
	t.connect("tween_all_completed", t, "queue_free")
	t.start()
	return t
