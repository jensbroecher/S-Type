@tool
class_name TopDownTerrain
extends Node3D

## Top-down city for phase 2: a deep night canyon seen from high above.
## Tall megatowers (procedural window facades) rise from streets far below,
## so the tilted overhead camera gets real parallax as the city slides
## right-to-left (-X). Traffic light-streams crawl along the canyon floor,
## rooftops carry neon trims, blinking beacons, helipads and holo-signs,
## searchlights sway up from the streets, and stacked drifting mist layers
## sit between the tower tops for a volumetric, rainy-night feel.
##
## main.gd drives `fade` (0..1) during the phase transition: the city rises
## into place from below while the mist and street glow fade in.

@export var scroll_speed: float = 13.0
@export var fade: float = 0.0:
	set(value):
		fade = clampf(value, 0.0, 1.0)
		_apply_fade()

const TOWER_SHADER := preload("res://shaders/tower.gdshader")
const SIGN_SHADER := preload("res://shaders/neon_sign.gdshader")
const BEAM_SHADER := preload("res://shaders/light_beam.gdshader")
const MIST_SHADER := preload("res://shaders/td_mist.gdshader")
const TRAFFIC_SHADER := preload("res://shaders/traffic_lane.gdshader")

## Street level. The gameplay plane is Y = 0; tower tops stay below ~-4.
const GROUND_Y := -50.0
const BAND_LEN := 32.0
const BAND_COUNT := 6
## World Z coverage (camera sees much further up-screen at street level).
const Z_MIN := -118.0
const Z_MAX := 34.0
## Avenue centre lines (world Z), running along X.
const AVENUES: Array[float] = [-96.0, -66.0, -38.0, -12.0, 14.0]
const AVENUE_WIDTH := 5.0
const RISE_DEPTH := 70.0

const NEON_CYAN := Color(0.15, 0.80, 1.0)
const NEON_MAGENTA := Color(1.0, 0.18, 0.62)
const NEON_AMBER := Color(1.0, 0.62, 0.24)
const NEON_VIOLET := Color(0.58, 0.32, 1.0)

var _time: float = 0.0
var _distance: float = 0.0
var _root: Node3D
var _bands: Array[Node3D] = []
var _tower_mats: Array[ShaderMaterial] = []
var _neon_mats: Array[StandardMaterial3D] = []
var _beacon_mat: StandardMaterial3D
var _ground_mat: StandardMaterial3D
var _street_mat: StandardMaterial3D
var _roof_dark_mat: StandardMaterial3D
var _traffic_x_mat: ShaderMaterial
var _traffic_z_mat: ShaderMaterial
var _mist_layers: Array[MeshInstance3D] = []
var _mist_mats: Array[ShaderMaterial] = []
var _beams: Array[Dictionary] = []  # {node, base_rot: Vector3, speed, phase}


func _ready() -> void:
	_build_materials()
	_build()
	_apply_fade()


# ---------------------------------------------------------------------------
# Fade / per-frame
# ---------------------------------------------------------------------------

func _apply_fade() -> void:
	visible = fade > 0.001
	if _root != null:
		var e: float = 1.0 - pow(1.0 - fade, 3.0)
		_root.position.y = -RISE_DEPTH * (1.0 - e)
	for m in _mist_mats:
		if m != null:
			m.set_shader_parameter("fade", fade)
	for m in [_traffic_x_mat, _traffic_z_mat]:
		if m != null:
			m.set_shader_parameter("fade", fade)


