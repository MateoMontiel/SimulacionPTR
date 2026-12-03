class_name Efectos
extends Node2D
## Efectos visuales ligeros que dibujan muchas partículas pequeñas: salpicaduras de los neumáticos
## sobre el asfalto mojado y humo de los vehículos chocados.

const MAX_SALPICADURAS := 1100   # tope para que la lluvia con muchos autos no frene la simulación

var _gotas: Array = []   # [x, y, vx, vy, vida, vida_max, radio]
var _humos: Array = []   # [x, y, vx, vy, vida, vida_max, radio]


func limpiar() -> void:
	_gotas.clear()
	_humos.clear()
	queue_redraw()


func salpicadura(origen: Vector2, dir: int) -> void:
	## Spray de neumático en la dirección opuesta al movimiento.
	if Ajustes.clima != "lluvia" or _gotas.size() >= MAX_SALPICADURAS:
		return
	var vx: float
	var vy: float
	if dir == Entorno.DERECHA:
		vx = -randf_range(0.5, 2.0)
		vy = randf_range(-0.8, 0.8)
	elif dir == Entorno.IZQUIERDA:
		vx = randf_range(0.5, 2.0)
		vy = randf_range(-0.8, 0.8)
	elif dir == Entorno.ABAJO:
		vx = randf_range(-0.8, 0.8)
		vy = -randf_range(0.5, 2.0)
	else:
		vx = randf_range(-0.8, 0.8)
		vy = randf_range(0.5, 2.0)
	var vida := randi_range(10, 20)
	_gotas.append([origen.x, origen.y, vx, vy, vida, vida, randf_range(1.0, 3.0)])


func soltar_humo(pos: Vector2) -> void:
	var vida := randi_range(35, 60)
	_humos.append([pos.x + randf_range(-6.0, 6.0), pos.y + randf_range(-6.0, 6.0),
			randf_range(-0.25, 0.25), -randf_range(0.3, 0.8), vida, vida, randf_range(4.0, 8.0)])


func paso() -> void:
	## Avanza las partículas un cuadro de simulación.
	var vivas: Array = []
	for p in _gotas:
		p[0] += p[2]
		p[1] += p[3]
		p[4] -= 1
		if p[4] > 0:
			vivas.append(p)
	_gotas = vivas
	var vivos: Array = []
	for p in _humos:
		p[0] += p[2]
		p[1] += p[3]
		p[4] -= 1
		if p[4] > 0:
			vivos.append(p)
	_humos = vivos
	queue_redraw()


func _draw() -> void:
	for p in _gotas:
		var k: float = float(p[4]) / float(p[5])
		draw_circle(Vector2(p[0], p[1]), p[6], Color(0.80, 0.82, 1.0, 0.45 * k))
	for p in _humos:
		var k2: float = float(p[4]) / float(p[5])
		var radio: float = p[6] + (1.0 - k2) * 7.0
		draw_circle(Vector2(p[0], p[1]), radio, Color(0.28, 0.28, 0.30, 0.45 * k2))
