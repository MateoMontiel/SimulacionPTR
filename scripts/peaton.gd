class_name Peaton
extends Node2D
## Peatón que cruza por una de las cuatro sendas ("O", "E", "N", "S").
## Espera en la vereda hasta que su fase del semáforo está en verde y no hay vehículos en movimiento
## sobre la senda; los vehículos lo tratan como obstáculo y frenan.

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
var rect_cruce: Rect2 = Rect2()
var _ropa: Color = Color.WHITE
var _fase: float = 0.0


static func senal_peaton(nombre_cruce: String, semaforo: Semaforo) -> bool:
	## Los peatones cruzan una calle mientras el tránsito de esa calle tiene luz roja.
	##  - sendas "O" y "E" cruzan la calle horizontal -> caminan con el semáforo horizontal en rojo
	##  - sendas "N" y "S" cruzan la calle vertical   -> caminan con el semáforo vertical en rojo
	if nombre_cruce == "O" or nombre_cruce == "E":
		return semaforo.horizontal == "rojo"
	return semaforo.vertical == "rojo"


func _init(nombre_cruce: String = "N", sentido: int = 1) -> void:
	cruce = nombre_cruce
	_ropa = COLORES_ROPA[randi() % COLORES_ROPA.size()]
	velocidad = Ajustes.p_vel * randf_range(0.85, 1.15)
	_fase = randf() * TAU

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
	position = inicio
	rotation = (fin - inicio).angle()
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
		var d := fin - position
		var dist := d.length()
		if dist <= velocidad:
			position = fin
			estado = "fin"
		else:
			position += d / dist * velocidad
		_fase += 0.22


func _vehiculo_en_cruce(vehiculos: Array) -> bool:
	for v: Vehiculo in vehiculos:
		if v.velocidad > 0.3 and not v.eliminar and v.obtener_rect().intersects(rect_cruce):
			return true
	return false


func _draw() -> void:
	# El nodo está rotado hacia donde camina: +x es "adelante", +y es el costado.
	var sombra_off := Vector2(2.5, 3.0).rotated(-global_rotation)
	draw_colored_polygon(_elipse(sombra_off, 4.2, 7.2), Color(0, 0, 0, 0.30))
	var paso := sin(_fase) * 3.2 if estado == "cruzando" else 0.0
	draw_circle(Vector2(paso, -2.6), 1.9, Color(0.12, 0.12, 0.14))     # pie izquierdo
	draw_circle(Vector2(-paso, 2.6), 1.9, Color(0.12, 0.12, 0.14))     # pie derecho
	draw_colored_polygon(_elipse(Vector2.ZERO, 3.8, 6.6), _ropa)       # hombros y torso
	draw_polyline(_cerrar(_elipse(Vector2.ZERO, 3.8, 6.6)), _ropa.darkened(0.5), 1.0, true)
	draw_circle(Vector2(0.8, 0.0), 3.3, Color(0.93, 0.78, 0.64))       # cabeza
	draw_arc(Vector2(0.4, 0.0), 3.3, 1.9, 4.4, 8, Color(0.25, 0.17, 0.12), 2.2)   # pelo


static func _elipse(centro: Vector2, rx: float, ry: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(16):
		var a := TAU * i / 16.0
		pts.append(centro + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


static func _cerrar(pts: PackedVector2Array) -> PackedVector2Array:
	var out := pts.duplicate()
	out.append(pts[0])
	return out