func _process(delta: float) -> void:
	if Engine.is_editor_hint() or not visible:
		return
	_time += delta
	_distance += scroll_speed * delta
	var total: float = BAND_LEN * float(_bands.size())
	for i in range(_bands.size()):
		var band: Node3D = _bands[i]
		if not is_instance_valid(band):
			continue
		# Wrap with fmod (no while loops: a growing _distance could spin them).
		# The chain is centred on X = 0 so both screen edges stay covered.
		var x: float = fmod(BAND_LEN * float(i) - _distance + total * 0.5, total)
		if x < 0.0:
			x += total
		band.position.x = x - total * 0.5

	# Mist drifts with the ground (plus its own slow wind in the shader);
	# each layer moves at the ground's rate so it stays locked to the city.
	for m in _mist_mats:
		m.set_shader_parameter("scroll", Vector2(_distance, 0.0))
	_traffic_x_mat.set_shader_parameter("ground_offset", _distance)

	# Aviation beacons: slow double-blink.
	var blink: float = fmod(_time, 1.6)
	var on: bool = blink < 0.08 or (blink > 0.22 and blink < 0.30)
	_beacon_mat.emission_energy_multiplier = 7.0 if on else 0.25

	for b in _beams:
		var node: Node3D = b["node"]
		if not is_instance_valid(node):
			continue
		var base: Vector3 = b["base_rot"]
		var t: float = _time * float(b["speed"]) + float(b["phase"])
		node.rotation = base + Vector3(sin(t) * 0.32, 0.0, cos(t * 0.8) * 0.36)


# ---------------------------------------------------------------------------
# Materials
# ---------------------------------------------------------------------------

func _build_materials() -> void:
	_ground_mat = _make_mat(Color(0.030, 0.034, 0.060), 0.0, 0.9)
	_street_mat = _make_mat(Color(0.014, 0.016, 0.030), 0.3, 0.25)
	_roof_dark_mat = _make_mat(Color(0.045, 0.050, 0.085), 0.2, 0.7)

	# Facade variants: cool office blue, warm residential, magenta-heavy
	# entertainment towers, and dark industrial slabs.
	var variants := [
		{"wall_color": Color(0.012, 0.016, 0.032), "wall_alt": Color(0.022, 0.026, 0.048), "window_density": 0.26, "window_energy": 1.5, "cool_window": Color(0.50, 0.76, 1.0), "warm_window": Color(1.0, 0.70, 0.40)},
		{"wall_color": Color(0.018, 0.014, 0.026), "wall_alt": Color(0.030, 0.022, 0.038), "window_density": 0.30, "window_energy": 1.4, "cool_window": Color(1.0, 0.74, 0.46), "warm_window": Color(1.0, 0.56, 0.28)},
		{"wall_color": Color(0.016, 0.012, 0.030), "wall_alt": Color(0.032, 0.018, 0.048), "window_density": 0.22, "window_energy": 1.7, "cool_window": Color(0.62, 0.40, 1.0), "warm_window": Color(1.0, 0.30, 0.66)},
		{"wall_color": Color(0.010, 0.012, 0.020), "wall_alt": Color(0.018, 0.020, 0.030), "window_density": 0.12, "window_energy": 1.3, "cool_window": Color(0.36, 0.90, 1.0), "warm_window": Color(1.0, 0.70, 0.36)},
	]
	for v in variants:
		var m := ShaderMaterial.new()
		m.shader = TOWER_SHADER
		for key in v:
			m.set_shader_parameter(key, v[key])
		m.set_shader_parameter("haze_color", Color(0.05, 0.04, 0.13))
		m.set_shader_parameter("haze_amount", 0.18)
		m.set_shader_parameter("haze_glow", 0.08)
		m.set_shader_parameter("edge_rim", 0.12)
		m.set_shader_parameter("metallic_v", 0.2)
		m.set_shader_parameter("roughness_v", 0.75)
		m.set_shader_parameter("window_grid", Vector2(0.9, 1.25))
		m.set_shader_parameter("screen_chance", 0.05)
		_tower_mats.append(m)

	for c in [NEON_CYAN, NEON_MAGENTA, NEON_AMBER, NEON_VIOLET]:
		_neon_mats.append(_make_emissive(c, 2.4))
	_beacon_mat = _make_emissive(Color(1.0, 0.10, 0.12), 5.0)

	_traffic_x_mat = ShaderMaterial.new()
	_traffic_x_mat.shader = TRAFFIC_SHADER
	_traffic_x_mat.set_shader_parameter("along_z", false)
	_traffic_x_mat.set_shader_parameter("speed", 7.5)
	_traffic_x_mat.set_shader_parameter("density", 0.32)
	_traffic_z_mat = ShaderMaterial.new()
	_traffic_z_mat.shader = TRAFFIC_SHADER
	_traffic_z_mat.set_shader_parameter("along_z", true)
	_traffic_z_mat.set_shader_parameter("speed", 5.5)
	_traffic_z_mat.set_shader_parameter("spacing", 18.0)
	_traffic_z_mat.set_shader_parameter("density", 0.22)
	_traffic_z_mat.set_shader_parameter("energy", 1.3)


