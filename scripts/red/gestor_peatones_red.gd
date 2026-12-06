class_name GestorPeatonesRed
extends RefCounted
## Crea, actualiza y retira a los peatones de la red. Cada intersección con semáforo tiene una senda por
## brazo; los peatones aparecen en la vereda de un lado y la cruzan hacia el otro.

var lista: Array = []
var cruzaron: int = 0
var por_minuto: float = 3.0              # por cada senda
var maximo: int = 40
var contenedor: Node = null
var activo: bool = true
var _cruces: Array = []                  # [{"nodo","brazo","centro","dir_lat","hw"}]
var _acum: float = 0.0


func preparar(geo: RedGeometria) -> void:
	limpiar()
	_cruces.clear()
	for n in geo.red.nodos:
		if not geo.es_semaforizado(n):
			continue
		var lista_b: Array = geo.brazos[n]
		var pc := geo.red.pos(n)
		for i in range(lista_b.size()):
			var a: Dictionary = lista_b[i]
			var dir: Vector2 = a["dir"]
			var tm := (float(a["t"]) + float(a["ts"])) / 2.0
			_cruces.append({"nodo": n, "brazo": i, "centro": pc + dir * tm, "lat": Vector2(-dir.y, dir.x),
					"hw": float(a["hw"])})
	_acum = 0.0


func cantidad_cruces() -> int:
	return _cruces.size()


func limpiar() -> void:
	for p in lista:
		if is_instance_valid(p):
			(p as Node).queue_free()
	lista = []
	cruzaron = 0


func cruzando() -> int:
	var n := 0
	for p: PeatonRed in lista:
		if p.estado == "cruzando":
			n += 1
	return n


func esperando() -> int:
	var n := 0
	for p: PeatonRed in lista:
		if p.estado == "esperando":
			n += 1
	return n


func cruzando_en(nodo: int, brazo: int) -> bool:
	for p: PeatonRed in lista:
		if p.nodo == nodo and p.brazo == brazo and p.estado == "cruzando":
			return true
	return false


func _crear() -> void:
	if _cruces.is_empty() or lista.size() >= maximo:
		return
	var c: Dictionary = _cruces[randi() % _cruces.size()]
	var lado := 1.0 if randf() < 0.5 else -1.0
	var along := randf_range(-1.2, 1.2)            # posición a lo largo de la senda (ancho de 4 m)
	var dir := Vector2(c["lat"].y, -c["lat"].x)     # dirección del brazo (de la intersección hacia afuera)
	var base: Vector2 = c["centro"] + dir * along
	var ext: float = float(c["hw"]) + 1.6
	var p := PeatonRed.new(c["nodo"], c["brazo"], base - c["lat"] * ext * lado, base + c["lat"] * ext * lado)
	lista.append(p)
	if contenedor != null:
		contenedor.add_child(p)
		p.sincronizar()
		p.reset_physics_interpolation()


func actualizar(dt: float, nodos_rt: Dictionary) -> void:
	if not activo:
		if not lista.is_empty():
			limpiar()
		return
	_acum += por_minuto * maxf(1.0, float(_cruces.size())) / 60.0 * dt
	while _acum >= 1.0:
		_acum -= 1.0
		_crear()
	var quedan: Array = []
	for p: PeatonRed in lista:
		var rt: NodoRed = nodos_rt.get(p.nodo)
		if rt == null:
			p.queue_free()
			continue
		p.actualizar_red(rt, dt, false)
		if p.estado == "fin":
			cruzaron += 1
			p.queue_free()
		else:
			quedan.append(p)
			p.sincronizar()
	lista = quedan
