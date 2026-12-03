class_name SemaforosVista
extends Node2D
## Dibuja los cuatro semáforos de la intersección (con su resplandor y, de noche, su luz) y los
## indicadores de las sendas peatonales.

var sim: Simulacion
var _luces: Array[PointLight2D] = []

const C_ROJO := Color(1.0, 0.16, 0.14)
const C_AMARILLO := Color(1.0, 0.82, 0.10)
const C_VERDE := Color(0.18, 1.0, 0.45)
const C_ROJO_OFF := Color(0.31, 0.08, 0.08)
const C_AMARILLO_OFF := Color(0.31, 0.27, 0.04)
const C_VERDE_OFF := Color(0.04, 0.31, 0.12)


func _ready() -> void:
	z_index = 2
	for i in range(4):
		var luz := PointLight2D.new()
		luz.texture = Mundo._textura_radial()
		luz.texture_scale = 0.55
		luz.energy = 0.95
		luz.range_item_cull_mask = 3
		luz.enabled = false
		add_child(luz)
		_luces.append(luz)


func _process(_delta: float) -> void:
	queue_redraw()


func _cabezas() -> Array:
	## [posición, orientación vertical?, estado]. Los postes quedan en las esquinas, 30 px más allá del borde.
	var off := Entorno.mitad_calle() + 30.0
	var cx := Entorno.centro_x()
	var cy := Entorno.centro_y()
	var s := sim.semaforo
	return [
		[Vector2(cx - off, cy + off), true, s.horizontal],    # derecha
		[Vector2(cx + off, cy - off), true, s.horizontal],    # izquierda
		[Vector2(cx - off, cy - off), false, s.vertical],     # abajo
		[Vector2(cx + off, cy + off), false, s.vertical],     # arriba
	]


func _draw() -> void:
	if sim == null:
		return
	var cabezas := _cabezas()
	for i in range(cabezas.size()):
		_dibujar_cabeza(cabezas[i][0], cabezas[i][1], cabezas[i][2])
		var luz := _luces[i]
		luz.enabled = Ajustes.noche
		luz.position = cabezas[i][0]
		luz.color = _color_estado(cabezas[i][2])

	# Indicadores para peatones (verde = pueden cruzar)
	var s := sim.semaforo
	for nombre in ["O", "E", "N", "S"]:
		var r := Entorno.rect_cruce(nombre)
		var camina := Peaton.senal_peaton(nombre, s)
		if nombre == "O" or nombre == "E":
			_luz_peaton(Vector2(r.get_center().x, r.position.y - 9.0), camina)
			_luz_peaton(Vector2(r.get_center().x, r.end.y + 9.0), camina)
		else:
			_luz_peaton(Vector2(r.position.x - 9.0, r.get_center().y), camina)
			_luz_peaton(Vector2(r.end.x + 9.0, r.get_center().y), camina)


static func _color_estado(estado: String) -> Color:
	if estado == "rojo":
		return C_ROJO
	if estado == "amarillo":
		return C_AMARILLO
	return C_VERDE


func _luz_peaton(pos: Vector2, camina: bool) -> void:
	draw_circle(pos + Vector2(1.5, 2.0), 6.0, Color(0, 0, 0, 0.3))
	draw_circle(pos, 6.0, Color(0.10, 0.10, 0.12))
	var c := C_VERDE if camina else C_ROJO
	draw_circle(pos, 3.8, c)
	draw_circle(pos, 8.5, Color(c.r, c.g, c.b, 0.25))


func _dibujar_cabeza(pos: Vector2, vertical: bool, estado: String) -> void:
	var w := 24.0 if vertical else 60.0
	var h := 60.0 if vertical else 24.0
	var caja := Rect2(pos - Vector2(w, h) / 2.0, Vector2(w, h))
	# sombra, poste y caja
	draw_rect(Rect2(caja.position + Vector2(4, 5), caja.size), Color(0, 0, 0, 0.30))
	draw_circle(pos, 5.0, Color(0.38, 0.38, 0.40))
	draw_colored_polygon(Mundo._rect_redondeado(caja, 5.0, 3), Color(0.06, 0.06, 0.07))
	var borde := Mundo._rect_redondeado(caja, 5.0, 3)
	borde.append(borde[0])
	draw_polyline(borde, Color(0.24, 0.24, 0.27), 2.0, true)

	var luces: Array
	if vertical:
		luces = [pos + Vector2(0, -18), pos, pos + Vector2(0, 18)]
	else:
		luces = [pos + Vector2(-18, 0), pos, pos + Vector2(18, 0)]
	var apagadas := [C_ROJO_OFF, C_AMARILLO_OFF, C_VERDE_OFF]
	var encendidas := [C_ROJO, C_AMARILLO, C_VERDE]
	var nombres := ["rojo", "amarillo", "verde"]
	for k in range(3):
		var on: bool = estado == nombres[k]
		draw_circle(luces[k], 7.0, encendidas[k] if on else apagadas[k])
		if on:
			var c: Color = encendidas[k]
			draw_circle(luces[k], 15.0, Color(c.r, c.g, c.b, 0.22))
			draw_circle(luces[k], 3.0, Color(1, 1, 1, 0.55))
