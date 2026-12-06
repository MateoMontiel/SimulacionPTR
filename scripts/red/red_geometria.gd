class_name RedGeometria
extends RefCounted
## Geometría derivada de una RedModelo: por cada nodo sus brazos (ordenados por ángulo) y retranqueos,
## por cada tramo sus carriles (rectas) y por cada nodo los conectores (curvas) entre carriles de
## entrada y de salida, además de las fases del semáforo.
##
## Tráfico por la derecha. En el plano (x este, z sur) la derecha de una dirección d es (-d.y, d.x).
## Clave de un grupo de carriles: tramo * 2 + (0 si va de a hacia b, 1 si va de b hacia a).

const ANCHO_CARRIL := 3.6
const ANCHO_ACERA := 3.0
const EXTENSION := 90.0        # los extremos se prolongan para que los vehículos aparezcan fuera de la vista
const FILETE := 2.5            # radio aproximado de la esquina redondeada del asfalto
const CRUCE := 4.0             # profundidad de la senda peatonal / distancia entre el borde y la línea de parada
const LARGO_LIBRE_MIN := 5.0   # largo mínimo de carril entre dos nodos

var red: RedModelo
var brazos: Dictionary = {}        # nodo -> Array[Dictionary] (ordenados por ángulo)
var carriles: Dictionary = {}      # clave -> Array[Camino]
var conectores: Dictionary = {}    # nodo -> Array[Camino]
var fases: Dictionary = {}         # nodo -> Array[Array[int]] (índices de brazo que van en verde juntos)
var tramo_geo: Dictionary = {}     # tramo -> {"a","b": Vector2 (inicio/fin del asfalto), "dir", "largo", "hw"}
var poligonos_nodo: Dictionary = {}    # nodo -> {"asfalto": Array[Vector2], "aceras": Array[Array[Vector2]]}
var todos_los_carriles: Array = []
var todos_los_conectores: Array = []
var _conflictos: Dictionary = {}
var _por_entrada: Dictionary = {}     # id de carril -> {tramo de salida -> conector}


static func clave(t: int, hacia_b: bool) -> int:
	return t * 2 + (0 if hacia_b else 1)


func construir(r: RedModelo) -> void:
	red = r
	brazos.clear()
	carriles.clear()
	conectores.clear()
	fases.clear()
	tramo_geo.clear()
	poligonos_nodo.clear()
	todos_los_carriles.clear()
	todos_los_conectores.clear()
	_conflictos.clear()
	_por_entrada.clear()
	_lista_por_entrada.clear()
	for n in red.nodos:
		_armar_brazos(n)
	_ajustar_cortos()
	for n in red.nodos:
		_poligono_nodo(n)
	for t in red.tramos:
		_crear_carriles(t)
	for n in red.nodos:
		_vincular_brazos(n)
	for n in red.nodos:
		_crear_conectores(n)
		_crear_fases(n)


# --------------------------------------------------
# Brazos y retranqueos
# --------------------------------------------------
func _armar_brazos(n: int) -> void:
	var lista: Array = []
	var c := red.pos(n)
	for t in red.tramos_de(n):
		var o := red.otro_extremo(t, n)
		var d := (red.pos(o) - c).normalized()
		lista.append({"tramo": t, "dir": d, "ang": atan2(d.y, d.x), "hw": ANCHO_CARRIL * int(red.tramos[t]["carriles"]),
				"n": int(red.tramos[t]["carriles"]), "otro": o, "t": 0.0, "ts": 0.0, "sale": [], "entra": []})
	lista.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["ang"] < b["ang"])
	var grado := lista.size()
	for a in lista:
		a["t"] = 0.0
	if grado >= 2:
		var hw_max := 0.0
		for a in lista:
			hw_max = maxf(hw_max, a["hw"])
		for a in lista:
			a["t"] = 2.0
		for i in range(grado):
			var j := (i + 1) % grado
			var ai: Dictionary = lista[i]
			var aj: Dictionary = lista[j]
			var th := fposmod(float(aj["ang"]) - float(ai["ang"]), TAU)
			if th < PI - 0.02 and th > 0.05:
				var s := sin(th)
				var co := cos(th)
				var k_i := clampf((float(aj["hw"]) + float(ai["hw"]) * co) / s, 0.0, 5.0 * hw_max)
				var k_j := clampf((float(ai["hw"]) + float(aj["hw"]) * co) / s, 0.0, 5.0 * hw_max)
				ai["t"] = maxf(ai["t"], k_i + FILETE)
				aj["t"] = maxf(aj["t"], k_j + FILETE)
	for a in lista:
		a["ts"] = a["t"] + (CRUCE if grado >= 3 else 0.0)
	brazos[n] = lista


