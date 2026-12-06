class_name SimulacionRed
extends Node3D
## Simulación del tránsito sobre una red de calles dibujada por el usuario.
## Paso fijo de 1/60 s. Cada vehículo sigue una ruta (camino más corto entre dos extremos) por carriles
## y conectores; el avance es el modelo IDM respecto del vehículo de adelante, de la línea de parada
## (semáforo o reserva de cruce denegada) y de los límites de velocidad de las curvas.

signal aviso(texto: String)

const DT := 1.0 / 60.0
const S0 := 2.0                 # distancia mínima entre vehículos detenidos (m)
const T_SEG := 1.3              # tiempo de seguimiento deseado (s)
const ALCANCE := 90.0           # hasta dónde se mira hacia adelante (m)

var geo: RedGeometria = null
var red: RedModelo = null
var vehiculos: Array = []
var nodos_rt: Dictionary = {}           # nodo -> NodoRed
var activa: bool = false
var caudal: float = 14.0                # vehículos por minuto por cada extremo
var escala_tiempo: int = 1
var tiempo: float = 0.0
var salidas: int = 0
var espera_total: float = 0.0
var hay_choques: bool = false
var peatones: GestorPeatonesRed = GestorPeatonesRed.new()
var stats: EstadisticasRed = EstadisticasRed.new()
var efectos: Efectos = null
var intervalo_ambulancia: float = 45.0
var proxima_ambulancia: float = 30.0
var escala_choques: float = 3.0         # multiplica la probabilidad de distracción
var cola_choques: Array = []            # [t, texto] avisos recientes

var _acum: Dictionary = {}              # extremo -> acumulador de aparición
var _arboles_ruta: Dictionary = {}      # origen -> {"prev", "dist"}
var _version_rutas: int = -1


func _init() -> void:
	efectos = Efectos.new()
	efectos.name = "Efectos"
	add_child(efectos)
	peatones.contenedor = self


func iniciar(g: RedGeometria) -> void:
	detener()
	geo = g
	red = g.red
	nodos_rt.clear()
	for n in red.nodos:
		nodos_rt[n] = NodoRed.new(geo, n, float(red.nodos[n]["verde"]))
		(nodos_rt[n] as NodoRed).gestor_peatones = peatones
	peatones.preparar(geo)
	peatones.activo = Ajustes.peatones_activados
	stats.reiniciar()
	stats.descripcion = "%d nodos, %d tramos" % [red.nodos.size(), red.tramos.size()]
	proxima_ambulancia = intervalo_ambulancia * randf_range(0.4, 0.8)
	hay_choques = false
	cola_choques.clear()
	_acum.clear()
	for e in red.extremos():
		_acum[e] = randf()
	_arboles_ruta.clear()
	tiempo = 0.0
	salidas = 0
	espera_total = 0.0
	activa = true


func detener() -> void:
	activa = false
	peatones.limpiar()
	if efectos != null:
		efectos.limpiar()
	for v: VehiculoRed in vehiculos:
		v.queue_free()
	vehiculos.clear()
	_rutas_por_vehiculo.clear()
	nodos_rt.clear()


func paso() -> void:
	if not activa or Ajustes.pausado:
		return
	for i in range(escala_tiempo):
		_paso_dt()


func _paso_dt() -> void:
	tiempo += DT
	_preparar_emergencias()
	for n in nodos_rt:
		(nodos_rt[n] as NodoRed).actualizar(DT)
	peatones.activo = Ajustes.peatones_activados
	peatones.actualizar(DT, nodos_rt)
	_aparecer()
	_programar_ambulancia()
	for v: VehiculoRed in vehiculos:
		if not v.eliminar:
			_mover(v)
	if Ajustes.choques_activados:
		_detectar_choques()
	efectos.paso()
	stats.muestrear_red(self)
	var vivos: Array = []
	for v: VehiculoRed in vehiculos:
		if v.eliminar:
			_retirar(v)
		else:
			vivos.append(v)
			v.sincronizar()
	vehiculos = vivos


func _retirar(v: VehiculoRed) -> void:
	if v.camino != null:
		v.camino.vehiculos.erase(v)
	_liberar_reservas(v)
	_rutas_por_vehiculo.erase(v.id)
	v.queue_free()


