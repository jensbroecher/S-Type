extends CharacterBody3D

signal shield_changed(current: float, maximum: float)
signal damaged(amount: float)
signal destroyed

enum FlightState { ALIVE, CRASHING, DESTROYED }

@export var speed: float = 26.0
@export var acceleration: float = 175.0
@export var deceleration: float = 130.0
@export var max_shield: float = 100.0
@export var shield_regen_delay: float = 1.6
@export var shield_regen_rate: float = 9.0
@export var hit_shield_damage: float = 25.0
@export var crash_fall_accel: float = 7.5
@export var crash_max_fall_speed: float = 9.5
@export var crash_drift_speed: float = 5.0
@export var crash_duration: float = 2.15
@export var bullet_scene: PackedScene = preload("res://scenes/bullet.tscn")
@export var charged_bullet_scene: PackedScene = preload("res://scenes/charged_bullet.tscn")
const HomingMissileScript := preload("res://scripts/homing_missile.gd")

## Modules that rip away while the ship spirals down. Times are seconds into
## the crash; the hull itself detaches in the final detonation.
const CRASH_DETACH_STAGES: Array[Dictionary] = [
	{"time": 0.26, "kind": "wing_r", "impulse": Vector3(-1.5, 2.4, 9.0), "spin": Vector3(2.6, 1.4, 3.4), "scale": 0.85},
	{"time": 0.52, "kind": "weapons", "impulse": Vector3(5.5, -1.8, 2.5), "spin": Vector3(-2.2, 3.0, 2.8), "scale": 0.8},
	{"time": 0.80, "kind": "cockpit", "impulse": Vector3(-1.0, 6.0, -3.0), "spin": Vector3(3.2, -2.4, -2.2), "scale": 0.75},
	{"time": 1.06, "kind": "wing_l", "impulse": Vector3(-2.5, -2.6, -9.5), "spin": Vector3(-2.8, 1.8, -3.6), "scale": 0.85},
	{"time": 1.34, "kind": "engine", "impulse": Vector3(-9.5, 3.8, 4.0), "spin": Vector3(2.4, -3.4, 2.0), "scale": 1.05},
]

@onready var muzzle = $Muzzle
@onready var ship: ModularShip = $ModularShip

var shield: float = 100.0
## Debug (F9 menu): when true, take_hit() ignores all damage.
var debug_invulnerable: bool = false
var charge_time: float = 0.0
var is_charging: bool = false
var state: FlightState = FlightState.ALIVE
var controls_enabled: bool = true
## Current input direction (rebuilt each physics frame from the move axes).
var direction: Vector3 = Vector3.ZERO
## When true, the ship flies overhead in the top-down plane but keeps the
## side-view axis: forward/shooting is world +X (screen-right) and W/S moves
## in depth (world -Z/+Z, up/down-screen). Altitude is locked to Y = 0.
var top_down: bool = false
## Set by main.gd at the phase transition; _topdown_blend 0..1 animates the
## ship rotation into its top-down attitude (visual only, gameplay is instant).
var _topdown_blend: float = 0.0
const MAX_CHARGE_TIME := 1.5
const MIN_CHARGE_TIME := 0.5

var _engine_hum_player: AudioStreamPlayer
var _engine_wash_player: AudioStreamPlayer
var _charge_audio_player: AudioStreamPlayer
var _hit_invuln_timer: float = 0.0
var _missile_cooldown: float = 0.0
var _shield_regen_wait: float = 0.0
const MISSILE_COOLDOWN_TIME := 0.55

var _crash_timer: float = 0.0
var _crash_detach_stage: int = 0
var _crash_puff_timer: float = 0.0
var _crash_debris: Array[RigidBody3D] = []
var _debris_ember_timer: float = 0.0
var _final_origin: Vector3 = Vector3.ZERO
var _final_burst_timer: float = 0.0
var _final_burst_count: int = 0


func _ready() -> void:
	shield = max_shield
	_setup_engine_audio()
	_setup_charge_audio()


