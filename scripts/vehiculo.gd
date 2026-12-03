class_name Vehiculo
extends Node3D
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

# --- Representación 3D (ver el final del archivo) ---
var seleccionado: bool = false          # la cámara lo está siguiendo
var primera_persona: bool = false       # la cámara está dentro de este vehículo (se ocultan sus luces)
var _cuerpo: MeshInstance3D = null
var _m_faros: MeshInstance3D = null
var _m_frenos: MeshInstance3D = null
var _m_int_izq: MeshInstance3D = null
var _m_int_der: MeshInstance3D = null
var _balizas: Array[MeshInstance3D] = []
var _foco: SpotLight3D = null
var _onda: MeshInstance3D = null
var _anillo: MeshInstance3D = null
var _tipo_modelo: String = ""
var _ojos: Vector3 = Vector3.ZERO
var _freno_visible: int = -1
var _int_estado: int = -1
var _baliza_estado: int = -1
var _anillo_visible: int = -1
static var reloj_ms: int = 0           # lo actualiza la simulación una vez por cuadro


func _init(px: float = 0.0, py: float = 0.0, dir: int = 0, carril: int = 0, tipo_nombre: String = "") -> void:
	Vehiculo._siguiente_id += 1
	id = Vehiculo._siguiente_id
	direccion = dir
	carril_actual = carril
	carril_target = carril
	_configurar_tipo(tipo_nombre)

	velocidad = velocidad_base_max
	velocidad_anterior = velocidad

	propenso_rojo = randf() < Ajustes.c_prob_rojo
	_reiniciar_estado()          # puede cambiar el carril (giro obligatorio): va antes de ubicarlo

	# Posicionar correctamente el vehículo en su carril sin teletransportación
	if Entorno.es_horizontal(direccion):
		x = px
		y = obtener_coordenadas_carril(direccion, carril_actual)
	else:
		x = obtener_coordenadas_carril(direccion, carril_actual)
		y = py
	y_inicio = y
	x_inicio = x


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
	## Decide si el vehículo girará en la intersección. Sólo se gira desde el carril adecuado y hacia
	## un brazo que exista. Si no hay salida recta (brazo terminal de una "T") el giro es obligatorio
	## y el vehículo se pasa al carril de la vuelta que le toca.
	giro = ""
	var n := Entorno.carriles(direccion)
	if carril_actual >= n:
		carril_actual = n - 1
		carril_target = carril_actual
	var opciones := Entorno.maniobras_en_carril(direccion, carril_actual)
	if not Entorno.puede_recto(direccion):
		# giro obligatorio: se elige entre las vueltas que admite su carril
		var vueltas: Array[String] = []
		for o in opciones:
			if o != "recto":
				vueltas.append(o)
		if vueltas.is_empty():
			return
		giro = vueltas[randi() % vueltas.size()]
		return
	if prioridad or not Ajustes.giros_activados:
		return
	if "derecha" in opciones and randf() < minf(0.9, Ajustes.g_prob_der * n):
		giro = "derecha"
	elif "izquierda" in opciones and randf() < minf(0.9, Ajustes.g_prob_izq * n):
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
		direccion = Entorno.elegir_direccion_entrada()      # entra por el brazo que toque según los caudales
	carril_actual = randi() % Entorno.carriles(direccion)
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
			- Entorno.progreso(direccion, c.x, c.y) - Entorno.semi_cruce(direccion))


