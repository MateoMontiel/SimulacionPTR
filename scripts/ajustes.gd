class_name Ajustes
extends RefCounted
## Configuración global de la simulación (equivale a settings.py de la versión Python).
##
## Los valores iniciales salen de res://config.json. Si el archivo no existe, o una clave
## falta o tiene un tipo inválido, se usa el valor por defecto de DEFAULTS.

const RUTA_CONFIG := "res://config.json"

const DEFAULTS := {
	"pantalla": {"ancho": 1400, "alto": 800, "fps": 60},
	"simulacion": {
		"clima": "seco",
		"tipo_avenida": "estrecha",
		"vehiculos_objetivo": 10,
		"velocidad_multiplicador": 1.0,
		"duracion_semaforo_s": 6.0,
		"escala_px_por_metro": 15.0,
	},
	"interseccion": {
		"carriles_h": 0,     # carriles por sentido; 0 = según simulacion.tipo_avenida (2 estrecha, 3 ancha)
		"carriles_v": 0,
		"brazos": {"O": true, "E": true, "N": true, "S": true},
		"flujo": {"O": 100, "E": 100, "N": 100, "S": 100},    # % del caudal que entra por cada brazo
		"verde_h_s": 0.0,    # 0 = según simulacion.duracion_semaforo_s
		"verde_v_s": 0.0,
	},
	"idm": {
		"s0": 35.0,
		"T_frames": 20.0,
		"frenada_max_seco": 1.6,
		"frenada_max_lluvia": 1.0,
		"factor_velocidad_lluvia": 0.75,
		"factor_T_lluvia": 1.25,
	},
	"giros": {
		"activado": true,
		"prob_derecha": 0.15,
		"prob_izquierda": 0.07,
		"velocidad_giro": 2.4,
		"gap_critico_frames": 60,
	},
	"peatones": {
		"activado": true,
		"por_minuto": 14,
		"max_simultaneos": 14,
		"velocidad_px_frame": 1.1,
	},
	"ambulancias": {
		"activado": true,
		"intervalo_s": 25,
		"radio_sirena_px": 320,
		"velocidad_cruce_rojo": 3.0,
	},
	"choques": {
		"activado": true,
		"prob_distraccion_por_s": 0.0015,
		"factor_lluvia": 2.0,
		"prob_pasar_rojo": 0.004,
		"duracion_s": 8,
	},
	"reportes": {
		"auto_exportar": true,
		"carpeta": "reportes",
		"formato": "ambos",
		"intervalo_muestreo_s": 1.0,
		"duracion_minima_s": 10,
	},
	"tipos_vehiculo": {
		"auto": {
			"color": [20, 130, 240], "ancho": 52, "alto": 28,
			"velocidad": [3.5, 5.0], "acel": 0.16, "decel": 0.24,
		},
		"camion": {
			"color": [220, 110, 15], "ancho": 92, "alto": 36,
			"velocidad": [2.2, 3.2], "acel": 0.08, "decel": 0.18,
		},
		"colectivo": {
			"color": [210, 190, 10], "ancho": 110, "alto": 38,
			"velocidad": [2.5, 3.2], "acel": 0.09, "decel": 0.20,
		},
		"ambulancia": {
			"color": [245, 245, 245], "ancho": 64, "alto": 30,
			"velocidad": [5.2, 5.6], "acel": 0.22, "decel": 0.30,
			"aparece_solo": false, "prioridad": true,
		},
	},
}

static var cfg: Dictionary = {}

# --- Pantalla ---
static var ANCHO: int = 1400
static var ALTO: int = 800
static var FPS: int = 60

# --- Parámetros dinámicos (los cambia el HUD) ---
static var clima: String = "seco"             # "seco" o "lluvia"
static var tipo_avenida: String = "estrecha"  # "estrecha" o "ancha"
static var pausado: bool = false
static var noche: bool = false
static var ambiente: Color = Color.WHITE      # color de ambiente actual (lo fija la escena principal)
static var target_vehiculos: int = 10
static var velocidad_multiplicador: float = 1.0
static var duracion_semaforo_segundos: float = 6.0

# --- Intersección (la arma el editor del menú) ---
static var carriles_h: int = 2          # carriles por sentido de la calle horizontal (este-oeste)
static var carriles_v: int = 2          # carriles por sentido de la calle vertical (norte-sur)
static var brazos: Dictionary = {"O": true, "E": true, "N": true, "S": true}
static var flujo: Dictionary = {"O": 100, "E": 100, "N": 100, "S": 100}
static var verde_h_s: float = 6.0       # duración del verde de la calle horizontal
static var verde_v_s: float = 6.0       # duración del verde de la calle vertical