## Locks steering/weapons and silences the engines while a menu is open.
func set_controls_enabled(enabled: bool) -> void:
	if controls_enabled == enabled:
		return
	controls_enabled = enabled
	if not enabled:
		velocity = Vector3.ZERO
		is_charging = false
		charge_time = 0.0
		ship.set_charge_ratio(0.0)
		_update_charge_audio(0.0, false)
		if _engine_hum_player and _engine_hum_player.playing:
			_engine_hum_player.stop()
		if _engine_wash_player and _engine_wash_player.playing:
			_engine_wash_player.stop()
	else:
		if _engine_hum_player and not _engine_hum_player.playing:
			_engine_hum_player.play()
		if _engine_wash_player and not _engine_wash_player.playing:
			_engine_wash_player.play()


func _setup_engine_audio() -> void:
	_engine_hum_player = AudioStreamPlayer.new()
	_engine_hum_player.name = "EngineHumAudio"
	_engine_hum_player.stream = Sfx.get_engine_hum_stream()
	_engine_hum_player.volume_db = -16.0
	_engine_hum_player.pitch_scale = 1.0
	add_child(_engine_hum_player)
	_engine_hum_player.play()

	_engine_wash_player = AudioStreamPlayer.new()
	_engine_wash_player.name = "EngineWashAudio"
	_engine_wash_player.stream = Sfx.get_engine_wash_stream()
	_engine_wash_player.volume_db = -30.0
	_engine_wash_player.pitch_scale = 1.0
	add_child(_engine_wash_player)
	_engine_wash_player.play()


func _update_engine_audio(delta: float, vx_norm: float, vy_norm: float) -> void:
	if _engine_hum_player == null or _engine_wash_player == null:
		return

	var k: float = 1.0 - exp(-7.5 * delta)
	var maneuver: float = absf(vy_norm)

	# Forward boost spools the turbine up; flying backwards drops it into a
	# lower drag rumble. Pitch range kept narrow (±~15%) so the loop stays
	# musical instead of chipmunking under boost.
	var target_hum_pitch: float = 1.0 + maneuver * 0.04
	var target_hum_db: float = -17.0 + maneuver * 1.0
	if vx_norm >= 0.0:
		target_hum_pitch += vx_norm * 0.16
		target_hum_db += vx_norm * 4.5
	else:
		target_hum_pitch += vx_norm * 0.13
		target_hum_db += vx_norm * 1.8
	if top_down:
		# In top-down the wash does the talking (forward flight = screen-right).
		var fwd_norm: float = clampf(velocity.x / maxf(speed, 1.0), -1.0, 1.0)
		target_hum_pitch += fwd_norm * 0.07
		target_hum_db += fwd_norm * 2.0

	_engine_hum_player.pitch_scale = lerpf(_engine_hum_player.pitch_scale, clampf(target_hum_pitch, 0.82, 1.22), k)
	_engine_hum_player.volume_db = lerpf(_engine_hum_player.volume_db, target_hum_db, k)

	# Secondary thruster wash: bright afterburner rush when flying faster, deeper retro-thruster wash when reversing.
	var target_wash_pitch: float = 1.0
	var target_wash_db: float = -30.0 + maneuver * 3.0
	if vx_norm > 0.02:
		target_wash_pitch = lerpf(1.08, 1.32, vx_norm)
		target_wash_db = lerpf(-27.0, -16.0, vx_norm)
	elif vx_norm < -0.02:
		var rev: float = -vx_norm
		target_wash_pitch = lerpf(0.86, 0.74, rev)
		target_wash_db = lerpf(-27.0, -17.0, rev)
	if top_down:
		# Forward flight in top-down drives the afterburner wash instead.
		var tfwd: float = clampf(velocity.x / maxf(speed, 1.0), -1.0, 1.0)
		if tfwd > 0.02:
			target_wash_pitch = lerpf(1.08, 1.34, tfwd)
			target_wash_db = lerpf(-27.0, -15.5, tfwd)
		elif tfwd < -0.02:
			target_wash_pitch = lerpf(0.86, 0.74, -tfwd)
			target_wash_db = lerpf(-27.0, -17.0, -tfwd)

	_engine_wash_player.pitch_scale = lerpf(_engine_wash_player.pitch_scale, target_wash_pitch, k)
	_engine_wash_player.volume_db = lerpf(_engine_wash_player.volume_db, target_wash_db, k)


