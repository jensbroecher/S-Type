@tool
class_name ShipWeaponPart
extends ShipPart

enum Variant { NOSE_CANNON, TWIN_LASERS, TRI_BLASTER }

var muzzles: Array[Marker3D] = []
var charge_orbs: Array[MeshInstance3D] = []


func build(palette: ShipPalette, config: Dictionary = {}) -> void:
	clear_children()
	muzzles.clear()
	charge_orbs.clear()

	var variant: int = config.get("variant", Variant.NOSE_CANNON)
	var nose_mount: Vector3 = config.get("nose_mount", Vector3(2.95, -0.58, 0.0))
	var wing_mounts: Array = config.get("wing_mounts", [
		Vector3(-0.5, -0.25, -2.5),
		Vector3(-0.5, -0.25, 2.5),
	])

	match variant:
		Variant.TWIN_LASERS:
			_build_wing_lasers(palette, wing_mounts)
		Variant.TRI_BLASTER:
			_build_nose_cannon(palette, nose_mount, 0.88)
			_build_wing_lasers(palette, wing_mounts)
		_:
			_build_nose_cannon(palette, nose_mount, 1.0)


func set_charge_ratio(ratio: float) -> void:
	var r: float = clampf(ratio, 0.0, 1.0)
	for orb in charge_orbs:
		if not is_instance_valid(orb):
			continue
		orb.visible = r > 0.02
		var s: float = lerpf(0.25, 1.45, r)
		orb.scale = Vector3(s, s, s)


func _build_nose_cannon(p: ShipPalette, mount: Vector3, size_mult: float) -> void:
	# Sculpted under-nose wave-cannon receiver
	add_lofted_body("CannonHousing", [
		{"x": -0.82 * size_mult, "y": 0.0, "h": 0.36 * size_mult, "w": 0.44 * size_mult, "top_bevel": 0.6, "bot_bevel": 0.45, "chine_h": 0.36},
		{"x":  0.18 * size_mult, "y": 0.0, "h": 0.44 * size_mult, "w": 0.52 * size_mult, "top_bevel": 0.58, "bot_bevel": 0.45, "chine_h": 0.36},
		{"x":  0.78 * size_mult, "y": 0.0, "h": 0.32 * size_mult, "w": 0.38 * size_mult, "top_bevel": 0.58, "bot_bevel": 0.48, "chine_h": 0.36},
	], mount, p.dark_frame_mat, Vector3.ZERO, true)

	# Sleek accent cowling
	add_lofted_body("CannonCowl", [
		{"x": -0.45 * size_mult, "y": 0.14 * size_mult, "h": 0.14 * size_mult, "w": 0.46 * size_mult, "top_bevel": 0.55, "bot_bevel": 0.85, "chine_h": 0.4},
		{"x":  0.55 * size_mult, "y": 0.12 * size_mult, "h": 0.12 * size_mult, "w": 0.34 * size_mult, "top_bevel": 0.55, "bot_bevel": 0.85, "chine_h": 0.4},
	], mount, p.accent_mat, Vector3.ZERO, true)

	# Lathe-turned stepped wave-cannon barrel pointing +X
	add_lathe_body("CannonBarrel", [
		Vector2(0.55 * size_mult, 0.20 * size_mult),
		Vector2(0.95 * size_mult, 0.17 * size_mult),
		Vector2(1.42 * size_mult, 0.14 * size_mult),
		Vector2(1.68 * size_mult, 0.18 * size_mult),
		Vector2(1.98 * size_mult, 0.13 * size_mult),
	], mount, p.secondary_mat, 18)

	# Glowing energy coil ring near muzzle
	add_lathe_body("EmitterCoil", [
		Vector2(1.64 * size_mult, 0.21 * size_mult),
		Vector2(1.86 * size_mult, 0.21 * size_mult),
	], mount, p.weapon_glow_mat, 18)

	var muzzle_pos := mount + Vector3(2.12 * size_mult, 0.0, 0.0)
	_add_muzzle("NoseMuzzle", muzzle_pos, p, 0.28 * size_mult)


func _build_wing_lasers(p: ShipPalette, wing_mounts: Array) -> void:
	for i in range(wing_mounts.size()):
		var mount: Vector3 = wing_mounts[i]
		var tag := str(i)
		# Streamlined laser pod
		add_lofted_body("LaserPod_" + tag, [
			{"x": -0.62, "y": 0.0, "h": 0.22, "w": 0.24, "top_bevel": 0.5, "bot_bevel": 0.5, "chine_h": 0.35},
			{"x":  0.12, "y": 0.0, "h": 0.28, "w": 0.30, "top_bevel": 0.5, "bot_bevel": 0.5, "chine_h": 0.35},
			{"x":  0.55, "y": 0.0, "h": 0.20, "w": 0.22, "top_bevel": 0.5, "bot_bevel": 0.5, "chine_h": 0.35},
		], mount, p.dark_frame_mat, Vector3.ZERO, true)

		# Lathe-turned tapered pulse barrel
		add_lathe_body("LaserBarrel_" + tag, [
			Vector2(0.45, 0.11),
			Vector2(1.15, 0.085),
			Vector2(1.48, 0.105),
			Vector2(1.75, 0.075),
		], mount, p.secondary_mat, 14)

		add_lathe_body("LaserCoil_" + tag, [
			Vector2(1.46, 0.12),
			Vector2(1.62, 0.12),
		], mount, p.weapon_glow_mat, 14)

		_add_muzzle("WingMuzzle_" + tag, mount + Vector3(1.88, 0.0, 0.0), p, 0.18)


func _add_muzzle(marker_name: String, pos: Vector3, p: ShipPalette, orb_radius: float) -> void:
	var marker := Marker3D.new()
	marker.name = marker_name
	marker.position = pos
	add_child(marker)
	muzzles.append(marker)

	var orb := add_sphere(marker_name + "_ChargeOrb", orb_radius, Vector3.ONE, pos, p.weapon_glow_mat)
	orb.visible = false
	charge_orbs.append(orb)
