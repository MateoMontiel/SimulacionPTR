extends Node2D
## Escena principal: arma el mundo, la simulación, el HUD y el menú; maneja la cámara, el ambiente
## (día / noche / lluvia) y el teclado.
##
## Atajos: Espacio pausa · H HUD · G gráficos · E exportar · C provocar choque · A ambulancia ·
##         N noche · R reiniciar · F centrar cámara · Esc menú · rueda: zoom · botón derecho/central: mover

const ZOOM_MIN := 0.8
const ZOOM_MAX := 2.6
const COLOR_DIA := Color(1.0, 1.0, 1.0)
const COLOR_DIA_LLUVIA := Color(0.78, 0.83, 0.92)
const COLOR_NOCHE := Color(0.17, 0.20, 0.36)
const COLOR_NOCHE_LLUVIA := Color(0.14, 0.16, 0.29)

var sim: Simulacion
var mundo: Mundo
var semaforos: SemaforosVista
var camara: Camera2D
var modulador: CanvasModulate
var hud: Hud
var menu: Menu
var lluvia: CPUParticles2D

var _capa_ui: CanvasLayer
var _capa_lluvia: CanvasLayer
var _zoom: float = 1.0
var _arrastrando: bool = false
var _tween_ambiente: Tween


func _ready() -> void:
	Ajustes.cargar()
	get_window().title = "Simulador de Tráfico"
	RenderingServer.set_default_clear_color(Color(0.07, 0.08, 0.10))

	modulador = CanvasModulate.new()
	add_child(modulador)
	mundo = Mundo.new()
	add_child(mundo)
	sim = Simulacion.new()
	add_child(sim)
	semaforos = SemaforosVista.new()
	semaforos.sim = sim
	add_child(semaforos)

	camara = Camera2D.new()
	camara.position = Vector2(Ajustes.ANCHO / 2.0, Ajustes.ALTO / 2.0)
	camara.process_callback = Camera2D.CAMERA2D_PROCESS_PHYSICS   # con interpolación de física la cámara va en física
	add_child(camara)

	_capa_lluvia = CanvasLayer.new()
	_capa_lluvia.layer = 5
	add_child(_capa_lluvia)
	_crear_lluvia()

	_capa_ui = CanvasLayer.new()
	_capa_ui.layer = 10
	add_child(_capa_ui)
	hud = Hud.new()
	hud.sim = sim
	_capa_ui.add_child(hud)
	menu = Menu.new()
	_capa_ui.add_child(menu)

	sim.aviso.connect(hud.avisar)
	sim.entorno_cambio.connect(_al_cambiar_entorno)
	hud.pedido.connect(_al_pedido)
	menu.iniciar.connect(_iniciar)
	menu.clima_elegido.connect(func(c: String) -> void:
		sim.cambiar_clima(c)
		menu.actualizar())
	menu.avenida_elegida.connect(func(t: String) -> void:
		sim.cambiar_avenida(t)
		menu.actualizar())

	var args := _leer_args()
	if args.has("captura"):
		_capturar(args)
		return
	sim.reiniciar()
	_aplicar_ambiente(true)


func _physics_process(_delta: float) -> void:
	if not _modo_captura:
		sim.paso()


# --------------------------------------------------
# Modo captura (pruebas): godot --path . -- --captura=ruta.png --cuadros=1800 --clima=lluvia ...
# Opciones: --captura= --cuadros= --clima= --avenida= --noche --semilla= --hud=0|1|2 --grafico=0..3
#           --zoom= --foco=x,y --autos= --menu
# --------------------------------------------------
var _modo_captura: bool = false


func _leer_args() -> Dictionary:
	var d := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var partes := a.substr(2).split("=", true, 1)
			d[partes[0]] = partes[1] if partes.size() > 1 else "1"
	return d


func _capturar(args: Dictionary) -> void:
	_modo_captura = true
	if not args.has("menu"):
		menu.hide()
	seed(int(args.get("semilla", "7")))
	if args.has("clima"):
		Ajustes.clima = args["clima"]
	if args.has("avenida"):
		Ajustes.tipo_avenida = args["avenida"]
	Ajustes.noche = args.has("noche")
	Ajustes.target_vehiculos = int(args.get("autos", "24"))
	sim.reiniciar()
	for i in range(int(args.get("cuadros", "1200"))):
		sim.paso()
	for v: Vehiculo in sim.vehiculos:
		v.reiniciar_interpolacion()
	hud.modo = int(args.get("hud", "0"))
	hud._aplicar_modo()
	hud.cambiar_grafico(int(args.get("grafico", "0")))
	_aplicar_ambiente(true)
	mundo.actualizar_luces()
	_zoom = float(args.get("zoom", "1.0"))
	camara.zoom = Vector2(_zoom, _zoom)
	if args.has("foco"):
		var f: PackedStringArray = args["foco"].split(",")
		camara.position = Vector2(float(f[0]), float(f[1]))
	# dejar que se dibuje un par de cuadros antes de capturar
	for i in range(8):
		await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png(args["captura"])
	print("[captura] ", args["captura"], " ", img.get_size())
	get_tree().quit()


