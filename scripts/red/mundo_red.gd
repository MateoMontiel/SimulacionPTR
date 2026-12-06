class_name MundoRed
extends Mundo
## Escenario 3D de una red de calles: asfalto, veredas, marcas viales (líneas, sendas, flechas),
## farolas, árboles y edificios en los espacios libres. Reutiliza los materiales y el ambiente de
## `Mundo`. Las calles se reconstruyen en cada cambio; los edificios (más costosos) aparte, para poder
## hacerlo con retraso mientras se edita.

var geo: RedGeometria = null
var _mal_edif: MeshInstance3D = null
var _centro_det: Vector2 = Vector2(1.0e6, 1.0e6)
var _grilla: Dictionary = {}              # celda (Vector2i) -> Array de [punto, margen]
const CELDA := 24.0
const AREA := Rect2(-230.0, -170.0, 460.0, 340.0)


func _centro() -> Vector2:
	return _centro_det


func reconstruir(_semilla: int = 20260) -> void:
	reconstruir_calles()


# --------------------------------------------------
# Calles
# --------------------------------------------------
func reconstruir_calles() -> void:
	_rng.seed = 20260
	_arboles.clear()
	for l in _luces_farolas:
		l.queue_free()
	_luces_farolas.clear()
	_farolas.clear()

	var c := _constructor()
	c.suelo("lote", Rect2(-600.0, -500.0, 1200.0, 1000.0), -0.06, Color(0.33, 0.44, 0.30))
	if geo != null and not geo.red.vacia():
		for t in geo.tramo_geo:
			_asfalto_tramo(c, t)
		for n in geo.red.nodos:
			var pg: Dictionary = geo.poligonos_nodo[n]
			if (pg["asfalto"] as Array).size() >= 3:
				c.poligono("asfalto", pg["asfalto"], 0.0, C_ASFALTO, 6.0)
			for poly in pg["aceras"]:
				c.prisma_poligono("vereda", poly, 0.0, ALTO_VEREDA, C_CORDON, C_VEREDA)
		for t in geo.tramo_geo:
			_marcas_tramo(c, t)
		for n in geo.red.nodos:
			_marcas_nodo(c, n)
		_mobiliario(c)
	if _malla == null:
		_malla = MeshInstance3D.new()
		add_child(_malla)
	_malla.mesh = c.malla()
	_construir_charcos_red()
	aplicar_ambiente()


func _banda(c: Constructor3D, p0: Vector2, p1: Vector2, ancho: float, y: float, color: Color) -> void:
	var d := p1 - p0
	if d.length_squared() < 1e-6:
		return
	var n := Vector2(-d.y, d.x).normalized() * (ancho / 2.0)
	c.cara("marcas", Vector3(p0.x - n.x, y, p0.y - n.y), Vector3(p1.x - n.x, y, p1.y - n.y),
			Vector3(p1.x + n.x, y, p1.y + n.y), Vector3(p0.x + n.x, y, p0.y + n.y), color, Vector3.UP)


func _asfalto_tramo(c: Constructor3D, t: int) -> void:
	var g: Dictionary = geo.tramo_geo[t]
	var a: Vector2 = g["a"]
	var b: Vector2 = g["b"]
	var dir: Vector2 = g["dir"]
	var hw: float = g["hw"]
	var der := Vector2(-dir.y, dir.x)
	c.cara("asfalto", Vector3(a.x - der.x * hw, 0.0, a.y - der.y * hw), Vector3(b.x - der.x * hw, 0.0, b.y - der.y * hw),
			Vector3(b.x + der.x * hw, 0.0, b.y + der.y * hw), Vector3(a.x + der.x * hw, 0.0, a.y + der.y * hw), C_ASFALTO, Vector3.UP,
			(a - der * hw) / 6.0, (b - der * hw) / 6.0, (b + der * hw) / 6.0, (a + der * hw) / 6.0)
	for lado in [-1.0, 1.0]:
		var o0: float = lado * hw
		var o1: float = lado * (hw + RedGeometria.ANCHO_ACERA)
		c.prisma("vereda", [a + der * o0, a + der * o1, b + der * o1, b + der * o0], 0.0, ALTO_VEREDA, C_CORDON, C_VEREDA)


