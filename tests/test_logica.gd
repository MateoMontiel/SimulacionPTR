extends SceneTree
## Pruebas automáticas de la lógica de la simulación (sin ventana).
##
##   godot --headless --path . --script res://tests/test_logica.gd
##
## Termina con código de salida 1 si alguna prueba falla.

var _fallas: int = 0
var _pruebas_falladas: int = 0
var _carpeta_tmp: String = "user://tmp_pruebas"


func _initialize() -> void:
	var pruebas: Array[Callable] = [
		test_config_valida_y_valores_por_defecto,
		test_config_invalida_se_ignora_sin_romper,
		test_geometria_de_las_dos_avenidas,
		test_los_giros_terminan_en_el_carril_de_salida,
		test_el_giro_a_la_izquierda_espera_a_quien_viene_de_frente,
		test_peaton_cruza_solo_con_su_fase,
		test_el_vehiculo_frena_ante_un_peaton_en_su_carril,
		test_la_ambulancia_cruza_en_rojo_y_el_auto_comun_no,
		test_el_trafico_cruzado_cede_ante_la_sirena,
		test_choque_detiene_los_vehiculos_y_los_retira,
		test_un_vehiculo_recien_creado_no_choca,
		test_exportacion_csv_y_json,
		test_la_simulacion_no_se_bloquea_en_ninguna_configuracion,
	]
	for p in pruebas:
		var antes := _fallas
		await p.call()
		print("  %s  %s" % ["OK    " if _fallas == antes else "FALLO ", p.get_method()])
	print("\n%d/%d pruebas correctas" % [pruebas.size() - _contar_pruebas_falladas(), pruebas.size()])
	quit(1 if _fallas > 0 else 0)


var _pruebas_falladas: int = 0


func _contar_pruebas_falladas() -> int:
	return mini(_fallas, 99)


func _check(condicion: bool, mensaje: String) -> void:
	if not condicion:
		_fallas += 1
		print("      x ", mensaje)


# --------------------------------------------------
# Utilidades
# --------------------------------------------------
func _estado_limpio(avenida: String = "estrecha", clima: String = "seco", giros: bool = false,
		peatones: bool = false, ambulancias: bool = false, choques: bool = false) -> void:
	Ajustes.cargar()
	seed(1)
	Ajustes.tipo_avenida = avenida
	Ajustes.clima = clima
	Ajustes.pausado = false
	Ajustes.target_vehiculos = 24
	Ajustes.giros_activados = giros
	Ajustes.peatones_activados = peatones
	Ajustes.ambulancias_activadas = ambulancias
	Ajustes.choques_activados = choques
	Vehiculo.eventos.clear()


func _semaforo(horizontal: String = "verde", vertical: String = "rojo") -> Semaforo:
	var s := Semaforo.new()
	s.horizontal = horizontal
	s.vertical = vertical
	s.timer = 10000        # que no cambie durante la prueba
	return s


# --------------------------------------------------
# Configuración externa (config.json)
# --------------------------------------------------
func test_config_valida_y_valores_por_defecto() -> void:
	Ajustes.cargar()
	_check(Ajustes.ANCHO == 1400 and Ajustes.ALTO == 800 and Ajustes.FPS == 60, "pantalla")
	for t in ["auto", "camion", "colectivo", "ambulancia"]:
		_check(Ajustes.TIPOS.has(t), "falta el tipo " + t)
	_check(Ajustes.TIPOS["ambulancia"]["prioridad"] and not Ajustes.TIPOS["ambulancia"]["aparece_solo"], "ambulancia")