func _physics_process(delta: float) -> void:
	if state == FlightState.CRASHING:
		_physics_crash(delta)
		return
	if state != FlightState.ALIVE:
		return
	if not controls_enabled:
		return

	# Responsive 8-way arcade movement with smooth acceleration & crisp stopping
	var input_dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	# get_axis(negative, positive): F (near) = -1, E (far) = +1. Negate so
	# E drives -Z (away from camera) and F drives +Z (toward camera).
	var raw_depth: float = -Input.get_axis("depth_near", "depth_far")
	if top_down:
		# Top-down plane viewed from a tilted overhead camera: W/S still drives
		# depth on the ground (-Z up-screen / +Z down-screen).
		direction = Vector3(input_dir.x, 0.0, input_dir.y)
	else:
		direction = Vector3(input_dir.x, -input_dir.y, raw_depth)
	if direction.length() > 1.0:
		direction = direction.normalized()

	var target_vx: float = direction.x * speed
	var rate_x: float = acceleration if absf(direction.x) > 0.01 else deceleration

	velocity.x = move_toward(velocity.x, target_vx, rate_x * delta)

	if top_down:
		# Depth flight on the ground plane: W/S (and E/F as a fallback) moves
		# between the near/far lanes; altitude stays locked at Y = 0.
		var td_depth: float = clampf(direction.z + raw_depth, -1.0, 1.0)
		var target_vz_td: float = td_depth * speed * 0.62
		var rate_z_td: float = acceleration if absf(td_depth) > 0.01 else deceleration
		velocity.z = move_toward(velocity.z, target_vz_td, rate_z_td * delta)
		velocity.y = move_toward(velocity.y, 0.0, deceleration * delta)
	else:
		var target_vy: float = direction.y * speed
		var rate_y: float = acceleration if absf(direction.y) > 0.01 else deceleration
		# Depth flight: E pushes away from the camera (-Z), F pulls toward it (+Z),
		# so the player can slip between near and far enemy lanes.
		var target_vz: float = direction.z * speed * 0.62
		var rate_z: float = acceleration if absf(direction.z) > 0.01 else deceleration
		velocity.y = move_toward(velocity.y, target_vy, rate_y * delta)
		velocity.z = move_toward(velocity.z, target_vz, rate_z * delta)

	# Smooth banking roll (X) and subtle pitch (Z) based on actual vertical velocity
	var vy_norm: float = 0.0 if top_down else clampf(velocity.y / maxf(speed, 1.0), -1.0, 1.0)
	var target_roll: float = vy_norm * deg_to_rad(42.0)
	var target_pitch: float = vy_norm * deg_to_rad(10.0)
	# In top-down, bank with depth (Z) velocity instead of altitude velocity so
	# strafing toward/away from the camera visibly tilts the ship.
	var vz_norm_bank: float = clampf(velocity.z / maxf(speed * 0.62, 1.0), -1.0, 1.0)
	if top_down:
		target_roll = vz_norm_bank * -deg_to_rad(30.0)
		target_pitch = 0.0
	ship.rotation.x = lerp_angle(ship.rotation.x, target_roll, minf(delta * 10.0, 1.0))
	ship.rotation.z = lerp_angle(ship.rotation.z, target_pitch, minf(delta * 10.0, 1.0))
	# Yaw lean while flying in/out of the screen so depth motion reads visually.
	var vz_norm: float = clampf(velocity.z / maxf(speed * 0.62, 1.0), -1.0, 1.0)
	var target_yaw: float = -vz_norm * deg_to_rad(26.0)
	ship.rotation.y = lerp_angle(ship.rotation.y, target_yaw, minf(delta * 8.0, 1.0))

	# Drive engine thruster flames & dynamic engine audio based on horizontal thrust
	var vx_norm: float = clampf(velocity.x / maxf(speed, 1.0), -1.0, 1.0)
	var target_thrust: float = 0.95 + vx_norm * 0.65 + absf(vy_norm) * 0.2
	ship.set_thrust(target_thrust)
	_update_engine_audio(delta, vx_norm, vy_norm)

	move_and_slide()

	if top_down:
		_topdown_blend = minf(_topdown_blend + delta * 0.35, 1.0)
		# The ship keeps its side-view attitude (nose +X, screen-right); the
		# banking/attitude work above already blends it into the overhead view,
		# so just settle the nose level and lock altitude/depth bounds.
		ship.rotation.z = lerp_angle(ship.rotation.z, 0.0, minf(delta * 6.0, 1.0))
		ship.rotation.y = lerp_angle(ship.rotation.y, 0.0, minf(delta * 8.0, 1.0))
		global_position.y = lerpf(global_position.y, 0.0, minf(delta * 2.5, 1.0))
		# Clamp against the visible ground plane (Y = 0) of the tilted overhead
		# camera. _get_screen_rect() intersects Z = 0, which is wrong here.
		var td_rect: Vector4 = _get_ground_rect()
		var td_margin: float = 5.4 * ship.ship_scale
		global_position.x = clampf(global_position.x, td_rect.x + td_margin, td_rect.z - td_margin)
		global_position.z = clampf(global_position.z, td_rect.y + td_margin, td_rect.w - td_margin)
	else:
		_topdown_blend = 0.0
		# Dynamically clamp right up to the visible camera edges at any aspect ratio.
		# The camera follows the ship vertically, so the visible plane shifts too.
		var rect := _get_screen_rect()  # (min_x, min_y, max_x, max_y) on Z = 0
		var margin_x: float = 5.4 * ship.ship_scale
		var margin_y: float = 2.0 * ship.ship_scale
		var min_x: float = rect.x + margin_x
		var max_x: float = rect.z - margin_x
		var min_y: float = rect.y + margin_y
		var max_y: float = rect.w - margin_y
		var center_x: float = (rect.x + rect.z) * 0.5
		var center_y: float = (rect.y + rect.w) * 0.5
		if max_x < min_x:
			min_x = center_x - 4.0
			max_x = center_x + 4.0
		if max_y < min_y:
			min_y = center_y - 4.0
			max_y = center_y + 4.0
		global_position.x = clampf(global_position.x, min_x, max_x)
		global_position.y = clampf(global_position.y, min_y, max_y)
		global_position.z = clampf(global_position.z, -10.0, 10.0)


