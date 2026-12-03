class_name Vehiculo
extends Node2D
## Vehículo: lógica de conducción (modelo IDM, cambio de carril, giros, ambulancia, choques)
## y su dibujo. La lógica trabaja en "px por cuadro" a 60 Hz (se llama desde _physics_process).
##
## Direcciones (ver Entorno): 0 derecha (este), 1 izquierda (oeste), 2 abajo (sur), 3 arriba (norte).
## (x, y) es la esquina superior izquierda cuando circula recto; mientras gira se usa (cx, cy, angulo).

static var _siguiente_id: int = 0
static var eventos: Array = []     # cola de eventos que consumen las estadísticas
static var efectos: Node = null    # nodo Efectos (humo y salpicaduras), opcional

var id: int = 0
var direccion: int = 0
var carril_actual: int = 0
var carril_target: int = 0
var tipo: String = ""
var color: Color = Color.WHITE
var ancho: float = 52.0     # largo del vehículo
var alto: float = 28.0      # ancho del vehículo
var prioridad: bool = false
var velocidad_base_max: float = 0.0
var velocidad_max: float = 0.0
var velocidad: float = 0.0
var velocidad_anterior: float = 0.0
var acel_max: float = 0.0
var decel_max: float = 0.0

var x: float = 0.0
var y: float = 0.0
var x_inicio: float = 0.0
var y_inicio: float = 0.0
var cx: float = 0.0
var cy: float = 0.0
var angulo: float = 0.0

var decel_activa: bool = false
var propenso_rojo: bool = false

var tiempo_cambio: int = 0
var _senal_cambio: String = ""
var senal: String = ""           # "izq" / "der" / "" (intermitentes)
var ceder: bool = false

var giro: String = ""            # intención: "", "izquierda" o "derecha"
var girando: bool = false
var destino: int = 0
var tray_x: PackedFloat32Array = PackedFloat32Array()
var tray_y: PackedFloat32Array = PackedFloat32Array()
var tray_acum: PackedFloat32Array = PackedFloat32Array()
var s: float = 0.0
var espera_giro: int = 0

var chocado: bool = false
var t_choque: int = 0
var eliminar: bool = false
var distraido: int = 0
var ult_distraccion: int = -9999
var bloqueo_cruce: int = 0
var paso_forzado: int = 0

var edad: int = 0
var proximo_cambio: int = 0
var frames_detenido: int = 0

var _haz: Sprite2D = null
static var _tex_faro: Texture2D = null
static var _mat_aditivo: CanvasItemMaterial = null


func _init(px: float = 0.0, py: float = 0.0, dir: int = 0, carril: int = 0, tipo_nombre: String = "") -> void:
	Vehiculo._siguiente_id += 1
	id = Vehiculo._siguiente_id
	direccion = dir
	carril_actual = carril
	carril_target = carril
	_configurar_tipo(tipo_nombre)

	velocidad = velocidad_base_max
	velocidad_anterior = velocidad

	# Posicionar correctamente el vehículo en su carril sin teletransportación
	if Entorno.es_horizontal(direccion):
		x = px
		y = obtener_coordenadas_carril(direccion, carril)
	else:
		x = obtener_coordenadas_carril(direccion, carril)
		y = py
	y_inicio = y
	x_inicio = x

	propenso_rojo = randf() < Ajustes.c_prob_rojo
	_reiniciar_estado()


# ------------------------------------------------------
# Configuración y estado
# ------------------------------------------------------
func _configurar_tipo(nombre: String = "") -> void:
	if nombre == "":
		var candidatos: Array = []
		for k in Ajustes.TIPOS:
			if Ajustes.TIPOS[k]["aparece_solo"]:
				candidatos.append(k)
		nombre = candidatos[randi() % candidatos.size()]
	var datos: Dictionary = Ajustes.TIPOS[nombre]
	tipo = nombre
	color = datos["color"]
	ancho = datos["ancho"]
	alto = datos["alto"]
	prioridad = datos["prioridad"]
	var vel := randf_range(datos["vmin"], datos["vmax"])
	velocidad_base_max = vel
	velocidad_max = vel
	acel_max = datos["acel"]
	decel_max = datos["decel"]


func _reiniciar_estado() -> void:
	## Estado de las mejoras (giros, choques, ambulancia). Se usa al crear y al reciclar.
	tiempo_cambio = 0
	_senal_cambio = ""
	senal = ""
	ceder = false

	giro = ""
	girando = false
	destino = 0
	s = 0.0
	espera_giro = 0

	chocado = false
	t_choque = 0
	eliminar = false
	distraido = 0
	ult_distraccion = -9999
	bloqueo_cruce = 0
	paso_forzado = 0

	edad = 0
	proximo_cambio = 0
	frames_detenido = 0
	asignar_maniobra()


func asignar_maniobra() -> void:
	## Decide si el vehículo girará en la intersección (sólo desde el carril adecuado).
	giro = ""
	if prioridad or not Ajustes.giros_activados:
		return
	var n := Entorno.num_carriles()
	if carril_actual == n - 1 and randf() < minf(0.9, Ajustes.g_prob_der * n):
		giro = "derecha"
	elif carril_actual == 0 and randf() < minf(0.9, Ajustes.g_prob_izq * n):
		giro = "izquierda"


func colocar_en_entrada(vehiculos: Array, atras: float = -1.0) -> bool:
	## Lo ubica fuera de la pantalla, en la entrada de su carril, sin pisar a otro vehículo.
	## Devuelve false si no encontró lugar libre.
	if atras < 0.0:
		atras = randf_range(150.0, 450.0)
	for _i in range(10):
		_poner_en_entrada(atras)
		if _entrada_libre(vehiculos):
			return true
		atras += 130.0
	return false


func _poner_en_entrada(atras: float) -> void:
	if direccion == Entorno.DERECHA:
		x = -atras
	elif direccion == Entorno.IZQUIERDA:
		x = Ajustes.ANCHO + atras
	elif direccion == Entorno.ABAJO:
		y = -atras
	else:
		y = Ajustes.ALTO + atras
	var perp := obtener_coordenadas_carril(direccion, carril_actual)
	if Entorno.es_horizontal(direccion):
		y = perp
	else:
		x = perp


func _entrada_libre(vehiculos: Array) -> bool:
	var mio := Entorno.progreso(direccion, centro().x, centro().y)
	for o: Vehiculo in vehiculos:
		if o == self or o.eliminar or o.direccion != direccion:
			continue
		if o.carril_actual != carril_actual and o.carril_target != carril_actual:
			continue
		var c := o.centro()
		if absf(Entorno.progreso(o.direccion, c.x, c.y) - mio) < (ancho + o.ancho) / 2.0 + 70.0:
			return false
	return true


