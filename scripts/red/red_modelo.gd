class_name RedModelo
extends RefCounted
## Red de calles que dibuja el usuario: nodos (puntos) unidos por tramos (calles rectas).
## Las coordenadas están en metros sobre el plano: x hacia el este, z (segunda componente) hacia el sur.
##   - un nodo con un solo tramo es un EXTREMO: por ahí entran y salen los vehículos
##   - con dos tramos es una curva o una simple unión
##   - con tres o más es una intersección con semáforo
## Los tramos tienen carriles por sentido (1 a 4) y un límite de velocidad.

const CARRILES_MAX := 4
const LIMITE_X := 150.0           # área editable: x en [-LIMITE_X, LIMITE_X]
const LIMITE_Z := 105.0           # z en [-LIMITE_Z, LIMITE_Z]
const LARGO_MIN := 24.0           # largo mínimo de un tramo (entre nodos)
const ANGULO_MIN := 0.40          # ángulo mínimo entre dos tramos que salen de un nodo (rad, ~23°)
const RADIO_NODO := 5.0           # al hacer clic a menos de esto de un nodo se usa ese nodo

var nodos: Dictionary = {}        # id -> {"pos": Vector2, "verde": float}
var tramos: Dictionary = {}       # id -> {"a": int, "b": int, "carriles": int, "limite": float (km/h)}
var _sig_nodo: int = 1
var _sig_tramo: int = 1
var version: int = 0              # sube con cada cambio (para saber cuándo reconstruir)


# --------------------------------------------------
# Consultas
# --------------------------------------------------
func vacia() -> bool:
	return tramos.is_empty()


func pos(n: int) -> Vector2:
	return nodos[n]["pos"]


func tramos_de(n: int) -> Array:
	var out: Array = []
	for t in tramos:
		if tramos[t]["a"] == n or tramos[t]["b"] == n:
			out.append(t)
	return out


func grado(n: int) -> int:
	return tramos_de(n).size()


func otro_extremo(t: int, n: int) -> int:
	return tramos[t]["b"] if tramos[t]["a"] == n else tramos[t]["a"]


func largo_tramo(t: int) -> float:
	return pos(tramos[t]["a"]).distance_to(pos(tramos[t]["b"]))


func extremos() -> Array:
	var out: Array = []
	for n in nodos:
		if grado(n) == 1:
			out.append(n)
	return out


func tramo_entre(a: int, b: int) -> int:
	for t in tramos:
		var d: Dictionary = tramos[t]
		if (d["a"] == a and d["b"] == b) or (d["a"] == b and d["b"] == a):
			return t
	return -1


func nodo_cercano(p: Vector2, radio: float = RADIO_NODO) -> int:
	var mejor := -1
	var dmin := radio
	for n in nodos:
		var d := pos(n).distance_to(p)
		if d <= dmin:
			dmin = d
			mejor = n
	return mejor


func tramo_cercano(p: Vector2, radio: float = 4.0) -> Dictionary:
	## {"id", "t" (0..1 a lo largo del tramo), "punto"} del tramo más cercano, o {} si ninguno está a menos de `radio`.
	var mejor: Dictionary = {}
	var dmin := radio
	for t in tramos:
		var a := pos(tramos[t]["a"])
		var b := pos(tramos[t]["b"])
		var q := Geometry2D.get_closest_point_to_segment(p, a, b)
		var d := q.distance_to(p)
		if d <= dmin:
			dmin = d
			var largo := a.distance_to(b)
			mejor = {"id": t, "t": 0.0 if largo < 1e-6 else a.distance_to(q) / largo, "punto": q}
	return mejor


func ancho_semi(t: int) -> float:
	return RedGeometria.ANCHO_CARRIL * int(tramos[t]["carriles"])


func dentro_del_area(p: Vector2) -> bool:
	return absf(p.x) <= LIMITE_X and absf(p.y) <= LIMITE_Z


# --------------------------------------------------
# Edición
# --------------------------------------------------
func _cambio() -> void:
	version += 1


func agregar_nodo(p: Vector2) -> int:
	var id := _sig_nodo
	_sig_nodo += 1
	nodos[id] = {"pos": p, "verde": 7.0, "flujo": 100, "fases": "pares"}
	_cambio()
	return id


