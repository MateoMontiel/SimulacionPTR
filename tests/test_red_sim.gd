extends SceneTree
## Prueba de la simulación sobre la red: corre cada ejemplo y mide salidas, atascos y superposiciones.
##   godot --headless --path . --script res://tests/test_red_sim.gd -- [ejemplo] [segundos] [caudal]

var _fallas := 0


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_fallas += 1
		print("      x ", msg)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var ejemplos: Array = [args[0]] if args.size() > 0 else ["cruz", "t", "curva", "cuadricula"]
	var segundos: float = float(args[1]) if args.size() > 1 else 120.0
	var caudal: float = float(args[2]) if args.size() > 2 else 14.0
	Ajustes.cargar()
	# la prueba base mide sólo el tránsito: sin peatones, ambulancias ni choques (eso lo prueba test_red_eventos)
	Ajustes.peatones_activados = false
	Ajustes.ambulancias_activadas = false
	Ajustes.choques_activados = false
	for nombre in ejemplos:
		_correr(nombre, segundos, caudal if nombre != "cuadricula" else minf(caudal, 3.0))
	print("\n%s" % ("Todo bien" if _fallas == 0 else "%d fallas" % _fallas))
	quit(1 if _fallas > 0 else 0)


func _correr(nombre: String, segundos: float, caudal: float) -> void:
	seed(5)
	var red := RedModelo.new()
	red.ejemplo(nombre)
	var geo := RedGeometria.new()
	geo.construir(red)
	var sim := SimulacionRed.new()
	root.add_child(sim)
	sim.caudal = caudal
	sim.iniciar(geo)
	var max_parado := 0.0
	var solapes := 0
	var maximo_veh := 0
	var ventanas: Array = []
	var previo := 0
	var cuadros := int(segundos * 60.0)
	for f in range(1, cuadros + 1):
		sim.paso()
		maximo_veh = maxi(maximo_veh, sim.vehiculos.size())
		if f % 10 == 0:
			for v: VehiculoRed in sim.vehiculos:
				max_parado = maxf(max_parado, v.parado_s)
			solapes += _contar_solapes(sim)
		if f % (20 * 60) == 0:
			ventanas.append(sim.salidas - previo)
			previo = sim.salidas
	var kmh := sim.velocidad_promedio_kmh()
	print("[%s] %.0f s  caudal %.0f/min/extremo: salieron %d (por 20 s: %s)  vehículos máx %d  vel %.1f km/h  máx. detenido %.1f s  solapes %d  espera total %.0f s" % [
			nombre, segundos, caudal, sim.salidas, str(ventanas), maximo_veh, kmh, max_parado, solapes, sim.espera_total])
	_check(sim.salidas > 5, "%s: casi no salió nadie" % nombre)
	for i in range(3, ventanas.size()):
		_check(ventanas[i] > 0, "%s: ventana de 20 s sin salidas" % nombre)
	_check(max_parado < 90.0, "%s: un vehículo estuvo %.0f s detenido (¿bloqueo?)" % [nombre, max_parado])
	_check(solapes < 5, "%s: demasiados vehículos superpuestos (%d)" % [nombre, solapes])
	# todas las reservas deben estar liberadas cuando no hay nadie cruzando
	sim.detener()
	sim.queue_free()


func _contar_solapes(sim: SimulacionRed) -> int:
	## Pares de vehículos cuyas cajas se superponen de verdad (se mira en el marco del primero).
	var n := 0
	var lista: Array = sim.vehiculos
	for i in range(lista.size()):
		var a: VehiculoRed = lista[i]
		var pa := a.posicion_plano()
		var ea := Vector2.from_angle(a.yaw)
		var na := Vector2(-ea.y, ea.x)
		for j in range(i + 1, lista.size()):
			var b: VehiculoRed = lista[j]
			var rel := b.posicion_plano() - pa
			if rel.length() > 9.0:
				continue
			var dx := absf(rel.dot(ea))
			var dy := absf(rel.dot(na))
			if dx < (a.largo + b.largo) * 0.5 * 0.8 and dy < (a.anch + b.anch) * 0.5 * 0.9:
				n += 1
	return n