func reciclar(vehiculos: Array) -> void:
	## Reutiliza el vehículo como uno nuevo que entra por el borde de la pantalla.
	if not prioridad:
		_configurar_tipo("")
	carril_actual = randi() % Entorno.num_carriles()
	carril_target = carril_actual
	velocidad = velocidad_base_max
	propenso_rojo = randf() < Ajustes.c_prob_rojo
	_reiniciar_estado()
	colocar_en_entrada(vehiculos)


# ------------------------------------------------------
# Geometría
# ------------------------------------------------------
func centro() -> Vector2:
	if girando:
		return Vector2(cx, cy)
	if Entorno.es_horizontal(direccion):
		return Vector2(x + ancho / 2.0, y + alto / 2.0)
	return Vector2(x + alto / 2.0, y + ancho / 2.0)


func obtener_rect() -> Rect2:
	## Rectángulo colisionable actual.
	if girando:
		var r := int(ancho * 0.4)
		return Rect2(cx - r, cy - r, 2 * r, 2 * r)
	if Entorno.es_horizontal(direccion):
		return Rect2(x, y, ancho, alto)
	return Rect2(x, y, alto, ancho)


func _vector_avance() -> Vector2:
	if girando:
		return Vector2(cos(angulo), sin(angulo))
	return Entorno.VECTOR[direccion]


func en_pantalla() -> bool:
	var c := centro()
	return c.x > 0.0 and c.x < Ajustes.ANCHO and c.y > 0.0 and c.y < Ajustes.ALTO


func obtener_coordenadas_carril(dir: int, carril_idx: int) -> float:
	## Coordenada (esquina superior izquierda) que centra al vehículo en ese carril.
	return Entorno.centro_carril(dir, carril_idx) - alto / 2.0


func distancia_a_interseccion() -> float:
	## Distancia al borde de la intersección (negativa si ya entró o la pasó).
	var c := centro()
	return (Entorno.progreso(direccion, Entorno.centro_x(), Entorno.centro_y())
			- Entorno.progreso(direccion, c.x, c.y) - Entorno.mitad_calle())


func _dist_linea_parada() -> float:
	## Distancia del paragolpes delantero a la línea de parada (negativa si ya la cruzó).
	var D := Entorno.dist_parada()
	var cx0 := Entorno.centro_x()
	var cy0 := Entorno.centro_y()
	if direccion == Entorno.DERECHA:
		return (cx0 - D) - (x + ancho)
	if direccion == Entorno.IZQUIERDA:
		return x - (cx0 + D)
	if direccion == Entorno.ABAJO:
		return (cy0 - D) - (y + ancho)
	return y - (cy0 + D)


# ------------------------------------------------------
# Cambio de carril
# ------------------------------------------------------
func evaluar_cambio_carril(vehiculos: Array, evitar: int = -1) -> void:
	## Modelo de cambio de carril para sobrepaso (o para ceder el paso a una ambulancia).
	if tiempo_cambio > 0 or chocado or girando or giro != "":
		return
	# Hay que ir en movimiento y respetar una pausa entre maniobras para no zigzaguear.
	if velocidad < 0.5 or edad < proximo_cambio:
		return
	# No cambiar de carril cerca de la intersección (líneas continuas viales)
	if _dist_linea_parada() < 220.0:
		return

	var adelante := buscar_vehiculo_adelante(vehiculos)
	var incentivo := false
	if evitar >= 0:
		incentivo = true
	elif adelante != null:
		var dist := obtener_distancia_a(adelante)
		var umbral_dist := 220.0 if prioridad else 160.0
		var umbral_vel := 0.95 if prioridad else 0.85
		if dist < umbral_dist and adelante.velocidad < velocidad_max * umbral_vel:
			incentivo = true
	if not incentivo:
		return

	# Carriles contiguos disponibles
	var n := Entorno.num_carriles()
	var candidatos: Array[int] = []
	for c in [carril_actual - 1, carril_actual + 1]:
		if c >= 0 and c < n and c != evitar:
			candidatos.append(c)
	if candidatos.is_empty():
		return
	var carril_alternativo: int = candidatos[randi() % candidatos.size()]
	var coord_destino := obtener_coordenadas_carril(direccion, carril_alternativo)

	# SEGURIDAD en el carril de destino, con la distancia real entre paragolpes
	# (no entre esquinas: un colectivo de 110 px no cabe en un hueco de 100 px).
	var gap_seguro := 60.0 if prioridad else 90.0
	var seguro := true
	for otro: Vehiculo in vehiculos:
		if otro == self or otro.direccion != direccion or otro.eliminar:
			continue
		if otro.carril_actual != carril_alternativo and otro.carril_target != carril_alternativo:
			continue
		var hueco_adelante := obtener_distancia_a(otro)    # > 0 si el otro está adelante
		var hueco_atras := otro.obtener_distancia_a(self)  # > 0 si el otro está atrás
		if hueco_adelante >= hueco_atras:
			if hueco_adelante < gap_seguro:
				seguro = false
				break
		else:
			var necesario := gap_seguro + 10.0 * maxf(0.0, otro.velocidad - velocidad)
			if hueco_atras < necesario:
				seguro = false
				break

	if seguro:
		carril_target = carril_alternativo
		tiempo_cambio = 45
		proximo_cambio = edad + 45 + 240     # pausa de 4 s después de terminar
		var signo := 1
		if Entorno.es_horizontal(direccion):
			y_inicio = y
			signo = 1 if coord_destino > y else -1
		else:
			x_inicio = x
			signo = 1 if coord_destino > x else -1
		_senal_cambio = "izq" if signo == Entorno.LADO_IZQ_PANTALLA[direccion] else "der"


func _actualizar_transicion_lateral() -> void:
	if tiempo_cambio > 0:
		tiempo_cambio -= 1
		var progress := (45 - tiempo_cambio) / 45.0
		var suave := 3.0 * progress * progress - 2.0 * progress * progress * progress
		var coord_dest := obtener_coordenadas_carril(direccion, carril_target)
		if Entorno.es_horizontal(direccion):
			y = y_inicio + (coord_dest - y_inicio) * suave
		else:
			x = x_inicio + (coord_dest - x_inicio) * suave
		if tiempo_cambio == 0:
			carril_actual = carril_target
	else:
		if Entorno.es_horizontal(direccion):
			y = obtener_coordenadas_carril(direccion, carril_actual)
		else:
			x = obtener_coordenadas_carril(direccion, carril_actual)


