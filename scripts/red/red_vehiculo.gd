class_name VehiculoRed
extends Node3D
## Vehículo que circula por la red de calles: sigue una ruta (lista de nodos), avanza por carriles y
## conectores (clase Camino) con el modelo IDM, respeta semáforos y reservas de cruce, y cambia de
## carril para poder hacer su próxima maniobra. La lógica trabaja en metros y segundos.
## Para que la cámara y el resto de la interfaz lo traten igual que a `Vehiculo`, expone `id`, `tipo`,
## `ancho` (largo en píxeles lógicos), `eliminar`, `seleccionado`, `primera_persona`, etc.

static var _siguiente_id: int = 0

# --- identidad ---
var id: int = 0
var tipo: String = "auto"
var color: Color = Color.WHITE
var ancho: float = 52.0              # largo en px lógicos (compatibilidad con la cámara)
var alto: float = 28.0
var largo: float = 3.5               # m
var anch: float = 1.9                # m
var prioridad: bool = false
var eliminar: bool = false
var seleccionado: bool = false
var primera_persona: bool = false

# --- movimiento ---
var camino: Camino = null            # carril o conector sobre el que va
var s: float = 0.0                   # posición del centro a lo largo del camino (m)
var v: float = 0.0                   # m/s
var v0_tipo: float = 14.0
var a_max: float = 2.0
var b_conf: float = 2.5
var lat: float = 0.0                 # desplazamiento lateral por cambio de carril (m, + hacia la derecha)
var acel: float = 0.0
var yaw: float = 0.0                 # rumbo suavizado (ángulo en el plano)
var parado_s: float = 0.0            # tiempo seguido casi detenido
var parado_total: float = 0.0        # tiempo total casi detenido

# --- ruta ---
var nodos: Array = []                # nodos de la ruta
var k: int = 0                       # índice del nodo en que termina el camino actual (o por el que se cruza)
var concedido: bool = false          # tiene permiso para cruzar el conector `plan`
var plan: Camino = null              # conector que usará en el próximo nodo
var liberar: Camino = null           # conector que aún ocupa con la parte trasera
var espera_linea: float = 0.0
var t_cambio: float = 0.0
var senal: String = ""
var edad: float = 0.0
var distancia_recorrida: float = 0.0

# --- sucesos ---
var chocado: bool = false
var t_choque: float = 0.0            # segundos que faltan para que llegue la grúa
var distraido: float = 0.0           # segundos que no mira al vehículo de adelante
var imprudente: String = ""          # "", "semaforo" (cruza en rojo) o "giro" (gira sin esperar)
var cede: bool = false               # se aparta para dejar pasar a una ambulancia
var distraccion_reciente: float = 0.0   # s desde que dejó de estar distraído (para atribuir el choque)
var cede_antes: bool = false
var cede_mag: float = 1.05          # cuánto se corre (m)
var cede_lado: int = 0              # +1 derecha, -1 izquierda
var vlat: float = 0.0               # velocidad lateral (m/s)
var lat_obj: float = 0.0             # desplazamiento lateral al que tiende
var causa_choque: String = ""

# --- visual ---
var _cuerpo: MeshInstance3D = null
var _m_faros: MeshInstance3D = null
var _m_frenos: MeshInstance3D = null
var _m_int_izq: MeshInstance3D = null
var _m_int_der: MeshInstance3D = null
var _foco: SpotLight3D = null
var _anillo: MeshInstance3D = null
var _ojos: Vector3 = Vector3.ZERO
var _freno_visible: int = -1
var _int_estado: int = -1
var _anillo_visible: int = -1
var _balizas: Array[MeshInstance3D] = []
var _onda: MeshInstance3D = null
var _baliza_estado: int = -1


func _init(nombre_tipo: String = "") -> void:
	VehiculoRed._siguiente_id += 1
	id = VehiculoRed._siguiente_id
	if nombre_tipo == "":
		var candidatos: Array = []
		for t in Ajustes.TIPOS:
			if Ajustes.TIPOS[t]["aparece_solo"]:
				candidatos.append(t)
		nombre_tipo = candidatos[randi() % candidatos.size()]
	var d: Dictionary = Ajustes.TIPOS[nombre_tipo]
	tipo = nombre_tipo
	color = d["color"]
	ancho = d["ancho"]
	alto = d["alto"]
	largo = Vista3D.m(ancho)
	anch = Vista3D.m(alto)
	prioridad = d["prioridad"]
	var px_a_ms := float(Ajustes.FPS) / Ajustes.PX_POR_METRO
	v0_tipo = randf_range(d["vmin"], d["vmax"]) * px_a_ms
	match tipo:
		"camion":
			a_max = 1.0
			b_conf = 2.0
		"colectivo":
			a_max = 1.2
			b_conf = 2.2
		_:
			a_max = 2.0
			b_conf = 2.6
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT


