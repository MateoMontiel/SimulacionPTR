extends SceneTree
## Prueba de la interfaz: carga la escena principal y recorre menú, botones del HUD, teclas,
## cámara y exportación, como lo haría un usuario.
##
##   godot --headless --path . --script res://tests/test_ui.gd

var fallas := 0
var main: Node


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  OK     ", msg)
	else:
		fallas += 1
		print("  FALLO  ", msg)


func _tecla(codigo: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = codigo
	e.pressed = true
	main._unhandled_input(e)


func _boton(clave: String) -> void:
	main.hud._botones[clave]["boton"].pressed.emit()


func _initialize() -> void:
	var escena: PackedScene = load("res://main.tscn")
	main = escena.instantiate()
	root.add_child(main)
	for i in range(5):
		await process_frame

	# --- Menú inicial ---
	_check(main.menu.visible, "el menú aparece al abrir")
	main.menu.clima_elegido.emit("lluvia")
	_check(Ajustes.clima == "lluvia", "el menú cambia el clima")
	main.menu.avenida_elegida.emit("ancha")
	_check(Ajustes.tipo_avenida == "ancha" and Entorno.carriles(0) == 3 and Entorno.carriles(2) == 3, "el menú cambia la avenida")
	main.menu.iniciar.emit()
	_check(not main.menu.visible, "INICIAR oculta el menú")
	for i in range(3):
		await process_frame

	# --- Botones del HUD ---
	_boton("pausa")
	_check(Ajustes.pausado, "PAUSAR pausa")
	var cuadros: int = main.sim.frames
	main.sim.paso()
	_check(main.sim.frames == cuadros, "en pausa la simulación no avanza")
	_boton("pausa")
	_check(not Ajustes.pausado, "REANUDAR reanuda")
	_boton("seco")
	_check(Ajustes.clima == "seco", "botón SECO")
	_boton("estrecha")
	_check(Ajustes.tipo_avenida == "estrecha", "botón ESTRECHA")
	var objetivo: int = Ajustes.target_vehiculos
	_boton("caudal_inc")
	_check(Ajustes.target_vehiculos == objetivo + 2, "botón + de autos")
	_boton("vel_dec")
	_check(absf(Ajustes.velocidad_multiplicador - 0.8) < 0.001, "botón - de velocidad")
	_boton("dur_inc")
	_check(absf(Ajustes.verde_h_s - 7.0) < 0.001 and absf(Ajustes.verde_v_s - 7.0) < 0.001, "botón + de duración del semáforo (ambas calles)")
	_boton("giros")
	_check(not Ajustes.giros_activados, "interruptor GIROS")
	_boton("giros")
	_boton("choques")
	_check(not Ajustes.choques_activados, "interruptor CHOQUES")
	_boton("choques")
	var antes: String = main.sim.semaforo.horizontal
	_boton("semaforo")
	_check(main.sim.semaforo.horizontal != antes, "FORZAR CAMBIO cambia la fase")
	_boton("noche")
	_check(Ajustes.noche, "botón NOCHE")
	_boton("noche")
	_check(not Ajustes.noche, "NOCHE se apaga")
	_boton("graf_next")
	_check(main.hud._grafico.modo == 1, "el botón > cambia de gráfico")

	# --- Teclado ---
	_tecla(KEY_H)
	_check(main.hud.modo == 1, "H: HUD compacto")
	_tecla(KEY_H)
	_tecla(KEY_H)
	_check(main.hud.modo == 0, "H x3 vuelve al HUD completo")
	_tecla(KEY_SPACE)
	_check(Ajustes.pausado, "Espacio pausa")
	_tecla(KEY_SPACE)
	_tecla(KEY_A)
	var hay_amb := false
	for v: Vehiculo in main.sim.vehiculos:
		if v.prioridad:
			hay_amb = true
	_check(hay_amb, "A llama una ambulancia")
	_tecla(KEY_C)
	_tecla(KEY_N)
	_check(Ajustes.noche, "N activa la noche")
	_tecla(KEY_N)

	# --- Cámara 3D ---
	for i in range(900):          # que ya haya vehículos en pantalla para poder seguirlos
		main.sim.paso()
	var rig: CamaraRig = main.rig
	_check(rig.modo == CamaraRig.Modo.ORBITAL, "la cámara arranca en modo orbital")
	var dist_antes: float = rig.distancia
	rig.rueda(true)
	_check(rig.distancia < dist_antes, "la rueda del mouse acerca la cámara")
	rig.girar(Vector2(40, 0))
	_check(absf(rig.yaw - deg_to_rad(20.0)) > 0.01, "arrastrar con el botón derecho gira la cámara")
	_tecla(KEY_F)
	_check(is_equal_approx(rig.distancia, 62.0), "F centra la cámara")
	_tecla(KEY_V)
	_check(rig.modo == CamaraRig.Modo.CENITAL, "V pasa a la cámara cenital")
	_tecla(KEY_3)
	_check(rig.modo == CamaraRig.Modo.SEGUIR and rig.seleccion != null, "3 sigue a un vehículo")
	var antes_sel: Vehiculo = rig.seleccion
	_tecla(KEY_TAB)
	_check(rig.seleccion != antes_sel and rig.seleccion.seleccionado and not antes_sel.seleccionado, "Tab pasa al siguiente vehículo")
	_tecla(KEY_4)
	_check(rig.modo == CamaraRig.Modo.CONDUCTOR, "4 pone la cámara en primera persona")
	for i in range(5):
		await process_frame
	_check(rig.camara.global_position.is_finite(), "la cámara del conductor tiene una posición válida")
	_boton("camara")
	_check(rig.modo == CamaraRig.Modo.ORBITAL, "el botón CÁMARA cicla los modos")
	_check(main.hud._botones["camara"]["boton"].text.contains("ORBITAL"), "el botón muestra el modo de cámara")
	_tecla(KEY_1)
	# el vehículo seguido sale del mapa: la cámara debe volver sola a orbital
	_tecla(KEY_3)
	rig.seleccion.eliminar = true
	for i in range(3):
		await process_frame
	_check(rig.modo == CamaraRig.Modo.ORBITAL, "si desaparece el vehículo seguido, vuelve a orbital")
	# y si el vehículo seguido se libera de verdad (sale del mapa), no debe haber errores
	_tecla(KEY_3)
	var liberado: Vehiculo = rig.seleccion
	main.sim.vehiculos.erase(liberado)
	liberado.free()
	for i in range(4):
		await process_frame
	_check(rig.modo == CamaraRig.Modo.ORBITAL, "si se libera el vehículo seguido, la cámara vuelve a orbital sin errores")

	# --- Simulación, estadísticas y exportación ---
	for i in range(15 * Ajustes.FPS):
		main.sim.paso()
	_check(main.sim.stats.historial.size() >= 14, "se registran muestras de estadísticas")
	Ajustes.cfg["reportes"]["carpeta"] = "tests/_tmp_reportes"
	var previo := DirAccess.open("res://tests/_tmp_reportes")
	if previo != null:
		for f in previo.get_files():
			previo.remove(f)                  # restos de una ejecución anterior
	_tecla(KEY_E)
	var dir := DirAccess.open("res://tests/_tmp_reportes")
	var archivos := 0
	if dir != null:
		for f in dir.get_files():
			if f.begins_with("simulacion_"):
				archivos += 1
				dir.remove(f)
	_check(archivos == 2, "E exporta un CSV y un JSON (%d archivos)" % archivos)
	DirAccess.remove_absolute(ProjectSettings.globalize_path("res://tests/_tmp_reportes"))

	# --- Editor de la intersección ---
	_tecla(KEY_ESCAPE)
	_check(main.menu.visible and not main.menu.en_editor, "Esc abre el menú principal")
	main.menu._botones["editar"].pressed.emit()
	_check(main.menu.en_editor and main.menu._editor.visible, "el botón abre el editor")
	_check(main.menu.mouse_filter == Control.MOUSE_FILTER_IGNORE, "con el editor abierto el mouse llega a la cámara")
	var ed: EditorInterseccion = main.menu._editor
	var lh0: int = Ajustes.carriles_h
	ed._botones["carriles_h_mas"].pressed.emit()
	_check(Ajustes.carriles_h == mini(4, lh0 + 1), "el editor suma carriles a la calle horizontal")
	_check(main._geometria_construida == Ajustes.firma_interseccion(), "el mundo 3D se reconstruyó con la nueva geometría")
	for i in range(6):
		ed._botones["carriles_v_menos"].pressed.emit()
	_check(Ajustes.carriles_v == 1, "mínimo de un carril")
	ed._botones["brazo_S"].pressed.emit()
	_check(not Ajustes.brazos["S"] and Ajustes.descripcion_interseccion().contains("T sin S"), "quitar un brazo deja una T")
	ed._botones["brazo_O"].pressed.emit()
	_check(Ajustes.brazos["O"], "no se pueden quitar más de un brazo (mínimo 3)")
	var fl: int = int(Ajustes.flujo["N"])
	ed._botones["flujo_N_mas"].pressed.emit()
	_check(int(Ajustes.flujo["N"]) == fl + 25, "el editor cambia el caudal de un brazo")
	ed._botones["verde_h_mas"].pressed.emit()
	_check(Ajustes.verde_h_s != Ajustes.verde_v_s, "cada calle tiene su verde")
	for i in range(60):
		main.sim.paso()
	for i in range(3):
		await process_frame
	_check(main.sim.vehiculos.size() > 0, "la simulación corre sobre la intersección armada")
	_tecla(KEY_ESCAPE)
	_check(not main.menu.en_editor and main.menu.visible, "Esc cierra el editor y vuelve al menú")
	main.menu._botones["editar"].pressed.emit()
	ed._botones["restablecer"].pressed.emit()
	_check(Ajustes.carriles_h == 2 and Ajustes.carriles_v == 2 and Ajustes.brazos["S"], "RESTABLECER vuelve a la cruz 2x2")
	ed._botones["listo"].pressed.emit()
	_check(not main.menu.en_editor and main.menu.visible, "LISTO vuelve al menú")

	# --- Esc vuelve al menú ---
	Ajustes.cfg["reportes"]["auto_exportar"] = false
	_tecla(KEY_ESCAPE)
	_check(main.menu.visible, "Esc vuelve al menú")
	_tecla(KEY_ENTER)
	_check(not main.menu.visible, "Enter inicia desde el menú")

	print("\n%s" % ("Todas las pruebas de interfaz pasaron" if fallas == 0 else "%d pruebas de interfaz fallaron" % fallas))
	quit(1 if fallas > 0 else 0)
