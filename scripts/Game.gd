extends Spatial
# Builds the 3D world from a generated course and runs the run (timer, checkpoints, respawn, finish).

signal checkpoint(idx, total)
signal finished(time, falls)
signal respawned(falls)
signal started
signal message(text)

const PlatformScript = preload("res://scripts/Platform.gd")
const PlayerScript = preload("res://scripts/Player.gd")

var params = {}
var course = {}
var plats = []
var cp_list = []
var cp_flags = []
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

func _ready():
	course = Gen.generate(params)
	_build_env()
	_build_mats()
	_build_course()
	_build_decor()
	_build_player()
	_build_camera()
	var first = plats[1].data.pos - plats[0].data.pos
	yaw = atan2(-first.x, -first.z)

func _build_env():
	var base = params.color
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky = ProceduralSky.new()
	sky.texture_size = ProceduralSky.TEXTURE_SIZE_256
	sky.sky_top_color = Color(0.09, 0.1, 0.2).linear_interpolate(base, 0.18)
	sky.sky_horizon_color = Color(0.45, 0.4, 0.5).linear_interpolate(base, 0.35)
	sky.sky_curve = 0.2
	sky.ground_bottom_color = Color(0.05, 0.05, 0.08)
	sky.ground_horizon_color = sky.sky_horizon_color
	sky.sun_energy = 0.4
	env.background_sky = sky
	env.ambient_light_color = Color(0.62, 0.6, 0.68)
	env.ambient_light_energy = 0.9
	env.ambient_light_sky_contribution = 0.3
	env.fog_enabled = true
	env.fog_color = sky.sky_horizon_color.darkened(0.2)
	env.fog_depth_begin = 70.0
	env.fog_depth_end = 260.0
	var we = WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun = DirectionalLight.new()
	sun.rotation_degrees = Vector3(-52, -35, 0)
	sun.light_energy = 1.0
	sun.shadow_enabled = false
	add_child(sun)
	sunl = sun

func _mat(texname, col, emit = 0.0, scale = 0.5):
	var m = SpatialMaterial.new()
	m.albedo_color = col
	m.albedo_texture = G.tex(texname)
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(scale, scale, scale)
	m.roughness = 1.0
	m.flags_vertex_lighting = true
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy = emit
	return m

func _build_mats():
	var base = params.color
	mats["start"] = _mat("concrete", Color(1, 1, 1))
	mats["normal"] = _mat("brick", base.lightened(0.2), 0.0, 0.5)
	mats["beam"] = _mat("wood", Color(1, 1, 1), 0.0, 0.5)
	mats["moving"] = _mat("metal", Color(1, 1, 1), 0.0, 0.35)
	mats["crumble"] = _mat("sand", Color(1, 1, 1), 0.0, 0.5)
	mats["checkpoint"] = _mat("gold", Color(1, 1, 1), 0.0, 0.5)
	mats["finish"] = _mat("marble", Color(1, 1, 1), 0.0, 0.4)

func _build_course():
	var items = course.plats
	for i in range(items.size()):
		var d = items[i]
		var p = KinematicBody.new()
		p.set_script(PlatformScript)
		p.setup(d, mats[d.type])
		add_child(p)
		plats.append(p)
	cp_list = course.cps
	for idx in cp_list:
		cp_flags.append(_make_flag(items[idx].pos, Color("c0392b")))
	_make_finish(items[items.size() - 1])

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
	m.albedo_color = Color(0.55, 0.5, 0.62)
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
	player.translation = plats[0].data.pos + Vector3(0, 0.15, 0)
	player.connect("landed", self, "_on_landed")
	player.bot = bot

func _build_camera():
	rig = Spatial.new()
	add_child(rig)
	pivot = Spatial.new()
	rig.add_child(pivot)
	cam = Camera.new()
	cam.fov = G.s.fov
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
			p.mesh.visible = true
		for d in decor:
			d.visible = G.s.decor
	G.apply_graphics(get_tree().root)