func test_config_invalida_se_ignora_sin_romper() -> void:
	DirAccess.make_dir_recursive_absolute(_carpeta_tmp)
	var ruta := _carpeta_tmp + "/config_invalida.json"
	var f := FileAccess.open(ruta, FileAccess.WRITE)
	f.store_string('{"pantalla": {"fps": "rapido"}, "simulacion": {"clima": "nieve", "vehiculos_objetivo": 33}, "clave_inventada": 1}')
	f.close()
	var cfg := Ajustes.leer_config(ruta)
	_check(int(cfg["pantalla"]["fps"]) == 60, "tipo inválido: debe quedar el valor por defecto")
	_check(cfg["simulacion"]["clima"] == "seco", "opción inválida: debe quedar seco")
	_check(int(cfg["simulacion"]["vehiculos_objetivo"]) == 33, "valor válido: se respeta")
	f = FileAccess.open(ruta, FileAccess.WRITE)
	f.store_string("{ esto no es json")
	f.close()
	_check(int(Ajustes.leer_config(ruta)["pantalla"]["fps"]) == 60, "JSON roto")
	_check(int(Ajustes.leer_config(_carpeta_tmp + "/no_existe.json")["pantalla"]["fps"]) == 60, "archivo inexistente")


# --------------------------------------------------
# Geometría
# --------------------------------------------------
func test_geometria_de_las_dos_avenidas() -> void:
	var cx := Entorno.centro_x()
	var cy := Entorno.centro_y()
	for par in [["estrecha", 2], ["ancha", 3]]:
		_estado_limpio(par[0])
		var carriles: int = par[1]
		var m := Entorno.mitad_calle()
		_check(Entorno.num_carriles() == carriles and m == 60.0 * carriles, "carriles de " + par[0])
		for d in range(4):
			var vistos: Array = []
			for i in range(carriles):
				var c := Entorno.centro_carril(d, i)
				var eje := cy if d < 2 else cx
				_check(absf(c - eje) > 0.0 and absf(c - eje) < m, "%s/%d: carril fuera de la calle" % [par[0], d])
				vistos.append(c)
			_check(vistos.size() == carriles, "carriles repetidos")
		_check(Entorno.centro_carril(Entorno.DERECHA, 0) > cy and cy > Entorno.centro_carril(Entorno.IZQUIERDA, 0), "mano derecha horizontal")
		_check(Entorno.centro_carril(Entorno.ABAJO, 0) < cx and cx < Entorno.centro_carril(Entorno.ARRIBA, 0), "mano derecha vertical")
		_check(Entorno.dist_parada() > m + 45.0, "la línea de parada debe quedar antes de la senda")
	_estado_limpio()


# --------------------------------------------------
# Giros
# --------------------------------------------------
func test_los_giros_terminan_en_el_carril_de_salida() -> void:
	for avenida in ["estrecha", "ancha"]:
		_estado_limpio(avenida)
		var n := Entorno.num_carriles()
		for d in range(4):
			for par in [["derecha", n - 1], ["izquierda", 0]]:
				var v := Vehiculo.new(0.0, 0.0, d, par[1])
				v.giro = par[0]
				var destino: int = Entorno.GIRO_DERECHA[d] if par[0] == "derecha" else Entorno.GIRO_IZQUIERDA[d]
				v._iniciar_giro()
				v.velocidad = 2.0
				for _i in range(1000):
					if not v.girando:
						break
					v._avanzar_giro()
				_check(not v.girando, "%s: el giro %s desde %d no termina" % [avenida, par[0], d])
				_check(v.direccion == destino, "dirección de salida")
				_check(v.carril_actual == (n - 1 if par[0] == "derecha" else 0), "carril de salida")
				var c := v.centro()
				var esperado := Entorno.centro_carril(destino, v.carril_actual)
				var real := c.y if destino < 2 else c.x
				_check(absf(real - esperado) < 0.5, "el vehículo debe quedar centrado en el carril")
	_estado_limpio()


func test_el_giro_a_la_izquierda_espera_a_quien_viene_de_frente() -> void:
	_estado_limpio("estrecha", "seco", true)
	var cx := Entorno.centro_x()
	var girador := Vehiculo.new(cx - 300.0, 0.0, Entorno.DERECHA, 0)
	girador.giro = "izquierda"
	var de_frente := Vehiculo.new(cx + 120.0, 0.0, Entorno.IZQUIERDA, 0)
	de_frente.giro = ""
	de_frente.velocidad = 4.0
	_check(girador._hay_conflicto_giro([girador, de_frente], []), "debe esperar: viene un vehículo de frente")
	de_frente.x = cx + 1200.0
	_check(not girador._hay_conflicto_giro([girador, de_frente], []), "hay hueco: puede girar")
	_estado_limpio()


