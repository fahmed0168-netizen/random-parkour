extends KinematicBody
# One parkour platform. Types: start, normal, beam, moving, crumble, checkpoint, finish.
# v1.2: obby hazards - lava strips (damage over time) and spinning bars (hit + knockback).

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
var lava_rect = null
var spinner = null

func setup(d, mat, lava_mat = null, spin_mat = null):
	data = d
	var size = d.size
	base_pos = d.pos - Vector3(0, size.y * 0.5, 0)
	translation = base_pos
	rotation.y = -d.yaw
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
	if d.get("hazard", "") == "lava" and lava_mat:
		var sl = 1.1
		var strip = MeshInstance.new()
		var sm = CubeMesh.new()
		sm.size = Vector3(size.x - 0.15, 0.22, sl)
		strip.mesh = sm
		strip.translation = Vector3(0, size.y * 0.5 + 0.11, d.lava_z)
		strip.material_override = lava_mat
		add_child(strip)
		lava_rect = {"z": d.lava_z, "hw": (size.x - 0.15) * 0.5, "hl": sl * 0.5}
	elif d.get("hazard", "") == "spinner" and spin_mat:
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
			var wm = SpatialMaterial.new()
			wm.albedo_color = Color(1, 1, 1)
			wm.emission_enabled = true
			wm.emission = Color(1, 1, 1)
			wm.emission_energy = 0.5
			tip.material_override = wm
			root.add_child(tip)
		spinner = {"root": root, "len": bl, "speed": d.spin, "ang": randf() * TAU}
	set_physics_process(d.type == "moving" or d.type == "crumble" or spinner != null)

func on_lava(p):
	if lava_rect == null:
		return false
	var lp = to_local(p)
	var top = data.size.y * 0.5
	return abs(lp.x) < lava_rect.hw + 0.3 and abs(lp.z - lava_rect.z) < lava_rect.hl + 0.3 and lp.y > top - 0.5 and lp.y < top + 1.1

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
