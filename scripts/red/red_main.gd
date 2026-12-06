extends Node3D
## Escena de la red de calles: editor (dibujar nodos y tramos) y simulación sobre la red dibujada.
## Modo captura para pruebas: godot --path . res://red.tscn -- --captura=ruta.png --red=cruz|t|cuadricula|curva
##   --cuadros= --noche --clima= --dist= --pitch= --yaw= --camara=orbital|cenital|seguir --semilla= --autos= --edicion

var red: RedModelo = RedModelo.new()
var geo: RedGeometria = RedGeometria.new()
var mundo: MundoRed
var ambiente: Ambiente
var rig: CamaraRig
var sim: SimulacionRed
var semaforos: SemaforosRed

var editor: EditorRed
var ui: RedUI

var _version_dibujada: int = -1
var _modo_captura: bool = false
var _modo_sim: bool = false
var _der: bool = false
var _cen: bool = false
var _izq: bool = false
var _arrastro: bool = false
var _click_pos: Vector2 = Vector2.ZERO
var _panel_oculto: bool = false
var _t_edificios: float = -1.0           # cuenta atrás para reconstruir los edificios tras editar
const VELOCIDADES := [1, 2, 4, 8]


func _ready() -> void:
	Ajustes.cargar()
	get_window().title = "Simulador de Tráfico 3D - Red de calles"
	ambiente = Ambiente.new()
	add_child(ambiente)
	mundo = MundoRed.new()
	add_child(mundo)
	sim = SimulacionRed.new()
	add_child(sim)
	semaforos = SemaforosRed.new()
	semaforos.sim = sim
	add_child(semaforos)
	rig = CamaraRig.new()
	rig.sim = sim
	rig.centro_fijo = Vector3.ZERO
	rig.limite_desplazar = Vector2(160.0, 120.0)
	rig.distancia = 120.0
	rig.distancia_cenital_max = 420.0
	add_child(rig)
	ambiente.seguir = rig.camara
	var args := _leer_args()
	if args.has("red"):
		red.ejemplo(args["red"])
	if args.has("captura") and not args.has("edicion"):
		await _capturar(args)
		return
	editor = EditorRed.new()
	editor.red = red
	editor.camara = rig.camara
	editor.cambio.connect(_al_editar)
	editor.estado.connect(func(t: String, error: bool) -> void: ui.mensaje(t, error))
	editor.seleccion_cambio.connect(func() -> void: ui.refrescar())
	add_child(editor)
	ui = RedUI.new()
	ui.editor = editor
	add_child(ui)
	ui.poner_simulacion(sim)
	_conectar_ui()
	if args.has("captura"):
		await _capturar_edicion(args)
		return
	if red.vacia():
		if not _cargar(true):
			red.ejemplo("cruz")
	reconstruir(true)
	_entrar_edicion()


func _conectar_ui() -> void:
	ui.herramienta.connect(func(h: int) -> void:
		editor.cambiar_herramienta(h)
		ui.refrescar())
	ui.ejemplo.connect(_cargar_ejemplo)
	ui.simular.connect(_entrar_sim)
	ui.editar.connect(_entrar_edicion)
	ui.volver_al_menu.connect(_volver_al_menu)
	ui.guardar.connect(_guardar)
	ui.cargar.connect(func() -> void: _cargar(false))
	ui.deshacer.connect(func() -> void: editor.deshacer())
	ui.snap.connect(func(a: bool) -> void:
		editor.snap = a
		ui.refrescar())
	ui.pausa.connect(func() -> void: Ajustes.pausado = not Ajustes.pausado)
	ui.velocidad.connect(_cambiar_velocidad)
	ui.caudal.connect(func(d: float) -> void: sim.caudal = clampf(sim.caudal + d, 2.0, 40.0))
	ui.noche.connect(func() -> void:
		Ajustes.noche = not Ajustes.noche
		_aplicar_ambiente())
	ui.lluvia.connect(func() -> void:
		Ajustes.clima = "seco" if Ajustes.clima == "lluvia" else "lluvia"
		_aplicar_ambiente())
	ui.camara.connect(func() -> void: rig.siguiente_modo())
	ui.alternar.connect(_alternar)
	ui.exportar.connect(_exportar)
	ui.peatones_ritmo.connect(func(d: float) -> void: sim.peatones.por_minuto = clampf(sim.peatones.por_minuto + d, 0.0, 12.0))
	ui.reiniciar.connect(func() -> void:
		sim.iniciar(geo)
		rig.seleccion = null)


