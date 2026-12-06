extends Node3D
## Escena principal 3D: arma el ambiente, el mundo, la simulación, los semáforos, la cámara y la
## interfaz (HUD y menú en 2D por encima), y maneja el mouse y el teclado.
##
## Teclado:  Espacio pausa · H HUD · G gráficos · E exportar · C provocar choque · A ambulancia ·
##           N noche · R reiniciar · V cambiar de cámara · 1-4 elegir cámara · Tab siguiente
##           vehículo · F centrar la cámara · Esc menú
## Mouse:    rueda = zoom · botón derecho = girar · botón central (o Mayús + derecho) = mover ·
##           clic sobre un vehículo = seguirlo

var sim: Simulacion
var mundo: Mundo
var semaforos: SemaforosVista
var ambiente: Ambiente
var rig: CamaraRig
var hud: Hud
var menu: Menu

var _capa_ui: CanvasLayer
var _geometria_construida: String = ""
var _der: bool = false
var _cen: bool = false
var _izq: bool = false
var _click_pos: Vector2 = Vector2.ZERO
var _arrastro: bool = false
var _modo_captura: bool = false


func _ready() -> void:
	Ajustes.cargar()
	get_window().title = "Simulador de Tráfico 3D"

	ambiente = Ambiente.new()
	add_child(ambiente)
	mundo = Mundo.new()
	add_child(mundo)
	sim = Simulacion.new()
	add_child(sim)
	semaforos = SemaforosVista.new()
	semaforos.sim = sim
	add_child(semaforos)
	rig = CamaraRig.new()
	rig.sim = sim
	add_child(rig)
	ambiente.seguir = rig.camara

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
	rig.cambio.connect(hud.set_camara)
	menu.iniciar.connect(_iniciar)
	menu.red_elegida.connect(func() -> void: get_tree().change_scene_to_file("res://red.tscn"))
	menu.clima_elegido.connect(func(c: String) -> void:
		sim.cambiar_clima(c)
		menu.actualizar())
	menu.avenida_elegida.connect(func(t: String) -> void:
		sim.cambiar_avenida(t)
		menu.actualizar())
	menu.interseccion_editada.connect(_al_editar_interseccion)
	menu.editor_visible.connect(func(abierto: bool) -> void: hud.visible = not abierto)

	_geometria_construida = Ajustes.firma_interseccion()
	hud.set_camara(CamaraRig.NOMBRES[rig.modo])
	var args := _leer_args()
	if args.has("captura"):
		_capturar(args)
		return
	sim.reiniciar()
	_aplicar_ambiente(true)


func _physics_process(_delta: float) -> void:
	if not _modo_captura:
		sim.paso()


func _notification(que: int) -> void:
	if que == NOTIFICATION_WM_CLOSE_REQUEST and sim != null:
		sim.exportar_si_corresponde()


# --------------------------------------------------
# Modo captura (pruebas): godot --path . -- --captura=ruta.png --cuadros=1800 --clima=lluvia ...
# Opciones: --captura= --cuadros= --clima= --avenida= --noche --semilla= --hud=0|1|2 --grafico=0..3
#           --autos= --menu --editor --camara=orbital|cenital|seguir|conductor --yaw= --pitch= --dist= --foco=x,z
#           --lh= --lv= (carriles por sentido, 1-4)  --brazos=ONES (letras de los brazos que existen)
#           --flujo=O,E,N,S (porcentajes)  --verde=h,v (segundos)
# --------------------------------------------------
func _leer_args() -> Dictionary:
	var d := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var partes := a.substr(2).split("=", true, 1)
			d[partes[0]] = partes[1] if partes.size() > 1 else "1"
	return d


