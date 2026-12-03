class_name Simulacion
extends Node2D
## Estado y reglas de la simulación (equivale a la clase Simulacion de main.py).
## No depende de la interfaz: se puede probar sola, sin ventana.
##
## Se avanza llamando a paso() una vez por cada tick de física (60 Hz).

signal aviso(texto: String, color: Color)
signal entorno_cambio          # cambió el clima o la avenida: hay que redibujar el mundo

const DIRECCIONES: Array[int] = [0, 1, 2, 3]
const COLOR_AMARILLO := Color(1.0, 0.86, 0.47)
const COLOR_ROJO := Color(1.0, 0.51, 0.51)
const COLOR_VERDE := Color(0.59, 0.92, 0.67)
const COLOR_AZUL := Color(0.59, 0.78, 1.0)

var vehiculos: Array = []
var semaforo: Semaforo = Semaforo.new()
var peatones: GestorPeatones = GestorPeatones.new()
var stats: Estadisticas = Estadisticas.new()
var frames: int = 0
var proxima_ambulancia: int = 0

var efectos: Efectos
var _cont_peatones: Node2D
var _cont_vehiculos: Node2D


func _init() -> void:
	_cont_peatones = Node2D.new()
	_cont_peatones.name = "Peatones"
	add_child(_cont_peatones)
	_cont_vehiculos = Node2D.new()
	_cont_vehiculos.name = "Vehiculos"
	add_child(_cont_vehiculos)
	efectos = Efectos.new()
	efectos.name = "Efectos"
	efectos.z_index = 5
	add_child(efectos)
	peatones.contenedor = _cont_peatones
	Vehiculo.efectos = efectos


# --------------------------------------------------
# Inicio / reinicio
# --------------------------------------------------
func reiniciar() -> void:
	exportar_si_corresponde()

	var n := Entorno.num_carriles()
	for v: Vehiculo in vehiculos:
		v.queue_free()
	vehiculos = []
	frames = 0
	efectos.limpiar()
	Vehiculo.eventos.clear()

	# --- Generación inicial de vehículos en los 4 sentidos ---
	for c_idx in range(n):                                 # hacia la DERECHA
		for i in range(7):
			_agregar(Vehiculo.new(-150.0 - i * randf_range(180.0, 290.0), 0.0, Entorno.DERECHA, c_idx))
	for c_idx in range(n):                                 # hacia la IZQUIERDA
		for i in range(7):
			_agregar(Vehiculo.new(Ajustes.ANCHO + 150.0 + i * randf_range(180.0, 290.0), 0.0, Entorno.IZQUIERDA, c_idx))
	for c_idx in range(n):                                 # hacia ABAJO
		for i in range(6):
			_agregar(Vehiculo.new(0.0, -150.0 - i * randf_range(200.0, 310.0), Entorno.ABAJO, c_idx))
	for c_idx in range(n):                                 # hacia ARRIBA
		for i in range(6):
			_agregar(Vehiculo.new(0.0, Ajustes.ALTO + 150.0 + i * randf_range(200.0, 310.0), Entorno.ARRIBA, c_idx))

	semaforo = Semaforo.new()
	peatones.limpiar()
	peatones.cruzaron = 0
	stats.reiniciar()
	_programar_ambulancia()
	entorno_cambio.emit()


func _agregar(v: Vehiculo) -> void:
	vehiculos.append(v)
	_cont_vehiculos.add_child(v)
	v.actualizar_luces()
	v.reiniciar_interpolacion()


func _programar_ambulancia() -> void:
	var intervalo := Ajustes.amb_intervalo * Ajustes.FPS
	proxima_ambulancia = int(intervalo * randf_range(0.7, 1.3))


# --------------------------------------------------
# Acciones que piden el HUD y el teclado
# --------------------------------------------------
func cambiar_clima(clima_nuevo: String) -> void:
	if Ajustes.clima != clima_nuevo:
		Ajustes.clima = clima_nuevo
		for v: Vehiculo in vehiculos:
			v.actualizar_luces()
		entorno_cambio.emit()


func cambiar_avenida(tipo: String) -> void:
	if Ajustes.tipo_avenida != tipo:
		Ajustes.tipo_avenida = tipo
		reiniciar()


func alternar_noche() -> void:
	Ajustes.noche = not Ajustes.noche
	for v: Vehiculo in vehiculos:
		v.actualizar_luces()
	entorno_cambio.emit()


func aplicar_giros() -> void:
	## Al activar los giros, los vehículos que todavía no llegaron a la intersección eligen maniobra.
	for v: Vehiculo in vehiculos:
		if not v.girando and not v.chocado and v.distancia_a_interseccion() > 150.0:
			v.asignar_maniobra()


func spawnear_ambulancia() -> bool:
	for v: Vehiculo in vehiculos:
		if v.prioridad and not v.eliminar:
			return false
	var direccion: int = randi() % 4
	var carril := randi() % Entorno.num_carriles()
	var amb := Vehiculo.new(0.0, 0.0, direccion, carril, "ambulancia")
	if not amb.colocar_en_entrada(vehiculos, randf_range(220.0, 320.0)):
		amb.free()
		return false
	_agregar(amb)
	stats.ambulancias += 1
	aviso.emit("Ambulancia en camino hacia el %s: ceder el paso" % Entorno.NOMBRE_SENTIDO[direccion], COLOR_AZUL)
	return true


