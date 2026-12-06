class_name Semaforo
extends RefCounted
## Semáforo de la intersección (horizontal: este/oeste, vertical: norte/sur).
## Cada calle tiene su propia duración de verde (Ajustes.verde_h_s y Ajustes.verde_v_s); el amarillo
## ocupa el 20 % del final de cada fase (hasta 75 cuadros).

var horizontal: String = "verde"
var vertical: String = "rojo"
var timer: int = 0
var amarillo_duration: int = 0


func _init() -> void:
	timer = int(Ajustes.verde_h_s * Ajustes.FPS)
	amarillo_duration = _duracion_amarillo()


func _fase_horizontal() -> bool:
	## True mientras la fase en curso es la de la calle horizontal (verde o amarillo).
	return horizontal == "verde" or horizontal == "amarillo"


func _duracion_fase_s() -> float:
	return Ajustes.verde_h_s if _fase_horizontal() else Ajustes.verde_v_s


func _duracion_amarillo() -> int:
	return int(minf(75.0, _duracion_fase_s() * 0.20 * Ajustes.FPS))


func _total_fase() -> int:
	return int(_duracion_fase_s() * Ajustes.FPS)


func segundos_restantes() -> int:
	## Segundos que faltan para el próximo cambio de fase.
	return maxi(0, timer / Ajustes.FPS)


func fraccion_restante() -> float:
	return clampf(float(timer) / float(maxi(1, _total_fase())), 0.0, 1.0)


func forzar_cambio() -> void:
	## Cambia de fase de inmediato y reinicia el cronómetro.
	if _fase_horizontal():
		horizontal = "rojo"
		vertical = "verde"
	else:
		horizontal = "verde"
		vertical = "rojo"
	timer = _total_fase()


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
		if _fase_horizontal():
			horizontal = "rojo"
			vertical = "verde"
		else:
			horizontal = "verde"
			vertical = "rojo"
		timer = _total_fase()
