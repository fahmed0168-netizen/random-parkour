extends Spatial
# Builds the 3D world from a generated course and runs the run.
# v1.2: health (no instant kill from hazards), endless mode, NPC chaser, obby look.

signal checkpoint(idx, total)
signal finished(time, falls)
signal game_over(score, falls)
signal respawned(falls)
signal started
signal message(text)
signal hurt(amount)

const PlatformScript = preload("res://scripts/Platform.gd")
const PlayerScript = preload("res://scripts/Player.gd")
const NPC_TEX = ["npc_potato", "npc_cat", "npc_chick"]
const ENDLESS_AHEAD = 24
const ENDLESS_START = 30

var params = {}
var course = {}
var plats = []
var cp_list = []
var cp_flags = {}
var active_cp = -1
var elapsed = 0.0
var falls = 0
var running = false
var done = false
var yaw = 0.0
var pitch = -0.3
var cam_dist = 6.5
var player
var rig
var pivot
var cam
var mats = {}
var captured = true
var bot = false
var bot_idx = 0
var progress = 0.0
var env
var fp = false
var eye = 1.6
var cull_t = 0.0
var decor = []
var sunl
# v1.2
var hp = 100.0
var invuln = 0.0
var lava_t = 0.0
var endless = false
var gen_state = null
var gen_d0 = 0.0
var best_idx = 0
var score = 0
var npc_on = false
var npc_state = "off"  # off | wait | rush
var npc_t = 0.0
var npc_wave = 0
var npc_node = null
var npc_idx = 0
var npc_speed = 16.0
var npc_honk_t = 0.0
var base_fov = 75.0

func _ready():
	endless = params.get("id", "") == "endless"
	npc_on = params.get("npc", false)
	if endless:
		gen_state = Gen.new_state(params)
		gen_d0 = clamp((float(params.diff) - 1.0) / 9.0, 0.0, 1.0)
		for i in range(1, ENDLESS_START + 1):
			_endless_step(i)
		course = {"plats": gen_state.plats, "kill_y": gen_state.kill_y, "cps": cp_list, "seed": int(params.seed)}
	else:
		course = Gen.generate(params)
		cp_list = course.cps
	_build_env()
	_build_mats()
	_build_course()
	_build_decor()
	_build_player()
	_build_camera()
	var first = course.plats[1].pos - course.plats[0].pos
	yaw = atan2(-first.x, -first.z)
	base_fov = G.s.fov
	if npc_on:
		npc_state = "wait"
		npc_t = 45.0 if endless else (14.0 + float(params.count) * 0.45)

func _endless_d(i):
	return clamp(gen_d0 + float(i) * 0.0045, 0.0, 1.0)

func _endless_step(i):
	var is_cp = (i % 8 == 0)
	var item = Gen.step(gen_state, i, _endless_d(i), false, is_cp)
	if is_cp:
		cp_list.append(i)
	course_kill_update()
	return item

func course_kill_update():
	if course.has("kill_y"):
		course.kill_y = gen_state.kill_y

# ---------- world building ----------
func _build_env():
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky = ProceduralSky.new()
	sky.texture_size = ProceduralSky.TEXTURE_SIZE_256
	sky.sky_top_color = Color(0.22, 0.48, 0.95)
	sky.sky_horizon_color = Color(0.72, 0.86, 1.0)
	sky.sky_curve = 0.18
	sky.ground_bottom_color = Color(0.13, 0.16, 0.25)
	sky.ground_horizon_color = Color(0.65, 0.78, 0.92)
	sky.sun_energy = 0.9
	env.background_sky = sky
	env.ambient_light_color = Color(0.72, 0.74, 0.8)
	env.ambient_light_energy = 1.0
	env.ambient_light_sky_contribution = 0.4
	env.fog_enabled = true
	env.fog_color = Color(0.68, 0.8, 0.94)
	env.fog_depth_begin = 70.0
	env.fog_depth_end = 260.0
	var we = WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun = DirectionalLight.new()
	sun.rotation_degrees = Vector3(-52, -35, 0)
	sun.light_energy = 1.05
	sun.shadow_enabled = false
	add_child(sun)
	sunl = sun

func _mat(texname, col, emit = 0.0, scale = 0.5):
	var m = SpatialMaterial.new()
	m.albedo_color = col
	m.albedo_texture = G.tex(texname)
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(scale, scale, scale)
	m.roughness = 0.9
	m.flags_vertex_lighting = true
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy = emit
	return m

