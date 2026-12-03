class_name Entorno
extends RefCounted
## Geometría de la intersección (equivale a la parte numérica de environment.py).
##
## Todo se calcula a partir del tipo de avenida:
##   - cada carril mide ANCHO_CARRIL px; la estrecha tiene 2 carriles por sentido, la ancha 3
##   - circulación por la derecha en los cuatro sentidos:
##       DERECHA   (hacia el este)  -> mitad sur de la calle horizontal
##       IZQUIERDA (hacia el oeste) -> mitad norte
##       ABAJO     (hacia el sur)   -> mitad oeste de la calle vertical
##       ARRIBA    (hacia el norte) -> mitad este
##   - el carril 0 es el más cercano a la línea central; el último, el del cordón

const DERECHA := 0
const IZQUIERDA := 1
const ABAJO := 2
const ARRIBA := 3

const VECTOR: Array[Vector2] = [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]
const OPUESTA: Array[int] = [1, 0, 3, 2]
const GIRO_DERECHA: Array[int] = [2, 3, 1, 0]       # girar a la derecha desde cada dirección
const GIRO_IZQUIERDA: Array[int] = [3, 2, 0, 1]
## Lado de la pantalla (-1 arriba/izquierda, +1 abajo/derecha) que queda a la izquierda del conductor
const LADO_IZQ_PANTALLA: Array[int] = [-1, 1, 1, -1]
## Senda peatonal que se encuentra al salir hacia cada dirección
const CRUCE_DE_SALIDA: Array[String] = ["E", "O", "S", "N"]
const NOMBRE_SENTIDO: Array[String] = ["Este", "Oeste", "Sur", "Norte"]
const ANGULO_DIR: Array[float] = [0.0, PI, PI / 2.0, -PI / 2.0]

const ANCHO_CARRIL := 60.0
const MARGEN_PARADA := 60.0     # distancia entre el borde de la intersección y la línea de parada


static func es_horizontal(dir: int) -> bool:
	return dir < 2


static func progreso(dir: int, x: float, y: float) -> float:
	## Coordenada que crece en el sentido de marcha de `dir`.
	if dir == DERECHA:
		return x
	if dir == IZQUIERDA:
		return -x
	if dir == ABAJO:
		return y
	return -y


static func centro_x() -> float:
	return Ajustes.ANCHO / 2.0


static func centro_y() -> float:
	return Ajustes.ALTO / 2.0


static func num_carriles() -> int:
	return 3 if Ajustes.tipo_avenida == "ancha" else 2


static func mitad_calle() -> float:
	## Distancia del eje de la calle a su borde (semiancho).
	return ANCHO_CARRIL * num_carriles()


static func dist_parada() -> float:
	## Distancia del centro de la intersección a las líneas de parada.
	return mitad_calle() + MARGEN_PARADA


static func centro_carril(dir: int, indice: int) -> float:
	## Coordenada (perpendicular al avance) del centro del carril `indice` para esa dirección.
	indice = clampi(indice, 0, num_carriles() - 1)
	var desplazamiento := ANCHO_CARRIL * indice + ANCHO_CARRIL / 2.0
	if dir == DERECHA:
		return centro_y() + desplazamiento
	if dir == IZQUIERDA:
		return centro_y() - desplazamiento
	if dir == ABAJO:
		return centro_x() - desplazamiento
	return centro_x() + desplazamiento


static func zona_interseccion() -> Rect2:
	var m := mitad_calle()
	return Rect2(centro_x() - m, centro_y() - m, 2.0 * m, 2.0 * m)


static func rect_cruce(nombre: String) -> Rect2:
	## Rectángulo de la senda peatonal de cada brazo: "O", "E", "N" o "S".
	var m := mitad_calle()
	var cx := centro_x()
	var cy := centro_y()
	if nombre == "O":
		return Rect2(cx - m - 45.0, cy - m, 35.0, 2.0 * m)
	if nombre == "E":
		return Rect2(cx + m + 10.0, cy - m, 35.0, 2.0 * m)
	if nombre == "N":
		return Rect2(cx - m, cy - m - 45.0, 2.0 * m, 35.0)
	return Rect2(cx - m, cy + m + 10.0, 2.0 * m, 35.0)  # S
