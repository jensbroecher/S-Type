@tool
class_name CloudScenery
extends Node3D

## Layered 3D neon megacity.
##
## The playfield sits at Z = 0. Behind it, the camera looks slightly down over a
## real volumetric city: a hazy far skyline, giant hero arcologies with signs and
## supports, mid-rise blocks, elevated highways, low rooftops, foreground framing
## towers, searchlight shafts, drifting ground mist, and airborne traffic.
##
## Each layer scrolls at its own screen-space parallax rate, wraps at projected
## camera bounds, and fades into the violet depth haze of the environment.

@export var base_scroll_speed: float = 5.2

const TOWER_SHADER := preload("res://shaders/tower.gdshader")
const SIGN_SHADER := preload("res://shaders/neon_sign.gdshader")
const BEAM_SHADER := preload("res://shaders/light_beam.gdshader")
const MIST_SHADER := preload("res://shaders/mist.gdshader")
const HAZE_SHADER := preload("res://shaders/haze_band.gdshader")

const NEON_CYAN := Color(0.10, 0.78, 1.0)
const NEON_MAGENTA := Color(1.0, 0.16, 0.58)
const NEON_AMBER := Color(1.0, 0.57, 0.18)
const NEON_VIOLET := Color(0.55, 0.32, 1.0)
const NEON_WHITE := Color(0.72, 0.90, 1.0)

var _scroll_items: Array[Dictionary] = []
var _beacons: Array[Dictionary] = []
var _beams: Array[Dictionary] = []
var _flow_lights: Array[Dictionary] = []
var _time: float = 0.0

var _cam_z: float = 66.0
var _cam_fov: float = 34.0
var _aspect: float = 1.7778

var _tower_far: ShaderMaterial
var _tower_mid: ShaderMaterial
var _tower_near: ShaderMaterial
var _tower_fore: ShaderMaterial

var _neon_far: Dictionary = {}
var _neon_mid: Dictionary = {}
var _neon_near: Dictionary = {}

var _structure_mat: StandardMaterial3D
var _structure_alt_mat: StandardMaterial3D
var _road_mat: StandardMaterial3D
var _trail_mats: Array[StandardMaterial3D] = []
var _mote_mats: Array[StandardMaterial3D] = []


func _ready() -> void:
	_build_materials()
	_build_scenery()


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_time += delta

	for item in _scroll_items:
		var node: Node3D = item["node"]
		if not is_instance_valid(node):
			continue
		node.position.x -= float(item["speed"]) * delta
		if node.position.x < float(item["left"]):
			node.position.x += float(item["span"])
		var bob: float = item["bob"]
		if bob > 0.0:
			node.position.y = float(item["base_y"]) + sin(_time * float(item["freq"]) + float(item["phase"])) * bob

	for b in _beacons:
		var mat: StandardMaterial3D = b["mat"]
		if mat:
			var pulse: float = 0.5 + 0.5 * sin(_time * float(b["speed"]) + float(b["phase"]))
			mat.emission_energy_multiplier = lerpf(float(b["low"]), float(b["high"]), pow(pulse, 3.2))

	for beam in _beams:
		var pivot: Node3D = beam["node"]
		if is_instance_valid(pivot):
			var sway: float = sin(_time * float(beam["speed"]) + float(beam["phase"])) * float(beam["sway"])
			pivot.rotation.z = float(beam["base_z"]) + sway

	for light in _flow_lights:
		var node: Node3D = light["node"]
		if not is_instance_valid(node):
			continue
		node.position.x += float(light["speed"]) * delta
		if float(light["speed"]) > 0.0 and node.position.x > float(light["max"]):
			node.position.x = float(light["min"])
		elif float(light["speed"]) < 0.0 and node.position.x < float(light["min"]):
			node.position.x = float(light["max"])


# ---------------------------------------------------------------------------
# Depth + wrapping
# ---------------------------------------------------------------------------

func _capture_camera_metrics() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam:
		_cam_z = cam.global_position.z
		_cam_fov = cam.fov
	var vp := get_viewport().get_visible_rect().size
	_aspect = vp.x / maxf(vp.y, 1.0)


func _half_width_at(z: float) -> float:
	var dist: float = maxf(_cam_z - z, 1.0)
	return tan(deg_to_rad(_cam_fov * 0.5)) * _aspect * dist


func _wrap_span(z: float, margin: float) -> float:
	return 2.0 * (_half_width_at(z) + margin)


## Register a node for horizontal scrolling. `factor` is the desired parallax
## rate in screen space (0 = frozen horizon, 1 = same as the gameplay plane),
## adjusted for the node's depth so perspective does not accelerate far layers.
func _scroll(node: Node3D, factor: float, margin: float = 10.0, bob: float = 0.0, freq: float = 0.0) -> void:
	var z: float = node.position.z
	var half: float = _half_width_at(z)
	var left: float = -half - margin
	var right: float = half + margin
	var span: float = right - left
	var speed: float = base_scroll_speed * factor * maxf(_cam_z - z, 1.0) / _cam_z
	_scroll_items.append({
		"node": node,
		"speed": speed,
		"left": left,
		"right": right,
		"span": span,
		"bob": bob,
		"freq": freq,
		"phase": randf() * TAU,
		"base_y": node.position.y,
	})


# ---------------------------------------------------------------------------
# Materials
# ---------------------------------------------------------------------------

func _build_materials() -> void:
	_tower_far = _make_tower_material({
		"wall_color": Color(0.024, 0.036, 0.072),
		"wall_alt": Color(0.042, 0.057, 0.106),
		"haze_color": Color(0.052, 0.078, 0.195),
		"haze_amount": 0.44,
		"haze_glow": 0.10,
		"window_density": 0.26,
		"window_energy": 0.85,
		"window_grid": Vector2(0.42, 0.68),
		"edge_rim": 0.10,
		"metallic_v": 0.34,
		"roughness_v": 0.56,
		"screen_chance": 0.008,
	})
	_tower_mid = _make_tower_material({
		"wall_color": Color(0.028, 0.040, 0.078),
		"wall_alt": Color(0.050, 0.064, 0.114),
		"haze_color": Color(0.040, 0.058, 0.155),
		"haze_amount": 0.18,
		"haze_glow": 0.06,
		"window_density": 0.24,
		"window_energy": 1.08,
		"window_grid": Vector2(0.52, 0.80),
		"edge_rim": 0.18,
		"metallic_v": 0.50,
		"roughness_v": 0.44,
		"screen_chance": 0.016,
	})
	_tower_near = _make_tower_material({
		"wall_color": Color(0.034, 0.047, 0.086),
		"wall_alt": Color(0.056, 0.070, 0.124),
		"haze_color": Color(0.030, 0.040, 0.115),
		"haze_amount": 0.05,
		"haze_glow": 0.03,
		"window_density": 0.20,
		"window_energy": 1.25,
		"window_grid": Vector2(0.58, 0.90),
		"edge_rim": 0.24,
		"metallic_v": 0.58,
		"roughness_v": 0.38,
		"screen_chance": 0.018,
	})
	_tower_fore = _make_tower_material({
		"wall_color": Color(0.018, 0.026, 0.050),
		"wall_alt": Color(0.032, 0.042, 0.074),
		"haze_color": Color(0.030, 0.034, 0.095),
		"haze_amount": 0.0,
		"haze_glow": 0.02,
		"window_density": 0.12,
		"window_energy": 1.15,
		"window_grid": Vector2(0.64, 1.04),
		"edge_rim": 0.30,
		"metallic_v": 0.64,
		"roughness_v": 0.34,
		"screen_chance": 0.012,
	})

	_neon_far = _make_neon_set(1.25, 0.74, 0.28)
	_neon_mid = _make_neon_set(2.0, 0.92, 0.08)
	_neon_near = _make_neon_set(2.75, 0.96, 0.0)

	_structure_mat = StandardMaterial3D.new()
	_structure_mat.albedo_color = Color(0.055, 0.065, 0.095)
	_structure_mat.metallic = 0.72
	_structure_mat.roughness = 0.36

	_structure_alt_mat = StandardMaterial3D.new()
	_structure_alt_mat.albedo_color = Color(0.022, 0.028, 0.048)
	_structure_alt_mat.metallic = 0.66
	_structure_alt_mat.roughness = 0.48

	_road_mat = StandardMaterial3D.new()
	_road_mat.albedo_color = Color(0.024, 0.028, 0.044)
	_road_mat.metallic = 0.55
	_road_mat.roughness = 0.52

	_trail_mats = []
	for c in [NEON_AMBER, Color(1.0, 0.16, 0.30), NEON_CYAN, Color(1.0, 0.74, 0.34)]:
		_trail_mats.append(_make_emissive(c, 4.2))

	_mote_mats = []
	for c in [NEON_CYAN, NEON_MAGENTA, NEON_AMBER, NEON_WHITE, NEON_VIOLET]:
		_mote_mats.append(_make_emissive(c, 3.8))