func _capturar(args: Dictionary) -> void:
	_modo_captura = true
	if not args.has("menu") and not args.has("editor"):
		menu.hide()
	seed(int(args.get("semilla", "7")))
	if args.has("clima"):
		Ajustes.clima = args["clima"]
	if args.has("avenida"):
		Ajustes.aplicar_preset(args["avenida"])
	if args.has("lh"):
		Ajustes.carriles_h = clampi(int(args["lh"]), 1, 4)
	if args.has("lv"):
		Ajustes.carriles_v = clampi(int(args["lv"]), 1, 4)
	if args.has("brazos"):
		for b in Ajustes.NOMBRES_BRAZOS:
			Ajustes.brazos[b] = b in String(args["brazos"]).to_upper()
	if args.has("flujo"):
		var fl: PackedStringArray = args["flujo"].split(",")
		for i in range(mini(4, fl.size())):
			Ajustes.flujo[Ajustes.NOMBRES_BRAZOS[i]] = int(fl[i])
	if args.has("verde"):
		var vd: PackedStringArray = args["verde"].split(",")
		Ajustes.verde_h_s = float(vd[0])
		Ajustes.verde_v_s = float(vd[vd.size() - 1])
	Ajustes.normalizar_interseccion()
	Ajustes.noche = args.has("noche")
	Ajustes.target_vehiculos = int(args.get("autos", "24"))
	_reconstruir_si_cambio()
	sim.reiniciar()
	for i in range(int(args.get("cuadros", "1200"))):
		sim.paso()
	for v: Vehiculo in sim.vehiculos:
		v.reiniciar_interpolacion()
	hud.modo = int(args.get("hud", "0"))
	hud._aplicar_modo()
	hud.cambiar_grafico(int(args.get("grafico", "0")))
	_aplicar_ambiente(true)
	rig.centrar()
	if args.has("editor"):
		menu.abrir_editor()
	if args.has("yaw"):
		rig.yaw = deg_to_rad(float(args["yaw"]))
	if args.has("pitch"):
		rig.pitch = deg_to_rad(float(args["pitch"]))
	if args.has("dist"):
		rig.distancia = float(args["dist"])
		rig.distancia_cenital = float(args["dist"])
		rig.dist_seg = float(args["dist"])
	if args.has("foco"):
		var f: PackedStringArray = args["foco"].split(",")
		rig.foco = Vector3(float(f[0]), 0.0, float(f[1]))
	var modo: String = args.get("camara", "orbital")
	rig.modo = CamaraRig.Modo.ORBITAL
	if modo != "orbital":
		var idx := ["orbital", "cenital", "seguir", "conductor"].find(modo)
		rig.elegir_vehiculo(true)
		if args.has("vehiculo"):
			for i in range(int(args["vehiculo"])):
				rig.elegir_vehiculo(true)
		rig.poner_modo(maxi(idx, 0))
	for i in range(10):
		rig.camara.global_transform = rig._objetivo_transform()
		await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png(args["captura"])
	print("[captura] ", args["captura"], " ", img.get_size())
	get_tree().quit()


# --------------------------------------------------
# Ambiente
# --------------------------------------------------
func _al_cambiar_entorno() -> void:
	_reconstruir_si_cambio()
	_aplicar_ambiente()


func _reconstruir_si_cambio() -> void:
	## El mundo 3D sólo se vuelve a armar cuando cambia la geometría (carriles o brazos).
	var firma := Ajustes.firma_interseccion()
	if firma != _geometria_construida:
		_geometria_construida = firma
		mundo.reconstruir()
		semaforos.reconstruir()


func _al_editar_interseccion() -> void:
	## El editor del menú cambió algo: se valida y se arranca de nuevo sobre la nueva intersección.
	sim.aplicar_interseccion()
	menu.actualizar()


func _aplicar_ambiente(inmediato: bool = false) -> void:
	ambiente.aplicar(inmediato)
	mundo.aplicar_ambiente()
	semaforos._ultimo = ""
	Vehiculo.ajustar_materiales_ambiente()
	for v: Vehiculo in sim.vehiculos:
		v.actualizar_luces()


# --------------------------------------------------
# Entrada
# --------------------------------------------------
func _iniciar() -> void:
	if menu.en_editor:
		menu.cerrar_editor()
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
		var b: int = evento.button_index
		if b == MOUSE_BUTTON_WHEEL_UP and evento.pressed:
			rig.rueda(true)
		elif b == MOUSE_BUTTON_WHEEL_DOWN and evento.pressed:
			rig.rueda(false)
		elif b == MOUSE_BUTTON_RIGHT:
			_der = evento.pressed
		elif b == MOUSE_BUTTON_MIDDLE:
			_cen = evento.pressed
		elif b == MOUSE_BUTTON_LEFT:
			_izq = evento.pressed
			if evento.pressed:
				_click_pos = evento.position
				_arrastro = false
			elif not _arrastro and not menu.visible:
				rig.elegir_por_rayo(evento.position)
	elif evento is InputEventMouseMotion:
		if _izq and evento.position.distance_to(_click_pos) > 5.0:
			_arrastro = true
		if _der:
			if Input.is_key_pressed(KEY_SHIFT):
				rig.desplazar(evento.relative)
			else:
				rig.girar(evento.relative)
		elif _cen:
			rig.desplazar(evento.relative)


func _tecla(codigo: Key) -> void:
	if menu.visible:
		if codigo == KEY_ENTER or codigo == KEY_KP_ENTER:
			_iniciar()
		elif codigo == KEY_ESCAPE and menu.en_editor:
			menu.cerrar_editor()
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
			_al_pedido("camara_sig")
		KEY_F:
			rig.centrar()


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
		_cambiar_verde(-1.0)
	elif accion == "dur:+":
		_cambiar_verde(1.0)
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
	elif accion == "camara":
		rig.siguiente_modo()
	elif accion == "camara_sig":
		rig.elegir_vehiculo(true)
		if rig.modo == CamaraRig.Modo.ORBITAL or rig.modo == CamaraRig.Modo.CENITAL:
			rig.poner_modo(CamaraRig.Modo.SEGUIR)
	elif accion == "exportar":
		sim.exportar()
	elif accion == "menu":
		_mostrar_menu()


func _cambiar_verde(delta: float) -> void:
	## El HUD mueve el verde de las dos calles a la vez (el editor permite distinguirlas).
	Ajustes.verde_h_s = clampf(Ajustes.verde_h_s + delta, 2.0, 30.0)
	Ajustes.verde_v_s = clampf(Ajustes.verde_v_s + delta, 2.0, 30.0)
	Ajustes.duracion_semaforo_segundos = Ajustes.verde_h_s
