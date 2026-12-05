extends Node

const GameScript = preload("res://scripts/Game.gd")
const UIScript = preload("res://scripts/UI.gd")

var ui
var game = null
var params = {}
var paused = false
var shots_dir = ""
var shot_step = 0
var shot_t = 0.0
var ctest = ""
var stest = false
var hazshot = false
var hz_t = 0.0
var nptest = false
var st_max = 0.0
var st_min = 100.0
var st_phase = 0
var np_deaths0 = 0
var botlvl = ""
var tour_dir = ""
var tour_late = false
var tour_list = []
var tour_i = 0
var tour_t = 0.0
var botseed = 1
var bt = 0.0
var ct_t = 0.0

func _ready():
	pause_mode = Node.PAUSE_MODE_PROCESS
	ui = UIScript.new()
	add_child(ui)
	ui.connect("start_game", self, "start_game")
	ui.connect("resume", self, "resume")
	ui.connect("restart", self, "restart")
	ui.connect("retry_seed", self, "retry_seed")
	ui.connect("new_course", self, "new_course")
	ui.connect("quit_menu", self, "quit_menu")
	ui.connect("quit_app", self, "quit_app")
	ui.show_menu(true)
	for a in OS.get_cmdline_args():
		if a.begins_with("--shots="):
			shots_dir = a.substr(8)
		if a.begins_with("--bot="):
			botlvl = a.substr(6)
		if a.begins_with("--tour="):
			tour_dir = a.substr(7)
		if a == "--tourlate":
			tour_late = true
		if a.begins_with("--seed="):
			botseed = int(a.substr(7))
		if a.begins_with("--crouchtest="):
			ctest = a.substr(13)
		if a == "--hazshot":
			hazshot = true
			shot_step = 99
		if a == "--slidetest":
			stest = true
		if a == "--npctest":
			nptest = true

func start_game(p, keep_seed = false):
	params = p.duplicate()
	if not keep_seed or not params.has("seed"):
		if not params.has("seed") or not keep_seed:
			if not p.has("seed"):
				G.rng.randomize()
				params["seed"] = G.rng.randi() % 1000000
	if game:
		game.queue_free()
		game = null
	G.tex_cache.clear()
	get_tree().paused = false
	paused = false
	game = GameScript.new()
	game.params = params
	add_child(game)
	game.connect("checkpoint", self, "_on_cp")
	game.connect("finished", self, "_on_finished")
	game.connect("game_over", self, "_on_over")
	game.connect("respawned", self, "_on_respawn")
	game.connect("message", self, "_on_msg")
	game.connect("hurt", self, "_on_hurt")
	game.connect("event", self, "_on_event")
	ui.hide_all()
	ui.show_hud(game.course.cps.size(), game.npc_on, game.endless)
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _on_msg(t):
	ui.toast(t, Color("d8cfc4"))

func _on_event(name, text):
	ui.event_card(name, text)

func _on_cp(i, total):
	ui.toast("CHECKPOINT %d / %d" % [i, total], Color("c9a24a"))

func _on_respawn(f):
	ui.flash_red()

func _on_finished(t, f):
	var nb = false
	if params.id != "custom" and params.id != "endless":
		nb = G.set_best(params.id, t)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	ui.show_win(t, f, nb, params.name, params.seed)

func _on_over(score, f):
	var nb = G.set_best_score("endless", score)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	ui.show_over(score, f, nb, params.seed)

func _on_hurt(amount):
	ui.flash_red()

func restart():
	var p = params.duplicate()
	start_game(p, true)

func retry_seed():
	restart()

func new_course():
	var p = params.duplicate()
	p.erase("seed")
	start_game(p, false)

func quit_menu():
	if game:
		game.queue_free()
		game = null
	get_tree().paused = false
	paused = false
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	ui.hud.visible = false
	ui.fade_to("menu")
	ui.show_menu(false)

func quit_app():
	get_tree().quit()

func pause():
	if game == null or game.done:
		return
	paused = true
	get_tree().paused = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	ui.show_pause()

func resume():
	G.save_settings()
	if game:
		game.apply_graphics()
	paused = false
	get_tree().paused = false
	ui.hide_all()
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _unhandled_input(ev):
	if ev is InputEventKey and ev.pressed and not ev.echo and ev.scancode == KEY_ESCAPE:
		if game and not game.done:
			if paused:
				if ui.cur == "pause":
					resume()
			else:
				pause()

func _ctest(delta):
	if game == null:
		var L = G.LEVELS[0]
		start_game({"id": "easy", "name": "EASY", "diff": 2.0, "count": 10, "cps": 0, "moving": false, "crumble": false, "color": L.color, "seed": 5})
		game.player.bot = true
		game.player.bot_dir = Vector3(0, 0, -1)
		game.player.bot_crouch = (ctest == "crouch")
		game.player.bot_run = (ctest != "crouch")
		return
	ct_t += delta
	if ct_t > 4.0:
		print("CTEST ", ctest, " pos=", game.player.translation, " crouching=", game.player.crouching, " falls=", game.falls)
		get_tree().quit()