func _build_mats():
	mats["start"] = _mat("plastic", Color(0.92, 0.92, 0.95))
	mats["beam"] = _mat("plastic", Color("e07b39"))
	mats["moving"] = _mat("plastic", Color("5aa7e8"), 0.0, 0.35)
	mats["crumble"] = _mat("plastic", Color("e8d25a"))
	mats["checkpoint"] = _mat("plastic", Color("4fd08a"))
	mats["finish"] = _mat("plastic", G.GOLD, 0.25, 0.4)
	mats["lava"] = _mat("lava", Color(1, 1, 1), 0.0, 0.6)
	mats["lava"].emission_enabled = true
	mats["lava"].emission = Color(0.9, 0.25, 0.0)
	mats["lava"].emission_energy = 0.7
	var sm = _mat("plastic", Color("d02020"), 0.55, 0.5)
	mats["spinner"] = sm
	# per-platform bright colors for normal platforms (obby look)
	mats["_rng"] = RandomNumberGenerator.new()
	mats["_rng"].seed = int(course.seed) + 31

func _plat_mat(d, i):
	if d.type != "normal":
		return mats[d.type]
	var rng = mats["_rng"]
	var c = Color().from_hsv(rng.randf(), rng.randf_range(0.55, 0.8), 1.0)
	return _mat("plastic", c)

func _build_course():
	var items = course.plats
	for i in range(items.size()):
		_spawn_plat(i)
	for idx in cp_list:
		cp_flags[idx] = _make_flag(items[idx].pos, Color("c0392b"))
	if not endless:
		_make_finish(items[items.size() - 1])

func _spawn_plat(i):
	var d = course.plats[i]
	var p = KinematicBody.new()
	p.set_script(PlatformScript)
	p.setup(d, _plat_mat(d, i), mats["lava"], mats["spinner"])
	add_child(p)
	while plats.size() <= i:
		plats.append(null)
	plats[i] = p
	return p

func _make_flag(pos, col):
	var root = Spatial.new()
	root.translation = pos
	add_child(root)
	var pole = MeshInstance.new()
	var pm = CylinderMesh.new()
	pm.top_radius = 0.08
	pm.bottom_radius = 0.1
	pm.height = 3.4
	pm.radial_segments = 8
	pole.mesh = pm
	pole.translation = Vector3(2.4, 1.7, 2.4)
	var m = SpatialMaterial.new()
	m.albedo_color = Color("d8d2c8")
	pole.material_override = m
	root.add_child(pole)
	var flag = MeshInstance.new()
	var fm = CubeMesh.new()
	fm.size = Vector3(1.4, 0.8, 0.06)
	flag.mesh = fm
	flag.translation = Vector3(1.7, 3.0, 2.4)
	var fmat = SpatialMaterial.new()
	fmat.albedo_color = col
	fmat.emission_enabled = true
	fmat.emission = col
	fmat.emission_energy = 0.7
	flag.material_override = fmat
	root.add_child(flag)
	return fmat

func _make_finish(d):
	var root = Spatial.new()
	root.translation = d.pos
	add_child(root)
	var m = SpatialMaterial.new()
	m.albedo_color = G.GOLD
	m.emission_enabled = true
	m.emission = G.GOLD
	m.emission_energy = 0.8
	for sx in [-3.2, 3.2]:
		var pil = MeshInstance.new()
		var cm = CubeMesh.new()
		cm.size = Vector3(0.5, 5.0, 0.5)
		pil.mesh = cm
		pil.translation = Vector3(sx, 2.5, 0)
		pil.material_override = m
		root.add_child(pil)
	var top = MeshInstance.new()
	var tm = CubeMesh.new()
	tm.size = Vector3(7.0, 0.5, 0.5)
	top.mesh = tm
	top.translation = Vector3(0, 5.0, 0)
	top.material_override = m
	root.add_child(top)
	var beam = MeshInstance.new()
	var bm = CylinderMesh.new()
	bm.top_radius = 0.25
	bm.bottom_radius = 0.25
	bm.height = 120.0
	bm.radial_segments = 6
	beam.mesh = bm
	beam.translation = Vector3(0, 60, 0)
	var bmat = SpatialMaterial.new()
	bmat.flags_unshaded = true
	bmat.flags_transparent = true
	bmat.albedo_color = Color(1.0, 0.85, 0.4, 0.28)
	beam.material_override = bmat
	root.add_child(beam)

