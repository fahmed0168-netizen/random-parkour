extends Reference
class_name Gen
# Random parkour course generator. Every gap is computed from the real jump
# physics (speed, jump velocity, gravity) so a course is always completable.
# v1.2: stateful step() so endless mode can keep generating ahead.

const SPEED = 10.0
const JUMP = 11.0
const GRAV = 30.0

static func max_gap(dh):
	var disc = JUMP * JUMP - 2.0 * GRAV * dh
	if disc < 0.0:
		return 0.0
	return SPEED * (JUMP + sqrt(disc)) / GRAV

# "none" | "lava" | "all"
static func hazards_for(p):
	var h = p.get("hazards", "")
	if h != "":
		return h
	match p.get("id", ""):
		"easy":
			return "lava"
		"medium", "hard", "endless":
			return "all"
	return "none"

static func new_state(p):
	var rng = RandomNumberGenerator.new()
	rng.seed = int(p.seed)
	var n = int(p.count)
	var cps = []
	if p.cps > 0:
		for k in range(1, int(p.cps) + 1):
			var idx = int(round(float(k) * (n + 1) / float(int(p.cps) + 1)))
			idx = int(clamp(idx, 1, n))
			if not (idx in cps):
				cps.append(idx)
	return {
		"rng": rng, "n": n, "p": p, "cps": cps,
		"plats": [{"type": "start", "pos": Vector3.ZERO, "size": Vector3(8, 1.2, 8), "yaw": 0.0}],
		"pos": Vector3.ZERO, "yaw": 0.0, "prev_w": 8.0, "prev_l": 8.0, "prev_type": "start",
		"min_y": 0.0, "kill_y": -16.0,
	}

# Append platform i (1-based). is_fin / is_cp mark finish and checkpoint platforms.
static func step(state, i, d, is_fin = false, is_cp = false):
	var rng = state.rng
	var p = state.p
	var yaw = state.yaw
	var pos = state.pos
	var prev_w = state.prev_w
	var prev_l = state.prev_l
	var prev_type = state.prev_type
	var type = "normal"
	var w = lerp(5.4, 2.2, d) * rng.randf_range(0.9, 1.2)
	var l = lerp(5.0, 2.4, d) * rng.randf_range(0.9, 1.25)
	var thick = 1.0
	if is_fin:
		type = "finish"
		w = 9.0
		l = 9.0
	elif is_cp:
		type = "checkpoint"
		w = 6.0
		l = 6.0
	else:
		var calm = prev_type in ["moving", "crumble", "beam", "start", "checkpoint"]
		var r = rng.randf()
		var pm = 0.0
		var pc = 0.0
		var pb = 0.0
		if p.moving and d > 0.1:
			pm = 0.18 * (0.5 if calm and prev_type in ["moving"] else 1.0)
		if p.crumble:
			pc = (0.10 + 0.12 * d) * (0.4 if prev_type == "crumble" else 1.0)
		if d > 0.25:
			pb = 0.10 + 0.14 * d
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
	# hazards on plain platforms only, never next to start/checkpoint
	var hazard = ""
	var hz = hazards_for(p)
	if hz != "none" and type == "normal" and prev_type != "start" and prev_type != "checkpoint" and i > 2:
		var hr = rng.randf()
		if hz == "all" and hr < 0.09 + 0.10 * d:
			hazard = "spinner"
			w = 6.0
			l = 6.0
		elif hr < 0.30 + 0.08 * d:
			hazard = "lava"
			w = max(w, 4.8)
			l = max(l, 4.6)
	var turn = rng.randf_range(-1.0, 1.0) * lerp(0.3, 0.9, d)
	yaw = clamp(yaw + turn, -1.5, 1.5)
	turn = abs(turn)
	var dh = rng.randf_range(-lerp(0.8, 2.2, d), lerp(0.5, 1.4, d))
	if rng.randf() < 0.35:
		dh = 0.0
	if is_cp or is_fin or type == "moving" or hazard == "spinner":
		dh = clamp(dh, -0.5, 0.5)
	# feasibility: the jump's actual landing point (gm past the takeoff edge) must
	# land on the platform, not past its far edge: gm <= gap + 1.5 * extent.
	# raise the target (shorter flight) until that holds.
	var extent = (l * 0.5) * cos(turn) + (w * 0.5) * sin(turn)
	var gm = 0.0
	var f = 0.0
	var reach = 0.0
	var gap = 1.2
	var off = 0.0
	for _t in range(8):
		gm = max_gap(dh)
		f = lerp(0.42, 0.74, d) * rng.randf_range(0.85, 1.0)
		reach = gm * f
		gap = max(1.2, reach)
		off = rng.randf_range(-1.0, 1.0) * lerp(0.5, 2.2, d)
		if type == "moving":
			gap = min(gap, gm * 0.5)
			off = 0.0
		elif sqrt(gap * gap + off * off) > reach:
			gap = max(1.0, sqrt(max(0.5, reach * reach - off * off)))
		if gm * (1.0 - f) <= 1.5 * extent or dh > 0.6:
			break
		dh += 0.35
		if is_cp or is_fin or type == "moving" or hazard == "spinner":
			dh = clamp(dh, -0.5, 0.5)
	var dir = Vector3(sin(yaw), 0, -cos(yaw))
	var right = Vector3(cos(yaw), 0, sin(yaw))
	var ext_prev = (prev_l * 0.5) * cos(turn) + (prev_w * 0.5) * sin(turn)
	pos = pos + dir * (ext_prev + gap + l * 0.5) + right * off
	pos.y += dh
	var item = {"type": type, "pos": pos, "size": Vector3(w, thick, l), "yaw": yaw}
	if type == "moving":
		item["amp"] = lerp(1.8, 3.2, d)
		item["speed"] = rng.randf_range(0.7, 1.1)
		item["phase"] = rng.randf() * TAU
	if hazard == "lava":
		item["hazard"] = "lava"
		item["lava_z"] = rng.randf_range(-l * 0.22, l * 0.22)
	elif hazard == "spinner":
		item["hazard"] = "spinner"
		item["spin"] = rng.randf_range(1.1, 1.9) * (1.0 if rng.randf() < 0.5 else -1.0)
	state.plats.append(item)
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
	var n = state.n
	var d = clamp((float(p.diff) - 1.0) / 9.0, 0.0, 1.0)
	for i in range(1, n + 2):
		step(state, i, d, i == n + 1, i in state.cps)
	return {"plats": state.plats, "kill_y": state.kill_y, "cps": state.cps, "seed": int(p.seed)}