# ------------------------------------------------------
# Percepción: líder, obstáculos, ambulancias
# ------------------------------------------------------
func obtener_distancia_relativa(otro: Vehiculo) -> float:
	## Distancia orientada a lo largo del eje de movimiento (esquina a esquina).
	if direccion == Entorno.DERECHA:
		return otro.x - x
	if direccion == Entorno.IZQUIERDA:
		return x - otro.x
	if direccion == Entorno.ABAJO:
		return otro.y - y
	return y - otro.y


func obtener_distancia_a(otro: Vehiculo) -> float:
	## Distancia paragolpes a paragolpes (neta) entre este coche y otro por delante.
	if direccion == Entorno.DERECHA:
		return otro.x - (x + ancho)
	if direccion == Entorno.IZQUIERDA:
		return x - (otro.x + otro.ancho)
	if direccion == Entorno.ABAJO:
		return otro.y - (y + ancho)
	return y - (otro.y + otro.ancho)


func buscar_vehiculo_adelante(vehiculos: Array) -> Vehiculo:
	## Encuentra el vehículo líder directo en el mismo carril/trayectoria.
	var lider: Vehiculo = null
	var min_dist := 999999.0
	for otro: Vehiculo in vehiculos:
		if otro == self or otro.direccion != direccion or otro.eliminar:
			continue
		var mismo_carril: bool
		if tiempo_cambio > 0:
			mismo_carril = otro.carril_actual == carril_target or otro.carril_target == carril_target
		else:
			mismo_carril = otro.carril_actual == carril_actual or otro.carril_target == carril_actual
		# Alternativa física continua
		var dist_lateral: float
		if Entorno.es_horizontal(direccion):
			dist_lateral = absf(otro.y - y)
		else:
			dist_lateral = absf(otro.x - x)
		mismo_carril = mismo_carril or dist_lateral < 36.0
		if mismo_carril:
			if obtener_distancia_relativa(otro) > 0.0:
				var neta := obtener_distancia_a(otro)
				if neta < min_dist:
					min_dist = neta
					lider = otro
	return lider


func _cruce_bloqueado_adelante(lider_dist: float, lider_speed: float, dist_linea: float) -> bool:
	## True si lo de adelante está detenido dentro del cruce (o justo después): entrar dejaría al
	## vehículo atravesado en la intersección y bloquearía a la otra calle.
	if giro != "" or lider_dist >= 1000.0 or lider_speed > 1.0:
		return false
	var libre_necesario := (dist_linea + Entorno.MARGEN_PARADA + 2.0 * Entorno.mitad_calle()
			+ 45.0 + ancho + 10.0)
	return lider_dist < libre_necesario


func _obstaculo_frontal(vehiculos: Array, peatones: Array, alcance: float, ignorar_opuestos: bool = false) -> Array:
	## Obstáculo más cercano dentro de un corredor frontal. Devuelve [distancia, velocidad, es_peaton]
	## o un arreglo vacío. Con `ignorar_opuestos`, el tránsito que viene de frente (sin girar) no
	## cuenta: una vez iniciado el giro, quien viene de frente es quien cede.
	var h := _vector_avance()
	var c := centro()
	var f := c + h * (ancho / 2.0)
	var semi := alto / 2.0 + 8.0
	var mejor: Array = []
	var mejor_d := 1e18
	var opuesta: int = Entorno.OPUESTA[direccion]

	for o: Vehiculo in vehiculos:
		if o == self or o.eliminar:
			continue
		if ignorar_opuestos and o.direccion == opuesta and not o.girando:
			continue
		var oc := o.centro()
		var r := oc - f
		# Tamaño del otro vehículo proyectado en mis ejes (depende de hacia dónde apunta)
		var oh := o._vector_avance()
		var coseno := absf(h.dot(oh))
		var seno := absf(h.x * oh.y - h.y * oh.x)
		var ext_long := coseno * o.ancho / 2.0 + seno * o.alto / 2.0
		var ext_lat := seno * o.ancho / 2.0 + coseno * o.alto / 2.0
		var proj := r.dot(h)
		if proj < -ext_long:
			continue
		var lat := absf(-r.x * h.y + r.y * h.x)
		if lat > semi + ext_lat:
			continue
		var dist := maxf(1.0, proj - ext_long)
		if dist > alcance:
			continue
		if dist < mejor_d:
			mejor_d = dist
			mejor = [dist, o.velocidad, false]

	for p in peatones:
		if p.estado != "cruzando":
			continue
		var r2: Vector2 = p.position - f
		var proj2 := r2.dot(h)
		if proj2 < 0.0:
			continue
		var lat2 := absf(-r2.x * h.y + r2.y * h.x)
		if lat2 > semi + 4.0:
			continue
		var dist2 := maxf(1.0, proj2 - 5.0)
		if dist2 > alcance:
			continue
		if dist2 < mejor_d:
			mejor_d = dist2
			mejor = [dist2, 0.0, true]

	return mejor


func _ambulancia_detras(ambulancias: Array) -> Vehiculo:
	## Ambulancia que viene por detrás, en mi carril y dentro del radio de la sirena.
	if ambulancias.is_empty():
		return null
	var c := centro()
	var mio := Entorno.progreso(direccion, c.x, c.y)
	for a: Vehiculo in ambulancias:
		if a == self or a.eliminar or a.chocado or a.direccion != direccion:
			continue
		var ac := a.centro()
		var atras := mio - Entorno.progreso(a.direccion, ac.x, ac.y)
		if atras > 0.0 and atras < Ajustes.amb_radio \
				and (a.carril_actual == carril_actual or a.carril_target == carril_actual):
			return a
	return null


func _debe_ceder_a_sirena(ambulancias: Array) -> bool:
	## Una ambulancia en marcha cruza por la calle perpendicular: hay que dejarle la intersección.
	var m := Entorno.mitad_calle()
	var cx0 := Entorno.centro_x()
	var cy0 := Entorno.centro_y()
	var yo_horizontal := Entorno.es_horizontal(direccion)
	for a: Vehiculo in ambulancias:
		if a.eliminar or a.chocado or Entorno.es_horizontal(a.direccion) == yo_horizontal:
			continue
		if a.velocidad < 1.0:
			continue
		var ac := a.centro()
		var faltante := Entorno.progreso(a.direccion, cx0, cy0) - Entorno.progreso(a.direccion, ac.x, ac.y)
		if faltante > -m - 30.0 and faltante < Ajustes.amb_radio:
			return true
	return false


# ------------------------------------------------------
# Giros
# ------------------------------------------------------
func _senal_de_giro() -> String:
	return "izq" if giro == "izquierda" else "der"


func _carril_salida() -> int:
	return Entorno.num_carriles() - 1 if giro == "derecha" else 0


