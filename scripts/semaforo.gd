class_name Semaforo
extends RefCounted
## Semáforo de la intersección (horizontal: este/oeste, vertical: norte/sur).

var horizontal: String = "verde"
var vertical: String = "rojo"
var timer: int = 0
var amarillo_duration: int = 0


func _init() -> void:
	timer = int(Ajustes.duracion_semaforo_segundos * Ajustes.FPS)
	amarillo_duration = _duracion_amarillo()


func _duracion_amarillo() -> int:
	return int(minf(75.0, Ajustes.duracion_semaforo_segundos * 0.20 * Ajustes.FPS))


func segundos_restantes() -> int:
	## Segundos que faltan para el próximo cambio de fase.
	return maxi(0, timer / Ajustes.FPS)


func fraccion_restante() -> float:
	var total := maxi(1, int(Ajustes.duracion_semaforo_segundos * Ajustes.FPS))
	return clampf(float(timer) / float(total), 0.0, 1.0)


func forzar_cambio() -> void:
	## Cambia de fase de inmediato y reinicia el cronómetro.
	if horizontal == "verde" or horizontal == "amarillo":
		horizontal = "rojo"
		vertical = "verde"
	else:
		horizontal = "verde"
		vertical = "rojo"
	timer = int(Ajustes.duracion_semaforo_segundos * Ajustes.FPS)


func actualizar() -> void:
	timer -= 1
	amarillo_duration = _duracion_amarillo()

	# Cambio Verde -> Amarillo
	if horizontal == "verde" and timer <= amarillo_duration:
		horizontal = "amarillo"
	if vertical == "verde" and timer <= amarillo_duration:
		vertical = "amarillo"

	# Cambio total
	if timer <= 0:
		if horizontal == "verde" or horizontal == "amarillo":
			horizontal = "rojo"
			vertical = "verde"
		else:
			horizontal = "verde"
			vertical = "rojo"
		timer = int(Ajustes.duracion_semaforo_segundos * Ajustes.FPS)