## Visible ground-plane rectangle as (min_x, min_z, max_x, max_z) on Y = 0.
## Used in top-down, where the old Z = 0 intersection in _get_screen_rect()
## produces wrong bounds and lets the ship leave the view.
func _get_ground_rect() -> Vector4:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return Vector4(-30.0, -18.0, 30.0, 18.0)
	var vp: Vector2 = get_viewport().get_visible_rect().size
	if cam.projection == Camera3D.PROJECTION_ORTHOGONAL:
		var half_h: float = cam.size * 0.5
		var half_w: float = half_h * vp.x / maxf(vp.y, 1.0)
		return Vector4(cam.global_position.x - half_w, cam.global_position.z - half_h, cam.global_position.x + half_w, cam.global_position.z + half_h)
	var min_x: float = 100000.0
	var min_z: float = 100000.0
	var max_x: float = -100000.0
	var max_z: float = -100000.0
	for c in [Vector2(0.0, 0.0), Vector2(vp.x, 0.0), Vector2(0.0, vp.y), Vector2(vp.x, vp.y)]:
		var origin: Vector3 = cam.project_ray_origin(c)
		var dir: Vector3 = cam.project_ray_normal(c)
		if absf(dir.y) < 0.0001:
			continue
		var hit: Vector3 = origin + dir * (-origin.y / dir.y)
		min_x = minf(min_x, hit.x); max_x = maxf(max_x, hit.x)
		min_z = minf(min_z, hit.z); max_z = maxf(max_z, hit.z)
	return Vector4(min_x, min_z, max_x, max_z)


