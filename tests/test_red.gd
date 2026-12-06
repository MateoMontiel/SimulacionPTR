extends SceneTree
## Pruebas de la red de calles (modelo, geometría, conectores y fases). Sin ventana.
##   godot --headless --path . --script res://tests/test_red.gd

var _fallas := 0
var _total := 0


func _check(cond: bool, msg: String) -> void:
	_total += 1
	if not cond:
		_fallas += 1
		print("      x ", msg)


func _initialize() -> void:
	Ajustes.cargar()
	for p: Callable in [test_modelo_basico, test_cruces_automaticos, test_guardado, test_geometria_cruz, test_geometria_t_y_curva,
			test_carriles_y_conectores, test_fases, test_ejemplos_validos]:
		var antes := _fallas
		p.call()
		print("  %s  %s" % ["OK    " if antes == _fallas else "FALLO ", p.get_method()])
	print("\n%d comprobaciones, %d fallas" % [_total, _fallas])
	quit(1 if _fallas > 0 else 0)


func test_modelo_basico() -> void:
	var r := RedModelo.new()
	var a := r.agregar_nodo(Vector2(0, 0))
	var b := r.agregar_nodo(Vector2(60, 0))
	var c := r.agregar_nodo(Vector2(60, 50))
	_check(r.agregar_tramo(a, b) != -1 and r.agregar_tramo(b, c) != -1, "crea tramos")
	_check(r.agregar_tramo(a, b) == -1, "no duplica tramos")
	_check(r.grado(b) == 2 and r.grado(a) == 1, "grados")
	_check(r.extremos().size() == 2, "dos extremos")
	_check(r.puede_conectar(a, c) == "", "se puede cerrar el triángulo")
	_check(r.puede_conectar(a, a) != "", "no conecta un nodo con sí mismo")
	var cerca := r.agregar_nodo(Vector2(10, 5))
	_check(r.puede_conectar(a, cerca) != "", "tramo demasiado corto")
	var d := r.agregar_nodo(Vector2(60, 1))
	_check(r.puede_conectar(b, d) != "", "tramo muy corto desde b")
	r.quitar_nodo(b)
	_check(r.tramos.is_empty() and not r.nodos.has(b), "quitar un nodo quita sus tramos")
	_check(not r.problemas().is_empty(), "una red vacía tiene problemas")


func test_cruces_automaticos() -> void:
	var r := RedModelo.new()
	var a := r.agregar_nodo(Vector2(-80, 0))
	var b := r.agregar_nodo(Vector2(80, 0))
	r.agregar_tramo(a, b)
	var c := r.agregar_nodo(Vector2(0, -60))
	var d := r.agregar_nodo(Vector2(0, 60))
	var creados := r.conectar_con_cruces(c, d)
	_check(creados.size() == 2, "un tramo que cruza otro queda partido en dos (%d)" % creados.size())
	_check(r.tramos.size() == 4 and r.nodos.size() == 5, "se creó el nodo de la intersección")
	var centro := r.nodo_cercano(Vector2(0, 0), 1.0)
	_check(centro != -1 and r.grado(centro) == 4, "el cruce tiene 4 tramos")
	_check(r.problemas().is_empty(), "la cruz no tiene problemas: %s" % str(r.problemas()))
	var n2 := r.dividir_tramo(r.tramos_de(a)[0], Vector2(-40, 3))
	_check(r.grado(n2) == 2 and absf(r.pos(n2).y) < 0.01, "dividir proyecta sobre el tramo")


func test_guardado() -> void:
	var r := RedModelo.new()
	r.ejemplo("cuadricula")
	r.tramos[r.tramos.keys()[0]]["carriles"] = 3
	var ruta := "user://tmp_red.json"
	_check(r.guardar(ruta), "guarda")
	var r2 := RedModelo.new()
	_check(r2.cargar(ruta), "carga")
	_check(r2.nodos.size() == r.nodos.size() and r2.tramos.size() == r.tramos.size(), "mismos nodos y tramos")
	_check(int(r2.tramos[r.tramos.keys()[0]]["carriles"]) == 3, "conserva los carriles")
	_check(not RedModelo.new().desde_dict({"nodos": 3}), "rechaza datos inválidos")
	var roto := {"nodos": [{"id": 1, "x": 0, "z": 0}], "tramos": [{"id": 1, "a": 1, "b": 9}]}
	var r3 := RedModelo.new()
	_check(not r3.desde_dict(roto), "rechaza tramos con nodos inexistentes")
	var nuevo := r2.agregar_nodo(Vector2(1, 1))
	_check(not r2.nodos.has(nuevo) or nuevo > 0, "los ids nuevos no chocan")
	_check(r2.nodos.size() == r.nodos.size() + 1, "id nuevo único tras cargar")


