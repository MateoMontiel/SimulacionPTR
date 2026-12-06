extends SceneTree
## Peatones, ambulancias y choques sobre la red.
##   godot --headless --path . --script res://tests/test_red_eventos.gd -- [ejemplo] [segundos]

var fallos := 0
var semilla_base := 11
var comprobaciones := 0


func ok(cond: bool, texto: String) -> void:
	comprobaciones += 1
	if not cond:
		fallos += 1
		print("  FALLO: ", texto)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	Ajustes.cargar()
	var segundos: float = float(args[1]) if args.size() > 1 else 240.0
	if args.size() > 2:
		semilla_base = int(args[2])
	if args.size() > 0:
		_correr(args[0], segundos)
	else:
		for e in ["cruz", "t", "cuadricula"]:
			_correr(e, segundos)
	print("\n%d comprobaciones, %d fallos" % [comprobaciones, fallos])
	quit(1 if fallos > 0 else 0)


func _nueva(nombre: String, caudal: float, semilla: int) -> SimulacionRed:
	seed(semilla)
	var red := RedModelo.new()
	red.ejemplo(nombre)
	var geo := RedGeometria.new()
	geo.construir(red)
	var sim := SimulacionRed.new()
	root.add_child(sim)
	sim.caudal = caudal
	sim.iniciar(geo)
	return sim


func _peaton_atropellado(sim: SimulacionRed) -> int:
	## Peatones cruzando que están dentro de la caja de un vehículo en movimiento.
	var n := 0
	for p: PeatonRed in sim.peatones.lista:
		if p.estado != "cruzando":
			continue
		for v: VehiculoRed in sim.vehiculos:
			if v.chocado or v.v < 1.0:
				continue
			var e := Vector2.from_angle(v.yaw)
			var rel := p.pos - v.posicion_plano()
			if absf(rel.dot(e)) < v.largo / 2.0 and absf(rel.dot(Vector2(-e.y, e.x))) < v.anch / 2.0:
				n += 1
	return n


func _correr(nombre: String, segundos: float) -> void:
	print("-- ", nombre, " (", int(segundos), " s)")
	Ajustes.peatones_activados = true
	Ajustes.ambulancias_activadas = true
	Ajustes.choques_activados = true
	var caudal := 3.0 if nombre == "cuadricula" else 6.0
	var sim := _nueva(nombre, caudal, semilla_base)
	sim.intervalo_ambulancia = 30.0
	var atropellos := 0
	var max_parado := 0.0
	var amb_vistas := 0
	var amb_ids := {}
	var emergencias := 0
	for f in range(int(segundos * 60.0)):
		sim.paso()
		if f % 6 == 0:
			atropellos += _peaton_atropellado(sim)
			for v: VehiculoRed in sim.vehiculos:
				if not v.chocado:
					max_parado = maxf(max_parado, v.parado_s)
				if v.prioridad and not amb_ids.has(v.id):
					amb_ids[v.id] = true
					amb_vistas += 1
			for n in sim.nodos_rt:
				if (sim.nodos_rt[n] as NodoRed).emergencia_brazo != -1:
					emergencias += 1
	var s := sim.stats
	print("   salidas %d  peatones cruzaron %d (cruces %d)  ambulancias %d  choques %d %s  giros %s  atropellos %d  máx detenido %.0f s" % [
			sim.salidas, sim.peatones.cruzaron, sim.peatones.cantidad_cruces(), amb_vistas, s.choques, str(s.causas_choque),
			str(s.giros), atropellos, max_parado])
	ok(sim.salidas > 10, "salen vehículos")
	ok(sim.peatones.cruzaron > 3, "cruzan peatones (%d)" % sim.peatones.cruzaron)
	ok(atropellos == 0, "ningún vehículo en marcha pasa por encima de un peatón (%d)" % atropellos)
	ok(amb_vistas >= 1, "aparece al menos una ambulancia")
	ok(emergencias > 0, "se pide verde para la ambulancia")
	ok(max_parado < 120.0, "nadie queda detenido más de 120 s (%.0f)" % max_parado)
	for l in sim.cola_choques:
		if l.ends_with("otra"):
			print("   ", l)
	ok(int(s.causas_choque.get("otra", 0)) == 0, "no hay choques sin causa (%s)" % str(s.causas_choque))
	ok(s.historial.size() > 10, "se registran muestras")
	sim.detener()
	sim.queue_free()

	if nombre == "cruz":
		_prueba_ambulancia_prioridad()
		_prueba_choque_forzado()
		_prueba_reportes()


