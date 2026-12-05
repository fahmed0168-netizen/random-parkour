extends KinematicBody
# Third-person runner: WASD / arrows, Space jump, Shift run. Coyote time + jump buffer.

signal jumped
signal landed(impact)

const CROUCH = 3.0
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
var bot_crouch = false
var crouching = false
var sprint_on = false
var sprint_prev = false
var cs
var cap
var step_acc = 0.0
var prev_vy = 0.0
var first_person = false

func _ready():
	cs = CollisionShape.new()
	cap = CapsuleShape.new()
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

func _set_crouch(c):
	if c == crouching:
		return
	crouching = c
	if c:
		cap.height = 0.3
		cs.translation = Vector3(0, 0.55, 0)
		model.scale = Vector3(1, 0.72, 1)
		G.sfx("crouch")
	else:
		cap.height = 1.0
		cs.translation = Vector3(0, 0.9, 0)
		model.scale = Vector3(1, 1, 1)

func _edge_ok(p):
	var hit = get_world().direct_space_state.intersect_ray(p + Vector3(0, 0.35, 0), p + Vector3(0, -0.5, 0), [self])
	return not hit.empty()

func _physics_process(delta):
	if not enabled:
		return
	var move = Vector3.ZERO
	var run = false
	var jump_now = false
	var want_crouch = false
	if bot:
		move = bot_dir
		run = bot_run
		jump_now = bot_jump
		want_crouch = bot_crouch
	else:
		var ix = 0.0
		var iz = 0.0
		if G.key_down("fwd"):
			iz += 1.0
		if G.key_down("back"):
			iz -= 1.0
		if G.key_down("right"):
			ix += 1.0
		if G.key_down("left"):
			ix -= 1.0
		var fwd = Vector3(-sin(cam_yaw), 0, -cos(cam_yaw))
		var right = Vector3(cos(cam_yaw), 0, -sin(cam_yaw))
		move = fwd * iz + right * ix
		var sp = G.key_down("sprint")
		if G.s.sprint_toggle:
			if sp and not sprint_prev:
				sprint_on = not sprint_on
			if move.length() < 0.01:
				sprint_on = false
			run = sprint_on
		else:
			run = sp
		sprint_prev = sp
		jump_now = G.key_down("jump")
		want_crouch = G.key_down("crouch")
	_set_crouch(want_crouch)
	if crouching:
		run = false
		sprint_on = false
	if move.length() > 1.0:
		move = move.normalized()
	if move.length() > 0.01:
		moved = true
	var speed = RUN if run else (CROUCH if crouching else WALK)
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
		G.sfx("jump", rand_range(0.95, 1.05))
	vel.y -= GRAV * delta
	if vel.y > 0.0 and not jump_now:
		vel.y -= GRAV * 1.2 * delta
	vel.y = max(vel.y, -55.0)
	if ride != Vector3.ZERO:
		global_translate(ride)
	if crouching and on_floor and vel.y <= 0.1:
		var dd = Vector3(vel.x, 0, vel.z) * delta
		if dd.length() > 0.0001 and not _edge_ok(translation + dd):
			var okx = _edge_ok(translation + Vector3(dd.x, 0, 0))
			var okz = _edge_ok(translation + Vector3(0, 0, dd.z))
			if not okx:
				vel.x = 0.0
			if not okz:
				vel.z = 0.0
			if okx and okz:
				vel.x = 0.0
				vel.z = 0.0
	prev_vy = vel.y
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
		var impact = -prev_vy
		emit_signal("landed", impact)
		G.sfx("landh" if impact > 14.0 else "land", rand_range(0.92, 1.08))
	was_floor = is_on_floor()
	if is_on_floor():
		var hs = Vector2(vel.x, vel.z).length()
		if hs > 1.0:
			step_acc += hs * delta
			var stride = 1.7 if crouching else (2.6 if hs > 9.0 else 2.2)
			if step_acc > stride:
				step_acc = 0.0
				if crouching:
					G.sfx("csstep", rand_range(0.9, 1.1), -4.0)
				else:
					G.sfx("step", rand_range(0.9, 1.15), -3.0)
		else:
			step_acc = 1.0
	if move.length() > 0.1:
		var want = atan2(-move.x, -move.z)
		model.rotation.y = lerp_angle(model.rotation.y, want, clamp(14.0 * delta, 0, 1))