# --------------------------------------------------
# Peatones
# --------------------------------------------------
func test_peaton_cruza_solo_con_su_fase() -> void:
	_estado_limpio("estrecha", "seco", false, true)
	var p := Peaton.new("N", 1)        # senda norte: cruza la calle vertical
	var s := _semaforo("rojo", "verde")        # el tránsito vertical circula
	_check(not Peaton.senal_peaton("N", s), "con el vertical en verde no deben cruzar")
	for _i in range(30):
		p.actualizar(s, [])
	_check(p.estado == "esperando", "debe esperar")
	s = _semaforo("verde", "rojo")
	for _i in range(5):
		p.actualizar(s, [])
	_check(p.estado == "cruzando", "debe empezar a cruzar")
	for _i in range(1000):
		p.actualizar(s, [])
	_check(p.estado == "fin", "debe terminar de cruzar")
	_estado_limpio()


func test_el_vehiculo_frena_ante_un_peaton_en_su_carril() -> void:
	_estado_limpio()
	var s := _semaforo("verde", "rojo")
	var r := Entorno.rect_cruce("O")
	var v := Vehiculo.new(r.position.x - 300.0, 0.0, Entorno.DERECHA, 0)
	var p := Peaton.new("O", 1)
	p.estado = "cruzando"
	p.position = Vector2(r.get_center().x, Entorno.centro_carril(Entorno.DERECHA, 0))
	for _i in range(400):
		v.mover(s, [v], [p], [], [])
	_check(v.velocidad < 0.2, "el vehículo debería haberse detenido")
	_check(v.x + v.ancho < p.position.x, "no debe pasar por encima del peatón")
	_estado_limpio()


# --------------------------------------------------
# Ambulancias
# --------------------------------------------------
func test_la_ambulancia_cruza_en_rojo_y_el_auto_comun_no() -> void:
	_estado_limpio()
	var s := _semaforo("rojo", "verde")
	var cx := Entorno.centro_x()
	var amb := Vehiculo.new(cx - 700.0, 0.0, Entorno.DERECHA, 0, "ambulancia")
	var auto := Vehiculo.new(cx - 700.0, 0.0, Entorno.DERECHA, 1, "auto")
	for _i in range(600):
		amb.mover(s, [amb, auto], [], [amb], [])
		auto.mover(s, [amb, auto], [], [amb], [])
	_check(amb.x > cx + Entorno.mitad_calle(), "la ambulancia debió atravesar el cruce")
	_check(auto.x + auto.ancho < cx - Entorno.dist_parada() + 5.0, "el auto común debe esperar en rojo")
	_estado_limpio()


func test_el_trafico_cruzado_cede_ante_la_sirena() -> void:
	_estado_limpio()
	var s := _semaforo("verde", "rojo")                 # el auto (horizontal) tiene verde
	var cx := Entorno.centro_x()
	var cy := Entorno.centro_y()
	var amb := Vehiculo.new(0.0, cy - 360.0, Entorno.ABAJO, 0, "ambulancia")   # por la calle vertical, en rojo
	amb.velocidad = 4.0
	var auto := Vehiculo.new(cx - 420.0, 0.0, Entorno.DERECHA, 0, "auto")
	auto.velocidad = 3.0
	for _i in range(80):
		amb.mover(s, [amb, auto], [], [amb], [])
		auto.mover(s, [amb, auto], [], [amb], [])
		if auto.x + auto.ancho > cx - Entorno.dist_parada():
			break
	if not (amb.y > cy + Entorno.mitad_calle()):
		_check(auto.x + auto.ancho <= cx - Entorno.dist_parada() + 2.0, "el auto no debe cruzar mientras pasa la ambulancia")
	_estado_limpio()


