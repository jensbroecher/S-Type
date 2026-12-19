extends Camera3D

## Smoothly tracks the player's ship so the camera rises and dips with it.
## Because the megacity is real 3D geometry at many depths, moving the camera
## automatically shifts every background layer in perspective at its own rate.

@export var target_path: NodePath = NodePath("../Player")
@export var follow_y: float = 0.32
@export var velocity_lookahead: float = 0.045
@export var max_offset_y: float = 5.5
@export var follow_x: float = 0.04
@export var max_offset_x: float = 1.4
@export var follow_z: float = 0.35
@export var max_offset_z: float = 4.5
## Top-down mode: when the target reports top_down, the camera swings up and
## back to a tilted overhead pose (a slight isometric view) that still reads
## left-to-right: screen-right is world +X and screen-up is world -Z. The
## camera sits high (+Y) and toward the viewer (+Z), looking down-forward.
@export var top_down: bool = false
@export var top_down_height: float = 62.0
@export var top_down_elevation_deg: float = 52.0
@export var top_down_transition: float = 0.55
@export var smoothing: float = 3.2
## Side-view framing: the camera orbits the gameplay origin by these angles
## instead of looking dead-on, so the city and ships read as 3D. Negative
## yaw places the camera left of centre looking slightly ahead (+X).
## Disable to keep the transform authored in the scene.
@export var use_side_angle: bool = true
@export var side_yaw_deg: float = -11.0
@export var side_pitch_deg: float = 10.0
@export var side_distance: float = 66.0
@export var side_target: Vector3 = Vector3(0.0, -1.2, 0.0)

var _target: Node3D
var _base_pos: Vector3 = Vector3.ZERO
var _offset_x: float = 0.0
var _offset_y: float = 0.0
var _offset_z: float = 0.0
var _td_blend: float = 0.0
var _side_pos: Vector3 = Vector3.ZERO
var _side_basis: Basis = Basis.IDENTITY

# Cinematic override (boss intros). The gameplay pose keeps updating
# underneath; the cinematic shot blends over it (or hard-cuts to it).
var _cine_active: bool = false
var _cine_xform: Transform3D = Transform3D.IDENTITY
var _cine_fov: float = 40.0
var _cine_blend: float = 0.0
var _cine_blend_speed: float = 1.0
var _cine_applied: bool = false
var _game_xform: Transform3D = Transform3D.IDENTITY
var _base_fov: float = 34.0


## Frame a cinematic shot from `pos` looking at `look`. `cut` snaps to it
## immediately (a hard cut); otherwise the camera blends over `blend_time`.
func set_cinematic_shot(pos: Vector3, look: Vector3, fov_deg: float = 40.0, cut: bool = false, blend_time: float = 0.8) -> void:
	_cine_active = true
	var up := Vector3.UP
	if absf((look - pos).normalized().dot(up)) > 0.98:
		up = Vector3(0.0, 0.0, -1.0)
	_cine_xform = Transform3D(Basis.IDENTITY, pos).looking_at(look, up)
	_cine_fov = fov_deg
	_cine_blend_speed = 1.0 / maxf(blend_time, 0.05)
	if cut:
		_cine_blend = 1.0


## Hand the camera back to gameplay framing over `blend_time` seconds.
func end_cinematic(blend_time: float = 1.2) -> void:
	_cine_active = false
	_cine_blend_speed = 1.0 / maxf(blend_time, 0.05)


func is_cinematic() -> bool:
	return _cine_active or _cine_blend > 0.0


func _ready() -> void:
	if use_side_angle:
		var b := Basis.from_euler(Vector3(deg_to_rad(-side_pitch_deg), deg_to_rad(side_yaw_deg), 0.0))
		var forward: Vector3 = -b.z
		global_transform = Transform3D(b, side_target - forward * side_distance)
	_base_fov = fov
	_base_pos = position
	_side_pos = position
	_side_basis = global_transform.basis
	_target = get_node_or_null(target_path) as Node3D


func _process(delta: float) -> void:
	# Undo last frame's cinematic override so gameplay framing continues
	# from its own pose.
	if _cine_applied:
		global_transform = _game_xform
		_cine_applied = false
	_update_gameplay_pose(delta)
	_game_xform = global_transform
	var want: float = 1.0 if _cine_active else 0.0
	_cine_blend = move_toward(_cine_blend, want, _cine_blend_speed * delta)
	if _cine_blend > 0.0005:
		var e: float = _cine_blend * _cine_blend * (3.0 - 2.0 * _cine_blend)
		global_transform = _game_xform.interpolate_with(_cine_xform, e)
		fov = lerpf(_base_fov, _cine_fov, e)
		_cine_applied = true
	else:
		fov = _base_fov


func _update_gameplay_pose(delta: float) -> void:
	if _target == null or not is_instance_valid(_target):
		_target = get_node_or_null(target_path) as Node3D
		if _target == null:
			return

	var target_y: float = _target.global_position.y
	var target_x: float = _target.global_position.x
	var vy: float = 0.0
	if _target is CharacterBody3D:
		vy = (_target as CharacterBody3D).velocity.y

	var want_y: float = clampf(target_y * follow_y + vy * velocity_lookahead, -max_offset_y, max_offset_y)
	var want_x: float = clampf(target_x * follow_x, -max_offset_x, max_offset_x)
	# Drift toward the player's depth lane so near/far parallax stays readable.
	var want_z: float = clampf(_target.global_position.z * follow_z, -max_offset_z, max_offset_z)

	var k: float = 1.0 - exp(-smoothing * delta)
	_offset_y = lerpf(_offset_y, want_y, k)
	_offset_x = lerpf(_offset_x, want_x, k)
	_offset_z = lerpf(_offset_z, want_z, k)

	# Side-view pose: keep the authored look direction, only the position drifts.
	var side_want_pos: Vector3 = _base_pos + Vector3(_offset_x, _offset_y, _offset_z)

	# Top-down pose: a tilted overhead/isometric view looking along -Z
	# (screen-right = +X) from `top_down_height`, following gently in X/Z.
	var elev: float = deg_to_rad(top_down_elevation_deg)
	var td_want_pos := Vector3(
		clampf(target_x * 0.25, -6.0, 6.0),
		sin(elev) * top_down_height,
		clampf(_target.global_position.z * 0.30, -5.0, 5.0) + cos(elev) * top_down_height
	)
	# Basis: X = screen-right (+X). Camera looks along -Z (basis column 3 is
	# backward), so forward = (0, -sin, -cos): pitched DOWN toward the arena
	# and toward -Z. Y (up-screen) = (0, cos, -sin) tilts back toward -Z.
	var td_basis := Basis(
		Vector3(1, 0, 0),
		Vector3(0, cos(elev), -sin(elev)),
		Vector3(0, sin(elev), cos(elev))
	)

	var want_blend: float = 1.0 if top_down else 0.0
	var was_blending: bool = _td_blend > 0.001 and _td_blend < 0.999
	_td_blend = move_toward(_td_blend, want_blend, top_down_transition * delta)

	if _td_blend <= 0.001:
		_side_pos = side_want_pos
		position = side_want_pos
		global_transform.basis = _side_basis
	elif _td_blend >= 0.999:
		position = td_want_pos
		global_transform.basis = td_basis
	else:
		if not was_blending:
			_side_pos = position
			_side_basis = global_transform.basis
		var eased: float = _td_blend * _td_blend * (3.0 - 2.0 * _td_blend)
		position = _side_pos.lerp(td_want_pos, eased)
		global_transform.basis = _side_basis.slerp(td_basis, eased).orthonormalized()
