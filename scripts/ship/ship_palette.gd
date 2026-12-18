@tool
class_name ShipPalette
extends RefCounted

## Material set shared by every ship part. Armor uses a procedural plating shader
## (panel seams, brushed metal, neon fresnel rim), the canopy uses smoked neon
## glass, and exhaust plumes use an additive plasma shader.

const HULL_SHADER := preload("res://shaders/hull.gdshader")
const CANOPY_SHADER := preload("res://shaders/canopy.gdshader")
const PLUME_SHADER := preload("res://shaders/plume.gdshader")

var primary_mat: ShaderMaterial
var secondary_mat: ShaderMaterial
var dark_frame_mat: ShaderMaterial
var accent_mat: ShaderMaterial
var canopy_mat: ShaderMaterial

var engine_glow_mat: StandardMaterial3D
var engine_core_mat: StandardMaterial3D
var weapon_glow_mat: StandardMaterial3D

var plume_outer_mat: ShaderMaterial
var plume_inner_mat: ShaderMaterial


func _init(
	primary_color: Color = Color(0.31, 0.35, 0.49),
	secondary_color: Color = Color(0.085, 0.095, 0.155),
	accent_color: Color = Color(0.95, 0.20, 0.52),
	glow_color: Color = Color(0.16, 0.82, 1.0)
) -> void:
	# Primary painted composite armor: mid-tone plates, visible panel seams, cyan rim.
	primary_mat = _make_hull_material({
		"base_color": primary_color,
		"seam_color": primary_color.darkened(0.80),
		"detail_color": primary_color.lightened(0.42).lerp(Color(0.62, 0.70, 0.86), 0.55),
		"rim_color": glow_color.lerp(Color(1.0, 0.30, 0.72), 0.38),
		"panel_scale": 1.15,
		"seam_width": 0.055,
		"seam_depth": 0.90,
		"metallic_v": 0.66,
		"roughness_v": 0.34,
		"rim_strength": 0.46,
		"rim_power": 3.2,
		"clearcoat_v": 0.40,
		"detail_strength": 1.0,
	})

	# Secondary gunmetal armor: darker, denser panel grid, slightly rougher.
	secondary_mat = _make_hull_material({
		"base_color": secondary_color,
		"seam_color": secondary_color.darkened(0.78),
		"detail_color": secondary_color.lightened(0.55).lerp(Color(0.50, 0.60, 0.82), 0.5),
		"rim_color": glow_color,
		"panel_scale": 1.55,
		"seam_width": 0.06,
		"seam_depth": 0.85,
		"metallic_v": 0.80,
		"roughness_v": 0.40,
		"rim_strength": 0.52,
		"rim_power": 3.0,
		"clearcoat_v": 0.22,
		"detail_strength": 0.9,
	})

	# Dark mechanical frame / intakes / weapon housings: near-black, busy vents.
	dark_frame_mat = _make_hull_material({
		"base_color": Color(0.050, 0.056, 0.085),
		"seam_color": Color(0.010, 0.012, 0.022),
		"detail_color": Color(0.22, 0.25, 0.36),
		"rim_color": glow_color.lerp(Color(1.0, 0.25, 0.65), 0.25),
		"panel_scale": 2.1,
		"seam_width": 0.07,
		"seam_depth": 0.92,
		"metallic_v": 0.82,
		"roughness_v": 0.48,
		"rim_strength": 0.34,
		"rim_power": 3.6,
		"clearcoat_v": 0.10,
		"detail_strength": 1.0,
	})

	# Glossy anodized accent trim: saturated gloss with a stronger neon rim.
	accent_mat = _make_hull_material({
		"base_color": accent_color,
		"seam_color": accent_color.darkened(0.72),
		"detail_color": accent_color.lightened(0.35).lerp(Color(1.0, 0.82, 0.90), 0.5),
		"rim_color": glow_color.lerp(Color(1.0, 0.80, 0.92), 0.35),
		"panel_scale": 1.7,
		"seam_width": 0.045,
		"seam_depth": 0.72,
		"metallic_v": 0.42,
		"roughness_v": 0.22,
		"rim_strength": 0.62,
		"rim_power": 2.8,
		"clearcoat_v": 0.80,
		"detail_strength": 0.55,
	})

	# Smoked neon canopy glass.
	canopy_mat = ShaderMaterial.new()
	canopy_mat.shader = CANOPY_SHADER
	canopy_mat.set_shader_parameter("glass_color", glow_color.darkened(0.86).lerp(Color(0.008, 0.016, 0.04), 0.6))
	canopy_mat.set_shader_parameter("glow_color", glow_color)
	canopy_mat.set_shader_parameter("glow_strength", 0.62)
	canopy_mat.set_shader_parameter("sheen_power", 3.1)
	canopy_mat.set_shader_parameter("inner_glow", 0.05)

	# HDR emissive accents (picked up by the environment glow pass).
	engine_glow_mat = _make_emissive(glow_color.lightened(0.25), glow_color, 3.8)
	engine_core_mat = _make_emissive(glow_color.lerp(Color.WHITE, 0.75), glow_color.lerp(Color.WHITE, 0.65), 6.5)
	weapon_glow_mat = _make_emissive(glow_color.lightened(0.25), glow_color, 0.8)

	# Plasma exhaust plumes: soft colored outer sheath + white-hot inner core.
	plume_outer_mat = ShaderMaterial.new()
	plume_outer_mat.shader = PLUME_SHADER
	plume_outer_mat.set_shader_parameter("core_color", glow_color.lerp(Color.WHITE, 0.34))
	plume_outer_mat.set_shader_parameter("edge_color", glow_color)
	plume_outer_mat.set_shader_parameter("intensity", 1.35)
	plume_outer_mat.set_shader_parameter("diamond_count", 3.2)
	plume_outer_mat.set_shader_parameter("diamond_strength", 0.60)
	plume_outer_mat.set_shader_parameter("flicker_speed", 34.0)
	plume_outer_mat.set_shader_parameter("seed", 0.0)

	plume_inner_mat = ShaderMaterial.new()
	plume_inner_mat.shader = PLUME_SHADER
	plume_inner_mat.set_shader_parameter("core_color", glow_color.lerp(Color.WHITE, 0.86))
	plume_inner_mat.set_shader_parameter("edge_color", glow_color.lerp(Color.WHITE, 0.36))
	plume_inner_mat.set_shader_parameter("intensity", 1.55)
	plume_inner_mat.set_shader_parameter("diamond_count", 2.4)
	plume_inner_mat.set_shader_parameter("diamond_strength", 0.30)
	plume_inner_mat.set_shader_parameter("flicker_speed", 44.0)
	plume_inner_mat.set_shader_parameter("seed", 0.37)


func _make_hull_material(params: Dictionary) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = HULL_SHADER
	for key in params:
		mat.set_shader_parameter(key, params[key])
	return mat


func _make_emissive(albedo: Color, glow: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.metallic = 0.0
	mat.roughness = 0.2
	mat.emission_enabled = true
	mat.emission = glow
	mat.emission_energy_multiplier = energy
	return mat