func _build_decor():
	var rng = RandomNumberGenerator.new()
	rng.seed = int(course.seed) + 7
	var m = SpatialMaterial.new()
	m.albedo_color = Color(0.75, 0.78, 0.85)
	m.albedo_texture = G.tex("rock")
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.08, 0.08, 0.08)
	m.flags_vertex_lighting = true
	var items = course.plats
	for i in range(70):
		var d = items[rng.randi() % items.size()]
		var mi = MeshInstance.new()
		var cm = CubeMesh.new()
		var s = rng.randf_range(3.0, 16.0)
		cm.size = Vector3(s, s * rng.randf_range(0.6, 2.0), s)
		mi.mesh = cm
		mi.material_override = m
		var ang = rng.randf() * TAU
		var dist = rng.randf_range(22.0, 70.0)
		mi.translation = d.pos + Vector3(cos(ang) * dist, rng.randf_range(-45.0, -14.0), sin(ang) * dist)
		mi.rotation = Vector3(rng.randf(), rng.randf() * TAU, rng.randf())
		add_child(mi)
		decor.append(mi)

func _build_player():
	player = KinematicBody.new()
	player.set_script(PlayerScript)
	add_child(player)
	player.translation = course.plats[0].pos + Vector3(0, 0.15, 0)
	player.connect("landed", self, "_on_landed")
	player.bot = bot

func _build_camera():
	rig = Spatial.new()
	add_child(rig)
	pivot = Spatial.new()
	rig.add_child(pivot)
	cam = Camera.new()
	cam.fov = base_fov
	cam.far = 400.0
	cam.near = 0.15
	cam.translation = Vector3(0, 0, cam_dist)
	pivot.add_child(cam)
	cam.current = true
	rig.translation = player.translation + Vector3(0, 1.6, 0)
	fp = G.s.fp
	apply_graphics()

func apply_graphics():
	var vd = float(G.s.view_dist)
	env.fog_enabled = G.s.fog
	env.fog_depth_begin = vd * 0.3
	env.fog_depth_end = vd
	env.adjustment_enabled = true
	env.adjustment_brightness = float(G.s.brightness)
	cam.far = vd + 40.0
	for d in decor:
		d.visible = G.s.decor
	if not G.s.culling:
		for p in plats:
			if p != null:
				p.mesh.visible = true
		for d in decor:
			d.visible = G.s.decor
	G.apply_graphics(get_tree().root)

func _cull():
	var cp = cam.global_transform.origin
	var lim = float(G.s.view_dist) + 25.0
	for p in plats:
		if p == null:
			continue
		var r = max(p.data.size.x, p.data.size.z) * 0.5
		p.mesh.visible = p.translation.distance_to(cp) - r < lim
	if G.s.decor:
		for d in decor:
			d.visible = d.translation.distance_to(cp) < lim + 40.0

func _on_landed(impact):
	pass

func _unhandled_input(ev):
	if done or get_tree().paused:
		return
	if ev is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		var k = 0.0028 * G.s.sens
		yaw -= ev.relative.x * k
		pitch -= ev.relative.y * k * (-1.0 if G.s.invert else 1.0)
		pitch = clamp(pitch, -1.25, 0.55)
	elif ev is InputEventKey and ev.pressed and not ev.echo and ev.scancode == G.s.keys.respawn:
		_fell(true)
	elif ev is InputEventKey and ev.pressed and not ev.echo and ev.scancode == G.s.keys.view:
		fp = not fp
		G.sfx("toggle")
		emit_signal("message", "FIRST PERSON" if fp else "THIRD PERSON")

# ---------- damage / health ----------
func damage(amount, kind):
	if done or invuln > 0.0:
		return
	hp -= amount
	emit_signal("hurt", amount)
	if kind == "spinner":
		invuln = 0.8
		G.sfx("bonk", rand_range(0.9, 1.1))
	elif kind == "npc":
		G.sfx("bonk", 0.7)
	G.sfx("hurt", rand_range(0.92, 1.08))
	if hp <= 0.0:
		_die(kind)

func _die(kind):
	if endless:
		done = true
		player.enabled = false
		if npc_node:
			npc_node.queue_free()
			npc_node = null
		G.sfx("landh", 0.8)
		emit_signal("game_over", score, falls)
	else:
		hp = 100.0
		emit_signal("message", "OOF")
		_do_respawn()

