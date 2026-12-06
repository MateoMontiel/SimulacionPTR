class_name EditorRed
extends Node3D
## Editor de la red de calles. Se dibuja sobre el plano de la ciudad con el mouse:
##   CALLE        clic para empezar y clic para cada punto siguiente (la calle se parte sola donde cruza otras);
##                clic derecho o Esc para terminar. Un clic sobre una calle existente crea una intersección ahí.
##   CURVA        tres clics: inicio, punto de control y fin; se dibuja una curva suave hecha de tramos cortos
##   MOVER        arrastrar un nodo
##   SELECCIONAR  clic en un nodo o tramo para ver y cambiar sus propiedades
##   BORRAR       clic en un nodo (borra sus calles) o en un tramo
## Ctrl+Z deshace. Los cambios avisan por la señal `cambio`.

signal cambio                           # la red cambió (hay que reconstruir la geometría y el 3D)
signal estado(texto: String, error: bool)
signal seleccion_cambio

enum Herramienta { CALLE, MOVER, SELECCIONAR, BORRAR, CURVA }

const PASO_GRILLA := 5.0
const MAX_HISTORIAL := 60

var red: RedModelo
var camara: Camera3D
var herramienta: int = Herramienta.CALLE
var carriles_nuevo: int = 2
var limite_nuevo: float = 50.0
var snap: bool = true
var activo: bool = true

var sel_tipo: String = ""               # "", "nodo" o "tramo"
var sel_id: int = -1

var _inicio: int = -1                   # nodo desde el que se está dibujando
var _cadena_snap: Dictionary = {}
var _cadena_con_tramos: bool = false
var _arrastrando: int = -1
var _snap_arrastre: Dictionary = {}
var _movio: bool = false
var _hover_punto: Vector2 = Vector2.ZERO
var _hover_valido: bool = true
var _hover_motivo: String = ""
var _historial: Array = []
var _im: ImmediateMesh
var _malla: MeshInstance3D
var _mat: StandardMaterial3D
var _sucio: bool = true


func _ready() -> void:
	_im = ImmediateMesh.new()
	_malla = MeshInstance3D.new()
	_malla.mesh = _im
	_malla.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.vertex_color_use_as_albedo = true
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.no_depth_test = true
	_mat.render_priority = 20
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_malla.material_override = _mat
	add_child(_malla)


# --------------------------------------------------
# Utilidades
# --------------------------------------------------
func punto_en_suelo(pos_pantalla: Vector2) -> Variant:
	var o := camara.project_ray_origin(pos_pantalla)
	var d := camara.project_ray_normal(pos_pantalla)
	return Plane(Vector3.UP, 0.0).intersects_ray(o, d)


func _ajustar(p: Vector2) -> Vector2:
	if snap:
		p = Vector2(snappedf(p.x, PASO_GRILLA), snappedf(p.y, PASO_GRILLA))
	return Vector2(clampf(p.x, -RedModelo.LIMITE_X, RedModelo.LIMITE_X), clampf(p.y, -RedModelo.LIMITE_Z, RedModelo.LIMITE_Z))


func _guardar_historial(snapshot: Dictionary = {}) -> void:
	_historial.append(red.a_dict() if snapshot.is_empty() else snapshot)
	if _historial.size() > MAX_HISTORIAL:
		_historial.pop_front()


func deshacer() -> void:
	if _inicio != -1:
		_terminar_cadena(true)
		return
	if _historial.is_empty():
		estado.emit("No hay nada que deshacer.", false)
		return
	red.desde_dict(_historial.pop_back())
	sel_tipo = ""
	sel_id = -1
	seleccion_cambio.emit()
	_cambio()
	estado.emit("Deshecho.", false)


func _cambio() -> void:
	_sucio = true
	cambio.emit()


func cambiar_herramienta(h: int) -> void:
	if _inicio != -1:
		_terminar_cadena(false)
	_curva_n = 0
	herramienta = h
	_sucio = true


func limpiar_historial() -> void:
	_historial.clear()