func _bot(delta):
	if game == null:
		var L
		for l in G.LEVELS:
			if l.id == botlvl:
				L = l
		var st = OS.get_cmdline_args().has("--static")
		start_game({"id": L.id, "name": L.name, "diff": L.diff, "count": L.count, "levels": L.levels, "cps": L.cps, "moving": L.moving and not st, "crumble": L.crumble and not st, "color": L.color, "seed": botseed, "hazards": "none" if st else ""})
		game.bot = true
		game.player.bot = true
		Engine.time_scale = 4.0
		return
	if game.done:
		print("BOT FINISHED ", botlvl, " time=", game.elapsed, " falls=", game.falls, " score=", game.score)
		get_tree().quit()
	elif botlvl == "endless" and game.elapsed > 60:
		print("ENDLESSTEST idx=", game.bot_idx, " score=", game.score, " gen=", game.course.plats.size(), " falls=", game.falls, " hp=", game.hp)
		get_tree().quit()
	elif game.elapsed > 250 or game.falls > 10:
		print("BOT FAILED ", botlvl, " idx=", game.bot_idx, " falls=", game.falls)
		get_tree().quit()

func _stest(delta):
	if game == null:
		var L = G.LEVELS[0]
		start_game({"id": "easy", "name": "EASY", "diff": 2.0, "count": 25, "cps": 0, "moving": false, "crumble": false, "color": L.color, "seed": 5, "hazards": "none"})
		game.player.bot = true
		Engine.time_scale = 2.0
		return
	var p = game.player
	p.bot_dir = Vector3(0, 0, -1)
	bt += delta
	if bt > 1.0 and bt < 2.5:
		p.bot_slide = true
	else:
		p.bot_slide = false
	st_max = max(st_max, Vector2(p.vel.x, p.vel.z).length())
	st_min = min(st_min, p.stamina)
	if bt > 4.5:
		print("SLIDETEST maxspeed=%.2f staminamin=%.1f stamina_now=%.1f" % [st_max, st_min, p.stamina])
		get_tree().quit()

func _nptest(delta):
	if game == null:
		var L = G.LEVELS[0]
		start_game({"id": "easy", "name": "EASY", "diff": 2.0, "count": 25, "cps": 2, "moving": false, "crumble": false, "color": L.color, "seed": 5, "hazards": "none", "npc": true})
		game.bot = true
		game.player.bot = true
		game.npc_t = 4.0
		Engine.time_scale = 4.0
		return
	if game.elapsed > 90 or game.done:
		print("NPCTEST done=", game.done, " t=", game.elapsed, " deaths_hp=", game.hp, "")
		print("NPCTEST2 falls=", game.falls, " hp=", game.hp, " wave=", game.npc_wave, " state=", game.npc_state, " botidx=", game.bot_idx)
		get_tree().quit()

func _hazshot(delta):
	if game == null:
		start_game({"id": "hard", "name": "HARD", "diff": 9.0, "count": 40, "cps": 3, "moving": true, "crumble": true, "color": Color.white, "seed": 11, "npc": true})
		game.player.bot = true
		game.npc_t = 3.0
		return
	if hz_t == 0.0:
		hz_t = 0.001
	else:
		hz_t += delta
	if hz_t == 0.001:
		var tgt = -1
		for i in range(1, game.course.plats.size()):
			if game.course.plats[i].get("hazard", "") == "spinner":
				tgt = i
				break
		var tl = -1
		for i in range(1, game.course.plats.size()):
			if game.course.plats[i].get("hazard", "") == "lava":
				tl = i
				break
		print("HAZ spinner=", tgt, " lava=", tl)
		var use = tgt if OS.get_cmdline_args().has("--spin") else (tl if tl > 0 else tgt)
		game.player.translation = game.plats[use].to_global(Vector3(0, 1.0, game.course.plats[use].get("lava_z", 0.0)))
		game.player.vel = Vector3.ZERO
		game.yaw = 0.0
		game.pitch = -0.35
	if hz_t > 0.6 and hz_t < 0.7:
		print("HAZ lava hp=", game.hp, " onfloor=", game.player.is_on_floor())
		_snap("20_lava")
		game.npc_t = 0.01
	if hz_t > 2.6 and hz_t < 2.7:
		game.player.translation = game.course.plats[1].pos + Vector3(0, 0.3, 0)
		game.yaw = atan2(-(game.course.plats[2].pos.x), -(game.course.plats[2].pos.z))
		game.hp = 100
		for c in game.chasers:
			if c.node:
				c.node.translation = game.course.plats[max(0, game.best_idx - 5)].pos + Vector3(0, 1.8, 0)
	if hz_t > 3.4:
		_snap("21_npc")
		print("HAZ hp=", game.hp, " npc=", game.npc_state)
		get_tree().quit()

