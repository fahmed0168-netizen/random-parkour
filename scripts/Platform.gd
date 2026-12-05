extends KinematicBody
# One parkour platform. Types: start, normal, beam, moving, crumble, stair, rare, checkpoint, finish.
# v1.3: stage props (hiding walls, roll-way ceilings) and lava layouts
# (a strip, a checkerboard of squares, a big hole block).

var data
var base_pos
var t = 0.0
var frame_delta = Vector3.ZERO
var state = 0
var st_t = 0.0
var fall_v = 0.0
var mesh
var shape
var snd_played = false
var lavas = []
var spinner = null
var prop_meshes = []

func _add_box(sz, off, mat, solid = true):
	var mi = MeshInstance.new()
	var cm = CubeMesh.new()
	cm.size = sz
	mi.mesh = cm
	mi.translation = off
	mi.material_override = mat
	add_child(mi)
	prop_meshes.append(mi)
	if solid:
		var sh = CollisionShape.new()
		var bs = BoxShape.new()
		bs.extents = sz * 0.5
		sh.shape = bs
		sh.translation = off
		add_child(sh)
	return mi

func setup(d, mat, lava_mat = null, spin_mat = null, wall_mat = null):
	data = d
	var size = d.size
	base_pos = d.pos - Vector3(0, size.y * 0.5, 0)
	translation = base_pos
	rotation = Vector3(d.tilt.x, -d.yaw, d.tilt.y) if d.has("tilt") else Vector3(0, -d.yaw, 0)
	mesh = MeshInstance.new()
	var cm = CubeMesh.new()
	cm.size = size
	mesh.mesh = cm
	mesh.material_override = mat
	add_child(mesh)
	shape = CollisionShape.new()
	var bs = BoxShape.new()
	bs.extents = size * 0.5
	shape.shape = bs
	add_child(shape)
	add_to_group("plat")
	var wm = wall_mat if wall_mat != null else mat
	for pr in d.get("props", []):
		# walkway bridges are made of the same studded brick as the stage floor
		_add_box(pr.size, pr.pos, mat if pr.t == "bridge" else wm)
	for lr in d.get("lavas", []):
		var strip = MeshInstance.new()
		var sm = CubeMesh.new()
		sm.size = Vector3(lr.hx * 2.0, 0.22, lr.hz * 2.0)
		strip.mesh = sm
		strip.translation = Vector3(lr.x, size.y * 0.5 + 0.11, lr.z)
		strip.material_override = lava_mat
		add_child(strip)
		lavas.append(lr)
	if d.get("hazard", "") == "spinner" and spin_mat:
		var root = Spatial.new()
		root.translation = Vector3(0, size.y * 0.5 + 0.62, 0)
		add_child(root)
		var pole = MeshInstance.new()
		var pm = CylinderMesh.new()
		pm.top_radius = 0.12
		pm.bottom_radius = 0.16
		pm.height = 0.62
		pm.radial_segments = 8
		pole.mesh = pm
		pole.translation = Vector3(0, -0.31, 0)
		pole.material_override = spin_mat
		root.add_child(pole)
		var bar = MeshInstance.new()
		var bm = CubeMesh.new()
		var bl = min(5.6, size.x - 0.4)
		bm.size = Vector3(bl, 0.34, 0.34)
		bar.mesh = bm
		bar.material_override = spin_mat
		root.add_child(bar)
		for e in [-1, 1]:
			var tip = MeshInstance.new()
			var tm = CubeMesh.new()
			tm.size = Vector3(0.5, 0.4, 0.4)
			tip.mesh = tm
			tip.translation = Vector3(e * (bl * 0.5 - 0.2), 0, 0)
			var tw = SpatialMaterial.new()
			tw.albedo_color = Color(1, 1, 1)
			tw.emission_enabled = true
			tw.emission = Color(1, 1, 1)
			tw.emission_energy = 0.5
			tip.material_override = tw
			root.add_child(tip)
		spinner = {"root": root, "len": bl, "speed": d.spin, "ang": randf() * TAU}
	set_physics_process(d.type == "moving" or d.type == "crumble" or spinner != null)

func on_lava(p):
	if lavas.empty():
		return false
	var lp = to_local(p)
	var top = data.size.y * 0.5
	if lp.y < top - 0.5 or lp.y > top + 1.1:
		return false
	for lr in lavas:
		if abs(lp.x - lr.x) < lr.hx + 0.25 and abs(lp.z - lr.z) < lr.hz + 0.25:
			return true
	return false

func spinner_hit(p):
	if spinner == null:
		return false
	var lp = spinner.root.to_local(p)
	if abs(lp.y - 0.15) > 0.75:
		return false
	return abs(lp.x) < spinner.len * 0.5 + 0.25 and abs(lp.z) < 0.62

func spinner_dir():
	# world-space push direction for knockback (perpendicular to bar)
	var d = spinner.root.global_transform.basis.x
	return Vector3(-d.z, 0, d.x).normalized()

func _physics_process(delta):
	if spinner != null:
		spinner.ang += spinner.speed * delta
		spinner.root.rotation.y = spinner.ang
	if data.type == "moving":
		t += delta
		var right = global_transform.basis.x
		var old = translation
		var off = right * (data.amp * sin(t * data.speed + data.phase))
		translation = base_pos + off
		frame_delta = translation - old
	elif data.type == "crumble":
		if state == 1:
			st_t += delta
			mesh.translation = Vector3(rand_range(-0.04, 0.04), rand_range(-0.03, 0.03), rand_range(-0.04, 0.04))
			if st_t > 0.65:
				state = 2
				st_t = 0.0
				fall_v = 0.0
				mesh.translation = Vector3.ZERO
				shape.set_deferred("disabled", true)
		elif state == 2:
			st_t += delta
			fall_v += 25.0 * delta
			translation.y -= fall_v * delta
			if st_t > 1.8:
				state = 3
				st_t = 0.0
				visible = false
		elif state == 3:
			st_t += delta
			if st_t > 3.5:
				reset()

func step_on():
	if data.type == "crumble" and state == 0:
		state = 1
		st_t = 0.0
		G.sfx("crumble")

func reset():
	state = 0
	st_t = 0.0
	visible = true
	translation = base_pos
	mesh.translation = Vector3.ZERO
	shape.set_deferred("disabled", false)
	if data.type == "moving":
		t = 0.0