func _prueba_ambulancia_prioridad() -> void:
	print("-- la ambulancia llega a su destino rápido")
	Ajustes.peatones_activados = false
	Ajustes.choques_activados = false
	Ajustes.ambulancias_activadas = false
	var sim := _nueva("cruz", 4.0, 3)
	for i in range(60 * 40):
		sim.paso()
	var ext := sim.red.extremos()
	var ok_spawn := false
	for e in ext:
		if sim._intentar_aparecer(e, "ambulancia"):
			ok_spawn = true
			break
	ok(ok_spawn, "se pudo poner una ambulancia")
	var amb: VehiculoRed = null
	for v: VehiculoRed in sim.vehiculos:
		if v.prioridad:
			amb = v
	var t := 0.0
	var salio := false
	var largo_ruta := 0.0
	if amb != null:
		for i in range(sim.red.nodos.size()):
			pass
		for k in range(amb.nodos.size() - 1):
			largo_ruta += sim.red.largo_tramo(sim.red.tramo_entre(amb.nodos[k], amb.nodos[k + 1]))
		var id := amb.id
		while t < 90.0 and not salio:
			for i in range(30):
				sim.paso()
			t += 0.5
			salio = true
			for v: VehiculoRed in sim.vehiculos:
				if v.id == id:
					salio = false
	ok(salio, "la ambulancia sale del mapa (%.0f s, ruta %.0f m)" % [t, largo_ruta])
	if salio and largo_ruta > 0.0:
		var vel_media := (largo_ruta + 90.0) / t * 3.6
		print("   ambulancia: %.0f s para %.0f m (~%.0f km/h)" % [t, largo_ruta, vel_media])
		ok(t < 80.0, "la ambulancia no se queda detenida indefinidamente (%.0f s)" % t)
	sim.detener()
	sim.queue_free()


func _prueba_choque_forzado() -> void:
	print("-- un vehículo distraído choca por detrás")
	Ajustes.peatones_activados = false
	Ajustes.choques_activados = true
	Ajustes.ambulancias_activadas = false
	var sim := _nueva("cruz", 0.0, 5)
	var lane: Camino = null
	for c in sim.geo.todos_los_carriles:
		if (c as Camino).largo > 60.0 and (c as Camino).nodo_fin == -1 or true:
			lane = c
			break
	# dos vehículos en el mismo carril: el de adelante detenido, el de atrás distraído y rápido
	var tramos := sim.red.tramos
	var t0: int = tramos.keys()[0]
	var carriles: Array = sim.geo.carriles_de(t0, true)
	lane = carriles[0]
	var nodos := [sim.red.tramos[t0]["a"], sim.red.tramos[t0]["b"]]
	var delante := VehiculoRed.new("auto")
	var detras := VehiculoRed.new("auto")
	for x: VehiculoRed in [delante, detras]:
		x.nodos = nodos
		x.camino = lane
		x.k = 1
		x.edad = 10.0
		sim._rutas_por_vehiculo[x.id] = [t0]
		lane.vehiculos.append(x)
		sim.add_child(x)
		sim.vehiculos.append(x)
	delante.s = 60.0
	delante.v = 0.0
	delante.a_max = 0.0
	detras.s = 20.0
	detras.v = 12.0
	detras.distraido = 30.0
	detras.imprudente = ""
	for i in range(60 * 10):
		delante.v = 0.0
		sim.paso()
		if detras.chocado:
			break
	ok(detras.chocado and delante.chocado, "el distraído choca con el de adelante")
	ok(sim.stats.choques == 1, "se registra un choque (%d)" % sim.stats.choques)
	ok(str(sim.stats.causas_choque.get("distracción", 0)) == "1", "la causa es distracción: %s" % str(sim.stats.causas_choque))
	for i in range(60 * 16):
		sim.paso()
	ok(delante.eliminar or not is_instance_valid(delante) or not sim.vehiculos.has(delante), "la grúa retira los vehículos")
	sim.detener()
	sim.queue_free()


func _prueba_reportes() -> void:
	print("-- reporte de la red")
	Ajustes.peatones_activados = true
	Ajustes.choques_activados = true
	Ajustes.ambulancias_activadas = true
	var sim := _nueva("cruz", 6.0, 9)
	for i in range(60 * 30):
		sim.paso()
	ok(sim.stats.historial.size() >= 29, "una muestra por segundo (%d)" % sim.stats.historial.size())
	Ajustes.cfg["reportes"]["carpeta"] = "tests/_tmp_reportes_red"
	var rutas := sim.stats.exportar(sim.peatones.cruzaron)
	ok(rutas.size() == 2, "exporta CSV y JSON (%d)" % rutas.size())
	for r in rutas:
		ok(FileAccess.file_exists(r), "existe " + r.get_file())
		ok(r.get_file().begins_with("red_"), "nombre con prefijo red_")
		DirAccess.remove_absolute(r)
	DirAccess.remove_absolute(ProjectSettings.globalize_path("res://tests/_tmp_reportes_red"))
	sim.detener()
	sim.queue_free()