func _process(delta):
	if hazshot:
		_hazshot(delta)
	if tour_dir != "":
		_tour(delta)
	if botlvl != "":
		_bot(delta)
	if ctest != "":
		_ctest(delta)
	if stest:
		_stest(delta)
	if nptest:
		_nptest(delta)
	if game and not paused:
		ui.hud_update(game.elapsed, game.falls, game.progress, game.active_cp + 1, game.cp_list.size(), game.endless, game.score)
		ui.hud_stats(game.level_now, game.lives, game.studs, int(G.s.bests.get(game.params.id, 0)))
		ui.hud_vitals(game.hp, game.player.stamina, game.player.sliding)
		ui.npc_update(game.npc_state, game.npc_t)
	if shots_dir != "":
		_shots(delta)

func _tour(delta):
	# close-up shots of each new stage type: stand on it, look down the course, snap
	if game == null:
		start_game({"id": "hard", "name": "HARD", "diff": 7.0, "count": 90, "levels": 14, "cps": 4, "moving": false, "crumble": true, "color": Color("d0524a"), "seed": 7, "hazards": "all"})
		var want = []
		var first = int(game.course.plats.size() * 0.55) if tour_late else 0
		for i in range(first, game.course.plats.size()):
			var d = game.course.plats[i]
			var key = d.get("kind", "")
			if key in ["box", "lowbox", "wallside", "step", "turn", "walk", "gap"] and not (key in want):
				want.append(key)
				tour_list.append(i)
		print("TOUR stages=", want)
		return
	tour_t += delta
	if tour_t < 0.9:
		return
	tour_t = 0.0
	if tour_i >= tour_list.size():
		print("TOUR done")
		get_tree().quit()
		return
	var idx = tour_list[tour_i]
	_snap("%02d_%s" % [tour_i + 1, game.course.plats[idx].get("kind", "x")])
	tour_i += 1
	if tour_i >= tour_list.size():
		print("TOUR done")
		get_tree().quit()
		return
	var ni = tour_list[tour_i]
	var p = game.course.plats[ni]
	var prevp = game.course.plats[max(0, ni - 1)].pos
	var fwd = p.pos - prevp
	fwd.y = 0
	if fwd.length() < 0.01:
		fwd = Vector3(0, 0, -1)
	fwd = fwd.normalized()
	# stand a few steps back so the stage is in front of the camera, not under it
	game.player.translation = p.pos - fwd * 8.0 + Vector3(0, p.size.y * 0.5 + 0.5, 0)
	game.player.vel = Vector3.ZERO
	game.yaw = atan2(-fwd.x, -fwd.z)
	game.pitch = -0.22
	game.cam_dist = 8.0
	game.best_idx = ni

func _snap(name):
	var img = get_viewport().get_texture().get_data()
	img.flip_y()
	var dir = shots_dir if shots_dir != "" else tour_dir
	img.save_png("%s/%s.png" % [dir, name])

func _shots(delta):
	shot_t += delta
	match shot_step:
		0:
			if shot_t > 1.6:
				_snap("01_menu")
				ui._open_diff()
				shot_t = 0
				shot_step = 1
		1:
			if shot_t > 1.0:
				_snap("02_level_easy")
				ui._step(1)
				ui._step(1)
				shot_t = 0
				shot_step = 2
		2:
			if shot_t > 0.12:
				_snap("03_swap_mid")
			if shot_t > 1.0:
				_snap("04_level_hard")
				ui._step(1)
				shot_t = 0
				shot_step = 3
		3:
			if shot_t > 1.0:
				ui._diff_start()
				shot_t = 0
				shot_step = 4
		4:
			if shot_t > 1.0:
				_snap("05_custom")
				ui._custom_back()
				shot_t = 0
				shot_step = 5
		5:
			if shot_t > 1.0:
				ui.level_i = 4
				ui._apply_level()
				shot_t = 0
				shot_step = 15
		15:
			if shot_t > 0.5:
				_snap("05b_endless")
				ui.level_i = 1
				ui._apply_level()
				shot_t = 1.0
				shot_step = 6
		6:
			if shot_t > 1.4:
				ui._diff_start()
				shot_t = 0
				shot_step = 7
		7:
			if shot_t > 2.0:
				_snap("06_game_start")
				game.bot = true
				game.player.bot = true
				shot_t = 0
				shot_step = 8
		8:
			if shot_t > 2.0:
				_snap("07_game_run")
				shot_t = 0
				shot_step = 9
		9:
			if shot_t > 6.0:
				_snap("08_game_later")
				game.fp = true
				shot_t = 0
				shot_step = 12
		12:
			if shot_t > 1.0:
				_snap("08b_firstperson")
				pause()
				shot_t = 0
				shot_step = 10
		10:
			if shot_t > 0.8:
				_snap("09_pause")
				resume()
				ui._open_settings("menu")
				shot_t = 0
				shot_step = 11
		11:
			if shot_t > 1.0:
				ui._tab(1)
				_snap("10_set_game")
				shot_t = 0
				shot_step = 13
		13:
			if shot_t > 0.3:
				_snap("11_set_controls")
				ui._tab(2)
				shot_t = 0
				shot_step = 14
		14:
			if shot_t > 0.3:
				_snap("12_set_video")
				get_tree().quit()