func _dist_linea_parada() -> float:
	## Distancia del paragolpes delantero a la línea de parada (negativa si ya la cruzó).
	var D := Entorno.dist_parada(direccion)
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
	var n := Entorno.carriles(direccion)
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
	var libre_necesario := (dist_linea + Entorno.MARGEN_PARADA + 2.0 * Entorno.semi_cruce(direccion)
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
		var r2: Vector2 = p.pos - f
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
		if faltante > -Entorno.semi_cruce(a.direccion) - 30.0 and faltante < Ajustes.amb_radio:
			return true
	return false


# ------------------------------------------------------
# Giros
# ------------------------------------------------------
func _senal_de_giro() -> String:
	return "izq" if giro == "izquierda" else "der"


func _carril_salida() -> int:
	return Entorno.carriles(_destino_giro()) - 1 if giro == "derecha" else 0


func _destino_giro() -> int:
	return Entorno.GIRO_DERECHA[direccion] if giro == "derecha" else Entorno.GIRO_IZQUIERDA[direccion]


func _puntos_giro() -> Array:
	## Puntos de control (inicio, control, fin) de la curva de Bézier, en coordenadas de centro.
	var dest := _destino_giro()
	var m_ent := Entorno.semi_cruce(direccion)      # medio cruce a lo largo del avance
	var m_sal := Entorno.semi_cruce(dest)           # medio cruce a lo largo de la salida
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
		var borde := cx0 - m_ent if direccion == Entorno.DERECHA else cx0 + m_ent
		p0 = Vector2(borde - ext * sgn, ce)
		p1 = Vector2(cs, ce)
		var borde_s := cy0 + m_sal if dest == Entorno.ABAJO else cy0 - m_sal
		var sgn_s := 1.0 if dest == Entorno.ABAJO else -1.0
		p2 = Vector2(cs, borde_s + ext * sgn_s)
	else:
		var borde2 := cy0 - m_ent if direccion == Entorno.ABAJO else cy0 + m_ent
		p0 = Vector2(ce, borde2 - ext * sgn)
		p1 = Vector2(ce, cs)
		var borde_s2 := cx0 + m_sal if dest == Entorno.DERECHA else cx0 - m_sal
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
			var a_lo_largo: float = p.pos.x if (cruce == "N" or cruce == "S") else p.pos.y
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
	return d > -(2.0 * Entorno.semi_cruce(direccion) + 80.0) and d < 140.0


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

	if not Ajustes.giros_activados and giro != "" and not girando and Entorno.puede_recto(direccion):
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
# Representación 3D
# ------------------------------------------------------
static var _mat_faro: StandardMaterial3D = null
static var _mat_freno_on: StandardMaterial3D = null
static var _mat_freno_off: StandardMaterial3D = null
static var _mat_intermitente: StandardMaterial3D = null
static var _mat_baliza_roja: StandardMaterial3D = null
static var _mat_baliza_azul: StandardMaterial3D = null
static var _mat_anillo: StandardMaterial3D = null


static func _emisivo(albedo: Color, emision: Color, energia: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	m.emission_enabled = true
	m.emission = emision
	m.emission_energy_multiplier = energia
	m.roughness = 0.3
	return m


static func _preparar_materiales() -> void:
	if _mat_faro != null:
		return
	_mat_faro = _emisivo(Color(1.0, 0.97, 0.85), Color(1.0, 0.95, 0.80), 0.6)
	_mat_freno_on = _emisivo(Color(1.0, 0.15, 0.12), Color(1.0, 0.1, 0.08), 3.0)
	_mat_freno_off = _emisivo(Color(0.40, 0.05, 0.05), Color(0.5, 0.04, 0.04), 0.25)
	_mat_intermitente = _emisivo(Color(1.0, 0.6, 0.05), Color(1.0, 0.55, 0.0), 4.0)
	_mat_baliza_roja = _emisivo(Color(1.0, 0.2, 0.2), Color(1.0, 0.1, 0.1), 5.0)
	_mat_baliza_azul = _emisivo(Color(0.25, 0.45, 1.0), Color(0.15, 0.35, 1.0), 5.0)
	_mat_anillo = _emisivo(Color(1.0, 0.85, 0.1), Color(1.0, 0.8, 0.0), 2.0)


static func ajustar_materiales_ambiente() -> void:
	## Los faros brillan más cuando hace falta (de noche o con lluvia).
	_preparar_materiales()
	_mat_faro.emission_energy_multiplier = 3.5 if (Ajustes.noche or Ajustes.clima == "lluvia") else 0.6


func _pieza(malla: Mesh, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = malla
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _ready() -> void:
	_preparar_materiales()
	_cuerpo = MeshInstance3D.new()
	add_child(_cuerpo)
	_m_faros = _pieza(null, _mat_faro)
	_m_frenos = _pieza(null, _mat_freno_off)
	_m_int_izq = _pieza(null, _mat_intermitente)
	_m_int_der = _pieza(null, _mat_intermitente)
	_m_int_izq.visible = false
	_m_int_der.visible = false

	# Faros: foco que apunta hacia adelante (sólo se enciende de noche o con lluvia)
	_foco = SpotLight3D.new()
	_foco.rotation = Vector3(deg_to_rad(-7.0), -PI / 2.0, 0.0)
	_foco.spot_range = 30.0
	_foco.spot_angle = 34.0
	_foco.spot_attenuation = 0.7
	_foco.light_energy = 7.0
	_foco.light_color = Color(1.0, 0.95, 0.82)
	_foco.shadow_enabled = false
	_foco.visible = false
	add_child(_foco)

	# Anillo amarillo bajo el vehículo que sigue la cámara
	var toro := TorusMesh.new()
	toro.inner_radius = 0.92
	toro.outer_radius = 1.0
	toro.rings = 28
	toro.ring_segments = 6
	_anillo = _pieza(toro, _mat_anillo)
	_anillo.position.y = 0.06
	_anillo.visible = false

	actualizar_modelo()
	actualizar_luces()
	sincronizar()


func actualizar_modelo() -> void:
	## Usa el modelo 3D del tipo actual (un vehículo reciclado puede cambiar de tipo).
	if _cuerpo == null or _tipo_modelo == tipo:
		return
	_tipo_modelo = tipo
	var m := ModelosVehiculo.obtener(tipo)
	_cuerpo.mesh = m["cuerpo"]
	_m_faros.mesh = m["faros"]
	_m_frenos.mesh = m["frenos"]
	_m_int_izq.mesh = m["int_izq"]
	_m_int_der.mesh = m["int_der"]
	_ojos = m["ojos"]
	_foco.position = m["faro_pos"]
	var largo: float = m["largo"]
	_anillo.scale = Vector3(largo * 0.75, 1.0, largo * 0.75)
	for b in _balizas:
		b.queue_free()
	_balizas.clear()
	if m.has("balizas"):
		for i in range(2):
			var caja := BoxMesh.new()
			caja.size = Vector3(0.32, 0.18, 0.5)
			var b := _pieza(caja, _mat_baliza_roja if i == 0 else _mat_baliza_azul)
			b.position = m["balizas"][i]
			_balizas.append(b)
		if _onda == null:
			var toro := TorusMesh.new()
			toro.inner_radius = 0.985
			toro.outer_radius = 1.0
			toro.rings = 64
			toro.ring_segments = 4
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.albedo_color = Color(1.0, 0.25, 0.25, 0.4)
			_onda = _pieza(toro, mat)
			_onda.position.y = 0.1
	elif _onda != null:
		_onda.queue_free()
		_onda = null


func posicion_ojos() -> Vector3:
	## Posición del conductor (marco local) para la cámara en primera persona.
	return _ojos


func actualizar_luces() -> void:
	## Los faros se encienden de noche y con lluvia (se llama cuando cambia alguna de las dos).
	if _foco != null:
		_foco.visible = (Ajustes.noche or Ajustes.clima == "lluvia") and not chocado


func sincronizar() -> void:
	## Copia la pose lógica al nodo 3D (posición y rumbo) y actualiza luces e intermitentes.
	position = Vista3D.p3v(centro())
	rotation.y = -(angulo if girando else Entorno.ANGULO_DIR[direccion])
	if _cuerpo == null:
		return
	actualizar_modelo()
	var ahora := reloj_ms
	var parpadeo := (ahora / 220) % 2 == 0
	if _m_faros.visible == primera_persona:
		_m_faros.visible = not primera_persona
		_m_frenos.visible = not primera_persona
		_int_estado = -1
	# Sólo se tocan los nodos cuando algo cambió (cada asignación cuesta aunque el valor sea el mismo)
	var f := 1 if decel_activa else 0
	if f != _freno_visible:
		_freno_visible = f
		_m_frenos.material_override = _mat_freno_on if decel_activa else _mat_freno_off
	var est := 0
	if chocado:
		est = 3 if parpadeo else 0
	elif senal == "izq" and parpadeo:
		est = 1
	elif senal == "der" and parpadeo:
		est = 2
	if primera_persona:
		est = 0                       # desde adentro no se ven los intermitentes propios
	if est != _int_estado:
		_int_estado = est
		_m_int_izq.visible = est == 1 or est == 3
		_m_int_der.visible = est == 2 or est == 3
	if prioridad and not chocado:
		var alterna := (ahora / 140) % 2 == 0
		var be := 1 if alterna else 2
		if be != _baliza_estado:
			_baliza_estado = be
			_balizas[0].visible = alterna
			_balizas[1].visible = not alterna
		var fase := float(ahora % 1400) / 1400.0
		var radio := Vista3D.m(12.0 + Ajustes.amb_radio * fase)
		_onda.scale = Vector3(radio, 0.04, radio)
		(_onda.material_override as StandardMaterial3D).albedo_color.a = 0.45 * (1.0 - fase)
		_onda.visible = true
	elif _onda != null:
		_onda.visible = false
		if _baliza_estado != 0:
			_baliza_estado = 0
			for b in _balizas:
				b.visible = false
	var sel := 1 if seleccionado else 0
	if sel != _anillo_visible:
		_anillo_visible = sel
		_anillo.visible = seleccionado


func reiniciar_interpolacion() -> void:
	sincronizar()
	reset_physics_interpolation()