## Visible gameplay-plane rectangle as (min_x, min_y, max_x, max_y).
func _get_screen_rect() -> Vector4:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return Vector4(-30.0, -18.0, 30.0, 18.0)
	var vp: Vector2 = get_viewport().get_visible_rect().size
	if cam.projection == Camera3D.PROJECTION_ORTHOGONAL:
		var half_h: float = cam.size * 0.5
		var half_w: float = half_h * vp.x / maxf(vp.y, 1.0)
		var cx: float = cam.global_position.x
		var cy: float = cam.global_position.y
		return Vector4(cx - half_w, cy - half_h, cx + half_w, cy + half_h)
	# Intersect the four viewport corner rays with the gameplay plane (Z = 0),
	# so clamping stays accurate for any aspect ratio, camera tilt or follow.
	var min_x: float = 100000.0
	var min_y: float = 100000.0
	var max_x: float = -100000.0
	var max_y: float = -100000.0
	var corners: Array[Vector2] = [
		Vector2(0.0, 0.0), Vector2(vp.x, 0.0),
		Vector2(0.0, vp.y), Vector2(vp.x, vp.y),
	]
	for c in corners:
		var origin: Vector3 = cam.project_ray_origin(c)
		var dir: Vector3 = cam.project_ray_normal(c)
		if absf(dir.z) < 0.0001:
			continue
		var hit: Vector3 = origin + dir * (-origin.z / dir.z)
		min_x = minf(min_x, hit.x)
		max_x = maxf(max_x, hit.x)
		min_y = minf(min_y, hit.y)
		max_y = maxf(max_y, hit.y)
	return Vector4(min_x, min_y, max_x, max_y)


func _setup_charge_audio() -> void:
	_charge_audio_player = AudioStreamPlayer.new()
	_charge_audio_player.name = "ChargeAudio"
	_charge_audio_player.stream = Sfx.get_charge_loop_stream()
	_charge_audio_player.volume_db = -24.0
	_charge_audio_player.pitch_scale = 0.75
	add_child(_charge_audio_player)


func _update_charge_audio(ratio: float, active: bool) -> void:
	if _charge_audio_player == null:
		return
	if active and charge_time >= MIN_CHARGE_TIME:
		if not _charge_audio_player.playing:
			_charge_audio_player.play()
		var r: float = clampf(ratio, 0.0, 1.0)
		var pulse: float = 0.0
		if r >= 0.99:
			pulse = sin(Time.get_ticks_msec() * 0.025) * 0.06
		_charge_audio_player.pitch_scale = lerpf(0.75, 2.15, pow(r, 0.85)) + pulse
		_charge_audio_player.volume_db = lerpf(-22.0, -8.5, pow(r, 0.65))
	else:
		if _charge_audio_player.playing:
			_charge_audio_player.stop()


func _process(delta: float) -> void:
	if state == FlightState.CRASHING:
		_update_crash_fx(delta)
		return
	if state == FlightState.DESTROYED:
		_update_final_bursts(delta)
		return
	if not controls_enabled:
		return

	if Input.is_action_just_pressed("fire"):
		is_charging = true
		charge_time = 0.0
		fire_normal_bullet()

	if Input.is_action_pressed("fire") and is_charging:
		charge_time = minf(charge_time + delta, MAX_CHARGE_TIME)
		var ratio: float = charge_time / MAX_CHARGE_TIME
		ship.set_charge_ratio(ratio)
		_update_charge_audio(ratio, true)

	if Input.is_action_just_released("fire"):
		if charge_time >= MIN_CHARGE_TIME:
			fire_charged_bullet()
		is_charging = false
		charge_time = 0.0
		ship.set_charge_ratio(0.0)
		_update_charge_audio(0.0, false)

	if _missile_cooldown > 0.0:
		_missile_cooldown = maxf(_missile_cooldown - delta, 0.0)
	if Input.is_action_just_pressed("fire_missile") and _missile_cooldown <= 0.0:
		_missile_cooldown = MISSILE_COOLDOWN_TIME
		fire_homing_missiles()

	# Shield slowly refills once the craft has gone unhit for a short delay.
	if _shield_regen_wait > 0.0:
		_shield_regen_wait = maxf(_shield_regen_wait - delta, 0.0)
	elif shield < max_shield:
		var prev_shield: float = shield
		shield = minf(shield + shield_regen_rate * delta, max_shield)
		if int(prev_shield) != int(shield) or is_equal_approx(shield, max_shield):
			shield_changed.emit(shield, max_shield)

	if _hit_invuln_timer > 0.0:
		_hit_invuln_timer = maxf(_hit_invuln_timer - delta, 0.0)
		ship.visible = _hit_invuln_timer <= 0.0 or int(floor(_hit_invuln_timer * 24.0)) % 2 == 0


