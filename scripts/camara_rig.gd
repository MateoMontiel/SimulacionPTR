class_name CamaraRig
extends Node3D
## Cámara 3D con cuatro modos:
##   ORBITAL    : gira alrededor de la intersección (botón derecho), se acerca con la rueda y se
##                desplaza con el botón central
##   CENITAL    : vista desde arriba, como la versión 2D
##   SEGUIR     : persigue al vehículo elegido (clic sobre un vehículo, o Tab)
##   CONDUCTOR  : primera persona, desde el asiento del conductor
## Todos los cambios de modo y de vehículo se suavizan.

signal cambio(texto: String)

enum Modo { ORBITAL, CENITAL, SEGUIR, CONDUCTOR }
const NOMBRES: Array[String] = ["Orbital", "Cenital", "Siguiendo", "Conductor"]

var camara: Camera3D
var sim                                # Simulacion o SimulacionRed: sólo se usa `sim.vehiculos`
var centro_fijo: Variant = null        # si se asigna, es el punto que centra la cámara (red de calles)
var limite_desplazar: Vector2 = Vector2(70.0, 50.0)
var modo: int = Modo.ORBITAL
var seleccion: Node3D = null

var foco: Vector3 = Vector3.ZERO
var yaw: float = deg_to_rad(20.0)
var pitch: float = deg_to_rad(42.0)
var distancia: float = 62.0
var distancia_cenital: float = 66.0
var distancia_cenital_max: float = 200.0
var yaw_seg: float = 0.0
var pitch_seg: float = deg_to_rad(20.0)
var dist_seg: float = 15.0
var mirar_yaw: float = 0.0
var mirar_pitch: float = 0.0
var _suavidad: float = 6.0


func _init() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camara = Camera3D.new()
	camara.fov = 45.0
	camara.near = 0.15
	camara.far = 900.0
	camara.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(camara)


func _ready() -> void:
	centrar()
	camara.global_transform = _objetivo_transform()
	camara.make_current()


func centrar() -> void:
	foco = _centro()
	yaw = deg_to_rad(20.0)
	pitch = deg_to_rad(42.0)
	distancia = 62.0
	distancia_cenital = 66.0
	yaw_seg = 0.0
	dist_seg = 15.0
	mirar_yaw = 0.0
	mirar_pitch = 0.0


# --------------------------------------------------
# Modos y selección de vehículo
# --------------------------------------------------
func _centro() -> Vector3:
	return centro_fijo if centro_fijo != null else Vista3D.centro_mundo()


func poner_modo(nuevo: int) -> void:
	if (nuevo == Modo.SEGUIR or nuevo == Modo.CONDUCTOR) and not _valido(seleccion):
		elegir_vehiculo(true)
		if not _valido(seleccion):
			cambio.emit("No hay vehículos para seguir")
			return
	modo = nuevo
	_suavidad = 3.0
	mirar_yaw = 0.0
	mirar_pitch = 0.0
	_emitir()


func siguiente_modo() -> void:
	poner_modo((modo + 1) % NOMBRES.size())


func _valido(v: Variant) -> bool:
	## Sin tipo declarado a propósito: el vehículo seguido puede haber sido liberado y un parámetro
	## tipado rechazaría el objeto antes de poder comprobarlo.
	return v != null and is_instance_valid(v) and not v.eliminar


func _emitir() -> void:
	var texto: String = NOMBRES[modo]
	if (modo == Modo.SEGUIR or modo == Modo.CONDUCTOR) and _valido(seleccion):
		texto += ": %s #%d" % [seleccion.tipo, seleccion.id]
	cambio.emit(texto)


func elegir_vehiculo(siguiente: bool) -> void:
	## Pasa al siguiente vehículo visible (por orden de aparición). Prioriza la ambulancia.
	var candidatos: Array = []
	for v in sim.vehiculos:
		if not v.eliminar and v.en_pantalla():
			candidatos.append(v)
	if candidatos.is_empty():
		return
	candidatos.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.id < b.id)
	var idx := -1
	if _valido(seleccion):
		idx = candidatos.find(seleccion)
	var nuevo: Node3D = candidatos[(idx + 1) % candidatos.size()] if siguiente else candidatos[(idx - 1 + candidatos.size()) % candidatos.size()]
	_seleccionar(nuevo)


func _seleccionar(v: Node3D) -> void:
	if _valido(seleccion):
		seleccion.seleccionado = false
		seleccion.primera_persona = false
	seleccion = v
	if v != null:
		v.seleccionado = true
	_emitir()


func elegir_por_rayo(pos_pantalla: Vector2) -> bool:
	## Elige el vehículo sobre el que se hizo clic (prueba rayo-esfera contra cada vehículo).
	var origen := camara.project_ray_origin(pos_pantalla)
	var dir := camara.project_ray_normal(pos_pantalla)
	var mejor: Node3D = null
	var mejor_t := 1e18
	for v in sim.vehiculos:
		if v.eliminar:
			continue
		var centro: Vector3 = v.global_position + Vector3(0, 1.0, 0)
		var radio: float = Vista3D.m(v.ancho) * 0.55 + 0.4
		var oc: Vector3 = centro - origen
		var t: float = oc.dot(dir)
		if t < 0.0:
			continue
		var dist2: float = oc.length_squared() - t * t
		if dist2 <= radio * radio and t < mejor_t:
			mejor_t = t
			mejor = v
	if mejor == null:
		return false
	_seleccionar(mejor)
	if modo == Modo.ORBITAL or modo == Modo.CENITAL:
		poner_modo(Modo.SEGUIR)
	return true