func agregar_tramo(a: int, b: int, carriles: int = 2, limite: float = 50.0) -> int:
	if a == b or tramo_entre(a, b) != -1:
		return -1
	var id := _sig_tramo
	_sig_tramo += 1
	tramos[id] = {"a": a, "b": b, "carriles": clampi(carriles, 1, CARRILES_MAX), "limite": limite}
	_cambio()
	return id


func quitar_tramo(t: int) -> void:
	if not tramos.has(t):
		return
	var a: int = tramos[t]["a"]
	var b: int = tramos[t]["b"]
	tramos.erase(t)
	for n in [a, b]:
		if nodos.has(n) and grado(n) == 0:
			nodos.erase(n)
	_cambio()


func quitar_nodo(n: int) -> void:
	if not nodos.has(n):
		return
	for t in tramos_de(n):
		quitar_tramo(t)
	nodos.erase(n)
	_cambio()


func mover_nodo(n: int, p: Vector2) -> void:
	nodos[n]["pos"] = p
	_cambio()


func dividir_tramo(t: int, p: Vector2) -> int:
	## Parte el tramo `t` en el punto más cercano a `p`: crea un nodo ahí y devuelve su id.
	var d: Dictionary = tramos[t]
	var a := pos(d["a"])
	var b := pos(d["b"])
	var q := Geometry2D.get_closest_point_to_segment(p, a, b)
	var n := agregar_nodo(q)
	var viejo_b: int = d["b"]
	tramos[t]["b"] = n
	var nuevo := _sig_tramo
	_sig_tramo += 1
	tramos[nuevo] = {"a": n, "b": viejo_b, "carriles": d["carriles"], "limite": d["limite"]}
	_cambio()
	return n


func puede_conectar(a: int, b: int) -> String:
	## "" si se puede dibujar un tramo entre los nodos a y b; si no, el motivo.
	if a == b:
		return "Son el mismo punto."
	if tramo_entre(a, b) != -1:
		return "Ya existe una calle entre esos puntos."
	if pos(a).distance_to(pos(b)) < LARGO_MIN:
		return "La calle sería demasiado corta (mínimo %d m)." % int(LARGO_MIN)
	for n in [a, b]:
		var otro: int = b if n == a else a
		var dir_nuevo := (pos(otro) - pos(n)).normalized()
		for t in tramos_de(n):
			var dir_t := (pos(otro_extremo(t, n)) - pos(n)).normalized()
			if absf(dir_nuevo.angle_to(dir_t)) < ANGULO_MIN:
				return "Ángulo demasiado cerrado con otra calle."
	return ""


func validar_segmento(pos_a: Vector2, nodo_a: int, pos_b: Vector2, nodo_b: int) -> String:
	## Motivo por el que NO se puede dibujar un tramo entre esos dos puntos, o "". Los puntos pueden ser
	## nodos existentes (id) o lugares nuevos (-1).
	if not dentro_del_area(pos_a) or not dentro_del_area(pos_b):
		return "Fuera del área de trabajo."
	if pos_a.distance_to(pos_b) < LARGO_MIN:
		return "La calle sería demasiado corta (mínimo %d m)." % int(LARGO_MIN)
	if nodo_a != -1 and nodo_b != -1:
		return puede_conectar(nodo_a, nodo_b)
	for par in [[nodo_a, pos_a, pos_b], [nodo_b, pos_b, pos_a]]:
		var n: int = par[0]
		if n == -1:
			continue
		var dir_nuevo: Vector2 = ((par[2] as Vector2) - (par[1] as Vector2)).normalized()
		for t in tramos_de(n):
			var dir_t := (pos(otro_extremo(t, n)) - pos(n)).normalized()
			if absf(dir_nuevo.angle_to(dir_t)) < ANGULO_MIN:
				return "Ángulo demasiado cerrado con otra calle."
	return ""