func _marcas_tramo(c: Constructor3D, t: int) -> void:
	var g: Dictionary = geo.tramo_geo[t]
	var a: Vector2 = g["a_ln"]
	var b: Vector2 = g["b_ln"]
	var dir: Vector2 = g["dir"]
	var hw: float = g["hw"]
	var n: int = int(geo.red.tramos[t]["carriles"])
	var der := Vector2(-dir.y, dir.x)
	var largo := a.distance_to(b)
	var y := 0.012
	# doble línea amarilla central
	for off in [-0.13, 0.13]:
		_banda(c, a + der * off, b + der * off, 0.12, y, C_AMARILLA)
	# bordes de calzada
	for lado in [-1.0, 1.0]:
		_banda(c, a + der * (lado * (hw - 0.3)), b + der * (lado * (hw - 0.3)), 0.14, y, C_LINEA)
	# divisiones entre carriles del mismo sentido: discontinuas, continuas cerca de las líneas de parada
	for k in range(1, n):
		for lado in [-1.0, 1.0]:
			var off: float = lado * RedGeometria.ANCHO_CARRIL * k
			var s := 0.0
			while s + 3.0 <= largo:
				var cerca := s < 10.0 or s + 3.0 > largo - 10.0
				if cerca:
					_banda(c, a + dir * s + der * off, a + dir * minf(s + 3.0, largo) + der * off, 0.14, y, C_LINEA)
				elif int(s / 3.0) % 2 == 0:
					_banda(c, a + dir * s + der * off, a + dir * (s + 3.0) + der * off, 0.14, y, C_LINEA)
				s += 3.0


func _marcas_nodo(c: Constructor3D, n: int) -> void:
	var lista: Array = geo.brazos[n]
	if lista.size() < 3:
		return
	var pc := geo.red.pos(n)
	var y := 0.012
	for i in range(lista.size()):
		var a: Dictionary = lista[i]
		var dir: Vector2 = a["dir"]
		var s := Vector2(-dir.y, dir.x)
		var hw: float = a["hw"]
		var t: float = a["t"]
		var ts: float = a["ts"]
		# senda peatonal: franjas paralelas a la calle
		var u := -hw + 0.7
		while u < hw - 0.5:
			_banda(c, pc + dir * (t + 0.6) + s * u, pc + dir * (ts - 0.6) + s * u, 0.5, y, C_LINEA)
			u += 1.0
		# línea de parada sobre los carriles que entran
		var entra: Array = a["entra"]
		var e0: Vector2 = (entra[0] as Camino).fin()
		var en: Vector2 = (entra[entra.size() - 1] as Camino).fin()
		var avance: Vector2 = (entra[0] as Camino).tangente(0.0)
		var u_dir := (en - e0).normalized() if entra.size() > 1 else Vector2(-avance.y, avance.x)
		var p_ini := e0 - u_dir * (RedGeometria.ANCHO_CARRIL / 2.0) - avance * 0.35
		var p_fin := en + u_dir * (RedGeometria.ANCHO_CARRIL / 2.0) - avance * 0.35
		_banda(c, p_ini, p_fin, 0.45, y, C_LINEA)
		# flechas
		for lane: Camino in entra:
			var recto := false
			var izq := false
			var der := false
			for con: Camino in geo.conectores[n]:
				if con.entrada == lane and con.legal:
					recto = recto or con.maniobra == "recto"
					izq = izq or con.maniobra == "izquierda"
					der = der or con.maniobra == "derecha"
			if recto and not izq and not der:
				continue
			var tg := lane.tangente(0.0)
			var pos := lane.fin() - tg * 7.5
			_flecha(c, pos, atan2(tg.y, tg.x), recto, izq, der)