func _destino_giro() -> int:
	return Entorno.GIRO_DERECHA[direccion] if giro == "derecha" else Entorno.GIRO_IZQUIERDA[direccion]


func _puntos_giro() -> Array:
	## Puntos de control (inicio, control, fin) de la curva de Bézier, en coordenadas de centro.
	var dest := _destino_giro()
	var M := Entorno.mitad_calle()
	var cx0 := Entorno.centro_x()
	var cy0 := Entorno.centro_y()
	var ext := 36.0 if giro == "derecha" else 0.0   # los giros cerrados arrancan antes de la intersección
	var ce := Entorno.centro_carril(direccion, carril_actual)
	var cs := Entorno.centro_carril(dest, _carril_salida())
	var sgn := 1.0 if (direccion == Entorno.DERECHA or direccion == Entorno.ABAJO) else -1.0
	var p0: Vector2
	var p1: Vector2
	var p2: Vector2
	if Entorno.es_horizontal(direccion):
		var borde := cx0 - M if direccion == Entorno.DERECHA else cx0 + M
		p0 = Vector2(borde - ext * sgn, ce)
		p1 = Vector2(cs, ce)
		var borde_s := cy0 + M if dest == Entorno.ABAJO else cy0 - M
		var sgn_s := 1.0 if dest == Entorno.ABAJO else -1.0
		p2 = Vector2(cs, borde_s + ext * sgn_s)
	else:
		var borde2 := cy0 - M if direccion == Entorno.ABAJO else cy0 + M
		p0 = Vector2(ce, borde2 - ext * sgn)
		p1 = Vector2(ce, cs)
		var borde_s2 := cx0 + M if dest == Entorno.DERECHA else cx0 - M
		var sgn_s2 := 1.0 if dest == Entorno.DERECHA else -1.0
		p2 = Vector2(borde_s2 + ext * sgn_s2, cs)
	return [p0, p1, p2]


func _hay_conflicto_giro(vehiculos: Array, peatones: Array) -> bool:
	## Peatones en la senda de salida y, en giros a la izquierda, tránsito que viene de frente.
	var dest := _destino_giro()
	var cruce: String = Entorno.CRUCE_DE_SALIDA[dest]
	var centro_salida := Entorno.centro_carril(dest, _carril_salida())
	for p in peatones:
		if p.estado == "cruzando" and p.cruce == cruce:
			# Sólo importa el peatón que está cerca del carril por el que voy a salir
			var a_lo_largo: float = p.position.x if (cruce == "N" or cruce == "S") else p.position.y
			if absf(a_lo_largo - centro_salida) < 75.0:
				return true
	if giro != "izquierda":
		return false

	# El hueco que necesito depende de cuánto tarda mi curva en despejar el cruce
	var pts := _puntos_giro()
	var p0: Vector2 = pts[0]
	var p1: Vector2 = pts[1]
	var p2: Vector2 = pts[2]
	var largo := (2.0 * p0.distance_to(p2) + p0.distance_to(p1) + p1.distance_to(p2)) / 3.0
	var t_giro := largo / maxf(0.5, Ajustes.g_vel_giro)
	# Impaciencia: cuanto más espera, menos exigente es con el hueco (hasta un 75 %)
	var impaciencia := maxf(0.75, 1.0 - espera_giro / 420.0)
	var gap_necesario := maxf(Ajustes.g_gap, 0.6 * t_giro) * impaciencia
	var zona := Entorno.zona_interseccion()
	var opuesta: int = Entorno.OPUESTA[direccion]
	var punto_conflicto := Entorno.progreso(opuesta, p1.x, p1.y)
	var paciencia := espera_giro > 600   # evita bloqueos eternos

	# Desempate entre dos que esperan para girar de frente: sólo cuenta el que está
	# en la cabeza de su cola (si no, se forman ciclos de espera a través de la cola).
	var cabeza: Vehiculo = null
	var d_cabeza := 1e9
	for o: Vehiculo in vehiculos:
		if o.direccion == opuesta and o.giro == "izquierda" and not o.girando \
				and not o.eliminar and o.velocidad < 0.5:
			var oc := o.centro()
			var d := punto_conflicto - Entorno.progreso(opuesta, oc.x, oc.y)
			if d < d_cabeza:
				cabeza = o
				d_cabeza = d

	for o: Vehiculo in vehiculos:
		if o == self or o.eliminar or o.direccion != opuesta:
			continue
		if o.girando and o.giro == "izquierda":
			return true       # su curva cruza la mía
		var oc2 := o.centro()
		var d2 := punto_conflicto - Entorno.progreso(opuesta, oc2.x, oc2.y)   # > 0: todavía no llegó
		if d2 < -(o.ancho / 2.0 + alto / 2.0 + 10.0):
			continue                                                          # ya pasó
		if o.velocidad < 0.5:
			if not paciencia and zona.has_point(oc2):
				return true
			if not paciencia and o == cabeza and o.id < id and d2 < 220.0:
				return true                                                   # prioridad al de menor id
			continue
		var hueco := gap_necesario * (1.4 if o.prioridad else 1.0)   # a la ambulancia se le deja más margen
		if d2 <= 0.0 or d2 / o.velocidad < hueco:
			return true
	return false


func _iniciar_giro(avance: float = 0.0) -> void:
	var pts := _puntos_giro()
	var p0: Vector2 = pts[0]
	var p1: Vector2 = pts[1]
	var p2: Vector2 = pts[2]
	var n := 28
	tray_x = PackedFloat32Array()
	tray_y = PackedFloat32Array()
	tray_acum = PackedFloat32Array()
	for i in range(n + 1):
		var t := float(i) / n
		var a := (1.0 - t) * (1.0 - t)
		var b := 2.0 * (1.0 - t) * t
		var c := t * t
		tray_x.append(a * p0.x + b * p1.x + c * p2.x)
		tray_y.append(a * p0.y + b * p1.y + c * p2.y)
		if i == 0:
			tray_acum.append(0.0)
		else:
			tray_acum.append(tray_acum[i - 1] + Vector2(tray_x[i] - tray_x[i - 1], tray_y[i] - tray_y[i - 1]).length())
	destino = _destino_giro()
	girando = true
	s = avance
	tiempo_cambio = 0
	_senal_cambio = ""
	senal = _senal_de_giro()
	espera_giro = 0
	var pose := _punto_en(s)
	_fijar_pose(pose.x, pose.y, pose.z)