func _fell(manual = false):
	# falling into the void hurts but does not instantly kill (unless it empties the bar)
	if done:
		return
	if bot:
		var ti = min(bot_idx + 1, course.plats.size() - 1)
		var tn = plats[ti] if ti < plats.size() else null
		var rel = tn.to_local(player.translation) if tn != null else Vector3.ZERO
		print("BOTFELL idx=", bot_idx, " cur_type=", course.plats[bot_idx].type, " next_type=", course.plats[ti].type, " dh=", course.plats[ti].pos.y - course.plats[bot_idx].pos.y, " dist=", Vector2(course.plats[ti].pos.x - course.plats[bot_idx].pos.x, course.plats[ti].pos.z - course.plats[bot_idx].pos.z).length(), " size=", course.plats[ti].size, " fell_at_local=", rel)
	hp -= 25.0
	emit_signal("hurt", 25.0)
	G.sfx("hurt", 1.1)
	if hp <= 0.0:
		_die("void")
	else:
		_do_respawn()

func _do_respawn():
	falls += 1
	G.sfx("fall")
	var pos
	var next_i
	if active_cp < 0 or active_cp >= cp_list.size():
		pos = course.plats[0].pos
		next_i = 1
	else:
		var idx = cp_list[active_cp]
		pos = course.plats[idx].pos
		next_i = min(idx + 1, course.plats.size() - 1)
	player.translation = pos + Vector3(0, 0.2, 0)
	player.vel = Vector3.ZERO
	player.ride = Vector3.ZERO
	bot_idx = 0 if (active_cp < 0 or active_cp >= cp_list.size()) else cp_list[active_cp]
	bot_stage_idx = -1
	var dd = course.plats[next_i].pos - pos
	yaw = atan2(-dd.x, -dd.z)
	pitch = -0.3
	for p in plats:
		if p != null and p.data.type == "crumble":
			p.reset()
	emit_signal("respawned", falls)

func respawn(manual = false):
	_fell(manual)

# ---------- NPC chaser ----------
func _npc_spawn():
	npc_state = "rush"
	npc_wave += 1
	npc_speed = min(20.0, 16.0 + 0.5 * float(npc_wave))
	npc_idx = 0
	npc_node = Sprite3D.new()
	npc_node.texture = G.tex(NPC_TEX[G.rng.randi() % NPC_TEX.size()])
	npc_node.billboard = SpatialMaterial.BILLBOARD_ENABLED
	npc_node.pixel_size = 0.0125
	npc_node.shaded = false
	npc_node.alpha_cut = SpriteBase3D.ALPHA_CUT_OPAQUE_PREPASS
	npc_node.modulate = Color(1, 1, 1)
	add_child(npc_node)
	npc_node.translation = course.plats[0].pos + Vector3(0, 1.6, 0)
	G.sfx("siren")
	emit_signal("message", "IT'S COMING")

func _npc_despawn():
	if npc_node:
		npc_node.queue_free()
		npc_node = null
	npc_state = "wait"
	if endless:
		npc_t = max(18.0, 45.0 * pow(0.9, npc_wave))
	else:
		npc_state = "off"

func _npc_think(delta):
	if not npc_on or done:
		return
	if npc_state == "wait":
		npc_t -= delta
		if npc_t <= 0.0:
			_npc_spawn()
	elif npc_state == "rush" and npc_node:
		var pp = player.translation
		# advance along platform centers
		var last = course.plats.size() - 1
		var move_left = npc_speed * delta
		while move_left > 0.0 and npc_idx < last:
			var target = course.plats[npc_idx + 1].pos + Vector3(0, 1.6, 0)
			var to = target - npc_node.translation
			var l = to.length()
			if l <= move_left:
				npc_node.translation = target
				npc_idx += 1
				move_left -= l
			else:
				npc_node.translation += to / l * move_left
				move_left = 0.0
		npc_node.translation.y += sin(OS.get_ticks_msec() * 0.012) * 0.02
		npc_honk_t -= delta
		if npc_honk_t <= 0.0:
			npc_honk_t = rand_range(0.8, 1.6)
			G.sfx("honk", rand_range(0.85, 1.2), -2.0)
		# kill checks
		var d = npc_node.translation.distance_to(pp + Vector3(0, 1.0, 0))
		if d < 2.4:
			damage(9999.0, "npc")
		elif d < 22.0:
			var from = npc_node.translation
			var to = pp + Vector3(0, 1.2, 0)
			var hit = get_world().direct_space_state.intersect_ray(from, to, [player])
			if hit.empty():
				damage(9999.0, "npc")
		# despawn at the end or far past the player
		if npc_idx >= last or (endless and npc_idx > best_idx + 40):
			_npc_despawn()