# --------------------------------------------------
# Resolver qué hay bajo el cursor
# --------------------------------------------------
func _bajo_cursor(p: Vector2) -> Dictionary:
	## {"tipo": "nodo", "id"} | {"tipo": "tramo", "id", "punto", "t"} | {"tipo": "nada"}
	var n := red.nodo_cercano(p, RedModelo.RADIO_NODO)
	if n != -1:
		return {"tipo": "nodo", "id": n}
	var tr := red.tramo_cercano(p, 5.0)
	if not tr.is_empty():
		return {"tipo": "tramo", "id": tr["id"], "punto": tr["punto"], "t": tr["t"]}
	return {"tipo": "nada"}


func _punto_de_calle(p: Vector2) -> Dictionary:
	## Qué punto se usaría al hacer clic en `p` con la herramienta CALLE: {"nodo": id|-1, "pos": Vector2, "tramo": id|-1}
	var b := _bajo_cursor(p)
	if b["tipo"] == "nodo":
		return {"nodo": b["id"], "pos": red.pos(b["id"]), "tramo": -1}
	if b["tipo"] == "tramo":
		var d: Dictionary = red.tramos[b["id"]]
		var q: Vector2 = b["punto"]
		if q.distance_to(red.pos(d["a"])) >= RedModelo.LARGO_MIN and q.distance_to(red.pos(d["b"])) >= RedModelo.LARGO_MIN:
			return {"nodo": -1, "pos": q, "tramo": b["id"]}
		return {"nodo": -1, "pos": _ajustar(p), "tramo": -1, "cerca_de_nodo": true}
	return {"nodo": -1, "pos": _ajustar(p), "tramo": -1}


func _materializar(pt: Dictionary) -> int:
	## Crea (si hace falta) el nodo del punto y devuelve su id.
	if pt["nodo"] != -1:
		return pt["nodo"]
	if pt["tramo"] != -1:
		return red.dividir_tramo(pt["tramo"], pt["pos"])
	return red.agregar_nodo(pt["pos"])


# --------------------------------------------------
# Entrada
# --------------------------------------------------
func mover_mouse(pos_pantalla: Vector2) -> void:
	var q: Variant = punto_en_suelo(pos_pantalla)
	if q == null:
		return
	var p := Vector2((q as Vector3).x, (q as Vector3).z)
	_hover_punto = p
	if herramienta == Herramienta.CALLE and _inicio != -1:
		var pt := _punto_de_calle(p)
		var motivo := red.validar_segmento(red.pos(_inicio), _inicio, pt["pos"], pt["nodo"])
		if pt.has("cerca_de_nodo") and motivo == "":
			motivo = ""
		_hover_valido = motivo == ""
		_hover_motivo = motivo
		_hover_pt = pt
	elif herramienta == Herramienta.MOVER and _arrastrando != -1:
		var np := _ajustar(p)
		if np != red.pos(_arrastrando):
			var motivo2 := red.mover_valido(_arrastrando, np)
			if motivo2 == "":
				red.mover_nodo(_arrastrando, np)
				_movio = true
				_cambio()
			else:
				estado.emit(motivo2, true)
	_sucio = true


var _hover_pt: Dictionary = {}
var _curva_n: int = 0                   # clics dados con la herramienta CURVA (0, 1 o 2)
var _c_ini: Dictionary = {}
var _c_ctrl: Vector2 = Vector2.ZERO


func clic(pos_pantalla: Vector2) -> void:
	var q: Variant = punto_en_suelo(pos_pantalla)
	if q == null:
		return
	var p := Vector2((q as Vector3).x, (q as Vector3).z)
	if not red.dentro_del_area(p) and herramienta != Herramienta.CALLE:
		return
	match herramienta:
		Herramienta.CALLE:
			_clic_calle(p)
		Herramienta.CURVA:
			_clic_curva(p)
		Herramienta.MOVER:
			var n := red.nodo_cercano(p, RedModelo.RADIO_NODO)
			if n != -1:
				_arrastrando = n
				_snap_arrastre = red.a_dict()
				_movio = false
				sel_tipo = "nodo"
				sel_id = n
				seleccion_cambio.emit()
		Herramienta.SELECCIONAR:
			var b := _bajo_cursor(p)
			sel_tipo = "" if b["tipo"] == "nada" else b["tipo"]
			sel_id = -1 if b["tipo"] == "nada" else b["id"]
			seleccion_cambio.emit()
			_sucio = true
		Herramienta.BORRAR:
			var b2 := _bajo_cursor(p)
			if b2["tipo"] == "nodo":
				_guardar_historial()
				red.quitar_nodo(b2["id"])
				_limpiar_seleccion()
				_cambio()
				estado.emit("Intersección eliminada.", false)
			elif b2["tipo"] == "tramo":
				_guardar_historial()
				red.quitar_tramo(b2["id"])
				_limpiar_seleccion()
				_cambio()
				estado.emit("Calle eliminada.", false)


