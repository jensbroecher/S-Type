@tool
class_name ShipPart
extends Node3D

## Base class for all procedural modular spaceship parts.
## Coordinate convention for S-Type:
##   +X = Forward (nose / direction of fire)
##   -X = Rear (engines)
##   +Y = Up (dorsal / canopy)
##   -Y = Down (ventral)
##   +Z / -Z = Starboard / Port (wings)


func build(_palette: ShipPalette, _config: Dictionary = {}) -> void:
	pass


func clear_children() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()


func add_box(
	mesh_name: String,
	size: Vector3,
	pos: Vector3,
	mat: Material,
	rot_deg: Vector3 = Vector3.ZERO
) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _spawn_mesh(mesh_name, mesh, pos, mat, rot_deg)


func add_cylinder(
	mesh_name: String,
	top_radius: float,
	bottom_radius: float,
	height: float,
	pos: Vector3,
	mat: Material,
	rot_deg: Vector3 = Vector3.ZERO,
	radial_segments: int = 20
) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_radius
	mesh.bottom_radius = bottom_radius
	mesh.height = height
	mesh.radial_segments = radial_segments
	return _spawn_mesh(mesh_name, mesh, pos, mat, rot_deg)


func add_capsule(
	mesh_name: String,
	radius: float,
	height: float,
	pos: Vector3,
	mat: Material,
	rot_deg: Vector3 = Vector3.ZERO
) -> MeshInstance3D:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 20
	return _spawn_mesh(mesh_name, mesh, pos, mat, rot_deg)


func add_sphere(
	mesh_name: String,
	radius: float,
	scale_vec: Vector3,
	pos: Vector3,
	mat: Material,
	rot_deg: Vector3 = Vector3.ZERO
) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 24
	mesh.rings = 14
	var inst := _spawn_mesh(mesh_name, mesh, pos, mat, rot_deg)
	inst.scale = scale_vec
	return inst


## Builds a smooth, sculpted 8-sided beveled fuselage/nacelle lofted along X.
## Each station dictionary supports:
##   x: float, y: float (center Y), h: float (total height), w: float (total width),
##   top_bevel: float (0.1..0.95, top width ratio), bot_bevel: float (0.1..0.95),
##   chine_h: float (0.1..0.9, side wall height ratio)
func add_lofted_body(
	mesh_name: String,
	stations: Array,
	pos: Vector3,
	mat: Material,
	rot_deg: Vector3 = Vector3.ZERO,
	smooth: bool = true
) -> MeshInstance3D:
	if stations.size() < 2:
		return null

	var rings: Array = []
	var centers: Array[Vector3] = []

	for s_dict in stations:
		var sx: float = s_dict.get("x", 0.0)
		var sy: float = s_dict.get("y", 0.0)
		var hh: float = maxf(s_dict.get("h", 1.0) * 0.5, 0.015)
		var hw: float = maxf(s_dict.get("w", 1.0) * 0.5, 0.015)
		var tb: float = clampf(s_dict.get("top_bevel", 0.52), 0.08, 0.95)
		var bb: float = clampf(s_dict.get("bot_bevel", 0.56), 0.08, 0.95)
		var ch: float = clampf(s_dict.get("chine_h", 0.42), 0.08, 0.9)

		centers.append(Vector3(sx, sy, 0.0))
		# 8-point sculpted aerodynamic cross-section in YZ plane
		var ring: Array[Vector3] = [
			Vector3(sx, sy + hh,       -hw * tb), # 0: top-port
			Vector3(sx, sy + hh,        hw * tb), # 1: top-starboard
			Vector3(sx, sy + hh * ch,   hw),      # 2: upper-chine starboard
			Vector3(sx, sy - hh * ch,   hw),      # 3: lower-chine starboard
			Vector3(sx, sy - hh,        hw * bb), # 4: bottom-starboard
			Vector3(sx, sy - hh,       -hw * bb), # 5: bottom-port
			Vector3(sx, sy - hh * ch,  -hw),      # 6: lower-chine port
			Vector3(sx, sy + hh * ch,  -hw),      # 7: upper-chine port
		]
		rings.append(ring)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var ring_count := rings.size()
	for i in range(ring_count - 1):
		var r0: Array = rings[i]
		var r1: Array = rings[i + 1]
		var c0: Vector3 = centers[i]
		var c1: Vector3 = centers[i + 1]

		for j in range(8):
			var jn: int = (j + 1) % 8
			var p00: Vector3 = r0[j]
			var p01: Vector3 = r0[jn]
			var p11: Vector3 = r1[jn]
			var p10: Vector3 = r1[j]

			var mid_out := ((p00 + p01 + p10 + p11) * 0.25) - ((c0 + c1) * 0.5)
			if smooth:
				var n00 := (p00 - c0).normalized()
				var n01 := (p01 - c0).normalized()
				var n11 := (p11 - c1).normalized()
				var n10 := (p10 - c1).normalized()
				_add_smooth_quad(st, p00, p10, p11, p01, n00, n10, n11, n01, mid_out)
			else:
				_add_quad(st, p00, p10, p11, p01, mid_out)

	# Cap rear (-X) and front (+X) stations
	var rear_dir: Vector3 = Vector3.LEFT if centers[0].x <= centers[ring_count - 1].x else Vector3.RIGHT
	_add_ring_cap(st, rings[0], centers[0], rear_dir)
	_add_ring_cap(st, rings[ring_count - 1], centers[ring_count - 1], -rear_dir)

	var mesh := st.commit()
	return _spawn_mesh(mesh_name, mesh, pos, mat, rot_deg)