func _process(delta: float) -> void:
	# zoom suave y límites de la cámara
	var z := lerpf(camara.zoom.x, _zoom, clampf(delta * 10.0, 0.0, 1.0))
	camara.zoom = Vector2(z, z)
	_limitar_camara()


func _notification(que: int) -> void:
	if que == NOTIFICATION_WM_CLOSE_REQUEST and sim != null:
		sim.exportar_si_corresponde()


# --------------------------------------------------
# Ambiente: día / noche / lluvia
# --------------------------------------------------
func _crear_lluvia() -> void:
	lluvia = CPUParticles2D.new()
	lluvia.amount = 520
	lluvia.lifetime = 0.7
	lluvia.preprocess = 0.7
	lluvia.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	lluvia.emission_rect_extents = Vector2(1100, 8)
	lluvia.position = Vector2(Ajustes.ANCHO / 2.0, -40)
	lluvia.direction = Vector2(0.16, 1.0)
	lluvia.spread = 2.0
	lluvia.gravity = Vector2.ZERO
	lluvia.initial_velocity_min = 1000.0
	lluvia.initial_velocity_max = 1350.0
	lluvia.particle_flag_align_y = true
	lluvia.color = Color(0.75, 0.82, 1.0, 0.42)
	var img := Image.create(2, 22, false, Image.FORMAT_RGBA8)
	for y in range(22):
		var a := 1.0 - absf(float(y) - 11.0) / 11.0
		img.set_pixel(0, y, Color(1, 1, 1, a))
		img.set_pixel(1, y, Color(1, 1, 1, a * 0.6))
	lluvia.texture = ImageTexture.create_from_image(img)
	lluvia.emitting = false
	_capa_lluvia.add_child(lluvia)
	get_viewport().size_changed.connect(_ajustar_lluvia)
	_ajustar_lluvia()


func _ajustar_lluvia() -> void:
	var tam := get_viewport().get_visible_rect().size
	lluvia.position = Vector2(tam.x / 2.0, -40.0)
	lluvia.emission_rect_extents = Vector2(tam.x / 2.0 + 120.0, 8.0)


func _al_cambiar_entorno() -> void:
	mundo.reconstruir()
	_aplicar_ambiente()


func _aplicar_ambiente(inmediato: bool = false) -> void:
	var lluvia_on := Ajustes.clima == "lluvia"
	var objetivo := COLOR_DIA
	if Ajustes.noche:
		objetivo = COLOR_NOCHE_LLUVIA if lluvia_on else COLOR_NOCHE
	elif lluvia_on:
		objetivo = COLOR_DIA_LLUVIA
	lluvia.emitting = lluvia_on
	Ajustes.ambiente = objetivo
	mundo.actualizar_luces()
	for v: Vehiculo in sim.vehiculos:
		v.actualizar_luces()
	if _tween_ambiente != null:
		_tween_ambiente.kill()
	if inmediato:
		modulador.color = objetivo
	else:
		_tween_ambiente = create_tween()
		_tween_ambiente.tween_property(modulador, "color", objetivo, 0.8)


# --------------------------------------------------
# Cámara
# --------------------------------------------------
func _limitar_camara() -> void:
	var tam := get_viewport().get_visible_rect().size / camara.zoom.x
	var mitad := tam / 2.0
	var c := camara.position
	c.x = clampf(c.x, mitad.x, maxf(mitad.x, Ajustes.ANCHO - mitad.x)) if Ajustes.ANCHO - mitad.x > mitad.x else Ajustes.ANCHO / 2.0
	c.y = clampf(c.y, mitad.y, maxf(mitad.y, Ajustes.ALTO - mitad.y)) if Ajustes.ALTO - mitad.y > mitad.y else Ajustes.ALTO / 2.0
	camara.position = c


