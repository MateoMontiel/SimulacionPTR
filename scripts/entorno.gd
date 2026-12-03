class_name Entorno
extends RefCounted
## Geometría de la intersección (equivale a la parte numérica de environment.py).
##
## La intersección la define el editor del menú (ver Ajustes):
##   - cada calle (la horizontal, este-oeste, y la vertical, norte-sur) tiene su propia cantidad de
##     carriles por sentido; cada carril mide ANCHO_CARRIL px
##   - cada uno de los cuatro brazos (O, E, N, S) puede existir o no: con tres brazos es una "T"
##   - circulación por la derecha en los cuatro sentidos:
##       DERECHA   (hacia el este)  -> mitad sur de la calle horizontal (entra por el brazo O)
##       IZQUIERDA (hacia el oeste) -> mitad norte                       (entra por el brazo E)
##       ABAJO     (hacia el sur)   -> mitad oeste de la calle vertical  (entra por el brazo N)
##       ARRIBA    (hacia el norte) -> mitad este                        (entra por el brazo S)
##   - el carril 0 es el más cercano a la línea central; el último, el del cordón
##   - el cruce es un rectángulo: 2 * mitad_v de ancho (x) por 2 * mitad_h de alto (y)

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
## Brazo por el que entra cada dirección y brazo por el que sale (senda que se encuentra al salir)
const BRAZO_ENTRADA: Array[String] = ["O", "E", "N", "S"]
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


# --------------------------------------------------
# Carriles y anchos
# --------------------------------------------------
static func carriles(dir: int) -> int:
	## Carriles por sentido de la calle por la que circula `dir`.
	return Ajustes.carriles_h if dir < 2 else Ajustes.carriles_v


static func mitad_h() -> float:
	## Semiancho de la calle horizontal (extensión en y).
	return ANCHO_CARRIL * Ajustes.carriles_h


static func mitad_v() -> float:
	## Semiancho de la calle vertical (extensión en x).
	return ANCHO_CARRIL * Ajustes.carriles_v


static func semi_ancho(dir: int) -> float:
	## Semiancho de la propia calle de `dir`.
	return mitad_h() if dir < 2 else mitad_v()


static func semi_cruce(dir: int) -> float:
	## Semiancho de la calle que cruza, medido a lo largo del sentido de marcha de `dir`: es la
	## distancia del centro de la intersección a su borde en esa dirección.
	return mitad_v() if dir < 2 else mitad_h()


static func dist_parada(dir: int) -> float:
	## Distancia del centro de la intersección a la línea de parada de `dir`.
	return semi_cruce(dir) + MARGEN_PARADA


static func centro_carril(dir: int, indice: int) -> float:
	## Coordenada (perpendicular al avance) del centro del carril `indice` para esa dirección.
	indice = clampi(indice, 0, carriles(dir) - 1)
	var desplazamiento := ANCHO_CARRIL * indice + ANCHO_CARRIL / 2.0
	if dir == DERECHA:
		return centro_y() + desplazamiento
	if dir == IZQUIERDA:
		return centro_y() - desplazamiento
	if dir == ABAJO:
		return centro_x() - desplazamiento
	return centro_x() + desplazamiento  # arriba


static func zona_interseccion() -> Rect2:
	return Rect2(centro_x() - mitad_v(), centro_y() - mitad_h(), 2.0 * mitad_v(), 2.0 * mitad_h())


static func rect_cruce(nombre: String) -> Rect2:
	## Rectángulo de la senda peatonal de cada brazo: "O", "E", "N" o "S".
	var mh := mitad_h()
	var mv := mitad_v()
	var cx := centro_x()
	var cy := centro_y()
	if nombre == "O":
		return Rect2(cx - mv - 45.0, cy - mh, 35.0, 2.0 * mh)
	if nombre == "E":
		return Rect2(cx + mv + 10.0, cy - mh, 35.0, 2.0 * mh)
	if nombre == "N":
		return Rect2(cx - mv, cy - mh - 45.0, 2.0 * mv, 35.0)
	return Rect2(cx - mv, cy + mh + 10.0, 2.0 * mv, 35.0)  # S


# --------------------------------------------------
# Brazos y maniobras permitidas
# --------------------------------------------------
static func existe(brazo: String) -> bool:
	return Ajustes.brazos[brazo]


static func puede_recto(dir: int) -> bool:
	return Ajustes.brazos[CRUCE_DE_SALIDA[dir]]


static func puede_derecha(dir: int) -> bool:
	return Ajustes.brazos[CRUCE_DE_SALIDA[GIRO_DERECHA[dir]]]


static func puede_izquierda(dir: int) -> bool:
	return Ajustes.brazos[CRUCE_DE_SALIDA[GIRO_IZQUIERDA[dir]]]


static func entrada_activa(dir: int) -> bool:
	## El brazo de entrada existe y tiene por dónde salir.
	return existe(BRAZO_ENTRADA[dir]) and (puede_recto(dir) or puede_derecha(dir) or puede_izquierda(dir))


static func direccion_activa(dir: int) -> bool:
	## Entran vehículos por esa dirección (el brazo existe y su caudal no es cero).
	return entrada_activa(dir) and int(Ajustes.flujo[BRAZO_ENTRADA[dir]]) > 0


static func direcciones_activas() -> Array[int]:
	var out: Array[int] = []
	for d in range(4):
		if direccion_activa(d):
			out.append(d)
	return out


static func elegir_direccion_entrada() -> int:
	## Dirección por la que entra el próximo vehículo, sorteada según el caudal de cada brazo.
	var dirs := direcciones_activas()
	if dirs.is_empty():
		return DERECHA
	var total := 0.0
	for d in dirs:
		total += float(Ajustes.flujo[BRAZO_ENTRADA[d]])
	var r := randf() * total
	var acumulado := 0.0
	for d in dirs:
		acumulado += float(Ajustes.flujo[BRAZO_ENTRADA[d]])
		if r < acumulado:
			return d
	return dirs[dirs.size() - 1]


static func maniobras_en_carril(dir: int, carril: int) -> Array[String]:
	## Maniobras ("recto", "derecha", "izquierda") que se pueden hacer desde ese carril. También
	## sirve para pintar las flechas del pavimento.
	##  - si hay salida recta: la derecha sale del carril del cordón y la izquierda del carril central
	##  - si no la hay (brazo terminal de una "T"): hay que girar; los carriles se reparten entre las
	##    dos vueltas (los primeros a la izquierda, los últimos a la derecha)
	var n := carriles(dir)
	var der := puede_derecha(dir)
	var izq := puede_izquierda(dir)
	var out: Array[String] = []
	if puede_recto(dir):
		out.append("recto")
		if der and carril == n - 1:
			out.append("derecha")
		if izq and carril == 0:
			out.append("izquierda")
	else:
		if n == 1:
			if izq:
				out.append("izquierda")
			if der:
				out.append("derecha")
		elif izq and der:
			out.append("izquierda" if float(carril) < n / 2.0 else "derecha")
		elif izq:
			out.append("izquierda")
		elif der:
			out.append("derecha")
	return out
