extends KinematicBody
# Third-person runner: WASD / arrows, Space jump, Shift run. Coyote time + jump buffer.

signal jumped
signal landed

const WALK = 8.0
const RUN = 10.5
const JUMP = 11.0
const GRAV = 30.0

var vel = Vector3.ZERO
var cam_yaw = 0.0
var coyote = 0.0
var buffer = 0.0
var was_floor = false
var enabled = true
var ride = Vector3.ZERO
var jump_held_prev = false
var model
var moved = false
# bot hooks (for automated testing)
var bot = false
var bot_dir = Vector3.ZERO
var bot_jump = false
var bot_run = false

func _ready():
	var cs = CollisionShape.new()
	var cap = CapsuleShape.new()
	cap.radius = 0.4
	cap.height = 1.0
	cs.shape = cap
	cs.rotation_degrees = Vector3(90, 0, 0)
	cs.translation = Vector3(0, 0.9, 0)
	add_child(cs)
	model = Spatial.new()
	add_child(model)
	var body = MeshInstance.new()
	var cm = CapsuleMesh.new()
	cm.radius = 0.4
	cm.mid_height = 1.0
	cm.radial_segments = 12
	cm.rings = 4
	body.mesh = cm
	body.rotation_degrees = Vector3(90, 0, 0)
	body.translation = Vector3(0, 0.9, 0)
	var m = SpatialMaterial.new()
	m.albedo_color = Color("d9d2c8")
	body.material_override = m
	model.add_child(body)
	var visor = MeshInstance.new()
	var vm = CubeMesh.new()
	vm.size = Vector3(0.52, 0.22, 0.3)
	visor.mesh = vm
	visor.translation = Vector3(0, 1.25, -0.28)
	var m2 = SpatialMaterial.new()
	m2.albedo_color = Color("c0392b")
	m2.emission_enabled = true
	m2.emission = Color("c0392b")
	m2.emission_energy = 0.6
	visor.material_override = m2
	model.add_child(visor)
	var pack = MeshInstance.new()
	var pm = CubeMesh.new()
	pm.size = Vector3(0.5, 0.6, 0.25)
	pack.mesh = pm
	pack.translation = Vector3(0, 0.95, 0.4)
	pack.material_override = m2
	model.add_child(pack)

func _approach(cur, target, step):
	var d = target - cur
	var l = d.length()
	if l <= step:
		return target
	return cur + d / l * step

func _physics_process(delta):
	if not enabled:
		return
	var move = Vector3.ZERO
	var run = false
	var jump_now = false
	if bot:
		move = bot_dir
		run = bot_run
		jump_now = bot_jump
	else:
		var ix = 0.0
		var iz = 0.0
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			iz += 1.0
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			iz -= 1.0
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			ix += 1.0
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			ix -= 1.0
		var fwd = Vector3(-sin(cam_yaw), 0, -cos(cam_yaw))
		var right = Vector3(cos(cam_yaw), 0, -sin(cam_yaw))
		move = fwd * iz + right * ix
		run = Input.is_key_pressed(KEY_SHIFT)
		jump_now = Input.is_key_pressed(KEY_SPACE)
	if move.length() > 1.0:
		move = move.normalized()
	if move.length() > 0.01:
		moved = true
	var speed = RUN if run else WALK
	var target = move * speed
	var on_floor = is_on_floor()
	var accel = 75.0 if on_floor else 28.0
	var h = Vector3(vel.x, 0, vel.z)
	if move.length() < 0.01 and not on_floor:
		accel = 6.0
	h = _approach(h, target, accel * delta)
	vel.x = h.x
	vel.z = h.z
	if on_floor:
		coyote = 0.12
	else:
		coyote -= delta
	var pressed = jump_now and not jump_held_prev
	jump_held_prev = jump_now
	if pressed:
		buffer = 0.12
	else:
		buffer -= delta
	if buffer > 0.0 and coyote > 0.0:
		vel.y = JUMP
		buffer = 0.0
		coyote = 0.0
		moved = true
		emit_signal("jumped")
		G.sfx("jump")
	vel.y -= GRAV * delta
	if vel.y > 0.0 and not jump_now:
		vel.y -= GRAV * 1.2 * delta
	vel.y = max(vel.y, -55.0)
	if ride != Vector3.ZERO:
		global_translate(ride)
	vel = move_and_slide(vel, Vector3.UP, true, 4, deg2rad(50))
	ride = Vector3.ZERO
	if is_on_floor():
		for i in range(get_slide_count()):
			var c = get_slide_collision(i)
			var o = c.collider
			if o and c.normal.y > 0.6 and o.has_method("step_on"):
				o.step_on()
				ride = o.frame_delta
	if is_on_floor() and not was_floor:
		emit_signal("landed")
		G.sfx("land")
	was_floor = is_on_floor()
	if move.length() > 0.1:
		var want = atan2(-move.x, -move.z)
		model.rotation.y = lerp_angle(model.rotation.y, want, clamp(14.0 * delta, 0, 1))