func centrar_camara() -> void:
	_zoom = 1.0
	camara.position = Vector2(Ajustes.ANCHO / 2.0, Ajustes.ALTO / 2.0)


# --------------------------------------------------
# Entrada
# --------------------------------------------------
func _iniciar() -> void:
	menu.hide()
	Ajustes.pausado = false
	sim.reiniciar()


func _mostrar_menu() -> void:
	sim.exportar_si_corresponde()
	menu.actualizar()
	menu.show()


func _unhandled_input(evento: InputEvent) -> void:
	if evento is InputEventKey and evento.pressed and not evento.echo:
		_tecla(evento.keycode)
	elif evento is InputEventMouseButton:
		if evento.button_index == MOUSE_BUTTON_WHEEL_UP and evento.pressed:
			_zoom = clampf(_zoom * 1.12, ZOOM_MIN, ZOOM_MAX)
		elif evento.button_index == MOUSE_BUTTON_WHEEL_DOWN and evento.pressed:
			_zoom = clampf(_zoom / 1.12, ZOOM_MIN, ZOOM_MAX)
		elif evento.button_index == MOUSE_BUTTON_RIGHT or evento.button_index == MOUSE_BUTTON_MIDDLE:
			_arrastrando = evento.pressed
	elif evento is InputEventMouseMotion and _arrastrando:
		camara.position -= evento.relative / camara.zoom.x


func _tecla(codigo: Key) -> void:
	if menu.visible:
		if codigo == KEY_ENTER or codigo == KEY_KP_ENTER:
			_iniciar()
		return
	match codigo:
		KEY_ESCAPE:
			_mostrar_menu()
		KEY_SPACE:
			_al_pedido("pausa")
		KEY_H:
			hud.alternar_modo()
		KEY_G:
			hud.alternar_graficos()
		KEY_E:
			_al_pedido("exportar")
		KEY_R:
			_al_pedido("reiniciar")
		KEY_C:
			sim.provocar_choque()
		KEY_A:
			sim.spawnear_ambulancia()
		KEY_N:
			_al_pedido("toggle:noche")
		KEY_F:
			centrar_camara()


func _al_pedido(accion: String) -> void:
	## Aplica las acciones pedidas desde el HUD o el teclado.
	if accion == "pausa":
		Ajustes.pausado = not Ajustes.pausado
	elif accion == "reiniciar":
		sim.reiniciar()
	elif accion == "cambiar_semaforo":
		sim.semaforo.forzar_cambio()
	elif accion.begins_with("clima:"):
		sim.cambiar_clima(accion.get_slice(":", 1))
	elif accion.begins_with("avenida:"):
		sim.cambiar_avenida(accion.get_slice(":", 1))
	elif accion == "caudal:-":
		Ajustes.target_vehiculos = maxi(8, Ajustes.target_vehiculos - 2)
	elif accion == "caudal:+":
		Ajustes.target_vehiculos = mini(60, Ajustes.target_vehiculos + 2)
	elif accion == "vel:-":
		Ajustes.velocidad_multiplicador = maxf(0.2, Ajustes.velocidad_multiplicador - 0.2)
	elif accion == "vel:+":
		Ajustes.velocidad_multiplicador = minf(3.0, Ajustes.velocidad_multiplicador + 0.2)
	elif accion == "dur:-":
		Ajustes.duracion_semaforo_segundos = maxf(2.0, Ajustes.duracion_semaforo_segundos - 1.0)
	elif accion == "dur:+":
		Ajustes.duracion_semaforo_segundos = minf(20.0, Ajustes.duracion_semaforo_segundos + 1.0)
	elif accion == "toggle:giros":
		Ajustes.giros_activados = not Ajustes.giros_activados
		if Ajustes.giros_activados:
			sim.aplicar_giros()
	elif accion == "toggle:peatones":
		Ajustes.peatones_activados = not Ajustes.peatones_activados
	elif accion == "toggle:ambulancias":
		Ajustes.ambulancias_activadas = not Ajustes.ambulancias_activadas
	elif accion == "toggle:choques":
		Ajustes.choques_activados = not Ajustes.choques_activados
	elif accion == "toggle:noche":
		sim.alternar_noche()
	elif accion == "graficos":
		hud.alternar_graficos()
	elif accion == "graf:-":
		hud.cambiar_grafico(-1)
	elif accion == "graf:+":
		hud.cambiar_grafico(1)
	elif accion == "exportar":
		sim.exportar()
	elif accion == "menu":
		_mostrar_menu()
