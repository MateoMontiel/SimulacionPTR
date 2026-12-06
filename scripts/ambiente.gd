class_name Ambiente
extends Node3D
## Cielo, sol (o luna), niebla y lluvia. Los cuatro ambientes (día seco, día con lluvia, noche seca y
## noche con lluvia) se mezclan de forma suave al cambiar.

var entorno: Environment
var sol: DirectionalLight3D
var cielo: ProceduralSkyMaterial
var lluvia: CPUParticles3D
var seguir: Node3D = null            # la cámara: la lluvia cae alrededor de lo que se mira

var _actual: Dictionary = {}
var _objetivo: Dictionary = {}

const AMBIENTES := {
	"dia": {
		"sol_e": 1.0, "sol_c": Color(1.0, 0.95, 0.85), "sol_rot": Vector3(-50.0, -38.0, 0.0),
		"top": Color(0.25, 0.47, 0.80), "hor": Color(0.68, 0.80, 0.92),
		"suelo_h": Color(0.56, 0.60, 0.58), "suelo_b": Color(0.30, 0.33, 0.30),
		"amb_e": 0.6, "niebla": 0.0006, "niebla_c": Color(0.72, 0.80, 0.90), "glow": 0.05, "exp": 0.9,
	},
	"dia_lluvia": {
		"sol_e": 0.40, "sol_c": Color(0.80, 0.85, 0.95), "sol_rot": Vector3(-60.0, -38.0, 0.0),
		"top": Color(0.30, 0.34, 0.40), "hor": Color(0.50, 0.54, 0.58),
		"suelo_h": Color(0.40, 0.43, 0.46), "suelo_b": Color(0.22, 0.24, 0.26),
		"amb_e": 0.85, "niebla": 0.0055, "niebla_c": Color(0.50, 0.54, 0.58), "glow": 0.12, "exp": 1.0,
	},
	"noche": {
		"sol_e": 0.20, "sol_c": Color(0.55, 0.66, 1.0), "sol_rot": Vector3(-42.0, 140.0, 0.0),
		"top": Color(0.012, 0.018, 0.05), "hor": Color(0.04, 0.055, 0.115),
		"suelo_h": Color(0.04, 0.05, 0.08), "suelo_b": Color(0.02, 0.025, 0.04),
		"amb_e": 0.30, "niebla": 0.0011, "niebla_c": Color(0.03, 0.04, 0.08), "glow": 0.22, "exp": 1.0,
	},
	"noche_lluvia": {
		"sol_e": 0.14, "sol_c": Color(0.50, 0.60, 0.95), "sol_rot": Vector3(-42.0, 140.0, 0.0),
		"top": Color(0.02, 0.025, 0.04), "hor": Color(0.05, 0.06, 0.09),
		"suelo_h": Color(0.05, 0.06, 0.09), "suelo_b": Color(0.025, 0.03, 0.045),
		"amb_e": 0.40, "niebla": 0.0065, "niebla_c": Color(0.05, 0.06, 0.09), "glow": 0.28, "exp": 1.15,
	},
}


func _init() -> void:
	cielo = ProceduralSkyMaterial.new()
	cielo.sky_curve = 0.18
	cielo.ground_curve = 0.03
	cielo.sun_angle_max = 8.0
	var sky := Sky.new()
	sky.sky_material = cielo
	entorno = Environment.new()
	entorno.background_mode = Environment.BG_SKY
	entorno.sky = sky
	entorno.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	entorno.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	entorno.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	entorno.glow_enabled = true
	entorno.glow_bloom = 0.02
	entorno.glow_hdr_threshold = 1.3
	entorno.fog_enabled = true
	entorno.fog_aerial_perspective = 0.15
	var we := WorldEnvironment.new()
	we.environment = entorno
	add_child(we)

	sol = DirectionalLight3D.new()
	sol.shadow_enabled = true
	sol.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sol.directional_shadow_max_distance = 150.0
	sol.shadow_bias = 0.06
	sol.shadow_normal_bias = 1.2
	add_child(sol)

	lluvia = CPUParticles3D.new()
	lluvia.top_level = true
	lluvia.amount = 2600
	lluvia.lifetime = 0.85
	lluvia.preprocess = 0.85
	lluvia.local_coords = false
	lluvia.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	lluvia.emission_box_extents = Vector3(46.0, 0.5, 34.0)
	lluvia.direction = Vector3(0.12, -1.0, 0.0)
	lluvia.spread = 1.5
	lluvia.gravity = Vector3.ZERO
	lluvia.initial_velocity_min = 26.0
	lluvia.initial_velocity_max = 33.0
	var gota := BoxMesh.new()
	gota.size = Vector3(0.012, 0.6, 0.012)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.80, 0.86, 1.0, 0.38)
	gota.material = mat
	lluvia.mesh = gota
	lluvia.emitting = false
	lluvia.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lluvia)


func _clave() -> String:
	if Ajustes.noche:
		return "noche_lluvia" if Ajustes.clima == "lluvia" else "noche"
	return "dia_lluvia" if Ajustes.clima == "lluvia" else "dia"


func aplicar(inmediato: bool = false) -> void:
	_objetivo = AMBIENTES[_clave()]
	lluvia.emitting = Ajustes.clima == "lluvia"
	if inmediato or _actual.is_empty():
		_actual = _objetivo.duplicate()
		_volcar()


func _process(delta: float) -> void:
	if _actual.is_empty():
		return
	# Sólo se vuelve a escribir el cielo mientras hay una transición en curso: cambiar el material
	# del cielo en cada cuadro hace que el motor lo regenere y cuesta muchísimo.
	if _en_transicion():
		var k := clampf(delta * 2.2, 0.0, 1.0)
		for clave in _objetivo:
			var a: Variant = _actual[clave]
			var o: Variant = _objetivo[clave]
			_actual[clave] = lerpf(a, o, k) if typeof(a) == TYPE_FLOAT else (a.lerp(o, k))
		if not _en_transicion():
			_actual = _objetivo.duplicate()
		_volcar()
	if seguir != null:
		lluvia.global_position = Vector3(seguir.global_position.x, 24.0, seguir.global_position.z)


func _en_transicion() -> bool:
	for clave in _objetivo:
		var a: Variant = _actual[clave]
		var o: Variant = _objetivo[clave]
		if typeof(a) == TYPE_FLOAT:
			if absf(a - o) > 0.0005:
				return true
		elif typeof(a) == TYPE_COLOR:
			if absf(a.r - o.r) + absf(a.g - o.g) + absf(a.b - o.b) > 0.004:
				return true
		elif (a - o).length() > 0.05:
			return true
	return false


func _volcar() -> void:
	var a := _actual
	sol.light_energy = a["sol_e"]
	sol.light_color = a["sol_c"]
	sol.rotation_degrees = a["sol_rot"]
	cielo.sky_top_color = a["top"]
	cielo.sky_horizon_color = a["hor"]
	cielo.ground_horizon_color = a["suelo_h"]
	cielo.ground_bottom_color = a["suelo_b"]
	entorno.ambient_light_energy = a["amb_e"]
	entorno.fog_density = a["niebla"]
	entorno.fog_light_color = a["niebla_c"]
	entorno.glow_intensity = a["glow"]
	entorno.tonemap_exposure = a["exp"]