func fire_homing_missiles() -> void:
	Sfx.play_missile_detach(self)
	var parent := get_parent()
	if parent == null:
		return

	# Pick up to two distinct enemies so upper & lower missiles split targets when possible.
	var candidates: Array[Node3D] = []
	var enemies := parent.get_node_or_null("Enemies")
	if enemies != null:
		for child in enemies.get_children():
			if child is Node3D and is_instance_valid(child):
				var e := child as Node3D
				if e.has_method("is_targetable") and not e.is_targetable():
					continue
				# Top-down arena (XZ): allow targets by Z as well as X.
				if e.global_position.x > -40.0 and e.global_position.x < 46.0 and e.global_position.z > -34.0 and e.global_position.z < 26.0:
					candidates.append(e)
		candidates.sort_custom(func(a: Node3D, b: Node3D) -> bool:
			return global_position.distance_squared_to(a.global_position) < global_position.distance_squared_to(b.global_position)
		)

	var sides: Array[float] = [1.0, -1.0]
	for i in range(sides.size()):
		var side: float = sides[i]
		var missile = HomingMissileScript.new()
		missile.launch_side = side
		missile.initial_velocity = velocity
		if i < candidates.size():
			missile.preferred_target = candidates[i]
		elif not candidates.is_empty():
			missile.preferred_target = candidates[0]
		parent.add_child(missile)
		if top_down:
			# Overhead: detach sideways on the ground plane (-Z/+Z lanes).
			missile.launch_axis = Vector3(0, 0, side)
			missile.global_position = Vector3(global_position.x + 0.4, global_position.y, global_position.z + side * 0.9)
		else:
			missile.global_position = Vector3(global_position.x - 0.15, global_position.y + side * 0.45, 0.0)


func take_hit(amount: int = 1) -> void:
	if debug_invulnerable:
		return
	if state != FlightState.ALIVE:
		return
	if _hit_invuln_timer > 0.0:
		return
	_hit_invuln_timer = 0.65
	_shield_regen_wait = shield_regen_delay
	var damage: float = hit_shield_damage * float(maxi(amount, 1))
	shield = maxf(shield - damage, 0.0)
	shield_changed.emit(shield, max_shield)
	damaged.emit(damage)
	Sfx.play_hit(self)
	if shield <= 0.0:
		_begin_crash()


# ---------------------------------------------------------------------------
# Crash sequence: lose altitude -> staged break-up -> final detonation
# ---------------------------------------------------------------------------

func _get_root() -> Node:
	return get_tree().current_scene if get_tree().current_scene else get_parent()


func _begin_crash() -> void:
	if state != FlightState.ALIVE:
		return
	state = FlightState.CRASHING
	_crash_timer = 0.0
	_crash_detach_stage = 0
	_crash_puff_timer = 0.0
	_debris_ember_timer = 0.0
	_hit_invuln_timer = 0.0
	ship.visible = true

	# Controls & weapons go offline.
	is_charging = false
	charge_time = 0.0
	ship.set_charge_ratio(0.0)
	_update_charge_audio(0.0, false)
	collision_layer = 0
	collision_mask = 0
	set_deferred("collision_layer", 0)
	set_deferred("collision_mask", 0)

	var root := _get_root()
	if root:
		ExplosionVFX.spawn(
			root,
			global_position + Vector3(randf_range(-0.5, 0.5), randf_range(-0.3, 0.3), 0.6),
			0.8
		)
	Sfx.play_explosion(self, false)