func _make_mat(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	return m


func _make_emissive(color_in: Color, energy: float) -> StandardMaterial3D:
	var color: Color = _bg_color(color_in)
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	m.disable_receive_shadows = true
	return m


# ---------------------------------------------------------------------------
# Build
# ---------------------------------------------------------------------------

func _build() -> void:
	_root = Node3D.new()
	_root.name = "CityRoot"
	add_child(_root)
	for i in range(BAND_COUNT):
		var band := Node3D.new()
		band.name = "CityBand_%d" % i
		band.position = Vector3(BAND_LEN * float(i), 0.0, 0.0)
		_root.add_child(band)
		_bands.append(band)
		_build_band(band, i)
	_build_mist()


func _mesh(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.material_override = mat
	inst.position = pos
	inst.rotation_degrees = rot_deg
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(inst)
	return inst


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, yaw_deg: float = 0.0) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _mesh(parent, mesh, pos, mat, Vector3(0.0, yaw_deg, 0.0))


func _plane(parent: Node3D, size: Vector2, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := PlaneMesh.new()
	mesh.size = size
	return _mesh(parent, mesh, pos, mat)


func _build_band(band: Node3D, seed_index: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7100 + seed_index * 977
	var depth: float = Z_MAX - Z_MIN
	var z_mid: float = (Z_MAX + Z_MIN) * 0.5

	# Canyon floor + wet streets (low roughness catches the neon) + traffic.
	_box(band, Vector3(BAND_LEN + 0.05, 1.0, depth), Vector3(0.0, GROUND_Y - 0.5, z_mid), _ground_mat)
	for az in AVENUES:
		_plane(band, Vector2(BAND_LEN + 0.05, AVENUE_WIDTH + 1.6), Vector3(0.0, GROUND_Y + 0.02, az), _street_mat)
		_plane(band, Vector2(BAND_LEN + 0.05, AVENUE_WIDTH), Vector3(0.0, GROUND_Y + 0.06, az), _traffic_x_mat)
	# One cross street per band (along Z).
	var cross_x: float = -BAND_LEN * 0.5 + 2.2
	_plane(band, Vector2(4.4, depth), Vector3(cross_x, GROUND_Y + 0.03, z_mid), _street_mat)
	_plane(band, Vector2(3.2, depth), Vector3(cross_x, GROUND_Y + 0.07, z_mid), _traffic_z_mat)

	# City blocks between the avenues, split by the cross street.
	var edges: Array[float] = [Z_MIN]
	for az in AVENUES:
		edges.append(az - AVENUE_WIDTH * 0.5 - 0.8)
		edges.append(az + AVENUE_WIDTH * 0.5 + 0.8)
	edges.append(Z_MAX)
	var block_x0: float = cross_x + 2.2 + 0.8
	var block_x1: float = BAND_LEN * 0.5 - 0.6
	for k in range(0, edges.size() - 1, 2):
		var z0: float = edges[k]
		var z1: float = edges[k + 1]
		if z1 - z0 < 4.0:
			continue
		_fill_block(band, rng, block_x0, block_x1, z0, z1)

	# Searchlights sweeping up out of the canyon.
	for s in range(rng.randi_range(0, 2)):
		_add_searchlight(band, rng, Vector3(cross_x, GROUND_Y + 0.5, rng.randf_range(Z_MIN + 20.0, 0.0)))


## Fills one city block with 1-3 towers side by side along X.
func _fill_block(band: Node3D, rng: RandomNumberGenerator, x0: float, x1: float, z0: float, z1: float) -> void:
	var width: float = x1 - x0
	var count: int = rng.randi_range(1, 3)
	var slot: float = width / float(count)
	for i in range(count):
		var cx: float = x0 + slot * (float(i) + 0.5)
		var w: float = slot * rng.randf_range(0.70, 0.92)
		var cz: float = (z0 + z1) * 0.5 + rng.randf_range(-0.8, 0.8)
		var d: float = (z1 - z0) * rng.randf_range(0.62, 0.90)
		# Towers near the bottom of the screen stay lower so they never
		# poke into the camera; the far canyon gets the tallest spires.
		var near_t: float = clampf((cz - Z_MIN) / (Z_MAX - Z_MIN), 0.0, 1.0)
		var top_max: float = lerpf(-4.0, -12.0, near_t)
		var top_min: float = lerpf(-30.0, -38.0, near_t)
		var top_y: float = rng.randf_range(top_min, top_max)
		_add_tower(band, rng, Vector3(cx, GROUND_Y, cz), w, d, top_y - GROUND_Y)


func _add_tower(band: Node3D, rng: RandomNumberGenerator, base: Vector3, w: float, d: float, h: float) -> void:
	var mat: ShaderMaterial = _tower_mats[rng.randi() % _tower_mats.size()]
	var kind: int = rng.randi() % 5
	var top_y: float = base.y + h
	var roof_w: float = w
	var roof_d: float = d
	match kind:
		0, 1:
			# Plain slab, sometimes with a setback crown.
			_box(band, Vector3(w, h, d), base + Vector3(0.0, h * 0.5, 0.0), mat)
			if kind == 1:
				var ch: float = rng.randf_range(2.0, 5.0)
				roof_w = w * 0.62
				roof_d = d * 0.62
				_box(band, Vector3(roof_w, ch, roof_d), base + Vector3(0.0, h + ch * 0.5, 0.0), mat)
				top_y += ch
		2:
			# Stepped ziggurat: three tiers.
			var h1: float = h * 0.62
			var h2: float = h * 0.25
			var h3: float = h * 0.13
			_box(band, Vector3(w, h1, d), base + Vector3(0.0, h1 * 0.5, 0.0), mat)
			_box(band, Vector3(w * 0.78, h2, d * 0.78), base + Vector3(0.0, h1 + h2 * 0.5, 0.0), mat)
			_box(band, Vector3(w * 0.52, h3, d * 0.52), base + Vector3(0.0, h1 + h2 + h3 * 0.5, 0.0), mat)
			roof_w = w * 0.52
			roof_d = d * 0.52
		3:
			# Round tower.
			var cyl := CylinderMesh.new()
			var r: float = minf(w, d) * 0.5
			cyl.top_radius = r
			cyl.bottom_radius = r
			cyl.height = h
			cyl.radial_segments = 20
			_mesh(band, cyl, base + Vector3(0.0, h * 0.5, 0.0), mat)
			roof_w = r * 1.6
			roof_d = r * 1.6
			var ring := TorusMesh.new()
			ring.inner_radius = r * 0.55
			ring.outer_radius = r * 0.66
			ring.rings = 24
			ring.ring_segments = 6
			_mesh(band, ring, Vector3(base.x, top_y + 0.1, base.z), _neon_mats[rng.randi() % _neon_mats.size()])
		4:
			# Twin needles on a shared podium.
			var ph: float = h * 0.35
			_box(band, Vector3(w, ph, d), base + Vector3(0.0, ph * 0.5, 0.0), mat)
			for side in [-1.0, 1.0]:
				var nh: float = h * rng.randf_range(0.75, 1.0)
				_box(band, Vector3(w * 0.36, nh, d * 0.36), base + Vector3(side * w * 0.24, nh * 0.5, side * d * 0.18), mat)
				_box(band, Vector3(0.5, 0.5, 0.5), base + Vector3(side * w * 0.24, nh + 0.25, side * d * 0.18), _beacon_mat)
			roof_w = w
			roof_d = d
			top_y = base.y + ph

	if kind != 3 and kind != 4:
		_decorate_roof(band, rng, Vector3(base.x, top_y, base.z), roof_w, roof_d)

	# Holo-sign on the camera-facing (+Z) facade, only on walls that really
	# run full depth up to the sign (setback crowns / upper tiers / needles
	# are narrower and would leave the sign hanging in the air).
	var solid_h: float = h
	match kind:
		2:
			solid_h = h * 0.62
		4:
			solid_h = h * 0.35
	if rng.randf() < 0.32 and solid_h > 14.0:
		var sign := QuadMesh.new()
		var sw: float = minf(w * 0.7, 5.0)
		var sh: float = minf(rng.randf_range(5.0, 11.0), solid_h * 0.5)
		sign.size = Vector2(sw, sh)
		var smat := ShaderMaterial.new()
		smat.shader = SIGN_SHADER
		smat.set_shader_parameter("color", [NEON_CYAN, NEON_MAGENTA, NEON_AMBER, NEON_VIOLET][rng.randi() % 4])
		smat.set_shader_parameter("glyph_grid", Vector2(1.0, float(rng.randi_range(3, 5))))
		smat.set_shader_parameter("glow", 1.4)
		smat.set_shader_parameter("seed", rng.randf() * 50.0)
		var face_z: float = base.z + d * 0.5 + 0.06
		var sx: float = base.x + rng.randf_range(-0.2, 0.2) * w
		if kind == 3:
			# Round tower: narrow sign, tucked into the curved wall.
			var r: float = minf(w, d) * 0.5
			sign.size = Vector2(minf(sw, r * 0.5), sh)
			face_z = base.z + r + 0.05
			sx = base.x
		_mesh(band, sign, Vector3(sx, base.y + solid_h - sh * 0.5 - rng.randf_range(1.0, 4.0), face_z), smat)


func _decorate_roof(band: Node3D, rng: RandomNumberGenerator, top: Vector3, w: float, d: float) -> void:
	# Neon trim around the roof edge.
	if rng.randf() < 0.55:
		var neon: StandardMaterial3D = _neon_mats[rng.randi() % _neon_mats.size()]
		var t: float = 0.16
		_box(band, Vector3(w, t, t), top + Vector3(0.0, 0.06, d * 0.5), neon)
		_box(band, Vector3(w, t, t), top + Vector3(0.0, 0.06, -d * 0.5), neon)
		_box(band, Vector3(t, t, d), top + Vector3(w * 0.5, 0.06, 0.0), neon)
		_box(band, Vector3(t, t, d), top + Vector3(-w * 0.5, 0.06, 0.0), neon)
	var roll: float = rng.randf()
	if roll < 0.22:
		# Helipad: dark pad with a glowing ring and an H-bar.
		var pad := CylinderMesh.new()
		var r: float = minf(w, d) * 0.34
		pad.top_radius = r
		pad.bottom_radius = r
		pad.height = 0.2
		_mesh(band, pad, top + Vector3(0.0, 0.1, 0.0), _roof_dark_mat)
		var ring := TorusMesh.new()
		ring.inner_radius = r * 0.82
		ring.outer_radius = r * 0.92
		ring.rings = 24
		ring.ring_segments = 4
		_mesh(band, ring, top + Vector3(0.0, 0.22, 0.0), _neon_mats[0])
		_box(band, Vector3(r * 0.9, 0.06, 0.18), top + Vector3(0.0, 0.24, 0.0), _neon_mats[2])
	else:
		# Rooftop machinery: AC units, water tanks, antenna with beacon.
		for k in range(rng.randi_range(2, 4)):
			var s := Vector3(rng.randf_range(0.8, 1.8), rng.randf_range(0.5, 1.2), rng.randf_range(0.8, 1.8))
			_box(band, s, top + Vector3(rng.randf_range(-0.32, 0.32) * w, s.y * 0.5, rng.randf_range(-0.32, 0.32) * d), _roof_dark_mat)
	if rng.randf() < 0.45:
		var ah: float = rng.randf_range(2.0, 4.5)
		var ax: float = rng.randf_range(-0.3, 0.3) * w
		var az: float = rng.randf_range(-0.3, 0.3) * d
		_box(band, Vector3(0.14, ah, 0.14), top + Vector3(ax, ah * 0.5, az), _roof_dark_mat)
		var bead := SphereMesh.new()
		bead.radius = 0.32
		bead.height = 0.64
		_mesh(band, bead, top + Vector3(ax, ah + 0.2, az), _beacon_mat)


func _add_searchlight(band: Node3D, rng: RandomNumberGenerator, pos: Vector3) -> void:
	var pivot := Node3D.new()
	pivot.position = pos
	band.add_child(pivot)
	var quad := QuadMesh.new()
	quad.size = Vector2(5.0, 46.0)
	var mat := ShaderMaterial.new()
	mat.shader = BEAM_SHADER
	mat.set_shader_parameter("color", [Color(0.55, 0.75, 1.0), Color(1.0, 0.45, 0.75), Color(0.75, 0.6, 1.0)][rng.randi() % 3])
	mat.set_shader_parameter("intensity", 0.32)
	mat.set_shader_parameter("spread", 0.8)
	mat.set_shader_parameter("seed", rng.randf() * 10.0)
	# Quad grows upward from the pivot (emitter at its bottom edge).
	_mesh(pivot, quad, Vector3(0.0, 23.0, 0.0), mat)
	var base_rot := Vector3(0.0, rng.randf_range(-0.3, 0.3), 0.0)
	pivot.rotation = base_rot
	_beams.append({"node": pivot, "base_rot": base_rot, "speed": rng.randf_range(0.25, 0.5), "phase": rng.randf() * TAU})


func _build_mist() -> void:
	# Stacked cloud decks: thick low murk near the streets, thinner wisps
	# between the tower tops. Colours pick up the city's violet/magenta glow.
	var layers := [
		{"y": -44.0, "density": 0.75, "coverage": 0.85, "scale": 0.022, "a": Color(0.06, 0.04, 0.13), "b": Color(0.26, 0.08, 0.26), "seed": 1.0},
		{"y": -33.0, "density": 0.60, "coverage": 0.70, "scale": 0.028, "a": Color(0.05, 0.06, 0.15), "b": Color(0.16, 0.12, 0.32), "seed": 2.3},
		{"y": -22.0, "density": 0.50, "coverage": 0.58, "scale": 0.034, "a": Color(0.07, 0.08, 0.18), "b": Color(0.20, 0.11, 0.30), "seed": 3.7},
		{"y": -11.0, "density": 0.36, "coverage": 0.48, "scale": 0.042, "a": Color(0.10, 0.11, 0.22), "b": Color(0.24, 0.17, 0.36), "seed": 5.1},
	]
	for L in layers:
		var mesh := PlaneMesh.new()
		mesh.size = Vector2(260.0, Z_MAX - Z_MIN + 40.0)
		var mat := ShaderMaterial.new()
		mat.shader = MIST_SHADER
		mat.set_shader_parameter("density", L["density"])
		mat.set_shader_parameter("coverage", L["coverage"])
		mat.set_shader_parameter("noise_scale", L["scale"])
		mat.set_shader_parameter("color_a", L["a"])
		mat.set_shader_parameter("color_b", L["b"])
		mat.set_shader_parameter("seed", L["seed"])
		mat.render_priority = int(float(L["y"]) / 10.0) + 6
		var inst := _mesh(_root, mesh, Vector3(0.0, float(L["y"]), (Z_MAX + Z_MIN) * 0.5), mat)
		inst.name = "MistLayer"
		_mist_layers.append(inst)
		_mist_mats.append(mat)

## Background colours follow the shared `bg_saturation` shader global so the
## city never out-shouts ships, enemies and bullets.
static func _bg_color(c: Color) -> Color:
	var entry: Variant = ProjectSettings.get_setting("shader_globals/bg_saturation", {})
	var sat: float = 0.5
	if entry is Dictionary and (entry as Dictionary).has("value"):
		sat = float((entry as Dictionary)["value"])
	var val: float = 0.8
	var v_entry: Variant = ProjectSettings.get_setting("shader_globals/bg_value", {})
	if v_entry is Dictionary and (v_entry as Dictionary).has("value"):
		val = float((v_entry as Dictionary)["value"])
	var l: float = c.r * 0.299 + c.g * 0.587 + c.b * 0.114
	return Color(lerpf(l, c.r, sat) * val, lerpf(l, c.g, sat) * val, lerpf(l, c.b, sat) * val, c.a)