func _liberar_reservas(v: VehiculoRed) -> void:
	## Si el vehículo desaparece con permisos pendientes, se devuelven.
	if v.camino == null:
		return
	if v.liberar != null:
		(nodos_rt[v.liberar.nodo_ini] as NodoRed).libero_conector(v.liberar)
		v.liberar = null
	if v.camino.es_conector:
		var rt: NodoRed = nodos_rt[v.camino.nodo_ini]
		rt.libero_conector(v.camino)
	elif v.concedido and v.plan != null:
		var rt2: NodoRed = nodos_rt[v.camino.nodo_fin]
		rt2.libero_conector(v.plan)
		rt2.entro_en_salida(v.plan)


# --------------------------------------------------
# Rutas y aparición
# --------------------------------------------------
func _arbol_desde(origen: int) -> Dictionary:
	if _version_rutas != red.version:
		_arboles_ruta.clear()
		_version_rutas = red.version
	if _arboles_ruta.has(origen):
		return _arboles_ruta[origen]
	var dist: Dictionary = {origen: 0.0}
	var prev: Dictionary = {}
	var abiertos: Array = [origen]
	while not abiertos.is_empty():
		var mejor := 0
		for i in range(abiertos.size()):
			if dist[abiertos[i]] < dist[abiertos[mejor]]:
				mejor = i
		var u: int = abiertos[mejor]
		abiertos.remove_at(mejor)
		for t in red.tramos_de(u):
			var w := red.otro_extremo(t, u)
			var nd: float = dist[u] + red.largo_tramo(t)
			if not dist.has(w) or nd < dist[w] - 0.001:
				dist[w] = nd
				prev[w] = u
				if not (w in abiertos):
					abiertos.append(w)
	var r := {"prev": prev, "dist": dist}
	_arboles_ruta[origen] = r
	return r


func ruta_aleatoria(origen: int) -> Array:
	var arbol := _arbol_desde(origen)
	var destinos: Array = []
	for e in red.extremos():
		if e != origen and arbol["dist"].has(e):
			destinos.append(e)
	if destinos.is_empty():
		return []
	var destino: int = destinos[randi() % destinos.size()]
	var ruta: Array = [destino]
	while ruta[0] != origen:
		ruta.push_front(arbol["prev"][ruta[0]])
	return ruta


func _aparecer() -> void:
	for e in _acum:
		var lam := caudal * float(red.nodos[e].get("flujo", 100)) / 100.0 / 60.0 * DT
		_acum[e] = minf(float(_acum[e]) + lam, 2.0)
		if float(_acum[e]) >= 1.0 and _intentar_aparecer(e):
			_acum[e] = float(_acum[e]) - 1.0


func _intentar_aparecer(extremo: int, tipo: String = "") -> bool:
	var ruta := ruta_aleatoria(extremo)
	if ruta.size() < 2:
		return false
	var tramos: Array = []
	for i in range(ruta.size() - 1):
		tramos.append(red.tramo_entre(ruta[i], ruta[i + 1]))
	var t0: int = tramos[0]
	var sale_ab: bool = red.tramos[t0]["a"] == extremo
	var lanes: Array = geo.carriles_de(t0, sale_ab)
	# carriles desde los que se puede hacer la primera maniobra
	var utiles: Array = []
	for lane: Camino in lanes:
		var ok := true
		if tramos.size() >= 2:
			var con := geo.conector_de(lane, tramos[1])
			ok = con != null and con.legal
		if ok:
			utiles.append(lane)
	if utiles.is_empty():
		utiles = lanes
	utiles.shuffle()
	var v := VehiculoRed.new(tipo)
	for lane: Camino in utiles:
		var libre := true
		for w: VehiculoRed in lane.vehiculos:
			if w.s - w.largo / 2.0 < v.largo + 4.0 + 0.5 * w.v:
				libre = false
				break
		if not libre:
			continue
		v.nodos = ruta
		v.camino = lane
		v.s = v.largo / 2.0 + 0.3
		v.k = 1
		v.v = minf(v.velocidad_deseada(), 8.0)
		v.yaw = atan2(lane.tangente(0.0).y, lane.tangente(0.0).x)
		if Ajustes.choques_activados and not v.prioridad:
			var f := Ajustes.c_factor_lluvia if Ajustes.clima == "lluvia" else 1.0
			if randf() < 0.012 * f:
				v.imprudente = "semaforo"
			elif randf() < 0.05 * f:
				v.imprudente = "giro"
		lane.vehiculos.append(v)
		_rutas_por_vehiculo[v.id] = tramos
		add_child(v)
		v.reiniciar_interpolacion()
		vehiculos.append(v)
		return true
	v.free()
	return false