func _punto_en(dist: float) -> Vector3:
	## Posición (x, y) y ángulo (z) sobre la curva a `dist` px del inicio.
	var i := tray_acum.bsearch(dist, false) - 1
	i = clampi(i, 0, tray_x.size() - 2)
	var largo: float = tray_acum[i + 1] - tray_acum[i]
	if largo < 1e-6:
		largo = 1e-6
	var t := clampf((dist - tray_acum[i]) / largo, 0.0, 1.0)
	var px: float = tray_x[i] + (tray_x[i + 1] - tray_x[i]) * t
	var py: float = tray_y[i] + (tray_y[i + 1] - tray_y[i]) * t
	var ang := atan2(tray_y[i + 1] - tray_y[i], tray_x[i + 1] - tray_x[i])
	return Vector3(px, py, ang)


func _fijar_pose(px: float, py: float, ang: float) -> void:
	cx = px
	cy = py
	angulo = ang
	x = px - ancho / 2.0
	y = py - alto / 2.0


func _avanzar_giro() -> void:
	s += velocidad
	if s >= tray_acum[tray_acum.size() - 1]:
		_terminar_giro()
	else:
		var pose := _punto_en(s)
		_fijar_pose(pose.x, pose.y, pose.z)


func _terminar_giro() -> void:
	var x_fin: float = tray_x[tray_x.size() - 1]
	var y_fin: float = tray_y[tray_y.size() - 1]
	eventos.append(["giro", giro])
	var carril := _carril_salida()
	direccion = destino
	carril_actual = carril
	carril_target = carril
	girando = false
	giro = ""
	senal = ""
	tiempo_cambio = 0
	if Entorno.es_horizontal(direccion):
		x = x_fin - ancho / 2.0
		y = obtener_coordenadas_carril(direccion, carril)
	else:
		y = y_fin - ancho / 2.0
		x = obtener_coordenadas_carril(direccion, carril)


# ------------------------------------------------------
# Choques
# ------------------------------------------------------
func chocar() -> void:
	## Marca al vehículo como chocado: queda detenido como obstáculo hasta que llega la grúa.
	chocado = true
	t_choque = maxi(t_choque, int(Ajustes.c_duracion * Ajustes.FPS))
	velocidad *= 0.4
	if tiempo_cambio > 0:
		tiempo_cambio = 0
		carril_actual = carril_target
	senal = ""
	distraido = 0


func _mover_chocado() -> void:
	t_choque -= 1
	velocidad = maxf(0.0, velocidad - 0.35)
	if velocidad > 0.0:
		var h := _vector_avance()
		if girando:
			_fijar_pose(cx + h.x * velocidad, cy + h.y * velocidad, angulo)
		else:
			x += h.x * velocidad
			y += h.y * velocidad
	decel_activa = true
	if t_choque % 7 == 0 and efectos != null:
		efectos.soltar_humo(centro())
	if t_choque <= 0:
		eliminar = true


func distraer(frames: int) -> void:
	## El conductor deja de ver al coche de adelante durante `frames` cuadros.
	distraido = frames
	ult_distraccion = edad


func _sortear_distraccion(lluvia: bool) -> bool:
	var prob := Ajustes.c_prob_distr / Ajustes.FPS
	if lluvia:
		prob *= Ajustes.c_factor_lluvia
	return randf() < prob


# ------------------------------------------------------
# Dinámica principal
# ------------------------------------------------------
func _cerca_del_cruce() -> bool:
	var d := distancia_a_interseccion()
	return d > -(2.0 * Entorno.mitad_calle() + 80.0) and d < 140.0