func _red(nombre: String) -> RedGeometria:
	var r := RedModelo.new()
	r.ejemplo(nombre)
	var g := RedGeometria.new()
	g.construir(r)
	return g


func test_geometria_cruz() -> void:
	var g := _red("cruz")
	var c := g.red.nodo_cercano(Vector2.ZERO, 1.0)
	var arms: Array = g.brazos[c]
	_check(arms.size() == 4, "4 brazos")
	var hw := RedGeometria.ANCHO_CARRIL * 2
	for a in arms:
		# esquina de 90°: el retranqueo es el semiancho de la otra calle más el filete
		_check(absf(float(a["t"]) - (hw + RedGeometria.FILETE)) < 0.05, "retranqueo del asfalto %.2f" % float(a["t"]))
		_check(absf(float(a["ts"]) - float(a["t"]) - RedGeometria.CRUCE) < 0.01, "la línea de parada queda tras la senda")
	# los carriles de entrada llegan a la línea de parada y van hacia el nodo
	for a in arms:
		for cam: Camino in a["entra"]:
			var v := cam.tangente(0.0)
			var al_centro := (Vector2.ZERO - cam.fin()).normalized()
			_check(v.dot(al_centro) > 0.9, "los carriles de entrada apuntan al cruce")
			_check(absf(cam.fin().length() - float(a["ts"])) < 4.0, "el carril termina cerca de la línea de parada")
	# derecha: al ir hacia el este se ocupa el lado sur (z positivo)
	for a in arms:
		if (a["dir"] as Vector2).x < -0.9:      # brazo oeste: se entra yendo hacia el este
			_check((a["entra"][0] as Camino).fin().y > 0.0, "tráfico por la derecha")
	_check(g.es_semaforizado(c) and (g.fases[c] as Array).size() == 2, "dos fases en la cruz")
	for f in g.fases[c]:
		_check((f as Array).size() == 2, "cada fase agrupa brazos opuestos")


func test_geometria_t_y_curva() -> void:
	var g := _red("t")
	var c := g.red.nodo_cercano(Vector2.ZERO, 1.0)
	_check((g.fases[c] as Array).size() == 2, "la T tiene dos fases (principal y ramal)")
	var tamanos: Array = []
	for f in g.fases[c]:
		tamanos.append((f as Array).size())
	tamanos.sort()
	_check(tamanos == [1, 2], "una fase con los dos brazos opuestos y otra con el ramal")
	# desde el ramal (sur) no hay salida recta
	var ramal := -1
	for i in range((g.brazos[c] as Array).size()):
		if (g.brazos[c][i]["dir"] as Vector2).y > 0.9:
			ramal = i
	var m := g.maniobras_de_brazo(c, ramal)
	var clases := m.values()
	_check("izquierda" in clases and "derecha" in clases and not ("recto" in clases), "el ramal sólo gira")
	# curva: un nodo de grado 2
	var gc := _red("curva")
	var curvas := 0
	for n in gc.red.nodos:
		if gc.red.grado(n) == 2:
			curvas += 1
			_check((gc.fases[n] as Array).is_empty(), "una curva no tiene semáforo")
			_check((gc.conectores[n] as Array).size() > 0, "la curva tiene conectores")
	_check(curvas == 2, "dos nodos de curva")


