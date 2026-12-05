extends Reference
class_name Gen
# v1.3 generator. The course is a chain of STAGE MODULES modelled on the stage
# types the game documents: checkerboard lava room, corner turn with a hiding
# wall, roll-way (slide under a low structure), house stairwell, tilted
# platforms, slide-jump gaps, collapsing floors, spinners and rare big stages.
# Each level = stairwell up + obstacle section + checkpoint pad.
# Every gap is computed from the real jump physics so a course is completable.

const SPEED = 10.0
const SLIDE_SPEED = 15.0
const JUMP = 11.0
const GRAV = 30.0
const WALL_H = 2.7
const WALL_T = 0.4
const CEIL_Y = 1.05  # underside of a roll-way: slide (0.95 tall) fits, standing (1.3) does not

static func max_gap(dh, spd = SPEED):
	var disc = JUMP * JUMP - 2.0 * GRAV * dh
	if disc < 0.0:
		return 0.0
	return spd * (JUMP + sqrt(disc)) / GRAV

static func hazards_for(p):
	var h = p.get("hazards", "")
	if typeof(h) == TYPE_BOOL:
		return "all" if h else "none"
	if h != "":
		return h
	match p.get("id", ""):
		"easy":
			return "lava"
		"medium", "hard", "custom", "endless":
			return "all"
	return "none"

static func new_state(p):
	var rng = RandomNumberGenerator.new()
	rng.seed = int(p.seed)
	var d0 = clamp((float(p.diff) - 1.0) / 9.0, 0.0, 1.0)
	var lv = int(p.get("levels", 3))
	var cps = max(1, int(p.get("cps", 3)))
	var endless = p.get("id", "") == "endless"
	return {
		"rng": rng, "p": p, "cps": [], "queue": [], "level": 0, "d0": d0,
		"ramp": 0.028 if endless else 0.012,
		"cp_on": int(p.get("cps", 0)) > 0 or endless,
		"cp_every": 20 if endless else max(1, int(round(float(lv) / float(cps)))),
		"plats": [{"type": "start", "pos": Vector3.ZERO, "size": Vector3(8, 1.2, 8), "yaw": 0.0, "level": 1, "props": [], "lavas": []}],
		"pos": Vector3.ZERO, "yaw": 0.0, "prev_w": 8.0, "prev_l": 8.0, "prev_type": "start",
		"min_y": 0.0, "kill_y": -16.0,
	}

static func _pool(d):
	var pool = ["plain", "plain", "tilt", "corner", "checker", "hop", "stair", "tunnel", "corridor"]
	if d > 0.12:
		pool.append("spin")
	if d > 0.25:
		pool.append("slide")
	if d > 0.35:
		pool.append("crumble")
	if d > 0.55:
		pool.append("slide")
		pool.append("tunnel")
	if d > 0.75:
		pool.append("spin")
		pool.append("corner")
	return pool

static func _plan_level(state):
	var rng = state.rng
	state.level += 1
	var L = state.level
	var d = clamp(state.d0 + state.ramp * float(L - 1), 0.0, 1.0)
	var q = []
	if L > 1:
		for _k in range(3):
			q.append("stair")
	var pool = _pool(d)
	var n = 3 + int(min(5, L / 3))
	var k = 0
	while k < n:
		if rng.randf() < 0.07 and L > 4 and k == 0:
			q.append("hole")
			k += 2
			continue
		var t = pool[rng.randi() % pool.size()]
		if t == "slide":
			q.append("slidepad")
			q.append("slidegap")
			k += 2
		elif t == "crumble":
			q.append("crumble")
			q.append("crumble")
			k += 2
		else:
			q.append(t)
			k += 1
	q.append("cpad")
	state.queue = q

# Append the next platform of the chain. Returns the item.
static func stepk(state):
	if state.queue.empty():
		_plan_level(state)
	var kind = state.queue.pop_front()
	var d = clamp(state.d0 + state.ramp * float(state.level - 1), 0.0, 1.0)
	return step(state, d, kind)