func mover(semaforo: Semaforo, vehiculos: Array, peatones: Array, ambulancias: Array, giradores: Array) -> void:
	var lluvia := Ajustes.clima == "lluvia"
	edad += 1

	var factor_clima := Ajustes.idm_f_vel_lluvia if lluvia else 1.0
	velocidad_max = velocidad_base_max * factor_clima * Ajustes.velocidad_multiplicador
	velocidad_anterior = velocidad
	if velocidad < 0.2:
		frames_detenido += 1

	if chocado:
		_mover_chocado()
		return

	if not Ajustes.giros_activados and giro != "" and not girando:
		giro = ""

	# 1. Cambio de carril (transición lateral suave)
	if not girando:
		_actualizar_transicion_lateral()
	if tiempo_cambio > 0:
		senal = _senal_cambio
	elif girando:
		senal = _senal_de_giro()
	else:
		senal = ""

	# 2. Ceder el paso a una ambulancia y evaluar sobrepasos
	ceder = false
	if not girando and not prioridad:
		var amb := _ambulancia_detras(ambulancias)
		if amb != null:
			ceder = true
			if (edad + id) % 8 == 0:
				evaluar_cambio_carril(vehiculos, amb.carril_actual)
	if (edad + id) % (5 if prioridad else 15) == 0:
		evaluar_cambio_carril(vehiculos)

	# 3. Coche líder y obstáculos
	var lider_dist := 999999.0
	var lider_speed := 0.0
	var obstaculo: Array = []
	if girando:
		obstaculo = _obstaculo_frontal(vehiculos, peatones, 170.0, true)
	else:
		if distraido > 0:
			distraido -= 1       # conductor distraído: no ve al coche de adelante
		else:
			var lider := buscar_vehiculo_adelante(vehiculos)
			if lider != null:
				lider_dist = obtener_distancia_a(lider)
				lider_speed = lider.velocidad
				if Ajustes.choques_activados and velocidad > 1.0 and lider_dist < 260.0 \
						and _sortear_distraccion(lluvia):
					distraer(randi_range(30, 70))
		if prioridad:
			obstaculo = _obstaculo_frontal(vehiculos, peatones, 150.0)
		else:
			# Al pasar por el cruce también se frena ante un vehículo que está girando delante
			var cercanos: Array = giradores if (not giradores.is_empty() and _cerca_del_cruce()) else []
			obstaculo = _obstaculo_frontal(cercanos, peatones, 130.0)
	if paso_forzado > 0:
		paso_forzado -= 1
		if not obstaculo.is_empty() and not obstaculo[2] and obstaculo[1] < 0.3:
			obstaculo = []          # sigue de largo: si hay superposición, será un choque
	if not obstaculo.is_empty() and obstaculo[0] < lider_dist:
		lider_dist = obstaculo[0]
		lider_speed = obstaculo[1]

	var v := velocidad
	var v0 := velocidad_max
	var infractor: bool = Ajustes.choques_activados and propenso_rojo

	# 4. Semáforo, ambulancias e intersección
	if girando:
		v0 = minf(v0, Ajustes.g_vel_giro)
	else:
		var dist_linea := _dist_linea_parada()
		var luz: String = semaforo.horizontal if Entorno.es_horizontal(direccion) else semaforo.vertical

		if dist_linea >= 0.0:        # todavía no cruzó la línea de parada
			var frenar := false
			if _cruce_bloqueado_adelante(lider_dist, lider_speed, dist_linea):
				frenar = true        # no entrar si no hay lugar del otro lado ("no bloquear el cruce")
			if prioridad:
				if luz != "verde" and dist_linea < 220.0:
					v0 = minf(v0, Ajustes.amb_v_rojo)
			elif not infractor:
				if luz == "rojo":
					frenar = true
				elif luz == "amarillo":
					var dist_frenado_seguro := (v * v) / (2.0 * decel_max) + 20.0
					if dist_linea > dist_frenado_seguro:
						frenar = true
				if not frenar and not ambulancias.is_empty() and _debe_ceder_a_sirena(ambulancias):
					frenar = true
			if frenar and dist_linea < lider_dist:
				lider_dist = maxf(5.0, dist_linea)
				lider_speed = 0.0

		# Evitar colisiones laterales en la intersección
		if not infractor and paso_forzado == 0:
			var zona := Entorno.zona_interseccion()
			var mi_rect := obtener_rect()
			var futuro := mi_rect
			futuro.position += Entorno.VECTOR[direccion] * 30.0
			if futuro.intersects(zona) and not mi_rect.intersects(zona):
				var yo_horizontal := Entorno.es_horizontal(direccion)
				for otro: Vehiculo in vehiculos:
					if otro == self or otro.eliminar:
						continue
					if Entorno.es_horizontal(otro.direccion) != yo_horizontal and otro.obtener_rect().intersects(zona):
						if 15.0 < lider_dist:
							lider_dist = 15.0
							lider_speed = 0.0
						break

		# Intención de giro: reducir la velocidad, ceder el paso y arrancar la curva
		if giro != "":
			var p0: Vector2 = _puntos_giro()[0]
			var cv := centro()
			var d_p0 := Entorno.progreso(direccion, p0.x, p0.y) - Entorno.progreso(direccion, cv.x, cv.y)
			if d_p0 < 220.0:
				senal = _senal_de_giro()
			if d_p0 < 260.0:
				# Velocidad que permite frenar con comodidad hasta la velocidad de giro en P0
				v0 = minf(v0, sqrt(Ajustes.g_vel_giro * Ajustes.g_vel_giro + 3.0 * decel_max * maxf(0.0, d_p0)))
			if d_p0 < 170.0:
				var conflicto := _hay_conflicto_giro(vehiculos, peatones)
				espera_giro = espera_giro + 1 if conflicto else 0
				if d_p0 <= 0.0 and not conflicto:
					_iniciar_giro(maxf(0.0, -d_p0))
				elif conflicto:
					var dist := maxf(5.0, d_p0 - ancho / 2.0)
					if dist < lider_dist:
						lider_dist = dist
						lider_speed = 0.0

	# 5. Cálculo de aceleración con el Modelo IDM
	var s0 := Ajustes.idm_s0
	var T_frames := Ajustes.idm_T * (Ajustes.idm_f_T_lluvia if lluvia else 1.0)
	var a := acel_max
	var b := decel_max
	if ceder:
		v0 *= 0.5

	var acel := 0.0
	if v0 > 0.0:
		var r := v / v0
		acel = a * (1.0 - r * r * r * r)

	if lider_dist < 1000.0:
		var sd := maxf(2.0, lider_dist)
		var dv := v - lider_speed
		var s_star := s0 + v * T_frames + (v * dv) / (2.0 * sqrt(a * b))
		s_star = maxf(s0, s_star)
		var interaccion := (s_star / sd) * (s_star / sd)
		acel -= a * interaccion

	var freno_max := Ajustes.idm_frenada_lluvia if lluvia else Ajustes.idm_frenada_seco
	acel = maxf(-freno_max, acel)
	velocidad = maxf(0.0, v + acel)

	# Último recurso contra bloqueos mutuos dentro del cruce: tras 7 s detenido, sigue de largo
	if velocidad < 0.2 and (girando or obtener_rect().intersects(Entorno.zona_interseccion())):
		bloqueo_cruce += 1
		if bloqueo_cruce > 420 and paso_forzado == 0:
			paso_forzado = 240
			bloqueo_cruce = 0
	else:
		bloqueo_cruce = 0

	# 6. Actualización de posición
	if girando:
		_avanzar_giro()
	else:
		var vec: Vector2 = Entorno.VECTOR[direccion]
		x += vec.x * velocidad
		y += vec.y * velocidad

	decel_activa = (velocidad < velocidad_anterior - 0.04) or (velocidad < 0.1)

	if lluvia and velocidad > 0.5 and not girando and efectos != null:
		var origen: Vector2
		if direccion == Entorno.DERECHA:
			origen = Vector2(x, y + alto / 2.0)
		elif direccion == Entorno.IZQUIERDA:
			origen = Vector2(x + ancho, y + alto / 2.0)
		elif direccion == Entorno.ABAJO:
			origen = Vector2(x + alto / 2.0, y)
		else:
			origen = Vector2(x + alto / 2.0, y + ancho)
		efectos.salpicadura(origen, direccion)


# ------------------------------------------------------
# Representación en pantalla
# ------------------------------------------------------
func sincronizar() -> void:
	## Copia la pose lógica al nodo (posición y rotación) para que Godot la dibuje e interpole.
	position = centro()
	rotation = angulo if girando else Entorno.ANGULO_DIR[direccion]
	z_index = 3 if prioridad else (1 if chocado else 0)


func reiniciar_interpolacion() -> void:
	sincronizar()
	reset_physics_interpolation()


func _ready() -> void:
	# Haz de luz de los faros: sprite aditivo (más barato que una luz real por vehículo y sin el
	# límite de 16 luces por elemento que tiene el motor).
	_haz = Sprite2D.new()
	_haz.texture = _textura_faro()
	_haz.scale = Vector2(1.3, 1.3)
	_haz.position = Vector2(ancho * 0.5, 0.0)      # en el paragolpes delantero
	_haz.material = _material_aditivo()
	_haz.visible = false
	add_child(_haz)
	actualizar_luces()      # aplica el estado actual (noche / lluvia) aunque se haya creado antes de _ready
	sincronizar()


func actualizar_luces() -> void:
	## Los faros se encienden de noche y con lluvia (se llama cuando cambia alguna de las dos).
	if _haz != null:
		_haz.position = Vector2(ancho * 0.5, 0.0)
		_haz.visible = (Ajustes.noche or Ajustes.clima == "lluvia") and not chocado
		# Más intenso cuando el ambiente es oscuro (de noche); tenue de día con lluvia.
		var intensidad := 0.55 if Ajustes.noche else 0.28
		_haz.self_modulate = Color(1.0, 0.94, 0.78) * intensidad
	# De noche los vehículos se aclaran un poco para que no se pierdan en la oscuridad
	self_modulate = Color(1.75, 1.75, 1.75) if Ajustes.noche else Color.WHITE