func _cull():
	var cp = cam.global_transform.origin
	var lim = float(G.s.view_dist) + 25.0
	for p in plats:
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
		respawn(true)
	elif ev is InputEventKey and ev.pressed and not ev.echo and ev.scancode == G.s.keys.view:
		fp = not fp
		G.sfx("toggle")
		emit_signal("message", "FIRST PERSON" if fp else "THIRD PERSON")

func respawn(manual = false):
	if done:
		return
	falls += 1
	G.sfx("fall")
	var pos
	var next_i
	if active_cp < 0:
		pos = plats[0].data.pos
		next_i = 1
	else:
		var idx = cp_list[active_cp]
		pos = plats[idx].data.pos
		next_i = min(idx + 1, plats.size() - 1)
	player.translation = pos + Vector3(0, 0.2, 0)
	player.vel = Vector3.ZERO
	player.ride = Vector3.ZERO
	var dd = plats[next_i].data.pos - pos
	yaw = atan2(-dd.x, -dd.z)
	pitch = -0.3
	for p in plats:
		if p.data.type == "crumble":
			p.reset()
	emit_signal("respawned", falls)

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
	player.cam_yaw = yaw
	var pp = player.translation
	if pp.y < course.kill_y or (pp.y < plats[0].data.pos.y - 60.0 and false):
		respawn()
		return
	if player.is_on_floor():
		for k in range(cp_list.size()):
			if k <= active_cp:
				continue
			var pl = plats[cp_list[k]]
			var d = pp - pl.data.pos
			if Vector2(d.x, d.z).length() < 3.3 and abs(d.y) < 2.5:
				active_cp = k
				cp_flags[k].albedo_color = Color("4fd08a")
				cp_flags[k].emission = Color("4fd08a")
				G.sfx("cp")
				emit_signal("checkpoint", k + 1, cp_list.size())
		var fin = plats[plats.size() - 1]
		var fd = pp - fin.data.pos
		if Vector2(fd.x, fd.z).length() < 4.2 and abs(fd.y) < 2.5:
			done = true
			player.enabled = false
			G.sfx("win")
			emit_signal("finished", elapsed, falls)
	# progress: furthest platform index near the player
	var best = progress
	for i in range(plats.size()):
		var d2 = pp - plats[i].data.pos
		if Vector2(d2.x, d2.z).length() < plats[i].data.size.x + 2.0 and abs(d2.y) < 3.0:
			best = max(best, float(i) / float(plats.size() - 1))
	progress = best

func _process(delta):
	if cam == null:
		return
	var eye_t = 1.2 if player.crouching else 1.6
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
	cam.fov = G.s.fov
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
	var cur = 0
	var bd = 1e9
	for i in range(plats.size()):
		var d = pp - plats[i].data.pos
		var dist = Vector2(d.x, d.z).length() + abs(d.y) * 0.5
		if dist < bd:
			bd = dist
			cur = i
	if player.is_on_floor():
		bot_idx = max(bot_idx, cur)
	if bot_stage_idx != bot_idx:
		bot_stage_idx = bot_idx
		bot_stage = 0
	var tgt_i = min(bot_idx + 1, plats.size() - 1)
	var tp = plats[tgt_i].translation + Vector3(0, plats[tgt_i].data.size.y * 0.5, 0)
	var dir = tp - pp
	dir.y = 0
	var l = dir.length()
	if bot_stage == 0 and player.is_on_floor():
		var cp_node = plats[bot_idx]
		var lt = cp_node.to_local(tp)
		var sz = cp_node.data.size
		var e = Vector3(clamp(lt.x, -sz.x * 0.5 + 0.3, sz.x * 0.5 - 0.3), sz.y * 0.5, clamp(lt.z, -sz.z * 0.5 + 0.3, sz.z * 0.5 - 0.3))
		var ew = cp_node.to_global(e)
		var de = ew - pp
		de.y = 0
		if de.length() < 0.35:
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
		var look = 0.18 + Vector2(player.vel.x, player.vel.z).length() * 0.03
		var from = pp + dir * look + Vector3(0, 0.5, 0)
		var to = from + Vector3(0, -1.5, 0)
		var hit = get_world().direct_space_state.intersect_ray(from, to, [player])
		if hit.empty() and Vector2(player.vel.x, player.vel.z).length() > 4.0:
			player.bot_jump = true