func test_carriles_y_conectores() -> void:
	var g := _red("cruz")
	var c := g.red.nodo_cercano(Vector2.ZERO, 1.0)
	var arms: Array = g.brazos[c]
	# cada carril de entrada de 2 carriles: carril 0 -> recto/izquierda, carril 1 -> recto/derecha
	var i_oeste := -1
	for i in range(arms.size()):
		if (arms[i]["dir"] as Vector2).x < -0.9:
			i_oeste = i
	_check(g.carril_permite(c, i_oeste, 0, "izquierda") and not g.carril_permite(c, i_oeste, 1, "izquierda"), "izquierda desde el carril central")
	_check(g.carril_permite(c, i_oeste, 1, "derecha") and not g.carril_permite(c, i_oeste, 0, "derecha"), "derecha desde el carril del cordón")
	_check(g.carril_permite(c, i_oeste, 0, "recto") and g.carril_permite(c, i_oeste, 1, "recto"), "recto desde ambos")
	var legales := 0
	for cam: Camino in g.conectores[c]:
		_check(cam.entrada != null and cam.salida != null and cam.largo > 3.0, "conector con entrada, salida y largo")
		# empieza y termina donde terminan/empiezan los carriles
		_check(cam.inicio().distance_to(cam.entrada.fin()) < 0.01 and cam.fin().distance_to(cam.salida.inicio()) < 0.01, "el conector une los carriles")
		if cam.legal:
			legales += 1
	_check(legales == 4 * 4, "16 conectores legales en una cruz 2x2 (4 brazos x 2 carriles x ... %d)" % legales)
	# conflictos: recto E-O contra recto N-S se cruzan; recto contra recto paralelo no
	var rectos_oeste: Array = []
	var rectos_norte: Array = []
	var i_norte := -1
	for i in range(arms.size()):
		if (arms[i]["dir"] as Vector2).y < -0.9:
			i_norte = i
	for cam: Camino in g.conectores[c]:
		if cam.maniobra == "recto" and cam.grupo == i_oeste and cam.entrada.indice == 0:
			rectos_oeste.append(cam)
		if cam.maniobra == "recto" and cam.grupo == i_norte and cam.entrada.indice == 0:
			rectos_norte.append(cam)
	_check(rectos_oeste.size() == 1 and rectos_norte.size() == 1, "un recto por carril")
	_check(g.hay_conflicto(rectos_oeste[0], rectos_norte[0]), "los rectos perpendiculares se cruzan")
	var paralelos: Array = []
	for cam: Camino in g.conectores[c]:
		if cam.maniobra == "recto" and cam.grupo == i_oeste:
			paralelos.append(cam)
	_check(paralelos.size() == 2 and not g.hay_conflicto(paralelos[0], paralelos[1]), "los rectos del mismo brazo no entran en conflicto")
	# izquierda desde el oeste contra recto desde el este (de frente): conflicto
	var izq: Camino = null
	var recto_este: Camino = null
	var i_este := -1
	for i in range(arms.size()):
		if (arms[i]["dir"] as Vector2).x > 0.9:
			i_este = i
	for cam: Camino in g.conectores[c]:
		if cam.maniobra == "izquierda" and cam.grupo == i_oeste and cam.legal:
			izq = cam
		if cam.maniobra == "recto" and cam.grupo == i_este and cam.entrada.indice == 0:
			recto_este = cam
	_check(izq != null and recto_este != null and g.hay_conflicto(izq, recto_este), "la izquierda choca con el recto que viene de frente")
	# derecha contra derecha de otro brazo: no
	var derechas: Array = []
	for cam: Camino in g.conectores[c]:
		if cam.maniobra == "derecha" and cam.legal:
			derechas.append(cam)
	_check(derechas.size() == 4 and not g.hay_conflicto(derechas[0], derechas[1]), "dos giros a la derecha no chocan")


func test_fases() -> void:
	var g := _red("cuadricula")
	var semaforizados := 0
	for n in g.red.nodos:
		if g.es_semaforizado(n):
			semaforizados += 1
	_check(semaforizados == 6, "la cuadrícula 3x2 tiene 6 intersecciones con semáforo (%d)" % semaforizados)
	# las tres entradas a un nodo no pueden quedar sin fase
	for n in g.red.nodos:
		if g.es_semaforizado(n):
			var cubiertos := {}
			for f in g.fases[n]:
				for i in f:
					cubiertos[i] = true
			_check(cubiertos.size() == (g.brazos[n] as Array).size(), "todos los brazos tienen fase")


func test_ejemplos_validos() -> void:
	for nombre in ["cruz", "t", "cuadricula", "curva"]:
		var g := _red(nombre)
		_check(g.red.problemas().is_empty(), "%s sin problemas: %s" % [nombre, str(g.red.problemas())])
		for cam: Camino in g.todos_los_carriles:
			_check(cam.largo > 3.0, "%s: carril corto (%.1f) %s" % [nombre, cam.largo, cam.etiqueta])
		for cam: Camino in g.todos_los_conectores:
			_check(cam.pts[0].is_finite() and cam.largo > 0.5, "%s: conector degenerado %s" % [nombre, cam.etiqueta])