var _rutas_por_vehiculo: Dictionary = {}     # id de vehículo -> tramos de su ruta


func _tramos_de(v: VehiculoRed) -> Array:
	return _rutas_por_vehiculo[v.id]


# --------------------------------------------------
# Camino siguiente y líder
# --------------------------------------------------
func _siguiente(v: VehiculoRed, c: Camino, kk: int) -> Array:
	## Camino que sigue a `c` en la ruta de `v` (y el índice de nodo correspondiente), o [null, kk].
	if c.es_conector:
		return [c.salida, kk + 1]
	if kk >= v.nodos.size() - 1:
		return [null, kk]
	var con := geo.conector_de(c, (_tramos_de(v) as Array)[kk])
	return [con, kk]


func _buscar_lider(v: VehiculoRed) -> Dictionary:
	var c: Camino = v.camino
	var kk := v.k
	var d_ini := -v.s                 # distancia del centro de v al inicio del camino c
	for _i in range(6):
		var mejor: VehiculoRed = null
		var mejor_d := 1.0e9
		for w: VehiculoRed in c.vehiculos:
			if w == v or (v.prioridad and w.cede and not w.chocado and w.cede_lado != 0 and not c.es_conector and c.largo - w.s > 16.0
					and absf(w.lat - v.lat) >= _separacion_necesaria(v, w)):
				continue                          # la ambulancia pasa junto a quien se apartó
			var dw := d_ini + w.s
			if dw > 0.01 and dw < mejor_d:
				mejor_d = dw
				mejor = w
		# un vehículo del carril de la izquierda que se aparta hacia la derecha invade este carril
		if _i == 0 and not c.es_conector and c.indice > 0:
			var vecinos: Array = geo.carriles_de(c.tramo, c.hacia_b)
			for w: VehiculoRed in (vecinos[c.indice - 1] as Camino).vehiculos:
				if w.cede and w.cede_lado == 1 and w.lat + (w.anch + v.anch) / 2.0 > RedGeometria.ANCHO_CARRIL - 0.2:
					var dw2 := d_ini + w.s
					if dw2 > 0.01 and dw2 < mejor_d:
						mejor_d = dw2
						mejor = w
		# vehículos que ya tomaron otro conector del mismo carril de entrada y aún no se separaron
		var hermanos: Array = geo.hermanos_de(c) if c.es_conector else geo.conectores_de_carril(c)
		var base := d_ini + (0.0 if c.es_conector else c.largo)
		for sc: Camino in hermanos:
			if sc == c:
				continue
			for w: VehiculoRed in sc.vehiculos:
				if w != v and w.s < 16.0:
					var dh := base + w.s
					if dh > 0.01 and dh < mejor_d:
						mejor_d = dh
						mejor = w
		if mejor != null:
			return {"gap": mejor_d - (v.largo + mejor.largo) / 2.0, "v": mejor.v}
		d_ini += c.largo
		if d_ini > ALCANCE:
			break
		var sig := _siguiente(v, c, kk)
		if sig[0] == null:
			break
		c = sig[0]
		kk = sig[1]
	return {}


func _idm(v: VehiculoRed, gap: float, vl: float, v0: float) -> float:
	var t_seg := T_SEG * (Ajustes.idm_f_T_lluvia if Ajustes.clima == "lluvia" else 1.0)
	var dv := v.v - vl
	var s_estrella := S0 + maxf(0.0, v.v * t_seg + v.v * dv / (2.0 * sqrt(v.a_max * v.b_conf)))
	var a := v.a_max * (1.0 - pow(v.v / maxf(v0, 0.5), 4.0) - pow(s_estrella / maxf(gap, 0.1), 2.0))
	return maxf(a, -9.0)