# --------------------------------------------------
# Modos
# --------------------------------------------------
func _entrar_edicion() -> void:
	_modo_sim = false
	sim.detener()
	Ajustes.pausado = false
	rig.seleccion = null
	rig.yaw = 0.0
	rig.distancia_cenital = 260.0
	rig.poner_modo(CamaraRig.Modo.CENITAL)
	editor.activo = true
	ui.poner_modo_sim(false)
	reconstruir(true)
	_avisar_problemas()


func _entrar_sim() -> void:
	var problemas := red.problemas()
	if not problemas.is_empty():
		ui.mensaje(problemas[0], true)
		return
	_modo_sim = true
	editor.activo = false
	reconstruir(true)
	sim.escala_tiempo = 1
	sim.iniciar(geo)
	Ajustes.pausado = false
	rig.poner_modo(CamaraRig.Modo.ORBITAL)
	rig.pitch = deg_to_rad(50.0)
	ui.poner_modo_sim(true)
	ui.mensaje("")
	_aplicar_ambiente()


func _volver_al_menu() -> void:
	Ajustes.pausado = false
	get_tree().change_scene_to_file("res://main.tscn")


func _avisar_problemas() -> void:
	var p := red.problemas()
	if p.is_empty():
		ui.mensaje("")
	else:
		ui.advertencia(p[0])


func _al_editar() -> void:
	## La red cambió en el editor: se redibujan las calles al instante y los edificios cuando se deja de editar.
	reconstruir(false)
	_t_edificios = 0.6
	_avisar_problemas()
	ui.refrescar()


func _cargar_ejemplo(nombre: String) -> void:
	editor.limpiar_historial()
	if nombre == "vacio":
		red.limpiar()
	else:
		red.ejemplo(nombre)
	editor._limpiar_seleccion()
	editor.cambiar_herramienta(editor.herramienta)
	reconstruir(true)
	_avisar_problemas()


func _alternar(que: String) -> void:
	match que:
		"peatones":
			Ajustes.peatones_activados = not Ajustes.peatones_activados
		"ambulancias":
			Ajustes.ambulancias_activadas = not Ajustes.ambulancias_activadas
		"choques":
			Ajustes.choques_activados = not Ajustes.choques_activados
		"graficos":
			ui.mostrar_graficos = not ui.mostrar_graficos
			ui.ocultar_todo(_panel_oculto)


func _exportar() -> void:
	if not sim.stats.hay_datos_suficientes():
		ui.mensaje("Todavía hay pocos datos: dejá correr la simulación unos segundos.", true)
		return
	var rutas := sim.stats.exportar(sim.peatones.cruzaron)
	if rutas.is_empty():
		ui.mensaje("No se pudo escribir el reporte.", true)
	else:
		ui.mensaje("Reporte guardado: " + ", ".join(rutas.map(func(r: String) -> String: return r.get_file())) + "  en  " + Estadisticas.carpeta_reportes())


func _cambiar_velocidad(d: int) -> void:
	var i := clampi(VELOCIDADES.find(sim.escala_tiempo) + d, 0, VELOCIDADES.size() - 1)
	sim.escala_tiempo = VELOCIDADES[i]


func _aplicar_ambiente(inmediato: bool = false) -> void:
	ambiente.aplicar(inmediato)
	mundo.aplicar_ambiente()
	semaforos._ultimo = ""
	Vehiculo.ajustar_materiales_ambiente()
	for v: VehiculoRed in sim.vehiculos:
		v.actualizar_luces()


# --------------------------------------------------
# Guardado
# --------------------------------------------------
func _ruta_red() -> String:
	var base := ProjectSettings.globalize_path("res://").path_join("redes") if OS.has_feature("editor") else OS.get_user_data_dir().path_join("redes")
	DirAccess.make_dir_recursive_absolute(base)
	return base.path_join("red.json")


func _guardar() -> void:
	var ruta := _ruta_red()
	if red.guardar(ruta):
		ui.mensaje("Red guardada en " + ruta)
	else:
		ui.mensaje("No se pudo guardar la red.", true)


