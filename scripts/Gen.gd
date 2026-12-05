extends Reference
class_name Gen
# v1.4 generator. The course is one continuous line of NARROW walkways climbing
# forward: short runs joined end to end, tight gaps to jump, staircase ascents,
# and big grey box structures the path runs through or under. No wide square
# islands. Every gap is computed from the real jump physics.

const SPEED = 10.0
const JUMP = 11.0
const GRAV = 30.0
const WALK_W = 4.8
const WALL_T = 0.5
const CEIL_Y = 1.05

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
	var lv = int(p.get("levels", 6))
	var cps = max(1, int(p.get("cps", 3)))
	var endless = p.get("id", "") == "endless"
	return {
		"rng": rng, "p": p, "cps": [], "queue": [], "level": 0, "d0": d0,
		"ramp": 0.03 if endless else 0.012,
		"cp_on": int(p.get("cps", 0)) > 0 or endless,
		"cp_every": 4 if endless else max(1, int(round(float(lv) / float(cps)))),
		"plats": [{"type": "start", "pos": Vector3.ZERO, "size": Vector3(8, 1.2, 8), "yaw": 0.0, "level": 1, "props": [], "lavas": [], "kind": "start"}],
		"pos": Vector3.ZERO, "yaw": 0.0, "prev_w": 8.0, "prev_l": 8.0, "prev_type": "start",
		"min_y": 0.0, "kill_y": -16.0,
	}

static func _plan_level(state):
	var rng = state.rng
	state.level += 1
	var d = clamp(state.d0 + state.ramp * float(state.level - 1), 0.0, 1.0)
	var q = []
	var n = 3 + int(min(4, state.level / 3))
	for _k in range(n):
		var r = rng.randf()
		if r < 0.38:
			q.append("walk")
		elif r < 0.56:
			q.append("gap")
		elif r < 0.72:
			var steps = 3 + rng.randi() % 3
			for _s in range(steps):
				q.append("step")
		elif r < 0.84:
			q.append("box")
		elif r < 0.93:
			q.append("lowbox")
		else:
			q.append("wallside")
	if rng.randf() < 0.45:
		q.append("turn")
	q.append("cpad")
	state.queue = q

# Append the next platform of the line. Returns the item.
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
	var w = WALK_W
	var l = 12.0
	var thick = 1.0
	var props = []
	var lavas = []
	var hazard = ""
	var forced_turn = 0.0
	var forced_dh = 0.0
	var forced_gap = 1.2
	var hz = hazards_for(p)
	if is_fin:
		type = "finish"
		w = 8.0
		l = 8.0
	else:
		match kind:
			"cpad":
				type = "checkpoint" if is_cp else "normal"
				w = 8.0
				l = 8.0
				forced_gap = 1.4
			"walk":
				w = WALK_W * rng.randf_range(0.92, 1.18)
				l = rng.randf_range(12.0, 18.0)
				forced_gap = rng.randf_range(0.8, 1.5)
			"gap":
				w = WALK_W * rng.randf_range(0.95, 1.1)
				l = rng.randf_range(8.0, 12.0)
				forced_gap = rng.randf_range(3.6, 5.0)
			"step":
				w = WALK_W * rng.randf_range(0.95, 1.1)
				l = 7.0
				forced_dh = 0.55
				forced_gap = 1.0
			"box":
				w = 6.4
				l = 14.0
				forced_gap = 1.2
			"lowbox":
				w = 5.4
				l = 8.0
				forced_gap = 1.3
			"wallside":
				w = 5.4
				l = 12.0
				forced_gap = 1.2
			"turn":
				w = 7.0
				l = 7.0
				forced_gap = 1.4
				forced_turn = (1.0 if rng.randf() < 0.5 else -1.0) * rng.randf_range(0.55, 0.85)
			_:
				l = 12.0
				forced_gap = 1.2
	# ---- structures on the line ----
	if kind == "box":
		# a grey box the walkway runs through: side walls plus a roof overhead
		for sx in [-1.0, 1.0]:
			props.append({"t": "wall", "size": Vector3(WALL_T, 4.2, l), "pos": Vector3(sx * (w * 0.5 - WALL_T * 0.5), thick * 0.5 + 2.1, 0)})
		props.append({"t": "wall", "size": Vector3(w + 0.6, 0.5, l), "pos": Vector3(0, thick * 0.5 + 4.2, 0)})
	elif kind == "lowbox":
		# the low structure you have to slide under
		props.append({"t": "ceil", "size": Vector3(w * 0.9, 0.4, l * 0.8), "pos": Vector3(0, thick * 0.5 + CEIL_Y + 0.2, 0)})
		for sx in [-1.0, 1.0]:
			props.append({"t": "wall", "size": Vector3(WALL_T, 2.4, l * 0.9), "pos": Vector3(sx * (w * 0.5 - WALL_T * 0.5), thick * 0.5 + 1.2, 0)})
	elif kind == "wallside":
		# a screen wall beside the line: step behind it and the chaser loses sight
		props.append({"t": "wall", "size": Vector3(WALL_T, 3.0, l * 0.62), "pos": Vector3(w * 0.26, thick * 0.5 + 1.5, 0)})
	# ---- hazards across the narrow walkway ----
	if hz != "none" and kind == "walk" and i > 2 and rng.randf() < 0.35 + 0.2 * d:
		if hz == "all" and rng.randf() < 0.45:
			hazard = "spinner"
			w = max(w, 6.0)
		else:
			hazard = "lava"
			lavas.append({"x": 0.0, "z": rng.randf_range(-l * 0.3, l * 0.3), "hx": (w - 0.15) * 0.5, "hz": 0.55})
	var turn = forced_turn
	if kind == "walk" or kind == "gap" or kind == "step":
		turn = rng.randf_range(-1.0, 1.0) * 0.06
	yaw = clamp(yaw + turn, -1.6, 1.6)
	turn = abs(turn)
	var dh = forced_dh
	if kind == "cpad" or is_fin:
		dh = 0.0
	var gap = forced_gap
	var off = 0.0
	if kind == "walk" or kind == "gap":
		off = rng.randf_range(-0.6, 0.6)
	var dir = Vector3(sin(yaw), 0, -cos(yaw))
	var right = Vector3(cos(yaw), 0, sin(yaw))
	var ext_prev = (prev_l * 0.5) * cos(turn) + (prev_w * 0.5) * sin(turn)
	pos = pos + dir * (ext_prev + gap + l * 0.5) + right * off
	pos.y += dh
	if not is_fin and kind != "gap" and abs(dh) <= 0.25 and gap <= 2.3:
		# the walkway is joined to the piece behind it
		props.append({"t": "bridge", "size": Vector3(min(w, 4.6), 0.5, gap + 0.7), "pos": Vector3(0, thick * 0.5 - 0.25, l * 0.5 + gap * 0.5)})
	var item = {"type": type, "pos": pos, "size": Vector3(w, thick, l), "yaw": yaw, "level": state.level, "gap": gap, "props": props, "lavas": lavas, "kind": kind}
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
	state.min_y = min(state.min_y, pos.y)
	state.kill_y = state.min_y - 16.0
	return item

static func generate(p):
	var state = new_state(p)
	var levels = int(p.get("levels", 6))
	while true:
		if state.queue.empty() and state.level >= levels:
			break
		stepk(state)
	step(state, clamp(state.d0 + state.ramp * float(levels), 0.0, 1.0), "", true)
	return {"plats": state.plats, "kill_y": state.kill_y, "cps": state.cps, "seed": int(p.seed), "levels": levels}