# --------------------------------------------------
# Movimiento
# --------------------------------------------------
func _mover(v: VehiculoRed) -> void:
	if v.chocado:
		_mover_chocado(v)
		return
	var c := v.camino
	var v0 := v.velocidad_deseada()
	# distracción: durante unos segundos no ve al vehículo de adelante
	v.distraccion_reciente = maxf(0.0, v.distraccion_reciente - DT)
	if v.distraido > 0.0:
		v.distraido = maxf(0.0, v.distraido - DT)
		if v.distraido == 0.0:
			v.distraccion_reciente = 3.0
	elif Ajustes.choques_activados and not v.prioridad and v.v > 3.0:
		var p_d: float = Ajustes.c_prob_distr * escala_choques * (Ajustes.c_factor_lluvia if Ajustes.clima == "lluvia" else 1.0)
		if randf() < p_d * DT:
			v.distraido = randf_range(1.5, 3.5)
	if v.cede:
		v0 = minf(v0, 2.5)                      # se aparta y casi se detiene
	var a := v.a_max * (1.0 - pow(v.v / maxf(v0, 0.5), 4.0))
	if v.distraido <= 0.0:
		var lider := _buscar_lider(v)
		if not lider.is_empty():
			a = minf(a, _idm(v, lider["gap"], lider["v"], v0))
	var gap_linea := _obstaculo_linea(v)
	if gap_linea >= 0.0:
		a = minf(a, _idm(v, gap_linea, 0.0, v0))
	# curvas y cambios de límite más adelante
	if not c.es_conector:
		var sig := _siguiente(v, c, v.k)
		var cs: Camino = sig[0]
		if cs != null and cs.vmax < v.v:
			var d := maxf(0.5, c.largo - v.s - v.largo / 2.0)
			var v_perm := sqrt(cs.vmax * cs.vmax + 2.0 * v.b_conf * d)
			if v.v > v_perm:
				a = minf(a, -v.b_conf)
	v.acel = a
	v.v = maxf(0.0, v.v + a * DT)
	var ds := v.v * DT
	v.s += ds
	v.distancia_recorrida += ds
	v.edad += DT
	if v.v < 0.5:
		v.parado_s += DT
		v.parado_total += DT
		espera_total += DT
	else:
		v.parado_s = 0.0
	# desplazamiento lateral: se aparta (a la derecha) o rebasa (a la izquierda) cuando hay una ambulancia
	v.lat_obj = v.cede_lado * v.cede_mag if v.cede else 0.0
	if v.prioridad:
		if _apartado_adelante(v) != null:
			v.lat_obj = -LAT_PASO
	if v.prioridad and not v.camino.es_conector and v.camino.largo - v.s < 14.0 and not _junto_a_apartado(v):
		v.lat_obj = 0.0                        # antes de entrar al cruce vuelve a su carril
	var lat_antes := v.lat
	v.lat = move_toward(v.lat, v.lat_obj, 1.8 * DT)
	v.vlat = (v.lat - lat_antes) / DT
	_actualizar_rumbo(v)
	_senalizar(v)
	_transiciones(v)
	if not v.eliminar and not v.camino.es_conector:
		_cambio_de_carril(v)


func _apartado_adelante(v: VehiculoRed) -> VehiculoRed:
	## Vehículo apartado más cercano por delante de la ambulancia (o junto a ella), o null.
	var mejor: VehiculoRed = null
	for w: VehiculoRed in v.camino.vehiculos:
		if w != v and w.cede and w.cede_lado != 0 and w.s > v.s - 9.0 and w.s - v.s < 60.0:
			if mejor == null or w.s < mejor.s:
				mejor = w
	return mejor


func _junto_a_apartado(v: VehiculoRed) -> bool:
	for w: VehiculoRed in v.camino.vehiculos:
		if w != v and w.cede and absf(w.s - v.s) < (w.largo + v.largo) / 2.0 + 4.0:
			return true
	return false


func _separacion_necesaria(a: VehiculoRed, b: VehiculoRed) -> float:
	return (a.anch + b.anch) / 2.0 + 0.45


func _actualizar_rumbo(v: VehiculoRed) -> void:
	var t := v.camino.tangente(v.s)
	var objetivo := atan2(t.y, t.x)
	if absf(v.vlat) > 0.01:
		objetivo += clampf(v.vlat * 0.04, -0.08, 0.08)
	var dif := angle_difference(v.yaw, objetivo)
	v.yaw += dif * minf(1.0, 12.0 * DT)


