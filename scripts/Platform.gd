extends KinematicBody
# One parkour platform. Types: start, normal, beam, moving, crumble, checkpoint, finish.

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

func setup(d, mat):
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
	set_physics_process(d.type == "moving" or d.type == "crumble")

func _physics_process(delta):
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