# --- Interruptores de las mejoras ---
static var giros_activados: bool = true
static var peatones_activados: bool = true
static var ambulancias_activadas: bool = true
static var choques_activados: bool = true

# --- Escala física ---
static var PX_POR_METRO: float = 15.0

# --- Tipos de vehículo ya procesados: nombre -> Dictionary ---
static var TIPOS: Dictionary = {}

# --- Valores que se leen muchas veces por cuadro (se copian de cfg una sola vez) ---
static var idm_s0: float = 35.0
static var idm_T: float = 20.0
static var idm_frenada_seco: float = 1.6
static var idm_frenada_lluvia: float = 1.0
static var idm_f_vel_lluvia: float = 0.75
static var idm_f_T_lluvia: float = 1.25
static var g_vel_giro: float = 2.4
static var g_gap: float = 60.0
static var g_prob_der: float = 0.15
static var g_prob_izq: float = 0.07
static var amb_radio: float = 320.0
static var amb_v_rojo: float = 3.0
static var amb_intervalo: float = 25.0
static var c_prob_distr: float = 0.0015
static var c_factor_lluvia: float = 2.0
static var c_prob_rojo: float = 0.004
static var c_duracion: float = 8.0
static var p_por_min: float = 14.0
static var p_max: int = 14
static var p_vel: float = 1.1


static func _es_numero(valor: Variant) -> bool:
	return typeof(valor) == TYPE_INT or typeof(valor) == TYPE_FLOAT


static func _fusionar(base: Dictionary, extra: Dictionary, ruta: String = "") -> void:
	## Copia en `base` los valores de `extra` que existan y tengan el tipo correcto.
	for clave in extra:
		var lugar := ruta + str(clave)
		var valor: Variant = extra[clave]
		if not base.has(clave):
			# Los tipos de vehículo pueden ampliarse con nuevas entradas.
			if ruta == "tipos_vehiculo." and typeof(valor) == TYPE_DICTIONARY:
				base[clave] = valor
			else:
				print("[config] Clave desconocida ignorada: ", lugar)
			continue
		var actual: Variant = base[clave]
		var t := typeof(actual)
		if t == TYPE_DICTIONARY:
			if typeof(valor) == TYPE_DICTIONARY:
				_fusionar(actual, valor, lugar + ".")
			else:
				print("[config] '", lugar, "' debería ser un objeto; se ignora.")
		elif t == TYPE_BOOL:
			if typeof(valor) == TYPE_BOOL:
				base[clave] = valor
			else:
				print("[config] '", lugar, "' debería ser true/false; se ignora.")
		elif t == TYPE_INT or t == TYPE_FLOAT:
			if _es_numero(valor):
				base[clave] = valor
			else:
				print("[config] '", lugar, "' debería ser numérico; se ignora.")
		elif t == TYPE_STRING:
			if typeof(valor) == TYPE_STRING:
				base[clave] = valor
			else:
				print("[config] '", lugar, "' debería ser texto; se ignora.")
		elif t == TYPE_ARRAY:
			var ok: bool = typeof(valor) == TYPE_ARRAY and valor.size() == actual.size()
			if ok:
				for e in valor:
					if not _es_numero(e):
						ok = false
			if ok:
				base[clave] = valor
			else:
				print("[config] '", lugar, "' debería ser una lista de ", actual.size(), " números; se ignora.")


static func leer_config(ruta: String = RUTA_CONFIG) -> Dictionary:
	## Devuelve la configuración fusionada (sin tocar las variables globales).
	var c: Dictionary = DEFAULTS.duplicate(true)
	if FileAccess.file_exists(ruta):
		var f := FileAccess.open(ruta, FileAccess.READ)
		var datos: Variant = JSON.parse_string(f.get_as_text())
		if typeof(datos) == TYPE_DICTIONARY:
			_fusionar(c, datos)
		else:
			print("[config] El archivo no es un objeto JSON válido; se usan valores por defecto.")
	else:
		print("[config] No existe ", ruta, "; se usan valores por defecto.")
	# Opciones con valores fijos
	if not (c["simulacion"]["clima"] in ["seco", "lluvia"]):
		c["simulacion"]["clima"] = "seco"
	if not (c["simulacion"]["tipo_avenida"] in ["estrecha", "ancha"]):
		c["simulacion"]["tipo_avenida"] = "estrecha"
	if not (c["reportes"]["formato"] in ["csv", "json", "ambos"]):
		c["reportes"]["formato"] = "ambos"
	return c