func _obstaculo_linea(v: VehiculoRed) -> float:
	## Distancia a una "pared virtual" en la línea de parada, o -1 si puede seguir de largo.
	var lane := v.camino
	if lane.es_conector or v.concedido:
		return -1.0
	if v.k >= v.nodos.size() - 1:
		return -1.0                                  # el carril termina en el extremo de destino
	if v.plan == null:
		v.plan = geo.conector_de(lane, (_tramos_de(v) as Array)[v.k])
		if v.plan == null:
			return -1.0
	var rt: NodoRed = nodos_rt[v.nodos[v.k]]
	var dist_linea := lane.largo - v.s - v.largo / 2.0
	var dist_dec := maxf(10.0, v.v * v.v / (2.0 * v.b_conf) + 4.0)
	if dist_linea > dist_dec:
		return -1.0
	if v.imprudente == "semaforo" and rt.semaforizado() and rt.estado_brazo(v.plan.grupo) == "rojo" and v.v > 3.0 			and not peatones.cruzando_en(rt.id, v.plan.grupo) and not peatones.cruzando_en(rt.id, v.plan.brazo_sal):
		rt.reservar(v.plan)                     # no frena: cruza en rojo
		v.concedido = true
		return -1.0
	if dist_linea < 6.0 and v.v < 0.5:
		v.espera_linea += DT
	# carril equivocado: se espera a poder cambiar de carril (o a perder la paciencia)
	if not v.plan.legal and v.espera_linea < 5.0:
		return dist_linea + 1.0
	if rt.puede_pasar(v, v.plan, dist_linea, vehiculos):
		rt.reservar(v.plan)
		v.concedido = true
		return -1.0
	return dist_linea + 1.0


func _transiciones(v: VehiculoRed) -> void:
	var c := v.camino
	if v.s < c.largo:
		_liberar_si_corresponde(v)
		return
	if not c.es_conector:
		# fin del carril
		if v.k >= v.nodos.size() - 1:
			salidas += 1
			stats.registrar_salida_red(v, v.nodos[v.nodos.size() - 1])
			v.eliminar = true
			return
		if v.plan == null:
			v.plan = geo.conector_de(c, (_tramos_de(v) as Array)[v.k])
		var rt: NodoRed = nodos_rt[v.nodos[v.k]]
		if not v.concedido:
			rt.reservar(v.plan)               # no pudo detenerse a tiempo: cruza igual
			v.concedido = true
		c.vehiculos.erase(v)
		v.s -= c.largo
		v.camino = v.plan
		v.plan.vehiculos.append(v)
		v.senal = ""
		if v.plan.maniobra == "izquierda":
			stats.registrar_giro("izquierda")
		elif v.plan.maniobra == "derecha":
			stats.registrar_giro("derecha")
	else:
		# fin del conector: entra al carril de salida
		var rt2: NodoRed = nodos_rt[c.nodo_ini]
		c.vehiculos.erase(v)
		v.s -= c.largo
		v.camino = c.salida
		c.salida.vehiculos.append(v)
		v.k += 1
		v.concedido = false
		v.espera_linea = 0.0
		rt2.entro_en_salida(c)
		v.liberar = c
		v.plan = null
		if not v.chocado:
			v.imprudente = ""


func _liberar_si_corresponde(v: VehiculoRed) -> void:
	if v.liberar != null and v.camino != v.liberar and v.s >= v.largo / 2.0 + 0.3:
		var rt: NodoRed = nodos_rt[v.liberar.nodo_ini]
		rt.libero_conector(v.liberar)
		v.liberar = null


func _senalizar(v: VehiculoRed) -> void:
	if v.camino.es_conector:
		v.senal = "izq" if v.camino.maniobra == "izquierda" else ("der" if v.camino.maniobra == "derecha" else "")
		return
	if v.t_cambio > 0.0:
		return
	v.senal = ""
	if v.plan != null or v.k < v.nodos.size() - 1:
		var con: Camino = v.plan
		if con == null:
			con = geo.conector_de(v.camino, (_tramos_de(v) as Array)[v.k])
		if con != null and v.camino.largo - v.s < 40.0:
			if con.maniobra == "izquierda":
				v.senal = "izq"
			elif con.maniobra == "derecha":
				v.senal = "der"


