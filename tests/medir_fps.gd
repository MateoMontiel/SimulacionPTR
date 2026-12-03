extends SceneTree
## Mide cuántos cuadros por segundo dibuja la escena 3D (sin límite de sincronización vertical).
##   godot --path . --script res://tests/medir_fps.gd -- <avenida> <clima> <noche 0|1> <autos> <segundos>

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var avenida: String = a[0] if a.size() > 0 else "estrecha"
	var clima: String = a[1] if a.size() > 1 else "seco"
	var noche: bool = a.size() > 2 and a[2] == "1"
	var autos: int = int(a[3]) if a.size() > 3 else 24
	var segundos: float = float(a[4]) if a.size() > 4 else 8.0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var escena: PackedScene = load("res://main.tscn")
	var main: Node = escena.instantiate()
	root.add_child(main)
	await process_frame
	_aplicar_geometria(avenida)
	Ajustes.clima = clima
	Ajustes.noche = noche
	Ajustes.target_vehiculos = autos
	main.menu.hide()
	main._al_cambiar_entorno()
	main.sim.reiniciar()
	for i in range(1200):
		main.sim.paso()
	main._aplicar_ambiente(true)
	# Variantes para ver qué limita el rendimiento: sombras, suavizado de bordes, faros, resplandor
	var opciones := a.slice(5)
	if "sin_sombras" in opciones:
		main.ambiente.sol.shadow_enabled = false
	if "sin_msaa" in opciones:
		root.msaa_3d = Viewport.MSAA_DISABLED
	if "sin_focos" in opciones:
		for v: Vehiculo in main.sim.vehiculos:
			v._foco.visible = false
	if "sin_glow" in opciones:
		main.ambiente.entorno.glow_enabled = false
	if "sin_niebla" in opciones:
		main.ambiente.entorno.fog_enabled = false
	if "sin_sim" in opciones:
		Ajustes.pausado = true
	for i in range(30):
		await process_frame
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	var t0 := Time.get_ticks_msec()
	var cuadros := 0
	while (Time.get_ticks_msec() - t0) < segundos * 1000.0:
		await process_frame
		cuadros += 1
	var dt := (Time.get_ticks_msec() - t0) / 1000.0
	print("[fps] %s/%s noche=%s autos=%d %s: %.0f FPS (%.1f ms por cuadro)" % [
		avenida, clima, str(noche), autos, str(opciones), cuadros / dt, 1000.0 * dt / cuadros])
	var rid := root.get_viewport_rid()
	print("[fps] render CPU %.1f ms | GPU %.1f ms | llamadas de dibujo %d | primitivas %d | objetos %d | proceso %.1f ms | fisica %.1f ms" % [
		RenderingServer.viewport_get_measured_render_time_cpu(rid), RenderingServer.viewport_get_measured_render_time_gpu(rid),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0])
	quit()


func _aplicar_geometria(txt: String) -> void:
	## "estrecha", "ancha" o "HxV[:brazos]" (por ejemplo "2x3:OEN" = T sin brazo sur).
	if "x" in txt and not (txt in ["estrecha", "ancha"]):
		var partes := txt.split(":")
		var hv := partes[0].split("x")
		Ajustes.carriles_h = clampi(int(hv[0]), 1, 4)
		Ajustes.carriles_v = clampi(int(hv[1]), 1, 4)
		var brazos: String = partes[1] if partes.size() > 1 else "ONES"
		for b in Ajustes.NOMBRES_BRAZOS:
			Ajustes.brazos[b] = b in brazos
		Ajustes.normalizar_interseccion()
	else:
		Ajustes.aplicar_preset(txt)