func _cargar(silencioso: bool) -> bool:
	var ruta := _ruta_red()
	if not FileAccess.file_exists(ruta):
		if not silencioso:
			ui.mensaje("Todavía no hay ninguna red guardada.", true)
		return false
	if not red.cargar(ruta):
		if not silencioso:
			ui.mensaje("El archivo de la red no se pudo leer.", true)
		return false
	if not silencioso:
		editor.limpiar_historial()
		editor._limpiar_seleccion()
		reconstruir(true)
		_avisar_problemas()
		ui.mensaje("Red cargada.")
	return true


# --------------------------------------------------
# Entrada
# --------------------------------------------------
func _process(delta: float) -> void:
	if _modo_captura:
		return
	if _t_edificios > 0.0:
		_t_edificios -= delta
		if _t_edificios <= 0.0:
			mundo.reconstruir_edificios()
	if _modo_sim:
		ui.actualizar_sim(sim, rig)


func _unhandled_input(evento: InputEvent) -> void:
	if _modo_captura or editor == null:
		return
	if evento is InputEventKey and evento.pressed and not evento.echo:
		_tecla(evento.keycode, evento.ctrl_pressed)
	elif evento is InputEventMouseButton:
		var b: int = evento.button_index
		if b == MOUSE_BUTTON_WHEEL_UP and evento.pressed:
			rig.rueda(true)
		elif b == MOUSE_BUTTON_WHEEL_DOWN and evento.pressed:
			rig.rueda(false)
		elif b == MOUSE_BUTTON_RIGHT:
			_der = evento.pressed
			if evento.pressed:
				_click_pos = evento.position
				_arrastro = false
			elif not _arrastro and not _modo_sim:
				editor.clic_derecho()
		elif b == MOUSE_BUTTON_MIDDLE:
			_cen = evento.pressed
		elif b == MOUSE_BUTTON_LEFT:
			_izq = evento.pressed
			if _modo_sim:
				if evento.pressed:
					_click_pos = evento.position
					_arrastro = false
				elif not _arrastro:
					rig.elegir_por_rayo(evento.position)
			elif evento.pressed:
				editor.clic(evento.position)
			else:
				editor.soltar()
	elif evento is InputEventMouseMotion:
		if _modo_sim:
			if _izq and evento.position.distance_to(_click_pos) > 5.0:
				_arrastro = true
			if _der:
				if evento.position.distance_to(_click_pos) > 3.0:
					_arrastro = true
				if Input.is_key_pressed(KEY_SHIFT):
					rig.desplazar(evento.relative)
				else:
					rig.girar(evento.relative)
			elif _cen:
				rig.desplazar(evento.relative)
		else:
			editor.mover_mouse(evento.position)
			if _der or _cen:
				if evento.position.distance_to(_click_pos) > 3.0 or _cen:
					_arrastro = true
				rig.desplazar(evento.relative)


func _tecla(codigo: Key, ctrl: bool) -> void:
	if not _modo_sim:
		if editor.tecla(codigo, ctrl):
			ui.refrescar()
			return
		if codigo == KEY_ESCAPE:
			_volver_al_menu()
		elif codigo == KEY_ENTER or codigo == KEY_KP_ENTER:
			_entrar_sim()
		elif codigo == KEY_G:
			editor.snap = not editor.snap
			ui.refrescar()
		elif codigo == KEY_H:
			_panel_oculto = not _panel_oculto
			ui.ocultar_todo(_panel_oculto)
		return
	match codigo:
		KEY_ESCAPE:
			_entrar_edicion()
		KEY_SPACE:
			Ajustes.pausado = not Ajustes.pausado
		KEY_N:
			Ajustes.noche = not Ajustes.noche
			_aplicar_ambiente()
		KEY_L:
			Ajustes.clima = "seco" if Ajustes.clima == "lluvia" else "lluvia"
			_aplicar_ambiente()
		KEY_V:
			rig.siguiente_modo()
		KEY_1:
			rig.poner_modo(CamaraRig.Modo.ORBITAL)
		KEY_2:
			rig.poner_modo(CamaraRig.Modo.CENITAL)
		KEY_3:
			rig.poner_modo(CamaraRig.Modo.SEGUIR)
		KEY_4:
			rig.poner_modo(CamaraRig.Modo.CONDUCTOR)
		KEY_TAB:
			rig.elegir_vehiculo(true)
			if rig.modo == CamaraRig.Modo.ORBITAL or rig.modo == CamaraRig.Modo.CENITAL:
				rig.poner_modo(CamaraRig.Modo.SEGUIR)
		KEY_F:
			rig.centrar()
		KEY_H:
			_panel_oculto = not _panel_oculto
			ui.ocultar_todo(_panel_oculto)
		KEY_G:
			_alternar("graficos")
		KEY_E:
			_exportar()
		KEY_P:
			_alternar("peatones")
		KEY_R:
			sim.iniciar(geo)
		KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
			_cambiar_velocidad(1)
		KEY_MINUS, KEY_KP_SUBTRACT:
			_cambiar_velocidad(-1)