func en_pantalla() -> bool:
	return camino != null and not eliminar


func centro() -> Vector2:
	return posicion_plano()


func posicion_plano() -> Vector2:
	if camino == null:
		return Vector2.ZERO
	var p := camino.punto(s)
	if absf(lat) > 0.001:
		var t := camino.tangente(s)
		p += Vector2(-t.y, t.x) * lat
	return p


func velocidad_deseada() -> float:
	var lim := minf(v0_tipo, camino.vmax if camino != null else 14.0)
	if Ajustes.clima == "lluvia":
		lim *= Ajustes.idm_f_vel_lluvia
	return lim


# --------------------------------------------------
# Visual (los modelos y materiales son los mismos de Vehiculo)
# --------------------------------------------------
func _pieza(malla: Mesh, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = malla
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _ready() -> void:
	Vehiculo._preparar_materiales()
	_cuerpo = MeshInstance3D.new()
	add_child(_cuerpo)
	_m_faros = _pieza(null, Vehiculo._mat_faro)
	_m_frenos = _pieza(null, Vehiculo._mat_freno_off)
	_m_int_izq = _pieza(null, Vehiculo._mat_intermitente)
	_m_int_der = _pieza(null, Vehiculo._mat_intermitente)
	_m_int_izq.visible = false
	_m_int_der.visible = false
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
	var toro := TorusMesh.new()
	toro.inner_radius = 0.92
	toro.outer_radius = 1.0
	toro.rings = 28
	toro.ring_segments = 6
	_anillo = _pieza(toro, Vehiculo._mat_anillo)
	_anillo.position.y = 0.06
	_anillo.visible = false
	var m := ModelosVehiculo.obtener(tipo)
	_cuerpo.mesh = m["cuerpo"]
	_m_faros.mesh = m["faros"]
	_m_frenos.mesh = m["frenos"]
	_m_int_izq.mesh = m["int_izq"]
	_m_int_der.mesh = m["int_der"]
	_ojos = m["ojos"]
	_foco.position = m["faro_pos"]
	_anillo.scale = Vector3(float(m["largo"]) * 0.75, 1.0, float(m["largo"]) * 0.75)
	if m.has("balizas"):
		for i in range(2):
			var caja := BoxMesh.new()
			caja.size = Vector3(0.32, 0.18, 0.5)
			var b := _pieza(caja, Vehiculo._mat_baliza_roja if i == 0 else Vehiculo._mat_baliza_azul)
			b.position = m["balizas"][i]
			_balizas.append(b)
		var toro2 := TorusMesh.new()
		toro2.inner_radius = 0.985
		toro2.outer_radius = 1.0
		toro2.rings = 64
		toro2.ring_segments = 4
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(1.0, 0.25, 0.25, 0.4)
		_onda = _pieza(toro2, mat)
		_onda.position.y = 0.1
	actualizar_luces()
	sincronizar()


func posicion_ojos() -> Vector3:
	return _ojos


func actualizar_luces() -> void:
	if _foco != null:
		_foco.visible = Ajustes.noche or Ajustes.clima == "lluvia"


func sincronizar() -> void:
	## Copia la pose lógica al nodo 3D.
	if camino == null:
		return
	var p := posicion_plano()
	position = Vector3(p.x, 0.0, p.y)
	rotation.y = -yaw
	if _cuerpo == null:
		return
	var ahora := Time.get_ticks_msec()
	var parpadeo := (ahora / 220) % 2 == 0
	if _m_faros.visible == primera_persona:
		_m_faros.visible = not primera_persona
		_m_frenos.visible = not primera_persona
		_int_estado = -1
	var f := 1 if acel < -0.6 or (v < 0.3 and parado_s > 0.0) else 0
	if f != _freno_visible:
		_freno_visible = f
		_m_frenos.material_override = Vehiculo._mat_freno_on if f == 1 else Vehiculo._mat_freno_off
	var est := 0
	if chocado and parpadeo:
		est = 3                                   # balizas de emergencia
	elif senal == "izq" and parpadeo:
		est = 1
	elif senal == "der" and parpadeo:
		est = 2
	if primera_persona:
		est = 0
	if est != _int_estado:
		_int_estado = est
		_m_int_izq.visible = est == 1 or est == 3
		_m_int_der.visible = est == 2 or est == 3
	if prioridad and not chocado and not _balizas.is_empty():
		var alterna := (ahora / 140) % 2 == 0
		var be := 1 if alterna else 2
		if be != _baliza_estado:
			_baliza_estado = be
			_balizas[0].visible = alterna
			_balizas[1].visible = not alterna
		var fase := float(ahora % 1400) / 1400.0
		var radio := 0.8 + 22.0 * fase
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
