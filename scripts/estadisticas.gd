class_name Estadisticas
extends RefCounted
## Estadísticas de la simulación: muestreo, resumen y exportación a CSV / JSON.

const CAMPOS_CSV: Array[String] = [
	"t_s", "vehiculos", "vel_prom_kmh", "detenidos", "congestion",
	"salidas_intervalo", "giros_izq", "giros_der", "peatones_cruzando",
	"peatones_esperando", "peatones_cruzaron", "choques", "ambulancia_activa",
	"semaforo_h", "semaforo_v", "clima", "avenida",
]

var historial: Array = []              # una muestra (Dictionary) por intervalo de muestreo
var frames: int = 0
var salidas: Array[int] = [0, 0, 0, 0]  # por dirección de salida (Entorno.DERECHA...)
var salidas_por_tipo: Dictionary = {}
var giros: Dictionary = {"izquierda": 0, "derecha": 0}
var choques: int = 0
var ambulancias: int = 0
var espera_total_frames: int = 0
var vehiculos_atendidos: int = 0        # vehículos que ya terminaron su recorrido
var _salidas_previas: int = 0
var inicio: String = ""
var prefijo: String = "simulacion_"


func _init() -> void:
	reiniciar()


func reiniciar() -> void:
	historial = []
	frames = 0
	salidas = [0, 0, 0, 0]
	salidas_por_tipo = {}
	giros = {"izquierda": 0, "derecha": 0}
	choques = 0
	ambulancias = 0
	espera_total_frames = 0
	vehiculos_atendidos = 0
	_salidas_previas = 0
	inicio = Time.get_datetime_string_from_system()


static func nivel_congestion(detenidos: int) -> String:
	## Clasifica la congestión según la cantidad de vehículos detenidos en pantalla.
	if detenidos > 6:
		return "Alta"
	if detenidos > 2:
		return "Moderada"
	return "Baja"


static func metricas_actuales(vehiculos: Array) -> Dictionary:
	## Velocidad promedio (km/h), cantidad de detenidos y congestión de los vehículos visibles.
	var visibles := 0
	var suma := 0.0
	var detenidos := 0
	for v: Vehiculo in vehiculos:
		if v.eliminar or not v.en_pantalla():
			continue
		visibles += 1
		suma += Ajustes.px_frame_a_kmh(v.velocidad)
		if v.velocidad < 0.2:
			detenidos += 1
	return {
		"visibles": visibles,
		"vel_prom_kmh": suma / visibles if visibles > 0 else 0.0,
		"detenidos": detenidos,
		"congestion": nivel_congestion(detenidos),
	}


func tiempo_s() -> float:
	return float(frames) / Ajustes.FPS


func campos() -> Array[String]:
	return CAMPOS_CSV


func total_salidas() -> int:
	return salidas[0] + salidas[1] + salidas[2] + salidas[3]


func registrar_salida(v: Vehiculo) -> void:
	## Un vehículo terminó su recorrido (salió de la pantalla).
	salidas[v.direccion] += 1
	salidas_por_tipo[v.tipo] = int(salidas_por_tipo.get(v.tipo, 0)) + 1
	espera_total_frames += v.frames_detenido
	vehiculos_atendidos += 1


func registrar_giro(tipo_giro: String) -> void:
	giros[tipo_giro] += 1


func espera_media_s() -> float:
	if vehiculos_atendidos == 0:
		return 0.0
	return float(espera_total_frames) / vehiculos_atendidos / Ajustes.FPS


func muestrear(sim: Simulacion) -> void:
	## Se llama una vez por cuadro de simulación; guarda una muestra cada `intervalo_muestreo_s`.
	frames += 1
	var intervalo := maxi(1, int(float(Ajustes.cfg["reportes"]["intervalo_muestreo_s"]) * Ajustes.FPS))
	if frames % intervalo != 0:
		return
	var m := metricas_actuales(sim.vehiculos)
	var total := total_salidas()
	var amb := 0
	for v: Vehiculo in sim.vehiculos:
		if v.prioridad:
			amb = 1
	historial.append({
		"t_s": snappedf(tiempo_s(), 0.01),
		"vehiculos": m["visibles"],
		"vel_prom_kmh": snappedf(m["vel_prom_kmh"], 0.01),
		"detenidos": m["detenidos"],
		"congestion": m["congestion"],
		"salidas_intervalo": total - _salidas_previas,
		"giros_izq": giros["izquierda"],
		"giros_der": giros["derecha"],
		"peatones_cruzando": sim.peatones.cruzando(),
		"peatones_esperando": sim.peatones.esperando(),
		"peatones_cruzaron": sim.peatones.cruzaron,
		"choques": choques,
		"ambulancia_activa": amb,
		"semaforo_h": sim.semaforo.horizontal,
		"semaforo_v": sim.semaforo.vertical,
		"clima": Ajustes.clima,
		"avenida": Ajustes.descripcion_interseccion(),
	})
	_salidas_previas = total


func serie(campo: String, ultimos: int = 60) -> Array:
	## Últimos `ultimos` valores de un campo del historial (para los gráficos).
	var desde := maxi(0, historial.size() - ultimos)
	var out: Array = []
	for i in range(desde, historial.size()):
		out.append(historial[i][campo])
	return out