static func cargar(ruta: String = "") -> void:
	## Lee config.json y deja todas las variables globales con sus valores iniciales.
	if ruta == "":
		ruta = ruta_lectura()
	cfg = leer_config(ruta)
	ANCHO = int(cfg["pantalla"]["ancho"])
	ALTO = int(cfg["pantalla"]["alto"])
	FPS = int(cfg["pantalla"]["fps"])
	clima = cfg["simulacion"]["clima"]
	tipo_avenida = cfg["simulacion"]["tipo_avenida"]
	pausado = false
	noche = false
	ambiente = Color.WHITE
	target_vehiculos = int(cfg["simulacion"]["vehiculos_objetivo"])
	velocidad_multiplicador = float(cfg["simulacion"]["velocidad_multiplicador"])
	duracion_semaforo_segundos = float(cfg["simulacion"]["duracion_semaforo_s"])
	_cargar_interseccion()
	giros_activados = cfg["giros"]["activado"]
	peatones_activados = cfg["peatones"]["activado"]
	ambulancias_activadas = cfg["ambulancias"]["activado"]
	choques_activados = cfg["choques"]["activado"]
	PX_POR_METRO = float(cfg["simulacion"]["escala_px_por_metro"])

	var idm: Dictionary = cfg["idm"]
	idm_s0 = float(idm["s0"])
	idm_T = float(idm["T_frames"])
	idm_frenada_seco = float(idm["frenada_max_seco"])
	idm_frenada_lluvia = float(idm["frenada_max_lluvia"])
	idm_f_vel_lluvia = float(idm["factor_velocidad_lluvia"])
	idm_f_T_lluvia = float(idm["factor_T_lluvia"])
	g_vel_giro = float(cfg["giros"]["velocidad_giro"])
	g_gap = float(cfg["giros"]["gap_critico_frames"])
	g_prob_der = float(cfg["giros"]["prob_derecha"])
	g_prob_izq = float(cfg["giros"]["prob_izquierda"])
	amb_radio = float(cfg["ambulancias"]["radio_sirena_px"])
	amb_v_rojo = float(cfg["ambulancias"]["velocidad_cruce_rojo"])
	amb_intervalo = float(cfg["ambulancias"]["intervalo_s"])
	c_prob_distr = float(cfg["choques"]["prob_distraccion_por_s"])
	c_factor_lluvia = float(cfg["choques"]["factor_lluvia"])
	c_prob_rojo = float(cfg["choques"]["prob_pasar_rojo"])
	c_duracion = float(cfg["choques"]["duracion_s"])
	p_por_min = float(cfg["peatones"]["por_minuto"])
	p_max = int(cfg["peatones"]["max_simultaneos"])
	p_vel = float(cfg["peatones"]["velocidad_px_frame"])

	TIPOS = {}
	for nombre in cfg["tipos_vehiculo"]:
		var d: Dictionary = cfg["tipos_vehiculo"][nombre]
		var col: Array = d["color"]
		var vel: Array = d["velocidad"]
		TIPOS[nombre] = {
			"color": Color8(int(col[0]), int(col[1]), int(col[2])),
			"ancho": float(d["ancho"]),
			"alto": float(d["alto"]),
			"vmin": float(vel[0]),
			"vmax": float(vel[1]),
			"acel": float(d["acel"]),
			"decel": float(d["decel"]),
			"aparece_solo": bool(d.get("aparece_solo", true)),
			"prioridad": bool(d.get("prioridad", false)),
		}


static func px_frame_a_kmh(velocidad: float) -> float:
	## Convierte una velocidad en px/cuadro a km/h usando la escala de la simulación.
	return velocidad * FPS * 3.6 / PX_POR_METRO


# ======================================================
# Intersección: lectura, validación, presets y guardado
# ======================================================
const NOMBRES_BRAZOS: Array[String] = ["O", "E", "N", "S"]


static func _cargar_interseccion() -> void:
	var inter: Dictionary = cfg["interseccion"]
	var base := 3 if cfg["simulacion"]["tipo_avenida"] == "ancha" else 2
	var ch := int(inter["carriles_h"])
	var cv := int(inter["carriles_v"])
	carriles_h = clampi(ch if ch > 0 else base, 1, 4)
	carriles_v = clampi(cv if cv > 0 else base, 1, 4)
	brazos = {}
	flujo = {}
	for b in NOMBRES_BRAZOS:
		brazos[b] = bool(inter["brazos"][b])
		flujo[b] = clampi(int(inter["flujo"][b]), 0, 200)
	var vh := float(inter["verde_h_s"])
	var vv := float(inter["verde_v_s"])
	verde_h_s = clampf(vh if vh > 0.0 else duracion_semaforo_segundos, 2.0, 30.0)
	verde_v_s = clampf(vv if vv > 0.0 else duracion_semaforo_segundos, 2.0, 30.0)
	duracion_semaforo_segundos = verde_h_s
	normalizar_interseccion()