func _physics_crash(delta: float) -> void:
	_crash_timer += delta
	var progress: float = clampf(_crash_timer / maxf(crash_duration, 0.1), 0.0, 1.0)

	# Lift is gone: the craft drops, drifts backwards and noses into a roll.
	velocity.x = move_toward(velocity.x, -crash_drift_speed * (0.35 + 0.65 * progress), 14.0 * delta)
	velocity.y = move_toward(velocity.y, -crash_max_fall_speed, crash_fall_accel * delta)
	velocity.z = move_toward(velocity.z, 0.0, 8.0 * delta)
	global_position += velocity * delta
	global_position.z = clampf(global_position.z, -10.0, 10.0)

	var wobble: float = sin(_crash_timer * 9.0) * (1.0 - progress * 0.4)
	var target_roll: float = lerpf(0.0, -deg_to_rad(58.0), smoothstep(0.0, 0.85, progress)) + wobble * 0.12
	var target_pitch: float = lerpf(0.0, -deg_to_rad(34.0), smoothstep(0.05, 0.9, progress)) + wobble * 0.05
	ship.rotation.x = lerp_angle(ship.rotation.x, target_roll, minf(delta * 4.5, 1.0))
	ship.rotation.z = lerp_angle(ship.rotation.z, target_pitch, minf(delta * 4.2, 1.0))
	ship.rotation.y = lerp_angle(ship.rotation.y, deg_to_rad(16.0 * progress), minf(delta * 2.5, 1.0))

	# Thrusters sputter and die.
	var sputter: float = 0.3 + 0.35 * absf(sin(_crash_timer * 17.0)) * (1.0 - progress)
	ship.set_thrust(sputter)
	_fade_engine_audio()

	# Staged break-up: modules rip away one after another.
	while _crash_detach_stage < CRASH_DETACH_STAGES.size():
		var stage: Dictionary = CRASH_DETACH_STAGES[_crash_detach_stage]
		if _crash_timer < float(stage["time"]):
			break
		_crash_detach_stage += 1
		_detach_stage(stage)

	# Final detonation once the ship has fallen far enough, or if it is about
	# to leave the bottom of the screen.
	var rect: Vector4 = _get_screen_rect()
	if _crash_timer >= crash_duration or global_position.y < rect.y - 3.0:
		_finish_crash()


func _fade_engine_audio() -> void:
	if _engine_hum_player and _engine_hum_player.playing:
		_engine_hum_player.pitch_scale = lerpf(_engine_hum_player.pitch_scale, 0.42, 0.08)
		_engine_hum_player.volume_db = lerpf(_engine_hum_player.volume_db, -42.0, 0.07)
	if _engine_wash_player and _engine_wash_player.playing:
		_engine_wash_player.pitch_scale = lerpf(_engine_wash_player.pitch_scale, 0.48, 0.08)
		_engine_wash_player.volume_db = lerpf(_engine_wash_player.volume_db, -50.0, 0.07)


func _stop_engine_audio() -> void:
	if _engine_hum_player and _engine_hum_player.playing:
		_engine_hum_player.stop()
	if _engine_wash_player and _engine_wash_player.playing:
		_engine_wash_player.stop()


func _detach_stage(stage: Dictionary) -> void:
	var root := _get_root()
	if root == null:
		return
	var debris: RigidBody3D = ship.detach_for_debris(
		String(stage["kind"]),
		root,
		velocity,
		stage["impulse"],
		stage["spin"]
	)
	if debris == null:
		return
	_crash_debris.append(debris)
	ExplosionVFX.spawn(root, debris.global_position, float(stage.get("scale", 0.8)))
	Sfx.play_explosion(self, false)


func _update_crash_fx(delta: float) -> void:
	var progress: float = clampf(_crash_timer / maxf(crash_duration, 0.1), 0.0, 1.0)
	_update_debris_trails(delta, progress)

	# Small secondary blasts popping along the hull while it falls.
	_crash_puff_timer -= delta
	if _crash_puff_timer <= 0.0:
		_crash_puff_timer = lerpf(0.17, 0.09, progress)
		var root := _get_root()
		if root:
			var local_off := Vector3(randf_range(-1.6, 1.3), randf_range(-0.6, 0.6), 0.5)
			var world_off: Vector3 = ship.global_transform.basis * local_off
			ExplosionVFX.spawn(
				root,
				global_position + world_off,
				randf_range(0.24, 0.42) * lerpf(0.85, 1.25, progress)
			)