# --------------------------------------------------
# Entrada (la reenvía main)
# --------------------------------------------------
func rueda(acercar: bool) -> void:
	var f := 0.9 if acercar else 1.1
	if modo == Modo.ORBITAL:
		distancia = clampf(distancia * f, 6.0, 170.0)
	elif modo == Modo.CENITAL:
		distancia_cenital = clampf(distancia_cenital * f, 10.0, distancia_cenital_max)
	elif modo == Modo.SEGUIR:
		dist_seg = clampf(dist_seg * f, 5.0, 45.0)


func girar(rel: Vector2) -> void:
	if modo == Modo.ORBITAL:
		yaw -= rel.x * 0.005
		pitch = clampf(pitch + rel.y * 0.005, deg_to_rad(8.0), deg_to_rad(86.0))
	elif modo == Modo.CENITAL:
		yaw -= rel.x * 0.005
	elif modo == Modo.SEGUIR:
		yaw_seg -= rel.x * 0.005
		pitch_seg = clampf(pitch_seg + rel.y * 0.004, deg_to_rad(4.0), deg_to_rad(70.0))
	elif modo == Modo.CONDUCTOR:
		mirar_yaw = clampf(mirar_yaw - rel.x * 0.004, -PI * 0.7, PI * 0.7)
		mirar_pitch = clampf(mirar_pitch - rel.y * 0.004, -0.5, 0.6)


func desplazar(rel: Vector2) -> void:
	if modo != Modo.ORBITAL and modo != Modo.CENITAL:
		return
	var d := distancia if modo == Modo.ORBITAL else distancia_cenital
	var derecha := Vector3(cos(yaw), 0.0, -sin(yaw))
	var adelante := Vector3(-sin(yaw), 0.0, -cos(yaw))
	foco -= derecha * rel.x * d * 0.0016
	foco += adelante * rel.y * d * 0.0016
	var ct := _centro()
	foco.x = clampf(foco.x, ct.x - limite_desplazar.x, ct.x + limite_desplazar.x)
	foco.z = clampf(foco.z, ct.z - limite_desplazar.y, ct.z + limite_desplazar.y)


# --------------------------------------------------
# Cálculo de la cámara
# --------------------------------------------------
func _mirar_desde(pos: Vector3, objetivo: Vector3, arriba: Vector3 = Vector3.UP) -> Transform3D:
	var t := Transform3D(Basis.IDENTITY, pos)
	return t.looking_at(objetivo, arriba)


func _objetivo_transform() -> Transform3D:
	if (modo == Modo.SEGUIR or modo == Modo.CONDUCTOR) and not _valido(seleccion):
		modo = Modo.ORBITAL
		_emitir()
	match modo:
		Modo.CENITAL:
			var p := deg_to_rad(88.5)
			var off := Vector3(sin(yaw) * cos(p), sin(p), cos(yaw) * cos(p)) * distancia_cenital
			return _mirar_desde(foco + off, foco, Vector3(-sin(yaw), 0, -cos(yaw)))
		Modo.SEGUIR:
			var t := seleccion.get_global_transform_interpolated()
			var adelante := (t.basis * Vector3.RIGHT)
			adelante.y = 0.0
			adelante = adelante.normalized().rotated(Vector3.UP, yaw_seg)
			var pos := t.origin - adelante * dist_seg + Vector3(0, 1.5 + dist_seg * sin(pitch_seg), 0)
			var mira := t.origin + Vector3(0, 1.2, 0) + adelante * 3.0
			return _mirar_desde(pos, mira)
		Modo.CONDUCTOR:
			var t2 := seleccion.get_global_transform_interpolated()
			var pos2: Vector3 = t2.origin + t2.basis * seleccion.posicion_ojos()
			var fwd := (t2.basis * Vector3.RIGHT).normalized()
			fwd = fwd.rotated(Vector3.UP, mirar_yaw)
			var derecha := fwd.cross(Vector3.UP).normalized()
			fwd = fwd.rotated(derecha, mirar_pitch)
			return _mirar_desde(pos2, pos2 + fwd * 10.0)
		_:
			var off2 := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * distancia
			return _mirar_desde(foco + off2, foco)


func _process(delta: float) -> void:
	var destino := _objetivo_transform()
	if _valido(seleccion):
		seleccion.primera_persona = modo == Modo.CONDUCTOR
	# la suavidad vuelve a su valor normal después de un cambio de modo
	var normal := 14.0 if modo == Modo.CONDUCTOR else (9.0 if modo == Modo.SEGUIR else 12.0)
	_suavidad = lerpf(_suavidad, normal, clampf(delta * 1.5, 0.0, 1.0))
	camara.global_transform = camara.global_transform.interpolate_with(destino, clampf(delta * _suavidad, 0.0, 1.0))
	camara.fov = lerpf(camara.fov, 72.0 if modo == Modo.CONDUCTOR else 45.0, clampf(delta * 5.0, 0.0, 1.0))
