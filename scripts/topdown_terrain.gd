@tool
class_name TopDownTerrain
extends Node3D

## Top-down ground plane for phase 2. A dark street grid slides toward the
## camera (+Z) to sell forward flight: wide avenue pairs with lane dashes and
## glowing edge strips, cross streets, rooftop blocks with AC units/beacons,
## and low canyon walls framing the playfield. Fades in during the phase
## transition (main.gd drives the alpha via set_fade) so the side-view city
## hands over cleanly to the overhead view.

@export var scroll_speed: float = 13.0
@export var fade: float = 0.0:
	set(value):
		fade = clampf(value, 0.0, 1.0)
		_apply_fade()

const GROUND_Y := -6.0
const BAND_LEN := 36.0

var _time: float = 0.0
var _distance: float = 0.0
var _bands: Array[Node3D] = []
var _mats: Array[StandardMaterial3D] = []
var _neon_mats: Array[StandardMaterial3D] = []

var _ground_mat: StandardMaterial3D
var _road_mat: StandardMaterial3D
var _roof_mat: StandardMaterial3D
var _roof_alt_mat: StandardMaterial3D
var _wall_mat: StandardMaterial3D
var _dash_mat: StandardMaterial3D


func _ready() -> void:
	_build_materials()
	_build()
	_apply_fade()


func _apply_fade() -> void:
	for m in _mats:
		if m == null:
			continue
		m.albedo_color.a = fade
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if fade < 0.999 else BaseMaterial3D.TRANSPARENCY_DISABLED
		m.no_depth_test = false
	for m in _neon_mats:
		if m == null:
			continue
		m.albedo_color.a = fade
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if fade < 0.999 else BaseMaterial3D.TRANSPARENCY_DISABLED


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_time += delta
	_distance += scroll_speed * delta
	for i in range(_bands.size()):
		var band: Node3D = _bands[i]
		if not is_instance_valid(band):
			continue
		var z: float = -BAND_LEN * float(i) + _distance
		while z > BAND_LEN * 0.5:
			z -= BAND_LEN * float(_bands.size())
		band.position.z = z


func _build_materials() -> void:
	# Brighter than the phase-1 night so rooftops read clearly from overhead.
	_ground_mat = _make_mat(Color(0.075, 0.090, 0.150, 1.0), 0.55, 0.6)
	_road_mat = _make_mat(Color(0.038, 0.045, 0.082, 1.0), 0.45, 0.8)
	_roof_mat = _make_rooftop_mat(Color(0.140, 0.165, 0.245, 1.0), 0.6, 0.45)
	_roof_alt_mat = _make_rooftop_mat(Color(0.090, 0.110, 0.185, 1.0), 0.55, 0.55)
	_wall_mat = _make_mat(Color(0.115, 0.135, 0.215, 1.0), 0.7, 0.4)
	_dash_mat = _make_mat(Color(0.55, 0.62, 0.72, 1.0), 0.2, 0.9)
	_mats = [_ground_mat, _road_mat, _roof_mat, _roof_alt_mat, _wall_mat, _dash_mat]
	for c in [Color(0.20, 0.70, 0.95), Color(0.95, 0.42, 0.62), Color(0.95, 0.62, 0.30)]:
		_neon_mats.append(_make_emissive(c))