func hay_datos_suficientes() -> bool:
	return tiempo_s() >= float(Ajustes.cfg["reportes"]["duracion_minima_s"]) and not historial.is_empty()


func resumen(peatones_cruzaron: int = 0) -> Dictionary:
	var vels: Array = []
	var det: Array = []
	var altas := 0
	for m in historial:
		vels.append(m["vel_prom_kmh"])
		det.append(m["detenidos"])
		if m["congestion"] == "Alta":
			altas += 1
	var n := maxi(1, historial.size())
	var por_sentido: Dictionary = {}
	for d in range(4):
		por_sentido[Entorno.NOMBRE_SENTIDO[d]] = salidas[d]
	var t := tiempo_s()
	return {
		"duracion_s": snappedf(t, 0.1),
		"vel_prom_kmh": snappedf(_suma(vels) / n, 0.01) if not vels.is_empty() else 0.0,
		"vel_min_kmh": snappedf(vels.min(), 0.01) if not vels.is_empty() else 0.0,
		"vel_max_kmh": snappedf(vels.max(), 0.01) if not vels.is_empty() else 0.0,
		"detenidos_prom": snappedf(_suma(det) / n, 0.01) if not det.is_empty() else 0.0,
		"detenidos_max": det.max() if not det.is_empty() else 0,
		"pct_tiempo_congestion_alta": snappedf(100.0 * altas / n, 0.1) if not historial.is_empty() else 0.0,
		"vehiculos_que_salieron": total_salidas(),
		"salidas_por_sentido": por_sentido,
		"salidas_por_tipo": salidas_por_tipo.duplicate(),
		"flujo_veh_por_min": snappedf(total_salidas() / (t / 60.0), 0.01) if t > 0.0 else 0.0,
		"espera_media_s": snappedf(espera_media_s(), 0.01),
		"giros": giros.duplicate(),
		"peatones_cruzaron": peatones_cruzaron,
		"choques": choques,
		"ambulancias": ambulancias,
	}


static func _suma(valores: Array) -> float:
	var s := 0.0
	for v in valores:
		s += float(v)
	return s


func _config_usada() -> Dictionary:
	return {
		"clima_final": Ajustes.clima,
		"avenida_final": Ajustes.descripcion_interseccion(),
		"vehiculos_objetivo": Ajustes.target_vehiculos,
		"velocidad_multiplicador": Ajustes.velocidad_multiplicador,
		"verde_horizontal_s": Ajustes.verde_h_s,
		"verde_vertical_s": Ajustes.verde_v_s,
		"carriles_horizontal": Ajustes.carriles_h,
		"carriles_vertical": Ajustes.carriles_v,
		"brazos": Ajustes.brazos.duplicate(),
		"caudal_por_brazo_pct": Ajustes.flujo.duplicate(),
		"giros": Ajustes.giros_activados,
		"peatones": Ajustes.peatones_activados,
		"ambulancias": Ajustes.ambulancias_activadas,
		"choques": Ajustes.choques_activados,
	}


static func carpeta_reportes() -> String:
	## Dentro del proyecto cuando se ejecuta desde el editor; en la carpeta de usuario si está exportado.
	var nombre: String = Ajustes.cfg["reportes"]["carpeta"]
	if OS.has_feature("editor"):
		return ProjectSettings.globalize_path("res://").path_join(nombre)
	return OS.get_user_data_dir().path_join(nombre)


func exportar(peatones_cruzaron: int = 0, carpeta: String = "") -> Array[String]:
	## Escribe el historial en CSV y/o JSON. Devuelve la lista de rutas generadas.
	var rutas: Array[String] = []
	if historial.is_empty():
		return rutas
	if carpeta == "":
		carpeta = carpeta_reportes()
	DirAccess.make_dir_recursive_absolute(carpeta)

	var ahora := Time.get_datetime_string_from_system().replace("-", "").replace(":", "").replace("T", "_")
	var base := carpeta.path_join(prefijo + ahora)
	var sufijo := 1
	var original := base
	while FileAccess.file_exists(base + ".csv") or FileAccess.file_exists(base + ".json"):
		sufijo += 1                       # dos exportaciones en el mismo segundo no se pisan
		base = "%s_%d" % [original, sufijo]

	var formato: String = Ajustes.cfg["reportes"]["formato"]
	if formato == "csv" or formato == "ambos":
		var ruta := base + ".csv"
		var f := FileAccess.open(ruta, FileAccess.WRITE)
		if f != null:
			f.store_buffer(PackedByteArray([0xEF, 0xBB, 0xBF]))      # BOM para que Excel lea UTF-8
			f.store_line(",".join(campos()))
			for fila in historial:
				var celdas: PackedStringArray = []
				for campo in campos():
					celdas.append(str(fila[campo]))
				f.store_line(",".join(celdas))
			f.close()
			rutas.append(ruta)

	if formato == "json" or formato == "ambos":
		var ruta2 := base + ".json"
		var f2 := FileAccess.open(ruta2, FileAccess.WRITE)
		if f2 != null:
			var datos := {
				"inicio": inicio,
				"configuracion": _config_usada(),
				"resumen": resumen(peatones_cruzaron),
				"historial": historial,
			}
			f2.store_string(JSON.stringify(datos, "  "))
			f2.close()
			rutas.append(ruta2)
	return rutas