func soltar() -> void:
	if _arrastrando != -1:
		if _movio:
			_guardar_historial(_snap_arrastre)
		_arrastrando = -1
		_movio = false


func clic_derecho() -> void:
	if _inicio != -1:
		_terminar_cadena(false)
	if _curva_n > 0:
		_curva_n = 0
		_sucio = true
		estado.emit("", false)


func _limpiar_seleccion() -> void:
	sel_tipo = ""
	sel_id = -1
	seleccion_cambio.emit()


func _clic_calle(p: Vector2) -> void:
	var pt := _punto_de_calle(p)
	if _inicio == -1:
		_cadena_snap = red.a_dict()
		_cadena_con_tramos = false
		_inicio = _materializar(pt)
		_hover_pt = pt
		estado.emit("Clic para el siguiente punto; clic derecho o Esc para terminar.", false)
		_cambio()
		return
	var antes := red.a_dict()
	var motivo := red.validar_segmento(red.pos(_inicio), _inicio, pt["pos"], pt["nodo"])
	if motivo != "":
		estado.emit(motivo, true)
		return
	var fin := _materializar(pt)
	var creados := red.conectar_con_cruces(_inicio, fin, carriles_nuevo, limite_nuevo)
	if creados.is_empty():
		red.desde_dict(antes)
		estado.emit(red.puede_conectar(_inicio, fin) if red.nodos.has(fin) else "No se pudo dibujar esa calle.", true)
		return
	if not _cadena_con_tramos:
		_guardar_historial(_cadena_snap)
	_cadena_con_tramos = true
	_inicio = fin
	estado.emit("Calle creada. Sigue dibujando o termina con clic derecho / Esc.", false)
	_cambio()


static func puntos_curva(p0: Vector2, p1: Vector2, p2: Vector2) -> Array:
	## Bézier cuadrática p0-p1-p2 partida en tramos de ~30 m (nunca menos que el largo mínimo).
	var largo := 0.0
	var prev := p0
	for i in range(1, 21):
		var t := i / 20.0
		var q := p0.lerp(p1, t).lerp(p1.lerp(p2, t), t)
		largo += prev.distance_to(q)
		prev = q
	var n := int(floor(largo / 30.0))
	while n >= 2:
		var ok := true
		var a := p0
		for i in range(1, n + 1):
			var t2 := float(i) / n
			var b := p0.lerp(p1, t2).lerp(p1.lerp(p2, t2), t2)
			if a.distance_to(b) < RedModelo.LARGO_MIN:
				ok = false
				break
			a = b
		if ok:
			break
		n -= 1
	if n < 2:
		return []
	var out: Array = []
	for i in range(n + 1):
		var t3 := float(i) / n
		out.append(p0.lerp(p1, t3).lerp(p1.lerp(p2, t3), t3))
	return out


func _clic_curva(p: Vector2) -> void:
	if _curva_n == 0:
		_c_ini = _punto_de_calle(p)
		_curva_n = 1
		estado.emit("Ahora el punto de control (hacia dónde se curva la calle).", false)
	elif _curva_n == 1:
		_c_ctrl = _ajustar(p)
		_curva_n = 2
		estado.emit("Por último, el punto final de la curva.", false)
	else:
		var fin := _punto_de_calle(p)
		var pts := puntos_curva(_c_ini["pos"], _c_ctrl, fin["pos"])
		if pts.is_empty():
			estado.emit("La curva es demasiado corta o demasiado cerrada.", true)
			return
		_crear_curva(pts, _c_ini, fin)
	_sucio = true