static func _material_aditivo() -> CanvasItemMaterial:
	if _mat_aditivo == null:
		_mat_aditivo = CanvasItemMaterial.new()
		_mat_aditivo.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		_mat_aditivo.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	return _mat_aditivo


static func _textura_faro() -> Texture2D:
	## Haz de luz en forma de cono. El origen está en el CENTRO de la imagen y el cono apunta a la
	## derecha (+x): así el nodo de luz se coloca directamente en el paragolpes delantero.
	if _tex_faro != null:
		return _tex_faro
	var w := 400
	var h := 170
	var mitad := w / 2
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for py in range(h):
		for px in range(mitad, w):
			var u := float(px - mitad) / mitad
			var v := (float(py) - h / 2.0) / (h / 2.0)
			var ancho_cono := 0.22 + 0.78 * u
			var a := maxf(0.0, 1.0 - absf(v) / ancho_cono)
			a = pow(a, 0.9) * pow(1.0 - u, 0.8)
			img.set_pixel(px, py, Color(1, 1, 1, a))
	_tex_faro = ImageTexture.create_from_image(img)
	return _tex_faro


static func _rrect(r: Rect2, radio: float, seg: int = 4) -> PackedVector2Array:
	## Polígono de un rectángulo con las esquinas redondeadas.
	radio = minf(radio, minf(r.size.x, r.size.y) / 2.0)
	var pts := PackedVector2Array()
	var esquinas := [
		[Vector2(r.position.x + r.size.x - radio, r.position.y + radio), -PI / 2.0],
		[Vector2(r.position.x + r.size.x - radio, r.position.y + r.size.y - radio), 0.0],
		[Vector2(r.position.x + radio, r.position.y + r.size.y - radio), PI / 2.0],
		[Vector2(r.position.x + radio, r.position.y + radio), PI],
	]
	for e in esquinas:
		var centro_e: Vector2 = e[0]
		var a0: float = e[1]
		for i in range(seg + 1):
			var ang := a0 + (PI / 2.0) * float(i) / seg
			pts.append(centro_e + Vector2(cos(ang), sin(ang)) * radio)
	return pts