# --------------------------------------------------
# Choques
# --------------------------------------------------
func test_choque_detiene_los_vehiculos_y_los_retira() -> void:
	_estado_limpio("estrecha", "seco", false, false, false, true)
	var a := Vehiculo.new(600.0, 0.0, Entorno.DERECHA, 0)
	var b := Vehiculo.new(620.0, 0.0, Entorno.DERECHA, 0)      # superpuestos y visibles
	a.edad = 500
	b.edad = 500
	var pares := Choques.detectar([a, b])
	_check(pares.size() == 1 and a.chocado and b.chocado, "deben chocar")
	var s := _semaforo()
	for _i in range(int(Ajustes.c_duracion * Ajustes.FPS) + 5):
		a.mover(s, [a, b], [], [], [])
		b.mover(s, [a, b], [], [], [])
	_check(a.velocidad == 0.0 and a.eliminar and b.eliminar, "deben quedar detenidos y ser retirados")
	_estado_limpio()


func test_un_vehiculo_recien_creado_no_choca() -> void:
	_estado_limpio("estrecha", "seco", false, false, false, true)
	var a := Vehiculo.new(600.0, 0.0, Entorno.DERECHA, 0)
	var b := Vehiculo.new(620.0, 0.0, Entorno.DERECHA, 0)
	_check(Choques.detectar([a, b]).is_empty(), "un vehículo recién creado no debe chocar")
	_estado_limpio()


# --------------------------------------------------
# Estadísticas y reportes
# --------------------------------------------------
func test_exportacion_csv_y_json() -> void:
	_estado_limpio()
	var sim := Simulacion.new()
	root.add_child(sim)
	sim.reiniciar()
	for _i in range(Ajustes.FPS * 12):
		sim.paso()
	_check(sim.stats.hay_datos_suficientes(), "debería haber datos suficientes")
	var carpeta := _carpeta_tmp + "/reportes"
	var rutas := sim.stats.exportar(sim.peatones.cruzaron, carpeta)
	rutas.append_array(sim.stats.exportar(sim.peatones.cruzaron, carpeta))      # dos veces en el mismo segundo
	var unicas := {}
	for r in rutas:
		unicas[r] = true
	_check(unicas.size() == 4, "las exportaciones no deben pisarse (%d)" % unicas.size())
	var ruta_csv := ""
	var ruta_json := ""
	for r in rutas:
		if r.ends_with(".csv"):
			ruta_csv = r
		else:
			ruta_json = r
	var f := FileAccess.open(ruta_csv, FileAccess.READ)
	var lineas := f.get_as_text().split("\n", false)
	f.close()
	_check(lineas.size() >= 11, "el CSV debe tener encabezado y muestras (%d)" % lineas.size())
	_check(lineas[0].lstrip("﻿") == ",".join(Estadisticas.CAMPOS_CSV), "encabezado del CSV")
	f = FileAccess.open(ruta_json, FileAccess.READ)
	var datos: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	_check(typeof(datos) == TYPE_DICTIONARY, "el JSON debe ser un objeto")
	for clave in ["inicio", "configuracion", "resumen", "historial"]:
		_check(datos.has(clave), "falta la clave " + clave)
	_check(datos["historial"].size() == lineas.size() - 1, "el historial coincide con el CSV")
	sim.queue_free()
	_estado_limpio()


# --------------------------------------------------
# Simulación completa: sin bloqueos
# --------------------------------------------------
func test_la_simulacion_no_se_bloquea_en_ninguna_configuracion() -> void:
	for avenida in ["estrecha", "ancha"]:
		for clima in ["seco", "lluvia"]:
			_estado_limpio(avenida, clima, true, true, true, true)
			var sim := Simulacion.new()
			root.add_child(sim)
			sim.reiniciar()
			var ventanas: Array = []
			var previo := 0
			for f in range(1, 75 * Ajustes.FPS + 1):
				sim.paso()
				if f % (15 * Ajustes.FPS) == 0:
					ventanas.append(sim.stats.total_salidas() - previo)
					previo = sim.stats.total_salidas()
			for i in range(1, ventanas.size()):
				_check(ventanas[i] > 0, "%s/%s: sin salidas en una ventana de 15 s %s" % [avenida, clima, str(ventanas)])
			_check(sim.stats.giros["izquierda"] + sim.stats.giros["derecha"] > 0, "%s/%s: nadie giró" % [avenida, clima])
			sim.queue_free()
	_estado_limpio()
