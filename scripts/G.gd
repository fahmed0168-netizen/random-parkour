extends Node
# Global helpers: settings, fonts, styles, synthesized sounds, level table.

const VERSION = "1.3.1"
const RED = Color("c0392b")
const GOLD = Color("c9a24a")
const TEXT = Color("cfc6bd")
const DIM = Color("8e857c")
const CREAM = Color("efe6dd")

const LEVELS = [
	{"id": "easy", "name": "EASY", "tag": "WARM UP", "diff": 2.0, "count": 25, "levels": 4, "cps": 4, "moving": false, "crumble": false, "color": Color("5fb3a3")},
	{"id": "medium", "name": "MEDIUM", "tag": "KEEP YOUR BALANCE", "diff": 5.0, "count": 40, "levels": 7, "cps": 3, "moving": true, "crumble": true, "color": Color("d9a441")},
	{"id": "hard", "name": "HARD", "tag": "NO MERCY", "diff": 9.0, "count": 60, "levels": 10, "cps": 2, "moving": true, "crumble": true, "color": Color("d0524a")},
	{"id": "custom", "name": "CUSTOM", "tag": "BUILD YOUR OWN", "diff": 5.0, "count": 40, "cps": 3, "moving": true, "crumble": true, "color": Color("8e7cc3")},
	{"id": "endless", "name": "ENDLESS", "tag": "HOW FAR CAN YOU GO", "diff": 3.0, "count": 30, "levels": 0, "cps": 1, "moving": true, "crumble": true, "color": Color("e07b39")},
]

var s = {
	"sens": 1.0, "fov": 75.0, "invert": false, "volume": 0.8, "fullscreen": false, "fps": false,
	"bests": {},
	"scores": {},
	"npc": {"easy": false, "medium": false, "hard": false, "custom": false, "endless": false},
	"keys": {"fwd": KEY_W, "back": KEY_S, "left": KEY_A, "right": KEY_D, "jump": KEY_SPACE, "slide": KEY_SHIFT, "crouch": KEY_C, "respawn": KEY_R, "view": KEY_V},
	"fp": false, "vsync": true, "fps_cap": 0, "view_dist": 250.0, "culling": true,
	"fog": true, "msaa": 0, "brightness": 1.0, "decor": true, "filter": true, "quality": "HIGH",
	"custom": {"cp_on": true, "cps": 3, "count": 40, "diff": 5.0, "moving": true, "crumble": true, "seed": "", "hazards": true, "npc": false},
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
	apply_graphics(get_tree().root)
	_build_sounds()
	for i in range(10):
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

func best_score(id):
	return int(s.scores.get(id, 0))

func set_best_score(id, sc):
	if sc > best_score(id):
		s.scores[id] = int(sc)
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
const SND = ["step0", "step1", "step2", "csstep", "jump", "land", "landh", "cp", "fall", "respawn", "win", "crumble", "click", "hover", "swap", "crouch", "toggle", "hurt", "siren", "honk", "bonk", "whoosh"]
const ACTIONS = [["fwd", "Move forward"], ["back", "Move back"], ["left", "Move left"], ["right", "Move right"], ["jump", "Jump"], ["slide", "Slide"], ["crouch", "Crouch"], ["respawn", "Respawn"], ["view", "Switch camera"]]
const DEFAULT_KEYS = {"fwd": KEY_W, "back": KEY_S, "left": KEY_A, "right": KEY_D, "jump": KEY_SPACE, "slide": KEY_SHIFT, "crouch": KEY_C, "respawn": KEY_R, "view": KEY_V}
var tex_cache = {}

func key_down(action):
	var k = s.keys[action]
	if action == "fwd" and Input.is_key_pressed(KEY_UP):
		return true
	if action == "back" and Input.is_key_pressed(KEY_DOWN):
		return true
	if action == "left" and Input.is_key_pressed(KEY_LEFT):
		return true
	if action == "right" and Input.is_key_pressed(KEY_RIGHT):
		return true
	return Input.is_key_pressed(k)

func key_name(action):
	return OS.get_scancode_string(s.keys[action]).to_upper()

func tex(name):
	if tex_cache.has(name):
		return tex_cache[name]
	var img = Image.new()
	if img.load("res://textures/%s.png" % name) != OK:
		return grid_texture()
	var t = ImageTexture.new()
	var fl = Texture.FLAG_REPEAT | Texture.FLAG_MIPMAPS
	if s.filter:
		fl |= Texture.FLAG_FILTER
	t.create_from_image(img, fl)
	tex_cache[name] = t
	return t

func _build_sounds():
	for n in SND:
		var f = File.new()
		if f.open("res://sounds/%s.pcm" % n, File.READ) != OK:
			continue
		var data = f.get_buffer(f.get_len())
		f.close()
		var st = AudioStreamSample.new()
		st.format = AudioStreamSample.FORMAT_16_BITS
		st.mix_rate = 32000
		st.stereo = false
		st.data = data
		sounds[n] = st

func sfx(name, pitch = 1.0, vol_db = 0.0):
	if name == "step":
		name = "step%d" % (randi() % 3)
	if not sounds.has(name):
		return
	for p in players:
		if not p.playing:
			p.stream = sounds[name]
			p.pitch_scale = pitch
			p.volume_db = vol_db
			p.play()
			return

func apply_graphics(vp):
	OS.vsync_enabled = s.vsync
	Engine.target_fps = int(s.fps_cap)
	if vp:
		vp.msaa = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][clamp(int(s.msaa), 0, 2)]

# ---------- tween helper (Godot 3) ----------
func anim(node, prop, to, dur, trans = Tween.TRANS_CUBIC, ease_t = Tween.EASE_OUT, delay = 0.0, from = null):
	var t = Tween.new()
	node.add_child(t)
	var f = from if from != null else node.get_indexed(prop)
	t.interpolate_property(node, prop, f, to, dur, trans, ease_t, delay)
	t.connect("tween_all_completed", t, "queue_free")
	t.start()
	return t