func _crear_curva(pts: Array, ini: Dictionary, fin: Dictionary) -> void:
	var antes := red.a_dict()
	var prev := _materializar(ini)
	for i in range(1, pts.size()):
		var es_ultimo := i == pts.size() - 1
		var motivo := red.validar_segmento(red.pos(prev), prev, pts[i], fin["nodo"] if es_ultimo else -1)
		if motivo != "":
			red.desde_dict(antes)
			estado.emit("No se puede dibujar la curva: " + motivo, true)
			_cambio()
			return
		var sig: int
		if es_ultimo:
			var f := fin.duplicate()
			f["pos"] = pts[i]
			sig = _materializar(f)
		else:
			sig = red.agregar_nodo(pts[i])
		if red.conectar_con_cruces(prev, sig, carriles_nuevo, limite_nuevo).is_empty():
			red.desde_dict(antes)
			estado.emit("No se puede dibujar la curva: ángulo demasiado cerrado con otra calle.", true)
			_cambio()
			return
		prev = sig
	_guardar_historial(antes)
	_curva_n = 0
	estado.emit("Curva creada.", false)
	_cambio()


func _terminar_cadena(cancelar_todo: bool) -> void:
	if _inicio != -1 and not _cadena_con_tramos and not _cadena_snap.is_empty():
		red.desde_dict(_cadena_snap)             # no se llegó a dibujar nada: se deshace el nodo inicial
	red.quitar_huerfanos()
	_inicio = -1
	_cadena_con_tramos = false
	_cadena_snap = {}
	_sucio = true
	_cambio()
	estado.emit("", false)


func tecla(codigo: Key, ctrl: bool) -> bool:
	## Devuelve true si la tecla fue consumida.
	if ctrl and codigo == KEY_Z:
		deshacer()
		return true
	match codigo:
		KEY_ESCAPE:
			if _inicio != -1:
				_terminar_cadena(false)
				return true
			if _curva_n > 0:
				clic_derecho()
				return true
			if sel_tipo != "":
				_limpiar_seleccion()
				return true
			return false
		KEY_DELETE, KEY_BACKSPACE:
			borrar_seleccion()
			return true
		KEY_C:
			cambiar_herramienta(Herramienta.CALLE)
			return true
		KEY_M:
			cambiar_herramienta(Herramienta.MOVER)
			return true
		KEY_S:
			cambiar_herramienta(Herramienta.SELECCIONAR)
			return true
		KEY_B:
			cambiar_herramienta(Herramienta.BORRAR)
			return true
		KEY_U:
			cambiar_herramienta(Herramienta.CURVA)
			return true
	return false


# --------------------------------------------------
# Propiedades de la selección
# --------------------------------------------------
func borrar_seleccion() -> void:
	if sel_tipo == "tramo" and red.tramos.has(sel_id):
		_guardar_historial()
		red.quitar_tramo(sel_id)
	elif sel_tipo == "nodo" and red.nodos.has(sel_id):
		_guardar_historial()
		red.quitar_nodo(sel_id)
	else:
		return
	_limpiar_seleccion()
	_cambio()


func cambiar_carriles(delta: int) -> void:
	if sel_tipo == "tramo" and red.tramos.has(sel_id):
		_guardar_historial()
		var c: int = int(red.tramos[sel_id]["carriles"]) + delta
		red.tramos[sel_id]["carriles"] = clampi(c, 1, RedModelo.CARRILES_MAX)
		_cambio()
		seleccion_cambio.emit()
	else:
		carriles_nuevo = clampi(carriles_nuevo + delta, 1, RedModelo.CARRILES_MAX)
		seleccion_cambio.emit()


func cambiar_limite(delta: float) -> void:
	if sel_tipo == "tramo" and red.tramos.has(sel_id):
		_guardar_historial()
		red.tramos[sel_id]["limite"] = clampf(float(red.tramos[sel_id]["limite"]) + delta, 10.0, 120.0)
		_cambio()
	else:
		limite_nuevo = clampf(limite_nuevo + delta, 10.0, 120.0)
	seleccion_cambio.emit()