func _make_tower_material(params: Dictionary) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = TOWER_SHADER
	for key in params:
		mat.set_shader_parameter(key, params[key])
	return mat


func _make_emissive(color: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	mat.disable_receive_shadows = true
	return mat


func _make_neon_set(energy: float, saturation: float, haze: float) -> Dictionary:
	var haze_col := Color(0.08, 0.10, 0.27)
	var source := {
		"cyan": NEON_CYAN,
		"magenta": NEON_MAGENTA,
		"amber": NEON_AMBER,
		"violet": NEON_VIOLET,
	}
	var result := {}
	for key in source:
		var c: Color = source[key]
		c = c.lerp(Color(1.0, 0.94, 0.98), 1.0 - saturation)
		c = c.lerp(haze_col, haze)
		result[key] = _make_emissive(c, energy)
	return result


func _make_sign_material(color: Color, grid: Vector2, glow: float, seed_value: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SIGN_SHADER
	mat.set_shader_parameter("color", color)
	mat.set_shader_parameter("glyph_grid", grid)
	mat.set_shader_parameter("glow", glow)
	mat.set_shader_parameter("seed", seed_value)
	return mat


# ---------------------------------------------------------------------------
# Assembly
# ---------------------------------------------------------------------------

func _build_scenery() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_scroll_items.clear()
	_beacons.clear()
	_beams.clear()
	_flow_lights.clear()

	_capture_camera_metrics()
	var rng := RandomNumberGenerator.new()
	rng.seed = 88123

	_add_horizon_glow()
	_add_far_skyline(rng)
	_add_hero_skyline(rng)
	_add_searchlights(rng)
	_add_mid_skyline(rng)
	_add_highways(rng)
	_add_low_blocks(rng)
	_add_mist_layers(rng)
	_add_foreground_blocks(rng)
	_add_air_traffic(rng)
	_add_motes(rng)


# ---------------------------------------------------------------------------
# Horizon and distant city
# ---------------------------------------------------------------------------

func _add_horizon_glow() -> void:
	# Broad additive city-glow behind the far skyline. Static: the sky shader
	# already drifts its own cloud deck, so these stay put to anchor the horizon.
	var specs := [
		{
			"pos": Vector3(0.0, -5.0, -176.0),
			"size": Vector2(560.0, 150.0),
			"params": {
				"color_a": Color(0.42, 0.08, 0.34),
				"color_b": Color(0.08, 0.10, 0.42),
				"intensity": 0.24,
				"band_height": 2.4,
				"vertical_offset": 0.04,
				"noise_scale": 2.0,
			},
		},
		{
			"pos": Vector3(0.0, 1.0, -171.0),
			"size": Vector2(520.0, 120.0),
			"params": {
				"color_a": Color(0.06, 0.32, 0.56),
				"color_b": Color(0.24, 0.10, 0.44),
				"intensity": 0.22,
				"band_height": 3.4,
				"vertical_offset": 0.0,
				"noise_scale": 3.0,
			},
		},
	]
	for spec in specs:
		var mat := ShaderMaterial.new()
		mat.shader = HAZE_SHADER
		var params: Dictionary = spec["params"]
		for key in params:
			mat.set_shader_parameter(key, params[key])
		var quad := QuadMesh.new()
		quad.size = spec["size"]
		var inst := MeshInstance3D.new()
		inst.name = "HorizonGlow"
		inst.mesh = quad
		inst.material_override = mat
		inst.position = spec["pos"]
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(inst)


func _add_far_skyline(rng: RandomNumberGenerator) -> void:
	var count := 34
	for i in range(count):
		var z: float = rng.randf_range(-152.0, -108.0)
		var span: float = _wrap_span(z, 14.0)
		var x: float = -span * 0.5 + (float(i) + 0.5) * span / float(count) + rng.randf_range(-4.5, 4.5)
		var top_y: float = rng.randf_range(-6.5, 4.0)
		if i % 11 == 0:
			top_y = rng.randf_range(6.0, 10.0)
		var width: float = rng.randf_range(4.2, 8.8)
		var tower := _make_far_tower(rng, top_y, width)
		tower.position = Vector3(x, 0.0, z)
		add_child(tower)
		_scroll(tower, 0.16, 14.0)


func _make_far_tower(rng: RandomNumberGenerator, top_y: float, width: float) -> Node3D:
	var tower := Node3D.new()
	tower.name = "FarTower"
	var base_y := -58.0
	var depth: float = width * rng.randf_range(0.68, 0.86)
	var body_top: float = top_y - rng.randf_range(0.0, 3.2)
	var body_h: float = body_top - base_y

	_add_block(tower, Vector3(width, body_h, depth), Vector3(0.0, base_y + body_h * 0.5, 0.0), _tower_far)

	if body_top < top_y - 0.3:
		var crown_h: float = top_y - body_top
		var crown_w: float = width * rng.randf_range(0.42, 0.62)
		_add_block(tower, Vector3(crown_w, crown_h, depth * 0.62), Vector3(rng.randf_range(-0.25, 0.25) * width, body_top + crown_h * 0.5, 0.0), _tower_far)

	if rng.randf() > 0.45:
		var front_z: float = depth * 0.5 + 0.05
		var band_w: float = width * rng.randf_range(0.55, 0.85)
		var band_mat: StandardMaterial3D = _neon_far[_pick_neon(rng)]
		_add_block(tower, Vector3(band_w, 0.12, 0.06), Vector3(0.0, top_y - rng.randf_range(1.0, 3.5), front_z), band_mat)

	if rng.randf() > 0.72:
		var sign_h: float = rng.randf_range(3.0, 7.0)
		var sign_w: float = sign_h * rng.randf_range(0.22, 0.34)
		var sign_color: Color = _sign_color(rng)
		_add_sign(tower, Vector2(sign_w, sign_h), Vector3(rng.randf_range(-0.28, 0.28) * width, top_y - sign_h * 0.5 - 2.0, depth * 0.5 + 0.07), 0.0, sign_color, Vector2(1, 4), 0.95, rng.randf() * 20.0)

	if top_y > 10.0 and rng.randf() > 0.42:
		var mast_h: float = rng.randf_range(2.4, 5.2)
		_add_mast(tower, _structure_mat, Vector3(0.0, top_y, 0.0), mast_h, 0.16)
		_add_beacon(tower, Vector3(0.0, top_y + mast_h + 0.12, 0.0), rng.randf_range(0.18, 0.28), _beacon_color(rng), rng.randf_range(2.0, 3.4))

	return tower


# ---------------------------------------------------------------------------
# Hero megastructures
# ---------------------------------------------------------------------------

func _add_hero_skyline(rng: RandomNumberGenerator) -> void:
	var main_z := -62.0
	var half: float = _half_width_at(main_z)
	var span: float = 2.0 * (half + 18.0)
	var specs := [
		{"fx": -0.350, "top": 13.2, "w": 9.6, "style": 0, "yaw": -9.0, "z": 1.5},
		{"fx": -0.192, "top": 17.4, "w": 7.4, "style": 1, "yaw": -4.5, "z": -1.0},
		{"fx": -0.020, "top": 15.2, "w": 13.2, "style": 2, "yaw": 3.0, "z": 0.0},
		{"fx": 0.160, "top": 11.2, "w": 10.4, "style": 3, "yaw": 10.0, "z": 1.0},
		{"fx": 0.305, "top": 16.6, "w": 7.8, "style": 1, "yaw": 6.0, "z": -1.5},
		{"fx": 0.384, "top": 7.4, "w": 8.0, "style": 4, "yaw": -7.0, "z": 2.0},
	]
	for spec in specs:
		var x: float = float(spec["fx"]) * span
		var z: float = main_z + float(spec["z"])
		var tower := _make_hero_tower(rng, int(spec["style"]), float(spec["top"]), float(spec["w"]))
		tower.position = Vector3(x, 0.0, z)
		tower.rotation_degrees.y = float(spec["yaw"])
		add_child(tower)
		_scroll(tower, 0.42, 20.0)


func _make_hero_tower(rng: RandomNumberGenerator, style: int, top_y: float, width: float) -> Node3D:
	var tower := Node3D.new()
	tower.name = "Megastructure"
	match style:
		0:
			_build_stepped_tower(tower, rng, top_y, width)
		1:
			_build_broadcast_tower(tower, rng, top_y, width)
		2:
			_build_twin_tower(tower, rng, top_y, width)
		3:
			_build_slab_tower(tower, rng, top_y, width)
		_:
			_build_low_megablock(tower, rng, top_y, width)
	return tower


func _build_stepped_tower(tower: Node3D, rng: RandomNumberGenerator, top_y: float, width: float) -> void:
	var base_y := -56.0
	var depth: float = width * 0.78
	var total_h: float = top_y - base_y
	var podium_h: float = total_h * rng.randf_range(0.27, 0.32)
	var shaft_h: float = total_h * rng.randf_range(0.36, 0.42)
	var crown_h: float = total_h - podium_h - shaft_h
	var podium_top: float = base_y + podium_h
	var shaft_top: float = podium_top + shaft_h

	# Broad base + main shaft + stepped crown.
	_add_block(tower, Vector3(width * 1.40, podium_h, depth * 1.24), Vector3(0.0, base_y + podium_h * 0.5, 0.0), _tower_mid)
	_add_block(tower, Vector3(width * 1.50, 0.7, depth * 1.34), Vector3(0.0, podium_top, 0.0), _structure_alt_mat)
	_add_block(tower, Vector3(width, shaft_h, depth), Vector3(0.0, podium_top + shaft_h * 0.5, 0.0), _tower_near)
	_add_block(tower, Vector3(width * 0.78, crown_h * 0.58, depth * 0.80), Vector3(0.0, shaft_top + crown_h * 0.29, -depth * 0.03), _tower_mid)
	_add_block(tower, Vector3(width * 0.44, crown_h * 0.46, depth * 0.58), Vector3(0.0, shaft_top + crown_h * 0.74, -depth * 0.04), _tower_near)

	var front: float = depth * 0.5 + 0.055
	var cyan: StandardMaterial3D = _neon_near["cyan"]
	var magenta: StandardMaterial3D = _neon_near["magenta"]
	var amber: StandardMaterial3D = _neon_near["amber"]

	# Thin crown light lines and vertical service strips.
	for side in [-1.0, 1.0]:
		_add_block(tower, Vector3(0.10, shaft_h * 0.74, 0.06), Vector3(side * width * 0.34, podium_top + shaft_h * 0.46, front), magenta if side > 0.0 else cyan)
	_add_block(tower, Vector3(width * 0.92, 0.13, 0.07), Vector3(0.0, podium_top + 0.9, front), cyan)
	_add_block(tower, Vector3(width * 0.76, 0.12, 0.07), Vector3(0.0, shaft_top - 0.5, front), amber)

	# The reference's stacked vertical signage, plus a small corporate crest.
	var sign_color: Color = _sign_color(rng)
	var sign_h: float = rng.randf_range(7.0, 10.5)
	var sign_w: float = sign_h * 0.24
	var sign_y: float = podium_top + shaft_h * rng.randf_range(0.42, 0.62)
	_add_sign(tower, Vector2(sign_w, sign_h), Vector3(width * 0.25, sign_y, front + 0.02), 0.0, sign_color, Vector2(1, 4), rng.randf_range(1.3, 2.0), rng.randf() * 30.0)
	_add_sign(tower, Vector2(sign_w * 0.9, sign_h * 0.5), Vector3(-width * 0.28, sign_y - sign_h * 0.4, front + 0.02), 0.0, _sign_color(rng), Vector2(1, 2), 1.2, rng.randf() * 30.0)

	# Side promenade balconies / occasional depth.
	for k in range(2):
		var by: float = podium_top + shaft_h * (0.35 + 0.33 * float(k))
		_add_block(tower, Vector3(width * 1.18, 0.45, depth * 1.06), Vector3(0.0, by, 0.0), _structure_mat)
		_add_block(tower, Vector3(width * 1.10, 0.08, 0.06), Vector3(0.0, by + 0.27, depth * 0.55), amber)

	# Rooftop mechanical blocks, mast, beacons.
	_add_block(tower, Vector3(width * 0.42, 1.2, depth * 0.42), Vector3(width * 0.18, top_y - 0.3, 0.0), _structure_alt_mat)
	_add_block(tower, Vector3(width * 0.20, 1.5, depth * 0.24), Vector3(-width * 0.18, top_y + 0.4, 0.0), _structure_mat)
	var mast_h: float = rng.randf_range(4.0, 7.5)
	_add_mast(tower, _structure_mat, Vector3(0.0, top_y + 1.0, 0.0), mast_h, 0.22)
	_add_beacon(tower, Vector3(0.0, top_y + 1.0 + mast_h + 0.15, 0.0), 0.30, _beacon_color(rng), 4.0)

	# Giant angled support buttresses descending into the cloud sea.
	var front_leg_z: float = depth * 0.34
	for side in [-1.0, 1.0]:
		_add_strut(tower, Vector3(side * width * 0.86, base_y + 4.0, front_leg_z), Vector3(side * width * 0.46, podium_top + 2.0, front_leg_z), 0.48, _structure_mat)
		_add_strut(tower, Vector3(side * width * 0.86, base_y + 4.0, -front_leg_z), Vector3(side * width * 0.46, podium_top + 2.0, -front_leg_z), 0.42, _structure_alt_mat)


func _build_broadcast_tower(tower: Node3D, rng: RandomNumberGenerator, top_y: float, width: float) -> void:
	var base_y := -56.0
	var depth: float = width * 0.74
	var total_h: float = top_y - base_y
	var base_top: float = base_y + total_h * rng.randf_range(0.25, 0.31)
	var deck_y: float = top_y - total_h * rng.randf_range(0.08, 0.12)

	_add_block(tower, Vector3(width * 1.55, base_top - base_y, depth * 1.36), Vector3(0.0, base_y + (base_top - base_y) * 0.5, 0.0), _tower_mid)
	_add_block(tower, Vector3(width * 0.72, deck_y - base_top, depth * 0.72), Vector3(0.0, base_top + (deck_y - base_top) * 0.5, 0.0), _tower_near)
	_add_block(tower, Vector3(width * 0.52, deck_y - base_top + 1.0, depth * 0.55), Vector3(width * 0.18, base_top + (deck_y - base_top) * 0.5, 0.0), _structure_alt_mat)

	# Collar / observation decks.
	for dy in [-total_h * 0.10, -total_h * 0.028]:
		var y: float = deck_y + dy
		_add_block(tower, Vector3(width * 0.98, 0.70, depth * 0.96), Vector3(0.0, y, 0.0), _structure_mat)
		_add_block(tower, Vector3(width * 0.90, 0.10, 0.07), Vector3(0.0, y + 0.35, depth * 0.49), _neon_near[_pick_neon(rng)])

	# Stepped command crown: a narrow observation ring, then an armored cupola.
	_add_block(tower, Vector3(width * 1.20, 0.8, depth * 1.12), Vector3(0.0, deck_y, 0.0), _structure_alt_mat)
	_add_block(tower, Vector3(width * 1.12, 0.12, 0.08), Vector3(0.0, deck_y + 0.43, depth * 0.57), _neon_near["cyan"])
	_add_block(tower, Vector3(width * 1.12, 0.10, 0.08), Vector3(0.0, deck_y + 0.43, -depth * 0.57), _neon_near["magenta"])

	# Tiered cupola + lattice upper spire and antenna needles.
	var spire_h: float = maxf(top_y - deck_y, 4.0)
	var cupola_h: float = spire_h * 0.62
	_add_block(tower, Vector3(width * 0.74, cupola_h, depth * 0.72), Vector3(0.0, deck_y + cupola_h * 0.5 + 0.3, 0.0), _tower_near)
	_add_block(tower, Vector3(width * 0.52, spire_h * 0.38, depth * 0.50), Vector3(0.0, deck_y + cupola_h + spire_h * 0.19 + 0.3, 0.0), _tower_mid)
	for side in [-1.0, 1.0]:
		_add_strut(tower, Vector3(side * width * 0.42, deck_y + 0.2, 0.0), Vector3(side * width * 0.08, deck_y + cupola_h + 0.4, 0.0), 0.18, _structure_alt_mat)
		_add_mast(tower, _structure_mat, Vector3(side * width * 0.30, deck_y + 0.6, 0.0), rng.randf_range(3.0, 5.2), 0.12)
		_add_beacon(tower, Vector3(side * width * 0.30, deck_y + rng.randf_range(3.8, 5.8), 0.0), 0.22, Color(1.0, 0.14, 0.20), 4.5)
	_add_mast(tower, _structure_mat, Vector3(0.0, top_y, 0.0), rng.randf_range(5.0, 9.0), 0.18)
	_add_beacon(tower, Vector3(0.0, top_y + 8.6, 0.0), 0.30, _beacon_color(rng), 5.0)

	# Vertical ad tower wraparound.
	var front: float = depth * 0.68
	var sign_h: float = total_h * rng.randf_range(0.115, 0.15)
	_add_sign(tower, Vector2(sign_h * 0.26, sign_h), Vector3(width * 0.22, deck_y - sign_h * 0.75, front), 0.0, _sign_color(rng), Vector2(1, 5), rng.randf_range(1.3, 1.9), rng.randf() * 45.0)
	_add_sign(tower, Vector2(width * 0.58, 2.2), Vector3(-width * 0.12, base_top + (deck_y - base_top) * 0.58, depth * 0.73), 0.0, _sign_color(rng), Vector2(3, 2), 1.15, rng.randf() * 45.0)

	# Podium neon and rooftop equipment.
	_add_block(tower, Vector3(width * 1.35, 0.16, 0.07), Vector3(0.0, base_top - 0.8, depth * 0.70), _neon_near["amber"])
	_add_block(tower, Vector3(width * 0.55, 1.4, depth * 0.42), Vector3(width * 0.25, base_top + 2.2, 0.0), _structure_alt_mat)
	for side in [-1.0, 1.0]:
		_add_strut(tower, Vector3(side * width * 0.72, base_y + 3.0, depth * 0.28), Vector3(side * width * 0.42, base_top - 2.0, depth * 0.28), 0.34, _structure_alt_mat)


func _build_twin_tower(tower: Node3D, rng: RandomNumberGenerator, top_y: float, width: float) -> void:
	var base_y := -58.0
	var depth: float = width * 0.62
	var pylon_w: float = width * 0.35
	var gap: float = width * 0.31
	var h_left: float = top_y - base_y
	var h_right: float = h_left * rng.randf_range(0.82, 0.92)

	_add_block(tower, Vector3(width * 1.15, 6.0, depth * 1.10), Vector3(0.0, base_y + 3.0, 0.0), _tower_mid)
	for side in [-1.0, 1.0]:
		var ph: float = h_left if side < 0.0 else h_right
		var py: float = base_y + ph * 0.5
		_add_block(tower, Vector3(pylon_w, ph, depth), Vector3(side * gap * 0.54, py, 0.0), _tower_mid)
		# Setback crown and vertical light spines.
		_add_block(tower, Vector3(pylon_w * 0.70, ph * 0.20, depth * 0.72), Vector3(side * gap * 0.54, base_y + ph * 0.88, 0.0), _tower_near)
		_add_block(tower, Vector3(0.11, ph * 0.56, 0.07), Vector3(side * gap * 0.54, base_y + ph * 0.52, depth * 0.5 + 0.05), _neon_near["cyan" if side < 0.0 else "magenta"])
		_add_mast(tower, _structure_mat, Vector3(side * gap * 0.54, base_y + ph, 0.0), rng.randf_range(4.0, 7.0), 0.18)
		_add_beacon(tower, Vector3(side * gap * 0.54, base_y + ph + 7.0, 0.0), 0.26, Color(1.0, 0.16, 0.22), 4.5)

	# Interlinked skybridges with bright undersides.
	for k in range(3):
		var by: float = top_y - 5.0 - float(k) * rng.randf_range(6.5, 9.5)
		var bridge_w: float = gap * 1.55 + pylon_w * 0.6
		_add_block(tower, Vector3(bridge_w, 1.1, depth * 0.72), Vector3(0.0, by, 0.0), _structure_mat)
		_add_block(tower, Vector3(bridge_w * 0.92, 0.10, 0.07), Vector3(0.0, by - 0.48, depth * 0.37), _neon_near[_pick_neon(rng)])
		# Tiny lit window strip inside the bridge.
		for w in range(5):
			var wx: float = lerpf(-bridge_w * 0.36, bridge_w * 0.36, float(w) / 4.0)
			_add_block(tower, Vector3(0.28, 0.22, 0.05), Vector3(wx, by + 0.1, depth * 0.37), _neon_mid["amber"] if w % 2 == 0 else _neon_mid["cyan"])

	# Tenants / ad boards.
	_add_sign(tower, Vector2(width * 0.18, 9.0), Vector3(-gap * 0.54, base_y + h_left * 0.72, depth * 0.5 + 0.06), 0.0, _sign_color(rng), Vector2(1, 4), 1.5, rng.randf() * 50.0)
	_add_sign(tower, Vector2(width * 0.15, 7.0), Vector3(gap * 0.54, base_y + h_right * 0.66, depth * 0.5 + 0.06), 0.0, _sign_color(rng), Vector2(1, 3), 1.3, rng.randf() * 50.0)

	# External V braces down to the cloud deck.
	for side in [-1.0, 1.0]:
		_add_strut(tower, Vector3(side * width * 0.72, base_y + 5.0, depth * 0.32), Vector3(side * gap * 0.62, base_y + h_left * 0.48, depth * 0.32), 0.42, _structure_alt_mat)
	_add_block(tower, Vector3(width * 0.92, 0.65, depth * 0.82), Vector3(0.0, base_y + 6.4, 0.0), _structure_alt_mat)
	_add_block(tower, Vector3(width * 0.95, 0.10, 0.06), Vector3(0.0, base_y + 6.75, depth * 0.41), _neon_near["amber"])


func _build_slab_tower(tower: Node3D, rng: RandomNumberGenerator, top_y: float, width: float) -> void:
	var base_y := -55.0
	var depth: float = width * 0.72
	var podium_h: float = 15.0
	var slab_top: float = top_y - 3.0

	_add_block(tower, Vector3(width * 1.48, podium_h, depth * 1.25), Vector3(0.0, base_y + podium_h * 0.5, 0.0), _tower_mid)
	_add_block(tower, Vector3(width, slab_top - base_y - podium_h, depth), Vector3(0.0, base_y + podium_h + (slab_top - base_y - podium_h) * 0.5, 0.0), _tower_near)
	_add_block(tower, Vector3(width * 1.16, 1.0, depth * 1.10), Vector3(0.0, base_y + podium_h, 0.0), _structure_mat)
	_add_block(tower, Vector3(width * 0.70, 3.0, depth * 0.74), Vector3(0.0, slab_top + 1.0, 0.0), _structure_alt_mat)

	# Side fin volumes reveal the tower's depth.
	for side in [-1.0, 1.0]:
		_add_block(tower, Vector3(width * 0.18, (slab_top - base_y) * 0.66, depth * 1.10), Vector3(side * width * 0.64, base_y + (slab_top - base_y) * 0.40, 0.0), _tower_mid)
		_add_block(tower, Vector3(0.10, (slab_top - base_y) * 0.58, 0.06), Vector3(side * width * 0.64, base_y + (slab_top - base_y) * 0.42, depth * 0.55), _neon_near["cyan" if side < 0.0 else "magenta"])

	# The huge wraparound billboard that defines this silhouette.
	var board_y: float = base_y + (slab_top - base_y) * 0.68
	var board_w: float = width * 0.72
	var board_h: float = 7.2
	var board_color: Color = _sign_color(rng)
	_add_sign(tower, Vector2(board_w, board_h), Vector3(0.0, board_y, depth * 0.5 + 0.06), 0.0, board_color, Vector2(3, 2), rng.randf_range(1.4, 2.2), rng.randf() * 60.0)
	_add_block(tower, Vector3(board_w + 0.45, 0.16, 0.08), Vector3(0.0, board_y + board_h * 0.5 + 0.16, depth * 0.5 + 0.06), _neon_near["cyan"])
	_add_block(tower, Vector3(board_w + 0.45, 0.16, 0.08), Vector3(0.0, board_y - board_h * 0.5 - 0.16, depth * 0.5 + 0.06), _neon_near["cyan"])
	_add_block(tower, Vector3(0.16, board_h, 0.08), Vector3(-board_w * 0.5 - 0.16, board_y, depth * 0.5 + 0.06), _neon_near["cyan"])
	_add_block(tower, Vector3(0.16, board_h, 0.08), Vector3(board_w * 0.5 + 0.16, board_y, depth * 0.5 + 0.06), _neon_near["cyan"])

	# Rooftop garden deck and communications.
	_add_block(tower, Vector3(width * 0.86, 0.14, 0.06), Vector3(0.0, slab_top - 0.5, depth * 0.5 + 0.04), _neon_near["amber"])
	_add_block(tower, Vector3(width * 0.36, 1.5, depth * 0.36), Vector3(-width * 0.22, slab_top + 0.75, 0.0), _structure_alt_mat)
	for i in range(2):
		_add_mast(tower, _structure_mat, Vector3(width * (0.18 - 0.12 * float(i)), slab_top, depth * (0.12 - 0.24 * float(i))), rng.randf_range(2.5, 5.0), 0.14)
	_add_beacon(tower, Vector3(0.0, top_y + 1.2, 0.0), 0.28, _beacon_color(rng), 4.0)


func _build_low_megablock(tower: Node3D, rng: RandomNumberGenerator, top_y: float, width: float) -> void:
	var base_y := -48.0
	var depth: float = width * 0.86
	var podium_h: float = 16.0
	_add_block(tower, Vector3(width * 1.55, podium_h, depth * 1.20), Vector3(0.0, base_y + podium_h * 0.5, 0.0), _tower_near)
	_add_block(tower, Vector3(width, top_y - base_y - podium_h, depth), Vector3(0.0, base_y + podium_h + (top_y - base_y - podium_h) * 0.5, 0.0), _tower_mid)
	_add_block(tower, Vector3(width * 1.65, 0.16, 0.07), Vector3(0.0, base_y + podium_h + 0.4, depth * 0.5 + 0.04), _neon_near["amber"])
	var sign_h: float = 5.0
	_add_sign(tower, Vector2(sign_h * 0.9, sign_h), Vector3(width * 0.18, base_y + podium_h + 5.0, depth * 0.5 + 0.06), 0.0, _sign_color(rng), Vector2(2, 2), 1.4, rng.randf() * 70.0)
	_add_block(tower, Vector3(width * 0.5, 1.2, depth * 0.4), Vector3(-width * 0.15, top_y + 0.3, 0.0), _structure_alt_mat)
	_add_mast(tower, _structure_mat, Vector3(width * 0.18, top_y, 0.0), 3.8, 0.13)
	_add_beacon(tower, Vector3(width * 0.18, top_y + 4.0, 0.0), 0.22, Color(1.0, 0.16, 0.22), 3.5)


# ---------------------------------------------------------------------------
# Searchlights
# ---------------------------------------------------------------------------

func _add_searchlights(rng: RandomNumberGenerator) -> void:
	var colors := [
		Color(0.58, 0.80, 1.0),
		Color(0.60, 0.52, 1.0),
		Color(0.92, 0.50, 0.90),
		Color(0.50, 0.86, 1.0),
		Color(0.66, 0.76, 1.0),
	]
	var placements := [
		Vector3(-42.0, 9.0, -76.0),
		Vector3(-7.0, 12.0, -82.0),
		Vector3(27.0, 10.0, -70.0),
		Vector3(53.0, 6.0, -66.0),
		Vector3(-68.0, 5.0, -54.0),
		Vector3(74.0, 9.0, -58.0),
	]
	for i in range(placements.size()):
		var pos: Vector3 = placements[i]
		var height: float = rng.randf_range(66.0, 96.0)
		var width: float = rng.randf_range(15.0, 25.0)
		var beam := _make_light_beam(Vector2(width, height), colors[i % colors.size()], rng.randf_range(0.58, 0.86), rng.randf() * 30.0)
		beam.position = pos
		beam.rotation_degrees.z = rng.randf_range(-22.0, 22.0)
		add_child(beam)
		_scroll(beam, 0.40, 28.0)
		_beams.append({
			"node": beam,
			"base_z": deg_to_rad(beam.rotation_degrees.z),
			"phase": rng.randf() * TAU,
			"speed": rng.randf_range(0.18, 0.32),
			"sway": deg_to_rad(rng.randf_range(1.6, 3.4)),
		})


func _make_light_beam(size: Vector2, color: Color, intensity: float, seed_value: float) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = "Searchlight"
	var mat := ShaderMaterial.new()
	mat.shader = BEAM_SHADER
	mat.set_shader_parameter("color", color)
	mat.set_shader_parameter("intensity", intensity)
	mat.set_shader_parameter("spread", 0.88)
	mat.set_shader_parameter("seed", seed_value)

	var quad := QuadMesh.new()
	quad.size = size
	var inst := MeshInstance3D.new()
	inst.mesh = quad
	inst.material_override = mat
	inst.position = Vector3(0.0, size.y * 0.5, 0.0)
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(inst)
	return pivot


# ---------------------------------------------------------------------------
# Mid-rise city
# ---------------------------------------------------------------------------

func _add_mid_skyline(rng: RandomNumberGenerator) -> void:
	var count := 20
	for i in range(count):
		# Kept behind Z = -37 so the lower highway corridors stay clear of towers.
		var z: float = rng.randf_range(-52.0, -37.0)
		var span: float = _wrap_span(z, 12.0)
		var x: float = -span * 0.5 + (float(i) + 0.5) * span / float(count) + rng.randf_range(-5.0, 5.0)
		var width: float = rng.randf_range(3.5, 7.5)
		var top_y: float = rng.randf_range(-8.0, 2.2)
		if i % 7 == 0:
			top_y = rng.randf_range(4.2, 7.2)
		var tower := _make_mid_tower(rng, top_y, width)
		tower.position = Vector3(x, 0.0, z)
		tower.rotation_degrees.y = rng.randf_range(-8.0, 8.0)
		add_child(tower)
		_scroll(tower, 0.56, 14.0)


func _make_mid_tower(rng: RandomNumberGenerator, top_y: float, width: float) -> Node3D:
	var tower := Node3D.new()
	tower.name = "MidTower"
	var base_y := -44.0
	var depth: float = width * rng.randf_range(0.70, 0.95)
	var podium_h: float = rng.randf_range(5.0, 10.0)
	var shaft_top: float = top_y - rng.randf_range(0.0, 3.0)

	_add_block(tower, Vector3(width * 1.2, podium_h, depth * 1.12), Vector3(0.0, base_y + podium_h * 0.5, 0.0), _tower_near)
	_add_block(tower, Vector3(width, shaft_top - base_y - podium_h, depth), Vector3(0.0, base_y + podium_h + (shaft_top - base_y - podium_h) * 0.5, 0.0), _tower_mid)
	if shaft_top < top_y - 0.2:
		var crown_h: float = top_y - shaft_top
		_add_block(tower, Vector3(width * rng.randf_range(0.55, 0.72), crown_h, depth * 0.72), Vector3(0.0, shaft_top + crown_h * 0.5, 0.0), _tower_near)

	var front: float = depth * 0.5 + 0.05
	if rng.randf() > 0.30:
		var band_mat: StandardMaterial3D = _neon_near[_pick_neon(rng)]
		_add_block(tower, Vector3(width * 0.82, 0.10, 0.06), Vector3(0.0, top_y - 0.8, front), band_mat)
	if rng.randf() > 0.48:
		var sign_h: float = rng.randf_range(2.6, 5.2)
		var sign_w: float = sign_h * rng.randf_range(0.28, 0.55)
		_add_sign(tower, Vector2(sign_w, sign_h), Vector3(rng.randf_range(-0.24, 0.24) * width, top_y - sign_h * 0.55 - 1.4, front), 0.0, _sign_color(rng), Vector2(1, 3), 1.1, rng.randf() * 80.0)

	# Rooftop machinery and antenna.
	_add_block(tower, Vector3(width * rng.randf_range(0.28, 0.48), 0.8, depth * 0.36), Vector3(rng.randf_range(-0.18, 0.18) * width, top_y + 0.3, 0.0), _structure_alt_mat)
	if rng.randf() > 0.35:
		var mast_h: float = rng.randf_range(2.2, 4.8)
		_add_mast(tower, _structure_mat, Vector3(rng.randf_range(-0.25, 0.25) * width, top_y + 0.6, 0.0), mast_h, 0.12)
		if rng.randf() > 0.3:
			_add_beacon(tower, Vector3(0.0, top_y + 0.6 + mast_h, 0.0), 0.18, _beacon_color(rng), 2.6)

	# A handful of deep facade returns / AC ledges.
	if rng.randf() > 0.40:
		_add_block(tower, Vector3(width * 1.16, 0.35, depth * 1.04), Vector3(0.0, base_y + podium_h + 2.0, 0.0), _structure_mat)
	return tower


# ---------------------------------------------------------------------------
# Elevated highways + traffic
# ---------------------------------------------------------------------------

func _add_highways(rng: RandomNumberGenerator) -> void:
	# Each highway sits inside a reserved canyon between the city layers so its
	# deck never passes through a tower:
	#   -86.0 : gap between far skyline (Z < -108) and hero towers (Z ~ -62)
	#   -27.0 : canyon between mid-rises (Z <= -37) and low blocks (Z >= -20.5)
	#   -10.5 : canyon between low blocks and foreground framing towers (Z >= -4)
	_add_highway(rng, -86.0, -4.5, 0.30, 46.0, 6.0, Color(1.0, 0.52, 0.18), 30, 2.2)
	_add_highway(rng, -27.0, -10.4, 0.62, 48.0, 4.0, Color(1.0, 0.50, 0.16), 28, 2.4)
	_add_highway(rng, -10.5, -14.0, 0.86, 42.0, 2.6, Color(0.30, 0.68, 1.0), 22, -2.0)


func _add_highway(rng: RandomNumberGenerator, z: float, y: float, factor: float, margin: float, deck_depth: float, glow_color: Color, vehicles: int, tilt_deg: float = 0.0) -> void:
	var half: float = _half_width_at(z)
	var span: float = 2.0 * (half + margin)
	var deck_len: float = span + 48.0

	var group := Node3D.new()
	group.name = "ElevatedHighway"
	group.position = Vector3(rng.randf_range(-10.0, 10.0), y, z)
	# A subtle banked tilt gives the deck diagonal perspective as it snakes across
	# the skyline, while staying safely inside its reserved Z canyon (the height
	# change across the span stays well inside the canyon's free space).
	group.rotation_degrees.z = tilt_deg

	# Dark road bed with guard rails, subtle lane dividers, glowing edge strips,
	# and underside ribs that make the deck read as a solid structure.
	_add_block(group, Vector3(deck_len, 0.55, deck_depth), Vector3.ZERO, _road_mat)
	var lane_mat := _make_emissive(glow_color, 0.55)
	for k in range(3):
		_add_block(group, Vector3(deck_len, 0.04, 0.08), Vector3(0.0, 0.30, (float(k) - 1.0) * deck_depth * 0.25), lane_mat)
	_add_block(group, Vector3(deck_len, 0.12, 0.08), Vector3(0.0, 0.40, deck_depth * 0.5 - 0.10), _make_emissive(glow_color, 1.45))
	_add_block(group, Vector3(deck_len, 0.09, 0.08), Vector3(0.0, -0.40, -deck_depth * 0.5 + 0.10), _make_emissive(glow_color, 1.15))
	_add_block(group, Vector3(deck_len, 0.30, deck_depth * 0.42), Vector3(0.0, -0.42, 0.0), _structure_mat)
	for side in [-1.0, 1.0]:
		_add_block(group, Vector3(deck_len, 0.46, 0.12), Vector3(0.0, 0.52, side * (deck_depth * 0.50 - 0.16)), _structure_alt_mat)

	var pillar_step: float = 20.0
	var pillar_count: int = int(deck_len / pillar_step)
	for p in range(pillar_count):
		var px: float = -deck_len * 0.5 + pillar_step * (float(p) + 0.5)
		_add_block(group, Vector3(0.46, 14.0, 0.46), Vector3(px, -7.6, 0.0), _structure_alt_mat)
		_add_block(group, Vector3(1.9, 0.30, deck_depth * 0.82), Vector3(px, -0.80, 0.0), _structure_alt_mat)
		_add_strut(group, Vector3(px - 2.2, -13.5, 0.0), Vector3(px, -1.4, 0.0), 0.18, _structure_alt_mat)
		_add_strut(group, Vector3(px + 2.2, -13.5, 0.0), Vector3(px, -1.4, 0.0), 0.18, _structure_alt_mat)
		_add_beacon(group, Vector3(px, -0.65, deck_depth * 0.42), 0.11, Color(1.0, 0.35, 0.16), 2.2)
		if p % 3 == 1:
			_add_block(group, Vector3(deck_len / float(pillar_count) * 0.55, 0.07, 0.07), Vector3(px + 2.4, 0.18, deck_depth * 0.5 + 0.04), _make_emissive(glow_color, 1.6))

	add_child(group)
	_scroll(group, factor, margin)

	# Lane traffic: small emissive vehicle dashes, moving in opposite directions.
	var lane_offsets := [-deck_depth * 0.24, 0.0, deck_depth * 0.24]
	var dirs := [1.0, -1.0, 1.0]
	for i in range(vehicles):
		var lane: int = i % lane_offsets.size()
		var mat: StandardMaterial3D = _trail_mats[rng.randi() % _trail_mats.size()]
		var car := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		var car_len: float = rng.randf_range(0.75, 1.55)
		mesh.size = Vector3(car_len, 0.15, 0.16)
		car.mesh = mesh
		car.material_override = mat
		car.position = Vector3(rng.randf_range(-deck_len * 0.48, deck_len * 0.48), 0.42, lane_offsets[lane])
		car.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		group.add_child(car)
		_flow_lights.append({
			"node": car,
			"speed": dirs[lane] * rng.randf_range(7.0, 16.0),
			"min": -deck_len * 0.49,
			"max": deck_len * 0.49,
		})


# ---------------------------------------------------------------------------
# Low blocks + foreground framing
# ---------------------------------------------------------------------------

func _add_low_blocks(rng: RandomNumberGenerator) -> void:
	var count := 13
	for i in range(count):
		# Confined to Z in [-20.5, -15.0]: clear of mid-rises behind (Z <= -37)
		# and the foreground corridor in front (Z >= -10.5).
		var z: float = rng.randf_range(-20.5, -15.0)
		var span: float = _wrap_span(z, 9.0)
		var x: float = -span * 0.5 + (float(i) + 0.5) * span / float(count) + rng.randf_range(-3.0, 3.0)
		var width: float = rng.randf_range(3.8, 6.4)
		var top_y: float = rng.randf_range(-15.0, -7.5)
		var tower := _make_low_block(rng, top_y, width)
		tower.position = Vector3(x, 0.0, z)
		tower.rotation_degrees.y = rng.randf_range(-8.0, 8.0)
		add_child(tower)
		_scroll(tower, 0.70, 11.0)


func _make_low_block(rng: RandomNumberGenerator, top_y: float, width: float) -> Node3D:
	var tower := Node3D.new()
	tower.name = "LowBlock"
	var base_y := -36.0
	# Depth stays under 4.0 units so the rotated block never reaches the
	# neighbouring highway canyon at Z = -10.5.
	var depth: float = width * rng.randf_range(0.50, 0.66)
	_add_block(tower, Vector3(width, top_y - base_y, depth), Vector3(0.0, base_y + (top_y - base_y) * 0.5, 0.0), _tower_near)
	_add_block(tower, Vector3(width * 1.10, 0.5, depth * 1.08), Vector3(0.0, top_y, 0.0), _structure_alt_mat)

	# Rooftop clutter: AC blocks, antenna, neon rim, occasional billboard.
	for k in range(rng.randi_range(1, 3)):
		_add_block(tower, Vector3(rng.randf_range(0.6, 1.6), rng.randf_range(0.4, 0.9), rng.randf_range(0.5, 1.2)), Vector3(rng.randf_range(-0.35, 0.35) * width, top_y + 0.55, rng.randf_range(-0.25, 0.25) * depth), _structure_alt_mat)
	if rng.randf() > 0.45:
		_add_mast(tower, _structure_mat, Vector3(rng.randf_range(-0.35, 0.35) * width, top_y + 0.5, 0.0), rng.randf_range(1.8, 4.0), 0.10)
	if rng.randf() > 0.40:
		_add_sign(tower, Vector2(rng.randf_range(1.0, 2.2), rng.randf_range(1.8, 3.2)), Vector3(rng.randf_range(-0.28, 0.28) * width, top_y + 1.4, depth * 0.5 + 0.06), 0.0, _sign_color(rng), Vector2(2, 2), 1.2, rng.randf() * 90.0)
	if rng.randf() > 0.35:
		_add_block(tower, Vector3(width * 0.85, 0.09, 0.06), Vector3(0.0, top_y - 0.5, depth * 0.5 + 0.05), _neon_near[_pick_neon(rng)])
	return tower


func _add_foreground_blocks(rng: RandomNumberGenerator) -> void:
	var count := 4
	# Slimmation slabs hugging the near plane; shallow depth keeps them in front
	# of the foreground highway lane at Z = -10.5.
	var z_values := [-4.2, -3.9, -3.6, -3.3]
	for i in range(count):
		var z: float = z_values[i]
		var span: float = _wrap_span(z, 22.0)
		var x: float = -span * 0.5 + (float(i) + 0.5) * span / float(count) + rng.randf_range(-7.0, 7.0)
		var width: float = rng.randf_range(7.5, 10.5)
		var top_y: float = rng.randf_range(-17.0, -11.5)
		var tower := _make_foreground_tower(rng, top_y, width)
		tower.position = Vector3(x, 0.0, z)
		tower.rotation_degrees.y = rng.randf_range(-6.0, 6.0)
		add_child(tower)
		_scroll(tower, 1.0 + float(i) * 0.02, 18.0)


func _make_foreground_tower(rng: RandomNumberGenerator, top_y: float, width: float) -> Node3D:
	var tower := Node3D.new()
	tower.name = "ForegroundTower"
	var base_y := -38.0
	# Shallow Z depth (<= 4.8) so the foreground slabs never touch the highway
	# corridor at Z = -10.5 behind them.
	var depth: float = clampf(width * rng.randf_range(0.34, 0.44), 2.8, 4.6)
	_add_block(tower, Vector3(width, top_y - base_y, depth), Vector3(0.0, base_y + (top_y - base_y) * 0.5, 0.0), _tower_fore)
	_add_block(tower, Vector3(width * 0.82, 2.0, depth * 0.92), Vector3(-width * 0.12, top_y + 0.8, -depth * 0.12), _tower_fore)
	_add_block(tower, Vector3(width * 1.06, 0.65, depth * 1.04), Vector3(0.0, top_y, 0.0), _structure_alt_mat)

	# Foreground neon corner signage (kept modest so it frames rather than shouts).
	var sign_w: float = width * rng.randf_range(0.40, 0.56)
	var sign_h: float = sign_w * rng.randf_range(0.28, 0.40)
	var sign_x: float = rng.randf_range(-0.12, 0.12) * width
	var sign_y: float = top_y + 1.9
	_add_sign(tower, Vector2(sign_w, sign_h), Vector3(sign_x, sign_y, depth * 0.5 + 0.08), 0.0, _sign_color(rng), Vector2(3, 2), 1.25, rng.randf() * 120.0)
	_add_block(tower, Vector3(sign_w + 0.45, 0.10, 0.07), Vector3(sign_x, sign_y + sign_h * 0.5 + 0.15, depth * 0.5 + 0.07), _neon_near[_pick_neon(rng)])
	_add_block(tower, Vector3(sign_w + 0.45, 0.10, 0.07), Vector3(sign_x, sign_y - sign_h * 0.5 - 0.15, depth * 0.5 + 0.07), _neon_near["cyan"])

	# Rooftop industrial silhouettes and beacons.
	for k in range(rng.randi_range(2, 4)):
		_add_block(tower, Vector3(rng.randf_range(1.4, 3.0), rng.randf_range(0.8, 1.8), rng.randf_range(1.0, 2.2)), Vector3(rng.randf_range(-0.3, 0.3) * width, top_y + 1.8, rng.randf_range(-0.2, 0.2) * depth), _structure_alt_mat)
	var mast_h: float = rng.randf_range(3.0, 6.0)
	_add_mast(tower, _structure_mat, Vector3(-width * 0.32, top_y + 0.6, 0.0), mast_h, 0.16)
	_add_beacon(tower, Vector3(-width * 0.32, top_y + 0.6 + mast_h, 0.0), 0.26, Color(1.0, 0.16, 0.22), 4.0)
	return tower


# ---------------------------------------------------------------------------
# Mist, air traffic, motes
# ---------------------------------------------------------------------------

func _add_mist_layers(rng: RandomNumberGenerator) -> void:
	# Wide, low cloud banks give volume to the city floor and swallow the bases
	# of the towers, catching cool blue / lavender city glow from below.
	_add_mist(rng, Vector3(-12.0, -12.0, -33.0), Vector2(240.0, 24.0), 0.20, Color(0.11, 0.19, 0.42), Color(0.18, 0.16, 0.38), 3.0, 0.66, 32.0)
	_add_mist(rng, Vector3(24.0, -12.5, -17.0), Vector2(200.0, 24.0), 0.22, Color(0.14, 0.24, 0.48), Color(0.22, 0.18, 0.42), 7.0, 0.82, 28.0)
	_add_mist(rng, Vector3(-20.0, -12.0, -7.2), Vector2(170.0, 22.0), 0.24, Color(0.18, 0.28, 0.54), Color(0.24, 0.20, 0.46), 11.0, 0.93, 26.0)
	# Warm sodium-lit smog pooled over the busy mid-city streets.
	_add_mist(rng, Vector3(10.0, -17.0, -21.0), Vector2(150.0, 13.0), 0.17, Color(0.50, 0.27, 0.18), Color(0.34, 0.15, 0.32), 13.0, 0.86, 30.0)
	# Thin neon-tinged wisps drifting between the megatowers higher up.
	_add_mist(rng, Vector3(-36.0, -1.5, -44.0), Vector2(120.0, 11.0), 0.12, Color(0.12, 0.20, 0.44), Color(0.20, 0.15, 0.38), 17.0, 0.48, 26.0)
	_add_mist(rng, Vector3(32.0, 2.0, -50.0), Vector2(130.0, 10.0), 0.11, Color(0.13, 0.19, 0.44), Color(0.12, 0.27, 0.44), 23.0, 0.42, 28.0)
	_add_mist(rng, Vector3(4.0, -5.0, -25.0), Vector2(120.0, 10.0), 0.11, Color(0.16, 0.24, 0.48), Color(0.20, 0.17, 0.42), 29.0, 0.72, 22.0)


func _add_mist(rng: RandomNumberGenerator, pos: Vector3, size: Vector2, density: float, color_a: Color, color_b: Color, seed_value: float, factor: float, margin: float) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = MIST_SHADER
	mat.set_shader_parameter("density", density)
	mat.set_shader_parameter("color_a", color_a)
	mat.set_shader_parameter("color_b", color_b)
	mat.set_shader_parameter("seed", seed_value)
	mat.set_shader_parameter("noise_scale", rng.randf_range(1.8, 2.8))
	mat.set_shader_parameter("drift_speed", rng.randf_range(0.015, 0.04))

	var quad := QuadMesh.new()
	quad.size = size
	var inst := MeshInstance3D.new()
	inst.name = "MistBank"
	inst.mesh = quad
	inst.material_override = mat
	inst.position = pos
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)
	_scroll(inst, factor, margin)


func _add_air_traffic(rng: RandomNumberGenerator) -> void:
	var specs := [
		Vector3(-48.0, 9.0, -43.0),
		Vector3(22.0, 13.0, -36.0),
		Vector3(-14.0, -2.0, -27.0),
		Vector3(58.0, 4.0, -19.0),
	]
	for i in range(specs.size()):
		var skiff := _make_sky_skiff(rng, rng.randf_range(0.7, 1.25))
		skiff.position = specs[i]
		add_child(skiff)
		_scroll(skiff, rng.randf_range(0.54, 0.72), 16.0, rng.randf_range(0.15, 0.4), rng.randf_range(0.25, 0.55))


func _make_sky_skiff(rng: RandomNumberGenerator, scale_mult: float) -> Node3D:
	var skiff := Node3D.new()
	skiff.name = "SkyTraffic"
	var body := _add_block(skiff, Vector3(1.7, 0.30, 0.42) * scale_mult, Vector3.ZERO, _structure_alt_mat)
	body.rotation_degrees.z = -8.0
	_add_block(skiff, Vector3(0.65, 0.16, 0.9) * scale_mult, Vector3(-0.15, 0.0, 0.0) * scale_mult, _structure_mat)
	_add_block(skiff, Vector3(0.45, 0.12, 0.28) * scale_mult, Vector3(0.45, 0.14, 0.0) * scale_mult, _tower_fore)

	var glow_color: Color = _trail_mats[rng.randi() % _trail_mats.size()].emission
	var trail_mat := _make_emissive(glow_color, 4.2)
	for side in [-1.0, 1.0]:
		_add_block(skiff, Vector3(0.55, 0.07, 0.07) * scale_mult, Vector3(-0.78, 0.0, side * 0.24 * scale_mult), trail_mat)
	var trail_len: float = rng.randf_range(1.4, 3.4) * scale_mult
	var tail := _add_block(skiff, Vector3(trail_len, 0.05, 0.05) * scale_mult, Vector3(-0.72 - trail_len * 0.5, 0.0, 0.0) * scale_mult, trail_mat)
	tail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_block(skiff, Vector3(0.16, 0.16, 0.16) * scale_mult, Vector3(0.62, 0.25, 0.0) * scale_mult, _make_emissive(Color(1.0, 0.22, 0.16), 4.0))
	return skiff


func _add_motes(rng: RandomNumberGenerator) -> void:
	var count := 34
	for i in range(count):
		var frac: float = float(i) / float(count)
		var z: float = lerpf(-36.0, -4.5, frac) + rng.randf_range(-1.4, 1.4)
		var sz: float = lerpf(0.045, 0.13, frac) * rng.randf_range(0.7, 1.3)
		var mote := _make_mote(rng, sz)
		var span: float = _wrap_span(z, 12.0)
		mote.position = Vector3(rng.randf_range(-span * 0.5, span * 0.5), rng.randf_range(-17.0, 18.0), z)
		add_child(mote)
		_scroll(mote, 0.30 + frac * 0.95, 12.0, rng.randf_range(0.1, 0.4), rng.randf_range(0.2, 0.7))


func _make_mote(rng: RandomNumberGenerator, size: float) -> MeshInstance3D:
	var mote := MeshInstance3D.new()
	mote.name = "Mote"
	var mesh := BoxMesh.new()
	mesh.size = Vector3(size, size, size)
	mote.mesh = mesh
	mote.material_override = _mote_mats[rng.randi() % _mote_mats.size()]
	mote.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mote


# ---------------------------------------------------------------------------
# Shared builders
# ---------------------------------------------------------------------------

func _pick_neon(rng: RandomNumberGenerator) -> String:
	var roll := rng.randf()
	if roll < 0.36:
		return "cyan"
	if roll < 0.72:
		return "magenta"
	if roll < 0.90:
		return "amber"
	return "violet"


func _sign_color(rng: RandomNumberGenerator) -> Color:
	var roll := rng.randf()
	if roll < 0.38:
		return NEON_CYAN
	if roll < 0.74:
		return NEON_MAGENTA
	if roll < 0.88:
		return NEON_AMBER
	return NEON_VIOLET


func _beacon_color(rng: RandomNumberGenerator) -> Color:
	return Color(1.0, 0.16, 0.22) if rng.randf() > 0.35 else Color(1.0, 0.44, 0.16)


func _add_sign(parent: Node3D, size: Vector2, pos: Vector3, yaw_deg: float, color: Color, grid: Vector2, glow: float, seed_value: float) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = size
	var inst := MeshInstance3D.new()
	inst.name = "HoloSign"
	inst.mesh = quad
	inst.material_override = _make_sign_material(color, grid, glow, seed_value)
	inst.position = pos
	inst.rotation_degrees.y = yaw_deg
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(inst)
	return inst


func _add_mast(parent: Node3D, mat: Material, base_pos: Vector3, height: float, radius: float) -> MeshInstance3D:
	var mast := MeshInstance3D.new()
	mast.name = "Antenna"
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius * 0.20
	cyl.bottom_radius = radius
	cyl.height = height
	cyl.radial_segments = 7
	mast.mesh = cyl
	mast.material_override = mat
	mast.position = base_pos + Vector3(0.0, height * 0.5, 0.0)
	mast.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mast)
	return mast


