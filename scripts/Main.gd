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
var botlvl = ""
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
		if a.begins_with("--seed="):
			botseed = int(a.substr(7))
		if a.begins_with("--crouchtest="):
			ctest = a.substr(13)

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
	game.connect("respawned", self, "_on_respawn")
	game.connect("message", self, "_on_msg")
	ui.hide_all()
	ui.show_hud(game.course.cps.size())
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _on_msg(t):
	ui.toast(t, Color("d8cfc4"))

func _on_cp(i, total):
	ui.toast("CHECKPOINT %d / %d" % [i, total], Color("c9a24a"))

func _on_respawn(f):
	ui.flash_red()

func _on_finished(t, f):
	var nb = false
	if params.id != "custom":
		nb = G.set_best(params.id, t)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	ui.show_win(t, f, nb, params.name, params.seed)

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
		start_game({"id": L.id, "name": L.name, "diff": L.diff, "count": L.count, "cps": L.cps, "moving": L.moving and not OS.get_cmdline_args().has("--static"), "crumble": L.crumble and not OS.get_cmdline_args().has("--static"), "color": L.color, "seed": botseed})
		game.bot = true
		game.player.bot = true
		Engine.time_scale = 4.0
		return
	if game.done:
		print("BOT FINISHED ", botlvl, " time=", game.elapsed, " falls=", game.falls)
		get_tree().quit()
	elif game.elapsed > 250 or game.falls > 10:
		print("BOT FAILED ", botlvl, " idx=", game.bot_idx, " falls=", game.falls)
		get_tree().quit()

func _process(delta):
	if botlvl != "":
		_bot(delta)
	if ctest != "":
		_ctest(delta)
	if game and not paused:
		ui.hud_update(game.elapsed, game.falls, game.progress, game.active_cp + 1, game.cp_list.size())
	if shots_dir != "":
		_shots(delta)

func _snap(name):
	var img = get_viewport().get_texture().get_data()
	img.flip_y()
	img.save_png("%s/%s.png" % [shots_dir, name])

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
