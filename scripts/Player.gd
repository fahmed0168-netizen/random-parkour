extends KinematicBody
# Third-person runner. v1.2: no sprint (naturally fast), slide with stamina, snappier feel.

signal jumped
signal landed(impact)
signal bonked(power)

const CROUCH = 4.0
const WALK = 10.0
const JUMP = 11.0
const GRAV = 30.0
const SLIDE_BOOST = 15.0
const SLIDE_TIME = 0.9
const SLIDE_DRAIN = 34.0
const SLIDE_MIN = 12.0
const STAM_REGEN = 28.0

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
var bot_slide = false
var crouching = false
var sliding = false
var slide_t = 0.0
var slide_dir = Vector3.ZERO
var stamina = 100.0
var regen_delay = 0.0
var air_slide_t = 0.0
var cs
var cap
var step_acc = 0.0
var prev_vy = 0.0
var first_person = false
var speed_mul = 1.0
var grav_mul = 1.0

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

func _low_profile(on):
	if on:
		cap.height = 0.3
		cs.translation = Vector3(0, 0.55, 0)
		model.scale = Vector3(1.1, 0.55, 1.1)
	else:
		cap.height = 1.0
		cs.translation = Vector3(0, 0.9, 0)
		model.scale = Vector3(1, 1, 1)

func _set_crouch(c):
	if c == crouching:
		return
	crouching = c
	if c:
		_low_profile(true)
		G.sfx("crouch")
	else:
		_low_profile(false)

func _start_slide():
	sliding = true
	slide_t = 0.0
	air_slide_t = 0.0
	var hv = Vector3(vel.x, 0, vel.z)
	slide_dir = hv.normalized() if hv.length() > 0.1 else Vector3(-sin(cam_yaw), 0, -cos(cam_yaw))
	_low_profile(true)
	G.sfx("whoosh", rand_range(0.95, 1.08))

func _end_slide():
	sliding = false
	if not crouching:
		_low_profile(false)

func _edge_ok(p):
	var hit = get_world().direct_space_state.intersect_ray(p + Vector3(0, 0.35, 0), p + Vector3(0, -0.5, 0), [self])
	return not hit.empty()

func _physics_process(delta):
	if not enabled:
		return
	var move = Vector3.ZERO
	var jump_now = false
	var want_crouch = false
	var want_slide = false
	if bot:
		move = bot_dir
		jump_now = bot_jump
		want_crouch = bot_crouch
		want_slide = bot_slide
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
		jump_now = G.key_down("jump")
		want_crouch = G.key_down("crouch")
		want_slide = G.key_down("slide")
	if move.length() > 1.0:
		move = move.normalized()
	if move.length() > 0.01:
		moved = true
	var on_floor = is_on_floor()
	# ----- slide -----
	if sliding:
		slide_t += delta
		stamina = max(0.0, stamina - SLIDE_DRAIN * delta)
		regen_delay = 1.0
		if not on_floor:
			air_slide_t += delta
		else:
			air_slide_t = 0.0
		var sp = lerp(SLIDE_BOOST, WALK, clamp(slide_t / SLIDE_TIME, 0.0, 1.0))
		if move.length() > 0.01:
			slide_dir = slide_dir.linear_interpolate(move, clamp(2.5 * delta, 0, 1)).normalized()
		vel.x = slide_dir.x * sp
		vel.z = slide_dir.z * sp
		if not want_slide or stamina <= 0.0 or (air_slide_t > 0.45 and not on_floor):
			_end_slide()
	else:
		regen_delay -= delta
		if regen_delay <= 0.0:
			stamina = min(100.0, stamina + STAM_REGEN * delta)
		_set_crouch(want_crouch)
		if want_slide and not crouching and on_floor and stamina > SLIDE_MIN and Vector2(vel.x, vel.z).length() > 5.0:
			_start_slide()
	# ----- horizontal move -----
	var speed = (CROUCH if crouching else WALK) * speed_mul
	var target = move * speed
	var accel = 70.0 if on_floor else 26.0
	if move.length() < 0.01 and not on_floor:
		accel = 6.0
	if not sliding:
		var h = Vector3(vel.x, 0, vel.z)
		if not on_floor and h.length() > speed + 0.5 and move.length() > 0.01 and h.normalized().dot(move.normalized()) > 0.5:
			# keep slide-jump momentum in the air (the bot may still steer a plain jump)
			if not bot or h.length() > 11.0:
				accel = 0.0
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
		if sliding:
			_end_slide()  # slide-jump keeps the momentum already in vel
		emit_signal("jumped")
		G.sfx("jump", rand_range(0.95, 1.05))
	vel.y -= GRAV * grav_mul * delta
	if vel.y > 0.0 and not jump_now:
		vel.y -= GRAV * 1.2 * grav_mul * delta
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
	# head impact: clipping a low ceiling while rising costs a little health, never kills
	for i in range(get_slide_count()):
		var hc = get_slide_collision(i)
		if hc.normal.y < -0.6 and prev_vy > 1.0:
			emit_signal("bonked", prev_vy)
			break
	if is_on_floor() and not was_floor:
		var impact = -prev_vy
		emit_signal("landed", impact)
		G.sfx("landh" if impact > 14.0 else "land", rand_range(0.92, 1.08))
	was_floor = is_on_floor()
	if is_on_floor():
		var hs = Vector2(vel.x, vel.z).length()
		if hs > 1.0:
			step_acc += hs * delta
			var stride = 1.7 if (crouching or sliding) else 2.4
			if step_acc > stride:
				step_acc = 0.0
				if crouching or sliding:
					G.sfx("csstep", rand_range(0.9, 1.1), -4.0)
				else:
					G.sfx("step", rand_range(0.9, 1.15), -3.0)
		else:
			step_acc = 1.0
	if move.length() > 0.1:
		var want = atan2(-move.x, -move.z)
		model.rotation.y = lerp_angle(model.rotation.y, want, clamp(14.0 * delta, 0, 1))