func cambiar_carriles_nuevos(delta: int) -> void:
	carriles_nuevo = clampi(carriles_nuevo + delta, 1, RedModelo.CARRILES_MAX)
	seleccion_cambio.emit()
	_sucio = true


func cambiar_limite_nuevo(delta: float) -> void:
	limite_nuevo = clampf(limite_nuevo + delta, 10.0, 120.0)
	seleccion_cambio.emit()


func cambiar_flujo(delta: int) -> void:
	if sel_tipo == "nodo" and red.nodos.has(sel_id):
		_guardar_historial()
		red.nodos[sel_id]["flujo"] = clampi(int(red.nodos[sel_id].get("flujo", 100)) + delta, 0, 300)
		_cambio()
		seleccion_cambio.emit()


func alternar_fases() -> void:
	if sel_tipo == "nodo" and red.nodos.has(sel_id):
		_guardar_historial()
		red.nodos[sel_id]["fases"] = "pares" if str(red.nodos[sel_id].get("fases", "pares")) == "uno" else "uno"
		_cambio()
		seleccion_cambio.emit()


func cambiar_verde(delta: float) -> void:
	if sel_tipo == "nodo" and red.nodos.has(sel_id):
		_guardar_historial()
		red.nodos[sel_id]["verde"] = clampf(float(red.nodos[sel_id]["verde"]) + delta, 2.0, 30.0)
		_cambio()
		seleccion_cambio.emit()


# --------------------------------------------------
# Dibujo de las guías
# --------------------------------------------------
func _process(_delta: float) -> void:
	if not activo:
		if _malla.visible:
			_malla.visible = false
		return
	_malla.visible = true
	if not _sucio:
		return
	_sucio = false
	_dibujar()


func _tri(p0: Vector2, p1: Vector2, p2: Vector2, y: float, c: Color) -> void:
	_im.surface_set_color(c)
	_im.surface_add_vertex(Vector3(p0.x, y, p0.y))
	_im.surface_set_color(c)
	_im.surface_add_vertex(Vector3(p1.x, y, p1.y))
	_im.surface_set_color(c)
	_im.surface_add_vertex(Vector3(p2.x, y, p2.y))


func _linea(a: Vector2, b: Vector2, ancho: float, y: float, c: Color) -> void:
	var d := b - a
	if d.length_squared() < 1e-6:
		return
	var n := Vector2(-d.y, d.x).normalized() * (ancho / 2.0)
	_tri(a - n, b - n, b + n, y, c)
	_tri(a - n, b + n, a + n, y, c)


func _disco(c: Vector2, radio: float, y: float, col: Color, hueco: float = 0.0) -> void:
	var seg := 20
	for i in range(seg):
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		var p0 := c + Vector2(cos(a0), sin(a0)) * radio
		var p1 := c + Vector2(cos(a1), sin(a1)) * radio
		if hueco <= 0.0:
			_tri(c, p0, p1, y, col)
		else:
			var q0 := c + Vector2(cos(a0), sin(a0)) * hueco
			var q1 := c + Vector2(cos(a1), sin(a1)) * hueco
			_tri(q0, p0, p1, y, col)
			_tri(q0, p1, q1, y, col)