func _mobiliario(c: Constructor3D) -> void:
	## Farolas y árboles a lo largo de las calles. Sólo las farolas cercanas a las intersecciones llevan luz.
	var con_luz: Array = []
	for t in geo.red.tramos:
		var d: Dictionary = geo.red.tramos[t]
		var pa := geo.red.pos(d["a"])
		var pb := geo.red.pos(d["b"])
		var dir := (pb - pa).normalized()
		var largo := pa.distance_to(pb)
		var aa := geo._brazo_de(d["a"], t)
		var bb := geo._brazo_de(d["b"], t)
		var s0: float = float(aa["ts"]) + 8.0
		var s1: float = largo - float(bb["ts"]) - 8.0
		var hw: float = ANCHO_ACERA_REF * 0.0 + RedGeometria.ANCHO_CARRIL * int(d["carriles"])
		var der := Vector2(-dir.y, dir.x)
		var lado := 1.0
		var s := s0
		while s <= s1:
			var p := pa + dir * s + der * (lado * (hw + 1.3))
			var cerca: bool = s < s0 + 12.0 or s > s1 - 12.0
			_farola(c, p, -der * lado, cerca and geo.red.grado(d["a" if s < s0 + 12.0 else "b"]) >= 3)
			# árbol en la acera de enfrente, entre farolas
			var sa := s + 16.0
			if sa <= s1 and absf(sa - s0) > 6.0:
				_agregar_arbol(c, pa + dir * sa + der * (-lado * (hw + 1.8)), _rng.randf_range(1.5, 2.2))
			lado = -lado
			s += 32.0


const ANCHO_ACERA_REF := 3.0


func _farola(c: Constructor3D, p: Vector2, hacia: Vector2, con_luz: bool) -> void:
	var y := ALTO_VEREDA
	var color := Color(0.22, 0.23, 0.26)
	c.cilindro("color", Vector3(p.x, y, p.y), 0.09, 6.6, color, 6)
	var yaw := -atan2(hacia.y, hacia.x)
	c.caja("color", Vector3(p.x + hacia.x * 0.75, y + 6.6, p.y + hacia.y * 0.75), Vector3(1.5, 0.12, 0.12), color, yaw)
	var cabeza := Vector3(p.x + hacia.x * 1.5, y + 6.65, p.y + hacia.y * 1.5)
	c.caja("lampara", cabeza, Vector3(0.7, 0.14, 0.7), Color(1.0, 0.95, 0.8))
	_farolas.append(cabeza)
	if con_luz and _luces_farolas.size() < 10:
		var luz := OmniLight3D.new()
		luz.position = cabeza - Vector3(0, 0.3, 0)
		luz.omni_range = 17.0
		luz.light_energy = 2.4
		luz.light_color = Color(1.0, 0.82, 0.52)
		luz.omni_attenuation = 1.3
		luz.shadow_enabled = false
		luz.visible = false
		add_child(luz)
		_luces_farolas.append(luz)


func _construir_charcos_red() -> void:
	if _charcos == null:
		_charcos = MeshInstance3D.new()
		add_child(_charcos)
	var c := Constructor3D.new()
	c.registrar("charco", _mat["charco"])
	if geo != null and not geo.red.vacia():
		var rng := RandomNumberGenerator.new()
		rng.seed = 99
		var ids := geo.tramo_geo.keys()
		for i in range(40):
			var t: int = ids[rng.randi() % ids.size()]
			var g: Dictionary = geo.tramo_geo[t]
			var a: Vector2 = g["a_ln"]
			var b: Vector2 = g["b_ln"]
			var dir: Vector2 = g["dir"]
			var der := Vector2(-dir.y, dir.x)
			var p := a.lerp(b, rng.randf()) + der * rng.randf_range(-float(g["hw"]) + 1.0, float(g["hw"]) - 1.0)
			var rx := rng.randf_range(0.8, 2.2)
			var rz := rng.randf_range(0.5, 1.2)
			var yaw := atan2(dir.y, dir.x)
			var centro := Vector3(p.x, 0.016, p.y)
			for k in range(14):
				var a0 := TAU * k / 14.0
				var a1 := TAU * (k + 1) / 14.0
				var q0 := Vector2(cos(a0) * rx, sin(a0) * rz).rotated(yaw)
				var q1 := Vector2(cos(a1) * rx, sin(a1) * rz).rotated(yaw)
				c.triangulo("charco", centro, centro + Vector3(q0.x, 0.0, q0.y), centro + Vector3(q1.x, 0.0, q1.y), Color(0.06, 0.07, 0.10), Vector3.UP)
	_charcos.mesh = c.malla()