func _finish_crash() -> void:
	state = FlightState.DESTROYED
	_final_origin = global_position
	var root := _get_root()
	var crash_velocity: Vector3 = velocity
	velocity = Vector3.ZERO

	# Blow the remaining hull clear as burning wreckage.
	if root:
		ship.detach_for_debris(
			"hull",
			root,
			crash_velocity,
			Vector3(randf_range(-6.0, -2.5), randf_range(4.0, 7.0), randf_range(-3.0, 3.0)),
			Vector3(randf_range(-3.5, 3.5), randf_range(-3.5, 3.5), randf_range(-3.5, 3.5))
		)
		# White-hot core detonation plus a wide secondary fireball.
		ExplosionVFX.spawn_white(root, global_position, 2.35)
		ExplosionVFX.spawn(
			root,
			global_position + Vector3(randf_range(-1.6, 1.6), randf_range(-1.0, 1.0), 0.8),
			1.9
		)
		# Primary blast also catches nearby hostiles.
		var enemies := root.get_node_or_null("Enemies")
		if enemies:
			for child in enemies.get_children():
				if child is Node3D and is_instance_valid(child):
					if (child as Node3D).global_position.distance_to(global_position) <= 11.0 and child.has_method("take_damage"):
						child.take_damage(999)

	ship.visible = false
	_stop_engine_audio()
	_final_burst_count = 7
	_final_burst_timer = 0.05
	Sfx.play_explosion(self, true)
	destroyed.emit()


func _update_final_bursts(delta: float) -> void:
	_update_debris_trails(delta, 1.0)
	if _final_burst_count <= 0:
		return
	_final_burst_timer -= delta
	if _final_burst_timer > 0.0:
		return
	_final_burst_count -= 1
	_final_burst_timer = randf_range(0.07, 0.15)
	var root := _get_root()
	if root == null:
		return
	var off := Vector3(randf_range(-3.8, 3.8), randf_range(-3.0, 2.6), randf_range(-1.0, 2.0))
	var scale_mult: float = randf_range(0.95, 1.75) if _final_burst_count > 3 else randf_range(0.55, 0.95)
	ExplosionVFX.spawn(root, _final_origin + off, scale_mult)
	if _final_burst_count % 2 == 0:
		Sfx.play_explosion(self, _final_burst_count == 6)


## Burning embers trailing off detached debris; also cleans debris up once it
## has fallen well below the view.
func _update_debris_trails(delta: float, progress: float) -> void:
	_debris_ember_timer -= delta
	var spawn_ember: bool = _debris_ember_timer <= 0.0
	if spawn_ember:
		_debris_ember_timer = lerpf(0.18, 0.28, progress)

	var free_y: float = _get_screen_rect().y - 14.0
	var i: int = _crash_debris.size() - 1
	while i >= 0:
		var d: RigidBody3D = _crash_debris[i]
		if d == null or not is_instance_valid(d):
			_crash_debris.remove_at(i)
			i -= 1
			continue
		if d.global_position.y < free_y:
			d.queue_free()
			_crash_debris.remove_at(i)
			i -= 1
			continue
		i -= 1

	if spawn_ember and not _crash_debris.is_empty():
		var root := _get_root()
		if root:
			var pick: RigidBody3D = _crash_debris[randi() % _crash_debris.size()]
			if is_instance_valid(pick):
				ExplosionVFX.spawn(
					root,
					pick.global_position + Vector3(randf_range(-0.5, 0.5), randf_range(-0.4, 0.5), 0.4),
					randf_range(0.15, 0.27)
				)


func _get_fire_positions() -> Array[Vector3]:
	var positions := ship.get_muzzle_global_positions()
	if positions.is_empty():
		positions.append(muzzle.global_position)
	return positions


func fire_normal_bullet() -> void:
	Sfx.play_laser(self)
	for pos in _get_fire_positions():
		var bullet = bullet_scene.instantiate()
		get_parent().add_child(bullet)
		bullet.global_position = pos
		# Top-down bolts keep the side-view direction: screen-right (+X).
		if top_down:
			bullet.set("direction", Vector3.RIGHT)


func fire_charged_bullet() -> void:
	Sfx.play_charged_shot(self)
	var positions := _get_fire_positions()
	var center_pos := Vector3.ZERO
	for pos in positions:
		center_pos += pos
	center_pos /= float(positions.size())

	var bullet = charged_bullet_scene.instantiate()
	get_parent().add_child(bullet)
	if top_down:
		bullet.global_position = center_pos
		bullet.set("direction", Vector3.RIGHT)
	else:
		bullet.global_position = Vector3(center_pos.x, center_pos.y, 0.0)
