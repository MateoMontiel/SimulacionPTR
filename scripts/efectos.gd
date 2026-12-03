class_name Efectos
extends Node3D
## Efectos con muchas partículas pequeñas: salpicaduras de los neumáticos sobre el asfalto mojado y
## humo de los vehículos chocados. Cada grupo se dibuja con un MultiMesh (una sola llamada de dibujo).
## Las posiciones se reciben en coordenadas lógicas (px) y se convierten a metros al dibujar.

const MAX_SALPICADURAS := 1100   # tope para que la lluvia con muchos autos no frene la simulación
const MAX_HUMO := 160

var _gotas: Array = []   # [x, y, vx, vy, vida, vida_max, radio]  (px)
var _humos: Array = []
var _mm_gotas: MultiMesh
var _mm_humo: MultiMesh


func _init() -> void:
	_mm_gotas = _crear_multimesh(MAX_SALPICADURAS, 0.05, 5, 3)
	_mm_humo = _crear_multimesh(MAX_HUMO, 0.5, 8, 5)


func _crear_multimesh(cantidad: int, radio: float, seg: int, anillos: int) -> MultiMesh:
	var esfera := SphereMesh.new()
	esfera.radius = radio
	esfera.height = radio * 2.0
	esfera.radial_segments = seg
	esfera.rings = anillos
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = esfera
	mm.instance_count = cantidad
	mm.visible_instance_count = 0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)
	return mm


func limpiar() -> void:
	_gotas.clear()
	_humos.clear()
	_mm_gotas.visible_instance_count = 0
	_mm_humo.visible_instance_count = 0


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
	if _humos.size() >= MAX_HUMO:
		return
	var vida := randi_range(35, 60)
	_humos.append([pos.x + randf_range(-6.0, 6.0), pos.y + randf_range(-6.0, 6.0),
			randf_range(-0.25, 0.25), -randf_range(0.3, 0.8), vida, vida, randf_range(4.0, 8.0)])


func paso() -> void:
	## Avanza las partículas un cuadro de simulación y actualiza lo que se dibuja.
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

	_mm_gotas.visible_instance_count = _gotas.size()
	for i in range(_gotas.size()):
		var p: Array = _gotas[i]
		var k: float = float(p[4]) / float(p[5])
		var esc: float = Vista3D.m(p[6]) / 0.05
		var t := Transform3D(Basis().scaled(Vector3(esc, esc, esc)), Vista3D.p3(p[0], p[1], 0.08 + (1.0 - k) * 0.55))
		_mm_gotas.set_instance_transform(i, t)
		_mm_gotas.set_instance_color(i, Color(0.85, 0.88, 1.0, 0.45 * k))

	_mm_humo.visible_instance_count = _humos.size()
	for i in range(_humos.size()):
		var p2: Array = _humos[i]
		var k2: float = float(p2[4]) / float(p2[5])
		var esc2: float = (Vista3D.m(p2[6]) + (1.0 - k2) * 0.9) / 0.5
		var t2 := Transform3D(Basis().scaled(Vector3(esc2, esc2, esc2)), Vista3D.p3(p2[0], p2[1], 0.9 + (1.0 - k2) * 2.6))
		_mm_humo.set_instance_transform(i, t2)
		_mm_humo.set_instance_color(i, Color(0.24, 0.24, 0.26, 0.5 * k2))