# --------------------------------------------------
# Cambio de carril
# --------------------------------------------------
func _cambio_de_carril(v: VehiculoRed) -> void:
	v.t_cambio = maxf(0.0, v.t_cambio - DT)
	if v.t_cambio > 0.0 or v.k >= v.nodos.size() - 1:
		return
	var lane := v.camino
	var tramo_sig: int = (_tramos_de(v) as Array)[v.k]
	var con := geo.conector_de(lane, tramo_sig)
	if con == null or con.legal:
		return
	if lane.largo - v.s < 14.0 or v.s < 12.0:
		return
	var lanes: Array = geo.carriles_de(lane.tramo, lane.hacia_b)
	# carril legal más cercano
	var meta := -1
	var dmin := 99
	for i in range(lanes.size()):
		var c2 := geo.conector_de(lanes[i], tramo_sig)
		if c2 != null and c2.legal and absi(i - lane.indice) < dmin:
			dmin = absi(i - lane.indice)
			meta = i
	if meta == -1:
		return
	var nuevo_i := lane.indice + (1 if meta > lane.indice else -1)
	var vecino: Camino = lanes[nuevo_i]
	for w: VehiculoRed in vecino.vehiculos:
		var d := w.s - v.s
		var holgura := absf(d) - (v.largo + w.largo) / 2.0
		if d > 0.0:
			if holgura < 6.0 + maxf(0.0, v.v - w.v) * 1.2:
				v.t_cambio = 0.6
				return
		elif holgura < 6.0 + maxf(0.0, w.v - v.v) * 1.6:
			v.t_cambio = 0.6
			return
	lane.vehiculos.erase(v)
	vecino.vehiculos.append(v)
	v.camino = vecino
	v.lat += (lane.indice - vecino.indice) * RedGeometria.ANCHO_CARRIL
	v.plan = null
	v.senal = "der" if nuevo_i > lane.indice else "izq"
	v.t_cambio = 1.6


# --------------------------------------------------
# Ambulancias
# --------------------------------------------------
func datos_salidas() -> Array:
	## Para el gráfico de barras: vehículos que salieron por cada extremo del mapa.
	var out: Array = []
	var ids := stats.salidas_por_extremo.keys()
	ids.sort()
	for e in ids:
		out.append(["E%d" % e, stats.salidas_por_extremo[e]])
	return out


func hay_ambulancia() -> bool:
	for v: VehiculoRed in vehiculos:
		if v.prioridad and not v.eliminar:
			return true
	return false


func _programar_ambulancia() -> void:
	if not Ajustes.ambulancias_activadas:
		return
	proxima_ambulancia -= DT
	if proxima_ambulancia > 0.0:
		return
	if hay_ambulancia():
		proxima_ambulancia = 5.0
		return
	var ext := red.extremos()
	ext.shuffle()
	for e in ext:
		if _intentar_aparecer(e, "ambulancia"):
			stats.ambulancias += 1
			proxima_ambulancia = intervalo_ambulancia * randf_range(0.7, 1.3)
			return
	proxima_ambulancia = 3.0


func _preparar_emergencias() -> void:
	## Las ambulancias piden verde en la intersección que van a cruzar y los vehículos de su carril se apartan.
	for n in nodos_rt:
		(nodos_rt[n] as NodoRed).emergencia_brazo = -1
	var hay := false
	for v: VehiculoRed in vehiculos:
		v.cede_antes = v.cede
		v.cede = false
		if v.prioridad and not v.eliminar and not v.chocado:
			hay = true
	if not hay:
		return
	for a: VehiculoRed in vehiculos:
		if not a.prioridad or a.eliminar or a.chocado or a.camino == null:
			continue
		var c := a.camino
		if not c.es_conector and a.k < a.nodos.size() - 1 and not a.concedido:
			if c.largo - a.s < 70.0:
				(nodos_rt[a.nodos[a.k]] as NodoRed).emergencia_brazo = c.grupo
		var refs: Array = [[c, a.s]]
		if c.es_conector and c.entrada != null:
			refs.append([c.entrada, c.entrada.largo + a.s])     # los que quedaron junto a la línea de parada
		for r in refs:
			var carril: Camino = r[0]
			var sa: float = r[1]
			for w: VehiculoRed in carril.vehiculos:
				if w != a and not w.prioridad and w.s > sa - 9.0 and w.s - sa < 70.0:
					w.cede = true
					if not (w.cede_antes and w.cede_lado != 0):      # una vez apartado, no se vuelve atrás
						w.cede_lado = _lado_para_apartarse(w)
						w.cede_mag = _cuanto_apartarse(w, a)