func _brazo_de(n: int, t: int) -> Dictionary:
	for a in brazos[n]:
		if a["tramo"] == t:
			return a
	return {}


func _ajustar_cortos() -> void:
	## Si un tramo es demasiado corto para los retranqueos de sus dos nodos, se reducen proporcionalmente.
	for t in red.tramos:
		var d: Dictionary = red.tramos[t]
		var largo := red.largo_tramo(t)
		var aa := _brazo_de(d["a"], t)
		var bb := _brazo_de(d["b"], t)
		var suma: float = float(aa["ts"]) + float(bb["ts"])
		var libre := largo - suma
		if libre < LARGO_LIBRE_MIN and suma > 0.0:
			var f := maxf(0.0, (largo - LARGO_LIBRE_MIN) / suma)
			aa["t"] = float(aa["t"]) * f
			aa["ts"] = float(aa["ts"]) * f
			bb["t"] = float(bb["t"]) * f
			bb["ts"] = float(bb["ts"]) * f


# --------------------------------------------------
# Polígonos del nodo (asfalto y aceras)
# --------------------------------------------------
func _curva_cuadratica(a: Vector2, k: Vector2, b: Vector2, seg: int = 8) -> Array:
	var out: Array = []
	for i in range(1, seg):
		var u := float(i) / seg
		out.append(a.lerp(k, u).lerp(k.lerp(b, u), u))
	return out


func _poligono_nodo(n: int) -> void:
	var lista: Array = brazos[n]
	var grado := lista.size()
	if grado < 2:
		poligonos_nodo[n] = {"asfalto": [], "aceras": []}
		return
	var c := red.pos(n)
	var pts: Array = []
	var aceras: Array = []
	for i in range(grado):
		var j := (i + 1) % grado
		var ai: Dictionary = lista[i]
		var aj: Dictionary = lista[j]
		var di: Vector2 = ai["dir"]
		var dj: Vector2 = aj["dir"]
		var si := Vector2(-di.y, di.x)
		var sj := Vector2(-dj.y, dj.x)
		var hwi: float = ai["hw"]
		var hwj: float = aj["hw"]
		var ti: float = ai["t"]
		var tj: float = aj["t"]
		var r_i := c + di * ti - si * hwi
		var l_i := c + di * ti + si * hwi
		var r_j := c + dj * tj - sj * hwj
		pts.append(r_i)
		pts.append(l_i)
		var th := fposmod(float(aj["ang"]) - float(ai["ang"]), TAU)
		var s := sin(th)
		var co := cos(th)
		if absf(th - PI) > 0.02 and absf(s) > 0.05:
			var k := (hwj + hwi * co) / s
			var kp := (hwj + ANCHO_ACERA + (hwi + ANCHO_ACERA) * co) / s
			var hw_max := maxf(hwi, hwj)
			k = clampf(k, -6.0 * hw_max, 5.0 * hw_max)
			kp = clampf(kp, -6.0 * hw_max, 5.0 * hw_max)
			var K := c + di * k + si * hwi
			var Kp := c + di * kp + si * (hwi + ANCHO_ACERA)
			if th < PI:
				var curva := _curva_cuadratica(l_i, K, r_j)
				pts.append_array(curva)
				# acera de la esquina: cuña entre el borde redondeado y el cordón exterior
				var poly: Array = [l_i, Kp, r_j]
				var inv := curva.duplicate()
				inv.reverse()
				poly.append_array(inv)
				aceras.append(poly)
			else:
				pts.append(K)
				aceras.append([l_i, l_i + si * ANCHO_ACERA, Kp, r_j - sj * ANCHO_ACERA, r_j, K])
	# el polígono debe cerrarse sin duplicar vértices consecutivos
	var limpio: Array = []
	for p in pts:
		if limpio.is_empty() or (p as Vector2).distance_to(limpio[limpio.size() - 1]) > 0.01:
			limpio.append(p)
	poligonos_nodo[n] = {"asfalto": limpio, "aceras": aceras}