func mover_valido(n: int, p: Vector2) -> String:
	## Motivo por el que el nodo n no puede ir a p, o "".
	if not dentro_del_area(p):
		return "Fuera del área de trabajo."
	var mios := tramos_de(n)
	var dirs: Array = []
	for t in mios:
		var o := otro_extremo(t, n)
		if pos(o).distance_to(p) < LARGO_MIN:
			return "La calle quedaría demasiado corta."
		dirs.append((pos(o) - p).normalized())
		# ángulos en el otro extremo
		var d_nuevo := (p - pos(o)).normalized()
		for t2 in tramos_de(o):
			if t2 == t:
				continue
			var d2 := (pos(otro_extremo(t2, o)) - pos(o)).normalized()
			if absf(d_nuevo.angle_to(d2)) < ANGULO_MIN:
				return "Ángulo demasiado cerrado con otra calle."
	for i in range(dirs.size()):
		for j in range(i + 1, dirs.size()):
			if absf((dirs[i] as Vector2).angle_to(dirs[j])) < ANGULO_MIN:
				return "Ángulo demasiado cerrado."
	for t in mios:
		var o := otro_extremo(t, n)
		for t2 in tramos:
			var d2: Dictionary = tramos[t2]
			if t2 == t or d2["a"] == n or d2["b"] == n or d2["a"] == o or d2["b"] == o:
				continue
			if Geometry2D.segment_intersects_segment(p, pos(o), pos(d2["a"]), pos(d2["b"])) != null:
				return "Cruzaría otra calle."
	return ""


func quitar_huerfanos() -> void:
	for n in nodos.keys():
		if grado(n) == 0:
			nodos.erase(n)


func conectar_con_cruces(a: int, b: int, carriles: int = 2, limite: float = 50.0) -> Array:
	## Dibuja el tramo a-b. Si cruza otras calles, las parte y crea una intersección en cada cruce.
	## Devuelve la lista de ids de los tramos creados (vacía si no se pudo).
	if puede_conectar(a, b) != "":
		return []
	var pa := pos(a)
	var pb := pos(b)
	var cortes: Array = []        # [t a lo largo de a-b, tramo cruzado, punto]
	for t in tramos.keys():
		var d: Dictionary = tramos[t]
		if d["a"] == a or d["a"] == b or d["b"] == a or d["b"] == b:
			continue
		var q: Variant = Geometry2D.segment_intersects_segment(pa, pb, pos(d["a"]), pos(d["b"]))
		if q != null:
			cortes.append([pa.distance_to(q), t, q])
	cortes.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	var puntos_nodo: Array = [a]
	for c in cortes:
		var existente := nodo_cercano(c[2], 2.0)
		puntos_nodo.append(existente if existente != -1 else dividir_tramo(c[1], c[2]))
	puntos_nodo.append(b)
	var creados: Array = []
	for i in range(puntos_nodo.size() - 1):
		var id := agregar_tramo(puntos_nodo[i], puntos_nodo[i + 1], carriles, limite)
		if id != -1:
			creados.append(id)
	return creados


func limpiar() -> void:
	nodos.clear()
	tramos.clear()
	_cambio()


func problemas() -> Array:
	## Lista de advertencias sobre la red (vacía si todo está en orden).
	var out: Array = []
	if tramos.is_empty():
		out.append("Dibuja al menos una calle.")
		return out
	var ext := extremos()
	if ext.size() < 2:
		out.append("Hacen falta al menos dos extremos (calles que salen del mapa) para que entren y salgan vehículos.")
	# conectividad: todos los extremos deben poder llegar a otro extremo
	if ext.size() >= 2:
		var visto := {ext[0]: true}
		var pila: Array = [ext[0]]
		while not pila.is_empty():
			var n: int = pila.pop_back()
			for t in tramos_de(n):
				var o := otro_extremo(t, n)
				if not visto.has(o):
					visto[o] = true
					pila.append(o)
		for e in ext:
			if not visto.has(e):
				out.append("Hay calles desconectadas del resto de la red.")
				break
	return out


# --------------------------------------------------
# Guardado
# --------------------------------------------------
func a_dict() -> Dictionary:
	var ns: Array = []
	for n in nodos:
		ns.append({"id": n, "x": snappedf(pos(n).x, 0.01), "z": snappedf(pos(n).y, 0.01), "verde": nodos[n]["verde"],
				"flujo": nodos[n].get("flujo", 100), "fases": nodos[n].get("fases", "pares")})
	var ts: Array = []
	for t in tramos:
		var d: Dictionary = tramos[t]
		ts.append({"id": t, "a": d["a"], "b": d["b"], "carriles": d["carriles"], "limite": d["limite"]})
	return {"nodos": ns, "tramos": ts}