# --------------------------------------------------
# Edificios
# --------------------------------------------------
func _preparar_grilla() -> void:
	_grilla.clear()
	if geo == null:
		return
	for t in geo.tramo_geo:
		var g: Dictionary = geo.tramo_geo[t]
		var a: Vector2 = g["a"]
		var b: Vector2 = g["b"]
		var margen: float = float(g["hw"]) + RedGeometria.ANCHO_ACERA + 1.5
		var largo := a.distance_to(b)
		var s := 0.0
		while s <= largo + 1.0:
			var p := a.lerp(b, minf(s / maxf(largo, 0.01), 1.0))
			var k := Vector2i(floori(p.x / CELDA), floori(p.y / CELDA))
			if not _grilla.has(k):
				_grilla[k] = []
			_grilla[k].append([p, margen])
			s += 2.0
	# las intersecciones ocupan más: se agregan puntos del polígono de cada nodo
	for n in geo.red.nodos:
		var p := geo.red.pos(n)
		var m := 0.0
		for a in geo.brazos[n]:
			m = maxf(m, float(a["t"]) + float(a["hw"]))
		var k := Vector2i(floori(p.x / CELDA), floori(p.y / CELDA))
		if not _grilla.has(k):
			_grilla[k] = []
		_grilla[k].append([p, m + RedGeometria.ANCHO_ACERA + 1.5])


func _distancia_a_calles(r: Rect2) -> float:
	## Holgura entre el rectángulo y la calle más cercana (negativa si la toca).
	var mejor := 1.0e9
	var c0 := Vector2i(floori((r.position.x - 40.0) / CELDA), floori((r.position.y - 40.0) / CELDA))
	var c1 := Vector2i(floori((r.end.x + 40.0) / CELDA), floori((r.end.y + 40.0) / CELDA))
	for i in range(c0.x, c1.x + 1):
		for j in range(c0.y, c1.y + 1):
			var k := Vector2i(i, j)
			if not _grilla.has(k):
				continue
			for m in _grilla[k]:
				var p: Vector2 = m[0]
				var qx := clampf(p.x, r.position.x, r.end.x)
				var qy := clampf(p.y, r.position.y, r.end.y)
				var d := p.distance_to(Vector2(qx, qy)) - float(m[1]) - 1.0
				if d < mejor:
					mejor = d
	return mejor


func reconstruir_edificios() -> void:
	if _mal_edif == null:
		_mal_edif = MeshInstance3D.new()
		add_child(_mal_edif)
	_edificios.clear()
	var c := _constructor()
	if geo != null and not geo.red.vacia():
		_preparar_grilla()
		_rng.seed = 777
		var paso := 15.0
		var x := AREA.position.x
		while x < AREA.end.x:
			var z := AREA.position.y
			while z < AREA.end.y:
				_lote(c, Vector2(x + _rng.randf_range(0.0, 3.0), z + _rng.randf_range(0.0, 3.0)), paso)
				z += paso
			x += paso
	_mal_edif.mesh = c.malla()
	aplicar_ambiente()


func _lote(c: Constructor3D, origen: Vector2, paso: float) -> void:
	var ancho := _rng.randf_range(8.0, paso - 2.0)
	var prof := _rng.randf_range(8.0, paso - 2.0)
	var r := Rect2(origen, Vector2(ancho, prof))
	var holgura := _distancia_a_calles(r)
	if holgura < 0.5:
		return
	# no se edifica lejos de toda calle (el paisaje lejano queda vacío)
	if holgura > 70.0:
		return
	var alt := _rng.randf_range(6.0, 11.0) + clampf((holgura - 8.0) / 40.0, 0.0, 1.0) * _rng.randf_range(2.0, 22.0)
	c.prisma("vereda", [r.position - Vector2(0.8, 0.8), Vector2(r.end.x + 0.8, r.position.y - 0.8), r.end + Vector2(0.8, 0.8), Vector2(r.position.x - 0.8, r.end.y + 0.8)], 0.0, ALTO_VEREDA, C_CORDON, C_VEREDA)
	_centro_det = r.get_center() if holgura < 30.0 else Vector2(1.0e6, 1.0e6)
	_agregar_edificio(c, r, alt)