# --------------------------------------------------
# Carriles
# --------------------------------------------------
func _crear_carriles(t: int) -> void:
	var d: Dictionary = red.tramos[t]
	var na: int = d["a"]
	var nb: int = d["b"]
	var pa := red.pos(na)
	var pb := red.pos(nb)
	var dir := (pb - pa).normalized()
	var largo := pa.distance_to(pb)
	var aa := _brazo_de(na, t)
	var bb := _brazo_de(nb, t)
	var grado_a := (brazos[na] as Array).size()
	var grado_b := (brazos[nb] as Array).size()
	var hw := ANCHO_CARRIL * int(d["carriles"])
	# asfalto: de la frontera del nodo A a la del nodo B (o la prolongación de un extremo)
	var a_asf := pa + dir * float(aa["t"]) if grado_a > 1 else pa - dir * EXTENSION
	var b_asf := pb - dir * float(bb["t"]) if grado_b > 1 else pb + dir * EXTENSION
		# carriles: de la línea de parada de A a la de B
	var a_ln := pa + dir * float(aa["ts"]) if grado_a > 1 else pa - dir * EXTENSION
	var b_ln := pb - dir * float(bb["ts"]) if grado_b > 1 else pb + dir * EXTENSION
	tramo_geo[t] = {"a": a_asf, "b": b_asf, "a_ln": a_ln, "b_ln": b_ln, "dir": dir, "largo": a_asf.distance_to(b_asf), "hw": hw}
	var vmax := float(d["limite"]) / 3.6
	for sentido in [true, false]:
		var lista: Array = []
		var dd := dir if sentido else -dir
		var ini := a_ln if sentido else b_ln
		var fin := b_ln if sentido else a_ln
		var der := Vector2(-dd.y, dd.x)
		for k in range(int(d["carriles"])):
			var off := der * (ANCHO_CARRIL * (k + 0.5))
			var cam := Camino.desde_puntos(PackedVector2Array([ini + off, fin + off]))
			cam.tramo = t
			cam.hacia_b = sentido
			cam.indice = k
			cam.nodo_ini = na if sentido else nb
			cam.nodo_fin = nb if sentido else na
			cam.vmax = vmax
			cam.etiqueta = "carril %d.%s%d" % [t, "ab" if sentido else "ba", k]
			lista.append(cam)
			todos_los_carriles.append(cam)
		carriles[clave(t, sentido)] = lista


func _vincular_brazos(n: int) -> void:
	var lista: Array = brazos[n]
	for idx in range(lista.size()):
		var a: Dictionary = lista[idx]
		var t: int = a["tramo"]
		var sale_ab: bool = red.tramos[t]["a"] == n          # si el nodo es "a", se sale yendo de a hacia b
		a["sale"] = carriles[clave(t, sale_ab)]
		a["entra"] = carriles[clave(t, not sale_ab)]
		for cam in a["entra"]:
			(cam as Camino).grupo = idx