func _leer_args() -> Dictionary:
	var d := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var partes := a.substr(2).split("=", true, 1)
			d[partes[0]] = partes[1] if partes.size() > 1 else "1"
	return d


func reconstruir(con_edificios: bool = true) -> void:
	geo.construir(red)
	mundo.geo = geo
	mundo.reconstruir_calles()
	if con_edificios:
		mundo.reconstruir_edificios()
	semaforos.reconstruir(geo)
	_version_dibujada = red.version


func _physics_process(_delta: float) -> void:
	if not _modo_captura and _modo_sim:
		sim.paso()


func _capturar_edicion(args: Dictionary) -> void:
	## Captura de la interfaz de edición (para pruebas): --edicion --sel=nodo:ID|tramo:ID --herramienta=0..3
	_modo_captura = true
	reconstruir(true)
	ambiente.aplicar(true)
	mundo.aplicar_ambiente()
	rig.centrar()
	rig.yaw = 0.0
	rig.distancia_cenital = float(args.get("dist", "200"))
	rig.poner_modo(CamaraRig.Modo.CENITAL)
	editor.herramienta = int(args.get("herramienta", "0"))
	if args.has("sel"):
		var p: PackedStringArray = args["sel"].split(":")
		editor.sel_tipo = p[0]
		editor.sel_id = int(p[1])
	_modo_captura = false
	if args.has("simular"):
		_entrar_sim()
		_modo_captura = true
		sim.caudal = float(args.get("caudal", "6"))
		for i in range(int(args.get("cuadros", "900"))):
			sim.paso()
		for v: VehiculoRed in sim.vehiculos:
			v.reiniciar_interpolacion()
		ui.actualizar_sim(sim, rig)
	ui.refrescar()
	for i in range(14):
		rig.camara.global_transform = rig._objetivo_transform()
		await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png(args["captura"])
	print("[captura] ", args["captura"], " ", img.get_size())
	get_tree().quit()


func _capturar(args: Dictionary) -> void:
	_modo_captura = true
	seed(int(args.get("semilla", "7")))
	if args.has("clima"):
		Ajustes.clima = args["clima"]
	Ajustes.noche = args.has("noche")
	reconstruir(true)
	ambiente.aplicar(true)
	mundo.aplicar_ambiente()
	if args.has("simular"):
		if args.has("caudal"):
			sim.caudal = float(args["caudal"])
		sim.iniciar(geo)
		for i in range(int(args.get("cuadros", "1800"))):
			sim.paso()
		for v: VehiculoRed in sim.vehiculos:
			v.reiniciar_interpolacion()
	rig.centrar()
	rig.yaw = deg_to_rad(float(args.get("yaw", "20")))
	rig.pitch = deg_to_rad(float(args.get("pitch", "50")))
	rig.distancia = float(args.get("dist", "120"))
	rig.distancia_cenital = float(args.get("dist", "160"))
	if args.get("camara", "orbital") == "cenital":
		rig.modo = CamaraRig.Modo.CENITAL
	elif args.get("camara", "orbital") in ["seguir", "conductor"]:
		rig.elegir_vehiculo(true)
		for i in range(int(args.get("vehiculo", "0"))):
			rig.elegir_vehiculo(true)
		rig.poner_modo(CamaraRig.Modo.SEGUIR if args["camara"] == "seguir" else CamaraRig.Modo.CONDUCTOR)
	if args.has("foco"):
		var f: PackedStringArray = args["foco"].split(",")
		rig.foco = Vector3(float(f[0]), 0.0, float(f[1]))
	for i in range(10):
		rig.camara.global_transform = rig._objetivo_transform()
		await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png(args["captura"])
	print("[captura] ", args["captura"], " ", img.get_size())
	get_tree().quit()