## Revolves a 2D profile (Array of Vector2(x, radius)) around the X axis.
## Great for rounded thruster bells, sleek gun barrels, nose cones, and sensor pods.
func add_lathe_body(
	mesh_name: String,
	profile: Array,
	pos: Vector3,
	mat: Material,
	radial_segments: int = 18,
	rot_deg: Vector3 = Vector3.ZERO
) -> MeshInstance3D:
	if profile.size() < 2:
		return null

	var rings: Array = []
	var centers: Array[Vector3] = []
	for pt in profile:
		var v: Vector2 = pt
		var r: float = maxf(v.y, 0.008)
		centers.append(Vector3(v.x, 0.0, 0.0))
		var ring: Array[Vector3] = []
		for s in range(radial_segments):
			var ang: float = TAU * float(s) / float(radial_segments)
			ring.append(Vector3(v.x, cos(ang) * r, sin(ang) * r))
		rings.append(ring)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var n_rings := rings.size()
	for i in range(n_rings - 1):
		var r0: Array = rings[i]
		var r1: Array = rings[i + 1]
		var c0: Vector3 = centers[i]
		var c1: Vector3 = centers[i + 1]
		for j in range(radial_segments):
			var jn: int = (j + 1) % radial_segments
			var p00: Vector3 = r0[j]
			var p01: Vector3 = r0[jn]
			var p11: Vector3 = r1[jn]
			var p10: Vector3 = r1[j]
			var mid_out := ((p00 + p01 + p10 + p11) * 0.25) - ((c0 + c1) * 0.5)
			var n00 := (p00 - c0).normalized()
			var n01 := (p01 - c0).normalized()
			var n11 := (p11 - c1).normalized()
			var n10 := (p10 - c1).normalized()
			_add_smooth_quad(st, p00, p10, p11, p01, n00, n10, n11, n01, mid_out)

	var start_dir: Vector3 = Vector3.LEFT if centers[0].x <= centers[n_rings - 1].x else Vector3.RIGHT
	_add_ring_cap(st, rings[0], centers[0], start_dir)
	_add_ring_cap(st, rings[n_rings - 1], centers[n_rings - 1], -start_dir)

	var mesh := st.commit()
	return _spawn_mesh(mesh_name, mesh, pos, mat, rot_deg)