static func step(state, d, kind = "", is_fin = false):
	var rng = state.rng
	var p = state.p
	var i = state.plats.size()
	var is_cp = (kind == "cpad" and state.cp_on and state.level % int(state.cp_every) == 0)
	var yaw = state.yaw
	var pos = state.pos
	var prev_w = state.prev_w
	var prev_l = state.prev_l
	var prev_type = state.prev_type
	var type = "normal"
	var w = lerp(5.4, 2.2, d) * rng.randf_range(0.9, 1.2)
	var l = lerp(5.0, 2.4, d) * rng.randf_range(0.9, 1.25)
	var thick = 1.0
	var tilt = Vector2.ZERO
	var forced_turn = null
	var forced_dh = null
	var forced_gap = null
	var slide_gap = false
	var props = []
	var lavas = []
	var hazard = ""
	var hz = hazards_for(p)
	# leaving a low structure means arriving fast: land flat and close
	if state.get("prev_ceil", false):
		forced_dh = -0.2
		forced_gap = 1.6
	if is_fin:
		type = "finish"
		w = 9.0
		l = 9.0
	else:
		match kind:
			"cpad":
				type = "checkpoint" if is_cp else "normal"
				w = 6.0
				l = 6.0
				forced_turn = 0.0
				forced_dh = 0.0
			"stair":
				type = "stair"
				w = 6.0
				l = 7.0
				# the first step of a stairwell is level with what leads into it, so a
				# run cannot clip its face; the rise happens between the steps
				forced_dh = 0.5 if prev_type == "stair" else 0.0
				forced_gap = 2.0
				forced_turn = rng.randf_range(-1.0, 1.0) * 0.12
			"slidepad":
				w = 5.0
				l = 9.5
				forced_turn = 0.0
				forced_dh = 0.0
			"slidegap":
				w = lerp(4.8, 3.8, d)
				l = 6.0
				forced_turn = 0.0
				forced_dh = rng.randf_range(-0.3, 0.3)
				forced_gap = rng.randf_range(8.4, 9.2)
				slide_gap = true
			"tilt":
				w = max(w, 4.2)
				l = max(l, 4.6)
				tilt = Vector2(rng.randf_range(-0.14, 0.14), rng.randf_range(-0.17, 0.17))
			"tunnel":
				w = 5.2
				l = 7.0
				forced_turn = 0.0
				forced_dh = 0.0
				forced_gap = 1.4
			"corridor":
				w = 6.6
				l = 11.0
				forced_turn = 0.0
				forced_dh = 0.0
				forced_gap = 1.2
			"corner":
				w = 7.0
				l = 6.5
				forced_turn = (1.0 if rng.randf() < 0.5 else -1.0) * rng.randf_range(0.95, 1.25)
			"checker":
				w = 7.0
				l = 7.0
				forced_turn = 0.0
				forced_dh = 0.0
				forced_gap = 1.6
			"hole":
				type = "rare"
				w = 9.5
				l = 9.5
				forced_turn = 0.0
				forced_dh = 0.0
				forced_gap = 2.2
			"hop":
				w = 2.8
				l = 2.8
			"spin":
				w = 6.0
				l = 6.0
				hazard = "spinner"
				forced_turn = 0.0
				forced_dh = 0.0
			"crumble":
				type = "crumble"
				w = 4.2
				l = 4.0
			_:
				var calm = prev_type in ["moving", "crumble", "beam", "start", "checkpoint", "stair"]
				var r = rng.randf()
				var pm = 0.0
				var pc = 0.0
				var pb = 0.0
				if p.moving and d > 0.1:
					pm = 0.16 * (0.5 if prev_type == "moving" else 1.0)
				if p.crumble:
					pc = (0.10 + 0.12 * d) * (0.4 if prev_type == "crumble" else 1.0)
				if d > 0.25:
					pb = 0.08 + 0.12 * d
				if calm:
					pm *= 1.4
				if r < pm:
					type = "moving"
					w = max(3.2, w)
					l = lerp(4.2, 3.2, d)
				elif r < pm + pc:
					type = "crumble"
					w = lerp(4.6, 3.2, d)
					l = lerp(4.2, 3.2, d)
				elif r < pm + pc + pb:
					type = "beam"
					w = 1.6
					l = rng.randf_range(5.0, 8.0)
					thick = 0.6
	# ---- stage props (hiding walls, roll-way ceiling, lava layouts) ----
	if kind == "checker":
		for sx in [-1.4, 1.4]:
			for sz in [-1.4, 1.4]:
				lavas.append({"x": sx, "z": sz, "hx": 0.8, "hz": 0.8})
	elif kind == "hole":
		lavas.append({"x": 0.0, "z": 0.0, "hx": 1.8, "hz": 1.8})
	elif kind == "tunnel":
		props.append({"t": "ceil", "size": Vector3(w * 0.86, 0.35, l * 0.86), "pos": Vector3(0, thick * 0.5 + CEIL_Y + 0.175, 0)})
		for s in [-1.0, 1.0]:
			props.append({"t": "wall", "size": Vector3(WALL_T, WALL_H, l * 0.9), "pos": Vector3(s * (w * 0.5 - WALL_T * 0.5), thick * 0.5 + WALL_H * 0.5, 0)})
	elif kind == "corridor":
		# a roofed grey corridor you run straight through, like the obby's boxed sections
		for sx in [-1.0, 1.0]:
			props.append({"t": "wall", "size": Vector3(0.5, 3.4, l), "pos": Vector3(sx * (w * 0.5 - 0.25), thick * 0.5 + 1.7, 0)})
		# no lid on the corridor: the third-person camera has to see the runner inside
		props.append({"t": "wall", "size": Vector3(0.5, 2.6, l * 0.5), "pos": Vector3(w * 0.5 - 0.25, thick * 0.5 + 1.3, l * 0.22)})
	elif kind == "corner":
		# a screen wall beside the running line: step behind it and the chaser loses sight
		props.append({"t": "wall", "size": Vector3(WALL_T, WALL_H, l * 0.64), "pos": Vector3(w * 0.22, thick * 0.5 + WALL_H * 0.5, 0)})
	# ---- generic hazards on plain sections ----
	if hz != "none" and type == "normal" and kind == "" and prev_type in ["normal", "tilt", "beam", "moving", "crumble"] and i > 2:
		var hr = rng.randf()
		if hz == "all" and hr < 0.09 + 0.10 * d:
			hazard = "spinner"
			w = 6.0
			l = 6.0
		elif hr < 0.24 + 0.08 * d:
			hazard = "lava"
			w = max(w, 4.8)
			l = max(l, 4.6)
			lavas.append({"x": 0.0, "z": rng.randf_range(-l * 0.22, l * 0.22), "hx": (w - 0.15) * 0.5, "hz": 0.55})
	var turn = rng.randf_range(-1.0, 1.0) * lerp(0.22, 0.6, d)
	if forced_turn != null:
		turn = forced_turn
	yaw = clamp(yaw + turn, -1.5, 1.5)
	turn = abs(turn)
	var dh = rng.randf_range(-lerp(0.8, 2.2, d), lerp(0.5, 1.4, d))
	if rng.randf() < 0.35:
		dh = 0.0
	if is_fin or kind == "cpad" or type == "moving" or hazard == "spinner":
		dh = clamp(dh, -0.5, 0.5)
	if forced_dh != null:
		dh = forced_dh
	var gap = 1.2
	var off = 0.0
	var extent = (l * 0.5) * cos(turn) + (w * 0.5) * sin(turn)
	if forced_gap != null:
		gap = forced_gap
	else:
		var gm = 0.0
		var f = 0.0
		var reach = 0.0
		for _t in range(8):
			gm = max_gap(dh)
			f = lerp(0.42, 0.74, d) * rng.randf_range(0.85, 1.0)
			reach = gm * f
			gap = max(1.2, reach)
			off = rng.randf_range(-1.0, 1.0) * lerp(0.4, 1.5, d)
			if type == "moving":
				gap = min(gap, gm * 0.5)
				off = 0.0
			elif sqrt(gap * gap + off * off) > reach:
				gap = max(1.0, sqrt(max(0.5, reach * reach - off * off)))
			if gm * (1.0 - f) <= 1.5 * extent or dh > 0.6:
				break
			dh += 0.35
			if is_fin or kind == "cpad" or type == "moving" or hazard == "spinner":
				dh = clamp(dh, -0.5, 0.5)
	var dir = Vector3(sin(yaw), 0, -cos(yaw))
	var right = Vector3(cos(yaw), 0, sin(yaw))
	var ext_prev = (prev_l * 0.5) * cos(turn) + (prev_w * 0.5) * sin(turn)
	pos = pos + dir * (ext_prev + gap + l * 0.5) + right * off
	pos.y += dh
	if not is_fin and kind != "slidegap" and abs(dh) <= 0.25 and gap <= 2.3:
		# a short grey walkway joins the two stages, so the course is connected
		props.append({"t": "bridge", "size": Vector3(2.6, 0.5, gap + 0.7), "pos": Vector3(0, thick * 0.5 - 0.25, l * 0.5 + gap * 0.5)})
	var item = {"type": type, "pos": pos, "size": Vector3(w, thick, l), "yaw": yaw, "level": state.level, "gap": gap, "props": props, "lavas": lavas, "kind": kind}
	if tilt != Vector2.ZERO:
		item["tilt"] = tilt
	if slide_gap:
		item["slide_gap"] = true
	if type == "moving":
		item["amp"] = lerp(1.8, 3.2, d)
		item["speed"] = rng.randf_range(0.7, 1.1)
		item["phase"] = rng.randf() * TAU
	if hazard == "lava":
		item["hazard"] = "lava"
	elif hazard == "spinner":
		item["hazard"] = "spinner"
		item["spin"] = rng.randf_range(1.1, 1.9) * (1.0 if rng.randf() < 0.5 else -1.0)
	state.plats.append(item)
	if type == "checkpoint":
		state.cps.append(i)
	state.pos = pos
	state.yaw = yaw
	state.prev_w = w
	state.prev_l = l
	state.prev_type = type
	state.prev_ceil = false
	for pr in props:
		if pr.t == "ceil":
			state.prev_ceil = true
	state.min_y = min(state.min_y, pos.y)
	state.kill_y = state.min_y - 16.0
	return item

static func generate(p):
	var state = new_state(p)
	var levels = int(p.get("levels", 3))
	while true:
		if state.queue.empty() and state.level >= levels:
			break
		stepk(state)
	step(state, clamp(state.d0 + state.ramp * float(levels), 0.0, 1.0), "", true)
	return {"plats": state.plats, "kill_y": state.kill_y, "cps": state.cps, "seed": int(p.seed), "levels": levels}