# --------------------------------------------------
# Conectores
# --------------------------------------------------
static func clase_maniobra(dir_entrada: Vector2, dir_salida: Vector2) -> String:
	## "recto", "derecha", "izquierda" o "" (vuelta en U, no permitida). dir_entrada es el sentido en que
	## se llega al nodo y dir_salida el sentido en que se sale.
	var cruz := dir_entrada.x * dir_salida.y - dir_entrada.y * dir_salida.x
	var punto := dir_entrada.dot(dir_salida)
	var ang := atan2(cruz, punto)         # positivo = hacia la derecha (el eje z apunta hacia el sur)
	if absf(ang) > 2.7:
		return ""
	if absf(ang) <= 0.45:
		return "recto"
	return "derecha" if ang > 0.0 else "izquierda"


func maniobras_de_brazo(n: int, i: int) -> Dictionary:
	## {brazo de salida (índice) -> clase} para las salidas posibles desde el brazo i.
	var out: Dictionary = {}
	var lista: Array = brazos[n]
	var di: Vector2 = -(lista[i]["dir"] as Vector2)
	for j in range(lista.size()):
		if j == i:
			continue
		var c := clase_maniobra(di, lista[j]["dir"])
		if c != "":
			out[j] = c
	return out


func carril_permite(n: int, i: int, k: int, clase: String) -> bool:
	## ¿Puede el carril k del brazo i (entrante) hacer esa maniobra? (las flechas del pavimento)
	var lista: Array = brazos[n]
	var cant: int = lista[i]["n"]
	var clases := {}
	var posibles := maniobras_de_brazo(n, i)
	for j in posibles:
		clases[posibles[j]] = true
	if cant == 1 or lista.size() == 2 or clases.size() <= 1:
		return clases.has(clase)
	if clases.has("recto"):
		if clase == "recto":
			return true
		if clase == "derecha":
			return k >= cant - 1 - (1 if cant >= 4 else 0)
		return k <= (1 if cant >= 4 else 0)
	# sin salida recta (brazo terminal de una T): los primeros carriles giran a la izquierda, los últimos a la derecha
	if clase == "izquierda":
		return float(k) < cant / 2.0
	return float(k) >= cant / 2.0


func _carril_de_salida(k: int, cant_in: int, cant_out: int, clase: String) -> int:
	if clase == "derecha":
		return clampi(cant_out - 1 - (cant_in - 1 - k), 0, cant_out - 1)
	return clampi(k, 0, cant_out - 1)


func _crear_conectores(n: int) -> void:
	var lista: Array = brazos[n]
	var out: Array = []
	if lista.size() < 2:
		conectores[n] = out
		return
	for i in range(lista.size()):
		var entra: Array = lista[i]["entra"]
		var posibles := maniobras_de_brazo(n, i)
		for j in posibles:
			var clase: String = posibles[j]
			var sale: Array = lista[j]["sale"]
			for k in range(entra.size()):
				var ci: Camino = entra[k]
				var lo := _carril_de_salida(k, entra.size(), sale.size(), clase)
				var co: Camino = sale[lo]
				var cam := _conector(ci, co, clase)
				cam.nodo_ini = n
				cam.nodo_fin = n
				cam.legal = carril_permite(n, i, k, clase)
				cam.grupo = i
				cam.brazo_sal = j
				cam.etiqueta = "conector n%d %d.%d->%d.%d %s" % [n, i, k, j, lo, clase]
				out.append(cam)
				todos_los_conectores.append(cam)
				var idc := ci.get_instance_id()
				if not _por_entrada.has(idc):
					_por_entrada[idc] = {}
				_por_entrada[idc][co.tramo] = cam
	conectores[n] = out