func _make_mat(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	return m


func _make_rooftop_mat(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var m := _make_mat(color, metallic, roughness)
	m.albedo_texture = _make_rooftop_texture()
	m.uv1_triplanar = true
	return m


func _make_emissive(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color.r, color.g, color.b, 1.0)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 2.4
	return m


func _build() -> void:
	visible = true
	for i in range(5):
		var band := Node3D.new()
		band.name = "TerrainBand"
		band.position = Vector3(0.0, 0.0, -BAND_LEN * float(i))
		add_child(band)
		_bands.append(band)
		_build_band(band, i)


func _block(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	inst.mesh = mesh
	inst.material_override = mat
	inst.position = pos
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(inst)
	return inst


## Rotated block (yaw) — breaks the all-axis-aligned grid from above.
func _block_yaw(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, yaw_deg: float) -> MeshInstance3D:
	var inst := _block(parent, size, pos, mat)
	inst.rotation_degrees.y = yaw_deg
	return inst


## Tapered / cylindrical footprint bodies (CylinderMesh, N-sided prism).
func _prism(parent: Node3D, radius_bottom: float, radius_top: float, height: float, pos: Vector3, mat: Material, yaw_deg: float = 0.0, depth_scale: float = 1.0, segments: int = 8) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius_bottom
	mesh.top_radius = radius_top
	mesh.height = height
	mesh.radial_segments = segments
	inst.mesh = mesh
	inst.material_override = mat
	inst.position = pos
	inst.rotation_degrees.y = yaw_deg
	inst.scale = Vector3(1.0, 1.0, depth_scale)
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(inst)
	return inst


## Flat ring (torus) laid on a rooftop — helipad / plaza halo from above.
func _ring(parent: Node3D, center: Vector3, major: float, minor: float, mat: Material) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.inner_radius = maxf(major - minor, 0.05)
	mesh.outer_radius = major + minor
	mesh.rings = 20
	mesh.ring_segments = 6
	inst.mesh = mesh
	inst.material_override = mat
	inst.position = center
	inst.rotation_degrees.x = 90.0
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(inst)
	return inst


func _add_roof_clutter(band: Node3D, rng: RandomNumberGenerator, center: Vector3, bw: float, bd: float, top_y: float) -> void:
	# Rooftop clutter: AC units, a skylight strip, occasional neon edge.
	for k in range(rng.randi_range(1, 3)):
		_block(band, Vector3(rng.randf_range(0.7, 1.5), rng.randf_range(0.4, 0.8), rng.randf_range(0.7, 1.5)), Vector3(center.x + rng.randf_range(-0.3, 0.3) * bw, top_y + 0.25, center.z + rng.randf_range(-0.32, 0.32) * bd), _roof_alt_mat)
	if rng.randf() > 0.5:
		var neon2: StandardMaterial3D = _neon_mats[rng.randi() % _neon_mats.size()]
		_block(band, Vector3(bw * 0.9, 0.06, 0.14), Vector3(center.x, top_y + 0.05, center.z - bd * 0.5 + 0.4), neon2)


## Faint window-grid texture for rooftops so big flat tops don't read as
## empty slabs from directly overhead.
func _make_rooftop_texture() -> ImageTexture:
	var img := Image.create(128, 128, false, Image.FORMAT_RGB8)
	img.fill(Color(0.09, 0.11, 0.18))
	for y in range(128):
		for x in range(128):
			if y % 16 < 2 or x % 16 < 2:
				img.set_pixel(x, y, Color(0.05, 0.06, 0.10))
			elif (x / 16 + y / 16) % 3 == 0 and (x % 16) > 4 and (x % 16) < 11 and (y % 16) > 4 and (y % 16) < 11:
				img.set_pixel(x, y, Color(0.28, 0.34, 0.48))
	return ImageTexture.create_from_image(img)


func _build_band(band: Node3D, seed_index: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4400 + seed_index * 131

	# Base ground slab (only X span matters; bands wrap in Z).
	_block(band, Vector3(150.0, 0.4, BAND_LEN), Vector3(0.0, GROUND_Y - 0.2, 0.0), _ground_mat)

	# Avenue pair: two dark road strips with center dashes + neon edge lines.
	for ax in [-13.0, 13.0]:
		_block(band, Vector3(5.4, 0.12, BAND_LEN), Vector3(ax, GROUND_Y + 0.06, 0.0), _road_mat)
		for d in range(5):
			_block(band, Vector3(0.28, 0.05, 1.6), Vector3(ax, GROUND_Y + 0.15, -BAND_LEN * 0.5 + 3.6 + float(d) * 7.2), _dash_mat)
		for side in [-1.0, 1.0]:
			var neon: StandardMaterial3D = _neon_mats[rng.randi() % _neon_mats.size()]
			_block(band, Vector3(0.14, 0.05, BAND_LEN), Vector3(ax + side * 2.75, GROUND_Y + 0.14, 0.0), neon)

	# Cross street near the front of each band.
	_block(band, Vector3(150.0, 0.12, 4.6), Vector3(0.0, GROUND_Y + 0.06, BAND_LEN * 0.28), _road_mat)
	for d in range(9):
		_block(band, Vector3(1.8, 0.05, 0.28), Vector3(-56.0 + float(d) * 14.0, GROUND_Y + 0.15, BAND_LEN * 0.28), _dash_mat)

	# Rooftop districts between avenues — varied silhouettes from above:
	# plain towers are only one of six archetypes now.
	for bx in [-34.0, -24.0, -5.5, 5.5, 24.0, 34.0]:
		var bw: float = rng.randf_range(5.5, 8.5)
		var bd: float = rng.randf_range(8.0, 15.0)
		var bh: float = rng.randf_range(1.2, 3.4)
		var bz: float = rng.randf_range(-BAND_LEN * 0.38, BAND_LEN * 0.38)
		var center := Vector3(bx, GROUND_Y, bz)
		var mat: Material = _roof_mat if rng.randf() > 0.45 else _roof_alt_mat
		var kind: int = rng.randi() % 6
		var top_y: float = GROUND_Y + bh
		match kind:
			0:
				# Classic tower (kept, but a minority now).
				_block(band, Vector3(bw, bh, bd), center + Vector3(0.0, bh * 0.5, 0.0), mat)
				_add_roof_clutter(band, rng, center, bw, bd, top_y)
			1:
				# Round drum tower with a neon helipad ring on top.
				var radius: float = minf(bw, bd) * 0.5
				_prism(band, radius, radius * rng.randf_range(0.85, 1.0), bh, center + Vector3(0.0, bh * 0.5, 0.0), mat, rng.randf_range(0.0, 360.0), 1.0, 14)
				var neon_h: StandardMaterial3D = _neon_mats[rng.randi() % _neon_mats.size()]
				_ring(band, Vector3(bx, top_y + 0.08, bz), radius * 0.62, 0.14, neon_h)
			2:
				# Tapered pentagonal spire (narrower at the roof).
				_prism(band, minf(bw, bd) * 0.55, minf(bw, bd) * 0.30, bh, center + Vector3(0.0, bh * 0.5, 0.0), mat, rng.randf_range(0.0, 360.0), bd / maxf(bw, 0.1), 5)
				_add_roof_clutter(band, rng, center, bw * 0.5, bd * 0.5, top_y)
			3:
				# Stepped twin-tier tower with a rotated upper tier.
				_block(band, Vector3(bw, bh * 0.62, bd), center + Vector3(0.0, bh * 0.31, 0.0), mat)
				_block_yaw(band, Vector3(bw * 0.68, bh * 0.44, bd * 0.68), center + Vector3(0.0, bh * 0.62 + bh * 0.22, 0.0), mat, rng.randf_range(12.0, 38.0) * (1.0 if rng.randf() > 0.5 else -1.0))
				_add_roof_clutter(band, rng, center, bw * 0.5, bd * 0.5, top_y)
			4:
				# L/U courtyard block: two bars with a lit inner court.
				var bar_w: float = bw * 0.34
				_block(band, Vector3(bar_w, bh, bd), center + Vector3(-bw * 0.33, bh * 0.5, 0.0), mat)
				_block(band, Vector3(bar_w, bh, bd), center + Vector3(bw * 0.33, bh * 0.5, 0.0), mat)
				_block(band, Vector3(bw, bh * 0.8, bd * 0.3), center + Vector3(0.0, bh * 0.4, -bd * 0.35), mat)
				var neon_c: StandardMaterial3D = _neon_mats[rng.randi() % _neon_mats.size()]
				_block(band, Vector3(bw * 0.3, 0.06, bd * 0.3), center + Vector3(0.0, 0.12, bd * 0.05), neon_c)
			5:
				# Diamond-plan tower (45° rotated square) with a corner beacon.
				_block_yaw(band, Vector3(bw * 0.72, bh, bd * 0.72), center + Vector3(0.0, bh * 0.5, 0.0), mat, 45.0)
				_block(band, Vector3(0.5, 0.5, 0.5), center + Vector3(bw * 0.3, bh + 0.25, bd * 0.3), _neon_mats[rng.randi() % _neon_mats.size()])

	# Low canyon walls framing the playfield edges — segmented with varied
	# heights and shadowed buttresses instead of one long slab.
	for side in [-1.0, 1.0]:
		var seg_n: int = 5
		var seg_len: float = BAND_LEN / float(seg_n)
		for s in range(seg_n):
			var wh: float = rng.randf_range(3.2, 7.2)
			var wz: float = -BAND_LEN * 0.5 + seg_len * (float(s) + 0.5)
			_block(band, Vector3(3.2, wh, seg_len * 0.94), Vector3(side * 46.0, GROUND_Y + wh * 0.5, wz), _wall_mat)
			if s % 2 == 0:
				_block(band, Vector3(1.1, wh * 0.62, 1.2), Vector3(side * 44.6, GROUND_Y + wh * 0.31, wz), _roof_alt_mat)