static func normalizar_interseccion() -> void:
	## Deja la intersección en un estado válido: al menos 3 brazos y algún caudal de entrada.
	var cantidad := 0
	for b in NOMBRES_BRAZOS:
		if brazos[b]:
			cantidad += 1
	if cantidad < 3:
		for b in NOMBRES_BRAZOS:
			brazos[b] = true
	var total := 0
	for b in NOMBRES_BRAZOS:
		if brazos[b]:
			total += int(flujo[b])
	if total <= 0:
		for b in NOMBRES_BRAZOS:
			flujo[b] = 100
	actualizar_tipo()


static func actualizar_tipo() -> void:
	## `tipo_avenida` es una etiqueta: "estrecha", "ancha" o "personalizada".
	var todos: bool = brazos["O"] and brazos["E"] and brazos["N"] and brazos["S"]
	if todos and carriles_h == carriles_v and (carriles_h == 2 or carriles_h == 3):
		tipo_avenida = "ancha" if carriles_h == 3 else "estrecha"
	else:
		tipo_avenida = "personalizada"


static func aplicar_preset(nombre: String) -> void:
	var n := 3 if nombre == "ancha" else 2
	carriles_h = n
	carriles_v = n
	for b in NOMBRES_BRAZOS:
		brazos[b] = true
	actualizar_tipo()


static func restablecer_interseccion() -> void:
	carriles_h = 2
	carriles_v = 2
	for b in NOMBRES_BRAZOS:
		brazos[b] = true
		flujo[b] = 100
	verde_h_s = 6.0
	verde_v_s = 6.0
	duracion_semaforo_segundos = 6.0
	actualizar_tipo()


static func firma_interseccion() -> String:
	## Identifica la GEOMETRÍA (si cambia hay que reconstruir el mundo 3D); no incluye caudales ni tiempos.
	var partes: Array[String] = [str(carriles_h), str(carriles_v)]
	for b in NOMBRES_BRAZOS:
		partes.append("1" if brazos[b] else "0")
	return "|".join(partes)


static func descripcion_interseccion() -> String:
	var faltan: Array[String] = []
	for b in ["N", "S", "E", "O"]:
		if not brazos[b]:
			faltan.append(b)
	var forma := "cruz" if faltan.is_empty() else "T sin " + ", ".join(faltan)
	return "%dx%d %s" % [carriles_h, carriles_v, forma]


static func datos_interseccion() -> Dictionary:
	return {
		"carriles_h": carriles_h,
		"carriles_v": carriles_v,
		"brazos": brazos.duplicate(),
		"flujo": flujo.duplicate(),
		"verde_h_s": verde_h_s,
		"verde_v_s": verde_v_s,
	}


static func ruta_lectura() -> String:
	## Ejecutado desde el editor se usa res://config.json; exportado, el de la carpeta de usuario si existe.
	if not OS.has_feature("editor") and FileAccess.file_exists("user://config.json"):
		return "user://config.json"
	return RUTA_CONFIG


static func ruta_guardado() -> String:
	if OS.has_feature("editor"):
		return ProjectSettings.globalize_path(RUTA_CONFIG)
	return OS.get_user_data_dir().path_join("config.json")


static func guardar_interseccion() -> String:
	## Guarda la intersección actual en config.json (conservando el resto del archivo).
	## Devuelve la ruta escrita, o "" si falló.
	var datos: Dictionary = {}
	var ruta_actual := ruta_lectura()
	if FileAccess.file_exists(ruta_actual):
		var f := FileAccess.open(ruta_actual, FileAccess.READ)
		var leido: Variant = JSON.parse_string(f.get_as_text())
		f.close()
		if typeof(leido) == TYPE_DICTIONARY:
			datos = leido
	datos["interseccion"] = datos_interseccion()
	var ruta := ruta_guardado()
	var w := FileAccess.open(ruta, FileAccess.WRITE)
	if w == null:
		return ""
	w.store_string(JSON.stringify(datos, "  "))
	w.close()
	return ruta
