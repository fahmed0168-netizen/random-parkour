extends Reference
class_name Gen
# Random parkour course generator. Every gap is computed from the real jump
# physics (speed, jump velocity, gravity) so a course is always completable.

const SPEED = 8.0
const JUMP = 11.0
const GRAV = 30.0

static func max_gap(dh):
	var disc = JUMP * JUMP - 2.0 * GRAV * dh
	if disc < 0.0:
		return 0.0
	return SPEED * (JUMP + sqrt(disc)) / GRAV

static func generate(p):
	var rng = RandomNumberGenerator.new()
	rng.seed = int(p.seed)
	var n = int(p.count)
	var d = clamp((float(p.diff) - 1.0) / 9.0, 0.0, 1.0)
	var cps = []
	if p.cps > 0:
		for k in range(1, int(p.cps) + 1):
			var idx = int(round(float(k) * (n + 1) / float(int(p.cps) + 1)))
			idx = int(clamp(idx, 1, n))
			if not (idx in cps):
				cps.append(idx)
	var plats = []
	plats.append({"type": "start", "pos": Vector3.ZERO, "size": Vector3(8, 1.2, 8), "yaw": 0.0})
	var pos = Vector3.ZERO
	var yaw = 0.0
	var prev_w = 8.0
	var prev_l = 8.0
	var prev_type = "start"
	for i in range(1, n + 2):
		var is_fin = (i == n + 1)
		var is_cp = (i in cps)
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
			if prev_type == "start" or prev_type == "checkpoint":
				pass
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
		var turn = rng.randf_range(-1.0, 1.0) * lerp(0.3, 0.9, d)
		yaw = clamp(yaw + turn, -1.5, 1.5)
		turn = abs(turn)
		var dh = rng.randf_range(-lerp(0.8, 2.2, d), lerp(0.5, 1.4, d))
		if rng.randf() < 0.35:
			dh = 0.0
		if is_cp or is_fin or type == "moving":
			dh = clamp(dh, -0.5, 0.5)
		var gm = max_gap(dh)
		var f = lerp(0.42, 0.8, d) * rng.randf_range(0.85, 1.0)
		var reach = gm * f
		var gap = max(1.2, reach)
		var off = rng.randf_range(-1.0, 1.0) * lerp(0.5, 2.2, d)
		if type == "moving":
			gap = min(gap, gm * 0.5)
			off = 0.0
		elif sqrt(gap * gap + off * off) > reach:
			gap = max(1.0, sqrt(max(0.5, reach * reach - off * off)))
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
		plats.append(item)
		prev_w = w
		prev_l = l
		prev_type = type
	var min_y = 0.0
	for it in plats:
		min_y = min(min_y, it.pos.y)
	return {"plats": plats, "kill_y": min_y - 16.0, "cps": cps, "seed": int(p.seed)}