func _add_beacon(parent: Node3D, pos: Vector3, radius: float, color: Color, base_energy: float) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 4.0
	mat.disable_receive_shadows = true

	var beacon := MeshInstance3D.new()
	beacon.name = "Beacon"
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 8
	sphere.rings = 5
	beacon.mesh = sphere
	beacon.material_override = mat
	beacon.position = pos
	beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(beacon)
	_beacons.append({
		"mat": mat,
		"phase": randf() * TAU,
		"speed": randf_range(1.4, 2.8),
		"low": 0.6,
		"high": base_energy * 1.7,
	})


func _add_strut(parent: Node3D, from: Vector3, to: Vector3, thickness: float, mat: Material) -> MeshInstance3D:
	var delta: Vector3 = to - from
	var length: float = delta.length()
	if length < 0.001:
		return null
	var mesh := BoxMesh.new()
	mesh.size = Vector3(thickness, length, thickness)
	var inst := MeshInstance3D.new()
	inst.name = "Support"
	inst.mesh = mesh
	inst.material_override = mat
	inst.position = (from + to) * 0.5
	var dir: Vector3 = delta.normalized()
	var axis: Vector3 = Vector3.UP.cross(dir)
	if axis.length_squared() < 1e-6:
		axis = Vector3.RIGHT
	inst.basis = Basis(axis.normalized(), Vector3.UP.angle_to(dir))
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(inst)
	return inst


func _add_block(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	inst.mesh = mesh
	inst.material_override = mat
	inst.position = pos
	inst.rotation_degrees = rot_deg
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(inst)
	return inst