# ---------- endless upkeep ----------
func _endless_upkeep():
	var pp = player.translation
	# nearest platform index (tracks the player in every mode; used by hazard checks)
	var cur = 0
	var bd = 1e9
	var hi = course.plats.size() if endless else min(course.plats.size(), best_idx + 8)
	for i in range(max(0, best_idx - 3), hi):
		var d = pp - course.plats[i].pos
		var dist = Vector2(d.x, d.z).length() + abs(d.y) * 0.5
		if dist < bd:
			bd = dist
			cur = i
	if cur > best_idx or (not endless and cur < best_idx and player.is_on_floor() and bd < 3.0):
		best_idx = cur
		score = max(score, best_idx)
	if not endless:
		return
	# generate ahead
	while course.plats.size() - 1 < best_idx + ENDLESS_AHEAD:
		var i = course.plats.size()
		_endless_step(i)
		_spawn_plat(i)
		if i % 8 == 0:
			cp_flags[i] = _make_flag(course.plats[i].pos, Color("c0392b"))
	# cull old platforms behind the player (never checkpoints / start)
	for i in range(1, max(1, best_idx - 14)):
		if plats[i] != null and plats[i].data.type != "checkpoint":
			plats[i].queue_free()
			plats[i] = null

func _physics_process(delta):
	if done:
		return
	if bot:
		_bot_think()
	if not running and player.moved:
		running = true
		emit_signal("started")
	if running:
		elapsed += delta
	invuln = max(0.0, invuln - delta)
	player.cam_yaw = yaw
	_endless_upkeep()
	var pp = player.translation
	if pp.y < course.kill_y:
		_fell()
		return
	# hazards
	lava_t -= delta
	if true:
		for i in range(max(0, best_idx - 2), min(best_idx + 4, plats.size())):
			var p = plats[i]
			if p == null:
				continue
			if player.is_on_floor() and p.lava_rect != null and lava_t <= 0.0 and p.on_lava(pp):
				lava_t = 0.4
				damage(15.0, "lava")
			if p.spinner != null and invuln <= 0.0 and p.spinner_hit(pp + Vector3(0, 0.9, 0)):
				var dir = p.spinner_dir()
				if Vector3(player.vel.x, 0, player.vel.z).dot(dir) > 0:
					dir = -dir
				player.vel += dir * 9.0 + Vector3(0, 5.5, 0)
				damage(25.0, "spinner")
	# checkpoints + finish
	if player.is_on_floor():
		for k in range(cp_list.size()):
			if k <= active_cp:
				continue
			var cpi = cp_list[k]
			if cpi >= course.plats.size():
				break
			var d = pp - course.plats[cpi].pos
			if Vector2(d.x, d.z).length() < 3.3 and abs(d.y) < 2.5:
				active_cp = k
				if cp_flags.has(cpi):
					cp_flags[cpi].albedo_color = Color("4fd08a")
					cp_flags[cpi].emission = Color("4fd08a")
				if endless:
					hp = min(100.0, hp + 30.0)
				else:
					hp = 100.0
				G.sfx("cp")
				emit_signal("checkpoint", k + 1, cp_list.size())
		if not endless:
			var fin = course.plats[course.plats.size() - 1]
			var fd = pp - fin.pos
			if Vector2(fd.x, fd.z).length() < 4.2 and abs(fd.y) < 2.5:
				done = true
				player.enabled = false
				G.sfx("win")
				emit_signal("finished", elapsed, falls)
	_npc_think(delta)
	# progress
	var best = progress
	for i in range(max(0, best_idx - 2), min(best_idx + 4, course.plats.size())):
		var d2 = pp - course.plats[i].pos
		if Vector2(d2.x, d2.z).length() < course.plats[i].size.x + 2.0 and abs(d2.y) < 3.0:
			best = max(best, float(i) / float(course.plats.size() - 1))
	progress = best