## Builds a sculpted 6-point aerodynamic airfoil wing extending along `side * Z` (+1 starboard, -1 port).
func add_airfoil_wing(
	mesh_name: String,
	side: float,
	root_chord: float,
	tip_chord: float,
	span: float,
	sweep_x: float,
	dihedral_y: float,
	root_thickness: float,
	tip_thickness: float,
	pos: Vector3,
	mat: Material,
	camber: float = 0.18
) -> MeshInstance3D:
	var s: float = 1.0 if side >= 0.0 else -1.0
	var tip_z: float = s * span

	var root_ring := _make_airfoil_ring(0.0, 0.0, 0.0, root_chord, root_thickness, camber)
	var tip_ring := _make_airfoil_ring(sweep_x, dihedral_y, tip_z, tip_chord, tip_thickness, camber)
	var root_center := Vector3(0.0, 0.0, 0.0)
	var tip_center := Vector3(sweep_x, dihedral_y, tip_z)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var pts := root_ring.size()
	for i in range(pts):
		var inx: int = (i + 1) % pts
		var p00: Vector3 = root_ring[i]
		var p01: Vector3 = root_ring[inx]
		var p11: Vector3 = tip_ring[inx]
		var p10: Vector3 = tip_ring[i]
		var mid_out := ((p00 + p01 + p10 + p11) * 0.25) - ((root_center + tip_center) * 0.5)
		_add_quad(st, p00, p10, p11, p01, mid_out)

	_add_ring_cap(st, tip_ring, tip_center, Vector3(0.0, 0.0, s))
	_add_ring_cap(st, root_ring, root_center, Vector3(0.0, 0.0, -s))

	var mesh := st.commit()
	return _spawn_mesh(mesh_name, mesh, pos, mat, Vector3.ZERO)


## Builds a swept vertical stabilizer / fin extending along +Y (or angled via rot_deg).
func add_airfoil_fin(
	mesh_name: String,
	root_chord: float,
	tip_chord: float,
	height_y: float,
	sweep_x: float,
	root_thickness: float,
	tip_thickness: float,
	pos: Vector3,
	mat: Material,
	rot_deg: Vector3 = Vector3.ZERO
) -> MeshInstance3D:
	var root_ring := _make_vertical_foil_ring(0.0, 0.0, root_chord, root_thickness)
	var tip_ring := _make_vertical_foil_ring(sweep_x, height_y, tip_chord, tip_thickness)
	var root_center := Vector3(0.0, 0.0, 0.0)
	var tip_center := Vector3(sweep_x, height_y, 0.0)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var pts := root_ring.size()
	for i in range(pts):
		var inx: int = (i + 1) % pts
		var p00: Vector3 = root_ring[i]
		var p01: Vector3 = root_ring[inx]
		var p11: Vector3 = tip_ring[inx]
		var p10: Vector3 = tip_ring[i]
		var mid_out := ((p00 + p01 + p10 + p11) * 0.25) - ((root_center + tip_center) * 0.5)
		_add_quad(st, p00, p10, p11, p01, mid_out)

	_add_ring_cap(st, tip_ring, tip_center, Vector3.UP)
	_add_ring_cap(st, root_ring, root_center, Vector3.DOWN)

	var mesh := st.commit()
	return _spawn_mesh(mesh_name, mesh, pos, mat, rot_deg)


## Legacy helper kept for beveled prisms where needed.
func add_tapered_prism(
	mesh_name: String,
	length_x: float,
	rear_size: Vector2,
	front_size: Vector2,
	pos: Vector3,
	mat: Material,
	front_offset_yz: Vector2 = Vector2.ZERO,
	rot_deg: Vector3 = Vector3.ZERO
) -> MeshInstance3D:
	return add_lofted_body(mesh_name, [
		{"x": -length_x * 0.5, "y": 0.0, "h": rear_size.x, "w": rear_size.y, "top_bevel": 0.72, "bot_bevel": 0.72, "chine_h": 0.55},
		{"x":  length_x * 0.5, "y": front_offset_yz.x, "h": front_size.x, "w": front_size.y, "top_bevel": 0.72, "bot_bevel": 0.72, "chine_h": 0.55},
	], pos, mat, rot_deg, false)


func _make_airfoil_ring(cx: float, cy: float, cz: float, chord: float, thickness: float, camber: float) -> Array[Vector3]:
	var ht: float = thickness * 0.5
	return [
		Vector3(cx + chord * 0.5,  cy,                          cz), # 0: sharp leading edge
		Vector3(cx + chord * 0.16, cy + ht * (1.0 + camber),    cz), # 1: upper crest
		Vector3(cx - chord * 0.24, cy + ht * (0.62 + camber * 0.4), cz), # 2: upper rear slope
		Vector3(cx - chord * 0.5,  cy,                          cz), # 3: sharp trailing edge
		Vector3(cx - chord * 0.24, cy - ht * 0.48,              cz), # 4: lower rear slope
		Vector3(cx + chord * 0.16, cy - ht * 0.85,              cz), # 5: lower front belly
	]