func desde_dict(datos: Dictionary) -> bool:
	## Carga una red guardada. Devuelve false (sin tocar nada) si el contenido no es válido.
	if typeof(datos.get("nodos")) != TYPE_ARRAY or typeof(datos.get("tramos")) != TYPE_ARRAY:
		return false
	var nn: Dictionary = {}
	var tt: Dictionary = {}
	var max_n := 0
	var max_t := 0
	for n in datos["nodos"]:
		if typeof(n) != TYPE_DICTIONARY or not (n.has("id") and n.has("x") and n.has("z")):
			return false
		var id := int(n["id"])
		nn[id] = {"pos": Vector2(float(n["x"]), float(n["z"])), "verde": clampf(float(n.get("verde", 7.0)), 2.0, 30.0),
				"flujo": clampi(int(n.get("flujo", 100)), 0, 300),
				"fases": "uno" if str(n.get("fases", "pares")) == "uno" else "pares"}
		max_n = maxi(max_n, id)
	for t in datos["tramos"]:
		if typeof(t) != TYPE_DICTIONARY or not (t.has("id") and t.has("a") and t.has("b")):
			return false
		var id := int(t["id"])
		if not nn.has(int(t["a"])) or not nn.has(int(t["b"])):
			return false
		tt[id] = {"a": int(t["a"]), "b": int(t["b"]), "carriles": clampi(int(t.get("carriles", 2)), 1, CARRILES_MAX),
				"limite": clampf(float(t.get("limite", 50.0)), 10.0, 120.0)}
		max_t = maxi(max_t, id)
	nodos = nn
	tramos = tt
	_sig_nodo = max_n + 1
	_sig_tramo = max_t + 1
	_cambio()
	return true


func guardar(ruta: String) -> bool:
	var f := FileAccess.open(ruta, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(a_dict(), "  "))
	f.close()
	return true


func cargar(ruta: String) -> bool:
	if not FileAccess.file_exists(ruta):
		return false
	var f := FileAccess.open(ruta, FileAccess.READ)
	var datos: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(datos) != TYPE_DICTIONARY:
		return false
	return desde_dict(datos)


# --------------------------------------------------
# Ejemplos
# --------------------------------------------------
func ejemplo(nombre: String) -> void:
	limpiar()
	match nombre:
		"cruz":
			var c := agregar_nodo(Vector2(0, 0))
			for p in [Vector2(-110, 0), Vector2(110, 0), Vector2(0, -85), Vector2(0, 85)]:
				agregar_tramo(c, agregar_nodo(p), 2)
		"t":
			var c := agregar_nodo(Vector2(0, 0))
			for p in [Vector2(-110, 0), Vector2(110, 0), Vector2(0, 85)]:
				agregar_tramo(c, agregar_nodo(p), 2)
		"cuadricula":
			# 3 x 2 intersecciones unidas por calles; todas las puntas salen del mapa
			var xs := [-70.0, 0.0, 70.0]
			var zs := [-35.0, 35.0]
			var m: Dictionary = {}
			for i in range(xs.size()):
				for j in range(zs.size()):
					m[Vector2i(i, j)] = agregar_nodo(Vector2(xs[i], zs[j]))
			for i in range(xs.size()):
				for j in range(zs.size()):
					if i + 1 < xs.size():
						agregar_tramo(m[Vector2i(i, j)], m[Vector2i(i + 1, j)], 2)
					if j + 1 < zs.size():
						agregar_tramo(m[Vector2i(i, j)], m[Vector2i(i, j + 1)], 1)
			for j in range(zs.size()):
				agregar_tramo(m[Vector2i(0, j)], agregar_nodo(Vector2(-135, zs[j])), 2)
				agregar_tramo(m[Vector2i(xs.size() - 1, j)], agregar_nodo(Vector2(135, zs[j])), 2)
			for i in range(xs.size()):
				agregar_tramo(m[Vector2i(i, 0)], agregar_nodo(Vector2(xs[i], -95)), 1)
				agregar_tramo(m[Vector2i(i, zs.size() - 1)], agregar_nodo(Vector2(xs[i], 95)), 1)
		"curva":
			var a := agregar_nodo(Vector2(-120, -40))
			var b := agregar_nodo(Vector2(-30, -40))
			var c := agregar_nodo(Vector2(30, 20))
			var d := agregar_nodo(Vector2(30, 90))
			agregar_tramo(a, b, 2)
			agregar_tramo(b, c, 2)
			agregar_tramo(c, d, 2)
