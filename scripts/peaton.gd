class_name Peaton
extends Node3D
## Peatón que cruza por una de las cuatro sendas ("O", "E", "N", "S").
## Espera en la vereda hasta que su fase del semáforo está en verde y no hay vehículos en movimiento
## sobre la senda; los vehículos lo tratan como obstáculo y frenan.
##
## La lógica trabaja en el plano (px) con `pos`; el nodo 3D sólo lo representa.

const CRUCES_NOMBRES: Array[String] = ["O", "E", "N", "S"]
const COLORES_ROPA: Array[Color] = [
	Color(0.86, 0.31, 0.31), Color(0.31, 0.55, 0.90), Color(0.94, 0.75, 0.24), Color(0.63, 0.39, 0.78),
	Color(0.31, 0.75, 0.55), Color(0.92, 0.92, 0.92), Color(0.90, 0.51, 0.24),
]

var cruce: String = "N"
var estado: String = "esperando"     # "esperando" -> "cruzando" -> "fin"
var velocidad: float = 1.0
var espera: int = 0
var inicio: Vector2 = Vector2.ZERO
var fin: Vector2 = Vector2.ZERO
var pos: Vector2 = Vector2.ZERO
var rumbo: float = 0.0
var rect_cruce: Rect2 = Rect2()
var _ropa: Color = Color.WHITE
var _fase: float = 0.0
var _pierna_i: Node3D = null
var _pierna_d: Node3D = null
static var _materiales: Dictionary = {}


static func senal_peaton(nombre_cruce: String, semaforo: Semaforo) -> bool:
	## Los peatones cruzan una calle mientras el tránsito de esa calle tiene luz roja.
	##  - sendas "O" y "E" cruzan la calle horizontal -> caminan con el semáforo horizontal en rojo
	##  - sendas "N" y "S" cruzan la calle vertical   -> caminan con el semáforo vertical en rojo
	if nombre_cruce == "O" or nombre_cruce == "E":
		return semaforo.horizontal == "rojo"
	return semaforo.vertical == "rojo"


func _init(nombre_cruce: String = "", sentido: int = 1) -> void:
	_ropa = COLORES_ROPA[randi() % COLORES_ROPA.size()]
	_fase = randf() * TAU
	if nombre_cruce == "":
		return                      # lo arma una subclase (PeatonRed)
	cruce = nombre_cruce
	velocidad = Ajustes.p_vel * randf_range(0.85, 1.15)

	var r := Entorno.rect_cruce(nombre_cruce)
	var carril := randf_range(-11.0, 11.0)       # posición dentro del ancho de la senda
	if nombre_cruce == "O" or nombre_cruce == "E":   # camina de norte a sur (o al revés)
		var px := r.get_center().x + carril
		var y0 := r.position.y - 14.0
		var y1 := r.end.y + 14.0
		inicio = Vector2(px, y0 if sentido > 0 else y1)
		fin = Vector2(px, y1 if sentido > 0 else y0)
	else:                                            # camina de oeste a este (o al revés)
		var py := r.get_center().y + carril
		var x0 := r.position.x - 14.0
		var x1 := r.end.x + 14.0
		inicio = Vector2(x0 if sentido > 0 else x1, py)
		fin = Vector2(x1 if sentido > 0 else x0, py)
	pos = inicio
	rumbo = (fin - inicio).angle()
	rect_cruce = r


func frames_para_cruzar() -> float:
	return inicio.distance_to(fin) / maxf(0.1, velocidad)


func actualizar(semaforo: Semaforo, vehiculos: Array) -> void:
	if estado == "esperando":
		espera += 1
		var tiempo_ok := semaforo.timer >= 0.6 * frames_para_cruzar()
		if senal_peaton(cruce, semaforo) and tiempo_ok and not _vehiculo_en_cruce(vehiculos):
			estado = "cruzando"
	elif estado == "cruzando":
		var d := fin - pos
		var dist := d.length()
		if dist <= velocidad:
			pos = fin
			estado = "fin"
		else:
			pos += d / dist * velocidad
		_fase += 0.22


func _vehiculo_en_cruce(vehiculos: Array) -> bool:
	for v: Vehiculo in vehiculos:
		if v.velocidad > 0.3 and not v.eliminar and v.obtener_rect().intersects(rect_cruce):
			return true
	return false


# --------------------------------------------------
# Representación 3D
# --------------------------------------------------
static func _material(color: Color) -> StandardMaterial3D:
	var clave := color.to_html()
	if not _materiales.has(clave):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = 0.8
		_materiales[clave] = m
	return _materiales[clave]


func _parte(malla: Mesh, color: Color, posicion: Vector3, padre: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = malla
	mi.material_override = _material(color)
	mi.position = posicion
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF      # los peatones son chicos: no vale la pena su sombra
	(padre if padre != null else self).add_child(mi)
	return mi


func _ready() -> void:
	var torso := CapsuleMesh.new()
	torso.radius = 0.23
	torso.height = 0.82
	torso.radial_segments = 8
	torso.rings = 3
	_parte(torso, _ropa, Vector3(0, 1.18, 0))
	var cabeza := SphereMesh.new()
	cabeza.radius = 0.13
	cabeza.height = 0.26
	cabeza.radial_segments = 8
	cabeza.rings = 4
	_parte(cabeza, Color(0.93, 0.78, 0.64), Vector3(0.02, 1.74, 0))
	_parte(cabeza, Color(0.22, 0.15, 0.10), Vector3(-0.03, 1.78, 0)).scale = Vector3(1.05, 0.8, 1.05)
	# piernas: el nodo pivote está en la cadera y la malla cuelga de él
	var pierna := CapsuleMesh.new()
	pierna.radius = 0.09
	pierna.height = 0.78
	pierna.radial_segments = 6
	pierna.rings = 2
	_pierna_i = Node3D.new()
	_pierna_i.position = Vector3(0, 0.78, -0.12)
	add_child(_pierna_i)
	_parte(pierna, Color(0.15, 0.17, 0.25), Vector3(0, -0.36, 0), _pierna_i)
	_pierna_d = Node3D.new()
	_pierna_d.position = Vector3(0, 0.78, 0.12)
	add_child(_pierna_d)
	_parte(pierna, Color(0.15, 0.17, 0.25), Vector3(0, -0.36, 0), _pierna_d)
	sincronizar()


func sincronizar() -> void:
	position = Vista3D.p3v(pos)
	rotation.y = -rumbo
	if _pierna_i != null:
		var paso := sin(_fase) * 0.55 if estado == "cruzando" else 0.0
		_pierna_i.rotation.z = paso
		_pierna_d.rotation.z = -paso