const LAT_PASO := 1.15                 # cuánto se corre la ambulancia hacia la izquierda al rebasar


func _lado_para_apartarse(w: VehiculoRed) -> int:
	## Los vehículos se apartan siempre hacia la derecha (la ambulancia rebasa por la izquierda).
	## +1 si pueden, 0 si no (están en un conector o hay otro vehículo en el carril de al lado).
	var c := w.camino
	if c.es_conector:
		return 0
	var lanes: Array = geo.carriles_de(c.tramo, c.hacia_b)
	if c.indice + 1 >= lanes.size():
		return 1                                  # carril de la derecha del todo: hacia la vereda
	return 0 if _vecino_ocupado(w, lanes, c.indice + 1) else 1


func _cuanto_apartarse(w: VehiculoRed, amb: VehiculoRed) -> float:
	if w.cede_lado == 0:
		return 0.0
	var c := w.camino
	var lanes: Array = geo.carriles_de(c.tramo, c.hacia_b)
	var tope := 1.9 if c.indice + 1 >= lanes.size() else 1.6
	return clampf(_separacion_necesaria(amb, w) - LAT_PASO + 0.05, 0.9, tope)


func _vecino_ocupado(w: VehiculoRed, lanes: Array, i: int) -> bool:
	if i < 0 or i >= lanes.size():
		return false
	for x: VehiculoRed in (lanes[i] as Camino).vehiculos:
		var rel := x.s - w.s                        # > 0: x va por delante de w
		if rel < (w.largo + x.largo) / 2.0 + 4.0 and rel > -(15.0 + x.v * 1.5 + (w.largo + x.largo) / 2.0):
			return true                             # también cuenta el que viene por detrás y alcanzaría a w
	return false


# --------------------------------------------------
# Choques
# --------------------------------------------------
func _detectar_choques() -> void:
	for par in ChoquesRed.detectar(vehiculos):
		var a: VehiculoRed = par[0]
		var b: VehiculoRed = par[1]
		var causa: String = par[2]
		var nuevo := not a.chocado or not b.chocado
		for x: VehiculoRed in [a, b]:
			if not x.chocado:
				x.chocado = true
				x.t_choque = 14.0
				x.v *= 0.4
				x.senal = ""
				x.distraido = 0.0
				x.causa_choque = causa
		if nuevo:
			cola_choques.append("t=%.1f %s #%d (%s s=%.1f v=%.1f lat=%.2f cede=%s) x %s #%d (%s s=%.1f v=%.1f lat=%.2f cede=%s) causa=%s" % [
					tiempo, a.tipo, a.id, _nombre_camino(a.camino), a.s, a.v, a.lat, a.cede,
					b.tipo, b.id, _nombre_camino(b.camino), b.s, b.v, b.lat, b.cede, causa])
			stats.registrar_choque(causa)
			hay_choques = true
			aviso.emit("Choque (%s)" % causa)


func _nombre_camino(c: Camino) -> String:
	return c.etiqueta if c.es_conector else "carril t%d i%d" % [c.tramo, c.indice]


func _mover_chocado(v: VehiculoRed) -> void:
	v.t_choque -= DT
	v.v = maxf(0.0, v.v - 6.0 * DT)
	v.acel = -6.0
	var ds := v.v * DT
	v.s += ds
	v.edad += DT
	if v.s >= v.camino.largo - 0.2 and not v.camino.es_conector:
		v.s = v.camino.largo - 0.2          # no sigue de largo: queda en el borde del carril
	elif v.s >= v.camino.largo:
		v.s = v.camino.largo - 0.05
	v.vlat = 0.0
	v.lat = move_toward(v.lat, 0.0, 1.8 * DT)
	if int(v.t_choque * 60.0) % 7 == 0:
		efectos.soltar_humo(v.posicion_plano() * Ajustes.PX_POR_METRO)
	if v.t_choque <= 0.0:
		v.eliminar = true


# --------------------------------------------------
# Estadísticas simples para el HUD
# --------------------------------------------------
func velocidad_promedio_kmh() -> float:
	if vehiculos.is_empty():
		return 0.0
	var suma := 0.0
	for v: VehiculoRed in vehiculos:
		suma += v.v
	return suma / vehiculos.size() * 3.6


func detenidos() -> int:
	var n := 0
	for v: VehiculoRed in vehiculos:
		if v.v < 0.5:
			n += 1
	return n