static func _desplazar(pts: PackedVector2Array, d: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append(p + d)
	return out


static func _cerrar(pts: PackedVector2Array) -> PackedVector2Array:
	var out := pts.duplicate()
	out.append(pts[0])
	return out


func _draw() -> void:
	var L := ancho
	var W := alto
	var hl := L * 0.5
	var hw := W * 0.5
	var ahora := Time.get_ticks_msec()
	var parpadeo := (ahora / 220) % 2 == 0

	# Sirena de la ambulancia: onda que se expande hasta el radio de cesión del paso
	if prioridad and not chocado:
		var fase := float(ahora % 1400) / 1400.0
		draw_arc(Vector2.ZERO, 12.0 + Ajustes.amb_radio * fase, 0.0, TAU, 64, Color(1.0, 0.3, 0.3, 0.30 * (1.0 - fase)), 3.0, true)

	# Sombra (la luz viene de arriba a la izquierda: cae hacia abajo-derecha en el mundo)
	var off := Vector2(5.0, 6.0).rotated(-global_rotation)
	draw_colored_polygon(_desplazar(_rrect(Rect2(-hl, -hw, L, W), 7.0), off), Color(0, 0, 0, 0.28))

	# Ruedas
	var rueda := Color(0.08, 0.08, 0.09)
	var xs_ruedas: Array = [-hl * 0.62, hl * 0.55]
	if tipo == "colectivo":
		xs_ruedas = [-hl * 0.66, hl * 0.60]
	elif tipo == "camion":
		xs_ruedas = [-hl * 0.55, -hl * 0.30, hl * 0.58]
	for xr in xs_ruedas:
		draw_rect(Rect2(xr - 6.5, -hw - 1.8, 13.0, 4.0), rueda)
		draw_rect(Rect2(xr - 6.5, hw - 2.2, 13.0, 4.0), rueda)

	# Carrocería según el tipo
	match tipo:
		"camion":
			_dibujar_camion(L, W, hl, hw)
		"colectivo":
			_dibujar_colectivo(L, W, hl, hw)
		"ambulancia":
			_dibujar_ambulancia(L, W, hl, hw, ahora)
		_:
			_dibujar_auto(L, W, hl, hw)

	# Faros (adelante) y luces de freno (atrás)
	draw_circle(Vector2(hl - 1.5, -hw * 0.62), 2.6, Color(1.0, 0.97, 0.80))
	draw_circle(Vector2(hl - 1.5, hw * 0.62), 2.6, Color(1.0, 0.97, 0.80))
	var freno := Color(1.0, 0.18, 0.15) if decel_activa else Color(0.45, 0.04, 0.04)
	draw_rect(Rect2(-hl, -hw * 0.78, 2.6, hw * 0.46), freno)
	draw_rect(Rect2(-hl, hw * 0.32, 2.6, hw * 0.46), freno)
	if decel_activa:
		draw_circle(Vector2(-hl - 1.0, -hw * 0.55), 5.0, Color(1.0, 0.2, 0.15, 0.30))
		draw_circle(Vector2(-hl - 1.0, hw * 0.55), 5.0, Color(1.0, 0.2, 0.15, 0.30))

	# Intermitentes (cambio de carril / giro) y balizas de emergencia (chocado)
	var naranja := Color(1.0, 0.55, 0.0)
	if chocado:
		draw_colored_polygon(_rrect(Rect2(-hl, -hw, L, W), 7.0), Color(0, 0, 0, 0.30))
		if parpadeo:
			for p in [Vector2(-hl + 3, -hw + 3), Vector2(hl - 3, -hw + 3), Vector2(-hl + 3, hw - 3), Vector2(hl - 3, hw - 3)]:
				draw_circle(p, 2.4, naranja)
				draw_circle(p, 6.0, Color(1.0, 0.55, 0.0, 0.35))
	elif senal != "" and parpadeo:
		var yl := -hw + 1.5 if senal == "izq" else hw - 1.5
		for xl in [hl - 3.0, -hl + 3.0]:
			draw_circle(Vector2(xl, yl), 2.5, naranja)
			draw_circle(Vector2(xl, yl), 6.0, Color(1.0, 0.55, 0.0, 0.35))


func _dibujar_auto(L: float, W: float, hl: float, hw: float) -> void:
	var cuerpo := _rrect(Rect2(-hl, -hw, L, W), 8.0)
	draw_colored_polygon(cuerpo, color)
	draw_colored_polygon(_rrect(Rect2(-hl + 3, -hw + 3, L - 6, W - 6), 6.0), color.lightened(0.10))
	# cabina
	var cabina := Rect2(-L * 0.27, -hw + 3.5, L * 0.42, W - 7.0)
	draw_colored_polygon(_rrect(cabina, 4.0), color.darkened(0.15))
	var vidrio := Color(0.60, 0.80, 0.95)
	draw_colored_polygon(PackedVector2Array([
		Vector2(L * 0.15, -hw + 4.5), Vector2(L * 0.31, -hw + 7.5),
		Vector2(L * 0.31, hw - 7.5), Vector2(L * 0.15, hw - 4.5)]), vidrio)
	draw_colored_polygon(PackedVector2Array([
		Vector2(-L * 0.27, -hw + 4.5), Vector2(-L * 0.35, -hw + 7.5),
		Vector2(-L * 0.35, hw - 7.5), Vector2(-L * 0.27, hw - 4.5)]), vidrio.darkened(0.12))
	draw_rect(Rect2(-L * 0.25, -hw + 5.0, L * 0.38, W - 10.0), color.lightened(0.22))
	draw_polyline(_cerrar(cuerpo), color.darkened(0.45), 1.4, true)


func _dibujar_camion(L: float, W: float, hl: float, hw: float) -> void:
	# caja de carga (atrás) y cabina (adelante)
	var caja := _rrect(Rect2(-hl, -hw, L * 0.68, W), 4.0)
	draw_colored_polygon(caja, Color(0.86, 0.87, 0.90))
	draw_polyline(_cerrar(caja), Color(0.45, 0.47, 0.52), 1.4, true)
	for i in range(1, 6):
		var xr := -hl + L * 0.68 * i / 6.0
		draw_line(Vector2(xr, -hw + 2), Vector2(xr, hw - 2), Color(0.70, 0.72, 0.77), 1.2)
	var cab := _rrect(Rect2(-hl + L * 0.69, -hw + 1.0, L * 0.31, W - 2.0), 6.0)
	draw_colored_polygon(cab, color)
	draw_colored_polygon(_rrect(Rect2(-hl + L * 0.72, -hw + 4.0, L * 0.12, W - 8.0), 3.0), color.lightened(0.18))
	draw_colored_polygon(PackedVector2Array([
		Vector2(hl - L * 0.14, -hw + 4.0), Vector2(hl - L * 0.04, -hw + 6.5),
		Vector2(hl - L * 0.04, hw - 6.5), Vector2(hl - L * 0.14, hw - 4.0)]), Color(0.60, 0.80, 0.95))
	draw_polyline(_cerrar(cab), color.darkened(0.45), 1.4, true)


func _dibujar_colectivo(L: float, W: float, hl: float, hw: float) -> void:
	var cuerpo := _rrect(Rect2(-hl, -hw, L, W), 9.0)
	draw_colored_polygon(cuerpo, color)
	draw_colored_polygon(_rrect(Rect2(-hl + 3, -hw + 3, L - 6, W - 6), 7.0), color.lightened(0.10))
	# ventanas del techo y aire acondicionado
	var vidrio := Color(0.60, 0.80, 0.95)
	for i in range(7):
		var xv := -hl + 10.0 + i * (L - 36.0) / 7.0
		draw_rect(Rect2(xv, -hw + 3.0, (L - 36.0) / 7.0 - 3.0, 5.0), vidrio)
		draw_rect(Rect2(xv, hw - 8.0, (L - 36.0) / 7.0 - 3.0, 5.0), vidrio)
	draw_rect(Rect2(-hl + 22.0, -hw * 0.30, L - 80.0, hw * 0.60), color.darkened(0.12))
	# parabrisas y luneta
	draw_colored_polygon(PackedVector2Array([
		Vector2(hl - 11.0, -hw + 4.0), Vector2(hl - 3.0, -hw + 7.0),
		Vector2(hl - 3.0, hw - 7.0), Vector2(hl - 11.0, hw - 4.0)]), vidrio)
	draw_rect(Rect2(-hl + 2.0, -hw + 6.0, 5.0, W - 12.0), vidrio.darkened(0.15))
	draw_polyline(_cerrar(cuerpo), color.darkened(0.45), 1.4, true)


func _dibujar_ambulancia(L: float, W: float, hl: float, hw: float, ahora: int) -> void:
	var cuerpo := _rrect(Rect2(-hl, -hw, L, W), 8.0)
	draw_colored_polygon(cuerpo, color)
	draw_rect(Rect2(-hl + 4.0, -hw + 2.0, L - 22.0, 3.0), Color(0.85, 0.12, 0.12))
	draw_rect(Rect2(-hl + 4.0, hw - 5.0, L - 22.0, 3.0), Color(0.85, 0.12, 0.12))
	# cruz roja en el techo
	draw_rect(Rect2(-hl * 0.45 - 3.0, -8.0, 6.0, 16.0), Color(0.85, 0.10, 0.10))
	draw_rect(Rect2(-hl * 0.45 - 8.0, -3.0, 16.0, 6.0), Color(0.85, 0.10, 0.10))
	# cabina y parabrisas
	draw_colored_polygon(PackedVector2Array([
		Vector2(hl - 15.0, -hw + 3.5), Vector2(hl - 3.0, -hw + 6.5),
		Vector2(hl - 3.0, hw - 6.5), Vector2(hl - 15.0, hw - 3.5)]), Color(0.60, 0.80, 0.95))
	# barra de balizas que alterna rojo / azul
	var alterna := (ahora / 140) % 2 == 0
	var rojo := Color(1.0, 0.2, 0.2)
	var azul := Color(0.25, 0.45, 1.0)
	var c1 := rojo if alterna else azul
	var c2 := azul if alterna else rojo
	draw_rect(Rect2(hl - 24.0, -hw + 2.0, 5.0, W - 4.0), Color(0.2, 0.2, 0.22))
	draw_circle(Vector2(hl - 21.5, -hw * 0.45), 3.2, c1)
	draw_circle(Vector2(hl - 21.5, hw * 0.45), 3.2, c2)
	draw_circle(Vector2(hl - 21.5, -hw * 0.45), 9.0, Color(c1.r, c1.g, c1.b, 0.32))
	draw_circle(Vector2(hl - 21.5, hw * 0.45), 9.0, Color(c2.r, c2.g, c2.b, 0.32))
	draw_polyline(_cerrar(cuerpo), Color(0.55, 0.55, 0.58), 1.4, true)