func _dibujar() -> void:
	_im.clear_surfaces()
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var y := 0.35
	# rejilla de referencia cerca del cursor cuando se ajusta a la grilla
	if snap and herramienta != Herramienta.SELECCIONAR:
		var g := Vector2(snappedf(_hover_punto.x, PASO_GRILLA), snappedf(_hover_punto.y, PASO_GRILLA))
		_disco(g, 0.9, y, Color(1, 1, 1, 0.55))
	# ejes de los tramos
	for t in red.tramos:
		var d: Dictionary = red.tramos[t]
		var col := Color(1, 1, 1, 0.55)
		var w := 0.45
		if sel_tipo == "tramo" and sel_id == t:
			col = Color(1.0, 0.85, 0.15, 0.95)
			w = 1.2
		elif herramienta == Herramienta.BORRAR:
			col = Color(1.0, 0.4, 0.4, 0.5)
		_linea(red.pos(d["a"]), red.pos(d["b"]), w, y, col)
	# nodos
	for n in red.nodos:
		var g2 := red.grado(n)
		var col2 := Color(0.95, 0.95, 0.95, 0.9)
		var r := 2.2
		if g2 == 1:
			col2 = Color(0.30, 0.65, 1.0, 0.95)          # extremo: por aquí entran y salen vehículos
			r = 2.8
		elif g2 >= 3:
			col2 = Color(1.0, 0.62, 0.15, 0.95)           # intersección
			r = 2.8
		elif g2 == 0:
			col2 = Color(0.8, 0.8, 0.8, 0.9)
		_disco(red.pos(n), r, y + 0.01, col2)
		if sel_tipo == "nodo" and sel_id == n:
			_disco(red.pos(n), 5.0, y + 0.02, Color(1.0, 0.85, 0.15, 0.95), 3.6)
	# nodo bajo el cursor
	if herramienta in [Herramienta.MOVER, Herramienta.SELECCIONAR, Herramienta.BORRAR] and _arrastrando == -1:
		var h := red.nodo_cercano(_hover_punto, RedModelo.RADIO_NODO)
		if h != -1:
			var cc := Color(1.0, 0.4, 0.4, 0.9) if herramienta == Herramienta.BORRAR else Color(0.4, 1.0, 0.6, 0.9)
			_disco(red.pos(h), 4.6, y + 0.02, cc, 3.4)
	# vista previa de la calle que se está dibujando
	if herramienta == Herramienta.CALLE and _inicio != -1 and red.nodos.has(_inicio):
		var a := red.pos(_inicio)
		var pt: Dictionary = _hover_pt if not _hover_pt.is_empty() else {"pos": _hover_punto}
		var b: Vector2 = pt["pos"]
		var ok := _hover_valido
		var colp := Color(0.3, 1.0, 0.5, 0.8) if ok else Color(1.0, 0.3, 0.3, 0.8)
		var hw := RedGeometria.ANCHO_CARRIL * carriles_nuevo
		var d2 := (b - a)
		if d2.length() > 0.1:
			var nrm := Vector2(-d2.y, d2.x).normalized() * hw
			_tri(a - nrm, b - nrm, b + nrm, y - 0.02, Color(colp.r, colp.g, colp.b, 0.25))
			_tri(a - nrm, b + nrm, a + nrm, y - 0.02, Color(colp.r, colp.g, colp.b, 0.25))
		_linea(a, b, 0.7, y + 0.01, colp)
		_disco(b, 2.2, y + 0.02, colp)
	# vista previa de la curva
	if herramienta == Herramienta.CURVA and _curva_n >= 1:
		var a2: Vector2 = _c_ini["pos"]
		if _curva_n == 1:
			_linea(a2, _hover_punto, 0.5, y + 0.01, Color(1, 1, 1, 0.5))
		else:
			var f2: Vector2 = _punto_de_calle(_hover_punto)["pos"]
			var pts2 := puntos_curva(a2, _c_ctrl, f2)
			var colc := Color(0.3, 1.0, 0.5, 0.85) if not pts2.is_empty() else Color(1.0, 0.3, 0.3, 0.85)
			_linea(a2, _c_ctrl, 0.3, y, Color(1, 1, 1, 0.35))
			_linea(_c_ctrl, f2, 0.3, y, Color(1, 1, 1, 0.35))
			_disco(_c_ctrl, 1.6, y + 0.02, Color(1.0, 0.85, 0.2, 0.9))
			if pts2.is_empty():
				_linea(a2, f2, 0.7, y + 0.01, colc)
			else:
				for i in range(pts2.size() - 1):
					_linea(pts2[i], pts2[i + 1], 0.8, y + 0.01, colc)
				for q in pts2:
					_disco(q, 1.5, y + 0.02, colc)
		_disco(a2, 2.2, y + 0.02, Color(0.3, 1.0, 0.5, 0.9))
	_im.surface_end()
