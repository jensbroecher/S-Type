extends CharacterBody3D

@export var speed: float = 26.0
@export var acceleration: float = 175.0
@export var deceleration: float = 130.0
@export var bullet_scene: PackedScene = preload("res://scenes/bullet.tscn")
@export var charged_bullet_scene: PackedScene = preload("res://scenes/charged_bullet.tscn")
const HomingMissileScript := preload("res://scripts/homing_missile.gd")

@onready var muzzle = $Muzzle
@onready var ship: ModularShip = $ModularShip

var charge_time: float = 0.0
var is_charging: bool = false
const MAX_CHARGE_TIME := 1.5
const MIN_CHARGE_TIME := 0.5

var _engine_hum_player: AudioStreamPlayer
var _engine_wash_player: AudioStreamPlayer
var _charge_audio_player: AudioStreamPlayer
var _hit_invuln_timer: float = 0.0
var _missile_cooldown: float = 0.0
const MISSILE_COOLDOWN_TIME := 0.55


func _ready() -> void:
	_setup_engine_audio()
	_setup_charge_audio()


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

	# Forward boost raises turbine pitch & power; flying backwards drops pitch into a lower drag rumble.
	var target_hum_pitch: float = 1.0 + maneuver * 0.08
	var target_hum_db: float = -16.0 + maneuver * 1.4
	if vx_norm >= 0.0:
		target_hum_pitch += vx_norm * 0.48
		target_hum_db += vx_norm * 6.5
	else:
		target_hum_pitch += vx_norm * 0.32
		target_hum_db += vx_norm * 2.5

	_engine_hum_player.pitch_scale = lerpf(_engine_hum_player.pitch_scale, clampf(target_hum_pitch, 0.58, 1.65), k)
	_engine_hum_player.volume_db = lerpf(_engine_hum_player.volume_db, target_hum_db, k)

	# Secondary thruster wash: bright afterburner rush when flying faster, deeper retro-thruster wash when reversing.
	var target_wash_pitch: float = 1.0
	var target_wash_db: float = -30.0 + maneuver * 4.0
	if vx_norm > 0.02:
		target_wash_pitch = lerpf(1.12, 1.68, vx_norm)
		target_wash_db = lerpf(-28.0, -12.5, vx_norm)
	elif vx_norm < -0.02:
		var rev: float = -vx_norm
		target_wash_pitch = lerpf(0.76, 0.54, rev)
		target_wash_db = lerpf(-27.0, -13.5, rev)

	_engine_wash_player.pitch_scale = lerpf(_engine_wash_player.pitch_scale, target_wash_pitch, k)
	_engine_wash_player.volume_db = lerpf(_engine_wash_player.volume_db, target_wash_db, k)


func _physics_process(delta: float) -> void:
	# Responsive 8-way arcade movement with smooth acceleration & crisp stopping
	var input_dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var direction := Vector3(input_dir.x, -input_dir.y, 0.0)
	if direction.length() > 1.0:
		direction = direction.normalized()

	var target_vx: float = direction.x * speed
	var target_vy: float = direction.y * speed
	var rate_x: float = acceleration if absf(direction.x) > 0.01 else deceleration
	var rate_y: float = acceleration if absf(direction.y) > 0.01 else deceleration

	velocity.x = move_toward(velocity.x, target_vx, rate_x * delta)
	velocity.y = move_toward(velocity.y, target_vy, rate_y * delta)
	velocity.z = 0.0

	# Smooth banking roll (X) and subtle pitch (Z) based on actual vertical velocity
	var vy_norm: float = clampf(velocity.y / maxf(speed, 1.0), -1.0, 1.0)
	var target_roll: float = vy_norm * deg_to_rad(42.0)
	var target_pitch: float = vy_norm * deg_to_rad(10.0)
	ship.rotation.x = lerp_angle(ship.rotation.x, target_roll, minf(delta * 10.0, 1.0))
	ship.rotation.z = lerp_angle(ship.rotation.z, target_pitch, minf(delta * 10.0, 1.0))

	# Drive engine thruster flames & dynamic engine audio based on horizontal thrust
	var vx_norm: float = clampf(velocity.x / maxf(speed, 1.0), -1.0, 1.0)
	var target_thrust: float = 0.95 + vx_norm * 0.65 + absf(vy_norm) * 0.2
	ship.set_thrust(target_thrust)
	_update_engine_audio(delta, vx_norm, vy_norm)

	move_and_slide()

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
	global_position.z = 0.0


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
	if active and charge_time > 0.08:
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
				if e.global_position.x > -40.0 and e.global_position.x < 46.0:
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
		missile.global_position = Vector3(global_position.x - 0.15, global_position.y + side * 0.45, 0.0)


func take_hit(_amount: int = 1) -> void:
	if _hit_invuln_timer > 0.0:
		return
	_hit_invuln_timer = 0.65
	Sfx.play_hit(self)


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


func fire_charged_bullet() -> void:
	Sfx.play_charged_shot(self)
	var positions := _get_fire_positions()
	var center_pos := Vector3.ZERO
	for pos in positions:
		center_pos += pos
	center_pos /= float(positions.size())

	var bullet = charged_bullet_scene.instantiate()
	get_parent().add_child(bullet)
	bullet.global_position = Vector3(center_pos.x, center_pos.y, 0.0)
