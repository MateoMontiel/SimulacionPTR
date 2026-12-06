class_name EstadisticasRed
extends Estadisticas
## Estadísticas de la simulación sobre la red: muestreo, resumen y exportación (CSV / JSON), igual que
## en el modo de una intersección pero con los datos de la red.

const CAMPOS_RED: Array[String] = [
	"t_s", "vehiculos", "vel_prom_kmh", "detenidos", "congestion", "salidas_intervalo",
	"giros_izq", "giros_der", "peatones_cruzando", "peatones_esperando", "peatones_cruzaron",
	"choques", "ambulancia_activa", "clima", "red",
]

var total_salidas_red: int = 0
var salidas_por_extremo: Dictionary = {}
var causas_choque: Dictionary = {}
var descripcion: String = ""


func _init() -> void:
	prefijo = "red_"
	super._init()


func reiniciar() -> void:
	super.reiniciar()
	total_salidas_red = 0
	salidas_por_extremo = {}
	causas_choque = {}


func campos() -> Array[String]:
	return CAMPOS_RED


func total_salidas() -> int:
	return total_salidas_red


func registrar_salida_red(v: VehiculoRed, extremo: int) -> void:
	total_salidas_red += 1
	salidas_por_extremo[extremo] = int(salidas_por_extremo.get(extremo, 0)) + 1
	salidas_por_tipo[v.tipo] = int(salidas_por_tipo.get(v.tipo, 0)) + 1
	espera_total_frames += int(v.parado_total * Ajustes.FPS)
	vehiculos_atendidos += 1


func registrar_choque(causa: String) -> void:
	choques += 1
	causas_choque[causa] = int(causas_choque.get(causa, 0)) + 1


func muestrear_red(sim: SimulacionRed) -> void:
	## Una vez por cuadro de simulación: guarda una muestra cada `intervalo_muestreo_s`.
	frames += 1
	var intervalo := maxi(1, int(float(Ajustes.cfg["reportes"]["intervalo_muestreo_s"]) * Ajustes.FPS))
	if frames % intervalo != 0:
		return
	var suma := 0.0
	var det := 0
	var amb := 0
	for v: VehiculoRed in sim.vehiculos:
		suma += v.v * 3.6
		if v.v < 0.5:
			det += 1
		if v.prioridad and not v.chocado:
			amb = 1
	var n := sim.vehiculos.size()
	historial.append({
		"t_s": snappedf(tiempo_s(), 0.01),
		"vehiculos": n,
		"vel_prom_kmh": snappedf(suma / n if n > 0 else 0.0, 0.01),
		"detenidos": det,
		"congestion": Estadisticas.nivel_congestion(int(round(det * 12.0 / maxf(1.0, float(sim.red.tramos.size()))))),
		"salidas_intervalo": total_salidas_red - _salidas_previas,
		"giros_izq": giros["izquierda"],
		"giros_der": giros["derecha"],
		"peatones_cruzando": sim.peatones.cruzando(),
		"peatones_esperando": sim.peatones.esperando(),
		"peatones_cruzaron": sim.peatones.cruzaron,
		"choques": choques,
		"ambulancia_activa": amb,
		"clima": Ajustes.clima,
		"red": descripcion,
	})
	_salidas_previas = total_salidas_red


func resumen(peatones_cruzaron: int = 0) -> Dictionary:
	var r := super.resumen(peatones_cruzaron)
	r.erase("salidas_por_sentido")
	r["salidas_por_extremo"] = salidas_por_extremo.duplicate()
	r["choques_por_causa"] = causas_choque.duplicate()
	return r


func _config_usada() -> Dictionary:
	return {
		"clima_final": Ajustes.clima,
		"red": descripcion,
		"peatones": Ajustes.peatones_activados,
		"ambulancias": Ajustes.ambulancias_activadas,
		"choques": Ajustes.choques_activados,
	}