func _make_vertical_foil_ring(cx: float, cy: float, chord: float, thickness: float) -> Array[Vector3]:
	var ht: float = thickness * 0.5
	return [
		Vector3(cx + chord * 0.5,  cy, 0.0),
		Vector3(cx + chord * 0.14, cy, ht),
		Vector3(cx - chord * 0.26, cy, ht * 0.6),
		Vector3(cx - chord * 0.5,  cy, 0.0),
		Vector3(cx - chord * 0.26, cy, -ht * 0.6),
		Vector3(cx + chord * 0.14, cy, -ht),
	]


func _add_ring_cap(st: SurfaceTool, ring: Array, center: Vector3, outward_normal: Vector3) -> void:
	var n := outward_normal.normalized()
	var count := ring.size()
	for i in range(count):
		var p0: Vector3 = ring[i]
		var p1: Vector3 = ring[(i + 1) % count]
		_add_tri(st, center, p0, p1, n)


func _spawn_mesh(
	mesh_name: String,
	mesh: Mesh,
	pos: Vector3,
	mat: Material,
	rot_deg: Vector3
) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	inst.name = mesh_name
	inst.mesh = mesh
	inst.position = pos
	inst.rotation_degrees = rot_deg
	inst.material_override = mat
	add_child(inst)
	return inst


func _add_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, normal: Vector3) -> void:
	var v1 := b
	var v2 := c
	if (v1 - a).cross(v2 - a).dot(normal) > 0.0:
		v1 = c
		v2 = b
	st.set_normal(normal)
	st.add_vertex(a)
	st.set_normal(normal)
	st.add_vertex(v1)
	st.set_normal(normal)
	st.add_vertex(v2)


## Adds a flat-shaded outward-facing quad (2 triangles) with guaranteed Godot CW winding.
func _add_quad(
	st: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	d: Vector3,
	outward_hint: Vector3
) -> void:
	var raw_n := (b - a).cross(c - a)
	if raw_n.length_squared() < 1e-8:
		raw_n = (c - a).cross(d - a)
	if raw_n.length_squared() < 1e-8:
		return

	var normal := raw_n.normalized()
	if normal.dot(outward_hint) < 0.0:
		normal = -normal

	var v1 := b
	var v3 := d
	if (v1 - a).cross(c - a).dot(normal) > 0.0:
		v1 = d
		v3 = b

	st.set_normal(normal)
	st.add_vertex(a)
	st.set_normal(normal)
	st.add_vertex(v1)
	st.set_normal(normal)
	st.add_vertex(c)

	st.set_normal(normal)
	st.add_vertex(a)
	st.set_normal(normal)
	st.add_vertex(c)
	st.set_normal(normal)
	st.add_vertex(v3)


## Adds a smooth-shaded outward-facing quad using explicit per-vertex normals.
func _add_smooth_quad(
	st: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	d: Vector3,
	na: Vector3,
	nb: Vector3,
	nc: Vector3,
	nd: Vector3,
	outward_hint: Vector3
) -> void:
	var raw_n := (b - a).cross(c - a)
	if raw_n.length_squared() < 1e-8:
		raw_n = (c - a).cross(d - a)
	if raw_n.length_squared() < 1e-8:
		return

	var face_n := raw_n.normalized()
	if face_n.dot(outward_hint) < 0.0:
		face_n = -face_n

	var v1 := b
	var n1 := nb
	var v3 := d
	var n3 := nd
	if (v1 - a).cross(c - a).dot(face_n) > 0.0:
		v1 = d
		n1 = nd
		v3 = b
		n3 = nb

	st.set_normal(na)
	st.add_vertex(a)
	st.set_normal(n1)
	st.add_vertex(v1)
	st.set_normal(nc)
	st.add_vertex(c)

	st.set_normal(na)
	st.add_vertex(a)
	st.set_normal(nc)
	st.add_vertex(c)
	st.set_normal(n3)
	st.add_vertex(v3)