func provocar_choque() -> void:
	## Distrae al conductor que más rápido se acerca al vehículo de adelante (para demostrar el modelo).
	if not Ajustes.choques_activados:
		aviso.emit("Activá CHOQUES para provocar uno", COLOR_AMARILLO)
		return
	var mejor: Vehiculo = null
	var mejor_cierre := -1e9
	for v: Vehiculo in vehiculos:
		if v.chocado or v.prioridad or v.girando or not v.en_pantalla() or v.distraido > 0:
			continue
		var lider := v.buscar_vehiculo_adelante(vehiculos)
		if lider == null:
			continue
		var dist := v.obtener_distancia_a(lider)
		if dist > 450.0:
			continue
		var cierre := v.velocidad - lider.velocidad - dist / 400.0
		if cierre > mejor_cierre:
			mejor = v
			mejor_cierre = cierre
	if mejor == null:
		aviso.emit("No hay un conductor en situación de riesgo ahora", COLOR_AMARILLO)
		return
	mejor.distraer(160)
	aviso.emit("Un conductor se distrajo con el celular...", COLOR_AMARILLO)


func exportar() -> Array[String]:
	var rutas := stats.exportar(peatones.cruzaron)
	if not rutas.is_empty():
		var nombres: PackedStringArray = []
		for r in rutas:
			nombres.append(r.get_file())
		aviso.emit("Reporte guardado: %s" % ", ".join(nombres), COLOR_VERDE)
		print("[reporte] ", ", ".join(rutas))
	else:
		aviso.emit("Todavía no hay datos para exportar", COLOR_AMARILLO)
	return rutas


func exportar_si_corresponde() -> void:
	## Guarda el reporte automáticamente al terminar una simulación suficientemente larga.
	if Ajustes.cfg["reportes"]["auto_exportar"] and stats.hay_datos_suficientes():
		var rutas := stats.exportar(peatones.cruzaron)
		if not rutas.is_empty():
			print("[reporte] ", ", ".join(rutas))


# --------------------------------------------------
# Avance de la simulación
# --------------------------------------------------
func _fuera_de_mapa(v: Vehiculo) -> bool:
	if v.direccion == Entorno.DERECHA:
		return v.x > Ajustes.ANCHO + 120.0
	if v.direccion == Entorno.IZQUIERDA:
		return v.x < -120.0
	if v.direccion == Entorno.ABAJO:
		return v.y > Ajustes.ALTO + 120.0
	return v.y < -120.0


func _reciclar_vehiculos() -> void:
	## Los vehículos que salen del mapa reaparecen por el otro extremo mientras no se supere el objetivo.
	var restantes := vehiculos.size()
	var nuevos: Array = []
	for v: Vehiculo in vehiculos:
		if v.eliminar:                         # la grúa retiró un vehículo chocado
			restantes -= 1
			v.queue_free()
			continue
		if _fuera_de_mapa(v):
			stats.registrar_salida(v)
			if v.prioridad or restantes > Ajustes.target_vehiculos:
				restantes -= 1
				v.queue_free()
				continue
			v.reciclar(vehiculos)
			v.actualizar_luces()
			v.reiniciar_interpolacion()
		nuevos.append(v)
	vehiculos = nuevos


func _spawnear_si_faltan() -> void:
	if vehiculos.size() >= Ajustes.target_vehiculos or frames % 15 != 0:
		return
	var v := Vehiculo.new(0.0, 0.0, randi() % 4, randi() % Entorno.num_carriles())
	if v.colocar_en_entrada(vehiculos, randf_range(150.0, 300.0)):
		_agregar(v)
	else:
		v.free()


func paso() -> void:
	## Un tick de simulación (1/60 s).
	if Ajustes.pausado:
		return
	frames += 1
	semaforo.actualizar()

	var ambulancias: Array = []
	var giradores: Array = []
	for v: Vehiculo in vehiculos:
		if v.eliminar:
			continue
		if v.prioridad:
			ambulancias.append(v)
		if v.girando:
			giradores.append(v)
	for v: Vehiculo in vehiculos:
		v.mover(semaforo, vehiculos, peatones.lista, ambulancias, giradores)

	if Ajustes.choques_activados:
		for par in Choques.detectar(vehiculos):
			stats.choques += 1
			aviso.emit("Choque: %s y %s" % [par[0].tipo, par[1].tipo], COLOR_ROJO)

	peatones.actualizar(semaforo, vehiculos)

	while not Vehiculo.eventos.is_empty():
		var evento: Array = Vehiculo.eventos.pop_back()
		if evento[0] == "giro":
			stats.registrar_giro(evento[1])

	_reciclar_vehiculos()
	_spawnear_si_faltan()

	if Ajustes.ambulancias_activadas:
		proxima_ambulancia -= 1
		if proxima_ambulancia <= 0:
			spawnear_ambulancia()
			_programar_ambulancia()

	for v: Vehiculo in vehiculos:
		v.sincronizar()
		var c := v.centro()
		if c.x > -260.0 and c.x < Ajustes.ANCHO + 260.0 and c.y > -260.0 and c.y < Ajustes.ALTO + 260.0:
			v.queue_redraw()

	efectos.paso()
	stats.muestrear(self)