func _process(delta):
	if cam == null:
		return
	var eye_t = 1.1 if (player.crouching or player.sliding) else 1.6
	eye = lerp(eye, eye_t, clamp(14.0 * delta, 0, 1))
	var target = player.translation + Vector3(0, eye, 0)
	if fp:
		rig.translation = target + Vector3(0, 0.0, 0)
		cam.translation.z = lerp(cam.translation.z, 0.0, clamp(18.0 * delta, 0, 1))
		cam.near = 0.05
	else:
		rig.translation = rig.translation.linear_interpolate(target, clamp(20.0 * delta, 0, 1))
		cam.translation.z = lerp(cam.translation.z, cam_dist, clamp(18.0 * delta, 0, 1))
		cam.near = 0.15
	player.model.visible = (not fp) or cam.translation.z > 1.5
	rig.rotation.y = yaw
	pivot.rotation.x = pitch
	var hs = Vector2(player.vel.x, player.vel.z).length()
	cam.fov = lerp(cam.fov, base_fov + clamp((hs - 10.0) * 0.9, 0.0, 9.0), clamp(6.0 * delta, 0, 1))
	if G.s.culling:
		cull_t += delta
		if cull_t > 0.25:
			cull_t = 0.0
			_cull()

# ----- test bot -----
var bot_stage = 0
var bot_stage_idx = -1

func _bot_think():
	var pp = player.translation
	if OS.get_cmdline_args().has("--jumpdebug") and bot_idx == int(OS.get_cmdline_args()[-1]):
		print("JB pos=", pp, " vel=", player.vel, " floor=", player.is_on_floor(), " stage=", bot_stage)
	var cur = 0
	var bd = 1e9
	for i in range(course.plats.size()):
		var d = pp - course.plats[i].pos
		var dist = Vector2(d.x, d.z).length() + abs(d.y) * 0.5
		if dist < bd:
			bd = dist
			cur = i
	if player.is_on_floor():
		bot_idx = max(bot_idx, cur)
	if bot_stage_idx != bot_idx:
		bot_stage_idx = bot_idx
		bot_stage = 0
	var tgt_i = min(bot_idx + 1, course.plats.size() - 1)
	var tnode = plats[tgt_i] if tgt_i < plats.size() else null
	var tp
	var aim
	if tnode != null:
		tp = tnode.translation + Vector3(0, course.plats[tgt_i].size.y * 0.5, 0)
		# aim at the nearest point on the target, inset a little - like a human landing near the edge
		var tl = tnode.to_local(pp)
		var tsz = course.plats[tgt_i].size
		aim = tnode.to_global(Vector3(clamp(tl.x, -tsz.x * 0.5 + 0.8, tsz.x * 0.5 - 0.8), tsz.y * 0.5, clamp(tl.z, -tsz.z * 0.5 + 0.8, tsz.z * 0.5 - 0.8)))
	else:
		tp = course.plats[tgt_i].pos + Vector3(0, course.plats[tgt_i].size.y * 0.5, 0)
		aim = tp
	var dir = aim - pp
	dir.y = 0
	var l = dir.length()
	if bot_stage == 0 and player.is_on_floor():
		var cp_node = plats[bot_idx] if bot_idx < plats.size() else null
		if cp_node != null:
			var lt = cp_node.to_local(aim)
			var sz = cp_node.data.size
			var e = Vector3(clamp(lt.x, -sz.x * 0.5 + 0.3, sz.x * 0.5 - 0.3), sz.y * 0.5, clamp(lt.z, -sz.z * 0.5 + 0.3, sz.z * 0.5 - 0.3))
			var ew = cp_node.to_global(e)
			# hold a run-up spot back from the edge so the jump starts at full speed
			var dirA = aim - cp_node.translation
			dirA.y = 0
			if dirA.length() > 0.01:
				dirA = dirA.normalized()
			var back = ew - dirA * 1.3
			var bl = cp_node.to_local(back)
			bl.x = clamp(bl.x, -sz.x * 0.5 + 0.3, sz.x * 0.5 - 0.3)
			bl.z = clamp(bl.z, -sz.z * 0.5 + 0.3, sz.z * 0.5 - 0.3)
			back = cp_node.to_global(bl)
			var de = back - pp
			de.y = 0
			if de.length() < 0.3:
				bot_stage = 1
			else:
				player.bot_dir = de.normalized()
				player.bot_jump = false
				return
	if l > 0.01:
		dir = dir / l
	player.bot_dir = dir
	player.bot_run = false
	player.bot_jump = (not player.is_on_floor()) and player.vel.y > 0.0
	if player.is_on_floor() and l > 1.0:
		var look = 0.10 + Vector2(player.vel.x, player.vel.z).length() * 0.022
		var from = pp + dir * look + Vector3(0, 0.5, 0)
		var to = from + Vector3(0, -1.5, 0)
		var hit = get_world().direct_space_state.intersect_ray(from, to, [player])
		if hit.empty() and Vector2(player.vel.x, player.vel.z).length() > 4.0:
			player.bot_jump = true
