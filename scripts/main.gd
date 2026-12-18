extends Node3D

signal score_changed(new_score: int)

@export var enemy_scene: PackedScene = preload("res://scenes/enemy_basic.tscn")
@export var spawn_interval: float = 1.85
@export var max_active_enemies: int = 12

@onready var enemies_root: Node3D = $Enemies
@onready var player_node: Node = get_node_or_null("Player")
@onready var title_menu: CanvasLayer = get_node_or_null("TitleMenu")

var score: int = 0
var _spawn_timer: float = 0.6
var _wave_index: int = 0
var _player_lost: bool = false
var _game_started: bool = false


func _ready() -> void:
	if player_node != null and player_node.has_signal("destroyed") and not player_node.destroyed.is_connected(_on_player_destroyed):
		player_node.destroyed.connect(_on_player_destroyed)

	# Hold the simulation until the title screen hands over control.
	_set_gameplay_active(false)
	if title_menu != null and title_menu.has_signal("game_started"):
		if not title_menu.game_started.is_connected(_on_game_started):
			title_menu.game_started.connect(_on_game_started)
	else:
		_begin_gameplay()


func _on_game_started() -> void:
	_begin_gameplay()


func _set_gameplay_active(active: bool) -> void:
	if enemies_root != null:
		enemies_root.process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED
	if player_node != null and player_node.has_method("set_controls_enabled"):
		player_node.set_controls_enabled(active)


func _begin_gameplay() -> void:
	if _game_started:
		return
	_game_started = true
	_set_gameplay_active(true)


func _on_player_destroyed() -> void:
	_player_lost = true


func add_score(points: int) -> void:
	if points <= 0:
		return
	score += points
	score_changed.emit(score)


func _process(delta: float) -> void:
	if _player_lost or not _game_started:
		return
	_spawn_timer -= delta
	if _spawn_timer <= 0.0:
		if enemies_root.get_child_count() < max_active_enemies:
			_spawn_wave()
		_spawn_timer = maxf(0.85, spawn_interval + randf_range(-0.35, 0.35))


## Returns (spawn_x, y_center, y_half_extent) for the current camera view.
func _get_spawn_bounds() -> Vector3:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return Vector3(40.0, 0.0, 15.0)
	var vp: Vector2 = get_viewport().get_visible_rect().size
	if cam.projection == Camera3D.PROJECTION_ORTHOGONAL:
		var half_h: float = cam.size * 0.5
		return Vector3(half_h * vp.x / maxf(vp.y, 1.0) + 6.0, cam.global_position.y, half_h - 3.5)
	# Unproject the viewport corners onto the gameplay plane at Z = 0.
	var min_y: float = 100000.0
	var max_y: float = -100000.0
	var max_x: float = 1.0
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
		min_y = minf(min_y, hit.y)
		max_y = maxf(max_y, hit.y)
		max_x = maxf(max_x, absf(hit.x))
	var y_center: float = (min_y + max_y) * 0.5
	var y_half: float = maxf((max_y - min_y) * 0.5 - 3.5, 4.0)
	return Vector3(max_x + 7.0, y_center, y_half)


func _spawn_wave() -> void:
	_wave_index += 1
	var bounds := _get_spawn_bounds()
	var spawn_x: float = bounds.x
	var y_center: float = bounds.y
	var max_y: float = bounds.z

	var pattern_roll: int = _wave_index % 3
	match pattern_roll:
		0:
			# 3-ship diagonal formation sweeping in from the right
			var base_y: float = randf_range(-max_y * 0.55, max_y * 0.55)
			var dir_y: float = -1.0 if base_y > 0.0 else 1.0
			for i in range(3):
				_spawn_one(
					Vector3(spawn_x + float(i) * 5.2, y_center + clampf(base_y + float(i) * 2.8 * dir_y, -max_y, max_y), 0.0),
					12.5,
					0, # STRAIGHT
					0.0,
					1
				)
		1:
			# Pair of sine-wave raiders
			var base_y: float = randf_range(-max_y * 0.5, max_y * 0.5)
			for i in range(2):
				_spawn_one(
					Vector3(spawn_x + float(i) * 6.0, y_center + base_y, 0.0),
					10.5,
					1, # SINE_WAVE
					randf_range(3.0, 5.2),
					2
				)
		_:
			# Fast swooping interceptor
			var base_y: float = randf_range(-max_y * 0.45, max_y * 0.45)
			_spawn_one(
				Vector3(spawn_x, y_center + base_y, 0.0),
				14.0,
				2, # SWOOP
				randf_range(4.0, 6.2),
				2
			)


func _spawn_one(pos: Vector3, spd: float, pattern: int, amp: float, hp: int) -> void:
	var enemy := enemy_scene.instantiate()
	enemy.speed = spd
	enemy.flight_pattern = pattern
	enemy.wave_amplitude = amp
	enemy.health = hp
	enemy.score_value = 100 * hp
	enemies_root.add_child(enemy)
	enemy.global_position = pos