func _conector(ci: Camino, co: Camino, clase: String) -> Camino:
	var p0 := ci.fin()
	var p1 := co.inicio()
	var t0 := ci.tangente(ci.largo)
	var t1 := co.tangente(0.0)
	var chord := p0.distance_to(p1)
	var h := chord * 0.4
	var q0 := p0 + t0 * h
	var q1 := p1 - t1 * h
	var seg := clampi(int(chord / 1.2), 4, 28)
	var pts := PackedVector2Array()
	for s in range(seg + 1):
		var u := float(s) / seg
		var a := p0.lerp(q0, u)
		var b := q0.lerp(q1, u)
		var c := q1.lerp(p1, u)
		pts.append(a.lerp(b, u).lerp(b.lerp(c, u), u))
	var cam := Camino.desde_puntos(pts)
	cam.es_conector = true
	cam.entrada = ci
	cam.salida = co
	cam.maniobra = clase
	# velocidad en la curva: aceleración lateral cómoda de 2,2 m/s²
	var curv := cam.curvatura_media()
	var vcur := ci.vmax if curv < 0.005 else sqrt(2.2 / curv)
	cam.vmax = clampf(minf(ci.vmax, vcur), 3.0, ci.vmax)
	return cam


func conector_de(carril: Camino, tramo_salida: int) -> Camino:
	## Conector que lleva del carril al tramo de salida (null si no existe).
	var d: Variant = _por_entrada.get(carril.get_instance_id())
	if d == null:
		return null
	return (d as Dictionary).get(tramo_salida)


func hay_conflicto(a: Camino, b: Camino) -> bool:
	## Dos conectores de un mismo nodo entran en conflicto si llegan al mismo carril o se cruzan.
	if a == b or a.entrada == b.entrada:
		return false
	if a.salida == b.salida:
		return true
	var k := _clave_par(a, b)
	if _conflictos.has(k):
		return _conflictos[k]
	var r := a.distancia_minima(b, 2.6) < 2.6
	_conflictos[k] = r
	return r


func _clave_par(a: Camino, b: Camino) -> int:
	var ia := a.get_instance_id()
	var ib := b.get_instance_id()
	return hash([mini(ia, ib), maxi(ia, ib)])


# --------------------------------------------------
# Fases del semáforo
# --------------------------------------------------
func _crear_fases(n: int) -> void:
	var lista: Array = brazos[n]
	var out: Array = []
	if lista.size() < 3:
		fases[n] = out
		return
	var usado := {}
	if str(red.nodos[n].get("fases", "pares")) == "uno":
		for i in range(lista.size()):                  # un brazo por vez: más lento pero sin conflictos
			out.append([i])
		fases[n] = out
		return
	for i in range(lista.size()):
		if usado.has(i):
			continue
		usado[i] = true
		var mejor := -1
		var dmin := 0.6
		for j in range(lista.size()):
			if usado.has(j):
				continue
			var df := absf(absf(angle_difference(float(lista[i]["ang"]), float(lista[j]["ang"]))) - PI)
			if df < dmin:
				dmin = df
				mejor = j
		if mejor != -1:
			usado[mejor] = true
			out.append([i, mejor])
		else:
			out.append([i])
	fases[n] = out


var _lista_por_entrada: Dictionary = {}     # id de carril -> Array de conectores (cache de _por_entrada)


func hermanos_de(c: Camino) -> Array:
	## Conectores que salen del mismo carril de entrada que el conector `c` (se abren en abanico).
	if c.entrada == null:
		return []
	return conectores_de_carril(c.entrada)


func conectores_de_carril(carril: Camino) -> Array:
	var id := carril.get_instance_id()
	if not _lista_por_entrada.has(id):
		_lista_por_entrada[id] = (_por_entrada.get(id, {}) as Dictionary).values()
	return _lista_por_entrada[id]


func brazo_de_conector(c: Camino) -> int:
	return c.grupo


func es_semaforizado(n: int) -> bool:
	return (fases[n] as Array).size() >= 2


# --------------------------------------------------
# Utilidades
# --------------------------------------------------
func carriles_de(t: int, hacia_b: bool) -> Array:
	return carriles[clave(t, hacia_b)]


func limites() -> Rect2:
	var r := Rect2(Vector2.ZERO, Vector2.ZERO)
	var primero := true
	for n in red.nodos:
		var p := red.pos(n)
		if primero:
			r = Rect2(p, Vector2.ZERO)
			primero = false
		else:
			r = r.expand(p)
	return r
